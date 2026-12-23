import React from 'react';

/** A stack of coins that shows a share: the solid ones are there, the outlined ones are still to come (or already paid back). */
export default function Coins({ pct, of = 9, className = '' }: { pct: number; of?: number; className?: string }) {
  const t = 9, gap = 1.5, rx = 33, ry = 8.5, cx = 36, H = ry * 2 + of * (t + gap) + 3;
  const ticks = Array.from({ length: 15 }, (_, k) => { const a = (12 + k * 11.15) * Math.PI / 180; return [cx + rx * Math.cos(a), ry * Math.sin(a)] as const; });
  const full = Math.max(pct > 0 ? 1 : 0, Math.min(of, Math.round(pct / 100 * of)));
  return (
    <svg className={`cn ${className}`} viewBox={`0 0 72 ${H.toFixed(1)}`} aria-hidden="true">
      {Array.from({ length: of }, (_, i) => {
        const y = H - ry - t - 1 - i * (t + gap), side = `M${cx - rx} ${y}v${t}a${rx} ${ry} 0 0 0 ${rx * 2} 0v${-t}`;
        return i < full ? (
          <g key={i} className="cn-on" style={{ animationDelay: `${i * .05}s` }}>
            <path d={`${side}a${rx} ${ry} 0 0 1 ${-rx * 2} 0`} fill="#9aac34" />
            <path d={ticks.map(([x, dy]) => `M${x.toFixed(1)} ${(y + dy + 1.8).toFixed(1)}v${t - 3.6}`).join('')} fill="none" stroke="#6d7c22" strokeWidth="1.1" />
            <ellipse cx={cx} cy={y} rx={rx} ry={ry} fill="#d3e264" />
            <ellipse cx={cx} cy={y} rx={rx - 5} ry={ry - 2} fill="none" stroke="#a9ba3c" strokeWidth="1" />
          </g>
        ) : (
          <g key={i} fill="none" stroke="currentColor" strokeWidth="1" opacity=".3">
            <path d={side} />{i === of - 1 && <ellipse cx={cx} cy={y} rx={rx} ry={ry} />}
          </g>
        );
      })}
    </svg>
  );
}
