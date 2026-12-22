// Run against the same file:// page a reader opens. Optional screenshots for review.
import assert from 'node:assert/strict'
import { mkdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { chromium } from '@playwright/test'
import { PNG } from 'pngjs'

const out = process.argv[2]
if (out) mkdirSync(out, { recursive: true })
const scenes = [
  ['瑠璃の貯水殿', 'cistern', 240, 124],
  ['氷の渡り廊下', 'sluice', 240, 128],
  ['第七格納庫', 'relay', 240, 48],
  ['星読みの岬', 'tide', 240, 128],
]
const load = name => PNG.sync.read(readFileSync(new URL(name + '.png', import.meta.url)))
for (const [, id, width, count] of [...scenes, ['水の魔法', 'spray', 240, 128]]) {
  const image = load(id)
  assert.equal(image.width, width)
  assert.equal(image.height, width * 2 / 3)
  const colors = new Set()
  for (let i = 0; i < image.data.length; i += 4) colors.add(image.data.readUInt32BE(i))
  assert.equal(colors.size, count)
}

// Switching the spell should leave the status panel and waterfall intact.
const encounter = load('cistern')
const spell = load('spray')
for (let y = 0; y < 137; y++) {
  const start = y * 240 * 4
  const end = start + (y < 30 ? 240 : 65) * 4
  assert.ok(encounter.data.subarray(start, end).equals(spell.data.subarray(start, end)),
    'Unlit area changed on row ' + y)
}
assert.notEqual(encounter.data.readUInt32BE(4 * (97 * 240 + 139)),
  spell.data.readUInt32BE(4 * (97 * 240 + 139)))

const browser = await chromium.launch()
try {
  for (const width of [1280, 390]) {
    const page = await browser.newPage({ viewport: { width, height: 900 } })
    const errors = []
    page.on('pageerror', error => errors.push(error))
    const click = name => page.getByRole('button', { name, exact: true }).click()
    await page.goto(new URL('index.html', import.meta.url).href)
    let views = 0
    for (const [index, [title, id, w]] of scenes.entries()) {
      await click(title)
      assert.equal(await page.locator('aside h2').innerText(), title)
      const number = (await page.locator('#number').innerText()).split(' ')[0]
      assert.equal(number, String(index + 1).padStart(2, '0'))
      const modes = ['ドット絵', '原画', '部分拡大']
      if (id === 'cistern') modes.push('水の魔法')
      assert.equal(await page.locator('#spell').isVisible(), id === 'cistern')
      if (id === 'sluice') assert.equal(await page.locator('#art').getAttribute('src'), 'sluice.png')
      for (const mode of modes) {
        views++
        await click(mode)
        const actual = await page.locator('#art').evaluate(async img => {
          await img.decode()
          return [img.naturalWidth, img.style.transform, img.src]
        })
        const png = mode === '水の魔法' ? 'spray.png' : (mode === '原画' ? 'original/' : '') + id + '.png'
        assert.deepEqual(actual, [mode === '原画' ? 1536 : w, mode === '部分拡大' ? 'scale(2.5)' : '',
          new URL(png, import.meta.url).href])
        assert.equal(await page.locator('#save').getAttribute('href'), png)
        if (width === 1280 && mode !== '部分拡大') {
          const [tab] = await Promise.all([page.waitForEvent('popup'), page.locator('#save').click()])
          await tab.waitForLoadState()
          assert.equal(tab.url(), actual[2])
          assert.equal(await tab.locator('img').evaluate(img => img.naturalWidth), actual[0])
          await tab.close()
        }
        if (out && ['ドット絵', '水の魔法'].includes(mode) && width === 1280)
          await page.locator('#art').screenshot({ path: join(out, png.replace('.png', '-display.png')) })
        assert.ok(await page.evaluate(() => document.body.scrollWidth <= window.innerWidth))
        if (out) await page.screenshot({ path: join(out, width + '-' + id + '-' + mode + '.png'), fullPage: true })
      }
    }
    const sprite = page.locator('.sprite')
    const slider = page.getByRole('slider')
    await slider.press('Home')
    const frames = new Set()
    for (let i = 0; i < 16; i++) {
      if (i > 0) await slider.press('ArrowRight')
      assert.equal(await page.locator('#angle').innerText(), (22.5 * i) + '°')
      for (const light of ['右から照明', '左から照明']) {
        await click(light)
        frames.add((await sprite.screenshot()).toString('base64'))
      }
    }
    assert.equal(frames.size, 32)
    assert.deepEqual(errors, [])
    console.log(width + 'px · ' + views + ' gallery views, 32 distinct compass renders')
    await page.close()
  }
} finally {
  await browser.close()
}
