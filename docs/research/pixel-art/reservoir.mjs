// Original 7x7 bitmap lettering. Each row is a seven-bit mask, MSB on the left.
const glyphs = {
  カ:[16,16,126,18,18,34,70], イ:[2,4,8,24,104,8,8],
  ロ:[0,126,66,66,66,66,126], ウ:[8,127,65,65,2,4,24],
  ミ:[48,12,0,48,12,96,28], ナ:[8,8,127,8,8,16,32],
  セ:[32,32,127,33,38,32,31], ラ:[62,0,127,1,2,4,24],
  ル:[4,20,20,20,21,38,68], リ:[34,34,34,34,2,4,24],
  パ:[2,5,18,20,34,34,65], の:[0,28,42,73,73,81,38],
  し:[32,32,32,32,33,34,28], お:[32,122,33,46,113,49,38],
  '！':[8,8,8,8,8,0,8], '　':[0,0,0,0,0,0,0],
  あ:[16,62,16,62,85,89,50], ら:[24,4,32,46,49,1,14],
  わ:[32,32,118,57,97,33,38], れ:[32,38,121,49,97,33,33],
  た:[32,124,32,46,32,72,71], が:[18,17,122,21,37,36,76],
  ふ:[24,4,8,4,42,73,24], き:[8,62,4,127,2,32,30],
  H:[68,68,68,124,68,68,68], P:[120,68,68,120,64,64,64],
  M:[68,108,84,84,68,68,68],
  0:[56,68,68,68,68,68,56], 1:[16,48,16,16,16,16,56],
  2:[56,68,4,8,16,32,124], 3:[120,4,4,56,4,4,120],
  4:[8,24,40,72,124,8,8], 5:[124,64,64,120,4,4,120],
  6:[56,64,64,120,68,68,56], 7:[124,4,8,16,32,32,32],
  8:[56,68,68,56,68,68,56], 9:[56,68,68,60,4,4,56],
}

const party = [
  ['カイ', 124, 36, 'ff9947'], ['ロウ', 156, 24, 'f8d859'],
  ['ミナ', 98, 63, '66e873'], ['セラ', 87, 92, '62e8ff'],
]

export function drawStatus(image, spell) {
  const rect = (x, y, w, h, hex) => {
    const color = parseInt(hex + 'ff', 16)
    for (let dy = 0; dy < h; dy++)
      for (let dx = 0; dx < w; dx++)
        image.data.writeUInt32BE(color, 4 * ((y + dy) * image.width + x + dx))
  }
  function text(x, y, line, step, color) {
    for (const letter of line) {
      glyphs[letter].forEach((row, v) => {
        for (let u = 0; u < 7; u++)
          if (row & (64 >> u)) rect(x + u, y + v, 1, 1, color)
      })
      x += step
    }
  }
  const white = 'fcffff'
  rect(0, 0, 240, 30, '030719')
  rect(1, 0, 238, 29, 'a5bdcd')
  rect(2, 1, 236, 27, '061236')
  rect(3, 2, 234, 9, '103959')
  party.forEach(([name, hp, mp, color], i) => {
    const x = 7 + i * 58
    rect(x, 5, 5, 3, color)
    rect(x + 1, 4, 3, 5, color)
    rect(x + 1, 5, 1, 1, white)
    text(x + 9, 3, name, 8, white)
    if (i) rect(x - 5, 3, 1, 23, '345384')
    text(x, 12, 'HP', 6, 'a9ebff')
    text(x, 20, 'MP', 6, 'a9ebff')
    for (const [y, value, max, tint] of [[12, hp, 165, '27a99c'], [20, mp, 100, '474acc']]) {
      rect(x + 14, y + 2, 16, 3, '203967')
      rect(x + 14, y + 2, Math.round(16 * value / max), 3, tint)
      text(x + 50 - String(value).length * 6, y, String(value), 6, white)
    }
  })
  rect(0, 137, 240, 23, '000000')
  text(7, 144, spell ? 'ルリウパの　しおふき！' : 'ルリウパが　あらわれた！', 9, white)
  for (let i = 0; i < 4; i++) rect(224 + i, 147 + i, 7 - 2 * i, 1, 'ff8453')
}

// A separate still at the brightest point of the water spell. The core and
// transparent outer arcs are snapped into the scene palette before lettering.
export function waterLight(rgb, x, y) {
  const u = x - 65
  if (u < 0) return rgb
  const t = u / 110
  const ripple = (Math.sin(x * 0.21 + y * 0.08) + Math.sin(y * 0.39 - x * 0.14)) * t
  const v = y - 101 + Math.sin(t * Math.PI) * 5 + ripple * 1.7
  const radius = 4 + 26 * Math.min(t, 1) + ripple * 2.1
  const jet = Math.exp(-((v / radius) ** 2) * 1.8 - ((t - 0.48) ** 6) * 48)
  const ring = Math.hypot((u - 93) * 0.77, v) + ripple
  const crest = Math.exp(-((ring - 21) ** 2) / 26) * Math.max(0, v * -0.03 + 0.44)
  const mist = Math.exp(-((ring / 33) ** 2))
  const glint = Math.sin(x * 13 + y * 37) * Math.sin(x * 41 - y * 19) > 0.974
  const light = jet + 0.48 * crest + (glint ? 1.58 : 0.34) * mist
  return rgb.map((c, i) => Math.min(255, c + [138, 224, 320][i] * light))
}
