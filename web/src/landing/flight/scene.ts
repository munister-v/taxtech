import * as THREE from 'three';
import { EffectComposer } from 'three/examples/jsm/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/examples/jsm/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/examples/jsm/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/examples/jsm/postprocessing/OutputPass.js';
import romeUrl from './rome.bin?url';

// The landing's first screens: a flight over Rome drawn as a dark architect's model: matte ink volumes, one soft light,
// lime only where money moves. Real buildings (OpenStreetMap, packed by
// scripts/flight-city.mjs), the Colosseum and the domes built by hand, payments as lime arcs. The camera is a function of
// one number, the scroll progress: the skyline, a dive over the Colosseum, the Forum avenue, a payment at the Pantheon
// whose wave lights the roofs. World: x = east, y = up, z = south, metres from the Pantheon.

export type FlightApi = {
  set(p: number): void;
  pointer(x: number, y: number): void;
  visible(on: boolean): void;
  resize(): void;
  /** Where the paid place is on the screen, 0..1 of the canvas */
  place(): [number, number];
  dispose(): void;
};

const COL = { x: 1315, n: -911 }, PAN = { x: 28, n: 14 }, SHOP = { x: -89, n: -27 }, PETER = { x: -1916, n: 404 };
const AX = new THREE.Vector2(PETER.x - COL.x, PETER.n - COL.n).normalize();   // from the Colosseum to St Peter's, where the sun has just set
const along = (d: number, side: number, h: number) => new THREE.Vector3(COL.x + AX.x * d - AX.y * side, h, -(COL.n + AX.y * d + AX.x * side));
const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const ss = (a: number, b: number, x: number) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };

const at = (x: number, n: number, h: number) => new THREE.Vector3(x, h, -n);
/** [progress, position, target, vertical field of view] */
const KEYS: [number, THREE.Vector3, THREE.Vector3, number][] = [
  [0, along(-540, -30, 205), along(700, -40, 48), 34],
  [.16, along(-430, -30, 190), along(560, 40, 25), 36],
  [.32, along(-165, 0, 92), along(170, 0, 14), 48],
  [.42, at(1205, -838, 70), at(700, -470, 34), 54],
  [.53, at(850, -606, 62), at(250, -290, 40), 54],
  [.64, at(395, -170, 128), at(20, 0, 24), 46],
  [.74, at(215, -120, 168), at(-50, -6, 10), 42],
  [.84, at(120, -110, 240), at(-70, -14, 0), 42],
  [1, at(-60, -90, 760), at(-88, -26, 0), 42],
];

const SKY = /* glsl */`
  uniform vec2 uSun;
  vec3 sky(vec3 d) {
    float e = max(d.y, 0.0), s = max(dot(normalize(d.xz + 1e-5), uSun), 0.0);
    vec3 c = mix(vec3(.0068, .0088, .0086), vec3(.0020, .0030, .0034), smoothstep(0.0, .42, e));
    c += vec3(.058, .064, .056) * exp(-e * 17.0) * pow(s, 10.0);
    c += vec3(.010, .012, .011) * exp(-e * 6.0) * pow(s, 2.0);
    return c;
  }
  vec3 haze(vec3 col, vec3 p) {
    vec3 v = p - cameraPosition; float d = length(v);
    float f = 1.0 - exp(-pow(d / 4100.0, 2.6));
    return mix(col, sky(vec3(v.x / d, 0.0, v.z / d)), f);
  }`;
const WAVE = /* glsl */`
  float key(vec3 n) { return max(dot(n, normalize(vec3(-.42, .62, .66))), 0.0); }
  const vec3 LAMP = vec3(1.0, .80, .56);
  uniform vec2 uC; uniform float uR; uniform float uOn;
  const vec3 LIME = vec3(.58, .70, .078);
  float ringAt(vec2 p) { float w = distance(p, uC) - uR; return uOn * (w > 0.0 ? exp(-w * w / 160.0) : exp(w / 34.0)); }
  float inside(vec2 p) { return uOn * (1.0 - smoothstep(uR - 60.0, uR, distance(p, uC))); }`;
const END = '\ngl_FragColor = vec4(min(max(gl_FragColor.rgb, vec3(0.0)), vec3(6.0)), gl_FragColor.a);\n#include <tonemapping_fragment>\n#include <colorspace_fragment>\n';

