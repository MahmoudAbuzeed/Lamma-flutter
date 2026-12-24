import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { generateKeyPairSync } from 'node:crypto';
import { createServer } from 'node:http';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const script = fileURLToPath(new URL('./google_play.mjs', import.meta.url));
const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });

async function upload(t, track, refusal) {
  const commits = [];
  let release;
  const server = createServer(async (req, res) => {
    let data = '';
    for await (const chunk of req) data += chunk;
    const path = req.url.replace('/androidpublisher/v3/applications/app.lamma.lammah', '');
    let reply;
    if (path === '/token') reply = { access_token: 'test' };
    else if (path === '/edits') reply = { id: 'edit' };
    else if (path === '/upload/edits/edit/bundles?uploadType=media') reply = { versionCode: 42 };
    else if (path === '/edits/edit/listings') reply = { listings: [{ language: 'ar' }] };
    else if (path === `/edits/edit/tracks/${track}` && req.method === 'PUT') {
      release = JSON.parse(data);
      reply = release;
    } else if (path.startsWith('/edits/edit:commit') && req.method === 'POST') {
      commits.push(path);
      if (refusal && commits.length === 1) {
        res.statusCode = 400;
        reply = { error: { message: refusal } };
      } else reply = { id: 'edit' };
    } else res.statusCode = 404;
    res.end(JSON.stringify(reply));
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => server.close());
  const origin = `http://127.0.0.1:${server.address().port}`;
  const env = {
    PLAY_API_ORIGIN: origin,
    PLAY_SERVICE_ACCOUNT_JSON: JSON.stringify({
      token_uri: `${origin}/token`,
      client_email: 'ci@example.test',
      private_key: privateKey.export({ format: 'pem', type: 'pkcs8' }),
    }),
    RELEASE_NOTES: JSON.stringify({ ar: 'جديد', en: 'New' }),
  };
  // The fake upload endpoint accepts any bytes. Use this file as the bundle fixture.
  const args = [script, 'upload', 'app.lamma.lammah', script, track, '1.1.0 (42)'];
  const result = await promisify(execFile)(process.execPath, args, { env }).catch((error) => error);
  return { commits, release, result };
}

const submit = '/edits/edit:commit?changesInReviewBehavior=CANCEL_IN_REVIEW_AND_SUBMIT';

test('production submits the uploaded code and localized notes for review', async (t) => {
  const { commits, release, result } = await upload(t, 'production');
  assert.equal(result.stderr, '');
  assert.deepEqual(commits, [submit]);
  assert.equal(release.track, 'production');
  assert.deepEqual(release.releases, [{
    name: '1.1.0 (42)', versionCodes: ['42'], status: 'completed',
    releaseNotes: [{ language: 'ar', text: 'جديد' }],
  }]);
});

test('a production release waiting for manual submission fails CI after saving', async (t) => {
  const { commits, result } = await upload(t, 'production', 'Set changesNotSentForReview to true');
  assert.deepEqual(commits, [submit, '/edits/edit:commit?changesNotSentForReview=true']);
  assert.equal(result.code, 1);
  assert.match(result.stderr, /Publishing overview/);
});

test('unrelated Play errors fail without retrying the commit', async (t) => {
  const { commits, result } = await upload(t, 'production', 'Invalid version code');
  assert.equal(result.code, 1);
  assert.deepEqual(commits, [submit]);
});

test('test builds go to the internal track', async (t) => {
  const { commits, release, result } = await upload(t, 'internal');
  assert.equal(result.stderr, '');
  assert.equal(release.track, 'internal');
  assert.deepEqual(commits, ['/edits/edit:commit']);
});
