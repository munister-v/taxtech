import { useEffect, useRef, useState, type ReactNode } from 'react';
import markSvg from '../assets/mark.svg?raw';
import Lupo from '../landing/Lupo';
import { POSTS, postBySlug, type Block, type Post } from './posts';
import { INLINE, VIZ } from './Viz';
import './blog.css';

// The bank's journal: /blog opens on the newest article, /blog/<slug> is one article. The landing's language (night Rome,
// ink, off-white, lime for the one action), its own scroll box because the bank's body never scrolls.

const APP_STORE = 'https://apps.apple.com/ua/app/tax-tech-digital-finance-lab/id6830268604';

const day = (iso: string) => new Date(iso + 'T12:00:00Z').toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' });

function signedIn() {
  try { return !!localStorage.getItem('army_bank_token'); } catch { return false; }
}

function usePage(title: string, desc: string) {
  useEffect(() => {
    document.title = title;
    const root = document.documentElement, lang = root.lang, bg = document.body.style.background;
    root.lang = 'en'; document.body.style.background = '#0a0d0d';
    const meta = (sel: string, v: string) => { const m = document.querySelector<HTMLMetaElement>(sel); const old = m?.getAttribute('content'); m?.setAttribute('content', v); return () => { if (m && old != null) m.setAttribute('content', old); }; };
    const undo = [meta('meta[name="theme-color"]', '#0a0d0d'), meta('meta[name="color-scheme"]', 'dark'), meta('meta[name="description"]', desc)];
    return () => { undo.forEach(f => f()); root.lang = lang; document.body.style.background = bg; };
  }, [title, desc]);
}

const Mark = () => <i className="tb-mark" aria-hidden="true" dangerouslySetInnerHTML={{ __html: markSvg }} />;

function Head({ solid }: { solid: boolean }) {
  return (
    <header className={`tb-top${solid ? ' solid' : ''}`}>
      <div className="tb-wrap">
        <a className="tb-logo" href="/" aria-label="TaxTech, the bank"><Mark /><span>TaxTech</span></a>
        <nav className="tb-nav" aria-label="Sections"><a href="/blog" aria-current="page">Blog</a></nav>
        <div className="tb-tools">
          {signedIn()
            ? <a className="tb-btn main sm" href="/">My account</a>
            : <><a className="tb-btn sm tb-wide-only" href="/#login">Sign in</a><a className="tb-btn main sm" href="/#register">Open an account</a></>}
        </div>
      </div>
    </header>
  );
}

function Foot() {
  return (
    <footer className="tb-foot">
      <div className="tb-wrap">
        <div className="tb-foot-top">
          <a href="/" className="tb-logo" aria-label="TaxTech, the bank"><Mark /><span>TaxTech</span></a>
          <nav aria-label="Footer">
            <a href="/">Bank</a><a href="/blog">Blog</a>
            <a href={APP_STORE} target="_blank" rel="noreferrer">App Store</a>
            <a href="/privacy.html">Privacy</a>
          </nav>
        </div>
        <p>© {new Date().getFullYear()} TaxTech &amp; Munister</p>
        <div className="tb-foot-word" aria-hidden="true">TaxTech</div>
      </div>
    </footer>
  );
}

/** The last screen of both pages: the same call as on the landing, Lupo with a coin. */
function End() {
  const authed = signedIn();
  return (
    <section className="tb-end">
      <div className="tb-end-text">
        <h2>Open an account today</h2>
        <div className="tb-go">
          <a className="tb-btn main" href={authed ? '/' : '/#register'}>{authed ? 'My account' : 'Open an account'}</a>
          <a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="168" height="56" loading="lazy" /></a>
        </div>
      </div>
      <Lupo pose="coin" dusk className="tb-end-lupo" />
    </section>
  );
}

/** The picture of a post edge to edge, what stands on it sits at the bottom left. */
function Hero({ post, className, children }: { post: Post; className: string; children: ReactNode }) {
  return (
    <div className={`tb-hero ${className}`}>
      <picture className="tb-photo" aria-hidden="true">
        {post.coverTall && <source media="(max-width: 767px)" srcSet={post.coverTall} />}
        <img src={post.cover} alt="" fetchPriority="high" decoding="async" />
      </picture>
      <div className="tb-hero-text">{children}</div>
    </div>
  );
}

