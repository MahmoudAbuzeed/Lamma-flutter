// Submits a build that is in TestFlight for App Store review as the version it was built as, and
// has Apple release it as soon as it is approved.
//
//   node tool/release/app_store_submit.mjs <bundle id> <version> <build> [--dry-run]
//
// RELEASE_NOTES is the What's New, {"ar": "...", "en": "..."} (release_notes.mjs). With --dry-run
// it reads everything, prints what it would change, and changes nothing.
//
// Apple reviews one version at a time. When this version is already waiting for review or in
// review, that review is withdrawn and the version goes back with this build. Another version
// that is open (not approved) is renumbered to this one when it is lower, and stops the run when
// it is higher: someone made it by hand, and pubspec.yaml should be raised to it.
import { connect, fail } from './asc.mjs';
import {
  APPROVED_STATES,
  IN_REVIEW_STATES,
  compareVersions,
  notesFor,
  parseVersion,
  storeState,
} from './versions.mjs';

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const [bundleId, version, build] = args.filter((a) => a !== '--dry-run');
const wanted = parseVersion(version);
if (!bundleId || !wanted || !build) {
  fail('usage: app_store_submit.mjs <bundle id> <version> <build> [--dry-run]');
}

let notes;
try {
  notes = JSON.parse(process.env.RELEASE_NOTES ?? '');
} catch {
  fail('RELEASE_NOTES is not JSON');
}
if (!notes?.ar || !notes?.en) fail('RELEASE_NOTES needs "ar" and "en"');

const asc = connect();
const app = await asc.findApp(bundleId);

async function change(method, path, body, what) {
  console.log(dryRun ? `would ${what}` : what);
  return dryRun ? null : asc.request(method, path, body);
}

const OPEN_SUBMISSION_STATES =
  'READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES,CANCELING';

