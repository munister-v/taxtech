import React, { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { tr, trLang } from '../appI18n';
import { localeForLang } from '../core';

const PATHS = {
  home: 'M4 11l8-7 8 7v8a1 1 0 01-1 1h-4v-6H9v6H5a1 1 0 01-1-1z',
  list: 'M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01',
  card: 'M4 5.5h16A1.5 1.5 0 0121.5 7v10a1.5 1.5 0 01-1.5 1.5H4A1.5 1.5 0 012.5 17V7A1.5 1.5 0 014 5.5zM2.5 10h19',
  coins: 'M4 20V10M10 20V4M16 20v-7M21 20H3',
  bag: 'M6 8h12l1 12H5zM9 8V6a3 3 0 016 0v2',
  more: 'M4 7h16M4 12h16M4 17h16',
  search: 'M11 4a7 7 0 100 14 7 7 0 000-14zM20 20l-4-4',
  bell: 'M6 9a6 6 0 0112 0c0 6 2.5 8 2.5 8h-17S6 15 6 9zM10 20a2 2 0 004 0',
  eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 100 6 3 3 0 000-6z',
  eyeOff: 'M3 3l18 18M10.5 5.1A10 10 0 0112 5c6 0 10 7 10 7a18 18 0 01-3.2 3.9M6.6 6.6A18 18 0 002 12s4 7 10 7a11 11 0 003.4-.5M10 10a3 3 0 004 4',
  copy: 'M9 9h11v11H9zM5 15H4V4h11v1',
  close: 'M6 6l12 12M18 6L6 18',
  right: 'M9 6l6 6-6 6',
  left: 'M15 6l-6 6 6 6',
  down: 'M6 9l6 6 6-6',
  plus: 'M12 5v14M5 12h14',
  send: 'M5 12h14M13 6l6 6-6 6',
  topup: 'M12 4v12M6 11l6 6 6-6M5 21h14',
  income: 'M17 7L7 17M7 9v8h8',
  transfer: 'M4 8h15M15 4l4 4-4 4M20 16H5M9 12l-4 4 4 4',
  food: 'M7 3v7a3 3 0 006 0V3M10 3v18M18 3c-2 1-3 3-3 6s1 4 3 4v8',
  transport: 'M5 17h14v-5l-2-5H7l-2 5zM5 12h14M7 17v2M17 17v2',
  entertainment: 'M4 6h16v4a2 2 0 000 4v4H4v-4a2 2 0 000-4zM14 6v12',
  health: 'M12 20S4 15 4 9.5A4 4 0 0112 8a4 4 0 018 1.5C20 15 12 20 12 20z',
  shopping: 'M6 8h12l1 12H5zM9 8V6a3 3 0 016 0v2',
  utilities: 'M13 3L5 14h6l-1 7 8-11h-6z',
  other: 'M4 12V4h8l8 8-8 8zM8.500 8.500h.01',
  exchange: 'M4 9h14l-4-4M20 15H6l4 4',
  deposit: 'M4 7c0-1.700 3.600-3 8-3s8 1.300 8 3-3.600 3-8 3-8-1.300-8-3zM4 7v5c0 1.700 3.600 3 8 3s8-1.300 8-3V7M4 12v5c0 1.700 3.600 3 8 3s8-1.300 8-3v-5',
  goal: 'M6 21V4M6 5h12l-2.5 4L18 13H6',
  loan: 'M18 6L6 18M7.500 5a2.500 2.500 0 100 5 2.500 2.500 0 000-5zM16.500 14a2.500 2.500 0 100 5 2.500 2.500 0 000-5z',
  repeat: 'M4 12a8 8 0 0114-5l2 2M20 4v5h-5M20 12a8 8 0 01-14 5l-2-2M4 20v-5h5',
  lock: 'M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 017 0v3',
  snow: 'M12 3v18M4.2 7.5l15.6 9M19.8 7.5l-15.6 9',
  brush: 'M4 20c3 0 5-1 5-4l9-11 2 2-11 9M9 16l-1-1',
  star: 'M12 4l2.4 5 5.6.8-4 3.9 1 5.5-5-2.7-5 2.7 1-5.5-4-3.9 5.6-.8z',
  user: 'M12 4a4 4 0 100 8 4 4 0 000-8zM4.5 20a7.5 7.5 0 0115 0',
  globe: 'M12 3a9 9 0 100 18 9 9 0 000-18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18',
  gift: 'M4 10h16v10H4zM3 7h18v3H3zM12 7v13M12 7S7 6 8 4s4 3 4 3 3-5 4-3-4 3-4 3z',
  info: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 11v5M12 8h.01',
  pin: 'M12 21s7-6.5 7-11.5a7 7 0 00-14 0C5 14.500 12 21 12 21zM12 7.500a2 2 0 100 4 2 2 0 000-4z',
  out: 'M10 4H5v16h5M15 8l4 4-4 4M19 12H9',
  doc: 'M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6',
  save: 'M12 4v11M7 11l5 5 5-5M5 20h14',
  face: 'M3 8V5a2 2 0 012-2h3M3 16v3a2 2 0 002 2h3M21 8V5a2 2 0 00-2-2h-3M21 16v3a2 2 0 01-2 2h-3M9 10h.01M15 10h.01M9 15c1.800 1.500 4.200 1.500 6 0',
  up: 'M12 19V5M6 11l6-6 6 6',
  qr: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h2v2h-2zM18 14h2v2h-2zM14 18h2v2h-2zM18 18h2v2h-2zM16 16h2v2h-2z',
  share: 'M12 15V4M8 8l4-4 4 4M5 13v6h14v-6',
} as const;
export type IconName = keyof typeof PATHS;

export function Icon({ n, size = 20 }: { n: IconName; size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.7} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d={PATHS[n]} />
    </svg>
  );
}

