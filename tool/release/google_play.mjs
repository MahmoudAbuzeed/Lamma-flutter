// Google Play from CI, through the Play Developer API. Node only, no packages.
//
//   node tool/release/google_play.mjs next-code <package> <minimum>
//       prints a version code above every one Play holds for the app, and at least <minimum>
//   node tool/release/google_play.mjs upload <package> <aab> <track> <release name>
//       uploads the bundle and makes it the release of <track> (internal, production), rolled
//       out to everyone on it, with RELEASE_NOTES ({"ar": "...", "en": "..."}) as What's New
//
// PLAY_SERVICE_ACCOUNT_JSON is the JSON key of a Google Cloud service account that Play Console
// (Users and permissions) lets release this app. Play takes API uploads only once the app has a
// first release made by hand in Play Console.
import { createSign } from 'node:crypto';
import { readFile } from 'node:fs/promises';

import { notesFor } from './versions.mjs';

// PLAY_API_ORIGIN (and the key's token_uri) point the script at a stand-in server in a test.
const ORIGIN = process.env.PLAY_API_ORIGIN ?? 'https://androidpublisher.googleapis.com';
const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';

function fail(message) {
  console.error(`::error::${message}`);
  process.exit(1);
}

const [command, packageName, ...rest] = process.argv.slice(2);
if (!['next-code', 'upload'].includes(command) || !packageName) {
  fail('usage: google_play.mjs next-code <package> <minimum> | upload <package> <aab> <track> <name>');
}

let account;
try {
  account = JSON.parse(process.env.PLAY_SERVICE_ACCOUNT_JSON ?? '');
} catch {
  fail('PLAY_SERVICE_ACCOUNT_JSON is not a service account JSON key');
}
if (!account?.client_email || !account?.private_key) {
  fail('PLAY_SERVICE_ACCOUNT_JSON has no client_email or private_key');
}

const b64url = (value) => Buffer.from(value).toString('base64url');

async function accessToken() {
  const now = Math.floor(Date.now() / 1000);
  const audience = account.token_uri ?? 'https://oauth2.googleapis.com/token';
  const head = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(
    JSON.stringify({ iss: account.client_email, scope: SCOPE, aud: audience, iat: now, exp: now + 3600 }),
  );
  const signature = createSign('RSA-SHA256')
    .update(`${head}.${claims}`)
    .sign(account.private_key, 'base64url');
  const res = await fetch(audience, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${head}.${claims}.${signature}`,
    }),
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok || !json.access_token) {
    fail(`Google refused the service account (${res.status}): ${json.error_description ?? json.error ?? ''}`);
  }
  return json.access_token;
}

const authorization = `Bearer ${await accessToken()}`;
const app = `/androidpublisher/v3/applications/${encodeURIComponent(packageName)}`;

class PlayError extends Error {}

async function call(method, path, { json, bytes, upload = false } = {}) {
  const url = `${ORIGIN}${upload ? '/upload' : ''}${app}${path}`;
  const res = await fetch(url, {
    method,
    headers: {
      authorization,
      ...(json ? { 'content-type': 'application/json' } : {}),
      ...(bytes ? { 'content-type': 'application/octet-stream' } : {}),
    },
    body: json ? JSON.stringify(json) : bytes,
  });
  if (res.status === 204) return null;
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new PlayError(
      `Google Play answered ${res.status} to ${method} ${path.split('?')[0]}: ` +
        `${body.error?.message ?? res.statusText}`,
    );
  }
  return body;
}

async function nextCode(minimum) {
  const edit = await call('POST', '/edits', { json: {} });
  try {
    const [bundles, apks, tracks] = await Promise.all([
      call('GET', `/edits/${edit.id}/bundles`),
      call('GET', `/edits/${edit.id}/apks`),
      call('GET', `/edits/${edit.id}/tracks`),
    ]);
    const codes = [
      ...(bundles?.bundles ?? []).map((b) => b.versionCode),
      ...(apks?.apks ?? []).map((a) => a.versionCode),
      ...(tracks?.tracks ?? []).flatMap((t) => (t.releases ?? []).flatMap((r) => r.versionCodes ?? [])),
    ]
      .map(Number)
      .filter(Number.isFinite);
    return Math.max(Math.max(0, ...codes) + 1, minimum);
  } finally {
    await call('DELETE', `/edits/${edit.id}`).catch(() => {});
  }
}

async function upload(aab, track, name) {
  let notes;
  try {
    notes = JSON.parse(process.env.RELEASE_NOTES ?? '');
  } catch {
    fail('RELEASE_NOTES is not JSON');
  }
  if (!notes?.ar || !notes?.en) fail('RELEASE_NOTES needs "ar" and "en"');

  const edit = await call('POST', '/edits', { json: {} });
  const bundle = await call('POST', `/edits/${edit.id}/bundles?uploadType=media`, {
    bytes: await readFile(aab),
    upload: true,
  });
  const versionCode = String(bundle.versionCode);
  console.log(`uploaded ${aab} as version code ${versionCode}`);

  // Release notes in a language the store listing lacks are refused, so follow the listing.
  const listings = (await call('GET', `/edits/${edit.id}/listings`))?.listings ?? [];
  const releaseNotes = listings.map((l) => ({ language: l.language, text: notesFor(l.language, notes) }));

  await call('PUT', `/edits/${edit.id}/tracks/${track}`, {
    json: {
      track,
      releases: [
        {
          name,
          versionCodes: [versionCode],
          status: 'completed',
          ...(releaseNotes.length ? { releaseNotes } : {}),
        },
      ],
    },
  });

  const commit = `/edits/${edit.id}:commit`;
  // A new production build replaces any pending review, just like the iOS release.
  const review = track === 'production' ? '?changesInReviewBehavior=CANCEL_IN_REVIEW_AND_SUBMIT' : '';
  try {
    await call('POST', commit + review);
  } catch (error) {
    // After a rejection Play can require a human to send the saved changes for review.
    if (!(error instanceof PlayError) || !error.message.includes('changesNotSentForReview')) throw error;
    await call('POST', `${commit}?changesNotSentForReview=true`);
    const message = `${name} saved on ${track}. Open Play Console → Publishing overview → Send changes for review.`;
    if (track === 'production') throw new PlayError(message);
    console.log(`::warning::${message}`);
    return;
  }
  console.log(`Google Play accepted the ${track} release ${name}`);
}

try {
  if (command === 'next-code') {
    const minimum = Number.parseInt(rest[0] ?? '', 10);
    if (!Number.isFinite(minimum)) fail('next-code needs <minimum>');
    console.log(await nextCode(minimum));
  } else {
    const [aab, track, name] = rest;
    if (!aab || !track || !name) fail('upload needs <aab> <track> <release name>');
    await upload(aab, track, name);
  }
} catch (error) {
  if (error instanceof PlayError) fail(error.message);
  throw error;
}
