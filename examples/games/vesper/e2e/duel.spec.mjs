import { expect, test } from "@playwright/test";

async function boot(page) {
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  page.on("console", (message) => {
    if (message.type() === "error") errors.push(message.text());
  });
  await page.goto("/");
  await expect(page.locator("#app")).toBeVisible();
  await page.waitForFunction(() => window.vesper?.state?.tick > 0);
  return errors;
}

const state = (page) => page.evaluate(() => window.vesper.state);
const motion = (page, name) =>
  page.waitForFunction(
    (expected) => window.vesper.state.motion === expected,
    name,
  );

test("lock, close distance, cast, die and restart at full strength", async ({
  page,
}) => {
  const errors = await boot(page);
  await page.keyboard.press("q");
  await page.waitForFunction(() => window.vesper.state.locked);
  await page.keyboard.down("w");
  await page.waitForFunction(() => window.vesper.state.enemy === "sweep");
  await page.keyboard.up("w");
  await page.keyboard.press("e");
  await page.waitForFunction(() => window.vesper.state.boss < 600);
  expect(await state(page)).toMatchObject({
    boss: 513,
    focus: 25,
    awake: true,
  });
  await page.keyboard.press("h");
  await page.waitForFunction(() => window.vesper.state.paused);
  const paused = await state(page);
  await page.keyboard.press("j");
  await page.evaluate(
    () =>
      new Promise((resolve) =>
        requestAnimationFrame(() => requestAnimationFrame(resolve)),
      ),
  );
  expect(await state(page)).toEqual(paused);
  await page.keyboard.press("h");
  await page.waitForFunction(() => window.vesper.state.hp === 0);
  await page.keyboard.press("Enter");
  await page.waitForFunction(() => !window.vesper.state.awake);
  expect(await state(page)).toMatchObject({
    hp: 120,
    stamina: 100,
    focus: 50,
    flasks: 3,
    boss: 600,
    locked: false,
    motion: "ready",
  });
  expect(errors).toEqual([]);
});

test("clicks trigger distinct attacks, block releases, and a tap rolls", async ({
  page,
}) => {
  const errors = await boot(page);
  await page.mouse.click(300, 260);
  await motion(page, "cut1");
  await motion(page, "ready");
  await page.keyboard.down("Shift");
  await page.mouse.click(300, 260);
  await page.keyboard.up("Shift");
  await motion(page, "heavy");
  await motion(page, "ready");
  await page.mouse.down({ button: "right" });
  await motion(page, "guard");
  await page.mouse.up({ button: "right" });
  await motion(page, "ready");
  await page.keyboard.press("Space");
  await motion(page, "roll");
  await motion(page, "ready");
  expect((await state(page)).z).toBeGreaterThan(8);
  expect(errors).toEqual([]);
});

test("standard gamepad supports stick movement, lock, jump and guide", async ({
  page,
}) => {
  await page.addInitScript(() => {
    window.testPad = {
      index: 0,
      connected: true,
      mapping: "standard",
      axes: [0, 0, 0, 0],
      buttons: [],
    };
    navigator.getGamepads = () => [window.testPad];
  });
  const errors = await boot(page);
  await page.evaluate(() => {
    window.testPad.axes[0] = 0.85;
    window.testPad.buttons[11] = { pressed: true, value: 1 };
  });
  await page.waitForFunction(() => window.vesper.state.x > 0.3);
  expect(await state(page)).toMatchObject({ pad: true, locked: true });
  await page.evaluate(() => {
    window.testPad.axes[0] = 0;
    window.testPad.buttons = [{ pressed: true, value: 1 }];
  });
  await motion(page, "jump");
  await page.evaluate(() => {
    window.testPad.buttons[9] = { pressed: true, value: 1 };
  });
  await page.waitForFunction(() => window.vesper.state.paused);
  expect(errors).toEqual([]);
});

test("the blade rush peaks before contact and heavy blows ring longer", async ({
  page,
}) => {
  const errors = await boot(page);
  const pcm = await page.evaluate(async () => {
    const { voices } = await import("/assets/host.mjs");
    const result = {};
    for (const cue of ["heave", "swing", "hit", "heavy"]) {
      const ctx = new OfflineAudioContext(2, 48000, 48000);
      const bus = voices(ctx);
      bus.enable();
      bus.sound(cue);
      const data = (await ctx.startRendering()).getChannelData(0);
      // Track energy in 10 ms blocks. The swing starts 100 ms before contact.
      const energy = new Array(100).fill(0);
      let peak = 0;
      for (let i = 0; i < data.length; i++) {
        energy[Math.floor(i / 480)] += data[i] * data[i];
        peak = Math.max(peak, Math.abs(data[i]));
      }
      result[cue] = {
        peak,
        loudest: 10 * energy.indexOf(Math.max(...energy)),
        tail: Math.max(...energy.slice(16)),
      };
    }
    return result;
  });
  for (const { peak } of Object.values(pcm)) {
    expect(peak).toBeGreaterThan(0.01);
    expect(peak).toBeLessThan(1);
  }
  for (const rush of [pcm.heave, pcm.swing]) {
    expect(rush.loudest).toBeGreaterThanOrEqual(60);
    expect(rush.loudest).toBeLessThan(100);
  }
  expect(pcm.heavy.tail).toBeGreaterThan(pcm.hit.tail * 4);
  expect(errors).toEqual([]);
});
