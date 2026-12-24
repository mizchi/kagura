// From a project name or directory to the JavaScript a session runs.
import {spawn} from 'node:child_process';
import {existsSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {describeMoonProject, resolveProjectArtifact} from '../../../scripts/moon-project.mjs';
import {prepareMoonDeps} from '../../../scripts/prepare-moon-deps.mjs';

const MAX_OUTPUT = 8000;
const isModule = directory => existsSync(join(directory, 'moon.mod')) || existsSync(join(directory, 'moon.mod.json'));

/** `root` is a Kagura checkout, whose examples can be named without a path. */
export async function resolveGame(selector, {cwd = process.cwd(), root = null} = {}) {
  let directory = resolve(cwd, selector ?? '.');
  if (!isModule(directory) && root && /^[\w-]+$/.test(selector ?? '') && existsSync(join(root, 'scripts/web-project.mjs'))) {
    const {resolveWebProject} = await import(pathToFileURL(join(root, 'scripts/web-project.mjs')));
    return resolveWebProject(selector, cwd);
  }
  if (!selector) while (!isModule(directory) && dirname(directory) !== directory) directory = dirname(directory);
  if (!isModule(directory)) throw new Error(`No MoonBit project in ${selector ?? cwd}`);
  const project = describeMoonProject(directory);
  if (!project) throw new Error(`${directory} has no runnable root or src package. Name a game directory`);
  return project;
}

/** Errors only: a model should not have to read past a page of warnings. */
export function compilerErrors(output) {
  const blocks = output.trim().split(/^(?=(?:Warning|Error)\b)/m);
  const errors = blocks.filter(block => /^Error\b/.test(block));
  const text = (errors.length ? errors : blocks).join('').trim();
  return text.length > MAX_OUTPUT ? text.slice(0, MAX_OUTPUT) + '\n…' : text;
}

/** Build a project and return the path of its bundle. */
export async function buildGame(project, {signal} = {}) {
  prepareMoonDeps(project.directory, {target: 'js'});
  const {status, output} = await new Promise((done, fail) => {
    const child = spawn('moon', ['build', '--target', 'js'], {cwd: project.directory, signal, stdio: ['ignore', 'pipe', 'pipe']});
    let output = '';
    for (const stream of [child.stdout, child.stderr]) stream.setEncoding('utf8').on('data', text => { output += text; });
    child.on('error', error => fail(error.code === 'ENOENT' ? new Error('moon is not installed, or not on PATH') : error));
    child.on('close', status => done({status, output}));
  });
  if (status !== 0) throw new Error(`the build failed\n${compilerErrors(output)}`);
  return findBundle(project);
}

export function findBundle(project) {
  const bundle = resolveProjectArtifact(project, 'debug');
  if (!bundle) throw new Error(`no JavaScript build of ${project.name}. Its root package must be an executable that supports js`);
  return bundle;
}
