import { useEffect, useRef } from 'react';
import * as THREE from 'three';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import type { CorePart, Variant } from './types';

/**
 * M2 七部位外觀同步：依已裝備核心部位的 A/B/C 型號組裝 GLB。
 * A/B 型與武器 GLB 由 CI 複製到 models/；C 型（Tripo 免費非商用測試模型）
 * 以 robot_c.b64 內嵌解碼。載入失敗時退回白模並標示，不假裝載入成功。
 */
const PART_NODE: Record<CorePart, string> = {
  head: 'head', torso: 'torso', armL: 'arm_l', armR: 'arm_r', legL: 'leg_l', legR: 'leg_r', backpack: 'backpack',
};

const loader = new GLTFLoader();
const loadGlb = (url: string) => new Promise<THREE.Group>((res, rej) =>
  loader.load(url, (g) => res(g.scene), undefined, rej));
async function loadC(): Promise<THREE.Group> {
  const text = await (await fetch('models/robot_c.b64')).text();
  const bin = atob(text.replace(/\s/g, ''));
  const buf = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
  return new Promise((res, rej) => loader.parse(buf.buffer, '', (g) => res(g.scene), rej));
}

let cache: Promise<Record<string, THREE.Group | null>> | null = null;
function loadModels() {
  cache ??= (async () => {
    const entries: [string, Promise<THREE.Group>][] = [
      ['A', loadGlb('models/robot.glb?v=m2')],
      ['B', loadGlb('models/robot_b.glb?v=m2')],
      ['C', loadC()],
      ['weapon_a', loadGlb('models/weapon_a.glb?v=m2')],
      ['weapon_b', loadGlb('models/weapon_b.glb?v=m2')],
    ];
    const out: Record<string, THREE.Group | null> = {};
    const settled = await Promise.allSettled(entries.map((e) => e[1]));
    settled.forEach((r, i) => { out[entries[i][0]] = r.status === 'fulfilled' ? r.value : null; });
    return out;
  })();
  return cache;
}

/** C 型 Mount_* 為空掛點，實際網格在 Part_* 兄弟節點（M17 根因）。 */
function mountOf(src: THREE.Group | null, part: string): THREE.Object3D | null {
  if (!src) return null;
  let mount: THREE.Object3D | null = null;
  let partNode: THREE.Object3D | null = null;
  src.traverse((o) => {
    if (o.name === `Mount_${part}`) mount = o;
    if (o.name === `Part_${part}`) partNode = o;
  });
  let hasMesh = false;
  const m = mount as THREE.Object3D | null;
  m?.traverse((o: THREE.Object3D) => { if ((o as THREE.Mesh).isMesh) hasMesh = true; });
  return hasMesh ? mount : (partNode ?? mount);
}

export function buildWhiteModel(): THREE.Group {
  const mat = new THREE.MeshStandardMaterial({ color: 0xdfe6ee, roughness: 0.55, metalness: 0.25 });
  const accent = new THREE.MeshStandardMaterial({ color: 0x3b82f6, roughness: 0.4, metalness: 0.3 });
  const box = (w: number, h: number, d: number, m = mat) => new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  const robot = new THREE.Group(); robot.name = 'robot-white';
  const chest = box(1.15, 1.25, 0.68); chest.position.y = 2.15; robot.add(chest);
  const helmet = box(0.52, 0.5, 0.52); helmet.position.y = 3.12; robot.add(helmet);
  for (const s of [-1, 1]) {
    const shoulder = box(0.55, 0.42, 0.62, accent); shoulder.position.set(s * 0.92, 2.62, 0); robot.add(shoulder);
    const arm = box(0.38, 1.3, 0.44); arm.position.set(s * 0.98, 1.7, 0); robot.add(arm);
    const leg = box(0.46, 1.28, 0.54, accent); leg.position.set(s * 0.3, 0.68, 0); robot.add(leg);
  }
  const pack = box(0.95, 1.05, 0.42); pack.position.set(0, 2.25, -0.58); robot.add(pack);
  return robot;
}

export interface SceneProps {
  cameraDistance: number;
  cameraHeight: number;
  variants: Record<CorePart, Variant>;
  weaponR: 'weapon_a' | 'weapon_b' | null;
  shoulder: 'weapon_a' | 'weapon_b' | null;
}

