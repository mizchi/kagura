// `kagura play` and `kagura mcp` against a game written in plain JavaScript and
// a stand-in for moon, so this runs without the MoonBit toolchain.
import test, {type TestContext} from 'node:test';
import assert from 'node:assert/strict';
import {spawn, spawnSync} from 'node:child_process';
import {chmodSync, cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync} from 'node:fs';
import {createInterface} from 'node:readline';
import {tmpdir} from 'node:os';
import {delimiter, join, resolve} from 'node:path';
import {readModuleManifest} from './moon-mod-manifest.ts';
import {webRuntimeSourceHash} from './web-runtime-source.ts';
import {startSession} from '../cmd/kagura/play/session.ts';
import {compilerErrors} from '../cmd/kagura/play/build-game.ts';
import {outputsOf} from '../cmd/kagura/play/storyboard.ts';

const root = resolve(import.meta.dirname, '..');
const cli = join(root, 'cmd/kagura/main.ts');

// Uses everything that differs between two runs of an ordinary page.
const GAME = `
const state = {x: 0, clicks: 0, luck: [Math.random(), crypto.getRandomValues(new Uint32Array(1))[0]], day: Date.now(), beats: 0, level: null, saved: localStorage.getItem('best')};
localStorage.setItem('best', '9');
setInterval(() => { state.beats += 1; }, 100);
fetch('assets/level.json').then(r => r.json()).then(level => { state.level = level.name; });
fetch('../secret.txt').then(r => { state.secret = r.status; });
fetch('/models/hero.txt').then(r => r.text()).then(name => { state.hero = name; });
fetch('https://example.com/').catch(error => { console.warn(error.message); });
const read = path => { const bytes = globalThis.__kaguraHeadless.read_file(path); return bytes && new TextDecoder().decode(bytes); };
state.read = JSON.parse(read('assets/level.json')).name;
state.outside = [read('../secret.txt'), read('assets/link.txt')];
let ticks = 0;
const {width = 320, height = 200} = globalThis.__kaguraHeadless;
globalThis.__kaguraHeadlessViewport = {width, height};
globalThis.kaguraGame = {snapshot: () => ({...state, now: performance.now()})};
function step({keys, mouse_buttons, cursor_x}) {
  ticks += 1;
  if (keys.includes(39)) state.x += 1;
  if (keys.includes(67)) throw new Error('the player fell out of the world');
  if (keys.includes(76)) for (;;) ;
  if (mouse_buttons.length && cursor_x === 60) state.clicks += 1;
  if (ticks % 2) console.log('odd tick');
  globalThis.__kaguraUISnapshot = {json: JSON.stringify({screen: {width, height}, nodes: [
    {id: 'go', path: 'root>go', role: 'button', text: 'Go', left: 10, top: 10, width: 100, height: 20, z: 1, visible: true, focusable: true,
     hit: {left: 10, top: 10, width: 100, height: 20}}]})};
  return !keys.includes(81);
}
step({keys: [], mouse_buttons: [], cursor_x: -1});
globalThis.__kaguraHeadlessSession = {apiVersion: 1, step, ticks: () => ticks,
  render: () => ({width, height, png: new Uint8Array([137, 80, 78, 71, state.x & 255]), skipped_commands: 3, drawn_triangles: 1})};
`;

const MOON = `#!/usr/bin/env node
const {copyFileSync, existsSync, mkdirSync} = require('node:fs');
if (process.argv.includes('build')) {
  if (existsSync('broken')) {
    console.error('Warning: [0002]\\n  unused variable\\nError: [4014]\\n  Type Mismatch in main.mbt');
    process.exit(1);
  }
  mkdirSync('_build/js/debug/build', {recursive: true});
  copyFileSync('source.js', '_build/js/debug/build/game.js');
}
`;

