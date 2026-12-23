import * as THREE from 'three';
import { BOX } from '../lupoBoxes';
import bodyPic from '../lupo/body.webp';
import headPic from '../lupo/head.webp';
import tailPic from '../lupo/tail.webp';
import eyesPic from '../lupo/eyes.webp';
import laughPic from '../lupo/laugh.webp';

// A corner of a Roman street at night with a place of your own: the sign carries the name you type, Lupo stands behind
// the counter. Everything is built here, no model files; metres, z towards the viewer, the front wall stands at z = 0.

export type ShopApi = { name(s: string): void; pointer(x: number, y: number): void; visible(on: boolean): void; resize(): void; sale(): void; door(): [number, number]; dispose(): void };

const LIME = '#c9da4f', WARM = 0xffc98a;
const rnd = (seed: number) => () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
const canvas = (w: number, h: number, draw: (g: CanvasRenderingContext2D, w: number, h: number) => void) => { const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d')!, w, h); return c; };
const load = (src: string) => new Promise<HTMLImageElement>((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = src; });

export async function createShop(el: HTMLCanvasElement, opts: { touch: boolean; calm: boolean }): Promise<ShopApi> {
  const [body, head, tail, eyes, laugh] = await Promise.all([bodyPic, headPic, tailPic, eyesPic, laughPic].map(load));
  await Promise.race([document.fonts?.load('600 100px "Fira Sans"', 'Caffè Кава'), new Promise(r => setTimeout(r, 1500))]);
  const renderer = new THREE.WebGLRenderer({ canvas: el, antialias: true, powerPreference: 'high-performance' });
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.15;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap; renderer.shadowMap.autoUpdate = false; renderer.shadowMap.needsUpdate = true;
  const scene = new THREE.Scene(); scene.background = new THREE.Color(0x0a0d0d); scene.fog = new THREE.Fog(0x0a0d0d, 11, 26);
  const cam = new THREE.PerspectiveCamera(30, 1, .1, 60);
  const trash: { dispose(): void }[] = [];
  const keep = <X extends { dispose(): void }>(x: X) => { trash.push(x); return x; };
  const tex = (c: HTMLCanvasElement, srgb = true, repeat?: [number, number]) => { const t = keep(new THREE.CanvasTexture(c)); if (srgb) t.colorSpace = THREE.SRGBColorSpace; if (repeat) { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(...repeat); } t.anisotropy = 8; return t; };
  const std = (o: THREE.MeshStandardMaterialParameters) => keep(new THREE.MeshStandardMaterial({ roughness: .9, metalness: 0, ...o }));
  const add = (g: THREE.BufferGeometry, m: THREE.Material, x: number, y: number, z: number, cast = true, into: THREE.Object3D = scene) => { const o = new THREE.Mesh(keep(g), m); o.position.set(x, y, z); o.castShadow = cast; o.receiveShadow = true; into.add(o); return o; };
  const box = (w: number, h: number, d: number, m: THREE.Material, x: number, y: number, z: number, cast = true, into?: THREE.Object3D) => add(new THREE.BoxGeometry(w, h, d), m, x, y, z, cast, into);

  // ── surfaces ──
  const r = rnd(7);
  const plasterMap = canvas(1024, 1024, (g, w, h) => {
    g.fillStyle = '#8b8a7c'; g.fillRect(0, 0, w, h);
    for (let i = 0; i < 260; i++) { const x = r() * w, y = r() * h, q = 30 + r() * 170, a = r() * .055; const f = g.createRadialGradient(x, y, 0, x, y, q); f.addColorStop(0, `rgba(${r() > .5 ? '255,250,225' : '20,24,16'},${a})`); f.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = f; g.fillRect(x - q, y - q, q * 2, q * 2); }
    for (let i = 0; i < 26; i++) { const x = r() * w; const f = g.createLinearGradient(0, 0, 0, h * (.2 + r() * .5)); f.addColorStop(0, 'rgba(12,16,10,.16)'); f.addColorStop(1, 'rgba(12,16,10,0)'); g.fillStyle = f; g.fillRect(x, 0, 4 + r() * 22, h); }
  });
  const grain = canvas(512, 512, (g, w, h) => { const d = g.createImageData(w, h); for (let i = 0; i < d.data.length; i += 4) { const v = 110 + r() * 70; d.data[i] = d.data[i + 1] = d.data[i + 2] = v; d.data[i + 3] = 255; } g.putImageData(d, 0, 0); g.filter = 'blur(1.2px)'; g.drawImage(g.canvas, 0, 0); });
  const plaster = std({ map: tex(plasterMap, true, [.16, .16]), bumpMap: tex(grain, false, [1.2, 1.2]), bumpScale: 1.4, color: 0x9a9b8d });
  const stone = std({ color: 0x8f9085, bumpMap: tex(grain, false, [2, .5]), bumpScale: 1.6 });
  // sampietrini: the small square stones of Rome, wet
  const N = 12, S = 1024, cobH = canvas(S, S, (g, w) => {
    g.fillStyle = '#000'; g.fillRect(0, 0, w, w); const k = w / N;
    for (let i = -1; i <= N; i++) for (let j = 0; j < N; j++) {
      const x = (i + (j % 2) / 2) * k + 5 + r() * 5, y = j * k + 5 + r() * 5, a = k - 13, v = 130 + r() * 90, f = g.createRadialGradient(x + a / 2, y + a / 2, a * .1, x + a / 2, y + a / 2, a * .78);
      f.addColorStop(0, `rgb(${v + 30},${v + 30},${v + 30})`); f.addColorStop(1, `rgb(${v * .55},${v * .55},${v * .55})`); g.fillStyle = f; g.beginPath(); g.roundRect(x, y, a, a, 15); g.fill();
    }
  });
  const cobC = canvas(S, S, g => { g.drawImage(cobH, 0, 0); g.globalCompositeOperation = 'multiply'; g.fillStyle = '#7d8077'; g.fillRect(0, 0, S, S); });
  const cobR = canvas(S, S, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, S, S); g.globalCompositeOperation = 'difference'; g.drawImage(cobH, 0, 0); });
  const cobbles = std({ map: tex(cobC, true, [18, 7]), bumpMap: tex(cobH, false, [18, 7]), bumpScale: 4, roughnessMap: tex(cobR, false, [18, 7]), roughness: .86, color: 0xb4b8aa });
  for (const m of [cobbles.map!, cobbles.bumpMap!, cobbles.roughnessMap!]) m.rotation = Math.PI / 4;
  const wood = std({ color: 0x141a17, roughness: .5 }), dark = std({ color: 0x0f1412, roughness: .6 }), metal = std({ color: 0xc9cfc0, roughness: .28, metalness: .9 }), shutter = std({ color: 0x27302a, roughness: .7 });

  // ── the wall with two openings ──
  const W = { l: -1.95, r: 1.55, b: .72, t: 2.62 }, D = { l: 2.1, r: 3.15, b: 0, t: 2.62 };
  const wall = new THREE.Shape([new THREE.Vector2(-16, 0), new THREE.Vector2(16, 0), new THREE.Vector2(16, 9), new THREE.Vector2(-16, 9)]);
  const hole = (x0: number, x1: number, y0: number, y1: number) => { wall.holes.push(new THREE.Path([new THREE.Vector2(x0, y0), new THREE.Vector2(x0, y1), new THREE.Vector2(x1, y1), new THREE.Vector2(x1, y0)])); };
  hole(W.l, W.r, W.b, W.t); hole(D.l, D.r, D.b + .001, D.t);
  const UP = [-6.2, -3.4, -.2, 2.6, 5.4]; UP.forEach(x => hole(x - .5, x + .5, 4.5, 6.3));
  add(new THREE.ExtrudeGeometry(wall, { depth: .4, bevelEnabled: false }), plaster, 0, 0, -.4);
  box(32, .16, .3, stone, 0, 3.98, .08); box(32, .07, .2, stone, 0, 3.84, .05);
  for (const [a, b] of [[-16, W.l - .16], [W.l - .16, D.l - .14], [D.r + .14, 16]]) box(b - a, a === W.l - .16 ? .56 : .66, .14, stone, (a + b) / 2, a === W.l - .16 ? .28 : .33, .04);
  // upper windows: frames, half-open shutters, one has a light on
  const glow = keep(new THREE.MeshBasicMaterial({ color: 0x6b5330 })), night = std({ color: 0x0a0e0d, roughness: .25 });
  const slats = tex(canvas(64, 256, (g, w, h) => { g.fillStyle = '#2f3a33'; g.fillRect(0, 0, w, h); for (let y = 10; y < h - 10; y += 11) { g.fillStyle = '#141a16'; g.fillRect(7, y, w - 14, 4); g.fillStyle = '#46534a'; g.fillRect(7, y + 4, w - 14, 2); } }));
  const slat = std({ map: slats, roughness: .75 });
  UP.forEach((x, i) => {
    add(new THREE.PlaneGeometry(1, 1.8), i === 1 ? glow : night, x, 5.4, -.3, false);
    box(1.3, .1, .28, stone, x, 4.45, .1); box(1.24, .12, .12, stone, x, 6.38, .05);
    for (const s of [-1, 1]) { const p = new THREE.Group(); p.position.set(x + s * .52, 5.4, .03); p.rotation.y = s * (i === 3 ? -1.1 : -.22); box(.5, 1.8, .045, slat, s * .25, 0, 0, true, p); scene.add(p); }
    box(.04, 1.8, .04, shutter, x, 5.4, -.27, false);
  });

  // ── the street ──
  const ground = add(new THREE.PlaneGeometry(36, 14), cobbles, 0, 0, 6.6, false); ground.rotation.x = -Math.PI / 2;
  box(36, .13, 1.15, stone, 0, .02, .5, false);

  // ── inside: a warm room, shelves, the counter ──
  const room = std({ color: 0x9a8160, roughness: .95 }), roomD = std({ color: 0x4d3f2c, roughness: .9 });
  add(new THREE.PlaneGeometry(7, 3.2), room, .4, 1.6, -2.9, false);
  const floor = add(new THREE.PlaneGeometry(7, 2.6), roomD, .4, .02, -1.6, false); floor.rotation.x = -Math.PI / 2;
  const ceil = add(new THREE.PlaneGeometry(7, 2.6), roomD, .4, 3.1, -1.6, false); ceil.rotation.x = Math.PI / 2;
  for (const s of [-1, 1]) { const q = add(new THREE.PlaneGeometry(2.6, 3.2), room, s < 0 ? -2.6 : 3.7, 1.6, -1.6, false); q.rotation.y = -s * Math.PI / 2; }
  box(5.2, 1.02, .5, roomD, -.1, .51, -.95); box(5.3, .06, .62, std({ color: 0xd9d4c2, roughness: .3 }), -.1, 1.05, -.95);
  const bottles: THREE.Matrix4[] = [], tint: THREE.Color[] = [], pal = [0x39451f, 0xc9da4f, 0x7a4b22, 0xd8cfb4, 0x223129, 0x9c7a3c];
  for (const y of [1.62, 2.06, 2.5]) {
    box(5.6, .04, .26, roomD, .2, y, -2.75, false);
    for (let x = -2.4; x < 3; x += .11 + r() * .05) { const h = .2 + r() * .14; bottles.push(new THREE.Matrix4().compose(new THREE.Vector3(x, y + .02 + h / 2, -2.76 + r() * .06), new THREE.Quaternion(), new THREE.Vector3(1, h, 1))); tint.push(new THREE.Color(pal[Math.floor(r() * pal.length)]).multiplyScalar(.7 + r() * .4)); }
  }
  const glass = std({ roughness: .22 }), btl = new THREE.InstancedMesh(keep(new THREE.LatheGeometry([[0, -.5], [.034, -.5], [.037, .12], [.013, .3], [.013, .5], [0, .5]].map(p => new THREE.Vector2(...p as [number, number])), 10)), glass, bottles.length);
  bottles.forEach((m, i) => { btl.setMatrixAt(i, m); btl.setColorAt(i, tint[i]); }); scene.add(btl);
  // the espresso machine and cups
  box(.78, .42, .42, metal, .95, 1.32, -1.02); box(.82, .05, .46, dark, .95, 1.55, -1.02); box(.7, .12, .1, dark, .95, 1.3, -.78);
  for (let i = 0; i < 5; i++) add(new THREE.CylinderGeometry(.045, .03, .07, 16), std({ color: 0xf2efe2, roughness: .35 }), .68 + i * .135, 1.615, -.98);
  for (let i = 0; i < 3; i++) add(new THREE.CylinderGeometry(.05, .034, .08, 18), std({ color: 0xf2efe2, roughness: .35 }), -1.45 + i * .2, 1.12, -.8);
  // hanging lamps
  const bulbs = keep(new THREE.MeshBasicMaterial({ color: 0xffe2b0 })), lamps: THREE.Group[] = [];
  for (const x of [-1.3, -.1, 1.1]) { const q = new THREE.Group(); q.position.set(x, 3.05, -.78); add(new THREE.CylinderGeometry(.006, .006, .62, 6), dark, 0, -.31, 0, false, q); add(new THREE.ConeGeometry(.15, .13, 28, 1, true), std({ color: 0x1a211d, side: THREE.DoubleSide, roughness: .4 }), 0, -.64, 0, false, q); const b = add(new THREE.SphereGeometry(.055, 16, 12), bulbs, 0, -.7, 0, false, q); b.receiveShadow = false; scene.add(q); lamps.push(q); }

  // ── Lupo behind the counter: his layers drawn into one picture ──
  const LS = 896, lupo = document.createElement('canvas'); lupo.width = lupo.height = LS; const lg = lupo.getContext('2d')!;
  const lay = (img: HTMLImageElement, k: keyof typeof BOX, tile = -1) => { const [l, t, w, h] = BOX[k].map(v => v / 100 * LS), th = img.naturalHeight / 18; if (tile < 0) lg.drawImage(img, l, t, w, h); else lg.drawImage(img, 0, tile * th, img.naturalWidth, th, l, t, w, h); };
  const shadeOn = lg.createLinearGradient(LS * .4, LS * .05, LS * .55, LS); shadeOn.addColorStop(0, 'rgba(255,214,150,.10)'); shadeOn.addColorStop(.45, 'rgba(60,38,14,.10)'); shadeOn.addColorStop(1, 'rgba(30,18,6,.62)');
  const lupoTex = tex(lupo); let face = -9;
  const drawLupo = (tile: number) => { if (face === tile) return; face = tile; lg.clearRect(0, 0, LS, LS); lay(tail, 'tail'); lay(body, 'body'); if (tile === 99) lay(laugh, 'laugh'); else { lay(head, 'head'); lay(eyes, 'eyes', tile); } lg.globalCompositeOperation = 'source-atop'; lg.fillStyle = shadeOn; lg.fillRect(0, 0, LS, LS); lg.globalCompositeOperation = 'source-over'; lupoTex.needsUpdate = true; };
  drawLupo(7);
  const wolf = add(new THREE.PlaneGeometry(1.86, 1.86), keep(new THREE.MeshBasicMaterial({ map: lupoTex, transparent: true, color: 0xe9d2ab, toneMapped: false })), -.42, 1.86, -1.42, false); wolf.receiveShadow = false;

  // ── window and door ──
  const pane = keep(new THREE.MeshPhysicalMaterial({ color: 0xffffff, transparent: true, opacity: .07, roughness: .05, metalness: 0, clearcoat: 1 }));
  const bar = (x: number, y: number, w: number, h: number) => box(w, h, .1, wood, x, y, -.12);
  const mx = (W.l + W.r) / 2, my = (W.b + W.t) / 2;
  bar(mx, W.b + .05, W.r - W.l, .1); bar(mx, W.t - .05, W.r - W.l, .1); bar(W.l + .05, my, .1, W.t - W.b); bar(W.r - .05, my, .1, W.t - W.b); bar(.72, my, .055, W.t - W.b);
  add(new THREE.PlaneGeometry(W.r - W.l, W.t - W.b), pane, mx, my, -.1, false);
  box(W.r - W.l + .3, .08, .34, stone, mx, W.b - .03, .08);
  const dx = (D.l + D.r) / 2; bar(D.l + .05, 1.31, .1, 2.62); bar(D.r - .05, 1.31, .1, 2.62); bar(dx, 2.56, 1.05, .12); bar(dx, .32, .9, .62); bar(dx, 1.1, .9, .06);
  add(new THREE.PlaneGeometry(.95, 2), pane, dx, 1.6, -.1, false); add(new THREE.CylinderGeometry(.014, .014, .42, 10), metal, D.l + .2, 1.25, .0);
  box(1.3, .14, .5, stone, dx, .07, .28, false);

  // ── the awning ──
  const stripes = canvas(1024, 256, (g, w, h) => { const n = 17; for (let i = 0; i < n; i++) { g.fillStyle = i % 2 ? '#e9e8dc' : '#1c2420'; g.fillRect(i * w / n, 0, w / n + 1, h); } });
  const cloth = std({ map: tex(stripes), side: THREE.DoubleSide, roughness: .95 });
  const A = { l: -2.25, r: 3.45, top: 3.1, out: 1.15, low: 2.72 }, aw = A.r - A.l;
  const slope = new THREE.PlaneGeometry(aw, Math.hypot(A.out, A.top - A.low), 1, 1), sl = add(slope, cloth, (A.l + A.r) / 2, (A.top + A.low) / 2, A.out / 2 + .02); sl.rotation.x = -Math.PI / 2 + Math.atan2(A.top - A.low, A.out);
  const val = canvas(1024, 64, (g, w, h) => { const n = 17, k = w / n; for (let i = 0; i < n; i++) { g.fillStyle = i % 2 ? '#e9e8dc' : '#1c2420'; g.beginPath(); g.moveTo(i * k, 0); g.lineTo(i * k + k, 0); g.lineTo(i * k + k, h * .5); g.arc(i * k + k / 2, h * .5, k / 2, 0, Math.PI); g.lineTo(i * k, 0); g.fill(); } });
  const vm = std({ map: tex(val), side: THREE.DoubleSide, alphaTest: .5, roughness: .95 }); add(new THREE.PlaneGeometry(aw, .24), vm, (A.l + A.r) / 2, A.low - .12, A.out + .02);

  // ── the sign: the name you type, lit ──
  const SW = 1600, SH = 260, signC = document.createElement('canvas'), haloC = document.createElement('canvas'); signC.width = haloC.width = SW; signC.height = haloC.height = SH;
  const signT = tex(signC), haloT = tex(haloC), plate = box(4.6, .56, .1, std({ color: 0x0e1311, roughness: .55 }), .6, 3.47, .12);
  const letters = keep(new THREE.MeshBasicMaterial({ map: signT, transparent: true, toneMapped: false })), halo = keep(new THREE.MeshBasicMaterial({ map: haloT, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false }));
  add(new THREE.PlaneGeometry(4.6 * 1.1, 4.6 * SH / SW * 1.35), halo, .6, 3.47, .18, false); add(new THREE.PlaneGeometry(4.6, 4.6 * SH / SW), letters, .6, 3.47, .2, false);
  let text = '';
  const draw = (s: string) => {
    text = s; const g = signC.getContext('2d')!, q = haloC.getContext('2d')!; g.clearRect(0, 0, SW, SH); q.clearRect(0, 0, SW, SH);
    let px = 168; const font = (n: number) => `600 ${n}px "Fira Sans", "Segoe UI", sans-serif`; g.font = font(px); const w = g.measureText(s).width; if (w > SW - 130) px *= (SW - 130) / w;
    for (const [c, k] of [[g, 1], [q, .82]] as const) { c.font = font(px * k); c.textAlign = 'center'; c.textBaseline = 'middle'; }
    g.fillStyle = '#d3e45c'; g.shadowColor = LIME; g.shadowBlur = 10; g.fillText(s, SW / 2, SH * .52); g.shadowBlur = 0;
    q.fillStyle = 'rgba(160,178,40,.42)'; q.filter = 'blur(30px)'; q.fillText(s, SW / 2, SH * .52); q.filter = 'none';
    signT.needsUpdate = haloT.needsUpdate = true;
  };

  // ── on the pavement: a table, two chairs, a menu board, olive trees in tubs ──
  const table = (x: number, z: number) => { add(new THREE.CylinderGeometry(.36, .36, .03, 40), std({ color: 0xdedbcc, roughness: .35 }), x, .78, z); add(new THREE.CylinderGeometry(.022, .022, .72, 10), dark, x, .42, z); add(new THREE.CylinderGeometry(.2, .24, .03, 28), dark, x, .09, z); add(new THREE.CylinderGeometry(.045, .03, .07, 16), std({ color: 0xf2efe2, roughness: .35 }), x + .1, .83, z + .05); };
  const chair = (x: number, z: number, a: number) => { const q = new THREE.Group(); q.position.set(x, .06, z); q.rotation.y = a; add(new THREE.CylinderGeometry(.2, .19, .035, 24), wood, 0, .46, 0, true, q); for (const [i, j] of [[-.13, -.13], [.13, -.13], [-.13, .13], [.13, .13]]) add(new THREE.CylinderGeometry(.013, .013, .46, 8), wood, i, .23, j, true, q); const b = add(new THREE.TorusGeometry(.18, .014, 8, 28, Math.PI), wood, 0, .7, -.17, true, q); b.scale.y = 1.25; for (const i of [-.18, .18]) add(new THREE.CylinderGeometry(.013, .013, .26, 8), wood, i, .58, -.17, true, q); scene.add(q); };
  table(-1.5, 1.1); chair(-2.06, 1.15, 1.45); chair(-.94, 1.2, -1.5); table(.35, 1.2); chair(-.2, 1.3, 1.35); chair(.9, 1.15, -1.6);
  const menu = tex(canvas(256, 400, (g, w, h) => { g.fillStyle = '#121816'; g.fillRect(0, 0, w, h); g.fillStyle = '#e9e8dc'; g.textAlign = 'center'; g.font = '600 40px "Fira Sans", sans-serif'; g.fillText('Menù', w / 2, 62); g.font = '500 27px "Fira Sans", sans-serif'; [['Espresso', '40'], ['Cappuccino', '70'], ['Cornetto', '60'], ['Tiramisù', '120']].forEach(([a, b], i) => { g.fillStyle = '#d5d6ca'; g.textAlign = 'left'; g.fillText(a, 22, 134 + i * 62); g.fillStyle = LIME; g.textAlign = 'right'; g.fillText(b, w - 22, 134 + i * 62); }); }));
  const easel = new THREE.Group(); easel.position.set(1.78, .08, 1.15); easel.rotation.set(-.16, -.2, 0, 'YXZ'); box(.62, .98, .04, wood, 0, .52, 0, true, easel); const mb = add(new THREE.PlaneGeometry(.54, .86), std({ map: menu, emissiveMap: menu, emissive: 0xffffff, emissiveIntensity: .35 }), 0, .54, .023, false, easel); mb.receiveShadow = false; scene.add(easel);
  const leaf = std({ color: 0x4a5a38, roughness: .8, side: THREE.DoubleSide }), tub = std({ color: 0x8b8a7c, roughness: .9 });
  const olive = (x: number, z: number, k: number) => { add(new THREE.CylinderGeometry(.25 * k, .2 * k, .44 * k, 24), tub, x, .06 + .22 * k, z); add(new THREE.CylinderGeometry(.018, .028, .9 * k, 8), wood, x, .06 + .85 * k, z); const n = opts.touch ? 360 : 620, im = new THREE.InstancedMesh(keep(new THREE.PlaneGeometry(.035, .12)), leaf, n), m = new THREE.Matrix4(), e = new THREE.Euler(), q = new THREE.Quaternion(); for (let i = 0; i < n; i++) { const a = r() * 6.283, b = Math.acos(2 * r() - 1), d = .38 * k * Math.cbrt(.25 + r() * .75); e.set(r() * 6, r() * 6, r() * 6); m.compose(new THREE.Vector3(x + Math.sin(b) * Math.cos(a) * d, .06 + 1.5 * k + Math.cos(b) * d * .92, z + Math.sin(b) * Math.sin(a) * d), q.setFromEuler(e), new THREE.Vector3(1, 1, 1)); im.setMatrixAt(i, m); } im.castShadow = true; im.receiveShadow = true; scene.add(im); };
  olive(3.66, .74, 1); olive(6.4, .74, .94);

  // ── light ──
  scene.add(new THREE.HemisphereLight(0x3d4a4a, 0x0c0f0d, .9));
  const moon = new THREE.DirectionalLight(0x9fb4b0, .42); moon.position.set(-6, 9, 9); scene.add(moon);
  const inside = new THREE.PointLight(WARM, 16, 9, 1.7); inside.position.set(-.1, 2.45, -1.2); scene.add(inside);
  const fill = new THREE.PointLight(WARM, 5, 6, 1.6); fill.position.set(2.6, 2.2, -1.4); scene.add(fill);
  // the window throws its light on the pavement
  const spill = new THREE.SpotLight(WARM, 260, 14, .86, .75, 1.7); spill.position.set(-.2, 2.7, -2.2); spill.target.position.set(-.1, 0, 2.6); spill.castShadow = true; spill.shadow.mapSize.set(1024, 1024); spill.shadow.bias = -.0012; spill.shadow.radius = 4; spill.shadow.camera.near = 1.2; scene.add(spill, spill.target);
  // the street lamp from above on the left
  const street = new THREE.SpotLight(0xffe0b0, 150, 18, .62, .85, 1.7); street.position.set(-4.4, 6.4, 5.6); street.target.position.set(.2, 1.7, 0); street.castShadow = true; street.shadow.mapSize.set(opts.touch ? 1024 : 2048, opts.touch ? 1024 : 2048); street.shadow.bias = -.0006; street.shadow.normalBias = .02; street.shadow.radius = 5; scene.add(street, street.target);
  const neon = [-.9, .6, 2.1].map(x => { const q = new THREE.PointLight(0xc9da4f, 2.6, 5, 1.7); q.position.set(x, 3.42, 1.25); scene.add(q); return q; });

  // ── the camera, the loop ──
  let px = 0, py = 0, cx = 0, cy = 0, raf = 0, on = false, t = 0, was = 0, flick = 1, joy = 0, blink = 3, aspect = 1;
  const shoot = () => {
    const tall = aspect < 1, d = tall ? 11.6 : 11.1;
    cam.position.set(-1.5 + cx * .55, 1.75 - cy * .22, d); cam.lookAt(tall ? .62 : .7, tall ? 1.85 : 1.82, 0);
  };
  const resize = () => {
    const w = el.clientWidth || 1, h = el.clientHeight || 1; aspect = w / h; renderer.setPixelRatio(Math.min(opts.touch ? 2 : 1.75, devicePixelRatio || 1)); renderer.setSize(w, h, false);
    cam.aspect = aspect; cam.fov = aspect < 1 ? 36 : 30; 
    // on a wide screen the place stands on the right, the words have the dark wall on the left
    if (aspect > 1.15) cam.setViewOffset(w, h, -w * .185, 0, w, h); else cam.clearViewOffset();
    cam.updateProjectionMatrix(); if (!raf) render();
  };
  const render = () => { shoot(); renderer.render(scene, cam); };
  const frame = (ts: number) => {
    const dt = Math.min(.05, (ts - was) / 1000); was = ts; t += dt; cx += (px - cx) * Math.min(1, dt * 3); cy += (py - cy) * Math.min(1, dt * 3);
    lamps.forEach((q, i) => { q.rotation.z = Math.sin(t * .9 + i * 1.7) * .035; });
    if (flick < 1) { flick = Math.min(1, flick + dt * 2.2); const k = flick < .75 && Math.sin(flick * 70) > .2 ? .25 : 1; letters.opacity = k; halo.opacity = k; neon.forEach(n => { n.intensity = 2.6 * k; }); }
    joy = Math.max(0, joy - dt); blink -= dt; if (blink < -.16) blink = 2.4 + Math.random() * 3.4;
    drawLupo(joy > 0 ? 99 : blink < 0 ? (blink < -.05 && blink > -.11 ? 16 : 15) : Math.round((Math.max(-1, Math.min(1, py)) + 1)) * 5 + Math.round((Math.max(-1, Math.min(1, px * 1.4)) + 1) * 2));
    wolf.position.y = 1.86 + Math.sin(t * 1.7) * .008 + (joy > 0 ? Math.abs(Math.sin(joy * 12)) * .03 : 0);
    render(); raf = on ? requestAnimationFrame(frame) : 0;
  };
  resize();
  return {
    name(s) { if (s === text) return; const first = !text; draw(s || ' '); if (!first && !opts.calm) flick = .35; if (!raf) render(); },
    pointer(x, y) { px = x; py = y; }, resize,
    visible(v) { if (opts.calm) { if (v) render(); return; } if (v && !on) { on = true; was = performance.now(); raf = requestAnimationFrame(frame); } else if (!v) { on = false; cancelAnimationFrame(raf); raf = 0; } },
    sale() { joy = 1.1; },
    door() { const v = new THREE.Vector3(dx, 2.2, .2).project(cam); return [(v.x + 1) / 2, (1 - v.y) / 2]; },
    dispose() { on = false; cancelAnimationFrame(raf); trash.forEach(x => x.dispose()); renderer.dispose(); },
  };
}
