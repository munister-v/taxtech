import markSvg from '../assets/mark.svg?raw';

// The lime coin of the jar and of the game: drawn once into a small canvas, then stamped.

export function markPath() {
  const mark = new Path2D(), m = new DOMMatrix().translate(0, 1938).scale(.1, -.1);
  [...markSvg.matchAll(/ d="([^"]+)"/g)].forEach(x => mark.addPath(new Path2D(x[1]), m));
  return mark;
}

export function drawCoin(r: number, mark: Path2D) {
  const c = document.createElement('canvas'), n = Math.ceil(r * 2 + 6); c.width = c.height = n;
  const g = c.getContext('2d')!; g.translate(n / 2, n / 2);
  g.fillStyle = '#5d681c'; g.beginPath(); g.arc(0, 0, r, 0, 7); g.fill();
  const f = g.createLinearGradient(-r, -r, r, r); f.addColorStop(0, '#e6f47e'); f.addColorStop(.42, '#c9da4f'); f.addColorStop(1, '#9fb032');
  g.fillStyle = f; g.beginPath(); g.arc(0, 0, r * .955, 0, 7); g.fill();
  g.lineWidth = r * .055; g.strokeStyle = 'rgba(74,86,18,.55)'; g.beginPath(); g.arc(0, 0, r * .78, 0, 7); g.stroke();
  g.strokeStyle = 'rgba(255,255,230,.5)'; g.beginPath(); g.arc(0, r * .03, r * .775, .4, 2.7); g.stroke();
  const k = r * .92 / 1938; g.save(); g.scale(k, k); g.translate(-825, -969); g.fillStyle = 'rgba(52,62,12,.9)'; g.fill(mark, 'evenodd'); g.restore();
  return c;
}
