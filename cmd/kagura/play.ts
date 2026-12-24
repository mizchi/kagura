// `kagura play`: play a playkit game from a script and look at the result.
import {spawn, spawnSync} from 'node:child_process';
import {createServer, type AddressInfo} from 'node:net';
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {basename, dirname, extname, join, relative, resolve} from 'node:path';
import {renderHeadlessFrame} from '../../assets/web/kagura-headless-frame.js';
import {captureGameFrame, openGamePage} from './browser.ts';
import type {Shot} from './globals.d.ts';

export interface PlayOptions {
  lines: string[];
  seed: number;
  /** The moment to begin at, by the name that the game knows. */
  start: string | null;
  /** A file with saved data to begin with and to write back. */
  store: string | null;
  browser: boolean;
  url: string | null;
  build: boolean;
}

/** Notices about dependencies, which say nothing about the game. */
const NOISE = /^Warning: (Legacy stdin JSON|Dependency )|^\s*required through /;
const DEFAULT_SHOT = 'shot output/play.png';

/** Compile for JS and return the bundle that runs the game. */
export function buildBundle(project: string, {build = true}: {build?: boolean} = {}): string {
  if (build) {
    const result = spawnSync('moon', ['build', '--target', 'js'], {cwd: project, encoding: 'utf8'});
    if (result.error) throw result.error;
    if (result.status !== 0) {
      const lines = `${result.stdout}${result.stderr}`.split('\n').filter(line => !NOISE.test(line));
      throw new Error(`moon build failed in ${project}\n${lines.join('\n')}`.trimEnd());
    }
  }
  const manifest = readFileSync(join(project, 'moon.mod'), 'utf8');
  const name = /^name\s*=\s*"([^"]+)"/m.exec(manifest)?.[1];
  if (!name) throw new Error(`No module name in ${join(project, 'moon.mod')}`);
  const file = `${basename(name)}.js`;
  // A module inside a workspace is built under its full name.
  const found = [join(name, file), file].map(path => join(project, '_build/js/debug/build', path)).find(existsSync);
  if (!found) throw new Error(`No JavaScript build of ${name}. Is main.mbt in ${project}?`);
  return found;
}

/** `Coin x3, Win` */
function tally(names: string[]) {
  const counts = new Map<string, number>();
  for (const name of names) counts.set(name, (counts.get(name) ?? 0) + 1);
  return [...counts].map(([name, count]) => count > 1 ? `${name} x${count}` : name).join(', ');
}

function report(shot: Shot, path: string) {
  const {texts, spots, problems} = shot.look;
  const buttons = spots.filter(spot => spot.button).map(spot => spot.id + (spot.enabled ? '' : ' (disabled)'));
  const areas = spots.filter(spot => !spot.button).map(spot => spot.id);
  const several = areas.length > 8 ? [...areas.slice(0, 8), `… ${areas.length} in all`] : areas;
  console.log(`${path}  (step ${shot.tick})`);
  const said = texts.map(text => text.replaceAll('\n', ' ').trim()).filter(Boolean);
  if (said.length) console.log(`  texts:   ${said.join(' | ')}`);
  if (buttons.length) console.log(`  buttons: ${buttons.join(', ')}`);
  if (several.length) console.log(`  areas:   ${several.join(', ')}`);
  if (shot.heard.length) console.log(`  sounds:  ${tally(shot.heard)}`);
  console.log(`  state:   ${JSON.stringify(shot.state)}`);
  for (const problem of problems) console.log(`  problem: ${problem}`);
}

function writeShot(file: string, png: Uint8Array, ui?: string) {
  const path = resolve(file);
  mkdirSync(dirname(path), {recursive: true});
  writeFileSync(path, png);
  if (ui) writeFileSync(path.slice(0, path.length - extname(path).length) + '.snapshot.json', ui);
  const near = relative(process.cwd(), path);
  return near.startsWith('..') ? path : near;
}

function finish(errors: string[]) {
  for (const message of errors) console.error(`script: ${message}`);
  return errors.length ? 1 : 0;
}