const group = (n: number) => Math.floor(Math.abs(n) + 1e-9).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0');
/** 12 340,50 with the decimals dimmed. */
export function Money({ v, sign, unit, whole }: { v: number; sign?: 'in' | 'out'; unit?: string; whole?: boolean }) {
  const cents = Math.round(Math.abs(v) * 100);
  return (
    <span className={`cb-num${sign === 'in' ? ' cb-plus' : ''}`}>
      {!cents ? '' : sign === 'in' ? '+' : sign === 'out' || v < 0 ? '−' : ''}{group(cents / 100)}{whole ? '' : `,${String(cents % 100).padStart(2, '0')}`}{unit ? `\u00a0${unit}` : ''}
    </span>
  );
}

/** `open`: only the heading, the tiles below stand on the page by themselves. */
export function Section({ title, action, open, children }: { key?: React.Key; title?: string; open?: boolean; action?: React.ReactNode; children: React.ReactNode }) {
  return (
    <section className={`cb-sec${open ? ' open' : ''}`}>
      {(title || action) && <header><h2>{title}</h2>{action}</header>}
      {children}
    </section>
  );
}

export function Row({ icon, lead, title, sub, end, onClick, href, external, go, bad, expanded, plus }: {
  icon?: IconName; lead?: React.ReactNode; title: React.ReactNode; sub?: React.ReactNode; end?: React.ReactNode;
  onClick?: () => void; href?: string; external?: boolean; go?: boolean; bad?: boolean; expanded?: boolean; plus?: boolean;
}) {
  const body = (
    <>
      {icon ? <span className="cb-row-ico"><Icon n={icon} /></span> : lead}
      <span className="cb-row-main"><b>{title}</b>{sub ? <small>{sub}</small> : null}</span>
      {end !== undefined && end !== null && <span className="cb-row-end">{end}</span>}
      {go && <span className="cb-go"><Icon n="right" size={18} /></span>}
    </>
  );
  const cls = `cb-row${icon || lead ? ' has-ico' : ''}${bad ? ' bad' : ''}${plus ? ' in' : ''}`;
  if (href) return <a className={cls} href={href} {...(external ? { target: '_blank', rel: 'noreferrer' } : {})}>{body}</a>;
  if (onClick) return <button type="button" className={cls} onClick={onClick} aria-expanded={expanded}>{body}</button>;
  return <div className={cls}>{body}</div>;
}

export function Switch({ on, label, onChange, disabled }: { on: boolean; label: string; onChange: (v: boolean) => void; disabled?: boolean }) {
  return <button type="button" role="switch" aria-checked={on} aria-label={label} className="cb-sw" disabled={disabled} onClick={() => onChange(!on)} />;
}

export function Seg<V extends string | number>({ value, options, onChange, label }: { value: V; options: { v: V; label: string }[]; onChange: (v: V) => void; label: string }) {
  return (
    <div className="cb-seg" role="group" aria-label={label}>
      {options.map(o => <button key={o.v} type="button" aria-pressed={o.v === value} onClick={() => onChange(o.v)}>{o.label}</button>)}
    </div>
  );
}

export function Bar({ pct, over }: { pct: number; over?: boolean }) {
  return <span className={`cb-bar${over ? ' over' : ''}`} style={{ display: 'block' }}><span style={{ width: `${Math.max(0, Math.min(100, pct))}%` }} /></span>;
}

