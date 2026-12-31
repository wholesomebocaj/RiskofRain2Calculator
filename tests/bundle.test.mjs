import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { bundle, fixtureText, OUT, FIXTURES } from '../tools/bundle-engine.mjs';

test('the iOS app has the current engine (run `npm run bundle` if this fails)', async () => {
  assert.ok(fs.readFileSync(OUT, 'utf8') === bundle(), 'engine.js is out of date');
  assert.ok(fs.readFileSync(FIXTURES, 'utf8') === await fixtureText(), 'fixtures.json is out of date');
});
