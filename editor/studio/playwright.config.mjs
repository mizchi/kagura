import { defineConfig } from '@playwright/test';
// metal: installed Chrome on macOS. vulkan: Linux, for example Mesa's lavapipe
// (VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json), which runs the 3D games
// that crash under the default SwiftShader.
const gpu = {
  metal: { channel: 'chrome', headless: true,
    launchOptions: { args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal'] } },
  vulkan: { channel: 'chromium', headless: true,
    launchOptions: { args: ['--enable-unsafe-webgpu', '--enable-features=Vulkan', '--use-angle=vulkan', '--disable-vulkan-surface', '--ignore-gpu-blocklist'] } },
}[process.env.STUDIO_GPU] ?? {
  launchOptions: { args: ['--enable-unsafe-webgpu', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] },
};
export default defineConfig({
  testDir: './e2e', fullyParallel: true,
  use: { baseURL: 'http://127.0.0.1:5191', viewport: { width: 1440, height: 1000 }, ...gpu },
  webServer: { command: `pnpm exec vite ${process.env.STUDIO_PREVIEW === '1' ? 'preview ' : ''}--host 127.0.0.1 --port 5191 --strictPort`, url: 'http://127.0.0.1:5191' },
});
