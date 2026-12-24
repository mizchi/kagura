import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { EXAMPLE_ROOT, findExampleDir } from "./example-dirs.ts";
import { addImport, nativeEntry, relocateWorkspace, stageNativeEntry } from "./native-entry.ts";

const example = (name: string) => findExampleDir(name, [EXAMPLE_ROOT.examples])!;

test("addImport adds to the first import block only", () => {
  assert.equal(
    addImport('import {\n  "a/b",\n}\n\nimport {\n  "c/d",\n} for "test"\n', "x/y"),
    'import {\n  "x/y",\n  "a/b",\n}\n\nimport {\n  "c/d",\n} for "test"\n',
  );
  assert.equal(addImport('import {\r\n  "a/b",\r\n}\r\n', "x/y"), 'import {\r\n  "x/y",\r\n  "a/b",\r\n}\r\n');
  assert.throws(() => addImport("warnings = \"-1\"\n", "x/y"), /no import block/);
});

test("relocateWorkspace keeps members pointing at the same directories", () => {
  assert.equal(
    relocateWorkspace('members = [\n  ".",\n  "../../../core",\n]\n', "/r/examples/games/a", "/r/output/native-entry/a"),
    'members = [\n  ".",\n  "../../../core",\n]\n',
  );
  assert.match(relocateWorkspace('members = [ "../core" ]', "/r/a", "/r/x/y/z"), /"\.\.\/\.\.\/\.\.\/core"/);
});

test("an example that can open a window itself is built in place", () => {
  const triangle = nativeEntry(example("native_triangle"));
  assert.equal(triangle.staged, false);
  assert.equal(triangle.buildDir, example("native_triangle"));
  const slash = nativeEntry(example("hacknslash_3d"));
  assert.equal(slash.staged, false);
  assert.match(slash.binary, /mizchi\/hacknslash_3d\/native\/native\.exe$/);
});

test("a game for js and native is built from a copy that imports the hooks", () => {
  const { staged, buildDir, binary } = nativeEntry(example("flappy_bird"));
  assert.equal(staged, true);
  assert.match(binary, /output\/native-entry\/flappy_bird\/.*\/flappy_bird\.exe$/);
  assert.notEqual(buildDir, example("flappy_bird"));
});

test("staging copies sources, removes old ones and leaves the example alone", () => {
  const root = mkdtempSync(join(tmpdir(), "kagura-native-entry-"));
  try {
    const game = join(root, "game");
    const stage = join(root, "out", "game");
    mkdirSync(join(game, "flow"), { recursive: true });
    mkdirSync(join(game, "_build"));
    const pkg = 'import {\n  "mizchi/web_runtime_hooks",\n}\n';
    writeFileSync(join(game, "moon.mod"), 'name = "t/game"\n\nimport {\n  "a/b@1.0.0",\n}\n');
    writeFileSync(join(game, "moon.pkg"), pkg);
    writeFileSync(join(game, "moon.work"), 'members = [\n  ".",\n  "../core",\n]\n');
    writeFileSync(join(game, "main.mbt"), "fn main {}\n");
    writeFileSync(join(game, "flow", "moon.pkg"), "");
    writeFileSync(join(game, "_build", "old.mbt"), "");
    stageNativeEntry(game, stage, "1.2.3");
    assert.match(readFileSync(join(stage, "moon.mod"), "utf8"), /"mizchi\/native_runtime_hooks@1\.2\.3",/);
    assert.match(readFileSync(join(stage, "moon.pkg"), "utf8"), /"mizchi\/native_runtime_hooks",/);
    assert.match(readFileSync(join(stage, "moon.work"), "utf8"), /"\.\.\/\.\.\/core"/);
    assert.equal(readFileSync(join(stage, "flow", "moon.pkg"), "utf8"), "");
    assert.equal(existsSync(join(stage, "_build")), false);
    assert.equal(readFileSync(join(game, "moon.pkg"), "utf8"), pkg);

    const before = statSync(join(stage, "moon.pkg")).mtimeMs;
    rmSync(join(game, "main.mbt"));
    stageNativeEntry(game, stage, "1.2.3");
    assert.equal(existsSync(join(stage, "main.mbt")), false);
    assert.equal(statSync(join(stage, "moon.pkg")).mtimeMs, before);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
