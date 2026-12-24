// A workspace file that builds a game outside this repository against its source.
import {existsSync} from 'node:fs';
import {resolve} from 'node:path';
import {readModuleManifest} from './moon-mod-manifest.mjs';
import {PUBLISH_MODULE_DIRS} from './release-policy.mjs';

const root = resolve(import.meta.dirname, '..');

/** Directories of the modules that `names` need, themselves included. */
export function moduleClosure(names) {
  const modules = new Map(PUBLISH_MODULE_DIRS.map(directory => {
    const manifest = readModuleManifest(resolve(root, directory));
    return [manifest.name, {directory: resolve(root, directory), deps: Object.keys(manifest.deps ?? {})}];
  }));
  const wanted = new Set();
  function visit(name) {
    if (wanted.has(name) || !modules.has(name)) return;
    wanted.add(name);
    modules.get(name).deps.forEach(visit);
  }
  names.forEach(visit);
  return [...wanted].map(name => modules.get(name).directory);
}

/** `moon.work` text for a project whose `moon.mod` is `manifest`. */
export function linkedWorkspace(manifest) {
  const names = [...manifest.matchAll(/"([^"@\s]+)@[^"]+"/g)].map(match => match[1]);
  const members = moduleClosure(names);
  if (!members.length || !members.every(existsSync)) throw new Error('The project uses no module of this checkout');
  return `members = [\n  ".",\n${members.map(path => `  ${JSON.stringify(path)},\n`).join('')}]\n`;
}
