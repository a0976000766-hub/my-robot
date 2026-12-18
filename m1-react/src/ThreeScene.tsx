import { useEffect, useRef } from 'react';
import * as THREE from 'three';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';

/** 七個獨立核心部位白模：軀幹為父節點，頭/雙臂/雙腿/背包掛載其下。 */
export function buildWhiteModel(): THREE.Group {
  const mat = new THREE.MeshStandardMaterial({ color: 0xdfe6ee, roughness: 0.55, metalness: 0.25 });
  const accent = new THREE.MeshStandardMaterial({ color: 0x3b82f6, roughness: 0.4, metalness: 0.3 });
  const box = (w: number, h: number, d: number, m = mat) => new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);

  const torso = new THREE.Group(); torso.name = 'torso';
  const chest = box(1.15, 1.25, 0.68); chest.position.y = 2.15; torso.add(chest);
  const core = new THREE.Mesh(new THREE.CylinderGeometry(0.17, 0.17, 0.08, 24),
    new THREE.MeshStandardMaterial({ color: 0x22d3ee, emissive: 0x0891b2, emissiveIntensity: 1.4 }));
  core.rotation.x = Math.PI / 2; core.position.set(0, 2.3, 0.37); torso.add(core);
  const pelvis = box(0.85, 0.42, 0.55); pelvis.position.y = 1.38; torso.add(pelvis);

  const head = new THREE.Group(); head.name = 'head';
  const helmet = box(0.52, 0.5, 0.52); helmet.position.y = 3.12; head.add(helmet);
  const visor = box(0.42, 0.1, 0.04, accent); visor.position.set(0, 3.16, 0.27); head.add(visor);
  const finL = box(0.05, 0.42, 0.05, accent); finL.position.set(-0.2, 3.55, 0); finL.rotation.z = 0.5; head.add(finL);
  const finR = finL.clone(); finR.position.x = 0.2; finR.rotation.z = -0.5; head.add(finR);
  torso.add(head);

  const makeArm = (side: 1 | -1, name: string) => {
    const arm = new THREE.Group(); arm.name = name;
    const shoulder = box(0.55, 0.42, 0.62, accent); shoulder.position.set(side * 0.92, 2.62, 0); arm.add(shoulder);
    const upper = box(0.3, 0.62, 0.34); upper.position.set(side * 0.95, 2.05, 0); arm.add(upper);
    const fore = box(0.38, 0.68, 0.44); fore.position.set(side * 0.98, 1.38, 0); arm.add(fore);
    const hand = box(0.26, 0.3, 0.3); hand.position.set(side * 0.98, 0.92, 0); arm.add(hand);
    torso.add(arm);
  };
  makeArm(-1, 'armL'); makeArm(1, 'armR');

  const makeLeg = (side: 1 | -1, name: string) => {
    const leg = new THREE.Group(); leg.name = name;
    const thigh = box(0.4, 0.66, 0.46); thigh.position.set(side * 0.3, 0.95, 0); leg.add(thigh);
    const shin = box(0.46, 0.62, 0.54, accent); shin.position.set(side * 0.3, 0.38, 0.02); leg.add(shin);
    const foot = box(0.42, 0.16, 0.78); foot.position.set(side * 0.3, 0.08, 0.12); leg.add(foot);
    torso.add(leg);
  };
  makeLeg(-1, 'legL'); makeLeg(1, 'legR');

  const backpack = new THREE.Group(); backpack.name = 'backpack';
  const pack = box(0.95, 1.05, 0.42); pack.position.set(0, 2.25, -0.58); backpack.add(pack);
  for (const s of [-1, 1]) {
    const thruster = new THREE.Mesh(new THREE.CylinderGeometry(0.14, 0.2, 0.5, 16), accent);
    thruster.position.set(s * 0.3, 1.62, -0.62); backpack.add(thruster);
  }
  torso.add(backpack);

  const robot = new THREE.Group(); robot.name = 'robot';
  robot.add(torso);
  return robot;
}

export default function ThreeScene({ cameraDistance, cameraHeight }: { cameraDistance: number; cameraHeight: number }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const el = ref.current!;
    const renderer = new THREE.WebGLRenderer({ antialias: true });
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    el.appendChild(renderer.domElement);
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x0b1220);
    const camera = new THREE.PerspectiveCamera(45, 1, 0.1, 100);
    camera.position.set(cameraDistance * 0.55, cameraHeight, cameraDistance * 0.85);
    const controls = new OrbitControls(camera, renderer.domElement);
    controls.target.set(0, 1.8, 0);
    controls.enableDamping = true;
    controls.minDistance = 4; controls.maxDistance = 20;

    scene.add(new THREE.HemisphereLight(0xcfe6ff, 0x1a2436, 1.1));
    const key = new THREE.DirectionalLight(0xffffff, 2.2); key.position.set(5, 8, 6); scene.add(key);
    const rim = new THREE.DirectionalLight(0x60a5fa, 1.0); rim.position.set(-6, 4, -6); scene.add(rim);

    const floor = new THREE.Mesh(new THREE.CircleGeometry(3.4, 48),
      new THREE.MeshStandardMaterial({ color: 0x16233a, roughness: 0.8 }));
    floor.rotation.x = -Math.PI / 2; scene.add(floor);
    const ring = new THREE.Mesh(new THREE.TorusGeometry(2.2, 0.035, 10, 64),
      new THREE.MeshStandardMaterial({ color: 0x22d3ee, emissive: 0x0e7490, emissiveIntensity: 1.2 }));
    ring.rotation.x = Math.PI / 2; ring.position.y = 0.02; scene.add(ring);

    const robot = buildWhiteModel();
    scene.add(robot);
    (window as unknown as { __m1Parts?: string[] }).__m1Parts =
      ['head', 'torso', 'armL', 'armR', 'legL', 'legR', 'backpack'].filter((n) => robot.getObjectByName(n));

    const resize = () => {
      const w = el.clientWidth || 320, h = el.clientHeight || 360;
      renderer.setSize(w, h); camera.aspect = w / h; camera.updateProjectionMatrix();
    };
    resize();
    const ro = new ResizeObserver(resize); ro.observe(el);
    let raf = 0;
    const loop = () => { controls.update(); renderer.render(scene, camera); raf = requestAnimationFrame(loop); };
    loop();
    return () => { cancelAnimationFrame(raf); ro.disconnect(); controls.dispose(); renderer.dispose(); el.removeChild(renderer.domElement); };
  }, [cameraDistance, cameraHeight]);
  return <div ref={ref} data-testid="hangar-3d" style={{ width: '100%', height: 'min(58vh, 520px)', touchAction: 'none', borderRadius: 12, overflow: 'hidden' }} />;
}
