// Read a module manifest regardless of format.
//
// The MoonBit toolchain migrated workspace members from the legacy JSON
// `moon.mod.json` to the new text-based `moon.mod`. Tooling that used to
// `JSON.parse(moon.mod.json)` can call `readModuleManifest(root)` instead: it
// prefers `moon.mod`, falls back to `moon.mod.json`, and always returns the
// same normalized shape the JSON manifest used:
//
//   { name, version, description, repository, license, readme,
//     source, "--moonbit-unstable-prebuild", deps: { "<name>": "<version>" },
//     keywords, warnings, "preferred-target", ... }
//
// In `moon.mod`, dependencies live in the `import { "name@version", ... }`
// block and the `@version` is ignored for local workspace members (resolved
// via `moon.work`). We surface them as plain version-string deps, so there are
// no `{path, version}` entries to convert — local resolution is the workspace's
// job, not the manifest's.

import fs from "node:fs";
import path from "node:path";

/** A version, or in `moon.mod.json` a local checkout. */
export type DependencySpec = string | { path?: string; version?: string };

export interface ModuleManifest {
  name: string;
  version: string;
  readme?: string;
  source?: string;
  "--moonbit-unstable-prebuild"?: string;
  deps?: Record<string, DependencySpec>;
  keywords?: string[];
  exclude?: string[];
  warnings?: string;
  "warn-list"?: string;
  preferred_target?: string;
  "preferred-target"?: string;
  /** Any other field keeps the name it has in the file. */
  [field: string]: unknown;
}

// --- moon.mod (text format) parsing ------------------------------------------

function stripQuotes(token: string) {
  const t = token.trim().replace(/,+$/, "").trim();
  if (t.startsWith('"') && t.endsWith('"')) {
    return t.slice(1, -1);
  }
  return t;
}

function extractBlock(source: string, opener: string) {
  // opener is e.g. 'import {' or 'options(' — returns the inner text or null.
  const open = opener.endsWith("{") ? "{" : "(";
  const close = open === "{" ? "}" : ")";
  const head = source.indexOf(opener);
  if (head === -1) {
    return null;
  }
  let depth = 0;
  const start = source.indexOf(open, head);
  for (let i = start; i < source.length; i += 1) {
    const ch = source[i];
    if (ch === open) {
      depth += 1;
    } else if (ch === close) {
      depth -= 1;
      if (depth === 0) {
        return source.slice(start + 1, i);
      }
    }
  }
  return null;
}

function parseImports(source: string) {
  const inner = extractBlock(source, "import {");
  const deps: Record<string, string> = {};
  if (!inner) {
    return deps;
  }
  for (const match of inner.matchAll(/"(?:\\.|[^"\\])*"/g)) {
    const spec: string = JSON.parse(match[0]);
    const at = spec.lastIndexOf("@");
    if (at > 0) {
      deps[spec.slice(0, at)] = spec.slice(at + 1);
    } else {
      deps[spec] = "";
    }
  }
  return deps;
}

function parseOptions(source: string) {
  const inner = extractBlock(source, "options(");
  const options: Record<string, string> = {};
  if (!inner) {
    return options;
  }
  // Match `key: "value"` and `"quoted-key": "value"` (skip array values like exclude: [...]).
  for (const match of inner.matchAll(
    /(?:"([^"]+)"|([A-Za-z0-9_-]+))\s*:\s*("(?:\\.|[^"\\])*")/g,
  )) {
    const key = match[1] ?? match[2];
    options[key] = JSON.parse(match[3]);
  }
  return options;
}

