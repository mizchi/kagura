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

# replace FILE FROM TO: edit in place without the sed -i differences of macOS.
replace() {
  local edited
  edited=$(sed "s/$2/$3/" "$1")
  printf '%s\n' "$edited" >"$1"
}

if ! grep -q WGPUPresentMode_Fifo "$c_renderer" || ! grep -q PRESENT_MODE_FIFO "$mbt_renderer"; then
  echo "a renderer does not use vsync: an earlier --no-vsync run was interrupted or is still going"
  exit 1
fi
if [ "${1:-}" = "--no-vsync" ]; then
  label=no-vsync
  # Undoing only the replacement keeps edits made to the files meanwhile.
  trap 'replace "$c_renderer" WGPUPresentMode_Immediate WGPUPresentMode_Fifo
    replace "$mbt_renderer" PRESENT_MODE_IMMEDIATE PRESENT_MODE_FIFO' EXIT
  replace "$c_renderer" WGPUPresentMode_Fifo WGPUPresentMode_Immediate
  replace "$mbt_renderer" PRESENT_MODE_FIFO PRESENT_MODE_IMMEDIATE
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
    # The C renderer only logs a frame it could not draw.
    if grep -aq "^\[ERROR\]" "$log" || [ "$status" -ne 0 ] || [ "$(grep -ac '^bench' "$log")" -ne 6 ]; then
      tail -40 "$log"
      echo "$name --bench failed with status $status"
      exit 1
    fi
  done
done
rm "$log"
