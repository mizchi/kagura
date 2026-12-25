// Runs in the browser page that motion-browser.ts opens: pose detection, and
// pictures of the posed character. Bundled with esbuild; not imported by Node.
import { FilesetResolver, PoseLandmarker } from "@mediapipe/tasks-vision";
import type { NormalizedLandmark } from "@mediapipe/tasks-vision";
import * as THREE from "three";
import { GLTFLoader } from "three/examples/jsm/loaders/GLTFLoader.js";

import type { PoseLandmarks } from "./motion-solve.ts";
import type { Crop } from "./motion-utils.ts";

export interface DrawRequest {
  /** URL of the GLB. */
  model: string;
  clip: string;
  /** Seconds in the clip. */
  times: number[];
  heading: number;
  /** Width and height of each picture in pixels. */
  size: number;
}

// What motion-browser.ts and motion-pipeline.ts call in the page.
declare global {
  interface Window {
    startDetection(): Promise<void>;
    detect(url: string, atMs: number, crop: Crop | null): Promise<PoseLandmarks | null>;
    /** Pictures as data URLs. */
    drawPoses(request: DrawRequest): Promise<string[]>;
  }
}

const rounded = (value: number) => Math.round(value * 1e5) / 1e5;
const flat = (points: NormalizedLandmark[]) =>
  points.flatMap(({ x, y, z, visibility }) => [x, y, z, visibility ?? 1].map(rounded));

let landmarker: PoseLandmarker;

window.startDetection = async () => {
  const files = await FilesetResolver.forVisionTasks("/wasm");
  landmarker = await PoseLandmarker.createFromOptions(files, {
    baseOptions: { modelAssetPath: "/pose.task", delegate: "CPU" },
    runningMode: "VIDEO",
    numPoses: 1,
  });
};

/** `crop` is `[x, y, width, height]` in pixels, or null for the whole picture. */
window.detect = async (url, atMs, crop) => {
  const picture = await createImageBitmap(await (await fetch(url)).blob());
  const [x, y, width, height] = crop ?? [0, 0, picture.width, picture.height];
  const canvas = new OffscreenCanvas(width, height);
  canvas.getContext("2d")!.drawImage(picture, -x, -y);
  picture.close();
  const { landmarks, worldLandmarks } = landmarker.detectForVideo(canvas, atMs);
  if (landmarks.length === 0) return null;
  return {
    // Pixels of the crop, so that distances mean the same in both directions.
    image: flat(landmarks[0].map((point) => ({ ...point, x: point.x * width, y: point.y * height }))),
    world: flat(worldLandmarks[0]),
  };
};

/** Draw the clip at each time, seen from `heading` radians beside the front. */
window.drawPoses = async ({ model, clip, times, heading, size }) => {
  const { scene, animations } = await new GLTFLoader().loadAsync(model);
  const animation = animations.find(({ name }) => name === clip);
  if (!animation) throw new Error(`the model has no motion ${clip}`);
  const world = new THREE.Scene();
  world.background = new THREE.Color(0xf4f4f4);
  const turned = new THREE.Group();
  turned.rotation.y = heading;
  turned.add(scene);
  world.add(turned, new THREE.HemisphereLight(0xffffff, 0x888888, 2.5));
  const sun = new THREE.DirectionalLight(0xffffff, 1.5);
  sun.position.set(1, 2, 3);
  world.add(sun);
  scene.traverse((node: THREE.Object3D & { material?: THREE.MeshStandardMaterial }) => {
    node.frustumCulled = false;
    // Metal has nothing to reflect here and would come out black.
    if (node.material) node.material.metalness = 0;
  });
  const bounds = new THREE.Box3().setFromObject(scene);
  const height = bounds.max.y - bounds.min.y;
  const middle = (bounds.max.y + bounds.min.y) / 2;
  const half = height * 0.62;
  const camera = new THREE.OrthographicCamera(-half, half, half, -half, 0.01, height * 20);
  camera.position.set(0, middle, height * 5);
  const grid = new THREE.GridHelper(height * 3, 12, 0x999999, 0xcccccc);
  grid.position.y = bounds.min.y;
  world.add(grid);
  const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
  renderer.setSize(size, size);
  const mixer = new THREE.AnimationMixer(scene);
  mixer.clipAction(animation).play();
  return times.map((time) => {
    mixer.setTime(time);
    renderer.render(world, camera);
    return renderer.domElement.toDataURL("image/png");
  });
};