async function openSubmissions() {
  const submissions = await asc.all(
    `/v1/reviewSubmissions?filter[app]=${app.id}&filter[platform]=IOS` +
      `&filter[state]=${OPEN_SUBMISSION_STATES}&limit=50`,
  );
  for (const submission of submissions) {
    const items = await asc.all(
      `/v1/reviewSubmissions/${submission.id}/items?include=appStoreVersion&limit=50`,
    );
    submission.versionIds = items
      .map((item) => item.relationships?.appStoreVersion?.data?.id)
      .filter(Boolean);
  }
  return submissions;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// Withdrawing a review takes Apple a moment: the submission is CANCELING until it is done.
async function waitForWithdrawal(submissionIds) {
  const deadline = Date.now() + 10 * 60 * 1000;
  for (;;) {
    const states = await Promise.all(
      submissionIds.map(
        async (id) => (await asc.get(`/v1/reviewSubmissions/${id}`)).data.attributes.state,
      ),
    );
    if (!states.includes('CANCELING')) return;
    if (Date.now() > deadline) fail('a withdrawn review was still CANCELING after ten minutes');
    await sleep(15_000);
  }
}

// The build, processed, and with its export compliance answered (ITSAppUsesNonExemptEncryption
// in Info.plist answers it at upload).
const builds = await asc.get(
  `/v1/builds?filter[app]=${app.id}&filter[version]=${encodeURIComponent(build)}` +
    `&filter[preReleaseVersion.version]=${encodeURIComponent(version)}` +
    '&fields[builds]=version,processingState,usesNonExemptEncryption,expired',
);
const theBuild = builds.data[0];
if (!theBuild) fail(`App Store Connect has no build ${version} (${build})`);
const { processingState, usesNonExemptEncryption, expired } = theBuild.attributes;
if (processingState !== 'VALID') fail(`build ${version} (${build}) is ${processingState}, not VALID`);
if (expired) fail(`build ${version} (${build}) has expired`);
if (usesNonExemptEncryption == null) {
  fail(`build ${version} (${build}) has no export compliance answer`);
}

// The App Store version to submit.
const versions = await asc.iosVersions(app.id);
const same = versions.find((v) => {
  const parts = parseVersion(v.attributes.versionString);
  return parts && compareVersions(parts, wanted) === 0;
});
if (same && APPROVED_STATES.has(storeState(same.attributes))) {
  fail(
    `App Store version ${same.attributes.versionString} is already approved ` +
      `(${storeState(same.attributes)}): a build of ${version} cannot be submitted`,
  );
}
let target = same ?? versions.find((v) => !APPROVED_STATES.has(storeState(v.attributes)));
if (target && target !== same) {
  const theirs = parseVersion(target.attributes.versionString);
  if (!theirs || compareVersions(theirs, wanted) > 0) {
    fail(
      `App Store Connect has version ${target.attributes.versionString} open ` +
        `(${storeState(target.attributes)}), not lower than ${version}: raise version in ` +
        'pubspec.yaml to it, or delete that version in App Store Connect',
    );
  }
}

if (target) {
  const reviewing = (await openSubmissions()).filter(
    (s) => s.versionIds.includes(target.id) && s.attributes.state !== 'READY_FOR_REVIEW',
  );
  if (!reviewing.length && IN_REVIEW_STATES.has(storeState(target.attributes))) {
    fail(
      `version ${target.attributes.versionString} is ${storeState(target.attributes)} but no ` +
        'review submission holds it: withdraw it in App Store Connect, then run this job again',
    );
  }
  for (const submission of reviewing) {
    if (submission.attributes.state === 'CANCELING') continue;
    await change(
      'PATCH',
      `/v1/reviewSubmissions/${submission.id}`,
      { data: { type: 'reviewSubmissions', id: submission.id, attributes: { canceled: true } } },
      `withdraw the review of ${target.attributes.versionString} ` +
        `(${submission.attributes.state}) to send this build instead`,
    );
  }
  if (reviewing.length && !dryRun) await waitForWithdrawal(reviewing.map((s) => s.id));

  const attributes = { releaseType: 'AFTER_APPROVAL' };
  if (target.attributes.versionString !== version) attributes.versionString = version;
  await change(
    'PATCH',
    `/v1/appStoreVersions/${target.id}`,
    { data: { type: 'appStoreVersions', id: target.id, attributes } },
    `update App Store version ${target.attributes.versionString} ` +
      `(${storeState(target.attributes)}): ${JSON.stringify(attributes)}`,
  );
} else {
  const created = await change(
    'POST',
    '/v1/appStoreVersions',
    {
      data: {
        type: 'appStoreVersions',
        attributes: { platform: 'IOS', versionString: version, releaseType: 'AFTER_APPROVAL' },
        relationships: { app: { data: { type: 'apps', id: app.id } } },
      },
    },
    `create App Store version ${version}, released when approved`,
  );
  target = created?.data ?? null;
}

if (!target) {
  // Only a dry run gets here: the version it would create has no id to read further.
  console.log(`would attach build ${version} (${build}), write What's New and submit for review`);
  process.exit(0);
}

await change(
  'PATCH',
  `/v1/appStoreVersions/${target.id}/relationships/build`,
  { data: { type: 'builds', id: theBuild.id } },
  `attach build ${version} (${build})`,
);

// A new version starts with the texts of the previous one, What's New left empty.
const localizations = await asc.all(
  `/v1/appStoreVersions/${target.id}/appStoreVersionLocalizations` +
    '?fields[appStoreVersionLocalizations]=locale,whatsNew&limit=50',
);
if (!localizations.length) fail(`App Store version ${version} has no localizations`);
for (const localization of localizations) {
  const text = notesFor(localization.attributes.locale, notes);
  if (localization.attributes.whatsNew === text) continue;
  await change(
    'PATCH',
    `/v1/appStoreVersionLocalizations/${localization.id}`,
    {
      data: {
        type: 'appStoreVersionLocalizations',
        id: localization.id,
        attributes: { whatsNew: text },
      },
    },
    `write What's New (${localization.attributes.locale})`,
  );
}

let draft = (await openSubmissions()).find((s) => s.attributes.state === 'READY_FOR_REVIEW');
if (!draft) {
  const created = await change(
    'POST',
    '/v1/reviewSubmissions',
    {
      data: {
        type: 'reviewSubmissions',
        attributes: { platform: 'IOS' },
        relationships: { app: { data: { type: 'apps', id: app.id } } },
      },
    },
    'open a review submission',
  );
  draft = created ? { ...created.data, versionIds: [] } : { id: '(new)', versionIds: [] };
}
if (!draft.versionIds.includes(target.id)) {
  await change(
    'POST',
    '/v1/reviewSubmissionItems',
    {
      data: {
        type: 'reviewSubmissionItems',
        relationships: {
          reviewSubmission: { data: { type: 'reviewSubmissions', id: draft.id } },
          appStoreVersion: { data: { type: 'appStoreVersions', id: target.id } },
        },
      },
    },
    `put version ${version} in it`,
  );
}
await change(
  'PATCH',
  `/v1/reviewSubmissions/${draft.id}`,
  { data: { type: 'reviewSubmissions', id: draft.id, attributes: { submitted: true } } },
  `submit ${version} (${build}) for review; Apple releases it when it approves it`,
);
