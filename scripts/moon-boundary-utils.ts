import fs from "node:fs";
import path from "node:path";

import {
  DEFAULT_RELEASE_MODULE_DIRS,
  defaultRepoRoot,
  loadReleaseModules,
  type ReleaseModule,
} from "./moon-release-utils.ts";

import {RELEASE_DEP_POLICY} from './release-policy.ts';
export const DEFAULT_IMPORT_BOUNDARY_POLICY = RELEASE_DEP_POLICY;

function toPosix(value: string) {
  return value.replace(/\\/g, "/");
}

function repoRelative(repoRoot: string, filePath: string) {
  return toPosix(path.relative(repoRoot, filePath));
}

function findMoonPkgFiles(rootDir: string) {
  const results: string[] = [];
  if (!fs.existsSync(rootDir)) {
    return results;
  }
  const visit = (dir: string) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const entryPath = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        if (["_build", ".git", ".mooncakes", "node_modules"].includes(entry.name)) continue;
        if (["moon.mod", "moon.mod.json"].some((name) => fs.existsSync(path.join(entryPath, name)))) continue;
        visit(entryPath);
      } else if (entry.isFile() && entry.name === "moon.pkg") {
        results.push(entryPath);
      }
    }
  };
  visit(rootDir);
  return results.sort();
}

export interface MoonPkgImport {
  path: string;
  line: number;
}

export function parseMoonPkgImports(source: string) {
  const imports: MoonPkgImport[] = [];
  const lines = source.split(/\r?\n/);
  let inImportBlock = false;
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    if (/^\s*import\s*\{/.test(line)) {
      inImportBlock = true;
    }
    if (!inImportBlock) {
      continue;
    }
    // What follows the closing brace, as in `} for "test"`, is not a package.
    for (const match of line.split("}")[0].matchAll(/"([^"]+)"/g)) {
      imports.push({ path: match[1], line: i + 1 });
    }
    if (line.includes("}")) {
      inImportBlock = false;
    }
  }
  return imports;
}

function matchesModuleImport(importPath: string, moduleName: string) {
  return importPath === moduleName || importPath.startsWith(`${moduleName}/`);
}

function findReleaseTarget(importPath: string, releaseModules: ReleaseModule[]) {
  let best: ReleaseModule | null = null;
  for (const mod of releaseModules) {
    if (!matchesModuleImport(importPath, mod.name)) {
      continue;
    }
    if (!best || mod.name.length > best.name.length) {
      best = mod;
    }
  }
  return best;
}

export interface BoundaryViolation {
  owner: string;
  target: string;
  importPath: string;
  file: string;
  line: number;
}

export interface BoundaryReport {
  errors: string[];
  violations: BoundaryViolation[];
  modules: ReleaseModule[];
}

export function validateModuleImportBoundaries({
  repoRoot = defaultRepoRoot(),
  moduleDirs = DEFAULT_RELEASE_MODULE_DIRS,
  policy = DEFAULT_IMPORT_BOUNDARY_POLICY,
} = {}): BoundaryReport {
  const release = loadReleaseModules({ repoRoot, moduleDirs });
  const violations: BoundaryViolation[] = [];
  const errors: string[] = [];

  for (const owner of release.modules) {
    const allowed = new Set([owner.name, ...(policy[owner.name] ?? [])]);
    if (!(owner.name in policy)) {
      errors.push(`${owner.name}: import boundary policy is missing`);
      continue;
    }

    for (const moonPkgPath of findMoonPkgFiles(owner.sourceDir)) {
      const source = fs.readFileSync(moonPkgPath, "utf8");
      for (const entry of parseMoonPkgImports(source)) {
        const target = findReleaseTarget(entry.path, release.modules);
        if (!target || allowed.has(target.name)) {
          continue;
        }
        const violation = {
          owner: owner.name,
          target: target.name,
          importPath: entry.path,
          file: repoRelative(repoRoot, moonPkgPath),
          line: entry.line,
        };
        violations.push(violation);
        errors.push(
          `${violation.file}:${violation.line}: ${violation.owner} must not import ${violation.importPath} (${violation.target})`,
        );
      }
    }
  }

  return { errors, violations, modules: release.modules };
}

export function formatBoundaryReport(result: BoundaryReport) {
  if (result.errors.length > 0) {
    return `Moon module boundary check failed:\n${result.errors.map((error) => `- ${error}`).join("\n")}\n`;
  }
  return `Moon module boundary check passed.\n`;
}
