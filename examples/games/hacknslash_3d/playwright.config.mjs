import { defineConfig } from '@playwright/test';
// HUNTER_GPU=vulkan: Linux, for example Mesa's lavapipe
// (VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json). SwiftShader loses the device.
const gpu = process.env.HUNTER_GPU ?? (process.platform === 'darwin' ? 'metal' : 'swiftshader');
const metal = gpu === 'metal';
const gpuArgs = {
  metal: ['--enable-gpu','--use-angle=metal'],
  vulkan: ['--enable-features=Vulkan','--use-angle=vulkan','--disable-vulkan-surface','--ignore-gpu-blocklist'],
  swiftshader: ['--use-angle=swiftshader','--enable-unsafe-swiftshader'],
};
export default defineConfig({
  // Software rendering runs the game several times slower than real time.
  testDir: './e2e', timeout: metal?45_000:240_000, expect: {timeout:metal?5_000:15_000}, workers: 1,
  outputDir: '../../../test-results/ashen-hunt',
  use: { baseURL: 'http://127.0.0.1:8081', viewport: {width:1280,height:900},
    ...(metal ? {channel:'chrome'} : {}),
    launchOptions: {args:['--enable-unsafe-webgpu',...gpuArgs[gpu]]}, screenshot:'off', trace:{mode:'retain-on-failure',screenshots:false} },
  webServer: {command:'moon -C examples/games/hacknslash_3d build --target js && PORT=8081 just hunter-dev',
    cwd: new URL('../../../',import.meta.url).pathname, url:'http://127.0.0.1:8081', timeout:120_000},
});
