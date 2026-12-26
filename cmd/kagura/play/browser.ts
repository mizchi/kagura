// `kagura play --browser`: the same lines on a real page. WebGPU draws, and the
// game on playkit plays the lines itself, with its clock stopped.
import {spawn} from 'node:child_process';
import {existsSync} from 'node:fs';
import {type AddressInfo, createServer} from 'node:net';
import {join} from 'node:path';
import type {ScriptReport} from '../../playtest/playtest.generated.js';
import {captureGameFrame, openGamePage} from '../browser.ts';
import type {PlayRequest} from '../cli.generated.js';
import {resolveGame} from './build-game.ts';
import {writePicture} from './play.ts';
import {outputsOf, type Taken, writeStoryboards} from './storyboard.ts';

type BrowserReport = ScriptReport & {log: string[]};
interface Played {report: BrowserReport; notes: string[]; saved: Record<string, string>}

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

async function playPage(url: string, project: string, saves: Record<string, string>, {script, seed, initialState, screenshot}: PlayRequest): Promise<Played> {
  const target = new URL(url);
  target.searchParams.set('seed', String(seed ?? 1));
  if (initialState) target.searchParams.set('initial-state', initialState);
  return openGamePage({url: target.href, dependencyRoot: project, storage: saves, globals: {__playkitWaits: true}}, async (page, problems) => {
    await page.waitForFunction(() => globalThis.playkit != null).catch(() => {
      throw new Error('--browser and --url need a game started with @kit.run from mizchi/kagura_playkit');
    });
    // Without a browser the pictures are there from the start.
    await page.waitForFunction(() => globalThis.playkit!.ready());
    const capture = async () => {
      await page.evaluate(async () => { for (let i = 0; i < 3; i++) await new Promise(requestAnimationFrame); });
      return captureGameFrame(page);
    };
    const shoot = async (file: string) => writePicture(file, await capture());
    // The page plays by itself up to each picture, without drawing in between.
    const pictures: string[] = [], panels: Taken[] = [];
    const outputs = outputsOf(script);
    let part = await page.evaluate(lines => globalThis.playkit!.play(lines), script);
    for (;; part = await page.evaluate(() => globalThis.playkit!.resume())) {
      const tick = await page.evaluate(() => globalThis.playkit!.tick());
      for (const file of part.shots) {
        if (outputs.isPanel(file)) panels.push({file, png: await capture()});
        else if (outputs.isShot(file)) pictures.push(`${await shoot(file)}, tick ${tick}`);
        else throw new Error(`the page asks for ${file}, which the script does not write`);
      }
      if (part.report) break;
    }
    // A page built with an older playkit knows no storyboards.
    const storyboards = (part.report.storyboards ?? []).filter(outputs.isStoryboard);
    const report = {...part.report, storyboards, log: problems, pictures};
    if (!report.ok && pictures.length + panels.length && !screenshot) pictures.push(`${await shoot('output/stopped.png')}, where it stopped`);
    if (problems.length) report.ok = false;
    const notes = writeStoryboards(storyboards, panels);
    if (screenshot) notes.push(`saved the frame to ${await shoot(screenshot)}`);
    return {report, notes, saved: await page.evaluate(() => ({...localStorage}) as Record<string, string>)};
  });
}

/** Play in Chromium: on `url`, or on a page that the project's own server serves. */
export async function playInBrowser(request: PlayRequest, {root, saves}: {root: string | null; saves: Record<string, string>}): Promise<Played> {
  if (request.url) return playPage(request.url, process.cwd(), saves, request);
  const {directory} = await resolveGame(request.project, {root});
  return withServer(directory, url => playPage(url, directory, saves, request));
}
