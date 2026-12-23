import './cabinet.css';
import React, { useEffect, useMemo, useRef, useState } from 'react';
import markSvg from '../assets/mark.svg?raw';
import { apiRequest, fmtDateLabel, fmtTime, useApp, useBankData, useLayout, usePreferences, type ApiNotification, type TabKey } from '../core';
import { tr } from '../appI18n';
import { txTitle } from './data';
import { Drop, Icon, Money, type IconName } from './ui';

const useTabs = (): { k: TabKey; label: string; icon: IconName }[] => {
  const { t } = usePreferences();
  return [
    { k: 'overview', label: tr('Головна', 'Home'), icon: 'home' },
    { k: 'operations', label: t('operations_title'), icon: 'list' },
    { k: 'cards', label: tr('Картки', 'Cards'), icon: 'card' },
    { k: 'finance', label: tr('Фінанси', 'Finance'), icon: 'coins' },
  ];
};

/** Every section, one click away: the side menu on a computer. */
const useMenu = (): { k: TabKey; s?: string; label: string; icon: IconName }[][] => {
  const { t } = usePreferences();
  const [home, operations, cards] = useTabs();
  return [
    [home, operations, { k: 'transfer', label: tr('Платежі', 'Payments'), icon: 'send' }, cards],
    [
      { k: 'finance', s: 'savings', label: tr('Заощадження', 'Savings'), icon: 'deposit' },
      { k: 'finance', s: 'loans', label: tr('Кредити', 'Loans'), icon: 'loan' },
      { k: 'finance', s: 'budget', label: tr('Бюджет', 'Budget'), icon: 'coins' },
      { k: 'finance', s: 'regular', label: tr('Регулярні платежі', 'Recurring payments'), icon: 'repeat' },
      { k: 'finance', s: 'exchange', label: tr('Обмін валют', 'Currency exchange'), icon: 'exchange' },
    ],
    [{ k: 'market', label: tr('Магазин', 'Shop'), icon: 'bag' }, { k: 'profile', label: tr('Налаштування', 'Settings'), icon: 'user' }],
  ];
};

/** The bank is light while the landing is dark: the browser bar and the area behind the page follow. */
export function useLight() {
  useEffect(() => {
    const meta = document.querySelector('meta[name=theme-color]'), was = meta?.getAttribute('content') ?? '', bg = document.body.style.background;
    meta?.setAttribute('content', '#121710'); document.body.style.background = '#f4f3ec';
    return () => { meta?.setAttribute('content', was); document.body.style.background = bg; };
  }, []);
}

