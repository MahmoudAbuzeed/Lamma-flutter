// Version arithmetic shared by the release scripts. No I/O, so `node --test tool/release` covers it.

/** `1`, `1.2` or `1.2.3` as three numbers (`1.0` and `1.0.0` are the same version to Apple). */
export function parseVersion(text) {
  const match = /^(\d+)(?:\.(\d+))?(?:\.(\d+))?$/.exec(String(text ?? '').trim());
  if (!match) return null;
  return [Number(match[1]), Number(match[2] ?? 0), Number(match[3] ?? 0)];
}

export const formatVersion = (parts) => parts.join('.');

export function compareVersions(a, b) {
  for (let i = 0; i < 3; i += 1) {
    if (a[i] !== b[i]) return a[i] - b[i];
  }
  return 0;
}

// States of an App Store version Apple has approved, in either of the API's two state fields
// (`appVersionState`, and the older `appStoreState`). Its build train is closed: an upload of
// that version is refused (ITMS-90186).
export const APPROVED_STATES = new Set([
  'ACCEPTED',
  'PENDING_APPLE_RELEASE',
  'PENDING_DEVELOPER_RELEASE',
  'PROCESSING_FOR_APP_STORE',
  'PROCESSING_FOR_DISTRIBUTION',
  'READY_FOR_DISTRIBUTION',
  'READY_FOR_SALE',
  'PREORDER_READY_FOR_SALE',
  'REPLACED_WITH_NEW_VERSION',
  'DEVELOPER_REMOVED_FROM_SALE',
  'REMOVED_FROM_SALE',
]);

// States of a version that sits in a submitted review: it changes only once that is cancelled.
export const IN_REVIEW_STATES = new Set(['WAITING_FOR_REVIEW', 'IN_REVIEW']);

export const storeState = (attributes) => attributes.appVersionState ?? attributes.appStoreState;

/**
 * The version a store build gets: the patch after the newest approved version, or the one in
 * pubspec.yaml when that is higher (raise it there for 1.1.0 or 2.0.0). `previous` is the newest
 * approved version, or null when none is.
 */
export function nextVersion(pubspecVersion, approvedVersions) {
  const pubspec = parseVersion(pubspecVersion);
  if (!pubspec) throw new Error(`pubspec.yaml version "${pubspecVersion}" is not x.y.z`);
  const approved = approvedVersions.map(parseVersion).filter(Boolean).sort(compareVersions);
  const newest = approved.at(-1);
  if (!newest) return { version: formatVersion(pubspec), previous: null };
  const after = [newest[0], newest[1], newest[2] + 1];
  return {
    version: formatVersion(compareVersions(pubspec, after) >= 0 ? pubspec : after),
    previous: formatVersion(newest),
  };
}

/**
 * A build number above every one the store holds, and at least `minimum` (the run number): two
 * runs at once, one on testing and one on main, then never take the same number.
 */
export function nextBuildNumber(highest, minimum) {
  return Math.max(highest + 1, minimum);
}

// What's New, when the release has no notes of its own. Google Play takes 500 characters a
// language; the App Store takes 4000.
export const DEFAULT_NOTES = {
  ar: 'تحسينات وإصلاحات لتجربة أفضل.',
  en: 'Improvements and fixes for a smoother experience.',
};
export const NOTES_LIMIT = 500;

/** The text for a store language: Arabic for any `ar` locale, English for every other one. */
export const notesFor = (language, notes) =>
  language.toLowerCase().startsWith('ar') ? notes.ar : notes.en;
