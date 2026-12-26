// A storyboard on disk: the pictures, what they show as JSON, and a page.
import {existsSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {basename, join, resolve} from 'node:path';
import {type Storyboard, storyboardPage} from '../../playtest/playtest.generated.js';

/** What `storyboard.json` keeps. The pictures are next to it. */
type Kept = Pick<Storyboard, 'stand_ins' | 'panels'>;

function readKept(folder: string): Kept | null {
  const file = join(folder, 'storyboard.json');
  if (!existsSync(file)) return null;
  const kept = JSON.parse(readFileSync(file, 'utf8'));
  if (!Array.isArray(kept?.panels) || !Array.isArray(kept.stand_ins)) throw new Error(`${file} is not a storyboard`);
  // Whoever wrote the file, only pictures in its folder go into a page.
  for (const panel of kept.panels) panel.picture = basename(String(panel.picture));
  return kept;
}

/** With every picture inside, so that the page is one file to pass on. */
const embedded = (folder: string, {stand_ins, panels}: Kept) => JSON.stringify({stand_ins, panels: panels.map(panel =>
  ({...panel, src: `data:image/png;base64,${readFileSync(join(folder, panel.picture)).toString('base64')}`}))});

/** Which files the panels of these storyboards are. */
export const panelFiles = (boards: Storyboard[]) => new Set(boards.flatMap(board => board.panels.map(panel => panel.picture)));

/** Write what belongs to a storyboard whose pictures are there. Returns what to tell. */
export function writeStoryboard(board: Storyboard): string[] {
  const folder = resolve(board.folder), notes: string[] = [];
  const kept: Kept = {stand_ins: board.stand_ins, panels: board.panels.map(panel => ({...panel, picture: basename(panel.picture)}))};
  let before = '';
  if (board.beside) {
    const beside = resolve(board.beside), earlier = readKept(beside);
    if (earlier) before = embedded(beside, earlier);
    else notes.push(`${board.beside} has no storyboard to show next to it`);
  }
  // The last one in this folder may have had more pictures.
  const names = new Set(kept.panels.map(panel => panel.picture));
  for (const {picture} of readKept(folder)?.panels ?? []) if (!names.has(picture)) rmSync(join(folder, picture), {force: true});
  writeFileSync(join(folder, 'storyboard.json'), JSON.stringify(kept, null, 2) + '\n');
  const page = storyboardPage(embedded(folder, kept), before);
  if (!page) throw new Error(`cannot read the storyboard in ${board.beside}`);
  writeFileSync(join(folder, 'index.html'), page);
  return [...notes, `saved the storyboard as a page to ${join(board.folder, 'index.html')}`];
}