/** Six months of money in and out. Pointing at a month (or tabbing to it) puts its sums in the line above. */
export function Months({ rows, hidden }: { rows: { month: string; total_in: number; total_out: number }[]; hidden?: boolean }) {
  const [at, setAt] = useState<number | null>(null);
  const top = Math.max(1, ...rows.flatMap(r => [r.total_in, r.total_out]));
  const cur = rows[at ?? rows.length - 1];
  if (!cur) return null;
  const name = (m: string, month: 'short' | 'long') => new Date(`${m}-01T00:00:00`).toLocaleDateString(localeForLang(trLang()), { month });
  const sum = (v: number, sign: 'in' | 'out') => (hidden ? '••••' : <Money v={v} sign={sign} />);
  return (
    <div className="cb-months" onMouseLeave={() => setAt(null)}>
      <div className="cb-months-sum" aria-live="off">
        <div><small><i className="in" />{tr('Надходження', 'Income')}</small>{sum(cur.total_in, 'in')}</div>
        <div><small><i />{tr('Витрати', 'Spending')}</small>{sum(cur.total_out, 'out')}</div>
        <span>{name(cur.month, 'long')}</span>
      </div>
      <div className="cb-months-plot">
        {rows.map((r, i) => (
          <button key={r.month} type="button" className={r === cur ? 'on' : ''} onMouseEnter={() => setAt(i)} onFocus={() => setAt(i)} onBlur={() => setAt(null)} onClick={() => setAt(i)}
            aria-label={hidden ? name(r.month, 'long') : `${name(r.month, 'long')}: ${tr('Надходження', 'Income')} ${Math.round(r.total_in)}, ${tr('Витрати', 'Spending')} ${Math.round(r.total_out)}`}>
            <span><i className="in" style={{ height: `${r.total_in / top * 100}%` }} /><i style={{ height: `${r.total_out / top * 100}%` }} /></span>
            <small>{name(r.month, 'short').replace('.', '')}</small>
          </button>
        ))}
      </div>
    </div>
  );
}

export function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return <label className="cb-f"><span>{label}</span>{children}</label>;
}

export function Sheet({ title, onClose, wide, children }: { title: React.ReactNode; onClose: () => void; wide?: boolean; children: React.ReactNode }) {
  const ref = useRef<HTMLDivElement | null>(null);
  const close = useRef(onClose);
  close.current = onClose;
  useEffect(() => {
    const before = document.activeElement as HTMLElement | null;
    const box = ref.current;
    if (box && !box.contains(document.activeElement)) box.focus();
    const key = (e: KeyboardEvent) => {
      if (e.key === 'Escape') { e.stopPropagation(); close.current(); return; }
      if (e.key !== 'Tab' || !box) return;
      const all = [...box.querySelectorAll<HTMLElement>('button:not(:disabled),input,select,textarea,a[href]')];
      if (!all.length) return;
      const first = all[0], last = all[all.length - 1];
      if (e.shiftKey && (document.activeElement === first || document.activeElement === box)) { e.preventDefault(); last.focus(); }
      else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
    };
    document.addEventListener('keydown', key);
    // Back closes the sheet instead of leaving the page: the sheet gets its own history entry. It is added a tick
    // later so React's test double-mount adds none, and taken away again when the sheet closes another way.
    const id = Math.random().toString(36).slice(2);
    let pushed = false;
    const pushTimer = window.setTimeout(() => { history.pushState({ ...(history.state || {}), cbSheet: id }, ''); pushed = true; }, 0);
    const pop = () => { if (pushed && history.state?.cbSheet !== id) { pushed = false; close.current(); } };
    window.addEventListener('popstate', pop);
    return () => {
      document.removeEventListener('keydown', key); window.removeEventListener('popstate', pop); window.clearTimeout(pushTimer);
      if (pushed && history.state?.cbSheet === id) history.back();
      before?.focus?.();
    };
  }, []);
  return createPortal(
    <div className="cb-veil" onMouseDown={e => { if (e.target === e.currentTarget) onClose(); }}>
      <div ref={ref} className={`cb-sheet${wide ? ' wide' : ''}`} role="dialog" aria-modal="true" aria-label={typeof title === 'string' ? title : undefined} tabIndex={-1}>
        <header>
          <h2>{title}</h2>
          <button type="button" className="cb-ico" onClick={onClose} aria-label={tr('Закрити', 'Close')}><Icon n="close" /></button>
        </header>
        {children}
      </div>
    </div>,
    document.body,
  );
}

/** A pop-up menu next to its button: closes on Escape, an outside click or a choice. */
export function Drop({ button, children, open, setOpen }: { button: React.ReactNode; children: React.ReactNode; open: boolean; setOpen: (v: boolean) => void }) {
  const ref = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    if (!open) return;
    const down = (e: MouseEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false); };
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') setOpen(false); };
    document.addEventListener('mousedown', down); document.addEventListener('keydown', key);
    return () => { document.removeEventListener('mousedown', down); document.removeEventListener('keydown', key); };
  }, [open, setOpen]);
  return <div className="cb-drop" ref={ref}>{button}{open && children}</div>;
}

export const toAmount = (s: string) => parseFloat(String(s || '').replace(/[\s\u00a0]/g, '').replace(',', '.')) || 0;
export const idem = (p: string) => `${p}-${Date.now()}-${Math.random().toString(36).slice(2)}`;
