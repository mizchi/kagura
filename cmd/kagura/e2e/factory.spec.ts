import {test, expect} from '@playwright/test';
import {execFileSync} from 'node:child_process';
import {createServer, type Server} from 'node:http';
import type {AddressInfo} from 'node:net';
import {PNG} from 'pngjs';
import {chmodSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {delimiter, join, resolve} from 'node:path';

/** One turn in a saved review. */
interface Decision {action: string; after: {ally: number}}
/** One answer of the model that plays for the first time. */
interface Prediction {id: string; prediction: string}

test('guard factory produces a playable A/B game with the substituted motion', async ({page}) => {
  const root = resolve(import.meta.dirname, '../../..');
  const dir = mkdtempSync(join(tmpdir(), 'kagura-factory-e2e-'));
  let server: Server | undefined;
  const run = (exe: string, args: string[], cwd = dir) => execFileSync(exe, args, {cwd, encoding:'utf8', timeout:120_000});
  try {
    run(process.execPath,[join(root, 'cmd/kagura/main.ts'), 'new', '--web', '--factory', 'guard']);
    run('pnpm',['install']);
    run('pnpm',['factory','--use','motion=factory/pipelines/reduced-motion.json']);
    const bundle = JSON.parse(readFileSync(join(dir,'factory-output.json'),'utf8'));
    expect(bundle.artifacts.motion.distance).toBe(0);
    const evidence = JSON.parse(readFileSync(join(dir,'.factory-runs',bundle.run,'balance-2.json'),'utf8')).evidence;
    expect(evidence.cases).toHaveLength(8);
    run(process.execPath,[join(root, 'node_modules/typescript/bin/tsc'),'-p',dir]);
    run('pnpm',['build']);
    const files = server = createServer((req,res) => {
      const url = new URL(req.url!, 'http://localhost');
      const file = join(dir, 'dist', url.pathname === '/' ? 'index.html' : url.pathname);
      try {
        res.setHeader('Content-Type', file.endsWith('.js') ? 'text/javascript' : 'text/html');
        res.end(readFileSync(file));
      } catch { res.writeHead(404).end(); }
    });
    await new Promise<void>(resolve => files.listen(0, '127.0.0.1', resolve));
    await page.goto(`http://127.0.0.1:${(files.address() as AddressInfo).port}/`);
    await expect.poll(async () => {
      const {data} = PNG.sync.read(await page.locator('#app').screenshot());
      const colors = new Set();
      for (let i = 0; i < data.length; i += 4) colors.add(data.readUInt32BE(i) >>> 8);
      return [bundle.artifacts.modeling.guardColor, bundle.artifacts.modeling.foeColor]
        .every((color: string) => colors.has(parseInt(color.slice(1), 16)));
    }).toBe(true);
    for (const variant of ['A','B']) {
      await page.selectOption('#variant',variant);
      await page.selectOption('#situation','0');
      await page.click('#guard');
      await expect(page.locator('#cue')).toContainText('Intercepted');
      if (variant === evidence.candidate) {
        await expect(page.locator('#cue')).toContainText('Strike damage 5 / Enemy HP 5');
      }
      await page.click('#strike');
      await expect(page.locator('#status')).toHaveText(variant === evidence.candidate ? 'Ally HP 3 · Enemy HP 0' : 'Ally HP 3 · Enemy HP 3');
      await page.selectOption('#situation','1');
      await page.click('#guard');
      await page.click('#strike');
      await expect(page.locator('#cue')).toContainText('Ally fell');
      await page.click('#reset');
      await page.click('#strike');
      await page.click('#strike');
      await expect(page.locator('#cue')).toContainText('Enemy defeated');
    }
    await page.selectOption('#variant', evidence.candidate);
    const cue = page.locator('#cue');
    const status = page.locator('#status');
    const guard = page.locator('#guard');
    const strike = page.locator('#strike');
    const watch = async (name: string) => {
      await page.selectOption('#situation', {label:name});
      await expect(status).toHaveText('Ally HP 3 · Enemy HP 7');
      await expect(cue).toHaveText('Enemy aims at your ally');
      await guard.click();
      await expect(cue).toContainText('Strike damage 5 / Enemy HP 7');
    };
    await watch('Watch I');
    await expect(cue).toHaveText(/^Enemy aims at your ally · Strike damage 5 \/ Enemy HP 7/);
    await strike.click();
    await expect(status).toHaveText('Ally HP 0 · Enemy HP 2');
    await expect(cue).toHaveText('Ally fell. · Strike −5');
    await page.click('#reset');
    await guard.click();
    await guard.click();
    await expect(status).toHaveText('Ally HP 3 · Enemy HP 7');
    await expect(cue).toHaveText(/^Enemy is recovering · Strike damage 5 \/ Enemy HP 7/);
    await watch('Watch II');
    await expect(cue).toContainText('Enemy is recovering');
    await strike.click();
    await expect(status).toHaveText('Ally HP 3 · Enemy HP 2');

    await page.getByText('Record playtest', {exact:true}).click();
    await page.selectOption('#preferred',evidence.candidate);
    await page.fill('#reason','I guarded the ambush and attacked the opening.');
    const download = page.waitForEvent('download');
    await page.click('#save');
    const review = JSON.parse(readFileSync(await (await download).path(),'utf8'));
    expect(review.run).toBe(bundle.run);
    expect(review.trials).toHaveLength(9);
    expect(review.trials[0].decisions.map((d: Decision) => d.action)).toEqual(['guard','strike']);
    expect(review.trials.slice(-3).map((trial: {decisions: Decision[]}) => trial.decisions.at(-1)?.after.ally)).toEqual([0,3,3]);
    expect(review.preferred).toBe(evidence.candidate);
  } finally {
    server?.closeAllConnections();
    server?.close();
    rmSync(dir,{recursive:true,force:true});
  }
});

test('AI pipeline retries one rejected design and verifies the independent editor citation', () => {
  test.skip(process.platform === 'win32', 'The fixture is a POSIX executable');
  const dir = mkdtempSync(join(tmpdir(), 'kagura-factory-roles-'));
  const game = join(dir,'game');
  try {
    mkdirSync(join(dir,'bin'));
    const agent = join(dir,'bin','codex');
    copyFileSync(join(import.meta.dirname,'fixtures','factory-agent.cjs'),agent);
    chmodSync(agent,0o755);
    const env = {...process.env, PATH:join(dir,'bin') + delimiter + process.env.PATH};
    execFileSync(process.execPath,[resolve(import.meta.dirname,'../main.ts'),'new',game,'--web','--factory','guard']);
    const args = ['factory/run.mjs','--use','balance=factory/pipelines/balance-ai.json'];
    execFileSync(process.execPath,args,{cwd:game,env});
    const json = (path: string) => JSON.parse(readFileSync(join(game,path),'utf8'));
    const published = json('factory-output.json');
    const evidence = (name: string) => json(`.factory-runs/${published.run}/${name}.json`);
    expect(evidence('balance-3').needsEdit).toContain('counterattack');
    expect(evidence('balance-2-revision').value.counterBonus).toBe(3);
    const {decisions,review} = evidence('balance-4-revision').evidence;
    expect(decisions.find((d: Prediction) => d.id === review.id)?.prediction).toBe(review.prediction);
    const candidate = evidence('balance-3-revision').evidence.candidate;
    const secondDecision = (index: number) => decisions.find((d: Prediction) => d.id === `${candidate}/${index}/2`);
    expect(secondDecision(3)).toMatchObject({action:'guard', result:{ally:3, foe:7}, observation:{
      cue:expect.stringMatching(/^Enemy aims at your ally · Strike damage 5 \/ Enemy HP 7/),
    }});
    expect(secondDecision(4)).toMatchObject({action:'strike', result:{ally:3, foe:2}, observation:{
      cue:expect.stringMatching(/^Enemy is recovering · Strike damage 5 \/ Enemy HP 7/),
    }});
    expect(() => execFileSync(process.execPath,args,{cwd:game,
      env:{...env,KAGURA_TEST_BAD_CITATION:'1'},stdio:'pipe'})).toThrow(/Unverified editor assessment/);
    expect(json('factory-output.json')).toEqual(published);
  } finally {
    rmSync(dir,{recursive:true,force:true});
  }
});