export default function Shell({ tab, children }: { tab: TabKey; children: React.ReactNode }) {
  const phone = useLayout() !== 'desktop';
  const { goTo, tabBarHidden, sub, refreshDashboard } = useApp();
  const pull = usePull(phone, refreshDashboard);
  const { loading, error } = useBankData();
  const { t, profilePhoto } = usePreferences();
  const { user, logout } = useApp();
  const [search, setSearch] = useState(false);
  const [menu, setMenu] = useState(false);
  const scroll = useRef<HTMLElement | null>(null);
  const tabs = useTabs();
  const sections = useMenu();
  useLight();
  // On a phone the browser bar takes the colour of the top: the night sky on the home screen, the page colour elsewhere.
  useEffect(() => {
    if (!phone) return;
    const meta = document.querySelector('meta[name=theme-color]');
    meta?.setAttribute('content', tab === 'overview' ? '#121710' : '#f4f3ec');
    return () => meta?.setAttribute('content', '#121710');
  }, [phone, tab]);
  const page = tab === 'operations' ? tab : `${tab}/${sub}`;
  useEffect(() => { scroll.current?.scrollTo(0, 0); }, [page]);
  useEffect(() => {
    const key = (e: KeyboardEvent) => { if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); setSearch(s => !s); } };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, []);
  const go = (k: TabKey, s?: string) => { setMenu(false); goTo(k, s); };
  const name = (user?.full_name || '').trim();

  return (
      <div className={`cb${phone ? ' ph' : ''}${phone && tab === 'overview' ? ' is-home' : ''}`}>
        <header className="cb-top">
          <button type="button" className="cb-logo" onClick={() => go('overview')} aria-label="TaxTech">
            <i aria-hidden="true" style={{ display: 'contents' }} dangerouslySetInnerHTML={{ __html: markSvg }} /><span>TaxTech</span>
          </button>
          {!phone && <button type="button" className="cb-find" onClick={() => setSearch(true)}><Icon n="search" size={18} />{t('dk_search')}</button>}
          <div className="cb-tools">
            {phone && <button type="button" className="cb-ico" onClick={() => setSearch(true)} aria-label={t('dk_search')}><Icon n="search" size={22} /></button>}
            <Bell />
            {!phone && (
              <Drop open={menu} setOpen={setMenu} button={
                <button type="button" className="cb-me" aria-expanded={menu} onClick={() => setMenu(v => !v)}>
                  {profilePhoto ? <img src={profilePhoto} alt="" /> : <Icon n="user" />}<span>{name}</span><Icon n="down" size={16} />
                </button>}>
                <div className="cb-menu">
                  <button type="button" onClick={() => go('profile')}><Icon n="user" />{tr('Налаштування', 'Settings')}</button>
                  <a href="/roma"><Icon n="pin" />Roma Live</a>
                  <a href="/?home=1"><Icon n="globe" />{tr('Сайт', 'Website')}</a>
                  <hr />
                  <button type="button" onClick={logout}><Icon n="out" />{tr('Вийти', 'Sign out')}</button>
                </div>
              </Drop>
            )}
          </div>
        </header>
        <div className="cb-body">
          {!phone && (
            <nav className="cb-menu-side" aria-label={t('dk_group_go')}>
              {sections.map((g, i) => (
                <React.Fragment key={i}>
                  {i > 0 && <hr />}
                  {g.map(x => {
                    const on = x.k === tab && (!x.s || x.s === (sub || 'savings'));
                    return <button key={x.k + (x.s ?? '')} type="button" title={x.label} aria-current={on ? 'page' : undefined} onClick={() => go(x.k, x.s)}><Icon n={x.icon} /><span>{x.label}</span></button>;
                  })}
                </React.Fragment>
              ))}
            </nav>
          )}
          <main className="cb-scroll" ref={el => { scroll.current = el; pull.ref(el); }}>
            {phone && <div className={`cb-ptr${pull.busy ? ' spin' : ''}`} style={{ height: pull.busy ? 44 : pull.dy }} aria-hidden="true"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" style={{ transform: `rotate(${pull.dy * 4}deg)` }}><path d="M20 12a8 8 0 11-2.3-5.6M20 4v4h-4" /></svg></div>}
            {error && <div className="cb-page" style={{ paddingBottom: 0 }}><p className="cb-err" role="alert">{error}</p></div>}
            {loading ? <Loading label={t('loading_data')} /> : children}
          </main>
        </div>
        {phone && !tabBarHidden && (
          <nav className="cb-tabs">
            {[...tabs, { k: 'profile' as TabKey, label: tr('Більше', 'More'), icon: 'more' as IconName }].map(x => (
              <button key={x.k} type="button" aria-current={x.k === tab || (x.k === 'profile' && tab === 'market') || (x.k === 'overview' && tab === 'transfer') ? 'page' : undefined} onClick={() => go(x.k)}><i><Icon n={x.icon} size={22} /></i><span>{x.label}</span></button>
            ))}
          </nav>
        )}
        {search && <Search onClose={() => setSearch(false)} />}
      </div>
  );
}

/** Phone: pull the page down from the very top to load the balance and operations again. */
function usePull(on: boolean, refresh: () => void) {
  const [dy, setDy] = useState(0);
  const [busy, setBusy] = useState(false);
  const el = useRef<HTMLElement | null>(null);
  const live = useRef({ y0: -1, dy: 0 });
  const refreshRef = useRef(refresh);
  refreshRef.current = refresh;
  useEffect(() => {
    const box = el.current;
    if (!on || !box) return;
    const start = (e: TouchEvent) => { live.current.y0 = box.scrollTop <= 0 ? e.touches[0].clientY : -1; live.current.dy = 0; };
    const move = (e: TouchEvent) => {
      if (live.current.y0 < 0) return;
      const d = e.touches[0].clientY - live.current.y0;
      if (d <= 0) { live.current.dy = 0; setDy(0); return; }
      live.current.dy = Math.min(80, d * 0.45); setDy(live.current.dy);
    };
    const end = () => {
      if (live.current.dy >= 60) {
        setBusy(true); refreshRef.current();
        window.setTimeout(() => setBusy(false), 900);
      }
      live.current.y0 = -1; live.current.dy = 0; setDy(0);
    };
    box.addEventListener('touchstart', start, { passive: true });
    box.addEventListener('touchmove', move, { passive: true });
    box.addEventListener('touchend', end); box.addEventListener('touchcancel', end);
    return () => { box.removeEventListener('touchstart', start); box.removeEventListener('touchmove', move); box.removeEventListener('touchend', end); box.removeEventListener('touchcancel', end); };
  }, [on]);
  return { dy, busy, ref: (node: HTMLElement | null) => { el.current = node; } };
}

function Loading({ label }: { label: string }) {
  return (
    <div className="cb-page" role="status" aria-label={label}>
      <div className="cb-skel" style={{ width: 320, maxWidth: '80%', height: 44, marginBottom: 20 }} />
      <div className="cb-skel" style={{ height: 360 }} />
    </div>
  );
}

