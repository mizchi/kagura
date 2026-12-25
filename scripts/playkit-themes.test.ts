import assert from 'node:assert/strict';
import {existsSync, globSync, readFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import test from 'node:test';
import {REPO_ROOT} from './example-dirs.mjs';
import {parseMoonPkgImports} from './moon-boundary-utils.mjs';

const PLAYKIT = 'mizchi/kagura_playkit';

/** Games that draw every panel, window and button themselves, and with what. */
const OWN_DRAWING: Record<string, string> = {
  'examples/games/twentyfold': 'art.mbt',
};

const games = globSync('examples/games/*/moon.pkg', {cwd: REPO_ROOT})
  .filter(file => parseMoonPkgImports(readFileSync(join(REPO_ROOT, file), 'utf8'))
    .some((dep: {path: string}) => dep.path === PLAYKIT))
  .map(file => dirname(file))
  .sort();

function presetOf(game: string): string {
  const file = join(REPO_ROOT, game, 'theme.mbt');
  assert.ok(existsSync(file), `${game} needs a theme.mbt that picks its theme`);
  const source = readFileSync(file, 'utf8');
  assert.match(source, /with fn theme\(/, `${game} does not return its theme from Game::theme`);
  // Either a preset as it is or `{ ..@kit.<preset>, … }`.
  const preset = source.match(/let ui : @kit\.Theme = (?:\{\s*\.\.)?@kit\.(\w+)/)?.[1];
  return preset ?? `${game}'s own`;
}

test('every playkit game picks a theme that no other game uses', () => {
  assert.ok(games.length >= 10, `found only ${games.length} games on playkit`);
  const users = new Map<string, string>();
  for (const game of games.filter(name => !(name in OWN_DRAWING))) {
    const preset = presetOf(game);
    assert.notEqual(preset, 'standard', `${game} looks like a game that chose nothing`);
    assert.equal(users.get(preset), undefined, `${game} and ${users.get(preset)} both use ${preset}`);
    users.set(preset, game);
  }
});

test('a game that draws its own panels has no theme as well', () => {
  for (const [game, file] of Object.entries(OWN_DRAWING)) {
    assert.ok(games.includes(game), `${game} is not a playkit game any more`);
    assert.ok(existsSync(join(REPO_ROOT, game, file)), `${game}/${file}`);
    assert.ok(!existsSync(join(REPO_ROOT, game, 'theme.mbt')), `${game} has a theme now, take it off the list`);
  }
});
