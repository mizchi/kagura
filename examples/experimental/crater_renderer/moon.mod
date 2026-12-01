name = "mizchi/crater_renderer"

version = "0.1.0"

warnings = "-6-29-53-68"

import {
  "mizchi/web_runtime_hooks@0.7.2",
  "mizchi/native_runtime_hooks@0.7.2",
  "mizchi/crater-renderer@0.19.2",
  "mizchi/crater-painter@0.19.2",
  "mizchi/css@0.8.0",
  "mizchi/font@0.7.4",
  "mizchi/kagura_core@0.7.2",
  "mizchi/kagura_engine@0.7.2",
  "mizchi/gfx@0.1.1",
  "mizchi/text@0.7.2",
  "mizchi/renderer2d@0.7.2",
  "mizchi/widget2d@0.7.2",
  "mizchi/atlas@0.7.2",
}

options(
  "--moonbit-unstable-prebuild": "../../../scripts/moon-prebuild-native-link-flags.cjs",
)
