import {StrictMode, Suspense, lazy, useEffect, useState} from 'react';
import {createRoot} from 'react-dom/client';
import Landing from './landing/Landing';
import { installFormGuard } from './formGuard';

installFormGuard();

// A logged-out visitor gets only the landing; the banking app (App.tsx, most of the bundle) loads in its own chunk,
// fetched while the browser is idle or when the visitor taps log in / sign up.
type AuthView = 'login' | 'register';
const loadApp = () => import('./App.tsx');
const CityLive = lazy(() => import('./city/CityLive'));
const PayQR = lazy(() => import('./city/PayQR'));
const Blog = lazy(() => import('./blog/Blog'));
const App = lazy(() => loadApp().then(m => ({
  default: (p: { initialAuthView?: AuthView }) => <m.ErrorBoundary><m.default {...p} /></m.ErrorBoundary>,
})));

function hasToken() {
  try { return !!localStorage.getItem('army_bank_token'); } catch { return false; }
}

/** A payment link opened while signed out: sign in first, then the transfer opens filled in. */
function payLinkFirst(): boolean {
  if (hasToken() || !/^#transfer\/to:KP-[\w-]+(:[\d.]+)?$/i.test(location.hash)) return false;
  try { sessionStorage.setItem('tt-after-login', location.hash); } catch { /* storage can be blocked */ }
  history.replaceState(null, '', '/#login');
  return true;
}

function Root() {
  const [view, setView] = useState<AuthView | 'app' | null>(() => payLinkFirst() ? 'login' :
    (hasToken() && !/[?&]home\b/.test(location.search)) || location.hash === '#login' || location.hash === '#register' ? 'app' : null);
  useEffect(() => {
    if (view) return;
    // The app chunk is prefetched after the page has settled, and not at all on a saver/slow connection.
    const net = (navigator as Navigator & { connection?: { saveData?: boolean; effectiveType?: string } }).connection;
    if (net?.saveData || /(^|-)2g$/.test(net?.effectiveType ?? '')) return;
    const run = () => { loadApp().catch(() => {}); };
    const go = () => { if (window.requestIdleCallback) window.requestIdleCallback(run, { timeout: 6000 }); else window.setTimeout(run, 4000); };
    if (document.readyState === 'complete') go(); else window.addEventListener('load', go, { once: true });
  }, [view]);
  // Back from the sign-in form returns to the landing, not out of the site.
  useEffect(() => {
    const back = () => {
      if (hasToken()) return;
      const form = location.hash.match(/^#(login|register)$/)?.[1] as AuthView | undefined;
      if (form) setView(form); else if (!document.querySelector('.ld')) setView(null);
    };
    window.addEventListener('popstate', back);
    return () => window.removeEventListener('popstate', back);
  }, []);
  const payCode = location.pathname.match(/^\/pay\/([\w-]{6,24})\/?$/)?.[1];
  if (payCode) return <Suspense fallback={<div style={{ position: 'fixed', inset: 0, background: '#05060a' }} />}><PayQR code={payCode} /></Suspense>;
  const blog = location.pathname.match(/^\/blog(?:\/([\w-]+))?\/?$/);
  if (blog) return <Suspense fallback={<div style={{ position: 'fixed', inset: 0, background: '#0a0d0d' }} />}><Blog slug={blog[1]} /></Suspense>;
  if (/^\/roma\/?$/.test(location.pathname)) return <Suspense fallback={<div style={{ position: 'fixed', inset: 0, background: '#040507' }} />}><CityLive /></Suspense>;
  if (!view) return <Landing authed={hasToken()} onAuth={v => { if (v === 'app') history.replaceState(null, '', '/'); else history.pushState(null, '', '/#' + v); setView(v); }} />;
  return (
    <Suspense fallback={<div style={{ position: 'fixed', inset: 0, background: '#f4f3ec' }} />}>
      <App initialAuthView={view === 'app' ? undefined : view} />
    </Suspense>
  );
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <Root />
  </StrictMode>,
);
