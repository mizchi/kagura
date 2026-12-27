import { test, expect, type Page } from "@playwright/test";
import { execFileSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import { PNG } from "pngjs";

const root = resolve(import.meta.dirname, "../../..");
const button = (page: Page, name: string) => page.getByRole("button", { name, exact: true });
async function download(page: Page, name: string) {
  const event = page.waitForEvent("download");
  await button(page, name).click();
  const file = await event;
  return { name: file.suggestedFilename(), buffer: await readFile(await file.path()) };
}
const pixels = (page: Page) => page.locator("#preview").evaluate((el: HTMLCanvasElement) => el.toDataURL());

test("edit, undo and reopen a project, then compare the runtime recipe and sheet", async ({ page }) => {
  await page.goto("/");
  await button(page, "爆発").click();
  await button(page, "別案 1").click();
  const before = await pixels(page);
  await button(page, "複製").click();
  await page.getByRole("combobox", { name: "形" }).selectOption("Seal");
  await page.getByRole("slider", { name: "位置 X" }).fill("9");
  await button(page, "↓ 奥").click();
  const edited = await pixels(page);
  expect(edited).not.toEqual(before);
  const saved = await download(page, "編集データを保存");
  const doc = JSON.parse(saved.buffer.toString());
  expect(doc.layers).toHaveLength(7);
  expect(doc.layers[5]).toMatchObject({ kind: "Seal", x: 9 });
  await button(page, "削除").click();
  expect(await pixels(page)).toEqual(before);
  await button(page, "↶ 戻す").click();
  expect(await pixels(page)).toEqual(edited);
  await button(page, "雷撃").click();
  await page.locator("#file").setInputFiles({ ...saved, mimeType: "application/json" });
  await expect.poll(() => pixels(page)).toEqual(edited);
  const recipe = await download(page, "↓ レシピを書き出す");
  const cli = execFileSync("moon", ["run", "editor/asset-pipeline/builder/cli", "--target", "js"], {
    cwd: root, input: saved.buffer, maxBuffer: 8000000,
  });
  expect(recipe.buffer.equals(Buffer.from(cli.toString().trim()))).toBe(true);

  await button(page, "白").click();
  await page.getByRole("checkbox", { name: "前後のコマ" }).check();
  expect(await pixels(page)).not.toEqual(edited);
  const sheet = await download(page, "PNG シート");
  const png = PNG.sync.read(sheet.buffer);
  expect([png.width, png.height]).toEqual([768, 288]);
  // Frame 5 in the sheet must exactly match the preview without onion skin.
  const preview = PNG.sync.read(Buffer.from(edited.split(",")[1], "base64"));
  const tile = new PNG({ width: 96, height: 96 });
  PNG.bitblt(png, tile, 4 * 96, 0, 96, 96, 0, 0);
  expect(tile.data.equals(preview.data)).toBe(true);
  expect(tile.data[3]).toBe(0);
});

test("seek, loop, and keep the work intact on a bad import at phone width", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/");
  await expect(button(page, "交差斬り")).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390);
  await button(page, "18コマ目").click();
  await button(page, "次のコマ").click();
  const counter = page.locator("#counter");
  await expect(counter).toHaveText("1 / 18");
  await button(page, "▶︎ 再生").click();
  await expect(counter).not.toHaveText("1 / 18");
  await page.getByRole("slider", { name: "角度" }).fill("30");
  await expect(button(page, "Ⅱ 停止")).toBeVisible({timeout: 1000});
  await button(page, "Ⅱ 停止").click();
  await page.getByRole("slider", { name: "コマ位置" }).fill("4");
  const before = await pixels(page);
  await page.locator("#file").setInputFiles({
    name: "wrong.json", mimeType: "application/json", buffer: Buffer.from('{"layers":[]}'),
  });
  await expect(page.getByRole("alert")).toBeVisible();
  expect(await pixels(page)).toEqual(before);
});
