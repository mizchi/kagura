// A horizontal slice is sampled in object space. Its cells carry material,
// not final colour. +Y is up and the viewer is on the +Z side.
import { writeFileSync } from 'node:fs'
import { PNG } from 'pngjs'

const ramps = {
  rim: ['321e3b', '643349', '9a4d3b', 'd7833b', 'ffc456', 'ffe891', 'fffbea'],
  enamel: ['191531', '21234a', '292f59', '30466b', '416988', '6695a0', 'b1cfbb'],
  gem: ['202153', '213682', '1158a3', '118fb3', '25d7c9', '80ffdf', 'ebffed'],
  red: ['401935', '6c1d43', 'a02c42', 'df423d', 'ff7645', 'ffb56c', 'fff1c3'],
}
const size = 64, directions = 16
const sheet = new PNG({ width: size * directions, height: size * 2 })

// [material, top-face bias]. Ring, fluted drum, dial, needle, pivot.
function slice(x, y, z) {
  const r = Math.hypot(x, z)
  const a = Math.atan2(z, x)
  const spoke = Math.cos(16 * a)
  if (z < -21 && y >= 7 && y <= 9 && Math.abs(Math.hypot(x, z + 25) - 5) <= 1.6)
    return ['rim', y === 9 ? 2 : 0]
  if (y < 3 && r <= 18 + y) return ['rim', y - 2]
  if (y >= 3 && y < 6 && r <= 21) return ['rim', y === 5 ? 1 : -1]
  if (y >= 6 && y < 11 && r <= 20) {
    if (spoke > 0.78) return ['rim', y === 10 ? 1 : 0]
    return ['enamel', y === 6 ? -1 : 0]
  }
  if (y === 11 && r <= 22) return ['rim', r > 20 ? 0 : -1]
  if (y === 12 && r <= 22) return ['rim', 2]
  if (y === 13 && r <= 20) {
    if (r > 18.5 || (r > 14 && spoke > 0.84) || Math.abs(r - 11) < 0.55)
      return ['rim', 1]
    return ['enamel', r < 10 ? 1 : -1]
  }
  if (y >= 14 && y <= 15 && r < 18 && r > 15 && Math.cos(a * 4) > 0.94) return ['gem', 2]
  if (y >= 14 && y <= 16 && Math.abs(x) * 3 + Math.abs(z) < 19) {
    if (y === 14) return ['rim', -2]
    return [z < 0 ? 'red' : 'rim', x < 0 ? 2 : 0]
  }
  if (y === 17 && r <= 6) return ['rim', 1]
  if (y > 17 && r * r + (y - 17) ** 2 <= 26) return ['gem', (y - 18) * 0.56]
}

for (let row = 0; row < 2; row++) {
  for (let frame = 0; frame < directions; frame++) {
    const theta = Math.PI * 2 * frame / directions
    const c = Math.cos(theta), s = Math.sin(theta)
    for (let y = 0; y <= 22; y++) {
      for (let v = -31; v <= 31; v++) {
        for (let u = -31; u <= 31; u++) {
          const cell = slice(Math.round(u * c - v * s), y, Math.round(v * c + u * s))
          if (!cell) continue
          const [material, bias] = cell
          const light = ((row ? u : -u) * 0.85 + v * 0.32) / Math.max(5, Math.hypot(u, v))
          const index = Math.max(0, Math.min(6, Math.round(2.6 + 2.4 * light + bias)))
          const x = size * frame + 32 + u
          const screenY = size * row + 39 - y + Math.round(v * 0.57)
          sheet.data.writeUInt32BE(parseInt(ramps[material][index] + 'ff', 16),
            (screenY * sheet.width + x) * 4)
        }
      }
    }
  }
}
writeFileSync(new URL('compass.png', import.meta.url), PNG.sync.write(sheet))
