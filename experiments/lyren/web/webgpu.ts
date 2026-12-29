import { initWebGPU } from '../../../assets/web/kagura-init.js';
import {
  beginDrawFrame, enqueueCustomDraw, registerStaticGeometry, releaseGpuResources, renderGpu,
} from '../../../assets/web/kagura-gfx.js';

// Matches draw_fields in src/draw.lyr. Each instance consumes two vec4f.
// A complete batch, including the view, fits in a 16 KiB uniform binding.
const words = 8;
const batch = 256;
const shader = `
struct Shape { rect: vec4f, paint: vec4f }
struct Frame { view: vec4f, shapes: array<Shape, ${batch}> }
@group(0) @binding(0) var<uniform> frame: Frame;
struct Vertex {
  @builtin(position) position: vec4f,
  @location(0) local: vec2f,
  @location(1) @interpolate(flat) id: u32,
}
@vertex fn vs_main(@location(0) corner: vec2f, @builtin(instance_index) id: u32) -> Vertex {
  let rect = frame.shapes[id].rect;
  let local = corner * (rect.zw + frame.view.zw * 1.5);
  let clip = (rect.xy + local) * 2.0 / frame.view.xy - 1.0;
  return Vertex(vec4f(clip, 0.0, 1.0), local, id);
}
@fragment fn fs_main(v: Vertex) -> @location(0) vec4f {
  let s = frame.shapes[v.id];
  let code = u32(s.paint.z);
  let rgb = vec3f(vec3u(code >> 16u, code >> 8u, code) & vec3u(255u)) / 255.0;
  let edge = abs(v.local) - s.rect.zw;
  let d = select(max(edge.x, edge.y), length(v.local) - s.paint.y, s.paint.y > 0.0);
  let aa = max(fwidth(d), 0.00001);
  let coverage = 1.0 - smoothstep(-0.5 * aa, 0.5 * aa, d);
  let color = paint(v.local, s, rgb);
  return vec4f(color.rgb, color.a * coverage);
}`;

const flat = 'fn paint(p: vec2f, s: Shape, rgb: vec3f) -> vec4f { return vec4f(rgb, 1.0); }';

export async function createWebGPU(selector: string, width: number, height: number,
  { material = flat, onError = console.error }: { material?: string; onError?: (error: Error) => void } = {}) {
  if (![width, height].every(n => Number.isFinite(n) && n > 0)) throw new RangeError('Invalid world size');
  const target = await initWebGPU(selector);
  if (!target) throw new Error('WebGPU を初期化できません。対応ブラウザで localhost または HTTPS から開いてください。');
  const { device, context, format } = target;
  const canvas: HTMLCanvasElement = target.canvas;
  const gpu: {lastError?: string} = {};
  let disposed = false;
  device.lost.then(({ reason, message }: { reason: string; message: string }) => {
    if (!disposed && reason !== 'destroyed') onError(new Error('WebGPU device lost: ' + message));
  });
  device.addEventListener('uncapturederror', (event: { error: { message: string } }) => {
    if (!disposed) onError(new Error(event.error.message));
  });

  const quad = registerStaticGeometry(gpu,
    [-1, -1, 0, 0, 1, -1, 1, 0, 1, 1, 1, 1, -1, 1, 0, 1], [0, 1, 2, 0, 2, 3]);
  const uniforms = new Float32Array(4 + batch * words);
  const command = {
    ...quad, shaderId: 1, shaderSource: shader + '\n' + material,
    uniformDwords: new Int32Array(uniforms.buffer), srcImageIds: [],
    dstImageId: 0, dstWidth: 0, dstHeight: 0, blendMode: 1, instanceCount: 0, vertexStrideHint: 4,
  };
  const maxSize = device.limits.maxTextureDimension2D;
  return {
    point(clientX: number, clientY: number) {
      const rect = canvas.getBoundingClientRect();
      return [(clientX - rect.left) / rect.width * width, (rect.bottom - clientY) / rect.height * height] as const;
    },
    draw(...lists: Float64Array[]) {
      if (disposed) throw new Error('Renderer disposed');
      const rect = canvas.getBoundingClientRect();
      const scale = Math.min(devicePixelRatio, maxSize / Math.max(rect.width, rect.height));
      const w = Math.max(1, Math.round(rect.width * scale));
      const h = Math.max(1, Math.round(rect.height * scale));
      if (canvas.width !== w) canvas.width = w;
      if (canvas.height !== h) canvas.height = h;
      command.dstWidth = w;
      command.dstHeight = h;
      uniforms.set([width, height, width / w, height / h]);
      beginDrawFrame(gpu);
      for (const list of lists) {
        if (list.length % words) throw new RangeError('Incomplete shape');
        for (let start = 0; start < list.length; start += batch * words) {
          const records = list.subarray(start, start + batch * words);
          uniforms.set(records, 4);
          command.instanceCount = records.length / words;
          // Kagura snapshots the dwords before the next batch reuses this buffer.
          enqueueCustomDraw(gpu, command);
        }
      }
      if (!renderGpu(gpu, device, context, [0, 0, 0, 1], format) || gpu.lastError) {
        throw new Error(gpu.lastError || 'WebGPU submission failed');
      }
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      releaseGpuResources(gpu);
      context.unconfigure();
      device.destroy();
    },
  };
}
