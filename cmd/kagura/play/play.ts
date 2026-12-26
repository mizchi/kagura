// `kagura play` and `kagura mcp`: build a game, play it in a worker, report.
// The installed CLI carries this file and everything it imports as one module.
import {existsSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {dirname, join, relative, resolve} from 'node:path';
import {reportText} from '../../playtest/playtest.generated.js';
import type {PlayRequest} from '../cli.generated.js';
import {playInBrowser} from './browser.ts';
import {buildGame, findBundle, resolveGame} from './build-game.ts';
import type {ActReport, Picture} from './game-worker.ts';
import {serveMcp} from './mcp.ts';
import {playFile, saveSession} from './playtest-file.ts';
import {pictureNote, type Session, startSession} from './session.ts';
import {panelFiles, writeStoryboards} from './storyboard.ts';

const checkoutOf = (root: string | null) => root && existsSync(join(root, 'scripts/web-project.ts')) ? root : null;

const near = (file: string) => {
  const path = relative(process.cwd(), file);
  return !path || path.startsWith('..') ? file : path;
};

/** Write a picture and return the path to tell. */
export function writePicture(name: string, png: Uint8Array): string {
  const file = resolve(name);
  mkdirSync(dirname(file), {recursive: true});
  writeFileSync(file, png);
  return near(file);
}

/** Saved data of a browser as `--store` keeps it: an object of strings. */
function readStore(file: string): Record<string, string> {
  if (!existsSync(file)) return {};
  const data: unknown = JSON.parse(readFileSync(file, 'utf8'));
  if (!data || typeof data !== 'object' || Array.isArray(data) || Object.values(data).some(value => typeof value !== 'string')) {
    throw new Error(`${file} must be a JSON object whose values are strings`);
  }
  return data as Record<string, string>;
}

function print(request: PlayRequest, report: Omit<ActReport, 'shots'> | null, overview: string | null, notes: string[]): number {
  if (request.json) console.log(JSON.stringify({...(report ?? {ok: true}), observation: overview ?? undefined, messages: notes}, null, 2));
  else console.log([report && reportText(JSON.stringify(report)), overview, ...notes].filter(Boolean).join('\n'));
  return report?.ok === false ? 1 : 0;
}

async function play(request: PlayRequest, root: string | null): Promise<number> {
  const store = request.store ? resolve(request.store) : null;
  const saves = store ? readStore(store) : {};
  if (request.browser) {
    const {report, notes, saved} = await playInBrowser(request, {root, saves});
    if (store) writeFileSync(store, JSON.stringify(saved, null, 1) + '\n');
    return print(request, report, null, notes);
  }
  let session: Session, played: ActReport | null = null, overview: string | null = null;
  if (request.file) {
    ({session, report: played} = await playFile(resolve(request.file), {exact: request.exact, build: request.build}));
  } else {
    const project = await resolveGame(request.project, {root});
    const bundle = request.build ? await buildGame(project) : findBundle(project);
    session = await startSession({bundle, directory: project.directory, seed: request.seed ?? undefined, store: saves,
      width: request.width ?? undefined, height: request.height ?? undefined, initialState: request.initialState ?? undefined});
    if (request.script.length) played = await session.act(request.script);
    else overview = await session.observe();
  }
  try {
    const notes: string[] = [];
    const lacking = new Set<string>();
    const check = (picture: Picture) => {
      const note = pictureNote(picture);
      if (note) lacking.add(note);
    };
    const keep = (file: string, picture: Picture) => {
      check(picture);
      return writePicture(file, picture.png);
    };
    let report: Omit<ActReport, 'shots'> | null = null;
    if (played) {
      const {shots, ...rest} = played;
      const panels = panelFiles(played.storyboards);
      const pictures = shots.filter(shot => !panels.has(shot.file)).map(shot => `${keep(shot.file, shot)}, tick ${shot.tick}`);
      shots.forEach(check);
      notes.push(...writeStoryboards(played.storyboards, shots));
      // Whoever asked for pictures wants to see where the script came to a halt.
      if (!played.ok && shots.length && !request.screenshot) {
        pictures.push(`${keep('output/stopped.png', await session.frame())}, where it stopped`);
      }
      // What the game said while starting, such as a picture that is not there.
      report = {...rest, log: [...session.log, ...rest.log], pictures};
    } else notes.push(...session.log);
    if (request.observe) overview = await session.observe(request.observe.source, request.observe.path);
    if (request.screenshot) notes.push(`saved the frame to ${keep(request.screenshot, await session.frame())}`);
    notes.push(...lacking);
    if (request.save) {
      if (report?.ok === false) notes.push('not saved: the script did not finish');
      else notes.push(await saveSession(session, resolve(request.save)));
    }
    if (store) writeFileSync(store, JSON.stringify(await session.saved(), null, 1) + '\n');
    return print(request, report, overview, notes);
  } finally { await session.close(); }
}

export async function runPlayCommand(request: ({command: 'play'} & PlayRequest) | {command: 'mcp'},
  {root = null, version = '0.0.0'}: {root?: string | null; version?: string} = {}): Promise<number> {
  if (request.command === 'mcp') return serveMcp({root: checkoutOf(root), version});
  return play(request, checkoutOf(root));
}
