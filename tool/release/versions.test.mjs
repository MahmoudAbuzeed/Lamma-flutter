import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  APPROVED_STATES,
  nextBuildNumber,
  nextVersion,
  notesFor,
  parseVersion,
  storeState,
} from './versions.mjs';

test('parseVersion reads one to three parts and refuses anything else', () => {
  assert.deepEqual(parseVersion('1.0'), [1, 0, 0]);
  assert.deepEqual(parseVersion('2'), [2, 0, 0]);
  assert.deepEqual(parseVersion(' 1.2.3 '), [1, 2, 3]);
  assert.equal(parseVersion('1.2.3.4'), null);
  assert.equal(parseVersion('1.0.0+5'), null);
  assert.equal(parseVersion(undefined), null);
});

test('nextVersion takes the patch after the newest approved version', () => {
  assert.deepEqual(nextVersion('1.0.0', ['1.0']), { version: '1.0.1', previous: '1.0.0' });
  assert.deepEqual(nextVersion('1.0.0', ['1.0.1', '1.0', '0.9.9']), {
    version: '1.0.2',
    previous: '1.0.1',
  });
});

test('nextVersion keeps a pubspec version raised above it', () => {
  assert.deepEqual(nextVersion('1.1.0', ['1.0']), { version: '1.1.0', previous: '1.0.0' });
  assert.deepEqual(nextVersion('1.0.1', ['1.0']), { version: '1.0.1', previous: '1.0.0' });
});

test('nextVersion before any approval is the pubspec version', () => {
  assert.deepEqual(nextVersion('1.0.0', []), { version: '1.0.0', previous: null });
});

test('nextVersion refuses a pubspec version that is not x.y.z', () => {
  assert.throws(() => nextVersion('one', []), /not x\.y\.z/);
});

test('nextBuildNumber is above the store and at least the run number', () => {
  assert.equal(nextBuildNumber(0, 57), 57);
  assert.equal(nextBuildNumber(80, 57), 81);
});

test('storeState prefers appVersionState', () => {
  assert.equal(storeState({ appVersionState: 'ACCEPTED', appStoreState: 'IN_REVIEW' }), 'ACCEPTED');
  assert.equal(storeState({ appStoreState: 'READY_FOR_SALE' }), 'READY_FOR_SALE');
  assert.ok(APPROVED_STATES.has('READY_FOR_SALE'));
  assert.ok(!APPROVED_STATES.has('WAITING_FOR_REVIEW'));
});

test('notesFor gives Arabic to every ar locale', () => {
  const notes = { ar: 'ع', en: 'e' };
  assert.equal(notesFor('ar-SA', notes), 'ع');
  assert.equal(notesFor('ar', notes), 'ع');
  assert.equal(notesFor('en-US', notes), 'e');
  assert.equal(notesFor('fr-FR', notes), 'e');
});
