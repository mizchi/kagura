// A kit lists the sources and assets that it distributes with a new game.
import {readFileSync, realpathSync} from 'node:fs';
import {isAbsolute, join, relative, resolve, sep} from 'node:path';

export function readFactoryKit(directory: string, projectName: string): Record<string, string | Buffer> {
  const root = realpathSync(resolve(directory));
  function read(name: unknown) {
    if (typeof name !== 'string' || name.includes('\\') || isAbsolute(name) ||
        name.split('/').some(part => !part || part === '.' || part === '..')) {
      throw new Error(`Invalid kit path: ${name}`);
    }
    const file = realpathSync(join(root, name));
    const path = relative(root, file);
    if (path === '..' || path.startsWith('..' + sep) || isAbsolute(path)) throw new Error(`File outside kit: ${name}`);
    return readFileSync(file);
  }
  const kit = JSON.parse(read('kit.json').toString('utf8'));
  if (kit.version !== 1 || !Array.isArray(kit.files)) throw new Error('Expected kit.json version 1 with a files array');
  const files: Record<string, string | Buffer> = Object.create(null);
  for (const name of kit.files as string[]) {
    const data = read(name);
    const path = name.replace(/\.template$/, '');
    if (Object.hasOwn(files, path) || path === 'factory/run.mjs') throw new Error(`Conflicting kit file: ${path}`);
    files[path] = name.endsWith('.template') ? data.toString('utf8').replaceAll('__PROJECT_NAME__', projectName) : data;
  }
  if (!Object.hasOwn(files, 'factory/recipe.json')) throw new Error('Kit must include factory/recipe.json');
  return files;
}