export function Bell() {
  const { t, lang } = usePreferences();
  const [open, setOpen] = useState(false);
  const [items, setItems] = useState<ApiNotification[] | null>(null);
  const [unread, setUnread] = useState(0);
  useEffect(() => { apiRequest<{ count: number }>('/api/notifications/unread-count').then(d => setUnread(d.count || 0)).catch(() => {}); }, []);
  const toggle = async () => {
    setOpen(!open);
    if (open) return;
    try {
      const list = await apiRequest<ApiNotification[]>('/api/notifications');
      setItems(Array.isArray(list) ? list : []);
      await apiRequest('/api/notifications/read-all', { method: 'POST' });
      setUnread(0);
    } catch { setItems(x => x ?? []); }
  };
  return (
    <Drop open={open} setOpen={setOpen} button={
      <button type="button" className="cb-ico" onClick={toggle} aria-expanded={open} aria-label={unread ? `${t('notifications_center')}: ${unread}` : t('notifications_center')}><Icon n="bell" />{unread > 0 && <span className="cb-dot" />}</button>}>
      <div className="cb-menu wide" style={{ maxWidth: 'calc(100vw - 24px)' }}>
        {!items?.length && <div className="cb-empty">{items ? t('no_new_notifications') : '…'}</div>}
        {items?.map(n => (
          <div key={n.id} style={{ padding: '10px 12px' }}>
            <b style={{ fontWeight: n.is_read ? 600 : 700 }}>{n.title}</b>
            {n.body && <p className="cb-note" style={{ color: 'var(--ink2)' }}>{n.body}</p>}
            <p className="cb-note">{fmtDateLabel(n.created_at, lang)}, {fmtTime(n.created_at, lang)}</p>
          </div>
        ))}
      </div>
    </Drop>
  );
}

// ── ⌘K: pages, actions and operations in one search ──
interface Hit { id: string; group: string; label: string; icon: IconName; hint?: React.ReactNode; run: () => void }
function Search({ onClose }: { onClose: () => void }) {
  const { t } = usePreferences();
  const { goTo, openTransfer, transactions } = useApp();
  const sections = useMenu();
  const [q, setQ] = useState('');
  const [at, setAt] = useState(0);
  const list = useRef<HTMLDivElement | null>(null);
  const base: Hit[] = [
    { id: 'send', group: t('dk_group_actions'), label: tr('Переказати', 'Transfer'), icon: 'send', run: () => openTransfer('by_card') },
    { id: 'topup', group: t('dk_group_actions'), label: t('quick_topup'), icon: 'topup', run: () => openTransfer('topup') },
    ...sections.flat().map<Hit>(x => ({ id: x.k + (x.s ?? ''), group: t('dk_group_go'), label: x.label, icon: x.icon, run: () => goTo(x.k, x.s) })),
  ];
  const s = q.trim().toLowerCase();
  const hits = useMemo<Hit[]>(() => !s ? base : [
    ...base.filter(h => h.label.toLowerCase().includes(s)),
    ...(s.length < 2 ? [] : transactions.filter(x => `${x.description} ${x.amount}`.toLowerCase().includes(s)).slice(0, 8).map<Hit>(x => ({
      id: `tx${x.id}`, group: t('dk_group_tx'), label: txTitle(x), icon: x.direction === 'in' ? 'income' : 'send', hint: <Money v={x.amount} sign={x.direction === 'in' ? 'in' : 'out'} />, run: () => goTo('operations', String(x.id)),
    }))),
  ], [s, transactions]);
  useEffect(() => { setAt(0); }, [s]);
  useEffect(() => { list.current?.querySelector('[aria-selected=true]')?.scrollIntoView({ block: 'nearest' }); }, [at]);
  const run = (h?: Hit) => { if (h) { onClose(); h.run(); } };
  const key = (e: React.KeyboardEvent) => {
    if (e.key === 'Escape') onClose();
    else if (e.key === 'ArrowDown') { e.preventDefault(); setAt(i => Math.min(hits.length - 1, i + 1)); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setAt(i => Math.max(0, i - 1)); }
    else if (e.key === 'Enter') run(hits[at]);
  };
  return (
    <div className="cb-veil" style={{ padding: '0 16px' }} onMouseDown={e => { if (e.target === e.currentTarget) onClose(); }}>
      <div className="cb-sheet cb-cmd" role="dialog" aria-modal="true" aria-label={t('dk_search')}>
        <input autoFocus value={q} onChange={e => setQ(e.target.value)} onKeyDown={key} placeholder={t('dk_search_ph')} role="combobox" aria-expanded="true" aria-controls="cb-hits" aria-activedescendant={hits[at] ? `cb-hit-${at}` : undefined} />
        <div ref={list} id="cb-hits" role="listbox">
          {!hits.length && <div className="cb-empty">{t('dk_no_results')}</div>}
          {hits.map((h, i) => (
            <React.Fragment key={h.id}>
              {hits[i - 1]?.group !== h.group && <p role="presentation">{h.group}</p>}
              <div id={`cb-hit-${i}`} role="option" aria-selected={i === at} onMouseMove={() => setAt(i)} onClick={() => run(h)}><Icon n={h.icon} /><span>{h.label}</span>{h.hint && <em>{h.hint}</em>}</div>
            </React.Fragment>
          ))}
        </div>
      </div>
    </div>
  );
}
