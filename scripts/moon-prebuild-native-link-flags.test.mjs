import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import test from "node:test";

const scriptPath = new URL("./moon-prebuild-native-link-flags.cjs", import.meta.url);

function runPrebuild(env, cwd) {
  const output = execFileSync("node", [scriptPath.pathname], {
    cwd,
    env: { ...process.env, ...env },
    encoding: "utf8",
  });
  return JSON.parse(output);
}

test("prebuild emits Windows-specific cc wrapper and vcpkg glfw flags", () => {
  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "kagura-prebuild-win-"));
  const installedDir = path.join(tempDir, "installed");
  const tripletDir = path.join(installedDir, "x64-windows-static");
  fs.mkdirSync(path.join(tripletDir, "include", "GLFW"), { recursive: true });
  fs.mkdirSync(path.join(tripletDir, "lib"), { recursive: true });
  fs.writeFileSync(path.join(tripletDir, "include", "GLFW", "glfw3.h"), "");
  fs.writeFileSync(path.join(tripletDir, "lib", "glfw3.lib"), "");

  const payload = runPrebuild(
    {
      KAGURA_FORCE_OS: "win32",
      KAGURA_VCPKG_INSTALLED_DIR: installedDir,
    },
    tempDir,
  );

  assert.match(payload.vars.KAGURA_NATIVE_CC, /moon-native-cc\.cmd$/);
  assert.match(payload.vars.KAGURA_NATIVE_GLFW_CFLAGS, /include$/);
  assert.match(payload.vars.KAGURA_NATIVE_GLFW_LIBS, /-lglfw3/);
  assert.match(payload.vars.KAGURA_NATIVE_GLFW_LIBS, /x64-windows-static/);
  assert.match(payload.vars.KAGURA_NATIVE_PLATFORM_LIBS, /-lgdi32/);
  assert.match(payload.vars.KAGURA_NATIVE_PLATFORM_LIBS, /-lopengl32/);
});

test("prebuild emits Unix wrapper on non-Windows", () => {
  const payload = runPrebuild(
    {
      KAGURA_FORCE_OS: "linux",
    },
    process.cwd(),
  );

  assert.match(payload.vars.KAGURA_NATIVE_CC, /moon-native-cc\.sh$/);
});

function moduleRoot(dir) {
  return path.resolve(path.dirname(scriptPath.pathname), "..", dir);
}

test("the native module links its executables, so they need no flags of their own", () => {
  const cwd = moduleRoot("platform_native");
  for (const os of ["linux", "darwin", "win32"]) {
    for (const MOON_MOD of [path.join(cwd, "moon.mod"), ""]) {
      const { link_configs: configs } = runPrebuild({ KAGURA_FORCE_OS: os, MOON_MOD }, cwd);
      assert.equal(configs.length, 1);
      assert.equal(configs[0].package, "mizchi/native_runtime_hooks/gfx_wgpu_native");
      assert.match(configs[0].link_flags, /-lwgpu_native .*glfw/);
      assert.equal(configs[0].link_flags.includes("-rpath"), os !== "win32");
    }
  }
});

test("other modules do not configure a package they do not own", () => {
  const cwd = moduleRoot("engine");
  const payload = runPrebuild({ MOON_MOD: path.join(cwd, "moon.mod") }, cwd);
  assert.equal(payload.link_configs, undefined);
});
