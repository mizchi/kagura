// What a runnable MoonBit module builds to. Knows nothing about this checkout,
// so the installed CLI can bundle it.
import {existsSync, readFileSync} from 'node:fs';
import {basename, join, resolve} from 'node:path';
import {readModuleManifest} from './moon-mod-manifest.ts';

/** A runnable example or game, and the names its build output has. */
export interface WebProject {
  directory: string;
  name: string;
  /** Directory of the main package: `.` or `src`. */
  entry: string;
  artifactName: string;
  packageName: string;
}

/** Null when the module has no runnable root or `src` package. */
export function describeMoonProject(directory: string): WebProject | null {
  const manifest = readModuleManifest(directory);
  const source = resolve(directory, manifest.source ?? '.');
  const entry = ['.', 'src'].find(entry => {
    const file = join(source, entry, 'moon.pkg');
    const legacy = join(source, entry, 'moon.pkg.json');
    if (existsSync(file)) return /\bis_main\s*[:=]\s*true\b|pkgtype\s*\(\s*kind\s*:\s*"executable"/.test(readFileSync(file, 'utf8'));
    if (existsSync(legacy)) return JSON.parse(readFileSync(legacy, 'utf8'))['is-main'] === true;
    return false;
  });
  if (entry == null) return null;
  const artifactName = entry === '.' ? manifest.name.split('/').at(-1)! : basename(entry);
  const packageName = manifest.name + (entry === '.' ? '' : '/' + entry);
  return {directory, name: basename(directory), entry, artifactName, packageName};
}

/** Workspace builds include the module path; standalone projects can be flat. */
export function resolveProjectArtifact(project: Omit<WebProject, 'name'>, mode: string) {
  const directory = join(project.directory, '_build/js', mode, 'build');
  return [join(directory, project.packageName, project.artifactName + '.js'),
    join(directory, project.entry ?? '.', project.artifactName + '.js'),
    join(directory, project.artifactName + '.js')].find(existsSync) ?? null;
}