export async function createFlight(canvas: HTMLCanvasElement, opts: { bloom: boolean; onFrame?: (p: number) => void }): Promise<FlightApi> {
  const data = new Int16Array(await (await fetch(romeUrl)).arrayBuffer());
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: !opts.bloom, powerPreference: 'high-performance', stencil: false });
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.9;
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(40, 1, 4, 14000);
  const U = {
    uTime: { value: 0 }, uArc: { value: 1 }, uSun: { value: new THREE.Vector2(AX.x, -AX.y) },
    uC: { value: new THREE.Vector2(SHOP.x, -SHOP.n) }, uR: { value: 0 }, uOn: { value: 0 }, uPx: { value: 1 }, uRes: { value: new THREE.Vector2(1, 1) },
  };
  const trash: { dispose(): void }[] = [];
  const mesh = (g: THREE.BufferGeometry, m: THREE.Material, order = 0) => { const x = new THREE.Mesh(g, m); x.frustumCulled = false; x.renderOrder = order; scene.add(x); trash.push(g, m); return x; };
  const shader = (vertexShader: string, fragmentShader: string, o: THREE.ShaderMaterialParameters = {}) => new THREE.ShaderMaterial({ uniforms: U, vertexShader, fragmentShader, side: THREE.DoubleSide, ...o });

  // ── The file: counts, [height, holes] pairs, then delta-coded rings ──
  const [nb, nr, nf, nh] = data;
  let hp = 4, rp = 4 + nh, px = 0, py = 0;
  const ring = () => { const n = data[rp++], r = new Float32Array(n * 2); for (let i = 0; i < n; i++) { px += data[rp++]; py += data[rp++]; r[i * 2] = px; r[i * 2 + 1] = py; } return r; };
  const B: { h: number; rings: Float32Array[] }[] = [];
  for (let i = 0; i < nb; i++) { const h = data[hp++], k = data[hp++], rings = [ring()]; for (let j = 0; j < k; j++) rings.push(ring()); B.push({ h, rings }); }
  const roads: { k: number; l: Float32Array }[] = [], flats: { k: number; l: Float32Array }[] = [];
  for (let i = 0; i < nr; i++) { const k = data[hp]; hp += 2; roads.push({ k, l: ring() }); }
  for (let i = 0; i < nf; i++) { const k = data[hp]; hp += 2; flats.push({ k, l: ring() }); }
  const wind = (r: Float32Array, ccw: boolean) => { let a = 0; for (let i = 0, j = r.length - 2; i < r.length; j = i, i += 2) a += r[j] * r[i + 1] - r[i] * r[j + 1]; if (a > 0 === ccw) return r; const o = new Float32Array(r.length); for (let i = 0; i < r.length; i += 2) { o[i] = r[r.length - 2 - i]; o[i + 1] = r[r.length - 1 - i]; } return o; };
  for (const b of B) b.rings = b.rings.map((r, i) => wind(r, i === 0));
  B.sort((a, b) => (a.rings[0][0] - b.rings[0][0]) * AX.x + (a.rings[0][1] - b.rings[0][1]) * AX.y);
  const vec = (r: Float32Array) => { const a: THREE.Vector2[] = []; for (let i = 0; i < r.length; i += 2) a.push(new THREE.Vector2(r[i], r[i + 1])); return a; };

  // ── Sky ──
  mesh(new THREE.SphereGeometry(9000, 48, 24), shader(
    'varying vec3 vP; void main() { vP = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position + cameraPosition, 1.0); }',
    `varying vec3 vP; ${SKY}
     float h3(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
     void main() { vec3 d = normalize(vP); vec3 c = sky(d);
       vec3 g = floor(d * 260.0); float st = step(.9986, h3(g)) * smoothstep(.16, .5, d.y);
       c += st * smoothstep(.5, .1, length(fract(d * 260.0) - .5)) * .5 * h3(g + 3.0);
       c += (h3(vec3(gl_FragCoord.xy, 1.0)) - .5) * .0035;
       gl_FragColor = vec4(c, 1.0); ${END} }`, { depthWrite: false }), -10);

  // ── Ground, water, parks ──
  const groundVS = 'varying vec3 vW; void main() { vW = (modelMatrix * vec4(position, 1.0)).xyz; gl_Position = projectionMatrix * viewMatrix * vec4(vW, 1.0); }';
  const groundFS = (c: string, extra = '') => `varying vec3 vW; ${SKY} ${WAVE}
    void main() { vec3 col = ${c}; ${extra} col += LIME * ringAt(vW.xz) * .22; gl_FragColor = vec4(haze(col, vW), 1.0); ${END} }`;
  const gm = mesh(new THREE.PlaneGeometry(24000, 24000), shader(groundVS, groundFS('vec3(.0052, .0066, .0062)')), -5);
  gm.rotation.x = -Math.PI / 2; gm.position.y = -.6;
  const tri = (list: Float32Array[], y: number, c: string, extra = '') => {
    const pos: number[] = [];
    for (const r of list) { const v = vec(r); for (const t of THREE.ShapeUtils.triangulateShape(v, [])) for (const i of t) pos.push(v[i].x, y, -v[i].y); }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    mesh(g, shader(groundVS, groundFS(c, extra), { polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }), -4);
  };
  tri(flats.filter(f => f.k === 2).map(f => f.l), 0, 'vec3(.0062, .0088, .0068)');
  tri(flats.filter(f => f.k === 4).map(f => f.l), .05, 'vec3(.0165, .0180, .0160)');
  const ribbon = (list: { l: Float32Array; w: number; gap?: number }[], y: number) => {
    const pos: number[] = [], v: number[] = [], pool: number[] = [];
    for (const { l, w, gap = 1 } of list) for (let run = gap / 2, i = 0; i < l.length - 2; i += 2) {
      const dx = l[i + 2] - l[i], dy = l[i + 3] - l[i + 1], L = Math.hypot(dx, dy) || 1, nx = -dy / L * w, ny = dx / L * w, ex = dx / L * w * .3, ey = dy / L * w * .3;
      const a = [l[i] - ex, l[i + 1] - ey], b = [l[i + 2] + ex, l[i + 3] + ey];
      for (const [p, s] of [[a, 1], [a, -1], [b, 1], [a, -1], [b, -1], [b, 1]] as [number[], number][]) { pos.push(p[0] + nx * s, y, -(p[1] + ny * s)); v.push(s); pool.push((run + (p === b ? L : 0)) / gap, gap / w); }
      run += L;
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('v', new THREE.Float32BufferAttribute(v, 1)); g.setAttribute('pool', new THREE.Float32BufferAttribute(pool, 2));
    return g;
  };
  // the Tiber takes the colour of the sky
  mesh(ribbon(flats.filter(f => f.k === 5).map(f => ({ l: f.l, w: 46 })), .1), shader(
    'varying vec3 vW; void main() { vW = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    `varying vec3 vW; ${SKY} ${WAVE} void main() { vec3 v = normalize(vW - cameraPosition); v.y = abs(v.y) * .5; vec3 col = sky(normalize(v)) * .6; col += LIME * ringAt(vW.xz); gl_FragColor = vec4(haze(col, vW), 1.0); ${END} }`,
    { polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -3 }), -3);
  // streets glow with their lamps
  mesh(ribbon(roads.map(r => ({ l: r.l, w: [17, 12, 8, 5][r.k], gap: [30, 34, 38, 46][r.k] })), .3), shader(
    'attribute float v; attribute vec2 pool; varying vec2 vP; varying float vV; varying vec3 vW; void main() { vV = v; vP = pool; vW = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    `varying float vV; varying vec2 vP; varying vec3 vW; ${SKY} ${WAVE}
     void main() { float a = 1.0 - vV * vV; a *= a; float d = distance(vW, cameraPosition), q = (fract(vP.x) - .5) * vP.y; float pool = mix(exp(-q * q * .55), .7, smoothstep(.25, .8, fwidth(vP.x)));
       vec3 c = vec3(.92, .95, .86) * (.005 + .012 * pool); c = mix(c, LIME * .55, inside(vW.xz)) + LIME * ringAt(vW.xz) * .9;
       gl_FragColor = vec4(c * a * exp(-d / 3300.0), 1.0); ${END} }`,
    { transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 }), 1);

  // ── Buildings ──
  const FLOOD: [number, number, number][] = [[554, -420, 75], [28, 14, 32], [-180, -276, 45], [-325, 26, 30], [-605, -3, 35], [155, -56, 35], [272, 33, 35], [-843, 506, 50], [-1888, 405, 130], [980, -738, 60], [628, -69, 60], [921, 239, 110]];
  {
    let nv = 0;
    const tris = B.map(b => { const v = b.rings.map(vec), t = THREE.ShapeUtils.triangulateShape(v[0], v.slice(1)); nv += Math.max(t.length * 3, b.rings[0].length * 3); for (const r of b.rings) nv += r.length * 3; return t; });
    const P = new Float32Array(nv * 3), N = new Int8Array(nv * 4), E = new Float32Array(nv * 2), F = new Uint8Array(nv);
    let o = 0;
    const put = (x: number, h: number, n: number, nx: number, ny: number, nz: number, u: number, seed: number, lit: number) => {
      P[o * 3] = x; P[o * 3 + 1] = h; P[o * 3 + 2] = -n; F[o] = lit; N[o * 4] = nx * 127; N[o * 4 + 1] = ny * 127; N[o * 4 + 2] = nz * 127; E[o * 2] = u; E[o * 2 + 1] = seed; o++;
    };
    B.forEach((b, i) => {
      const seed = (i * 97.13) % 251, R = b.rings[0];
      let cx = 0, cy = 0; for (let k = 0; k < R.length; k += 2) { cx += R[k]; cy += R[k + 1]; } cx /= R.length / 2; cy /= R.length / 2;
      const lit = FLOOD.some(f => Math.hypot(f[0] - cx, f[1] - cy) < f[2]) ? 1 : 0;
      const all: number[] = []; for (const r of b.rings) for (const v of r) all.push(v);
      const m = R.length / 2; let sign = 0, area = 0, convex = b.rings.length === 1 && m <= 8;
      for (let k = 0; k < m; k++) { const j = (k + 1) % m, q = (k + 2) % m, ax = R[j * 2] - R[k * 2], ay = R[j * 2 + 1] - R[k * 2 + 1], bx = R[q * 2] - R[j * 2], by = R[q * 2 + 1] - R[j * 2 + 1], c = (ax * by - ay * bx) / ((Math.hypot(ax, ay) * Math.hypot(bx, by)) || 1); area += R[k * 2] * R[j * 2 + 1] - R[j * 2] * R[k * 2 + 1]; if (Math.abs(c) > .06) { if (sign && Math.sign(c) !== sign) convex = false; sign = Math.sign(c); } }
      area = Math.abs(area) / 2;
      if (convex && area > 60 && area < 1500 && !lit) {
        // the ridge runs along the long side, a third of the way in from both ends
        let ux = 1, uy = 0, best = 0; for (let k = 0; k < m; k++) { const j = (k + 1) % m, dx = R[j * 2] - R[k * 2], dy = R[j * 2 + 1] - R[k * 2 + 1], L = Math.hypot(dx, dy); if (L > best) { best = L; ux = dx / L; uy = dy / L; } }
        const wide = area / best, half = Math.max(0, (best - wide) / 2), rise = Math.min(6, wide * .24);
        const ridge = (x: number, y: number) => { const q = clamp((x - cx) * ux + (y - cy) * uy, -half, half); return [cx + ux * q, cy + uy * q]; };
        const face = (A: number[], Bq: number[], C: number[]) => { let nx = (Bq[1] - A[1]) * (C[2] - A[2]) - (Bq[2] - A[2]) * (C[1] - A[1]), ny = (Bq[2] - A[2]) * (C[0] - A[0]) - (Bq[0] - A[0]) * (C[2] - A[2]), nz = (Bq[0] - A[0]) * (C[1] - A[1]) - (Bq[1] - A[1]) * (C[0] - A[0]); const l = Math.hypot(nx, ny, nz) || 1, g = nz < 0 ? -l : l; nx /= g; ny /= g; nz /= g; for (const v of [A, Bq, C]) put(v[0], v[2], v[1], nx, nz, -ny, 0, seed, lit); };
        for (let k = 0; k < m; k++) { const j = (k + 1) % m, a = [R[k * 2], R[k * 2 + 1], b.h], c = [R[j * 2], R[j * 2 + 1], b.h], d = [...ridge(c[0], c[1]), b.h + rise], e = [...ridge(a[0], a[1]), b.h + rise]; face(a, c, d); face(a, d, e); }
      } else for (const t of tris[i]) {
        const [a, c, d] = t, up = (all[c * 2] - all[a * 2]) * (all[d * 2 + 1] - all[a * 2 + 1]) - (all[c * 2 + 1] - all[a * 2 + 1]) * (all[d * 2] - all[a * 2]) > 0;
        for (const k of up ? t : [a, d, c]) put(all[k * 2], b.h, all[k * 2 + 1], 0, 1, 0, 0, seed, lit);
      }
      for (const r of b.rings) {
        let u = 0; const n = r.length / 2;
        for (let k = 0; k < n; k++) {
          const j = (k + 1) % n, x1 = r[k * 2], y1 = r[k * 2 + 1], x2 = r[j * 2], y2 = r[j * 2 + 1], L = Math.hypot(x2 - x1, y2 - y1) || 1, nx = (y2 - y1) / L, nz = (x2 - x1) / L;
          put(x1, 0, y1, nx, 0, nz, u, seed, lit); put(x2, 0, y2, nx, 0, nz, u + L, seed, lit); put(x2, b.h, y2, nx, 0, nz, u + L, seed, lit);
          put(x1, 0, y1, nx, 0, nz, u, seed, lit); put(x2, b.h, y2, nx, 0, nz, u + L, seed, lit); put(x1, b.h, y1, nx, 0, nz, u, seed, lit);
          u += L;
        }
      }
    });
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.BufferAttribute(N, 4, true)); g.setAttribute('e', new THREE.BufferAttribute(E, 2)); g.setAttribute('aLit', new THREE.BufferAttribute(F, 1));
    g.setDrawRange(0, o);
    g.boundingSphere = new THREE.Sphere(new THREE.Vector3(), 9000);
    mesh(g, shader(`
      attribute vec2 e; attribute float aLit; varying vec3 vW; varying vec3 vN; varying float vU; varying float vS; varying float vL;
      void main() { vW = position; vN = normal; vU = e.x; vS = e.y; vL = aLit; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`, `
      varying vec3 vW; varying vec3 vN; varying float vU; varying float vS; varying float vL; ${SKY} ${WAVE}
      float hh(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
      void main() {
        vec3 n = normalize(vN); if (dot(n, cameraPosition - vW) < 0.0) n = -n;
        float r1 = hh(vec3(vS, 1.0, 2.0)), r2 = hh(vec3(vS, 5.0, 1.0)), in_ = inside(vW.xz), ring = ringAt(vW.xz);
        vec3 col;
        float k = key(n), ao = mix(.30, 1.0, smoothstep(0.0, 17.0, vW.y)), tone = .82 + .36 * r2;
        if (n.y > .5) {
          col = vec3(.0225, .0262, .0236) * tone * (.45 + .95 * k);
          vec2 q = abs(fract(vW.xz / 7.0) - .5); col *= 1.0 - .10 * (1.0 - smoothstep(.12, .45, fwidth(vW.x))) * step(.46, max(q.x, q.y));
        } else {
          col = vec3(.0235, .0265, .0236) * tone * (.16 + 1.15 * k) * ao;
          vec2 cell = vec2(vU / 3.4, vW.y / 3.6), f = fract(cell);
          float fine = 1.0 - smoothstep(.25, .75, max(fwidth(cell.x), fwidth(cell.y)));
          float w = smoothstep(.31, .35, f.x) * smoothstep(.69, .65, f.x) * smoothstep(.22, .26, f.y) * smoothstep(.80, .76, f.y) * (1.0 - vL);
          float id = hh(vec3(floor(cell), vS)), on = step(.90, id);
          vec3 lamp = mix(LAMP, LIME * 1.5, in_); on = mix(on, 1.0, in_ * step(.62, id));
          float bay = abs(fract(vU / 5.6) - .5), arch = smoothstep(.30, .27, bay) * step(2.0, vW.y) * step(fract(vW.y / 13.0), .70 + .10 * cos(bay * 9.0));
          col *= 1.0 - fine * (w * .45 + vL * .5 * arch);
          col += lamp * mix((.0065 + in_ * .022) * (1.0 - vL), w * on * (.30 + .60 * fract(id * 31.0)), fine);
        }
        col += LIME * ring * (n.y > .5 ? .11 : .26);
        col += vL * vec3(1.0, .90, .74) * (n.y > .5 ? .006 : .060 * exp(-vW.y / 22.0) + .012);
        gl_FragColor = vec4(haze(col, vW), 1.0); ${END}
      }`, { side: THREE.FrontSide }));
  }

  // ── The Colosseum: two rings of real arches with the light inside, the seats, the arena ──
  {
    const A = 94, Bx = 77, ROT = Math.atan2(57, -176), BAYS = 80, SEG = 320;
    const pt = (a: number, k: number): [number, number] => { const x = Math.cos(a) * A * k, y = Math.sin(a) * Bx * k; return [COL.x + x * Math.cos(ROT) - y * Math.sin(ROT), COL.n + x * Math.sin(ROT) + y * Math.cos(ROT)]; };
    const wall = (k: number, top: (a: number) => number, kind: number) => {
      const p: number[] = [], u: number[] = [];
      for (let i = 0; i < SEG; i++) {
        const a0 = i / SEG * Math.PI * 2, a1 = (i + 1) / SEG * Math.PI * 2, [x0, y0] = pt(a0, k), [x1, y1] = pt(a1, k), h0 = top(a0 + 1e-4), h1 = top(a1 - 1e-4);
        if (h0 <= 0 && h1 <= 0) continue;
        const v = [[x0, 0, y0, a0], [x1, 0, y1, a1], [x1, h1, y1, a1], [x0, 0, y0, a0], [x1, h1, y1, a1], [x0, h0, y0, a0]];
        for (const q of v) { p.push(q[0], q[1], -q[2]); u.push(q[3] / (Math.PI * 2) * BAYS, kind); }
      }
      return [p, u] as const;
    };
    // the outer ring stands on the north side only and steps down where it broke
    const outer = (a: number) => { const d = Math.abs(((a / Math.PI * 180 - 268 + 540) % 360) - 180); return d < 84 ? 48.5 : d < 90 ? 34 : d < 95 ? 22 : 0; };
    const inner = (a: number) => 31 + (Math.sin(a * 23) > .55 ? -5 : 0) + (Math.sin(a * 7 + 2) > .7 ? -5 : 0);
    const P: number[] = [], Q: number[] = [];
    for (const [k, top, kind] of [[1, outer, 0], [.9, inner, 0], [.885, (a: number) => inner(a) - 1, 1]] as [number, (a: number) => number, number][]) { const [p, u] = wall(k, top, kind); P.push(...p); Q.push(...u); }
    const steps: [number, number][] = [[.87, 28], [.74, 21], [.73, 17], [.62, 11], [.61, 8], [.5, 3.5], [.49, -.2], [0, -.2]];
    for (let s = 0; s < steps.length - 1; s++) for (let i = 0; i < SEG; i += 2) {
      const a0 = i / SEG * Math.PI * 2, a1 = (i + 2) / SEG * Math.PI * 2, [k0, h0] = steps[s], [k1, h1] = steps[s + 1];
      const q = [pt(a0, k0), pt(a1, k0), pt(a1, k1), pt(a0, k1)], hs = [h0, h0, h1, h1];
      for (const j of [0, 1, 2, 0, 2, 3]) { P.push(q[j][0], hs[j], -q[j][1]); Q.push(s === steps.length - 2 ? k0 : [k0, k0, k1, k1][j], s === steps.length - 2 ? 3 : 2); }
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('q', new THREE.Float32BufferAttribute(Q, 2));
    mesh(g, shader('attribute vec2 q; varying vec2 vQ; varying vec3 vW; void main() { vQ = q; vW = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }', `
      varying vec2 vQ; varying vec3 vW; ${SKY} ${WAVE}
      float hh(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
      void main() {
        vec3 stone = vec3(.40, .385, .335); vec3 col; float y = vW.y;
        if (vQ.y < .5) {
          float t = y < 10.5 ? 0.0 : y < 22.0 ? 1.0 : y < 34.0 ? 2.0 : 3.0, b = t < .5 ? 0.0 : t < 1.5 ? 10.5 : t < 2.5 ? 22.0 : 34.0, H = t < .5 ? 10.5 : t < 1.5 ? 11.5 : t < 2.5 ? 12.0 : 14.5;
          float fx = (fract(vQ.x) - .5) * 6.7, fy = y - b;
          bool hole;
          if (t < 2.5) { float hw = 2.15, sp = H * .56; hole = abs(fx) < hw && fy > (t < .5 ? 0.0 : 1.3) && (fy < sp || length(vec2(fx, fy - sp)) < hw); }
          else hole = abs(fx) < .75 && abs(fy - 6.5) < 1.1 && mod(floor(vQ.x), 2.0) < .5;
          if (hole) discard;
          float pier = smoothstep(2.3, 3.35, abs(fx)), ledge = smoothstep(H - 1.5, H - .5, fy);
          float up = exp(-fy / (H * .62));                             // floodlights stand on every storey
          col = stone * vec3(1.0, .90, .74) * (.10 + .36 * up) * (.70 + .4 * pier) + stone * ledge * .10;
          col *= .82 + .3 * hh(floor(vec2(vQ.x * 7.0, y * 1.4)));
        } else if (vQ.y < 1.5) {
          float fy = mod(y, 11.3) / 11.3;                              // the lit vaults seen through the arches
          col = LAMP * (.62 * exp(-fy * 2.4) + .05);
        } else if (vQ.y < 2.5) {
          col = stone * (.052 + .012 * sin(vQ.x * 150.0)) + LAMP * .045 * exp(-y / 12.0);
        } else {
          col = vec3(.050, .048, .040) * (.92 + .10 * sin(vW.x * .8));
        }
        col += LIME * ringAt(vW.xz) * .4;
        gl_FragColor = vec4(haze(col, vW), 1.0); ${END}
      }`));
  }

  // ── Umbrella pines in the parks ──
  {
    const spots: number[] = [], inP = (x: number, y: number, l: Float32Array) => { let c = false; for (let i = 0, j = l.length - 2; i < l.length; j = i, i += 2) if (l[i + 1] > y !== l[j + 1] > y && x < (l[j] - l[i]) * (y - l[i + 1]) / (l[j + 1] - l[i + 1]) + l[i]) c = !c; return c; };
    let q = 11; const rn = () => { q = (q * 16807) % 2147483647; return q / 2147483647; };
    for (const f of flats) if (f.k === 2) {
      let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; for (let i = 0; i < f.l.length; i += 2) { x0 = Math.min(x0, f.l[i]); x1 = Math.max(x1, f.l[i]); y0 = Math.min(y0, f.l[i + 1]); y1 = Math.max(y1, f.l[i + 1]); }
      const n = Math.min(90, Math.round((x1 - x0) * (y1 - y0) / 420));
      for (let i = 0; i < n && spots.length < 5200; i++) { const x = x0 + rn() * (x1 - x0), y = y0 + rn() * (y1 - y0); if (Math.hypot(x - COL.x, y - COL.n) > 108 && inP(x, y, f.l)) spots.push(x, y); }
    }
    const crown = new THREE.IcosahedronGeometry(1, 1); crown.scale(5.4, 2.1, 5.4); crown.translate(0, 13, 0);
    const trunk = new THREE.CylinderGeometry(.3, .5, 12, 4, 1, true).toNonIndexed(); trunk.translate(0, 6, 0);
    const g = new THREE.InstancedBufferGeometry(), join = (k: string) => new Float32Array([...crown.attributes[k].array, ...trunk.attributes[k].array]);
    g.setAttribute('position', new THREE.BufferAttribute(join('position'), 3)); g.setAttribute('normal', new THREE.BufferAttribute(join('normal'), 3));
    const o = new Float32Array(spots.length / 2 * 3); for (let i = 0; i < spots.length / 2; i++) o.set([spots[i * 2], spots[i * 2 + 1], .7 + rn() * .6], i * 3);
    g.setAttribute('o', new THREE.InstancedBufferAttribute(o, 3)); g.instanceCount = spots.length / 2;
    mesh(g, shader('attribute vec3 o; varying vec3 vW; varying vec3 vN; void main() { vW = position * o.z + vec3(o.x, 0.0, -o.y); vN = normal; gl_Position = projectionMatrix * viewMatrix * vec4(vW, 1.0); }', `
      varying vec3 vW; varying vec3 vN; ${SKY} ${WAVE}
      void main() { vec3 n = normalize(vN); vec3 leaf = vec3(.0125, .0165, .0125); vec3 col = leaf * (.25 + 1.2 * key(n));
        col += LIME * ringAt(vW.xz) * .2; gl_FragColor = vec4(haze(col, vW), 1.0); ${END} }`));
  }

  // ── Domes: the skyline of Rome. St Peter's is drawn larger than life, the way one remembers it ──
  {
    const P: number[] = [], N: number[] = [], K: number[] = [];
    const lathe = (x: number, n: number, prof: [number, number, number][]) => {
      const S = 40;
      for (let i = 0; i < prof.length - 1; i++) for (let s = 0; s < S; s++) {
        const a0 = s / S * Math.PI * 2, a1 = (s + 1) / S * Math.PI * 2, [r0, h0, k0] = prof[i], [r1, h1, k1] = prof[i + 1], sl = Math.atan2(r0 - r1, h1 - h0);
        const v = [[a0, r0, h0, k0], [a1, r0, h0, k0], [a1, r1, h1, k1], [a0, r0, h0, k0], [a1, r1, h1, k1], [a0, r1, h1, k1]];
        for (const [a, r, h, k] of v) { P.push(x + Math.cos(a) * r, h, -(n + Math.sin(a) * r)); N.push(Math.cos(a) * Math.cos(sl), Math.sin(sl), -Math.sin(a) * Math.cos(sl)); K.push(k, a / Math.PI * 8); }
      }
    };
    const dome = (x: number, n: number, base: number, r: number, drum: number, rise: number, lantern: number) => {
      const p: [number, number, number][] = [[r * 1.04, base, 1], [r * 1.04, base + drum, .55], [r * 1.12, base + drum, .5], [r * 1.12, base + drum + r * .08, .4]];
      for (let i = 0; i <= 10; i++) { const a = i / 10 * Math.PI / 2 * .93; p.push([Math.cos(a) * r, base + drum + r * .08 + Math.sin(a) * rise, .30 - i * .018]); }
      const top = p[p.length - 1][1];
      if (lantern) p.push([r * .14, top, 1], [r * .14, top + lantern * .6, .8], [r * .02, top + lantern, .3]);
      lathe(x, n, p);
    };
    lathe(PETER.x, PETER.n, [[128, 0, 1], [128, 66, .6], [122, 70, .3], [88, 74, .3]]); dome(PETER.x, PETER.n, 70, 84, 90, 138, 74);
    dome(-180, -276, 26, 13, 18, 18, 10); dome(-325, 26, 22, 10, 12, 14, 9); dome(-605, -3, 24, 10, 10, 13, 8); dome(-137, -34, 22, 7, 12, 9, 12);
    dome(640, -318, 18, 9, 9, 12, 7); dome(700, -360, 18, 9, 9, 12, 7); dome(330, 640, 24, 14, 16, 20, 11); dome(-60, 1290, 22, 11, 10, 14, 8); dome(20, 1290, 22, 11, 10, 14, 8);
    dome(530, 160, 22, 10, 10, 13, 8); dome(60, -330, 20, 9, 9, 12, 7); dome(-1040, 420, 22, 10, 10, 13, 8);
    lathe(PAN.x, PAN.n, [[28, 0, 3], [28, 14, 2.55], [28.8, 14.3, 2.5], [28, 15, 2.9], [28, 30, 2.4], [26.5, 30.2, 2.2], [26.5, 32, 2.3], [25, 32.2, 2.15], [25, 34, 2.25], [23.5, 34.2, 2.1], [23.5, 36, 2.2], [21.500, 38.5, 2.15], [18, 41, 2.12], [13, 43.2, 2.1], [6.5, 44.4, 2.12], [5, 44.500, 2.9]]);
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(N, 3)); g.setAttribute('k', new THREE.Float32BufferAttribute(K, 2));
    mesh(g, shader('attribute vec2 k; varying vec2 vK; varying vec3 vN; varying vec3 vW; void main() { vK = k; vN = normal; vW = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }', `
      varying vec2 vK; varying vec3 vN; varying vec3 vW; ${SKY} ${WAVE}
      void main() { vec3 n = normalize(vN); bool pan = vK.x > 1.5; float k = pan ? vK.x - 2.0 : vK.x, rib = .75 + .25 * smoothstep(.15, .5, abs(fract(vK.y * .5) - .5));
        if (pan) { float nw = abs(fract(vK.y * 1.75) - .5), ny = fract(vW.y / 15.0); rib = n.y < .3 ? (nw < .2 && ny > .22 && ny < .72 ? .35 : 1.0) * (1.15 - .75 * ny) : .5 + .1 * step(.5, fract(vK.y * 1.75)); }
        vec3 col = vec3(.050, .055, .049) * (.22 + 1.15 * key(n));
        col *= .72 + .28 * rib; col += vec3(1.0, .90, .74) * k * k * .115 * rib; col += LIME * ringAt(vW.xz) * .3;
        gl_FragColor = vec4(mix(col, haze(col, vW), .8), 1.0); ${END} }`));
  }

  // ── The beam that lands on the paid place, and the light out of the Pantheon's eye ──
  const cone = (r0: number, r1: number, h: number) => { const g = new THREE.CylinderGeometry(r1, r0, h, 40, 1, true); g.translate(0, h / 2, 0); return g; };
  const beamU = { ...U, uB: { value: 0 }, uCol: { value: new THREE.Color(.58, .70, .078) }, uH: { value: 900 } };
  const beamFS = `varying float vY; varying float vF; uniform float uB; uniform vec3 uCol; void main() { gl_FragColor = vec4(uCol * uB * pow(vF, 2.2) * (1.0 - vY) * .8, 1.0); ${END} }`;
  const beamVS = 'varying float vY; varying float vF; uniform float uH; void main() { vY = position.y / uH; vec4 w = modelMatrix * vec4(position, 1.0); vec3 v = normalize(cameraPosition - w.xyz); vF = abs(dot(normalize(vec3(normal.x, 0.0, normal.z)), normalize(vec3(v.x, 0.0, v.z)))); gl_Position = projectionMatrix * viewMatrix * w; }';
  const add = { transparent: true, depthWrite: false, blending: THREE.AdditiveBlending } as const;
  const beam = mesh(cone(1.6, 2.4, 900), new THREE.ShaderMaterial({ uniforms: beamU, vertexShader: beamVS, fragmentShader: beamFS, side: THREE.FrontSide, ...add }), 5);
  beam.position.set(SHOP.x, 0, -SHOP.n);
  const eye = mesh(cone(4, 26, 260), new THREE.ShaderMaterial({ uniforms: { ...U, uB: { value: .05 }, uCol: { value: new THREE.Color(1, .88, .70) }, uH: { value: 260 } }, vertexShader: beamVS, fragmentShader: beamFS, side: THREE.FrontSide, ...add }), 5);
  eye.position.set(PAN.x, 44, -PAN.n);

  // ── Payments: lime arcs, a head with a trail ──
  let seed = 7; const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
  {
    const n = 10, S = 72, g = new THREE.InstancedBufferGeometry(), sv: number[] = [], ix: number[] = [];
    for (let i = 0; i <= S; i++) sv.push(i / S, -1, 0, i / S, 1, 0);
    for (let i = 0; i < S; i++) { const a = i * 2; ix.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
    g.setAttribute('position', new THREE.Float32BufferAttribute(sv, 3)); g.setIndex(ix); g.instanceCount = n;
    const a = new Float32Array(n * 3), b = new Float32Array(n * 3), t = new Float32Array(n * 2);
    for (let i = 0; i < n; i++) {
      const d = 160 + rnd() * 2700, s = (rnd() - .5) * 1100, L = 420 + rnd() * 700, an = rnd() * 6.28, p = along(d, s, 16);
      a.set([p.x, 14, p.z], i * 3); b.set([p.x + Math.cos(an) * L, 18, p.z + Math.sin(an) * L], i * 3); t.set([rnd() * 10, 6.5 + rnd() * 5], i * 2);
    }
    g.setAttribute('a', new THREE.InstancedBufferAttribute(a, 3)); g.setAttribute('b', new THREE.InstancedBufferAttribute(b, 3)); g.setAttribute('t', new THREE.InstancedBufferAttribute(t, 2));
    mesh(g, shader(`
      attribute vec3 a; attribute vec3 b; attribute vec2 t; uniform float uTime; uniform vec2 uRes; uniform float uPx; varying float vA; varying float vX;
      vec3 at(float s) { vec3 p = mix(a, b, s); p.y += distance(a, b) * 1.05 * s * (1.0 - s); return p; }
      void main() {
        float s = position.x, h = fract((uTime + t.x) / t.y) * 1.7, k = h - s;
        vA = k < 0.0 ? 0.0 : exp(-k * 3.0); vA *= smoothstep(0.0, .03, s) ; vX = position.y;
        vec4 p = projectionMatrix * viewMatrix * vec4(at(s), 1.0), q = projectionMatrix * viewMatrix * vec4(at(s + .01), 1.0);
        vec2 d = normalize((q.xy / q.w - p.xy / p.w) * uRes + 1e-4);
        float w = clamp(900.0 / p.w, .7, 1.5) * uPx;
        p.xy += vec2(-d.y, d.x) * position.y * w / uRes * p.w * 2.0; gl_Position = p; }`,
      `varying float vA; varying float vX; uniform float uArc; void main() { gl_FragColor = vec4(vec3(.52, .74, .05) * vA * uArc * (1.0 - vX * vX) * .85, 1.0); ${END} }`, add), 4);
  }

  // ── Street lamps ──
  {
    const lp: number[] = [];
    for (const { k, l } of roads) {
      const gap = [30, 34, 38, 46][k], off = [9, 6, 0, 0][k]; let left = gap / 2, side = 1;
      for (let i = 0; i < l.length - 2; i += 2) {
        const dx = l[i + 2] - l[i], dy = l[i + 3] - l[i + 1], L = Math.hypot(dx, dy) || 1;
        while (left < L) { lp.push(l[i] + dx / L * left - dy / L * off * side, 6, -(l[i + 1] + dy / L * left + dx / L * off * side)); side = -side; left += gap; }
        left -= L;
      }
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(lp, 3));
    const m = shader(`uniform float uPx; varying float vB; varying vec3 vW; void main() { vW = position; vec4 m = modelViewMatrix * vec4(position, 1.0); float d = -m.z; gl_PointSize = clamp(1500.0 / d, 1.2, 8.0) * uPx; vB = clamp(1500.0 / d, .22, 1.0) * exp(-d / 2600.0); gl_Position = projectionMatrix * m; }`,
      `varying float vB; varying vec3 vW; ${WAVE} void main() { float r = length(gl_PointCoord - .5) * 2.0, q = max(1.0 - r, 0.0); vec3 c = mix(LAMP, LIME * 1.5, inside(vW.xz)); gl_FragColor = vec4(c * (q * q * .10 + smoothstep(.30, .1, r) * .50) * vB, 1.0); ${END} }`, add);
    const o = new THREE.Points(g, m); o.frustumCulled = false; o.renderOrder = 2; scene.add(o); trash.push(g, m);
  }

  // ── Cars: white when they come, red when they leave ──
  const ways = roads.filter(r => r.k < 2 && r.l.length >= 6).map(r => { const c = [0]; for (let i = 2; i < r.l.length; i += 2) c.push(c[c.length - 1] + Math.hypot(r.l[i] - r.l[i - 2], r.l[i + 1] - r.l[i - 1])); return { l: r.l, c }; }).filter(w => w.c[w.c.length - 1] > 90);
  const total = ways.reduce((s, w) => s + w.c[w.c.length - 1], 0);
  const cars: { w: (typeof ways)[number]; s: number; v: number }[] = [];
  for (const w of ways) { const L = w.c[w.c.length - 1], k = Math.max(1, Math.round(L / total * 900)); for (let i = 0; i < k; i++) cars.push({ w, s: rnd() * L, v: (8 + rnd() * 7) * (rnd() < .5 ? -1 : 1) }); }
  const cp = new Float32Array(cars.length * 3), cd = new Float32Array(cars.length * 2);
  const cg = new THREE.BufferGeometry(); cg.setAttribute('position', new THREE.BufferAttribute(cp, 3).setUsage(THREE.DynamicDrawUsage)); cg.setAttribute('d', new THREE.BufferAttribute(cd, 2).setUsage(THREE.DynamicDrawUsage));
  const cm = shader(`attribute vec2 d; uniform float uPx; varying vec3 vC; void main() { vec4 m = modelViewMatrix * vec4(position, 1.0); float f = dot(normalize(cameraPosition.xz - position.xz), d);
      vC = f > 0.0 ? vec3(1.0, .93, .82) * (.45 + f * .6) : vec3(1.0, .62, .42) * .22; gl_PointSize = clamp(1700.0 / -m.z, 1.2, 6.0) * uPx; vC *= clamp(1600.0 / -m.z, .25, 1.3); gl_Position = projectionMatrix * m; }`,
    `varying vec3 vC; void main() { float r = length(gl_PointCoord - .5) * 2.0; gl_FragColor = vec4(vC * pow(max(1.0 - r, 0.0), 1.6) * 2.2, 1.0); ${END} }`, add);
  const cars3 = new THREE.Points(cg, cm); cars3.frustumCulled = false; cars3.renderOrder = 3; scene.add(cars3); trash.push(cg, cm);
  const drive = (dt: number) => {
    cars.forEach((c, i) => {
      const { l, c: cum } = c.w, L = cum[cum.length - 1];
      c.s = (c.s + c.v * dt + L) % L;
      let k = 0; while (k < cum.length - 2 && cum[k + 1] < c.s) k++;
      const q = (c.s - cum[k]) / (cum[k + 1] - cum[k] || 1), dx = l[k * 2 + 2] - l[k * 2], dy = l[k * 2 + 3] - l[k * 2 + 1], D = Math.hypot(dx, dy) || 1, g = Math.sign(c.v), off = 3 * g;
      cp[i * 3] = l[k * 2] + dx * q + dy / D * off; cp[i * 3 + 1] = 1.6; cp[i * 3 + 2] = -(l[k * 2 + 1] + dy * q - dx / D * off);
      cd[i * 2] = dx / D * g; cd[i * 2 + 1] = -dy / D * g;
    });
    cg.attributes.position.needsUpdate = true; cg.attributes.d.needsUpdate = true;
  };

  // ── Camera ──
  const knots = KEYS.map(k => k[0]);
  const curve = (pick: (k: (typeof KEYS)[number]) => number[], p: number) => {
    let i = 0; while (i < KEYS.length - 2 && knots[i + 1] < p) i++;
    const v = (j: number) => pick(KEYS[clamp(j, 0, KEYS.length - 1)]), t = (j: number) => knots[clamp(j, 0, KEYS.length - 1)];
    const h = t(i + 1) - t(i), u = clamp((p - t(i)) / h), a = v(i), b = v(i + 1), pa = v(i - 1), nb_ = v(i + 2);
    return a.map((_, c) => { // cubic Hermite with finite-difference tangents: no jerk where the scroll segments meet
      const m0 = i === 0 ? 0 : (b[c] - pa[c]) / (t(i + 1) - t(i - 1)) * h, m1 = i >= KEYS.length - 2 ? 0 : (nb_[c] - a[c]) / (t(i + 2) - t(i)) * h, u2 = u * u, u3 = u2 * u;
      return (2 * u3 - 3 * u2 + 1) * a[c] + (u3 - 2 * u2 + u) * m0 + (-2 * u3 + 3 * u2) * b[c] + (u3 - u2) * m1;
    });
  };
  let want = 0, p = 0, mx = 0, my = 0, sx = 0, sy = 0, W = 1, H = 1, on = true, raf = 0, last = 0, first = true, dead = false;
  const pos = new THREE.Vector3(), tgt = new THREE.Vector3(), right = new THREE.Vector3(), spot = new THREE.Vector3();
  const pose = () => {
    const [x, y, z] = curve(k => k[1].toArray(), p), [a, b, c] = curve(k => k[2].toArray(), p), [f] = curve(k => [k[3]], p), tall = clamp(1.25 - W / H, 0, .8), calm = 1 - ss(.05, .3, p);
    pos.set(x, y, z); tgt.set(a, b, c);
    right.subVectors(tgt, pos).cross(camera.up).normalize();
    const t = U.uTime.value, D = pos.distanceTo(tgt);
    pos.addScaledVector(right, (Math.sin(t * .11) * 26 + sx * 34) * (calm * .85 + .15)); pos.y += (Math.sin(t * .17) * 7 - sy * 16) * (calm * .85 + .15);
    tgt.addScaledVector(right, sx * D * .012);
    // on a wide screen Lupo stands on the right: the skyline moves left to meet him
    camera.fov = f + tall * 16; camera.position.copy(pos); camera.up.set(0, 1, 0); camera.lookAt(tgt);
    camera.rotateZ((-sx * .012 + Math.sin(t * .13) * .006) * (calm + .3));
    camera.updateProjectionMatrix(); camera.updateMatrixWorld();
  };

  let composer: EffectComposer | null = null, bloom: UnrealBloomPass | null = null;
  const DPR = Math.min(window.devicePixelRatio || 1, opts.bloom ? 1.5 : 1.6);
  let dpr = DPR, slow = 0;
  if (opts.bloom) {
    composer = new EffectComposer(renderer, new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, samples: 2 }));
    composer.addPass(new RenderPass(scene, camera));
    bloom = new UnrealBloomPass(new THREE.Vector2(4, 4), .22, .7, .55);
    composer.addPass(bloom); composer.addPass(new OutputPass());
  }
  const resize = () => {
    W = canvas.clientWidth || 1; H = canvas.clientHeight || 1; camera.aspect = W / H;
    renderer.setPixelRatio(dpr); renderer.setSize(W, H, false);
    composer?.setPixelRatio(dpr); composer?.setSize(W, H);
    bloom?.setSize(W * dpr / 2, H * dpr / 2);
    U.uPx.value = dpr; U.uRes.value.set(W * dpr, H * dpr);
  };
  const draw = (dt: number) => {
    U.uTime.value += dt;
    const k = first ? 1 : 1 - Math.exp(-dt * 7.5);
    p += (want - p) * k; sx += (mx - sx) * (1 - Math.exp(-dt * 3)); sy += (my - sy) * (1 - Math.exp(-dt * 3));
    U.uArc.value = 1 - ss(.60, .68, p);
    U.uOn.value = ss(.70, .715, p); U.uR.value = 1500 * Math.pow(clamp((p - .70) / .3), 1.7) + 4;
    beamU.uB.value = ss(.655, .70, p) * (1 - ss(.80, .9, p));
    drive(Math.min(dt, .05)); pose();
    // from here on the lime covers the whole screen: nothing of the city is seen
    if (first || p < .93) { if (composer) composer.render(dt); else renderer.render(scene, camera); }
    first = false;
    opts.onFrame?.(p);
  };
  const loop = (now: number) => {
    raf = 0; if (dead || !on) return;
    const dt = last ? Math.min(.1, (now - last) / 1000) : .016; last = now;
    // frames run long: draw fewer pixels
    if (dt > .0205 && !document.hidden) { if (++slow > 40 && dpr > 1) { dpr = Math.max(1, dpr - .25); slow = 0; resize(); } } else slow = Math.max(0, slow - 1);
    draw(dt); raf = requestAnimationFrame(loop);
  };
  resize(); draw(.016);
  raf = requestAnimationFrame(loop);
  return {
    set(v) { want = clamp(v); },
    pointer(x, y) { mx = x; my = y; },
    visible(v) { if (v === on) return; on = v; last = 0; if (on && !raf) raf = requestAnimationFrame(loop); },
    resize,
    place() { spot.set(SHOP.x, 12, -SHOP.n).project(camera); return [spot.x * .5 + .5, .5 - spot.y * .5]; },
    dispose() { dead = true; cancelAnimationFrame(raf); trash.forEach(t => t.dispose()); composer?.dispose(); renderer.dispose(); },
  };
}
