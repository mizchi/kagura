import test from 'node:test';
import assert from 'node:assert/strict';
import {globSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync, readdirSync, rmSync, existsSync, statSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {tmpdir} from 'node:os';
import {spawnSync} from 'node:child_process';
import {gunzipSync} from 'node:zlib';
import {factoryFiles, parseCli, scaffoldFiles, starterFiles} from '../cmd/kagura/cli.generated.js';
import {linkedWorkspace, moduleClosure} from './link-project.ts';
import {createWebProject} from '../cmd/kagura/host.ts';
import {generatedSources, runtimeFiles, starterAssets} from '../cmd/kagura/generate.ts';
import {readModuleManifest} from './moon-mod-manifest.ts';

const root = resolve(import.meta.dirname, '..');
const runtime = Object.fromEntries(readdirSync(join(root, 'assets/web')).filter(name => name.endsWith('.js'))
  .map(name => [`runtime/${name}`, readFileSync(join(root, 'assets/web', name), 'utf8')]));

function embeddedString(source: string, name: string): string {
  const value = source.split(`let ${name} : String =`)[1].split('\n\n///|')[0];
  return [...value.matchAll(/"(?:\\.|[^"\\])*"/g)].map(match => JSON.parse(match[0])).join('');
}

test('embedded runtime uses a platform-neutral gzip header and preserves every file', () => {
  const source = generatedSources()['embedded_host_native.mbt'];
  const payload = embeddedString(source, 'runtime_payload');
  const compressed = Buffer.from(payload, 'base64');
  assert.equal(compressed[9], 255, 'gzip OS must not depend on the build platform');
  assert.equal(compressed.readUInt32LE(4), 0, 'gzip timestamp must be deterministic');
  assert.deepEqual(JSON.parse(gunzipSync(compressed).toString('utf8')), runtimeFiles());
  const starter = JSON.parse(embeddedString(source, 'starter_payload'));
  assert.deepEqual(Object.keys(starter), Object.keys(starterAssets()));
  for (const [name, bytes] of Object.entries(starterAssets())) {
    assert.ok(gunzipSync(Buffer.from(starter[name], 'base64')).equals(bytes), name);
  }
});

test('native installer embeds the current host, templates and browser distribution', () => {
  for (const [name, source] of Object.entries(generatedSources())) {
    assert.equal(readFileSync(join(root, 'cmd/kagura', name), 'utf8'), source, name);
    if (name === 'embedded_host_native.mbt') {
      assert.ok(source.split('\n').every(line => line.length < 8192), 'MoonBit source lines remain bounded');
      const script = embeddedString(source, 'node_host');
      assert.ok(Buffer.byteLength(script) < 128 * 1024, 'native host fits a Linux exec argument');
      const checked = spawnSync(process.execPath, ['--input-type=module', '--check'], {input: script, encoding: 'utf8'});
      assert.equal(checked.status, 0, checked.stderr);
    }
  }
});

test('new --web writes a released-dependency project without a checkout reference', t => {
  const temporary = mkdtempSync(join(tmpdir(), 'kagura-scaffold-'));
  t.after(() => rmSync(temporary, {recursive: true, force: true}));
  const destination = join(temporary, 'my-game');
  assert.deepEqual(JSON.parse(parseCli(['new', '--web'])), {ok: true, command: 'new', directory: '.', template: '2d', link: null});
  createWebProject(destination, JSON.parse(scaffoldFiles('my-game', '2d')), runtime);
  const manifest = readFileSync(join(destination, 'moon.mod'), 'utf8');
  assert.match(manifest, /username\/my_game/);
  assert.ok(manifest.includes(`mizchi/kagura_engine@${readModuleManifest(join(root, 'engine')).version}`));
  assert.equal(existsSync(join(destination, 'moon.work')), false);
  assert.ok(existsSync(join(destination, 'runtime/kagura-runtime.generated.js')));
  assert.match(readFileSync(join(destination, 'main.mbt'), 'utf8'), /@kit\.run/);
  assert.match(readFileSync(join(destination, 'vite.config.ts'), 'utf8'), /vite-plugin-moonbit/);
  for (const file of ['moon.mod', 'package.json', 'justfile', 'vite.config.ts', 'web.ts', 'kagura.json']) {
    assert.ok(!readFileSync(join(destination, file), 'utf8').includes(root));
  }
  writeFileSync(join(destination, 'keep.txt'), 'keep');
  assert.throws(() => createWebProject(destination, JSON.parse(scaffoldFiles('other', '2d')), runtime), /not empty/);
  assert.equal(readFileSync(join(destination, 'keep.txt'), 'utf8'), 'keep');
});

test('new --3d writes the character starter with its models', t => {
  const temporary = mkdtempSync(join(tmpdir(), 'kagura-scaffold-'));
  t.after(() => rmSync(temporary, {recursive: true, force: true}));
  const destination = join(temporary, 'my-game');
  assert.deepEqual(JSON.parse(parseCli(['new', '--3d'])), {ok: true, command: 'new', directory: '.', starter: true, link: null});
  createWebProject(destination, JSON.parse(starterFiles('my-game')), {...runtime, ...starterAssets()});
  for (const file of ['lesson.mbt', 'lesson_wbtest.mbt', 'playtests/lesson.json']) assert.ok(existsSync(join(destination, file)), file);
  const example = join(root, 'examples/demos-3d/character_starter');
  assert.equal(readFileSync(join(destination, 'game.mbt'), 'utf8'), readFileSync(join(example, 'game.mbt'), 'utf8'));
  const manifest = readFileSync(join(destination, 'moon.mod'), 'utf8');
  assert.match(manifest, /username\/my_game/);
  assert.ok(!/character_starter/.test(manifest + readFileSync(join(destination, 'main.mbt'), 'utf8')));
  assert.ok(manifest.includes(`mizchi/kagura_game@${readModuleManifest(join(root, 'game')).version}`));
  const characters = 'public/assets/characters';
  for (const {model} of JSON.parse(readFileSync(join(destination, characters, 'index.json'), 'utf8')).characters) {
    assert.ok(existsSync(join(destination, 'public', model)));
  }
  assert.ok(readFileSync(join(destination, characters, 'motions.glb')).equals(readFileSync(join(example, 'assets/characters/motions.glb'))));
  assert.match(readFileSync(join(destination, characters, 'LICENSE.txt'), 'utf8'), /CC0/);
  assert.deepEqual(JSON.parse(readFileSync(join(destination, 'public/assets/sounds/index.json'), 'utf8')), {version: 1, sounds: {}});
  assert.equal(JSON.parse(readFileSync(join(destination, 'playtests/knock-down.json'), 'utf8')).project, '..');
});

test('scaffolding accepts an empty current directory and rejects unsafe template paths before writing', t => {
  const temporary = mkdtempSync(join(tmpdir(), 'kagura-empty-'));
  t.after(() => rmSync(temporary, {recursive: true, force: true}));
  assert.throws(() => createWebProject(temporary, {'../escape.txt': 'bad'}, {}), /path/);
  assert.deepEqual(readdirSync(temporary), []);
  const inode = statSync(temporary).ino;
  createWebProject(temporary, JSON.parse(scaffoldFiles('game', '2d')), runtime);
  assert.equal(statSync(temporary).ino, inode, 'preserve the shell current directory');
  assert.ok(existsSync(join(temporary, 'moon.mod')));
});

test('a game kit can replace a production pipeline and publish its assets and dependent feedback together', t => {
  const dir = mkdtempSync(join(tmpdir(), 'kagura-kit-'));
  t.after(() => rmSync(dir, {recursive: true, force: true}));
  const kit = join(dir, 'kit'), game = join(dir, 'my-game');
  mkdirSync(join(kit, 'factory'), {recursive:true});
  function json(path: string, data: unknown) { writeFileSync(path, JSON.stringify(data)); }
  const model = {contract:'sprite/v1', steps:[{module:'factory/model.ts'}]};
  const recipe = {version:1, brief:'Catch the lantern', pipelines:{
    feedback:{use:'factory/feedback.json', contract:'text/v1'},
    modeling:{use:'factory/model.json', contract:'sprite/v1'},
  }};
  json(join(kit,'factory/recipe.json'), recipe);
  json(join(kit,'factory/model.json'), model);
  json(join(kit,'factory/feedback.json'), {contract:'text/v1', needs:['modeling'], steps:[{
    command:[process.execPath, '-e', "let s='';process.stdin.on('data',c=>s+=c).on('end',()=>console.log(JSON.stringify({value:JSON.parse(s).inputs.modeling.name})))"],
  }]});
  writeFileSync(join(kit,'factory/model.ts'), `
    import {writeFileSync} from 'node:fs';
    export default ({assetDir, assetBase}) => {
      writeFileSync(assetDir+'/sprite.bin', Buffer.from([0,255,1]));
      return {value:{name:'sun', file:assetBase+'sprite.bin'}, evidence:'model built'};
    };`);
  writeFileSync(join(kit,'title.txt.template'),'__PROJECT_NAME__');
  json(join(kit,'kit.json'), {version:1, files:['factory/recipe.json','factory/model.json','factory/feedback.json','factory/model.ts','title.txt.template']});
  const create = spawnSync(process.execPath, [join(root,'cmd/kagura/main.ts'),'new',game,'--web','--factory',kit], {encoding:'utf8'});
  assert.equal(create.status,0,create.stderr);
  assert.equal(readFileSync(join(game,'title.txt'),'utf8'),'my_game');
  assert.equal(existsSync(join(game,'factory/guard.ts')),false);
  const run = (...args: string[]) => spawnSync(process.execPath,['factory/run.ts',...args],{cwd:game,encoding:'utf8'});
  const current = () => JSON.parse(readFileSync(join(game,'factory-output.json'),'utf8'));
  const initial = run();
  assert.equal(initial.status,0, initial.stderr);
  assert.equal(current().artifacts.feedback, 'sun');
  assert.deepEqual(readFileSync(join(game,'public',current().artifacts.modeling.file)), Buffer.from([0,255,1]));
  json(join(game,'factory/night.json'), {name:'moon'});
  json(join(game,'factory/alternate.json'), {...model, steps:[{read:'factory/night.json'}]});
  const replace = run('--use','modeling=factory/alternate.json');
  assert.equal(replace.status,0,replace.stderr);
  const after = current();
  assert.deepEqual(after.artifacts,{modeling:{name:'moon'},feedback:'moon'});
  const failures: [definition: unknown, expected: RegExp][] = [
    [{...model, contract:'mesh/v1'}, /must produce/],
    [{...model, needs:['feedback']}, /cycle/],
    [{...model, needs:['missing']}, /Unknown pipeline/],
    [{...model, steps:[{command:[process.execPath,'-e','process.exit(2)']}]}, /modeling-1/],
  ];
  for (const [definition, expected] of failures) {
    json(join(game,'factory/alternate.json'), definition);
    const failure = run('--use','modeling=factory/alternate.json');
    assert.notEqual(failure.status,0);
    assert.match(failure.stderr,expected);
    assert.deepEqual(current(),after);
  }
});

test('factory kit files stay in the kit and a failed import leaves the destination absent', t => {
  const dir = mkdtempSync(join(tmpdir(), 'kagura-invalid-kit-'));
  t.after(() => rmSync(dir, {recursive:true, force:true}));
  writeFileSync(join(dir,'kit.json'),JSON.stringify({version:1, files:['../out.txt']}));
  const game = join(dir,'my-game');
  const r = spawnSync(process.execPath,[join(root,'cmd/kagura/main.ts'),'new',game,'--web','--factory',dir],{encoding:'utf8'});
  assert.equal(r.status,1);
  assert.match(r.stderr,/Invalid kit path/);
  assert.equal(existsSync(game),false);
});

test('each start brings its own game and nothing of the others', () => {
  const [flat, solid, factory] = [scaffoldFiles('game', '2d'), scaffoldFiles('game', '3d'), factoryFiles('game', 'guard')]
    .map(files => JSON.parse(files));
  const game = ['rules.mbt', 'main.mbt', 'game_wbtest.mbt', 'moon.pkg', 'AGENTS.md', 'CLAUDE.md'];
  for (const file of game) assert.ok(flat[file] && solid[file], file);
  assert.deepEqual(Object.keys(flat), Object.keys(solid));
  assert.match(solid['moon.pkg'], /playkit\/stage/);
  assert.doesNotMatch(flat['moon.pkg'], /playkit\/stage/);
  assert.match(factory['main.mbt'], /@engine\.run/);
  const starter = JSON.parse(starterFiles('game'));
  for (const file of ['main.mbt', 'game.mbt', 'moon.mod', 'README.md', 'index.html', 'web.ts', 'vite.config.ts']) assert.ok(starter[file], file);
  for (const file of ['rules.mbt', 'game_wbtest.mbt']) assert.equal(factory[file], undefined, file);
  for (const file of ['rules.mbt', 'CLAUDE.md']) assert.equal(starter[file], undefined, file);
  // Instructions for an agent fit what the project is built on, and all get the tools.
  for (const files of [flat, solid]) assert.match(files['AGENTS.md'], /@kit/);
  for (const files of [factory, starter]) assert.match(files['AGENTS.md'], /@inspection\.publish_state/);
  for (const files of [flat, solid, factory, starter]) assert.deepEqual(JSON.parse(files['.mcp.json']).mcpServers.kagura.args, ['mcp']);
  for (const files of [flat, solid, factory, starter]) assert.doesNotMatch(JSON.stringify(files), /__[A-Z_]+__/);
});

test('--link lists every module of the checkout that the game needs', () => {
  const manifest = JSON.parse(scaffoldFiles('game', '3d'))['moon.mod'];
  const members = linkedWorkspace(manifest).match(/"[^"]+"/g)!.map((text): string => JSON.parse(text));
  assert.equal(members[0], '.');
  for (const module of ['playkit', 'core', 'engine', 'engine/ui', 'game', 'platform_web/runtime_hooks']) {
    assert.ok(members.includes(join(root, module)), module);
  }
  // A member's own dependencies are members too, or the registry would answer.
  const names = members.slice(1).flatMap(path => {
    const {name, deps} = readModuleManifest(path);
    return [name, ...Object.keys(deps ?? {})];
  });
  assert.deepEqual(new Set(moduleClosure(names)), new Set(members.slice(1)));
});

/** `package path -> its public interface`, for the modules a scaffold depends on. */
function interfaces(manifest: string) {
  const found = new Map<string, string>();
  for (const directory of moduleClosure([...manifest.matchAll(/"([^"@\s]+)@/g)].map(match => match[1]))) {
    for (const file of globSync('**/pkg.generated.mbti', {cwd: directory})) {
      const text = readFileSync(join(directory, file), 'utf8');
      found.set(/^package "([^"]+)"/m.exec(text)![1], text);
    }
  }
  return found;
}

