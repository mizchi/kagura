import assert from 'node:assert/strict';
import { existsSync, globSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import test from 'node:test';

import { REPO_ROOT } from './example-dirs.mjs';
import { parseMoonPkgImports } from './moon-boundary-utils.mjs';

const PLAYKIT = 'mizchi/kagura_playkit';

const games = globSync('examples/games/*/moon.pkg', { cwd: REPO_ROOT })
  .filter(file => parseMoonPkgImports(readFileSync(join(REPO_ROOT, file), 'utf8'))
    .some(dep => dep.path === PLAYKIT))
  .map(dirname)
  .sort();

const presetOf = dir => {
  const file = join(REPO_ROOT, dir, 'theme.mbt');
  assert.ok(existsSync(file), `${dir} needs a theme.mbt that picks its theme`);
  const source = readFileSync(file, 'utf8');
  assert.match(source, /with fn theme\(/, `${dir} does not return its theme from Game::theme`);
  // Either a preset as it is or `{ ..@kit.<preset>, … }`.
  const preset = source.match(/let ui : @kit\.Theme = (?:\{\s*\.\.)?@kit\.(\w+)/)?.[1];
  return preset ?? `${dir}'s own`;
};

test('every playkit game picks a theme that no other game uses', () => {
  assert.ok(games.length >= 9, `found only ${games.length} games on playkit`);
  const users = new Map();
  for (const dir of games) {
    const preset = presetOf(dir);
    assert.notEqual(preset, 'standard', `${dir} looks like a game that chose nothing`);
    assert.equal(users.get(preset), undefined, `${dir} and ${users.get(preset)} both use ${preset}`);
    users.set(preset, dir);
  }
});
