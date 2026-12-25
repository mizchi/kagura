import { test, expect } from "@playwright/test";

async function play(page, example) {
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto("/");
  await page.getByLabel("Examples", { exact: true }).selectOption(example);
  const controls = page.getByRole("group", { name: "Project controls" });
  await expect(page.locator(".game-frame")).toHaveAttribute(
    "data-ready",
    "true",
    { timeout: 30000 },
  );
  await expect.poll(() => updates(page)).toBeGreaterThan(5);
  return { errors, controls };
}
const updates = (page) =>
  page.evaluate(
    () =>
      document.querySelector(".game-frame").contentWindow.kaguraDevtools.state()
        .updates,
  );
const frames = (page, count = 8) =>
  page.evaluate(
    (count) =>
      new Promise((resolve) => {
        const tick = () =>
          count-- > 0 ? requestAnimationFrame(tick) : resolve();
        tick();
      }),
    count,
  );

test("opening a project starts the game in the runtime view", async ({
  page,
}) => {
  const { errors, controls } = await play(page, "physics2d_demo");
  await expect(page.locator(".runtime-status")).toContainText("Running");
  await expect(
    controls.getByRole("button", { name: "Play", exact: true }),
  ).toBeDisabled();
  // Edit returns to the authoring view and does not start the game again.
  await controls.getByRole("button", { name: "Edit", exact: true }).click();
  await expect(page.locator(".game-frame")).toHaveCount(0);
  // Switching projects replaces the running game.
  await page.getByLabel("Examples", { exact: true }).selectOption("flappy_bird");
  await expect(page.locator(".project-current")).toHaveText("Flappy Bird");
  await expect(page.locator(".game-frame")).toHaveAttribute(
    "data-ready",
    "true",
    { timeout: 30000 },
  );
  await expect(page.locator(".game-frame")).toHaveCount(1);
  // Projects the browser cannot run open in the editor.
  await page
    .getByLabel("Examples", { exact: true })
    .selectOption("model_assets");
  await expect(page.getByRole("status")).toContainText("Opened project");
  await expect(page.locator(".game-frame")).toHaveCount(0);
  expect(errors).toEqual([]);
});

test("play=0 opens a project without starting it", async ({ page }) => {
  await page.goto("/?example=physics2d_demo&play=0");
  await expect(page.getByRole("status")).toContainText("Opened project");
  await frames(page, 30);
  await expect(page.locator(".game-frame")).toHaveCount(0);
  await expect(
    page
      .getByRole("group", { name: "Project controls" })
      .getByRole("button", { name: "Play", exact: true }),
  ).toBeEnabled();
});

for (const example of ["physics2d_demo", "vesper"])
  test("a game without debug code pauses, steps and resumes: " + example, async ({
    page,
  }) => {
    const { errors, controls } = await play(page, example);
    await controls.getByRole("button", { name: "Pause", exact: true }).click();
    await expect(page.locator(".runtime-status")).toContainText("Paused");
    const stopped = await updates(page);
    await frames(page);
    expect(await updates(page)).toBe(stopped);
    await controls.getByRole("button", { name: "Step", exact: true }).click();
    await expect.poll(() => updates(page)).toBe(stopped + 1);
    await frames(page);
    expect(await updates(page)).toBe(stopped + 1);
    await controls.getByRole("button", { name: "Resume", exact: true }).click();
    await expect.poll(() => updates(page)).toBeGreaterThan(stopped + 5);
    expect(errors).toEqual([]);
  });

/** Page position of a scene node's centre in the game image. */
const onScreen = (page, id) =>
  page.evaluate((id) => {
    const frame = document.querySelector(".game-frame"),
      outer = frame.getBoundingClientRect(),
      scale = outer.width / frame.clientWidth,
      local = frame.contentDocument
        .querySelector("canvas")
        .getBoundingClientRect(),
      edges = frame.contentWindow.kaguraDevtoolsScene.outline(id);
    const middle = (values) =>
      values.reduce((sum, value) => sum + value, 0) / values.length;
    const x = middle(edges.flatMap((e) => [e[0], e[2]])),
      y = middle(edges.flatMap((e) => [e[1], e[3]]));
    return {
      x: outer.left + (local.left + x * local.width) * scale,
      y: outer.top + (local.top + y * local.height) * scale,
    };
  }, id);

