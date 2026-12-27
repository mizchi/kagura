// Run against the distributable kit, outside the Kagura checkout.
import assert from 'node:assert/strict';
import {execFileSync, spawnSync} from 'node:child_process';
import {mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import test from 'node:test';
import {pathToFileURL} from 'node:url';

const root = resolve(import.meta.dirname, '../../..');
const kit = join(root, 'output/fx-builder-kit');
const pipeline = join(root, 'editor/asset-pipeline/pipeline.py');
const example = join(root, 'editor/asset-pipeline/example');
const read = (path: string) => JSON.parse(readFileSync(path, 'utf8'));

test('game factory, CLI and cue track agree, and a failed replacement keeps the last good recipe', async t => {
  const tmp = mkdtempSync(join(tmpdir(), 'kagura-fx-'));
  t.after(() => rmSync(tmp, {recursive: true, force: true}));
  const game = join(tmp, 'game');
  execFileSync(process.execPath, [join(root, 'cmd/kagura/main.ts'), 'new', game, '--web', '--factory', kit], {cwd: tmp});
  const run = (...args: string[]) => spawnSync(process.execPath, ['factory/run.ts', ...args], {cwd: game, encoding: 'utf8'});
  const current = () => read(join(game, 'factory-output.json'));
  const first = run();
  assert.equal(first.status, 0, first.stderr);
  const {project, effects} = current().artifacts;
  assert.ok(effects.url.startsWith('factory-assets/'));
  const recipe = read(join(game, 'public', effects.url));
  assert.deepEqual(project, read(join(example, 'builder/effect.fx.json')));
  const bytes = execFileSync('just', ['fx-builder-compile'], {
    cwd: root, input: JSON.stringify(project), encoding: 'utf8',
  });
  assert.equal(readFileSync(join(game, 'public', effects.url), 'utf8'), bytes.trim());

  const pack = execFileSync('python3', [pipeline, 'run', join(example, 'landing/pipeline.json'),
    'landing-fx', '--out', join(tmp, 'assets')], {cwd: tmp, encoding: 'utf8'}).trim();
  const member = (name: string) => JSON.parse(execFileSync('python3', [pipeline, 'read', pack, name], {encoding: 'utf8'}));
  assert.deepEqual(member('recipe.json'), recipe);
  const track = member('track.json');
  assert.equal(track.events.filter((e: {event: string}) => e.event === track.trigger).length, 6);

  const replacement = {contract: 'kagura.fx2d.recipe-file/1', steps: [
    {read: 'other.fx.json'}, {module: 'factory/fx-builder.mjs'},
  ]};
  writeFileSync(join(game, 'other.json'), JSON.stringify(replacement));
  const alternate = join(game, 'other.fx.json');
  const replace = () => run('--use', 'effects=other.json');
  project.layers[0].color = 0x123456;
  writeFileSync(alternate, JSON.stringify(project));
  const changed = replace();
  assert.equal(changed.status, 0, changed.stderr);
  const good = current();
  const published = join(game, 'public', good.artifacts.effects.url);
  assert.equal(read(published).layers[0].color, 0x123456);
  project.layers[0].frames = -1;
  writeFileSync(alternate, JSON.stringify(project));
  const rejected = replace();
  assert.notEqual(rejected.status, 0);
  assert.match(rejected.stderr, /レイヤー 1/);
  assert.deepEqual(current(), good);
  assert.equal(read(published).layers[0].color, 0x123456);
});

test('standalone and inline factory calls use the same contract and reject ambiguous inputs', async () => {
  const worker = await import(pathToFileURL(join(kit, 'factory/fx-builder.mjs')).href);
  const project = read(join(example, 'builder/effect.fx.json'));
  const request = {version: 1, contract: 'kagura.fx2d.recipe/1', previous: project, inputs: {}};
  const recipe = worker.compileFx(project);
  assert.equal(recipe.layers.length, project.layers.length);
  assert.deepEqual(worker.default(request).value, recipe);
  assert.throws(() => worker.default({...request, version: 2}), /version/);
  assert.throws(() => worker.default({...request, contract: 'impact/v1'}), /contract/);
  assert.throws(() => worker.default({...request, inputs: {project}}), /project/);
  assert.throws(() => worker.default({...request, previous: null}), /project/);
});
