// Compare like regions, excluding letterboxing, overlays and text boxes.
// Coordinates are [left, top, width, height] in decoded pixels.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { PNG } from 'pngjs'

const root = process.argv[2]
if (!root) throw new Error('Expected a directory of vlmkit frame sets. See README.md.')

function reference(dir, at) {
  const base = join(root, dir + '.detail')
  const { frames } = JSON.parse(readFileSync(join(base, 'frames.json')))
  const frame = frames.find(f => Math.abs(f.atMs - at) < 1)
  if (!frame) throw new Error(`Missing ${dir} frame at ${at} ms`)
  return PNG.sync.read(readFileSync(join(base, frame.file)))
}

// Compare edge density at a fixed sampling grid for each pair. One sample in
// the center of each cell, no interpolation across adjacent pixels.
function measure(image, [left, top, width, height], w, h) {
  if (left + width > image.width || top + height > image.height) throw new Error('Bad crop')
  let color = 0, edges = 0, value = 0
  for (let y = 0; y < h; y++) {
    let last = 0
    for (let x = 0; x < w; x++) {
      const i = left + Math.floor((x + 0.5) * width / w)
      const j = top + Math.floor((y + 0.5) * height / h)
      const k = (j * image.width + i) * 4
      const [r, g, b] = image.data.subarray(k, k + 3)
      const luma = 0.299 * r + 0.587 * g + 0.114 * b
      if (x && Math.abs(luma - last) >= 32) edges++
      last = luma
      value += luma
      color += Math.max(r, g, b) - Math.min(r, g, b)
    }
  }
  return [value / (w * h), color / (w * h), 100 * edges / ((w - 1) * h)]
    .map(x => x.toFixed(1)).join(' / ')
}

const cases = [
  ['relay', 'zero', 45900, '壁', [218, 12, 108, 102], [65, 36, 54, 51]],
  ['relay', 'zero', 45900, '走者', [176, 136, 108, 62], [70, 90, 66, 31]],
  ['tide', 'gba', 25000, '地面', [176, 492, 136, 80], [64, 106, 34, 20]],
  ['tide', 'gba', 25000, '前衛', [692, 380, 136, 164], [125, 92, 52, 56]],
]
console.log('scene / region • reference (Y, chroma, edges %) → render')
for (const [id, dir, at, label, rect, outRect] of cases) {
  const src = reference(dir, at)
  const target = PNG.sync.read(readFileSync(new URL(id + '.png', import.meta.url)))
  const [,, w, h] = outRect
  console.log(id, label, measure(src, rect, w, h), '→', measure(target, outRect, w, h))
}