function fixture(t: TestContext) {
  const directory = realpathSync(mkdtempSync(join(tmpdir(), 'kagura play 日本語 ')));
  t.after(() => rmSync(directory, {recursive: true, force: true}));
  const project = join(directory, 'game'), bin = join(directory, 'bin');
  mkdirSync(join(project, 'assets'), {recursive: true});
  mkdirSync(bin);
  writeFileSync(join(directory, 'secret.txt'), 'secret');
  writeFileSync(join(project, 'moon.mod'), 'name = "test/game"\n');
  writeFileSync(join(project, 'moon.pkg'), 'pkgtype(kind: "executable")\n');
  writeFileSync(join(project, 'source.js'), GAME);
  writeFileSync(join(project, 'assets/level.json'), '{"name": "cave"}');
  symlinkSync('../../secret.txt', join(project, 'assets/link.txt'));
  mkdirSync(join(project, 'public/models'), {recursive: true});
  writeFileSync(join(project, 'public/models/hero.txt'), 'knight');
  writeFileSync(join(bin, 'moon'), MOON);
  chmodSync(join(bin, 'moon'), 0o755);
  const env = {...process.env, PATH: bin + delimiter + process.env.PATH};
  const play = (...args: string[]) => {
    const result = spawnSync(process.execPath, [cli, 'play', ...args], {cwd: project, env, encoding: 'utf8'});
    return {status: result.status, text: result.stdout + result.stderr, json: () => JSON.parse(result.stdout)};
  };
  return {directory, project, env, play};
}

test('the generated logic matches its MoonBit sources', () => {
  const hash = webRuntimeSourceHash({moduleDir: '.', moduleName: readModuleManifest(root).name, package: 'cmd/playtest'});
  assert.ok(readFileSync(join(root, 'cmd/playtest/playtest.generated.js'), 'utf8').includes(`Source SHA-256: ${hash}`));
});

test('play shows the game, runs a script and reports what changed', t => {
  const {play, project} = fixture(t);
  const shown = play();
  assert.equal(shown.status, 0, shown.text);
  assert.match(shown.text, /go button "Go" at 60,20/);
  assert.match(shown.text, /"level":"cave"/, 'the game reads its own files');
  assert.match(shown.text, /"read":"cave"/, 'also at once, without a promise');
  assert.match(shown.text, /"outside":\[null,null\]/, 'and none outside its directory, by a link either');
  assert.match(shown.text, /"hero":"knight"/, 'also those the dev server serves from public');
  assert.match(shown.text, /"secret":404/, 'but none outside its directory');

  const report = play('.', 'click Go', 'hold right 5', 'expect state x == 5', '--json', '--screenshot', 'out/frame.png');
  assert.equal(report.status, 0, report.text);
  assert.ok(report.json().changes.includes('state clicks: 0 -> 1'), report.text);
  assert.ok(report.json().changes.includes('state x: 0 -> 5'));
  assert.ok(report.json().log.includes('odd tick (x4)'), report.text);
  assert.ok(report.json().messages.some((line: string) => /3 3D draw commands are missing/.test(line)));
  assert.equal(readFileSync(join(project, 'out/frame.png'))[4], 5);

  const failed = play('.', 'key right', 'expect state x == 9', 'key right');
  assert.equal(failed.status, 1);
  assert.match(failed.text, /line 2: expect state x == 9\n\s+state x is 1/);
  assert.equal(play('.', '--file', 'x.json').status, 2);
});

test('a script takes pictures, and one more where it stopped', t => {
  const {play, project} = fixture(t);
  // The first line says what to do, so it cannot be a project.
  const taken = play('hold right 2', 'shot shots/two.png', 'hold right 1', 'shot shots/three.png');
  assert.equal(taken.status, 0, taken.text);
  assert.match(taken.text, /pictures:\n\s+shots\/two\.png, tick 4\n\s+shots\/three\.png, tick 6\n/);
  assert.match(taken.text, /3 3D draw commands are missing/);
  assert.deepEqual(['two', 'three'].map(name => readFileSync(join(project, `shots/${name}.png`))[4]), [2, 3]);
  assert.equal(existsSync(join(project, 'output/stopped.png')), false);

  const stopped = play('shot shots/one.png', 'hold right 1', 'expect state x == 9');
  assert.equal(stopped.status, 1);
  assert.match(stopped.text, /output\/stopped\.png, where it stopped/);
  assert.equal(readFileSync(join(project, 'output/stopped.png'))[4], 1);
});

