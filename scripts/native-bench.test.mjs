import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

// The two renderers cannot share an executable, so each has a copy.
test("both native renderers are timed by the same benchmark", () => {
  assert.equal(
    read("examples/smoke/native_vrt/bench.mbt"),
    read("examples/experimental/wgpu_mbt_2d/bench.mbt"),
  );
});