export function parseMoonMod(source: string): ModuleManifest {
  const manifest: Partial<ModuleManifest> = {};
  // Top-level scalar string fields: `key = "value"` (one per line).
  for (const match of source.matchAll(
    /^([A-Za-z0-9_-]+)\s*=\s*("(?:\\.|[^"\\])*")\s*$/gm,
  )) {
    manifest[match[1]] = JSON.parse(match[2]);
  }
  // Top-level string arrays: `keywords = [ "a", "b" ]` (possibly multi-line).
  const keywordsBlock = source.match(/^keywords\s*=\s*\[([\s\S]*?)\]/m);
  if (keywordsBlock) {
    manifest.keywords = [
      ...keywordsBlock[1].matchAll(/"(?:\\.|[^"\\])*"/g),
    ].map((m) => JSON.parse(m[0]));
  }

  const deps = parseImports(source);
  if (Object.keys(deps).length > 0) {
    manifest.deps = deps;
  }

  const options = parseOptions(source);
  if (options.source !== undefined) {
    manifest.source = options.source;
  }
  if (options["--moonbit-unstable-prebuild"] !== undefined) {
    manifest["--moonbit-unstable-prebuild"] =
      options["--moonbit-unstable-prebuild"];
  }

  // `exclude: [ "a", "b" ]` inside options(...) -- only present on modules
  // whose source is the module root itself (no dedicated src/ dir), to keep
  // moon from treating sibling non-source directories as part of the package.
  const optionsBlock = extractBlock(source, "options(");
  if (optionsBlock) {
    const excludeBlock = optionsBlock.match(/exclude\s*:\s*\[([\s\S]*?)\]/m);
    if (excludeBlock) {
      manifest.exclude = [...excludeBlock[1].matchAll(/"([^"]+)"/g)].map(
        (m) => m[1],
      );
    }
  }

  // Normalize the renamed field so old consumers keep working.
  if (manifest.warnings !== undefined && manifest["warn-list"] === undefined) {
    manifest["warn-list"] = manifest.warnings;
  }
  if (
    manifest.preferred_target !== undefined &&
    manifest["preferred-target"] === undefined
  ) {
    manifest["preferred-target"] = manifest.preferred_target;
  }

  return manifest as ModuleManifest;
}

// --- public API --------------------------------------------------------------

export function manifestPathFor(root: string) {
  const moonMod = path.join(root, "moon.mod");
  if (fs.existsSync(moonMod)) {
    return moonMod;
  }
  return path.join(root, "moon.mod.json");
}

export function readModuleManifest(root: string): ModuleManifest {
  const moonMod = path.join(root, "moon.mod");
  if (fs.existsSync(moonMod)) {
    return parseMoonMod(fs.readFileSync(moonMod, "utf8"));
  }
  const jsonPath = path.join(root, "moon.mod.json");
  return JSON.parse(fs.readFileSync(jsonPath, "utf8"));
}

// Emit current manifests without requiring the compiler in staging/Node CI.
// Refuse unknown fields instead of silently dropping publication metadata.
export function serializeMoonMod(manifest: Partial<ModuleManifest>) {
  const options = new Set(["source", "--moonbit-unstable-prebuild"]);
  const aliases: Record<string, string> = {
    "warn-list": "warnings",
    "preferred-target": "preferred_target",
  };
  const scalars = new Set([
    "name",
    "version",
    "description",
    "repository",
    "license",
    "readme",
    "homepage",
    "keywords",
    "warnings",
    "preferred_target",
  ]);
  const fields = new Map<string, unknown>(),
    settings: string[] = [];
  for (const [raw, value] of Object.entries(manifest)) {
    // Deprecated packaging excludes have already been applied by the stager.
    if (raw === "deps" || raw === "exclude") continue;
    const key = aliases[raw] ?? raw;
    if (options.has(key))
      settings.push(`  ${JSON.stringify(key)}: ${JSON.stringify(value)},`);
    else if (scalars.has(key)) fields.set(key, value);
    else throw new Error(`Unsupported publication manifest field: ${raw}`);
  }
  const lines = [...fields].map(
    ([key, value]) => `${key} = ${JSON.stringify(value)}`,
  );
  const imports = Object.entries(manifest.deps ?? {}).map(([name, version]) => {
    if (typeof version !== "string")
      throw new Error(`Unresolved publication dependency: ${name}`);
    return `  ${JSON.stringify(`${name}@${version}`)},`;
  });
  if (imports.length) lines.push(`\nimport {\n${imports.join("\n")}\n}`);
  if (settings.length) lines.push(`\noptions(\n${settings.join("\n")}\n)`);
  return lines.join("\n") + "\n";
}
