// Prints what the next store build is, as lines for $GITHUB_OUTPUT:
//
//   version=   the patch after the newest version Apple approved, or pubspec.yaml's when higher
//   build=     above every build App Store Connect holds for that version, uploads made by hand
//              from Xcode included, and at least <minimum build>
//   previous=  the newest approved version, empty when there is none
//
//   node tool/release/release_plan.mjs <bundle id> <pubspec version> <minimum build>
import { connect, fail } from './asc.mjs';
import { APPROVED_STATES, nextBuildNumber, nextVersion, storeState } from './versions.mjs';

const [bundleId, pubspecVersion, minimumText] = process.argv.slice(2);
const minimum = Number.parseInt(minimumText ?? '', 10);
if (!bundleId || !pubspecVersion || !Number.isFinite(minimum)) {
  fail('usage: release_plan.mjs <bundle id> <pubspec version> <minimum build>');
}

const asc = connect();
const app = await asc.findApp(bundleId);

const approved = (await asc.iosVersions(app.id))
  .filter((v) => APPROVED_STATES.has(storeState(v.attributes)))
  .map((v) => v.attributes.versionString);

let plan;
try {
  plan = nextVersion(pubspecVersion, approved);
} catch (error) {
  fail(error.message);
}

let highest = 0;
const builds = await asc.all(
  `/v1/builds?filter[app]=${app.id}` +
    `&filter[preReleaseVersion.version]=${encodeURIComponent(plan.version)}` +
    '&fields[builds]=version&limit=200',
);
for (const build of builds) {
  // A build number is up to three dotted integers; this app uses the first alone.
  const number = Number.parseInt(build.attributes.version, 10);
  if (Number.isFinite(number)) highest = Math.max(highest, number);
}

console.log(`version=${plan.version}`);
console.log(`build=${nextBuildNumber(highest, minimum)}`);
console.log(`previous=${plan.previous ?? ''}`);
