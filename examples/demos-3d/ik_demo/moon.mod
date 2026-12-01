name = "mizchi/ik_demo"

version = "0.1.0"

warnings = "-6-29-53-68"

import {
  "mizchi/web_runtime_hooks@0.7.2",
  "mizchi/native_runtime_hooks@0.7.2",
  "mizchi/kagura_game@0.7.2",
  "mizchi/kagura_core@0.7.2",
  "mizchi/kagura_engine@0.7.2",
  "mizchi/gfx@0.1.1",
  "mizchi/mesh3d@0.7.2",
  "mizchi/geom@0.7.2",
  "mizchi/anim3d@0.7.2",
}

options(
  "--moonbit-unstable-prebuild": "../../../scripts/moon-prebuild-native-link-flags.cjs",
)