/** Without a browser: the CPU draws, and the clock runs as fast as it can. */
async function playHeadless(project: string, {lines, seed, start, store, build}: PlayOptions) {
  const bundle = buildBundle(project, {build});
  Object.assign(globalThis, {
    __playkitScript: lines, __playkitSeed: seed, __playkitStart: start ?? '', __playkitErrors: [], __playkitShots: [],
    __playkitStore: store && existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {},
  });
  await renderHeadlessFrame(bundle, {frames: lines.length});
  if (!globalThis.playkit) throw new Error('kagura play needs a game started with @kit.run from mizchi/kagura_playkit');
  for (const shot of globalThis.__playkitShots) report(shot, writeShot(shot.file, shot.png, shot.ui));
  if (store) writeFileSync(store, JSON.stringify(globalThis.__playkitStore, null, 1) + '\n');
  return finish(globalThis.__playkitErrors);
}

function freePort() {
  return new Promise<number>((done, failed) => {
    const server = createServer().once('error', failed);
    server.listen(0, '127.0.0.1', () => {
      const {port} = server.address() as AddressInfo;
      server.close(() => done(port));
    });
  });
}

/** Serve the project for as long as `use` runs. */
async function withServer<Result>(project: string, use: (url: string) => Promise<Result>): Promise<Result> {
  const vite = join(project, 'node_modules/vite/bin/vite.js');
  if (!existsSync(vite)) throw new Error(`Run pnpm install in ${project} first.`);
  const port = await freePort();
  const server = spawn(process.execPath, [vite, '--host', '127.0.0.1', '--port', String(port), '--strictPort'],
    {cwd: project, stdio: ['ignore', 'pipe', 'pipe']});
  let output = '', closed = false;
  server.stdout.on('data', text => { output += text; });
  server.stderr.on('data', text => { output += text; });
  server.once('close', () => { closed = true; });
  try {
    const url = `http://127.0.0.1:${port}/`;
    for (let tries = 0; ; tries++) {
      if (await fetch(url).then(reply => reply.ok, () => false)) break;
      if (closed || tries > 600) throw new Error(`The dev server did not start\n${output}`.trimEnd());
      await new Promise(done => setTimeout(done, 100));
    }
    return await use(url);
  } finally { server.kill(); }
}

/** In Chromium: WebGPU draws, and the page's clock waits for the script. */
async function playPage(url: string, project: string, {lines, seed, start, store}: PlayOptions) {
  const target = new URL(url);
  target.searchParams.set('seed', String(seed));
  if (start) target.searchParams.set('start', start);
  const saves = store && existsSync(store) ? JSON.parse(readFileSync(store, 'utf8')) : {};
  return openGamePage({url: target.href, dependencyRoot: project, storage: saves}, async (page, problems) => {
    await page.waitForFunction(() => globalThis.playkit != null);
    // Lines in a row run in one call, with no picture drawn between them. The
    // answer is the line that failed and why.
    const play = (lines: string[]) => page.evaluate(lines => {
      for (const line of lines) {
        const problem = globalThis.playkit!.play(line);
        if (problem) return `${line}: ${problem}`;
      }
      return '';
    }, lines);
    let error = '';
    const shoot = async (file: string) => {
      await page.evaluate(async () => { for (let i = 0; i < 3; i++) await new Promise(requestAnimationFrame); });
      const png = await captureGameFrame(page);
      report(await page.evaluate(() => {
        const {state, tick, look, heard} = globalThis.playkit!;
        return {state: state(), tick: tick(), look: look(), heard: heard()};
      }), writeShot(file, png));
    };
    // From here on only the script moves the game.
    await play(['wait 0']);
    for (let from = 0; from < lines.length && !error;) {
      const file = /^shot (\S+)$/.exec(lines[from])?.[1];
      if (file) {
        await shoot(file);
        from++;
        continue;
      }
      const next = lines.findIndex((line, i) => i > from && line.startsWith('shot '));
      const to = next < 0 ? lines.length : next;
      error = await play(lines.slice(from, to));
      if (error) await shoot('output/stopped.png');
      from = to;
    }
    if (store) {
      const kept = await page.evaluate(() => ({...localStorage}));
      writeFileSync(store, JSON.stringify(kept, null, 1) + '\n');
    }
    return finish(error ? [error, ...problems] : problems);
  });
}

/** Play the lines and report each picture. Without a project, `url` names the page. */
export async function playGame(project: string | null, options: PlayOptions): Promise<number> {
  const lines = options.lines.some(line => line.startsWith('shot ')) ? options.lines : [...options.lines, DEFAULT_SHOT];
  if (options.url) return playPage(options.url, project ?? process.cwd(), {...options, lines});
  if (!project) throw new Error('No project to play');
  if (options.browser) return withServer(project, url => playPage(url, project, {...options, lines}));
  return playHeadless(project, {...options, lines});
}
