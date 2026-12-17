// Prints the release's What's New as one line of JSON, {"ar": "...", "en": "..."}.
//
//   node tool/release/release_notes.mjs [<previous version>]
//
// release_notes/ar.txt and release_notes/en.txt give a release its own text when they changed
// since the tag of the previous version (v<previous version>), so notes written for one release
// are not shown again with the next. A language whose file did not change gets the standard
// line in versions.mjs. Without a previous version or its tag, a file that exists is used.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';

import { fail } from './asc.mjs';
import { DEFAULT_NOTES, NOTES_LIMIT } from './versions.mjs';

const previous = process.argv[2] ?? '';
const tag = previous ? `v${previous}` : null;

const git = (...args) => {
  try {
    execFileSync('git', args, { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
};

const hasTag = tag !== null && git('rev-parse', '-q', '--verify', `refs/tags/${tag}`);

const notes = {};
for (const language of ['ar', 'en']) {
  const file = `release_notes/${language}.txt`;
  const own =
    existsSync(file) && (!hasTag || !git('diff', '--quiet', tag, 'HEAD', '--', file));
  const text = own ? readFileSync(file, 'utf8').trim() : DEFAULT_NOTES[language];
  if (!text) fail(`${file} is empty`);
  // Counted as Google Play counts: characters, not bytes.
  if ([...text].length > NOTES_LIMIT) {
    fail(`${file} has ${[...text].length} characters; Google Play takes ${NOTES_LIMIT}`);
  }
  notes[language] = text;
  console.error(`${language}: ${own ? file : 'the standard line'}`);
}

console.log(JSON.stringify(notes));
