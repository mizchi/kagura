name = "mizchi/fal_trellis_demo"

version = "0.1.0"

warnings = "-6-29-53-68"

import {
  "mizchi/web_runtime_hooks@0.8.0",
  "mizchi/native_runtime_hooks@0.8.0",
  "mizchi/kagura_core@0.8.0",
  "mizchi/kagura_engine@0.8.0",
  "mizchi/kagura_game@0.8.0",
  "mizchi/gfx@0.1.1",
  "mizchi/mesh3d@0.8.0",
  "mizchi/renderer2d@0.8.0",
  "mizchi/geom@0.8.0",
  "mizchi/anim3d@0.8.0",
}

supported_targets = "js+native"

options(
  "--moonbit-unstable-prebuild": "../../../scripts/moon-prebuild-native-link-flags.cjs",
)
