// `kagura play` and `kagura mcp`: build a game, play it in a worker, report.
// The installed CLI carries this file and everything it imports as one module.
import {existsSync, mkdirSync, writeFileSync} from 'node:fs';
import {dirname, join, relative, resolve} from 'node:path';
import {reportText} from '../../playtest/playtest.generated.js';
import {buildGame, findBundle, resolveGame} from './build-game.mjs';
import {serveMcp} from './mcp.mjs';
import {playFile, saveSession} from './playtest-file.mjs';
import {pictureNote, startSession} from './session.mjs';

const checkoutOf = root => root && existsSync(join(root, 'scripts/web-project.mjs')) ? root : null;

async function play(request, root) {
  let session, report, overview = null;
  if (request.file) {
    ({session, report} = await playFile(resolve(request.file), {exact: request.exact, build: request.build}));
  } else {
    const project = await resolveGame(request.project, {root});
    const bundle = request.build ? await buildGame(project) : findBundle(project);
    session = await startSession({bundle, directory: project.directory, seed: request.seed ?? undefined,
      width: request.width ?? undefined, height: request.height ?? undefined, initialState: request.initialState ?? undefined});
    if (request.script.length) report = await session.act(request.script);
    else overview = await session.observe();
  }
  try {
    const notes = [];
    if (request.observe) overview = await session.observe(request.observe.source, request.observe.path);
    if (request.screenshot) {
      const frame = await session.frame();
      const file = resolve(request.screenshot);
      mkdirSync(dirname(file), {recursive: true});
      writeFileSync(file, frame.png);
      notes.push(`saved the frame to ${relative(process.cwd(), file) || file}`, pictureNote(frame));
    }
    if (request.save) {
      if (report?.ok === false) notes.push('not saved: the script did not finish');
      else notes.push(await saveSession(session, resolve(request.save)));
    }
    if (request.json) console.log(JSON.stringify({...(report ?? {ok: true}), observation: overview ?? undefined, messages: notes.filter(Boolean)}, null, 2));
    else console.log([report && reportText(JSON.stringify(report)), overview, ...notes].filter(Boolean).join('\n'));
    return report?.ok === false ? 1 : 0;
  } finally { await session.close(); }
}

export async function runPlayCommand(request, {root = null, version = '0.0.0'} = {}) {
  if (request.command === 'mcp') return serveMcp({root: checkoutOf(root), version});
  return play(request, checkoutOf(root));
}
