import { Fragment, useEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import markSvg from '../assets/mark.svg?raw';
import { Flap } from '../landing/Board';
import Lupo from '../landing/Lupo';
import pantheon from '../landing/photo/pantheon.webp';
import receipt from './img/app-receipt.webp';

// Figures for the engineering article: every number below was counted from the server code and tests.
// They are built from the landing's own things: the slot with a paper, the station board, the coins, the Pantheon.

const LIME = '#c9da4f', INK = '#f4f5ee', DARK = '#12160c', PANEL = '#171c1b', LINE = 'rgba(236,240,226,.24)', MUT = '#9da398', RED = '#e58a6a', AMB = '#e0ab55';
const SANS = '"Fira Sans", "Segoe UI", sans-serif', MONO = 'Cousine, ui-monospace, monospace';
const css = (v: Record<string, string | number>) => v as CSSProperties;

/** A figure over the whole width; `on` appears once it is on the screen and starts what moves in it. `bleed` runs it to the edges. */
function Fig({ children, cap, kind, bleed = false, onSeen }: { children: ReactNode; cap?: string; kind: string; bleed?: boolean; onSeen?: () => void }) {
  const box = useRef<HTMLElement | null>(null), [on, setOn] = useState(false), seen = useRef(onSeen);
  useEffect(() => {
    const el = box.current; if (!el) return;
    const io = new IntersectionObserver(es => { if (es.some(e => e.isIntersecting)) { setOn(true); seen.current?.(); io.disconnect(); } }, { threshold: .18 });
    io.observe(el); return () => io.disconnect();
  }, []);
  return <figure ref={box} className={`tb-fig v-${kind}${bleed ? ' bleed' : ''}${on ? ' on' : ''}`}>{children}{cap && <figcaption>{cap}</figcaption>}</figure>;
}

const STATS: [string, string][] = [['≈170', 'endpoints'], ['15', 'route modules'], ['20', 'services'], ['25', 'tables'], ['28', 'fraud rules'], ['226', 'tests']];
export function Stats() {
  return <Fig kind="stats"><dl>{STATS.map(([n, l]) => <div key={l}><dt>{l}</dt><dd>{n}</dd></div>)}</dl></Fig>;
}

// what the system holds, on the station board of the landing: production counts of 13 Nov 2026
const LIVE: [string, string][] = [['Registered users', '11'], ['Account transactions', '64'], ['Simulated city payments', '212 634']];
export function Live() {
  const [seen, setSeen] = useState(false);
  return (
    <Fig kind="live" cap="Production database, 13 November 2026. The city payments are made by simulated residents." onSeen={() => setSeen(true)}>
      <ul>
        {LIVE.map(([l, n], r) => (
          <li key={l}><span>{l}</span><b className="tb-sr">{n}</b>
            <span className="fl-word" aria-hidden="true">{n.padStart(7, ' ').split('').map((c, i) => <Flap key={i} ch={seen ? c : ' '} wait={r * 120 + i * 40} thin={i === 3} />)}</span>
          </li>
        ))}
      </ul>
    </Fig>
  );
}

// six doors into one room
const DOORS = ['Card top-up', 'Card number', 'Account transfer', 'POS sale', 'City QR', 'Hosted checkout'];
const LEAVES = ['1 balance move', '2 ledger lines', '1 chain link', '1 audit line'];
const Wire = ({ d, i }: { d: string; i: number }) => <g><path d={d} fill="none" stroke={LIME} strokeOpacity=".38" strokeWidth="1.6" /><path className="pulse" pathLength="100" d={d} fill="none" stroke={LIME} strokeWidth="3" strokeLinecap="round" style={{ animationDelay: `${i * .43}s` }} /></g>;
function Plate({ x, y, w, h, t, size = 19 }: { x: number; y: number; w: number; h: number; t: string; size?: number }) {
  return <g><rect x={x + .75} y={y + .75} width={w - 1.5} height={h - 1.5} rx="13" fill={PANEL} stroke={LINE} /><text x={x + size} y={y + h / 2 + size * .34} fontFamily={SANS} fontSize={size} fontWeight="500" fill={INK}>{t}</text></g>;
}
export function Doors() {
  return (
    <Fig kind="doors" cap="Six ways in, one way through">
      <svg className="wide" viewBox="0 0 1160 470" role="img" aria-label="Six entry points lead to one method, PaymentCore.transfer()">
        {DOORS.map((d, i) => <Wire key={d} i={i} d={`M250 ${40 + i * 78} C 380 ${40 + i * 78}, 380 235, 500 235`} />)}
        {LEAVES.map((d, i) => <Wire key={d} i={i + 1.6} d={`M770 235 C 840 235, 840 ${130 + i * 70}, 910 ${130 + i * 70}`} />)}
        {DOORS.map((d, i) => <Plate key={d} x={0} y={13 + i * 78} w={250} h={54} t={d} />)}
        <rect x="500" y="137" width="270" height="196" rx="26" fill={LIME} />
        <text x="635" y="232" textAnchor="middle" fontFamily={SANS} fontSize="33" fontWeight="600" letterSpacing="-.8" fill={DARK}>PaymentCore</text>
        <text x="635" y="266" textAnchor="middle" fontFamily={MONO} fontSize="19" fill="#3d4715">transfer()</text>
        {LEAVES.map((d, i) => <Plate key={d} x={910} y={103 + i * 70} w={250} h={54} t={d} />)}
      </svg>
      <svg className="tall" viewBox="0 0 340 452" role="img" aria-label="Six entry points lead to one method, PaymentCore.transfer()">
        {DOORS.map((d, i) => <Wire key={d} i={i} d={`M158 ${20 + i * 48} C 192 ${20 + i * 48}, 178 140, 204 140`} />)}
        <Wire i={1.6} d="M272 206 V 262" />
        {DOORS.map((d, i) => <Plate key={d} x={0} y={i * 48} w={158} h={40} t={d} size={15.5} />)}
        <rect x="204" y="74" width="136" height="132" rx="20" fill={LIME} />
        <text x="272" y="140" textAnchor="middle" fontFamily={SANS} fontSize="19.5" fontWeight="600" letterSpacing="-.4" fill={DARK}>PaymentCore</text>
        <text x="272" y="163" textAnchor="middle" fontFamily={MONO} fontSize="14.5" fill="#3d4715">transfer()</text>
        {LEAVES.map((d, i) => <Plate key={d} x={182} y={262 + i * 48} w={158} h={40} t={d} size={15.5} />)}
      </svg>
    </Fig>
  );
}

const LAYERS: [string, string][] = [['route', 'auth, CSRF, rate limit, validation, idempotency key'], ['service', 'rules, limits, 3-D Secure, fraud decision'], ['core', 'PaymentCore.transfer(): the only code that moves money'], ['repository', 'SQL, parameterised, one place per table']];
export function Layers() {
  return <Fig kind="layers"><ol>{LAYERS.map(([n, d]) => <li key={n}><b>{n}</b><span>{d}</span></li>)}</ol></Fig>;
}

// the modules by size, the way the app shows spending: tiles cut from one sheet (squarified treemap)
const MODS: [string, number, string][] = [['marketplace', 3260, 'catalogue, orders, sizes'], ['account', 601, 'balances, transfers, history'], ['feature', 569, 'budgets, goals, templates'], ['pos', 544, 'sale, hold, refund, dispute'], ['fx', 427, 'wallets, exchange'], ['taxpay', 412, 'hosted checkout'], ['city', 398, 'Roma Live, QR, shops'], ['auth', 352, 'sign-in, sessions'], ['passkey', 240, 'WebAuthn'], ['credit', 197, ''], ['card', 180, ''], ['research', 129, ''], ['deposit', 97, ''], ['three_ds', 78, ''], ['document', 65, '']];
const TILE_W = 1160, TILE_H = 540;
function cut(vals: number[]) {
  const k = TILE_W * TILE_H / vals.reduce((a, v) => a + v, 0), out: { x: number; y: number; w: number; h: number }[] = [];
  let x = 0, y = 0, w = TILE_W, h = TILE_H, i = 0;
  while (i < vals.length) {
    const side = Math.min(w, h), row: number[] = [];
    const worst = (r: number[]) => { const s = r.reduce((a, v) => a + v, 0); return Math.max(side * side * Math.max(...r) / (s * s), s * s / (side * side * Math.min(...r))); };
    while (i < vals.length) { const v = vals[i] * k; if (row.length && worst([...row, v]) > worst(row)) break; row.push(v); i++; }
    const depth = row.reduce((a, v) => a + v, 0) / side; let at = 0;
    row.forEach(v => { const l = v / depth; out.push(w >= h ? { x, y: y + at, w: depth, h: l } : { x: x + at, y, w: l, h: depth }); at += l; });
    if (w >= h) { x += depth; w -= depth; } else { y += depth; h -= depth; }
  }
  return out;
}
const CUTS = cut(MODS.map(m => m[1]));
const pc = (v: number, all: number) => `${v / all * 100}%`;
export function Modules() {
  return (
    <Fig kind="modules" cap="Fifteen route modules by lines of code. The rules live in twenty services, the largest being the fraud engine (1,364 lines) and statements (1,343).">
      <ul>{MODS.map(([n, v, d], i) => { const c = CUTS[i]; return (
        <li key={n} className={`c${i % 5}${c.w * c.h < 14000 ? ' small' : ''}${i ? '' : ' big'}`} style={css({ '--l': pc(c.x, TILE_W), '--t': pc(c.y, TILE_H), '--w': pc(c.w, TILE_W), '--h': pc(c.h, TILE_H), '--v': v / 3260 })}><div><b>{n}</b>{d && <span>{d}</span>}<i>{v.toLocaleString('en-GB')}</i></div></li>
      ); })}</ul>
    </Fig>
  );
}

const TABLES: [string, string[]][] = [
  ['Identity', ['users', 'sessions', 'passkeys', 'audit_logs']],
  ['Money', ['accounts', 'transactions', 'payment_orders', 'payment_order_events', 'account_holds', 'payouts']],
  ['Proof', ['journal_entries', 'integrity_hashes', 'api_idempotency']],
  ['Risk', ['risk_events', 'fraud_velocity_cache']],
  ['Product', ['cards', 'payment_templates', 'recurring_transactions', 'budget_limits', 'savings_goals', 'debts', 'family_contacts', 'donations', 'notifications', 'research_labels']],
];
export function Schema() {
  return (
    <Fig kind="schema" cap="The 25 tables by job. What moves money is separate from what describes it.">
      <div>{TABLES.map(([g, ts]) => <div key={g}><h3>{g}<small>{ts.length}</small></h3><ul>{ts.map(t => <li key={t}>{t.split('_').map((w, i) => <Fragment key={i}>{i > 0 && <>_<wbr /></>}{w}</Fragment>)}</li>)}</ul></div>)}</div>
    </Fig>
  );
}

function Node({ x, y, w, t, c, full = false, h = 66, size = 22 }: { x: number; y: number; w: number; t: string; c: string; full?: boolean; h?: number; size?: number }) {
  return <g><rect x={x + 1} y={y + 1} width={w - 2} height={h - 2} rx={h / 2 - 1} fill={full ? c : PANEL} stroke={c} strokeWidth="1.8" /><text x={x + w / 2} y={y + h / 2 + size * .34} textAnchor="middle" fontFamily={SANS} fontSize={size} fontWeight="500" fill={full ? DARK : INK}>{t}</text></g>;
}
const Note = ({ x, y, t, size = 17, end = false }: { x: number; y: number; t: string; size?: number; end?: boolean }) => <text x={x} y={y} textAnchor={end ? 'end' : 'start'} fontFamily={SANS} fontSize={size} fill={MUT}>{t}</text>;
export function States() {
  return (
    <Fig kind="states" cap="A payment order is a state machine. A blocked order never touched a balance.">
      <svg className="wide" viewBox="0 0 1160 350" role="img" aria-label="Pending leads to processing or blocked, processing leads to completed or failed">
        <Wire i={0} d="M220 175 H 400" /><Wire i={1.6} d="M640 175 C 770 175, 760 41, 900 41" /><Wire i={3.4} d="M640 175 H 900" /><Wire i={2.4} d="M110 208 C 110 330, 300 309, 900 309" />
        <Node x={0} y={142} w={220} t="pending" c={LINE} /><Node x={400} y={142} w={240} t="processing" c={LINE} />
        <Node x={900} y={8} w={260} t="completed" c={LIME} full /><Node x={900} y={142} w={260} t="failed" c={AMB} /><Node x={900} y={276} w={260} t="blocked" c={RED} />
        <Note x={876} y={28} t="funds moved" end /><Note x={876} y={162} t="rolled back" end /><Note x={876} y={296} t="critical fraud score" end />
      </svg>
      <svg className="tall" viewBox="0 0 340 330" role="img" aria-label="Pending leads to processing or blocked, processing leads to completed or failed">
        <Wire i={0} d="M66 50 V 190" /><Wire i={1.6} d="M132 215 C 170 215, 160 139, 200 139" /><Wire i={3.4} d="M132 215 C 170 215, 160 249, 200 249" /><Wire i={2.4} d="M132 25 H 200" />
        <Node x={0} y={0} w={132} h={50} size={17} t="pending" c={LINE} /><Node x={0} y={190} w={132} h={50} size={17} t="processing" c={LINE} />
        <Node x={200} y={0} w={140} h={50} size={17} t="blocked" c={RED} /><Node x={200} y={114} w={140} h={50} size={17} t="completed" c={LIME} full /><Node x={200} y={224} w={140} h={50} size={17} t="failed" c={AMB} />
        <Note x={204} y={72} t="critical fraud score" size={14} /><Note x={204} y={186} t="funds moved" size={14} /><Note x={204} y={296} t="rolled back" size={14} />
      </svg>
    </Fig>
  );
}

// the eleven checkpoints, printed the way the landing prints a payslip
const STEPS: [string, string, string][] = [
  ['Transport and headers', 'free', 'a body size limit, an origin allowlist, a request identifier that follows the call through the logs'],
  ['Authentication', 'free', 'a bearer token, or an HttpOnly cookie for browsers'],
  ['CSRF', 'free', 'for cookie sessions, a double-submit token compared in constant time'],
  ['Rate limit', 'memory', 'a per-user bucket for money endpoints, a per-address one for anonymous calls'],
  ['Validation', 'free', 'types, lengths and a ceiling on the amount before any business code sees the body'],
  ['Idempotency', '1 write', 'the request is fingerprinted and the key is reserved atomically'],
  ['Ownership', '1–2 reads', 'the account and the card belong to the caller, and a budget limit that is crossed raises a notification'],
  ['3-D Secure', '1 read', 'above a threshold the payment needs a one-time challenge first'],
  ['Fraud assessment', 'many reads', '28 rules score the transfer before any balance changes'],
  ['Atomic movement', '1 transaction', 'the debit, the credit and the balance check in one'],
  ['Afterwards', 'after commit', 'double-entry lines, a hash-chain link, a notification and an audit record'],
];
export function Pipeline() {
  return (
    <Fig kind="print" bleed>
      <div className="say"><strong>Cheap checks first</strong><p>An unauthenticated caller costs the server almost nothing.</p></div>
      <div className="slot">
        <i className="mouth" aria-hidden="true" />
        <div className="clip"><div className="paper">
          <div className="top"><i aria-hidden="true" dangerouslySetInnerHTML={{ __html: markSvg }} /><span>TaxTech</span><small>one payment</small></div>
          <ol>{STEPS.map(([n, c, d], i) => <li key={n}><i>{String(i + 1).padStart(2, '0')}</i><b>{n}</b><em>{c}</em><p>{d}</p></li>)}</ol>
          <div className="sum"><span>Money moves</span><b>once</b></div>
        </div></div>
      </div>
    </Fig>
  );
}

export function Sql() {
  return (
    <Fig kind="sql" cap="Zero rows updated means insufficient funds, and nothing happened.">
      <pre tabIndex={0}><code><b>UPDATE</b> accounts{'\n'}   <b>SET</b> balance = balance - :amount{'\n'} <b>WHERE</b> id = :from{'\n'}   <mark>AND balance &gt;= :amount</mark></code></pre>
    </Fig>
  );
}

export function Race() {
  return (
    <Fig kind="race" cap="Two payments of 80 against a balance of 100, in the same millisecond">
      <div>
        <section className="won"><h3>Payment A</h3><p className="n"><span>100</span><i aria-hidden="true">→</i><b>20</b></p><p>1 row updated</p></section>
        <section className="lost"><h3>Payment B</h3><p className="n"><b>0</b></p><p>rows updated, insufficient funds</p></section>
      </div>
    </Fig>
  );
}

const L1 = ['Structuring', 'Round amounts', 'Description anomaly', 'Balance depletion', 'Threshold masking'];
const L2 = ['Velocity', 'Account age', 'High amount', 'Adaptive quartile (IQR)', 'Inactivity burst', 'Time anomaly', 'Pass-through', 'Historical fraud', 'Rapid succession', 'Night batch', 'Card top-up abuse', 'Journal inconsistency'];
const L3 = ['Frequency escalation', 'Duplicate transfer', 'Split transaction', 'Amount progression', 'New recipient', 'New recipient, large', 'Counterparty concentration', 'Transfer graph', 'Behavioural entropy', 'Money mule', 'Recipient risk propagation'];
export function Rules() {
  const col = (t: string, sub: string, rs: string[]) => <div><h3><b>{rs.length}</b>{t}<small>{sub}</small></h3><ul>{rs.map(r => <li key={r}>{r}</li>)}</ul></div>;
  return (
    <Fig kind="rules" cap="All 28 rules by what they cost, the cheap ones on the left">
      <div>{col('The request', 'no database', L1)}{col('The sender', '1–2 queries', L2)}{col('The pair', 'graph and entropy, heavy', L3)}</div>
    </Fig>
  );
}

const SIGNALS = [35, 30, 25];
export function Noisy() {
  let rest = 1; const parts = SIGNALS.map(p => { const add = rest * p; rest *= 1 - p / 100; return add; });
  const score = Math.round((1 - rest) * 100);
  return (
    <Fig kind="noisy" cap="Three weak signals of 35%, 30% and 25% make a high-risk transfer, though no rule alone was sure.">
      <div className="head"><code>score = 1 − ∏ (1 − pᵢ)</code><p><b>{score}</b><span>high</span></p></div>
      <div className="bar">{parts.map((v, i) => <i key={i} style={css({ '--w': `${v}%`, '--d': `${i * .45}s` })}><b>{i ? '+' : ''}{Math.round(v)}</b></i>)}</div>
      <ol>{[['low', '0–25'], ['medium', '26–50'], ['high', '51–75'], ['critical', '76+']].map(([n, r]) => <li key={n} className={n === 'high' ? 'at' : ''}><b>{n}</b><span>{r}</span></li>)}</ol>
    </Fig>
  );
}

const TALK: ['to' | 'at' | 'back', string, string][] = [
  ['to', 'POST /login', ''],
  ['back', 'Set-Cookie', '__Host-kp_session: HttpOnly, Secure, Path=/ · kp_csrf: readable'],
  ['to', 'POST /transfer', 'Cookie + X-CSRF-Token: <kp_csrf>'],
  ['at', 'hmac.compare_digest', 'cookie token against header token, in constant time'],
  ['back', '403 or go on', 'a forged request cannot copy the header'],
];
export function Sessions() {
  return (
    <Fig kind="talk">
      <div className="who" aria-hidden="true"><b>Browser</b><b>Server</b></div>
      <ol>{TALK.map(([w, t, d]) => <li key={t} className={w}><b><span className="tb-sr">{w === 'to' ? 'Browser to server: ' : w === 'back' ? 'Server to browser: ' : 'Server: '}</span>{t}</b>{d && <span>{d}</span>}</li>)}</ol>
    </Fig>
  );
}

/** What the server keeps of a password, a code and a passkey. Lupo does not look. */
export function Vault() {
  const [seen, setSeen] = useState(false);
  return (
    <Fig kind="vault" bleed onSeen={() => window.setTimeout(() => setSeen(true), 500)}>
      <img className="photo" src={pantheon} alt="" width="1800" height="1193" loading="lazy" decoding="async" />
      <dl>
        <div><dt>Password</dt><dd>bcrypt at cost 12</dd></div>
        <div><dt>Reset code</dt><dd>a SHA-256, five attempts</dd></div>
        <div><dt>Passkey</dt><dd>a public key and a counter</dd></div>
      </dl>
      <div className="stage" aria-hidden="true">
        <Lupo pose="bust" dusk hide={seen} />
        <div className="card"><b>Reset code</b><p>{['4', '8', '1', '', '', ''].map((d, i) => <i key={i}>{d}</i>)}</p></div>
      </div>
    </Fig>
  );
}

const LIFE: [string, string][] = [['Hold', 'reserves the funds'], ['Capture', 'settles them, with a tip of up to 20%'], ['Void', 'releases a hold that was never captured'], ['Refund', 'in full or in part'], ['Dispute', 'credits the customer at once, then resolves']];
export function Terminal() {
  return (
    <Fig kind="terminal" bleed>
      <dl>{LIFE.map(([n, d]) => <div key={n}><dt>{n}</dt><dd>{d}</dd></div>)}</dl>
      <div className="phone"><img src={receipt} alt="A paid receipt in the app, held by Lupo" width="660" height="1431" loading="lazy" decoding="async" /></div>
    </Fig>
  );
}

export function Ledger() {
  return (
    <Fig kind="ledger" cap="Every transfer writes two lines, and at the end of the day the two columns must be equal.">
      <table><thead><tr><th>Account</th><th>Debit</th><th>Credit</th></tr></thead>
        <tbody><tr><td>Sender</td><td>120.00</td><td /></tr><tr><td>Recipient</td><td /><td>120.00</td></tr></tbody>
        <tfoot><tr><td>Total</td><td>120.00</td><td>120.00</td></tr></tfoot></table>
    </Fig>
  );
}

export function Chain() {
  const hs = ['9f3a…c1', 'b27e…04', '51dd…9a', 'e8c0…7b'];
  return (
    <Fig kind="chain" cap="Each link hashes the transaction and the hash before it. Edit one row and every later link stops matching.">
      <ol>
        {hs.map((h, i) => (
          <li key={h} className={i === 1 ? 'bad' : i > 1 ? 'after' : ''}>
            <small>tx {1040 + i}</small><code>{h}</code><span>{i === 0 ? 'genesis' : `after ${hs[i - 1]}`}</span>
            {i > 0 && <em>{i === 1 ? 'amount edited' : 'no longer matches'}</em>}
          </li>
        ))}
      </ol>
    </Fig>
  );
}

const LOAD: [string, string][] = [['670', 'accounts'], ['35', 'requests a second'], ['447 ms', 'median'], ['0', 'server errors'], ['0', 'negative balances']];
export function Load() {
  return (
    <Fig kind="load" cap="A throw-away copy of the database, two gunicorn workers on a laptop, 16 clients at once">
      <div className="split"><p style={css({ '--v': 1553 })}><b>1,553</b><span>went through</span></p><p style={css({ '--v': 1447 })}><b>1,447</b><span>stopped by the fraud rules</span></p></div>
      <dl>{LOAD.map(([n, l]) => <div key={l}><dt>{l}</dt><dd>{n}</dd></div>)}</dl>
    </Fig>
  );
}

// one coin is one test
const TESTS: [string, number][] = [['POS terminal', 38], ['Features', 35], ['City', 23], ['Account transfers', 22], ['Research', 19], ['Validators', 11], ['Apple sign\u2060-\u2060in', 9], ['Auth', 8], ['i18n', 8], ['Cards', 7], ['API hardening', 6], ['Access control', 5], ['FX', 5], ['Market­place', 5]];
export function Tests() {
  return (
    <Fig kind="tests" cap="One coin is one test. The other 25 tests, in 8 smaller files, are not drawn.">
      <ul>{TESTS.map(([n, v], i) => <li key={n} style={css({ '--n': v, '--d': `${i * .05}s` })}><b>{v}</b><i aria-hidden="true" /><span>{n}</span></li>)}</ul>
    </Fig>
  );
}

export const VIZ: Record<string, () => ReactNode> = { stats: Stats, live: Live, doors: Doors, layers: Layers, modules: Modules, schema: Schema, states: States, pipeline: Pipeline, sql: Sql, race: Race, rules: Rules, noisy: Noisy, sessions: Sessions, vault: Vault, terminal: Terminal, ledger: Ledger, chain: Chain, load: Load, tests: Tests };
/** These stand in the column with the text, the rest take the whole width. */
export const INLINE = new Set(['layers', 'sessions', 'ledger']);
