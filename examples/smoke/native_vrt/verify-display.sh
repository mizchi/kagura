#!/usr/bin/env bash
# Run the checks and check what the display shows, not only what was rendered.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p output

./_build/native/debug/build/mizchi/native_vrt/native_vrt.exe --window > output/run.log 2>&1 &
pid=$!
trap 'cat output/run.log' EXIT

# The scene stays up for six seconds at the end. The program may be busy before
# that, so keep looking until the clear color covers its share of the window.
pixels=0
while kill -0 "$pid" 2>/dev/null; do
  import -window root output/display.png
  pixels=$(convert output/display.png -fill black +opaque 'rgb(51,102,153)' -fill white \
    -opaque 'rgb(51,102,153)' -format '%[fx:round(mean*w*h)]' info:)
  blended=$(convert output/display.png -fill black +opaque 'rgb(145,120,130)' -fill white \
    -opaque 'rgb(145,120,130)' -format '%[fx:round(mean*w*h)]' info:)
  if [ "$pixels" -gt 50000 ] && [ "$blended" -gt 2000 ]; then
    break
  fi
  sleep 0.2
done
wait "$pid"
if grep -a uncaptured-error output/run.log; then
  echo "wgpu reported an error"
  exit 1
fi
echo "on the display: $pixels background and ${blended:-0} blended pixels"
[ "$pixels" -gt 50000 ] && [ "${blended:-0}" -gt 2000 ]
