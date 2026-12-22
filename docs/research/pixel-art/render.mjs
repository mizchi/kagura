// Rasterize the concept art onto a fixed game grid. Each plate owns its palette.
import { readFileSync, writeFileSync } from 'node:fs'
import { PNG } from 'pngjs'
import { drawStatus, waterLight } from './reservoir.mjs'

/** @typedef {{id:string,width:number,colors:number,focus:number}} Plate */
/** @type {Plate[]} */
const plates = [
  { id: 'cistern', width: 240, colors: 112, focus: 0.65 },
  { id: 'sluice', width: 240, colors: 128, focus: 0.64 },
  { id: 'relay', width: 240, colors: 48, focus: 0.57 },
  { id: 'tide', width: 240, colors: 128, focus: 0.92 },
]

const file = name => new URL(name, import.meta.url)
const channels = [0, 1, 2]
const clamp = x => Math.min(255, Math.max(0, Math.round(x)))

// Sample the middle of each texel. A full box loses thin contours, a single tap
// breaks diagonals. The smaller footprint on relay keeps the visor legible.
function sample(src, x, y, scale, focus) {
  const sum = [0, 0, 0]
  const start = n => Math.round((n + (1 - focus) / 2) * scale)
  const end = n => Math.round((n + (1 + focus) / 2) * scale)
  let count = 0
  for (let j = start(y); j < end(y); j++) {
    for (let i = start(x); i < end(x); i++) {
      const k = (j * src.width + i) * 4
      for (const c of channels) sum[c] += src.data[k + c]
      count++
    }
  }
  return sum.map(value => value / count)
}

// Repeatedly split the cluster with the largest total squared error along
// its highest-variance channel. Small bright accents get their own entries.
function cluster(pixels) {
  const center = channels.map(c => pixels.reduce((s, p) => s + p[c], 0) / pixels.length)
  const errors = channels.map(c => pixels.reduce((s, p) => s + (p[c] - center[c]) ** 2, 0))
  const error = Math.max(...errors)
  return { pixels, center, error, axis: errors.indexOf(error) }
}

function paletteFor(pixels, size) {
  const boxes = [cluster(pixels)]
  while (boxes.length < size) {
    const index = boxes.reduce((best, b, i) => b.error > boxes[best].error ? i : best, 0)
    const { pixels: group, center, error, axis } = boxes[index]
    if (error < 1) break
    const halves = [[], []]
    for (const p of group) halves[Number(p[axis] > center[axis])].push(p)
    boxes.splice(index, 1, ...halves.map(cluster))
  }
  return boxes.map(box => box.center.map(clamp))
}

function nearest([r, g, b], palette) {
  let best = Infinity, color
  for (const p of palette) {
    const d = 2 * (r - p[0]) ** 2 + 3 * (g - p[1]) ** 2 + (b - p[2]) ** 2
    if (d < best) { best = d; color = p }
  }
  return color
}

function shade({ id, width }, samples, index) {
  const rgb = samples[index]
  const [r, g, b] = rgb
  const y = 0.299 * r + 0.587 * g + 0.114 * b
  const chroma = Math.max(...rgb) - Math.min(...rgb)
  if (id === 'sluice')
    return rgb.map(v => clamp(106 + (y - 114) * 1.04 + (v - y) * 0.93))
  if (id === 'cistern') {
    const floor = g > r && g > b && y > 54
    return rgb.map((v, i) => clamp(110 + (y - 106) * 1.13 + (v - y) * 1.22 +
      (floor ? [23, 3, -22][i] : 0)))
  }
  if (id === 'relay') {
    // Flat, mid-valued panels behind high-chroma running gear.
    if (chroma < 46 && y > 55 && y < 160)
      return rgb.map((v, c) => clamp(110 + (y - 96) * 0.69 + (v - y) + [7, 4, -13][c]))
    return rgb.map(v => clamp(132 + (y - 120) * 1.06 + (v - y) * 1.22))
  }
  // Average neighbouring grass tones horizontally, respecting contact shadows.
  if (g > b + 45 && g > r && y > 95) {
    const patch = [rgb]
    for (const dx of [-2, -1, 1, 2]) {
      const x = index % width + dx
      if (x < 0 || x >= width) continue
      const p = samples[index + dx]
      if (p[1] > p[2] + 45 && p[1] > p[0] && Math.abs(p[1] - g) < 65) patch.push(p)
    }
    return channels.map(c => clamp(patch.reduce((n, p) => n + p[c], 0) / patch.length - 17))
  }
  return rgb.map(v => clamp(116 + (y - 128) * 1.06 + (v - y) * 1.05))
}

for (const plate of plates) {
  const { id, width, colors, focus } = plate
  const src = PNG.sync.read(readFileSync(file('original/' + id + '.png')))
  const scale = src.width / width
  const height = src.height / scale
  const samples = Array.from({ length: width * height }, (_, i) =>
    sample(src, i % width, Math.floor(i / width), scale, focus))
  const pixels = samples.map((_, i) => shade(plate, samples, i))
  const frames = [{ name: id, pixels }]
  if (id === 'cistern') {
    const spray = pixels.map((p, i) => waterLight(p, i % width, Math.floor(i / width)))
    frames.push({ name: 'spray', pixels: spray })
  }
  // Reuse one palette to keep the unlit parts pixel-identical across variants.
  const palette = paletteFor(frames.flatMap(frame => frame.pixels), colors)
  for (const frame of frames) {
    const target = new PNG({ width, height })
    frame.pixels.forEach((p, i) => {
      target.data.set(nearest(p, palette), i * 4)
      target.data[i * 4 + 3] = 255
    })
    if (id === 'cistern') drawStatus(target, frame.name === 'spray')
    writeFileSync(file(frame.name + '.png'), PNG.sync.write(target))
  }
}