export default function ThreeScene({ cameraDistance, cameraHeight, variants, weaponR, shoulder }: SceneProps) {
  const ref = useRef<HTMLDivElement>(null);
  const stateRef = useRef({ variants, weaponR, shoulder });
  stateRef.current = { variants, weaponR, shoulder };
  const rebuildRef = useRef<() => void>(() => {});

  useEffect(() => { rebuildRef.current(); }, [variants, weaponR, shoulder]);

  useEffect(() => {
    const el = ref.current!;
    const renderer = new THREE.WebGLRenderer({ antialias: true });
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    el.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x0b1220);
    const camera = new THREE.PerspectiveCamera(45, 1, 0.1, 100);
    camera.position.set(cameraDistance * 0.45, cameraHeight, cameraDistance * 0.9);
    const controls = new OrbitControls(camera, renderer.domElement);
    controls.target.set(0, 1.8, 0);
    controls.enableDamping = true;
    controls.minDistance = 4; controls.maxDistance = 20;
    scene.add(new THREE.HemisphereLight(0xcfe6ff, 0x1a2436, 1.15));
    const key = new THREE.DirectionalLight(0xffffff, 2.4); key.position.set(5, 8, 6); scene.add(key);
    const rim = new THREE.DirectionalLight(0x60a5fa, 1.0); rim.position.set(-6, 4, -6); scene.add(rim);
    const floor = new THREE.Mesh(new THREE.CircleGeometry(3.4, 48),
      new THREE.MeshStandardMaterial({ color: 0x16233a, roughness: 0.8 }));
    floor.rotation.x = -Math.PI / 2; scene.add(floor);
    const ring = new THREE.Mesh(new THREE.TorusGeometry(2.2, 0.035, 10, 64),
      new THREE.MeshStandardMaterial({ color: 0x22d3ee, emissive: 0x0e7490, emissiveIntensity: 1.2 }));
    ring.rotation.x = Math.PI / 2; ring.position.y = 0.02; scene.add(ring);

    let robot: THREE.Group | null = null;
    let disposed = false;
    const rebuild = async () => {
      const models = await loadModels();
      if (disposed) return;
      const { variants: v, weaponR: wr, shoulder: sh } = stateRef.current;
      const g = new THREE.Group();
      const loaded: string[] = [];
      (Object.keys(PART_NODE) as CorePart[]).forEach((part) => {
        const node = mountOf(models[v[part]], PART_NODE[part]);
        if (node) { g.add(node.clone(true)); loaded.push(`${part}:${v[part]}`); }
      });
      if (loaded.length === 0) g.add(buildWhiteModel());
      if (wr && models[wr]) {
        const w = models[wr]!.clone(true);
        w.position.set(1.12, 1.05, 0.35); w.rotation.x = 0.12; g.add(w);
      }
      if (sh && models[sh]) {
        const w = models[sh]!.clone(true);
        w.position.set(-0.95, 3.15, -0.15); w.scale.setScalar(0.8); g.add(w);
      }
      if (robot) scene.remove(robot);
      robot = g;
      scene.add(robot);
      const w = window as unknown as { __m2Parts?: string[]; __m2Models?: Record<string, boolean> };
      w.__m2Parts = loaded;
      w.__m2Models = Object.fromEntries(Object.entries(models).map(([k, val]) => [k, !!val]));
    };
    rebuildRef.current = () => { void rebuild(); };
    void rebuild();

    const resize = () => {
      const w = el.clientWidth || 320, h = el.clientHeight || 360;
      renderer.setSize(w, h); camera.aspect = w / h; camera.updateProjectionMatrix();
    };
    resize();
    const ro = new ResizeObserver(resize); ro.observe(el);
    let raf = 0;
    const loop = () => { controls.update(); renderer.render(scene, camera); raf = requestAnimationFrame(loop); };
    loop();
    return () => {
      disposed = true;
      cancelAnimationFrame(raf); ro.disconnect(); controls.dispose(); renderer.dispose();
      el.removeChild(renderer.domElement);
    };
  }, [cameraDistance, cameraHeight]);

  return <div ref={ref} data-testid="hangar-3d" style={{ width: '100%', height: 'min(58vh, 520px)', touchAction: 'none', borderRadius: 12, overflow: 'hidden' }} />;
}
