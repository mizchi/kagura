name = "mizchi/ui_demo"

version = "0.1.0"

warnings = "-6-29-53-68"

import {
  "mizchi/kagura_game@0.7.2",
  "mizchi/web_runtime_hooks@0.7.2",
  "mizchi/kagura_core@0.7.2",
  "mizchi/kagura_engine@0.7.2",
  "mizchi/gfx@0.1.1",
  "mizchi/renderer2d@0.7.2",
  "mizchi/kagura_ui@0.7.2",
}

options(
  "--moonbit-unstable-prebuild": "../../../scripts/moon-prebuild-native-link-flags.cjs",
)