test('AGENTS.md names only packages and functions that exist', () => {
  const files = JSON.parse(scaffoldFiles('game', '3d'));
  const guide = files['AGENTS.md'];
  const packages = interfaces(files['moon.mod']);
  const [kit, stage, icons, testing] = ['', '/stage', '/icons', '/testing']
    .map(name => packages.get(`mizchi/kagura_playkit${name}`)!);
  const known = (text: string, pattern: RegExp, exists: (name: string) => boolean) => {
    const names = [...new Set([...text.matchAll(pattern)].map(match => match[1]))];
    assert.ok(names.length > 0, String(pattern));
    for (const name of names) assert.ok(exists(name), `${pattern}: ${name}`);
  };
  const member = (source: string, type: string) => (name: string) => new RegExp(`fn(\\[.*\\])? ${type}::${name}\\(`).test(source)
    || new RegExp(`struct ${type} \\{[^}]*^  ${name} :`, 'm').test(source);
  known(guide, /\bcanvas\.(\w+)/g, member(kit, 'Canvas'));
  known(guide, /\bframe\.(\w+)/g, member(kit, 'Frame'));
  known(guide, /\bfx\.(\w+)/g, member(kit, 'Fx'));
  known(guide, /\bboard\.(\w+)/g, member(kit, 'Board'));
  known(guide, /\breel\.(\w+)/g, member(kit, 'Reel'));
  known(guide, /\btrails\.(\w+)/g, member(kit, 'Trails'));
  known(guide, /\bnotice\.(\w+)/g, member(kit, 'Notice'));
  known(guide, /\bplay\.(\w+)\(/g, member(kit, 'Rehearsal'));
  known(guide, /\bcutscenes\.(\w+)/g, member(kit, 'Cutscenes'));
  known(guide, /\bcamera\.(\w+)/g, member(kit, 'Camera'));
  known(guide, /^  \.\.(\w+)\(/gm, member(packages.get('mizchi/kagura_core/cutscene')!, 'Cutscene'));
  known(guide, /@testing\.(\w+)/g, name => new RegExp(`fn(\\[.*\\])? ${name}\\(`).test(testing));
  known(guide, /@kit\.([a-z]\w*)/g, name => new RegExp(`(fn|fn\\[.*\\]|let) ${name}\\b`).test(kit));
  known(guide, /@kit\.([A-Z]\w*)/g, name => new RegExp(`(struct|type|enum|trait) ${name}\\b`).test(kit));
  known(guide, /(?<![@\w])stage\.(?!mesh`)([a-z]\w*)\(/g, member(stage, 'Stage'));
  known(guide, /\bview\.(\w+)/g, member(stage, 'View'));
  known(guide, /@stage\.([a-z]\w*)/g, name => stage.includes(`fn ${name}(`));
  const themes = [...guide.matchAll(/^\| `(\w+)` \| .+: .+ \|$/gm)].map(match => match[1]);
  assert.deepEqual(themes.sort(), [...kit.matchAll(/pub let (\w+) : Theme/g)].map(match => match[1]).filter(name => name !== 'standard').sort());
  const list = /`@icons\.<name>`:\n\n([a-z_\s]+)\n\n/.exec(guide)![1].trim().split(/\s+/);
  assert.deepEqual(list, [...icons.matchAll(/pub let (\w+)/g)].map(match => match[1]).filter(name => name !== 'all'));
  known(guide, /`(mizchi\/[\w/]+)`/g, name => packages.has(name));
  for (const row of guide.matchAll(/^\| [^|]+ \| `(mizchi\/[\w/]+)` \| (.+) \|$/gm)) {
    for (const [, type, method] of row[2].matchAll(/\b([A-Z]\w*)::(\w+)/g)) {
      const shown = packages.get(row[1])!;
      assert.ok(shown.includes(`fn ${type}::${method}(`) || new RegExp(`fn\\[.*\\] ${type}::${method}\\(`).test(shown), `${row[1]}: ${type}::${method}`);
    }
  }
});
