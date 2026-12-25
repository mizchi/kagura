import {defineConfig} from '@playwright/test';
// IRON_YARD_GPU=vulkan: Linux, for example Mesa's lavapipe
// (VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json).
const gpu = process.env.IRON_YARD_GPU ?? 'swiftshader';
const metal = gpu === 'metal';
const gpuArgs = {
  metal:['--enable-gpu','--use-angle=metal'],
  vulkan:['--enable-features=Vulkan','--use-angle=vulkan','--disable-vulkan-surface','--ignore-gpu-blocklist'],
  swiftshader:['--use-angle=swiftshader','--enable-unsafe-swiftshader'],
};
const port = metal ? 5195 : 5193;
export default defineConfig({
  // Software rasterization also compiles the full PBR/PCF shaders on the CPU.
  testDir:'./e2e', timeout:metal?45000:180000, expect:{timeout:metal?5000:15000}, workers:1,
  outputDir:`../../../test-results/iron-yard-${gpu}`,
  use:{
    baseURL:`http://127.0.0.1:${port}`, viewport:{width:1280,height:800},
    ...(metal ? {channel:'chrome',headless:process.env.IRON_YARD_HEADED !== '1',deviceScaleFactor:2} : {}),
    launchOptions:{args:['--enable-unsafe-webgpu',...gpuArgs[gpu]]},
    screenshot:'only-on-failure',
  },
  webServer:{
    command:`node ../../../node_modules/vite/bin/vite.js preview --config vite.config.mjs --port ${port}`,
    url:`http://127.0.0.1:${port}`,reuseExistingServer:false,
  },
});