// The scene of a playkit game or of one that publishes its director.
const SCENE = `
const scene = [[1, 1, 'カット1の台詞'], [2, 3, '']];
let page = -1, shown = 0;
const cutscene = () => {
  if (page < 0 || page >= scene.length) return {playing: false};
  const [shot, step, line] = scene[page];
  return {playing: true, id: 'gate', shot, step, ...(line ? {by: '門番', line, waits: true} : {}), still: shown === 4};
};
const turn = keys => {
  shown += 1;
  if (page < 0 ? keys.includes(70) : scene[page]?.[2] ? shown > 4 && keys.includes(13) : shown > 6) { page += 1; shown = 0; }
};
`;
const withScene = (stand_ins: string[]) => SCENE + GAME
  .replace('({...state,', `({...state, cutscene: cutscene(), stand_ins: ${JSON.stringify(stand_ins)},`)
  .replace('ticks += 1;', 'ticks += 1; turn(keys);');

test('a storyboard is written as pictures and a page, and stands beside an earlier one', t => {
  const {project, play} = fixture(t);
  writeFileSync(join(project, 'source.js'), withScene(['guard']));
  const first = play('key f', 'storyboard boards/before');
  assert.equal(first.status, 0, first.text);
  assert.match(first.text, /storyboard in boards\/before, 2 pictures:\n\s+boards\/before\/01\.png: gate shot 1, .* 門番: カット1の台詞\n/);
  assert.match(first.text, /saved the storyboard as a page to boards\/before\/index\.html/);
  assert.doesNotMatch(first.text, /^pictures:/m);
  const kept = JSON.parse(readFileSync(join(project, 'boards/before/storyboard.json'), 'utf8'));
  assert.deepEqual(kept.panels.map((panel: {picture: string}) => panel.picture), ['01.png', '02.png']);

  // What is left of a longer storyboard goes, and nothing else.
  mkdirSync(join(project, 'boards/after'));
  for (const name of ['03.png', 'mine.png']) writeFileSync(join(project, 'boards/after', name), 'old');
  const old = JSON.stringify({stand_ins: [], panels: [{picture: '03.png'}]});
  writeFileSync(join(project, 'boards/after/storyboard.json'), old);
  writeFileSync(join(project, 'source.js'), withScene([]));
  const second = play('hold right 2', 'key f', 'storyboard boards/after beside boards/before');
  assert.equal(second.status, 0, second.text);
  assert.deepEqual(['01.png', '02.png', '03.png', 'mine.png'].map(name => existsSync(join(project, 'boards/after', name))), [true, true, false, true]);
  const page = readFileSync(join(project, 'boards/after/index.html'), 'utf8');
  assert.match(page, /まだ仮のもの: なし<br>前は仮だったもの: <span class="tag">guard</);
  assert.equal(page.match(/<img src="data:image\/png;base64,/g)?.length, 4);

  // One that cannot be read leaves what is there alone, and so does one that would delete another file.
  // Nor does the page take in anything but pictures from the folder itself.
  mkdirSync(join(project, 'boards/bad'));
  writeFileSync(join(project, 'boards/bad/01.png'), readFileSync(join(project, 'boards/before/01.png')));
  writeFileSync(join(project, 'boards/bad/02.png'), 'no picture');
  symlinkSync('../before/01.png', join(project, 'boards/bad/03.png'));
  const [good] = kept.panels;
  for (const [panel, message] of [
    [{picture: '01.png'}, /cannot read the storyboard/], [{...good, picture: '../../moon.mod'}, /names a picture that is not one/],
    [{...good, picture: '02.png'}, /02\.png is not a picture/], [{...good, picture: '03.png'}, /03\.png is not a picture/],
  ] as const) {
    writeFileSync(join(project, 'boards/bad/storyboard.json'), JSON.stringify({stand_ins: [], panels: [panel]}));
    const failed = play('key f', 'storyboard boards/after beside boards/bad');
    assert.equal(failed.status, 1, failed.text);
    assert.match(failed.text, message);
    assert.equal(readFileSync(join(project, 'boards/after/index.html'), 'utf8'), page);
  }

  // Beside itself, however it is written: what was there before.
  const again = play('key f', 'storyboard boards/before beside ./boards//before/');
  assert.equal(again.status, 0, again.text);
  assert.match(readFileSync(join(project, 'boards/before/index.html'), 'utf8'), /前は仮だったもの: <span class="tag">guard</);

  const alone = play('key f', 'storyboard boards/alone beside boards/none');
  assert.equal(alone.status, 0, alone.text);
  assert.match(alone.text, /boards\/none has no storyboard to show next to it/);

  // One that is not finished leaves the last one as it was.
  const files = ['01.png', '02.png', 'index.html', 'storyboard.json'];
  const contents = () => files.map(name => readFileSync(join(project, 'boards/before', name), 'latin1'));
  const complete = contents();
  assert.deepEqual(readdirSync(join(project, 'boards/before')).sort(), files);
  const quiet = play('storyboard boards/before');
  assert.equal(quiet.status, 1);
  assert.match(quiet.text, /no scene began within 600 ticks/);
  writeFileSync(join(project, 'source.js'), withScene([]).replace('shown === 4', 'shown >= 4').replace('shown > 4 && keys', 'false && keys'));
  const stuck = play('hold right 9', 'key f', 'storyboard boards/before');
  assert.equal(stuck.status, 1);
  assert.match(stuck.text, /Enter does not turn the page/);
  assert.match(stuck.text, /storyboard for boards\/before, stopped after 1 pictures and not written:/);
  assert.deepEqual(contents(), complete);
});

test('a page in a browser gets only the files that the script writes', () => {
  const outputs = outputsOf(['click start', 'shot a.png', 'storyboard boards/new beside boards/old']);
  assert.deepEqual(['a.png', 'b.png', 'boards/new/01.png'].map(outputs.isShot), [true, false, false]);
  assert.deepEqual(['boards/new/01.png', 'boards/new/../01.png', 'boards/new/x.png', 'boards/old/01.png', 'a.png'].map(outputs.isPanel),
    [true, false, false, false, false]);
  const board = (folder: string, beside: string) => outputs.isStoryboard({folder, beside, complete: true, stand_ins: [], panels: []});
  assert.deepEqual([board('boards/new', 'boards/old'), board('boards/new', '/etc'), board('/etc', 'boards/old')], [true, false, false]);
});

test('saved data comes from a file and goes back into it', t => {
  const {play, project} = fixture(t);
  writeFileSync(join(project, 'saves.json'), '{"best": "7", "other": "x"}');
  const read = play('--store', 'saves.json', '--observe', 'state:saved');
  assert.match(read.text, /state saved: "7"/);
  assert.deepEqual(JSON.parse(readFileSync(join(project, 'saves.json'), 'utf8')), {best: '9', other: 'x'});
  writeFileSync(join(project, 'saves.json'), '{"best": 7}');
  assert.match(play('--store', 'saves.json').text, /values are strings/);
});

test('time, chance and saved data are the same in every run, and follow the seed', t => {
  const {play} = fixture(t);
  const state = (...args: string[]) => play('.', 'wait 60', '--observe', 'state', '--json', ...args).json().observation;
  const first = state();
  assert.equal(state(), first);
  assert.match(first, /"beats":10,/, 'timers follow the ticks');
  assert.match(first, /"saved":null/);
  assert.match(first, /"now":1000\b/);
  assert.notEqual(state('--seed', '2'), first);
});

test('a saved playtest passes until the game changes', t => {
  const {play, project} = fixture(t);
  const saved = play('.', 'click go', 'hold right 5', 'expect state x >= 5', '--save', 'tests/walk.json');
  assert.match(saved.text, /a second run ended with the same frame and state/);
  const file = JSON.parse(readFileSync(join(project, 'tests/walk.json'), 'utf8'));
  assert.equal(file.project, '..');
  assert.deepEqual(file.script, ['click go', 'hold right 5', 'expect state x >= 5']);
  assert.equal(play('--file', 'tests/walk.json', '--exact').status, 0);

  writeFileSync(join(project, 'source.js'), GAME.replace('state.x += 1', 'state.x += 2'));
  assert.equal(play('--file', 'tests/walk.json').status, 0, 'the checks still hold');
  const exact = play('--file', 'tests/walk.json', '--exact');
  assert.equal(exact.status, 1);
  assert.match(exact.text, /the final frame or state is not what was saved/);
  writeFileSync(join(project, 'source.js'), GAME.replace('state.x += 1', ''));
  assert.match(play('--file', 'tests/walk.json').text, /line 3: expect state x >= 5/);
  writeFileSync(join(project, 'notes.json'), '{}');
  assert.match(play('.', 'wait 1', '--save', 'notes.json').text, /exists and is not a playtest/);
});

test('a crash, a stopped game, an endless loop and a failed build are told apart', async t => {
  const {play, project} = fixture(t);
  const crash = play('.', 'wait 3', 'key c', 'wait 1');
  assert.equal(crash.status, 1);
  assert.match(crash.text, /line 2: key c\n\s+Error: the player fell out of the world\n\s+at .*step/);
  assert.match(play('.', 'key q', 'wait 5').text, /the game stopped its own loop/);

  const session = await startSession({bundle: join(project, '_build/js/debug/build/game.js'), directory: project, replyLimit: 5});
  await assert.rejects(session.act(['key l'], 0.2), /did not answer for 5.2 seconds. It may be in an endless loop/);
  await assert.rejects(session.act(['wait 1']), /endless loop/);

  writeFileSync(join(project, 'source.js'), 'globalThis.__kaguraHeadlessFrame = {};');
  assert.match(play().text, /Kagura version without playtest sessions/);
  writeFileSync(join(project, 'source.js'), 'Promise.reject(new Error("no save slot"));');
  assert.match(play().text, /failed before it called @engine.run\n\s+error: Error: no save slot/);
  writeFileSync(join(project, 'broken'), '');
  const broken = play();
  assert.equal(broken.status, 1);
  assert.match(broken.text, /the build failed\nError: \[4014\]\n\s+Type Mismatch/);
  assert.doesNotMatch(broken.text, /unused variable/);
  assert.equal(compilerErrors('something else went wrong'), 'something else went wrong');
});

type Content = {type: 'text'; text: string} | {type: 'image'; data: string; mimeType: string};
/** The parts of a reply that the tests look at. */
interface Reply {
  id: number;
  result: {isError: boolean; content: Content[]; resultType?: string; protocolVersion?: string; serverInfo: {version: string}};
}

/** The least an MCP client does. */
function connect(t: TestContext, {cwd, env}: {cwd: string; env: NodeJS.ProcessEnv}) {
  const server = spawn(process.execPath, [cli, 'mcp'], {cwd, env, stdio: ['pipe', 'pipe', 'inherit']});
  t.after(() => server.kill());
  const waiting = new Map<number, (reply: Reply) => void>();
  let nextId = 1;
  createInterface({input: server.stdout}).on('line', line => {
    const message: Reply = JSON.parse(line);
    waiting.get(message.id)?.(message);
    waiting.delete(message.id);
  });
  const meta = {'io.modelcontextprotocol/protocolVersion': '2026-07-28', 'io.modelcontextprotocol/clientCapabilities': {}};
  const send = (message: object) => server.stdin.write(JSON.stringify({jsonrpc: '2.0', ...message}) + '\n');
  const request = (method: string, params: object = {}) => {
    const id = nextId++;
    send({id, method, params: {_meta: meta, ...params}});
    return Object.assign(new Promise<Reply>(resolve => waiting.set(id, resolve)), {id});
  };
  return {
    server, send, request,
    async call(name: string, values: object = {}) {
      const {result} = await request('tools/call', {name, arguments: values});
      const image = result.content.find(item => item.type === 'image');
      return {failed: result.isError, text: result.content.find(item => item.type === 'text')!.text,
        mimeType: image?.mimeType, image: Buffer.from(image?.data ?? '', 'base64')};
    },
  };
}

test('mcp plays, rebuilds to the same moment, saves and runs a playtest', async t => {
  const {project, env} = fixture(t);
  const {call, server} = connect(t, {cwd: project, env});
  const started = await call('play_start');
  assert.match(started.text, /^session s1: game, 320x200, seed 1\n/);
  assert.match(started.text, /A playtest has no network/);
  const acted = await call('play_act', {session: 's1', script: ['click go', 'hold right 5'], screenshot: true});
  assert.equal(acted.failed, false, acted.text);
  assert.equal(acted.mimeType, 'image/png');
  assert.equal(acted.image[4], 5);
  assert.match((await call('play_observe', {session: 's1', source: 'state', path: 'x'})).text, /state x: 5/);
  const shot = await call('play_act', {session: 's1', script: ['shot here.png']});
  assert.match(shot.text, /here\.png, tick 9/);
  assert.equal(shot.image[4], 5);
  assert.equal(existsSync(join(project, 'here.png')), false);

  writeFileSync(join(project, 'source.js'), GAME.replace('state.x += 1', 'state.x += 3'));
  const reloaded = await call('play_reload', {session: 's1'});
  assert.match(reloaded.text, /played 2 lines again\nok, now at tick 9\n[^]*frame differs\nchanged:\n\s+state x: 5 -> 15$/);
  writeFileSync(join(project, 'broken'), '');
  assert.match((await call('play_reload', {session: 's1'})).text, /Type Mismatch/);
  rmSync(join(project, 'broken'));
  assert.match((await call('play_observe', {session: 's1', source: 'state', path: 'x'})).text, /state x: 15/, 'a failed build keeps the session');

  assert.equal((await call('play_act', {session: 's1', script: ['expect state x == 15']})).failed, false);
  assert.match((await call('play_save', {session: 's1', path: '../outside.json'})).text, /is outside/);
  assert.equal(existsSync(join(project, '../outside.json')), false);
  assert.match((await call('play_save', {session: 's1', path: 'tests/walk.json'})).text, /saved 3 lines/);
  assert.match((await call('play_run', {path: 'tests/walk.json', exact: true})).text, /^passed/);
  cpSync(join(project, 'tests/walk.json'), join(project, 'elsewhere.json'));
  assert.match((await call('play_run', {path: 'elsewhere.json'})).text, /is outside/, 'the project it names has to be inside too');
  assert.match((await call('play_start', {project: '..'})).text, /No MoonBit project|is outside/);

  await call('play_stop', {session: 's1'});
  assert.match((await call('play_act', {session: 's1', script: ['wait 1']})).text, /no session s1/);
  server.stdin.end();
  assert.equal(await new Promise(resolve => server.on('close', resolve)), 0);
});

test('mcp stops a cancelled script and answers an older client', async t => {
  const {project, env} = fixture(t);
  const {call, request, send} = connect(t, {cwd: project, env});
  await call('play_start');
  let answered = false;
  const long = request('tools/call', {name: 'play_act', arguments: {session: 's1', script: [...Array(20).fill('wait 36000'), 'key right']}});
  long.then(() => { answered = true; });
  await new Promise(resolve => setTimeout(resolve, 100));
  send({method: 'notifications/cancelled', params: {requestId: long.id}});
  const next = await call('play_observe', {session: 's1', source: 'state'});
  assert.equal(answered, false);
  assert.match(next.text, /"x":0/);
  const ticks = Number(/"now":([\d.]+)/.exec(next.text)![1]) * 60 / 1000;
  assert.ok(ticks > 0 && ticks < 20 * 36000, `stopped after ${ticks} ticks`);

  const opened = await request('initialize', {_meta: undefined, protocolVersion: '2025-06-18', capabilities: {}, clientInfo: {name: 'old', version: '1'}});
  assert.equal(opened.result.protocolVersion, '2025-06-18');
  assert.equal(opened.result.serverInfo.version, readModuleManifest(root).version);
  const {result} = await request('tools/call', {_meta: undefined, name: 'play_act', arguments: {session: 's1', script: ['key right']}});
  assert.equal(result.resultType, undefined);
  assert.match(JSON.stringify(result.content), /state x: 0 -> 1/);
});
