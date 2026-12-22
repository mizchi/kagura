import assert from "node:assert/strict";
import { test } from "node:test";

import { discoverProjects } from "./example-projects.mjs";
import { selectFormatProjects } from "./format-projects.mjs";
import { EXTRA_CHECK_MODULES } from "./moon-check-catalog.mjs";

const examples = discoverProjects().map((project) => project.dir);

test("every example and standalone module is formatted, except vendored code", () => {
  const { selected, skipped } = selectFormatProjects(
    examples,
    EXTRA_CHECK_MODULES,
    () => true,
  );
  assert.deepEqual(skipped, []);
  assert.equal(new Set(selected).size, selected.length);
  const expected = new Set([
    ...examples,
    ...EXTRA_CHECK_MODULES.map((m) => m.dir),
  ]);
  expected.delete("assets/vendor/glfw");
  assert.deepEqual(new Set(selected), expected);
});

test("only modules that need a missing checkout are skipped", () => {
  const { selected, skipped } = selectFormatProjects(
    examples,
    EXTRA_CHECK_MODULES,
    () => false,
  );
  assert.deepEqual(skipped, [
    "examples/experimental/crater_paint",
    "examples/smoke/browser_headless",
  ]);
  assert.ok(selected.includes("examples/games/arena3d"));
  assert.ok(selected.includes("editor/studio"));
  assert.ok(!selected.some((dir) => skipped.includes(dir)));
});
