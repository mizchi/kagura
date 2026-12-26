// A storyboard on disk: the pictures, what they show as JSON, and a page.
import {existsSync, lstatSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync} from 'node:fs';
import {basename, join, resolve} from 'node:path';
import {scriptOutputs, type Storyboard, storyboardPage} from '../../playtest/playtest.generated.js';

/** What `storyboard.json` keeps. The pictures are next to it. */
type Kept = Pick<Storyboard, 'stand_ins' | 'panels'>;
export interface Taken {file: string; png: Uint8Array}

const PANEL = /^\d+\.png$/;

/** Reads only pictures in its folder that a storyboard could have written, whatever the file says. */
function readKept(folder: string): Kept | null {
  const file = join(folder, 'storyboard.json');
  if (!existsSync(file)) return null;
  const kept = JSON.parse(readFileSync(file, 'utf8'));
  if (!Array.isArray(kept?.panels) || !Array.isArray(kept.stand_ins)) throw new Error(`${file} is not a storyboard`);
  for (const panel of kept.panels) {
    if (!PANEL.test(panel?.picture)) throw new Error(`${file} names a picture that is not one of a storyboard`);
  }
  return kept;
}

/** The page is there to be passed on, so a link to another file, or a file that is no picture, does not get into it. */
function readPicture(file: string): Uint8Array {
  const png = lstatSync(file).isFile() ? readFileSync(file) : null;
  if (png?.toString('latin1', 0, 4) !== '\x89PNG') throw new Error(`${file} is not a picture of a storyboard`);
  return png;
}

/** With every picture inside, so that the page is one file to pass on. */
const embedded = ({stand_ins, panels}: Kept, read: (picture: string) => Uint8Array) => JSON.stringify({stand_ins,
  panels: panels.map(panel => ({...panel, src: `data:image/png;base64,${Buffer.from(read(panel.picture)).toString('base64')}`}))});

/** Which files the panels of these storyboards are. */
export const panelFiles = (boards: Storyboard[]) => new Set(boards.flatMap(board => board.panels.map(panel => panel.picture)));

/**
 * What a script lets its game write. A page in a browser says itself which
 * pictures it stops for and what its storyboards are; it gets no other file.
 */
export function outputsOf(script: string[]) {
  const {shots, storyboards}: {shots: string[]; storyboards: Pick<Storyboard, 'folder' | 'beside'>[]} = JSON.parse(scriptOutputs(script));
  return {
    isShot: (file: string) => shots.includes(file),
    isPanel: (file: string) => storyboards.some(({folder}) => file.startsWith(`${folder}/`) && PANEL.test(file.slice(folder.length + 1))),
    isStoryboard: (board: Storyboard) => storyboards.some(({folder, beside}) => folder === board.folder && beside === board.beside),
  };
}

/**
 * Write the storyboards of a script and their pictures, which are not on disk
 * yet. Returns what to tell.
 */
export function writeStoryboards(boards: Storyboard[], taken: Taken[]): string[] {
  // The later one of two in the same folder replaces the other, like its pictures.
  const pictures = new Map(taken.map(({file, png}) => [resolve(file), png]));
  const folders = new Map(boards.map(board => [resolve(board.folder), board]));
  // One that stopped halfway does not replace the last one, which may be what others are compared with.
  return [...folders].flatMap(([folder, board]) => board.complete ? writeStoryboard(folder, board, pictures) : []);
}

function writeStoryboard(folder: string, board: Storyboard, pictures: Map<string, Uint8Array>): string[] {
  const notes: string[] = [];
  const now: Kept = {stand_ins: board.stand_ins, panels: board.panels.map(panel => ({...panel, picture: basename(panel.picture)}))};
  const picture = (name: string) => {
    const png = pictures.get(join(folder, name));
    if (!png) throw new Error(`the storyboard in ${board.folder} has no picture ${name}`);
    return png;
  };
  // Read everything first: `beside` may be this folder, and a file that cannot be read must change nothing.
  const last = readKept(folder);
  let before = '';
  if (board.beside) {
    const beside = resolve(board.beside), earlier = readKept(beside);
    if (earlier) before = embedded(earlier, name => readPicture(join(beside, name)));
    else notes.push(`${board.beside} has no storyboard to show next to it`);
  }
  const page = storyboardPage(embedded(now, picture), before);
  if (!page) throw new Error(`cannot read the storyboard in ${board.beside}`);
  const files = new Map<string, Uint8Array | string>(now.panels.map(panel => [panel.picture, picture(panel.picture)]));
  files.set('storyboard.json', JSON.stringify(now, null, 2) + '\n').set('index.html', page);
  mkdirSync(folder, {recursive: true});
  // Nothing changes places before all of it is on disk.
  const fresh = mkdtempSync(join(folder, '.storyboard-'));
  try {
    for (const [name, content] of files) writeFileSync(join(fresh, name), content);
    for (const name of files.keys()) renameSync(join(fresh, name), join(folder, name));
  } finally { rmSync(fresh, {recursive: true, force: true}); }
  // The last one may have had more pictures.
  for (const panel of last?.panels ?? []) if (!files.has(panel.picture)) rmSync(join(folder, panel.picture), {force: true});
  return [...notes, `saved the storyboard as a page to ${join(board.folder, 'index.html')}`];
}
