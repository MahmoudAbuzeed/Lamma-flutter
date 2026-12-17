// A small App Store Connect API client for the release scripts. Node only, no packages: CI runs
// the scripts as they are.
//
// The key comes from APPSTORE_ISSUER_ID, APPSTORE_API_KEY_ID and APPSTORE_API_PRIVATE_KEY (the
// text of the .p8). It needs the App Manager role: it reads builds and versions, uploads, and
// submits for review.
import { createPrivateKey, sign } from 'node:crypto';

const API = 'https://api.appstoreconnect.apple.com';

export function fail(message) {
  console.error(`::error::${message}`);
  process.exit(1);
}

const b64url = (value) => Buffer.from(value).toString('base64url');

function keyFromEnv() {
  const key = {
    issuer: process.env.APPSTORE_ISSUER_ID,
    keyId: process.env.APPSTORE_API_KEY_ID,
    pem: process.env.APPSTORE_API_PRIVATE_KEY,
  };
  if (!key.issuer) fail('APPSTORE_ISSUER_ID is not set');
  if (!key.keyId) fail('APPSTORE_API_KEY_ID is not set');
  if (!key.pem) fail('APPSTORE_API_PRIVATE_KEY is not set');
  return key;
}

function token({ issuer, keyId, pem }) {
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: 'ES256', kid: keyId, typ: 'JWT' }));
  const body = b64url(
    JSON.stringify({ iss: issuer, iat: now, exp: now + 1200, aud: 'appstoreconnect-v1' }),
  );
  // JWS wants the raw r||s signature, not the DER one OpenSSL writes by default.
  const signature = sign('sha256', Buffer.from(`${head}.${body}`), {
    key: createPrivateKey(pem),
    dsaEncoding: 'ieee-p1363',
  });
  return `${head}.${body}.${signature.toString('base64url')}`;
}

export function connect() {
  const key = keyFromEnv();
  // A token lives 20 minutes at most; a submission that waits on a cancellation outlives one.
  let bearer = null;
  let madeAt = 0;
  const authorization = () => {
    if (!bearer || Date.now() - madeAt > 15 * 60 * 1000) {
      bearer = `Bearer ${token(key)}`;
      madeAt = Date.now();
    }
    return bearer;
  };

  async function request(method, path, body) {
    const url = path.startsWith('http') ? path : `${API}${path}`;
    const res = await fetch(url, {
      method,
      headers: {
        authorization: authorization(),
        ...(body ? { 'content-type': 'application/json' } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    if (res.status === 204) return null;
    const json = await res.json().catch(() => ({}));
    if (!res.ok) {
      const why = (json.errors ?? [])
        .map((e) => `${e.code}: ${e.detail ?? e.title}`)
        .join('; ');
      fail(`App Store Connect answered ${res.status} to ${method} ${new URL(url).pathname}${why && `: ${why}`}`);
    }
    return json;
  }

  const get = (path) => request('GET', path);

  /** Every item of a listing, following its pages. */
  async function all(path) {
    const items = [];
    let next = path;
    while (next) {
      const page = await get(next);
      items.push(...page.data);
      next = page.links?.next;
    }
    return items;
  }

  async function findApp(bundleId) {
    const apps = await get(
      `/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=bundleId`,
    );
    // The filter also matches bundle ids that only start with the one asked for.
    const app = apps.data.find((a) => a.attributes.bundleId === bundleId);
    if (!app) fail(`App Store Connect has no app with the bundle id ${bundleId} for this key`);
    return app;
  }

  const iosVersions = (appId) =>
    all(
      `/v1/apps/${appId}/appStoreVersions?filter[platform]=IOS&limit=200` +
        '&fields[appStoreVersions]=versionString,appStoreState,appVersionState,releaseType',
    );

  return { request, get, all, findApp, iosVersions };
}
