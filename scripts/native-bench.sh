#!/usr/bin/env bash
# Compare frame times of the C renderer and the wgpu_mbt prototype.
#
#   native-bench.sh            with vsync, as games run
#   native-bench.sh --no-vsync shows the cost that waiting for the display hides
#
# --no-vsync edits the present mode in both renderers and restores it on exit.
# Runs alternate, so a slow moment of the machine does not hit only one of them.
set -euo pipefail
cd "$(dirname "$0")/.."

c_renderer=platform_native/gfx_wgpu_native/wgpu_native_stub.c
mbt_renderer=examples/experimental/wgpu_mbt_2d/renderer.mbt
label=vsync
if [ "${1:-}" = "--no-vsync" ]; then
  label=no-vsync
  backup=$(mktemp -d)
  cp "$c_renderer" "$backup/c"
  cp "$mbt_renderer" "$backup/mbt"
  trap 'cp "$backup/c" "$c_renderer"; cp "$backup/mbt" "$mbt_renderer"; rm -r "$backup"' EXIT
  sed -i.bak 's/WGPUPresentMode_Fifo/WGPUPresentMode_Immediate/' "$c_renderer"
  sed -i.bak 's/PRESENT_MODE_FIFO/PRESENT_MODE_IMMEDIATE/' "$mbt_renderer"
  rm "$c_renderer.bak" "$mbt_renderer.bak"
  grep -q WGPUPresentMode_Immediate "$c_renderer"
  grep -q PRESENT_MODE_IMMEDIATE "$mbt_renderer"
fi

for example in smoke/native_vrt experimental/wgpu_mbt_2d; do
  (cd "examples/$example" && moon build . --target native --release)
done

log=$(mktemp)
for round in 1 2; do
  for example in smoke/native_vrt experimental/wgpu_mbt_2d; do
    name=${example#*/}
    status=0
    "examples/$example/_build/native/release/build/mizchi/$name/$name.exe" --bench >"$log" 2>&1 || status=$?
    grep -a "^bench\|adapter:" "$log" | sed "s/^/$label round $round: /" || true
    if [ "$status" -ne 0 ] || [ "$(grep -ac '^bench' "$log")" -ne 6 ]; then
      tail -40 "$log"
      echo "$name --bench failed with status $status"
      exit 1
    fi
  done
done
rm "$log"
