import {dirname, resolve} from 'node:path';
import {EXAMPLE_ROOT, findExampleDir, isExampleDir, REPO_ROOT} from './example-dirs.ts';
import {describeMoonProject, type WebProject} from './moon-project.ts';
export {resolveProjectArtifact, type WebProject} from './moon-project.ts';

const roots = [EXAMPLE_ROOT.effectStudio, EXAMPLE_ROOT.modeling3d, EXAMPLE_ROOT.examples];

/** Locate a runnable module, keeping paths intact (including spaces/Unicode). */
export function resolveWebProject(selector: string | null, cwd = process.cwd()): WebProject {
  let directory;
  if (selector) {
    const explicit = resolve(cwd, selector);
    directory = isExampleDir(explicit) ? explicit : findExampleDir(selector, roots);
    if (!directory) throw new Error(`Project not found: ${selector}`);
  } else {
    directory = resolve(cwd);
    while (!isExampleDir(directory) && dirname(directory) !== directory) directory = dirname(directory);
  }
  if (directory === REPO_ROOT || !isExampleDir(directory)) {
    throw new Error('Specify a runnable project, e.g. kagura dev hacknslash_3d, or run inside a game directory.');
  }
  const project = describeMoonProject(directory);
  if (!project) throw new Error(`No runnable root or src package in project: ${directory}`);
  return project;
}
