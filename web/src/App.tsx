import './index.css';
import Landing from './landing/Landing';
import React, { useCallback, useEffect, useRef, useState } from 'react';
import { setTrLang } from './appI18n';
import {
  ACTIVE_TAB_STORAGE_KEY, AppCtx, BankDataCtx, LayoutCtx, PreferencesCtx, apiRequest, clearToken, getProfilePhoto, getStoredLanguage, getToken,
  markAppContinuation, setStoredLanguage, translations, useWindowWidth,
  type AccountInfo, type ApiAnalytics, type AppCtxType, type AppLang, type BankDataCtxType, type CardInfo, type PreferencesCtxType, type TabKey,
  type TranslationKey, type TxItem, type UserInfo,
} from './core';
import Shell from './cabinet/Shell';
import Home from './cabinet/Home';
import Operations from './cabinet/Operations';
import Cards from './cabinet/Cards';
import Finance from './cabinet/Finance';
import Settings from './cabinet/Settings';
import Transfer from './cabinet/Transfer';
import Login from './cabinet/Login';
import { LinkGate } from './cabinet/Identity';
import Shop from './cabinet/Shop';

export class ErrorBoundary extends React.Component<{ children: React.ReactNode }, { error: string | null }> {
  override state = { error: null } as { error: string | null };
  static getDerivedStateFromError(err: Error): { error: string | null } { return { error: err.message }; }
  render() {
    if (this.state.error) {
      const tt = translations[getStoredLanguage()];
      return (
        <div style={{ position: 'fixed', top: 0, left: 0, right: 0, bottom: 0, background: '#000', color: '#d8d8d8', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 12, padding: 24, fontFamily: 'sans-serif' }}>
          <div style={{ fontSize: 20 }}>{tt.error_boundary_title}</div>
          <div style={{ fontSize: 13, color: 'rgba(215,215,215, 0.6)', maxWidth: 400, textAlign: 'center' }}>{this.state.error}</div>
          <button onClick={() => window.location.reload()} style={{ marginTop: 8, padding: '10px 20px', borderRadius: 10, background: '#c9da4f', color: '#1f241b', border: 'none', cursor: 'pointer', fontWeight: 600 }}>{tt.error_boundary_refresh}</button>
        </div>
      );
    }
    return this.props.children;
  }
}

const SCREENS: Record<TabKey, React.ComponentType> = { overview: Home, operations: Operations, cards: Cards, finance: Finance, market: Shop, profile: Settings, transfer: Transfer };

// The open section lives in the address (#finance/loans), so Back, refresh and a bookmark all work.
type Route = { tab: TabKey; sub: string };
const isTab = (x: unknown): x is TabKey => typeof x === 'string' && x in SCREENS;
function readRoute(): Route {
  const [tab, sub = ''] = location.hash.slice(1).split('/');
  if (isTab(tab)) return { tab, sub: decodeURIComponent(sub) };
  let saved: string | null = null;
  try { saved = localStorage.getItem(ACTIVE_TAB_STORAGE_KEY); } catch { /* storage can be blocked */ }
  return { tab: isTab(saved) ? saved : 'overview', sub: '' };
}

