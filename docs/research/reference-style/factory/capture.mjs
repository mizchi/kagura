// Run after build.py. Capture decoded canvas pixels for the existing extractor.
import { chromium } from "@playwright/test";
import { mkdir, writeFile } from "node:fs/promises";
import { resolve, join } from "node:path";
import { pathToFileURL } from "node:url";

const [viewer, out] = process.argv.slice(2);
if (!viewer || !out) throw new Error("Usage: node capture.mjs viewer.html output_directory");
const browser = await chromium.launch({
  executablePath: process.env.CHROMIUM_PATH || undefined,
  args: ["--no-sandbox", "--disable-dev-shm-usage"],
});
try {
  const page = await browser.newPage();
  await page.goto(pathToFileURL(resolve(viewer)).href);
  for (const scene of ["guard", "card"]) {
    await page.selectOption("#scene", scene);
    for (const brush of ["mixed", "border", "sparks", "frames"]) {
      await page.selectOption("#a", brush);
      const panels = await page.evaluate(() => {
        const slider = document.querySelector("#frame");
        const ordered = [23, 23, 23, 23, 23, 23, ...Array.from({length: 24}, (_, i) => i)];
        return ordered.map(frame => {
          slider.value = frame;
          slider.dispatchEvent(new Event("input"));
          return Array.from(document.querySelectorAll("canvas"), c => c.toDataURL().split(",")[1]);
        });
      });
      for (const [index, timing] of ["early", "late"].entries()) {
        const dir = join(out, [scene, timing, brush].join("-"));
        await mkdir(dir, {recursive: true});
        await Promise.all(panels.map((p, i) =>
          writeFile(join(dir, String(i).padStart(3,"0")+".png"), Buffer.from(p[index], "base64"))
        ));
      }
    }
  }
  // Exercise the second interaction axis and the playback control as well.
  await page.selectOption("#axis", "brush");
  await page.selectOption("#a", "border");
  await page.selectOption("#b", "sparks");
  await page.locator("#play").click();
  await page.waitForFunction(() => document.querySelector("#frame").value === "23");
} finally {
  await browser.close();
}
