name = "mizchi/kagura"

version = "0.7.2"

import {
  "mizchi/kagura_core@0.7.2",
  "mizchi/kagura_platform@0.7.2",
  "mizchi/kagura_engine@0.7.2",
  "mizchi/image@0.5.0",
  "mizchi/font@0.8.1",
  "mizchi/audio@0.1.2",
  "mizchi/svg@0.2.4",
  "mizchi/glfw@0.2.4",
  "mizchi/gfx@0.1.1",
}

readme = "README.mbt.md"

repository = "https://github.com/mizchi/kagura"

license = "Apache-2.0"

keywords = [ "game-engine", "wgpu", "webgl", "moonbit" ]

description = "MoonBit game engine and meta-factory for game-specific production pipelines"

warnings = "-6-29-53-68"

preferred_target = "js"

options(
  "--moonbit-unstable-prebuild": "scripts/moon-prebuild-native-link-flags.cjs",
)