export default function App({ initialAuthView }: { initialAuthView?: 'login' | 'register' } = {}) {
  const [authView, setAuthView] = useState<'promo' | 'login' | 'register'>(() => initialAuthView ?? (location.hash === '#login' ? 'login' : location.hash === '#register' ? 'register' : 'promo'));
  const [authed, setAuthed] = useState(() => !!getToken());
  const [route, setRoute] = useState<Route>(readRoute);
  const [profilePhoto, setProfilePhotoValue] = useState(getProfilePhoto);
  const [lang, setLangState] = useState<AppLang>(getStoredLanguage);
  const [tabBarHidden, setTabBarHidden] = useState(false);
  const [toastMsg, setToastMsg] = useState('');
  const [user, setUser] = useState<UserInfo | null>(null);
  const [account, setAccount] = useState<AccountInfo | null>(null);
  const [transactions, setTransactions] = useState<TxItem[]>([]);
  const [cards, setCards] = useState<CardInfo[]>([]);
  const [analytics, setAnalytics] = useState<ApiAnalytics | null>(null);
  const [loading, setLoading] = useState(() => !!getToken());
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState('');
  const [gate, setGate] = useState(false);   // an old account waits for Google or Apple
  const toastTimer = useRef<number | undefined>(undefined);
  const isDesktop = useWindowWidth() >= 768;
  const t = useCallback((key: TranslationKey) => translations[lang][key], [lang]);

  // Inline tr('…', '…') strings read the language from here; set it before the tree renders.
  setTrLang(lang);
  useEffect(() => {
    document.documentElement.lang = lang;
    if (authed) document.title = `TaxTech · ${translations[lang].personal_cabinet}`;
  }, [lang, authed]);

  const goTo = useCallback((tab: TabKey, sub = '') => {
    const hash = `#${tab}${sub ? `/${encodeURIComponent(sub)}` : ''}`;
    if (location.hash !== hash) history.pushState(null, '', hash);
    setRoute({ tab, sub });
    markAppContinuation();
    try { localStorage.setItem(ACTIVE_TAB_STORAGE_KEY, tab); } catch { /* storage can be blocked */ }
  }, []);
  useEffect(() => {
    if (!authed) return;
    const back = () => setRoute(readRoute());
    window.addEventListener('popstate', back);
    return () => window.removeEventListener('popstate', back);
  }, [authed]);

  const toast = useCallback((msg: string) => {
    window.clearTimeout(toastTimer.current);
    setToastMsg(msg);
    toastTimer.current = window.setTimeout(() => setToastMsg(''), 2800);
  }, []);

  const logout = useCallback(() => {
    clearToken();
    history.replaceState(null, '', '/');
    try { localStorage.removeItem(ACTIVE_TAB_STORAGE_KEY); } catch { /* storage can be blocked */ }
    setAuthed(false); setAuthView('promo'); setRoute({ tab: 'overview', sub: '' });
    setUser(null); setAccount(null); setCards([]); setTransactions([]); setAnalytics(null); setError(''); setLoading(false); setGate(false);
  }, []);

  const load = async (silent = false) => {
    if (silent) setRefreshing(true); else setLoading(true);
    try {
      const [dashboard, cardList, summary] = await Promise.all([
        apiRequest<{ user: UserInfo; account: AccountInfo; transactions?: TxItem[] }>('/api/dashboard'),
        apiRequest<CardInfo[]>('/api/cards'),
        apiRequest<ApiAnalytics>('/api/analytics/summary').catch(() => null),
      ]);
      setUser(dashboard.user); setAccount(dashboard.account); setTransactions(dashboard.transactions ?? []);
      setCards(Array.isArray(cardList) ? cardList : []); setAnalytics(summary); setError('');
    } catch (e) {
      if ((e as { status?: number }).status === 401) { logout(); return; }
      if ((e as { code?: string }).code === 'link_required') { setGate(true); return; }
      if (!silent) setError((e as Error).message || t('data_load_failed'));
    } finally { setRefreshing(false); setLoading(false); }
  };
  const loadRef = useRef(load);
  loadRef.current = load;
  // Server texts (operation names, tips) come in the app's language, so a language change reloads them.
  const loadedLang = useRef<AppLang | null>(null);
  useEffect(() => {
    if (!authed) { loadedLang.current = null; return; }
    loadRef.current(loadedLang.current !== null);
    loadedLang.current = lang;
    // Picks up money that arrives while the page is open.
    if (gate) return;
    const id = window.setInterval(() => { if (document.visibilityState !== 'hidden') loadRef.current(true); }, 30_000);
    return () => window.clearInterval(id);
  }, [authed, lang, gate]);
  const refresh = useCallback(() => loadRef.current(true), []);

  const prefs: PreferencesCtxType = { profilePhoto, setProfilePhotoValue, lang, setLang: l => { setStoredLanguage(l); setLangState(l); }, t };

  if (!authed && authView === 'promo') return <Landing onAuth={m => { if (m !== 'app') { history.pushState(null, '', '/#' + m); setAuthView(m); } }} />;
  if (!authed) {
    return (
      <PreferencesCtx.Provider value={prefs}>
        <Login key={authView} initialMode={authView as 'login' | 'register'} onBack={() => { history.replaceState(null, '', '/'); setAuthView('promo'); }} onLogin={() => {
          // came from Roma Live's "Sign in to pay": go back to the map, now signed in
          try { const next = sessionStorage.getItem('tt-after-login'); sessionStorage.removeItem('tt-after-login'); if (next && /^\/(roma|pay\/[\w-]+)$/.test(next)) { location.replace(next); return; }
            if (next && /^#transfer\/to:KP-[\w-]+(:[\d.]+)?$/i.test(next)) history.replaceState(null, '', `/${next}`); } catch { /* ignore */ }
          markAppContinuation();
          setRoute(readRoute()); setLoading(true); setAuthed(true);
        }} />
      </PreferencesCtx.Provider>
    );
  }

  if (gate) return <PreferencesCtx.Provider value={prefs}><LinkGate onDone={() => { setLoading(true); setGate(false); }} onLogout={logout} /></PreferencesCtx.Provider>;

  const app: AppCtxType = { logout, goTo, sub: route.sub, toast, user, account, transactions, cards, refreshDashboard: refresh, openTransfer: m => goTo('transfer', m), tabBarHidden, setTabBarHidden };
  const bank: BankDataCtxType = { loading, refreshing, error, analytics, refresh };
  const Screen = SCREENS[route.tab];
  return (
    <PreferencesCtx.Provider value={prefs}>
      <AppCtx.Provider value={app}>
        <BankDataCtx.Provider value={bank}>
          <LayoutCtx.Provider value={isDesktop ? 'desktop' : 'mobile'}>
            <Shell tab={route.tab}><Screen /></Shell>
            <div className={toastMsg ? 'cb-toast' : ''} role="status">{toastMsg}</div>
          </LayoutCtx.Provider>
        </BankDataCtx.Provider>
      </AppCtx.Provider>
    </PreferencesCtx.Provider>
  );
}