test("clicking a 3D object selects and outlines it", async ({ page }) => {
  const { errors, controls } = await play(page, "arena3d");
  const layer = page.getByLabel("Scene object picking");
  const outline = page.locator(".runtime-scene-outline");
  // Clicks belong to the player while the game runs.
  await expect(layer).toBeHidden();
  await controls.getByRole("button", { name: "Pause", exact: true }).click();
  await expect(layer).toBeVisible();
  await expect(outline).toBeHidden();
  const player = await page.evaluate(() => {
    const visit = (nodes) => nodes.flatMap((n) => [n, ...visit(n.children)]);
    return visit(kagura.runtime.hierarchy()).find((n) => n.subject === "player")
      .id;
  });
  const details = page.getByRole("region", { name: "Selected scene node" });
  let at = await onScreen(page, player);
  await page.mouse.click(at.x, at.y);
  await expect(details).toContainText(player);
  await expect(outline).toBeVisible();
  await expect(outline.locator("path")).toHaveAttribute("d", /^M/);
  await expect(page.locator(".graph-subject.selected")).toHaveText("Player");
  await page.screenshot({ path: test.info().outputPath("picked.png") });

  // The same spot again selects what is behind the player.
  await page.mouse.click(at.x, at.y);
  await expect(details).not.toContainText(player);
  await expect(page.locator("[data-scene-id].selected > summary")).toBeVisible();

  // The observer camera picks with a click and still turns with a drag.
  await page.getByRole("button", { name: "Free camera", exact: true }).click();
  // High enough that no crate stands in front of the player.
  await page.evaluate(() => {
    kagura.runtime.devtools.camera.orbit(0.9, 0.35);
    kagura.runtime.devtools.camera.dolly(2.2);
  });
  await frames(page, 4);
  at = await onScreen(page, player);
  const view = () =>
    page.evaluate(() => kagura.runtime.devtools.camera.state().view);
  const before = await view();
  await page.mouse.click(at.x, at.y);
  await expect(details).toContainText(player);
  expect(await view()).toEqual(before);
  const drawn = await outline.locator("path").getAttribute("d");
  await page.mouse.move(at.x, at.y);
  await page.mouse.down();
  await page.mouse.move(at.x + 80, at.y, { steps: 4 });
  await page.mouse.up();
  expect(await view()).not.toEqual(before);
  await expect(details).toContainText(player);
  await expect(outline.locator("path")).not.toHaveAttribute("d", drawn);
  expect(errors).toEqual([]);
});

// These draw without a scene tree: Studio builds theirs from what they record.
for (const [example, node, subject] of [
  ["physics3d_demo", "bodies/3"],
  ["hacknslash_3d", "player", "Hunter"],
])
  test(`clicking selects what ${example} draws`, async ({ page }) => {
    const { errors, controls } = await play(page, example);
    await controls.getByRole("button", { name: "Pause", exact: true }).click();
    await expect(page.getByLabel("Scene object picking")).toBeVisible();
    const at = await onScreen(page, node);
    await page.mouse.click(at.x, at.y);
    await expect(
      page.getByRole("region", { name: "Selected scene node" }),
    ).toContainText(node);
    await expect(
      page.locator(".runtime-scene-outline").locator("path"),
    ).toHaveAttribute("d", /^M/);
    if (subject)
      await expect(page.locator(".graph-subject.selected")).toHaveText(subject);
    expect(errors).toEqual([]);
  });

test("the observer camera explores a paused scene without touching the player", async ({
  page,
}) => {
  const { errors, controls } = await play(page, "arena3d");
  await controls.getByRole("button", { name: "Pause", exact: true }).click();
  const observe = () =>
    page.evaluate(() => kagura.runtime.observe().state);
  const camera = () =>
    page.evaluate(() => kagura.runtime.devtools.camera.state());
  const before = await observe(),
    start = await camera();
  expect(start.detached).toBe(false);

  const toggle = page.getByRole("button", { name: "Free camera", exact: true });
  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-pressed", "true");
  const layer = page.getByRole("application", { name: "Free camera" });
  const box = await layer.boundingBox();
  const [x, y] = [box.x + box.width / 2, box.y + box.height / 2];
  await page.mouse.move(x, y);
  await page.mouse.down();
  await page.mouse.move(x + 120, y + 40, { steps: 6 });
  await page.mouse.up();
  await page.mouse.wheel(0, 400);
  await page.keyboard.down("KeyW");
  await frames(page, 12);
  await page.keyboard.up("KeyW");
  const moved = await camera();
  expect(moved.player).toEqual(start.player);
  expect(moved.view.position).not.toEqual(start.view.position);
  expect(moved.view.target).not.toEqual(start.view.target);

  // Select a generated node in the tree, read what the engine computed, look at it.
  await page.getByRole("button", { name: "Render nodes" }).click();
  const id = await page.evaluate(() => {
    const visit = (nodes) =>
      nodes.flatMap((n) => [n, ...visit(n.children)]);
    return visit(kagura.runtime.hierarchy()).find((n) =>
      n.subject?.startsWith("prop:"),
    ).id;
  });
  await page.locator(`[data-scene-id="${id}"] > summary`).click();
  const details = page.getByRole("region", { name: "Selected scene node" });
  await expect(details).toContainText(id);
  await expect(details).toContainText("World position");
  await details.getByRole("button", { name: "Focus camera" }).click();
  const target = (await camera()).view.target;
  const node = await page.evaluate(
    (id) => kagura.runtime.devtools.node(id),
    id,
  );
  target.forEach((v, i) => expect(v).toBeCloseTo(node.sphere.center[i], 3));
  await page.screenshot({ path: test.info().outputPath("observer.png") });

  expect(await observe()).toEqual(before);
  await layer.press("Escape");
  await expect(layer).toBeHidden();
  expect((await camera()).view).toEqual(start.view);

  // A game that owns its pause still steps exactly one update.
  const tick = await updates(page);
  await controls.getByRole("button", { name: "Step", exact: true }).click();
  expect(before.frameCount).toBeGreaterThan(0);
  await expect
    .poll(async () => (await observe()).frameCount)
    .toBe(before.frameCount + 1);
  await frames(page);
  expect((await observe()).frameCount).toBe(before.frameCount + 1);
  await expect(page.locator(".runtime-status")).toHaveText("Paused");
  expect(await updates(page)).toBeGreaterThan(tick);
  expect(errors).toEqual([]);
});
