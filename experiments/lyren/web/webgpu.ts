import spriteShader from './sprite.wgsl?raw';
import { initWebGPU } from '../../../assets/web/kagura-init.js';
import {
  beginDrawFrame, enqueueCustomDraw, finalizeTextureUpload, registerStaticGeometry, releaseGpuResources, renderGpu,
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
  let s = frame.shapes[id];
  let rect = s.rect;
  // A circle keeps its highlight in place, so only boxes turn.
  let angle = select(s.paint.x, 0.0, s.paint.y > 0.0);
  let local = corner * (rect.zw + frame.view.zw * 1.5);
  let turned = mat2x2f(cos(angle), sin(angle), -sin(angle), cos(angle)) * local;
  let clip = (rect.xy + turned) * 2.0 / frame.view.xy - 1.0;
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
  const gpu: {device: typeof device; lastError?: string; _pendingTexture?: object} = { device };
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
  // One atlas or render target per image id. The last command targets the
  // canvas, as required by kagura-gfx. Only merge consecutive, compatible rows.
  const images = new Set<number>();
  const targets = new Map<number, [number, number]>();
  function validateImage(id: number, w: number, h: number) {
    if (disposed) throw new Error('Renderer disposed');
    if (!Number.isInteger(id) || id < 1 || id > 0xffffff ||
        ![w, h].every(n => Number.isInteger(n) && n > 0 && n <= maxSize)) {
      throw new RangeError('Invalid texture id or dimensions');
    }
  }

  function begin() {
    if (disposed) throw new Error('Renderer disposed');
    const rect = canvas.getBoundingClientRect();
    const scale = Math.min(devicePixelRatio, maxSize / Math.max(rect.width, rect.height));
    const w = Math.max(1, Math.round(rect.width * scale));
    const h = Math.max(1, Math.round(rect.height * scale));
    if (canvas.width !== w) canvas.width = w;
    if (canvas.height !== h) canvas.height = h;
    beginDrawFrame(gpu);
    return [w, h] as const;
  }

  function submit() {
    if (!renderGpu(gpu, device, context, [0, 0, 0, 1], format) || gpu.lastError) {
      throw new Error(gpu.lastError || 'WebGPU submission failed');
    }
  }

  const stride = 16;
  const sprites = new Float32Array(4 + 240 * stride);
  sprites.set([width, height]);
  const sprite = {
    ...command, shaderId: 2, shaderSource: spriteShader,
    srcImageIds: [0], uniformDwords: new Int32Array(sprites.buffer),
  };

  return {
    upload(id: number, w: number, h: number, pixels: Uint8Array | Uint8ClampedArray) {
      validateImage(id, w, h);
      if (targets.has(id) || pixels.length !== w * h * 4) throw new RangeError('Invalid RGBA image');
      gpu._pendingTexture = { imageId: id, width: w, height: h, pixels };
      finalizeTextureUpload(gpu);
      images.add(id);
    },
    renderTarget(id: number, w: number, h: number) {
      validateImage(id, w, h);
      if (images.has(id)) throw new RangeError('Image is already an atlas');
      targets.set(id, [w, h]);
    },
    sprites(list: Float64Array) {
      if (!list.length || list.length % stride || list[list.length - 2] !== 0) {
        throw new RangeError('Expected complete sprite commands ending on the canvas');
      }
      const screen = begin();
      const written = new Set<number>();
      for (let start = 0; start < list.length;) {
        const source = list[start + 12], blend = list[start + 13], dst = list[start + 14];
        const size = dst === 0 ? screen : targets.get(dst);
        if (!size || source === dst || !(images.has(source) || written.has(source)) ||
            !Number.isInteger(blend) || blend < 0 || blend > 2) throw new RangeError('Invalid sprite pass');
        let end = start + stride;
        while (end < list.length && end - start < sprites.length - 4 &&
               list[end + 12] === source && list[end + 13] === blend && list[end + 14] === dst) {
          end += stride;
        }
        sprites.set(list.subarray(start, end), 4);
        sprite.instanceCount = (end - start) / stride;
        sprite.srcImageIds[0] = source;
        sprite.blendMode = blend;
        sprite.dstImageId = dst;
        [sprite.dstWidth, sprite.dstHeight] = size;
        enqueueCustomDraw(gpu, sprite);
        if (dst) written.add(dst);
        start = end;
      }
      submit();
    },
    point(clientX: number, clientY: number) {
      const rect = canvas.getBoundingClientRect();
      return [(clientX - rect.left) / rect.width * width, (rect.bottom - clientY) / rect.height * height] as const;
    },
    draw(...lists: Float64Array[]) {
      const [w, h] = begin();
      command.dstWidth = w;
      command.dstHeight = h;
      uniforms.set([width, height, width / w, height / h]);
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
      submit();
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
