// Cuts the part of Rome the landing flies over out of Roma Live's data (OpenStreetMap, ODbL) and packs it small:
// buildings as heights + delta-coded rings, big streets as lines. Run: node scripts/flight-city.mjs
import { readFileSync, writeFileSync } from 'node:fs';
const D = JSON.parse(readFileSync(new URL('../src/city/rome.json', import.meta.url)));
const A = [1900, -1150], B = [-2050, 460], WIDE = 1250;   // the flight's axis: the Colosseum to St Peter's
const near = (x, y) => { const dx = B[0] - A[0], dy = B[1] - A[1], t = Math.max(0, Math.min(1, ((x - A[0]) * dx + (y - A[1]) * dy) / (dx * dx + dy * dy))); return Math.hypot(x - A[0] - t * dx, y - A[1] - t * dy); };
const area = r => { let s = 0; for (let i = 0; i < r.length; i += 2) { const j = (i + 2) % r.length; s += r[i] * r[j + 1] - r[j] * r[i + 1]; } return Math.abs(s / 2); };
const out = [], heights = [];
let nb = 0, np = 0;
// ring: count, then x, y as deltas from the previous point of the whole stream
let px = 0, py = 0;
const push = r => { out.push(r.length / 2); for (let i = 0; i < r.length; i += 2) { const x = Math.round(r[i]), y = Math.round(r[i + 1]); out.push(x - px, y - py); px = x; py = y; np++; } };
const COL = [1312, -906], PAN = [28, 14];
for (const [h, ...rings] of D.b) {
  const o = rings[0]; let cx = 0, cy = 0; for (let i = 0; i < o.length; i += 2) { cx += o[i]; cy += o[i + 1]; } cx /= o.length / 2; cy /= o.length / 2;
  const d = near(cx, cy), s = area(o);
  if (d > WIDE || s < (d > 700 ? 140 : 45)) continue;
  if (Math.hypot(cx - COL[0], cy - COL[1]) < 40) { console.log('colosseum ring', JSON.stringify(o)); continue; }   // built by hand in the scene
  const holes = rings.slice(1).filter(r => area(r) > 30);
  heights.push(Math.round(h), holes.length); push(o); holes.forEach(push); nb++;
}
const roads = [];
for (const [kind, ls] of [[0, D.roads.major], [1, D.roads.mid], [2, D.roads.minor], [3, D.roads.foot]]) for (const l of ls) {
  const len = l.reduce((s, _, i) => i > 1 && i % 2 === 0 ? s + Math.hypot(l[i] - l[i - 2], l[i + 1] - l[i - 1]) : s, 0);
  if (l.length < 4 || near(l[0], l[1]) > (kind > 1 ? 720 : WIDE) || (kind > 1 && len < (kind > 2 ? 60 : 35))) continue;
  // straighten: a point closer than 1.5 m to the chord of its neighbours is dropped
  const q = [l[0], l[1]]; for (let i = 2; i < l.length - 2; i += 2) { const ax = q[q.length - 2], ay = q[q.length - 1], bx = l[i + 2], by = l[i + 3], L = Math.hypot(bx - ax, by - ay) || 1; if (Math.abs((bx - ax) * (ay - l[i + 1]) - (ax - l[i]) * (by - ay)) / L > 1.5) q.push(l[i], l[i + 1]); }
  q.push(l[l.length - 2], l[l.length - 1]); roads.push([kind, q]);
}
const nr = roads.length;
for (const [k, l] of roads) { heights.push(k, 0); push(l); }
const flat = [];
for (const [k, list] of [[2, D.areas.park], [3, D.areas.water], [4, D.areas.square]]) for (const p of list) if (near(p[0][0], p[0][1]) < WIDE && area(p[0]) > 300) flat.push([k, p[0]]);
for (const [k, r] of flat) { heights.push(k, 0); push(r); }
for (const l of D.river) { heights.push(5, 0); push(l); }
const nf = flat.length + D.river.length;
const all = Int16Array.from([nb, nr, nf, heights.length, ...heights, ...out]);
writeFileSync(new URL('../src/landing/flight/rome.bin', import.meta.url), Buffer.from(all.buffer));
console.log({ nb, nr, nf, np, kb: Math.round(all.byteLength / 1024), bad: out.filter(v => Math.abs(v) > 32767).length });
const L = D.labels.filter(l => l[3] === 1 && near(l[0], l[1]) < 1250 && /Basilica|Chiesa|Sant|Altare|Vittor|Pantheon|Colosseo|Castel|Pietro|Colonna|Arco/.test(l[2]));
console.log(L.map(l => l.slice(0, 3).join(',')).join(' | ').slice(0, 5200));
console.log(D.v.filter(v => /Eustachio/.test(v[3])).map(v => v.slice(0, 5)));
