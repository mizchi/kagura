import { readFileSync } from 'node:fs';
import { posix, resolve } from 'node:path';
import { REPO_ROOT } from './example-dirs.ts';

export const catalogPath = 'docs/user/module_catalog_ja.md';
export const markdown = readFileSync(resolve(REPO_ROOT, catalogPath), 'utf8');

/** A module or package of the catalog; `path` and `links` are relative to the repository. */
export interface ModuleEntry {
  section: string;
  name: string;
  path: string;
  links: string[];
  usage: string;
}

// Only table rows with a linked code identifier in the first cell are entries.
export function entries() {
  const rows: ModuleEntry[] = [];
  const local = (path: string) => posix.join(posix.dirname(catalogPath), path).replace(/\/$/, '');
  let section: string | undefined;
  for (const line of markdown.split(/\r?\n/)) {
    if (line.startsWith('## ')) section = line.slice(3);
    if (!line.startsWith('| [`')) continue;
    const [, name, href, usage, references] = line.match(
      /^\| \[`([^`]+)`\]\(([^)]+)\) \| ([^|]+) \| ([^|]+) \|$/,
    ) ?? [];
    if (!name || !section) throw new Error(`${catalogPath}: invalid entry ${line}`);
    const links = [...references.matchAll(/\]\(([^)]+)\)/g)].map(m => local(m[1]));
    rows.push({
      section, name, path: local(href), links,
      usage: usage.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1'),
    });
  }
  return rows;
}

if (import.meta.main) {
  const words = process.argv.slice(2).join(' ').trim().toLowerCase().split(/\s+/).filter(Boolean);
  const rows = entries();
  if (!words.length) {
    const packages = rows.filter(row => row.name.startsWith('mizchi/'));
    const modules = new Set(packages.map(row => row.name.split('/')[1]));
    console.log(`${modules.size} モジュール / ${packages.length} パッケージ / 補助ツール ${rows.length - packages.length} 件`);
    console.log(`${catalogPath}\n検索例  just modules スキル    just modules particle3d\n`);
    for (const [section, group] of Object.entries(Object.groupBy(rows, row => row.section))) {
      console.log(String(group!.length).padStart(3), section);
    }
  } else {
    const matches = rows.filter(({ section, name, path, usage, links }) => {
      const text = [section, name, path, usage, ...links].join(' ').toLowerCase();
      return words.every(word => text.includes(word));
    });
    if (!matches.length) console.log('該当なし。just modules で分野の一覧を表示できます。');
    for (const { section, name, path, usage, links } of matches) {
      console.log(`${name}  [${section}]\n  ${usage}\n  ${[path, ...links].join('  ·  ')}\n`);
    }
  }
}
