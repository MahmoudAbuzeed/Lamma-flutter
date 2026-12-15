// Prints the build number for the next TestFlight upload of a version: one above the highest
// build App Store Connect holds for it, uploads made by hand from Xcode included.
//
//   node tool/release/next_build_number.mjs <bundle id> <version>
//
// Reads the App Store Connect API key from APPSTORE_ISSUER_ID, APPSTORE_API_KEY_ID and
// APPSTORE_API_PRIVATE_KEY (the text of the .p8). Node only, no packages: CI runs it as it is.
import { createPrivateKey, sign } from 'node:crypto';

const API = 'https://api.appstoreconnect.apple.com';

function fail(message) {
  console.error(message);
  process.exit(1);
}

const [bundleId, version] = process.argv.slice(2);
if (!bundleId || !version) fail('usage: next_build_number.mjs <bundle id> <version>');

const issuer = process.env.APPSTORE_ISSUER_ID;
const keyId = process.env.APPSTORE_API_KEY_ID;
const pem = process.env.APPSTORE_API_PRIVATE_KEY;
for (const [name, value] of Object.entries({
  APPSTORE_ISSUER_ID: issuer,
  APPSTORE_API_KEY_ID: keyId,
  APPSTORE_API_PRIVATE_KEY: pem,
})) {
  if (!value) fail(`${name} is not set`);
}

const b64url = (value) => Buffer.from(value).toString('base64url');

function token() {
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: 'ES256', kid: keyId, typ: 'JWT' }));
  const body = b64url(
    JSON.stringify({ iss: issuer, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' }),
  );
  // JWS wants the raw r||s signature, not the DER one OpenSSL writes by default.
  const signature = sign('sha256', Buffer.from(`${head}.${body}`), {
    key: createPrivateKey(pem),
    dsaEncoding: 'ieee-p1363',
  });
  return `${head}.${body}.${signature.toString('base64url')}`;
}

const authorization = `Bearer ${token()}`;

async function get(url) {
  const res = await fetch(url, { headers: { authorization } });
  if (!res.ok) {
    const errors = (await res.json().catch(() => ({}))).errors ?? [];
    const why = errors.map((e) => `${e.code}: ${e.detail ?? e.title}`).join('; ');
    fail(`App Store Connect answered ${res.status} for ${new URL(url).pathname}${why && `: ${why}`}`);
  }
  return res.json();
}

const apps = await get(
  `${API}/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=bundleId`,
);
// The filter also matches bundle ids that only start with the one asked for.
const app = apps.data.find((a) => a.attributes.bundleId === bundleId);
if (!app) fail(`App Store Connect has no app with the bundle id ${bundleId} for this key`);

let highest = 0;
let next =
  `${API}/v1/builds?filter[app]=${app.id}` +
  `&filter[preReleaseVersion.version]=${encodeURIComponent(version)}` +
  '&fields[builds]=version&limit=200';
while (next) {
  const page = await get(next);
  for (const build of page.data) {
    // A build number is up to three dotted integers; this app uses the first alone.
    const number = Number.parseInt(build.attributes.version, 10);
    if (Number.isFinite(number)) highest = Math.max(highest, number);
  }
  next = page.links?.next;
}

console.log(highest + 1);