const Meta = ({ post, min }: { post: Post; min?: number }) => (
  <p className="tb-meta"><span>{post.section}</span><span>{day(post.date)}</span><span>Viacheslav Munister</span>{min && <span>{min} min</span>}</p>
);

// a small highlighter for the SQL and pseudo-code snippets: keywords, strings, numbers, comments
const KW = /\b(UPDATE|SET|WHERE|AND|SELECT|FROM|INSERT|INTO|VALUES|RETURNING|IF|THEN|ELSE|NOT|NULL|new|processing|replay|conflict)\b/g;
function hl(code: string): ReactNode[] {
  return code.split('\n').flatMap((line, li, all) => {
    const m = line.match(/^(.*?)(--.*|#.*)?$/) as RegExpMatchArray;
    const parts: ReactNode[] = [];
    m[1].split(/('[^']*'|\b\d+(?:\.\d+)?\b|\b[A-Za-z]+\b)/).forEach((tok, i) => {
      if (/^'/.test(tok)) parts.push(<span key={`${li}-${i}`} className="s">{tok}</span>);
      else if (/^\d/.test(tok)) parts.push(<span key={`${li}-${i}`} className="n">{tok}</span>);
      else if (new RegExp(KW.source).test(tok) && /^[A-Za-z]+$/.test(tok) && tok === tok.toUpperCase()) parts.push(<span key={`${li}-${i}`} className="k">{tok}</span>);
      else if (tok) parts.push(<span key={`${li}-${i}`}>{tok}</span>);
    });
    if (m[2]) parts.push(<span key={`${li}-c`} className="c">{m[2]}</span>);
    if (li < all.length - 1) parts.push(<span key={`${li}-n`}>{'\n'}</span>);
    return parts;
  });
}

function Item({ b }: { b: Block }) {
  if ('p' in b) return <p className="tb-p">{b.p}</p>;
  if ('quote' in b) return <blockquote className="tb-quote"><p>“{b.quote}”</p>{b.by && <cite>{b.by}</cite>}</blockquote>;
  if ('ul' in b) return <ul className="tb-ul">{b.ul.map(x => <li key={x}>{x}</li>)}</ul>;
  if ('code' in b) return <pre className="tb-code" tabIndex={0}><code>{hl(b.code)}</code></pre>;
  if ('viz' in b) { const V = VIZ[b.viz]; return V ? <V /> : null; }
  if ('table' in b) return (
    <table className="tb-table"><thead><tr>{b.table.head.map(h => <th key={h}>{h}</th>)}</tr></thead>
      <tbody>{b.table.rows.map(r => <tr key={r[0]}>{r.map((c, k) => <td key={k} data-head={b.table.head[k]}>{c}</td>)}</tr>)}</tbody></table>
  );
  if ('callout' in b) return <aside className="tb-callout"><b>{b.callout[0]}</b><p>{b.callout[1]}</p></aside>;
  if ('phones' in b) return <div className="tb-phones">{b.phones.map(ph => <div key={ph.img} className="phone"><img src={ph.img} alt={ph.alt} width="660" height="1431" loading="lazy" decoding="async" /></div>)}</div>;
  if ('img' in b) return <figure className="tb-fig"><img src={b.img} alt={b.cap} loading="lazy" decoding="async" /><figcaption>{b.cap}</figcaption></figure>;
  return null;
}

/** A hyphen never ends a line of a heading. */
const whole = (h = '') => h.replace(/-/g, '\u2060-\u2060');
const anchor = (h: string) => h.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
/** What stands beside the heading; everything else takes the whole width. */
const reads = (b: Block) => !('table' in b || 'phones' in b || 'img' in b || ('viz' in b && !INLINE.has(b.viz)));

/** The article cut at its headings: each part has its heading on the left, holding while the text goes by on the right. */
function parts(body: Block[]) {
  const out: { h2?: string; runs: { text: boolean; items: Block[] }[] }[] = [{ runs: [] }];
  body.forEach(b => {
    if ('h2' in b) { out.push({ h2: b.h2, runs: [] }); return; }
    const at = out[out.length - 1], last = at.runs[at.runs.length - 1], text = reads(b);
    if (text && last?.text) last.items.push(b); else at.runs.push({ text, items: [b] });
  });
  return out;
}

const minutes = (body: Block[]) => Math.round(body.map(b => 'p' in b ? b.p : 'callout' in b ? b.callout[1] : '').join(' ').split(/\s+/).length / 220);

function Article({ post }: { post: Post }) {
  usePage(`${post.title} | TaxTech Blog`, post.dek);
  const [intro, ...rest] = parts(post.body);
  const links = rest.map(s => <li key={s.h2}><a href={`#${anchor(s.h2 ?? '')}`}>{s.h2}</a></li>);
  const runs = (s: (typeof rest)[number], head?: ReactNode) => s.runs.map((r, i) => r.text
    ? <div key={i} className="tb-run">{i === 0 && head}<div className="tb-text">{r.items.map((b, k) => <Item key={k} b={b} />)}</div></div>
    : <Item key={i} b={r.items[0]} />);
  return (
    <main>
      <article>
        <Hero post={post} className="tb-hero-article">
          <a className="tb-back" href="/blog"><span aria-hidden="true">←</span> All articles</a>
          <h1>{post.title}</h1>
          <Meta post={post} min={minutes(post.body)} />
        </Hero>
        <div className="tb-sec tb-intro">
          <p className="tb-dek">{post.dek}</p>
          <details className="tb-toc-m"><summary>Contents</summary><ol>{links}</ol></details>
          {runs(intro, <nav className="tb-toc" aria-label="Contents"><ol>{links}</ol></nav>)}
        </div>
        {rest.map(s => <section key={s.h2} id={anchor(s.h2 ?? '')} className="tb-sec">{runs(s, <h2>{whole(s.h2)}</h2>)}</section>)}
        <div className="tb-sec tb-after">
          <p>Viacheslav Munister is the product architect and developer of TaxTech.</p>
          <ul className="tb-tags">{post.tags.map(t => <li key={t}>{t}</li>)}</ul>
        </div>
      </article>
      <End />
    </main>
  );
}

function Index() {
  usePage('Blog | TaxTech', 'Notes from the people who build TaxTech: design, the card, Rome and the bank underneath.');
  const [first, ...rest] = POSTS;
  return (
    <main>
      <h1 className="tb-sr">Blog</h1>
      <Hero post={first} className="tb-hero-index">
        <Meta post={first} />
        <h2><a href={`/blog/${first.slug}`}>{first.title}</a></h2>
        <p className="tb-hero-dek">{first.dek}</p>
        <a className="tb-btn ink" href={`/blog/${first.slug}`}>Read article</a>
      </Hero>
      {rest.length > 0 && (
        <ul className="tb-list">
          {rest.map(p => (
            <li key={p.slug}>
              <a className="tb-row" href={`/blog/${p.slug}`}>
                <img src={p.cover} alt="" loading="lazy" decoding="async" />
                <span><b>{p.title}</b><small>{p.section} · {day(p.date)}</small></span>
              </a>
            </li>
          ))}
        </ul>
      )}
      <End />
    </main>
  );
}

function Missing() {
  usePage('Not found | TaxTech Blog', 'This article does not exist.');
  return (
    <main className="tb-missing">
      <h1>Not found</h1>
      <a className="tb-btn ink" href="/blog">All articles</a>
    </main>
  );
}

export default function Blog({ slug }: { slug?: string }) {
  const post = slug ? postBySlug(slug) : undefined;
  const box = useRef<HTMLDivElement | null>(null);
  const [solid, setSolid] = useState(false);
  // The page scrolls inside its own box: with the focus on it Space, the arrows and Page Down work from the start.
  useEffect(() => { if (document.activeElement === document.body) box.current?.focus({ preventScroll: true }); }, []);
  return (
    <div className="tb" ref={box} tabIndex={-1} onScroll={e => setSolid(e.currentTarget.scrollTop > 24)}>
      <Head solid={solid || Boolean(slug && !post)} />
      {slug && !post ? <Missing /> : post ? <Article post={post} /> : <Index />}
      <Foot />
    </div>
  );
}
