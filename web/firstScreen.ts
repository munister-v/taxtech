import react from '@vitejs/plugin-react';
import {createServer, type Plugin} from 'vite';

/* The first screen of the landing comes inside index.html: the header, the title and the buttons in five languages
 * (printed by the landing's own component, so they cannot drift apart), the part of the stylesheet they need, and a
 * small script that shows them to a guest on "/" before the bundle arrives. React then draws the same thing over it.
 *
 * It also starts what the visitor needs next in parallel with the entry script instead of after it: the banking app for
 * someone signed in (a token in storage); for a guest the picture of the flight, then (once the page itself is up) its
 * code and city, all three at once. */

const LANGS = ['it', 'en', 'uk', 'de', 'ru'];   // the first one is the default, as in initialLandingLang()

/** The rules of `css` that can touch `html`: every class, id and tag of the selector is there. */
export function needed(css: string, html: string): string {
  const has = {'.': new Set<string>(), '#': new Set<string>(), t: new Set(['html', 'body', '*'])};
  for (const [, tag, attrs] of html.matchAll(/<([a-z][\w]*)([^>]*)>/gi)) {
    has.t.add(tag.toLowerCase());
    for (const c of (attrs.match(/\bclass="([^"]*)"/)?.[1] ?? '').split(/\s+/)) has['.'].add(c);
    const id = attrs.match(/\bid="([^"]*)"/)?.[1]; if (id) has['#'].add(id);
  }
  const fits = (sel: string) => {
    let s = sel.replace(/\[[^\]]*\]/g, ''); if (/:(hover|active)/.test(s)) return false;
    for (let was = ''; was !== s;) { was = s; s = s.replace(/::?[\w-]+\([^()]*\)|::?[\w-]+/g, ''); }
    return [...s.matchAll(/([.#]?)(-?[a-zA-Z_][\w-]*)/g)].every(([, k, n]) => k ? has[k as '.' | '#'].has(n) : has.t.has(n.toLowerCase()));
  };
  const split = (s: string) => { const out = ['']; let d = 0; for (const c of s) { if (c === '(') d++; if (c === ')') d--; if (c === ',' && !d) out.push(''); else out[out.length - 1] += c; } return out; };
  const frames: [string, string][] = [];
  const walk = (src: string): string => {
    let out = '', i = 0;
    const quote = (k: number) => { const q = src[k]; for (k++; src[k] !== q; k++) if (src[k] === '\\') k++; return k; };
    while (i < src.length) {
      let k = i; while (k < src.length && src[k] !== '{' && src[k] !== ';') k = src[k] === '"' || src[k] === "'" ? quote(k) + 1 : k + 1;
      if (k >= src.length) break;
      const head = src.slice(i, k).trim(); if (src[k] === ';') { i = k + 1; continue; }
      let d = 1, e = k + 1; while (d) { const c = src[e]; if (c === '"' || c === "'") e = quote(e); else if (c === '{') d++; else if (c === '}') d--; e++; }
      const body = src.slice(k + 1, e - 1); i = e;
      if (/^@(-webkit-)?keyframes/.test(head)) frames.push([head.split(/\s+/)[1], `${head}{${body}}`]);
      else if (/^@(media|supports|layer)/.test(head)) { const inner = walk(body); if (inner) out += `${head}{${inner}}`; }
      else if (!head.startsWith('@')) { const keep = split(head).filter(fits); if (keep.length) out += `${keep.join(',')}{${body}}`; }
    }
    return out;
  };
  const out = walk(css.replace(/\/\*[\s\S]*?\*\//g, ''));
  return out + frames.filter(([n]) => new RegExp(`[:\\s,]${n}\\b`).test(out)).map(f => f[1]).join('');
}

/** Prints <Landing first> in every language; the addresses of its files are still those of the source folder. */
async function print(root: string): Promise<Record<string, string>> {
  const vite = await createServer({root, configFile: false, logLevel: 'error', appType: 'custom', server: {middlewareMode: true, hmr: false, ws: false, watch: null}, optimizeDeps: {noDiscovery: true}, plugins: [react()]});
  try {
    const [{default: Landing}, {createElement}, {renderToStaticMarkup}] = await Promise.all([vite.ssrLoadModule('/src/landing/Landing.tsx'), import('react'), import('react-dom/server')]);
    return Object.fromEntries(LANGS.map(first => [first, renderToStaticMarkup(createElement(Landing, {first, onAuth: () => {}}))]));
  } finally { await vite.close(); }
}

/** In the page, right after #root. A button pressed before the bundle is there opens its form as soon as it is. */
const SHOW = `(function(){try{
var d=document,h=d.documentElement,r=d.getElementById('root'),q=new URLSearchParams(location.search).get('lang'),K=['army_bank_language','tt-landing-lang'],L=${JSON.stringify(LANGS)},l=[q,localStorage.getItem(K[0]),localStorage.getItem(K[1])].filter(function(x){return L.indexOf(x)>=0})[0]||L[0];
if(!h.classList.contains('land')||location.hash||localStorage.getItem('army_bank_token'))return;
var show=function(l){r.innerHTML='';r.appendChild(d.getElementById('first-'+l).content.cloneNode(true))},own=function(e){return e.target.closest('.ld.first')};
show(l);
r.addEventListener('click',function(e){var b=own(e)&&e.target.closest('.ld-btn');if(b){h.classList.remove('land');history.pushState(null,'',b.classList.contains('dark')?'/#login':'/#register')}});
r.addEventListener('change',function(e){if(own(e)&&e.target.matches('.ld-lang')){var v=e.target.value;K.forEach(function(k){localStorage.setItem(k,v)});show(v)}});
}catch(e){}})()`;

export function firstScreen(): Plugin {
  let root = process.cwd();
  return {
    name: 'first-screen',
    apply: 'build',
    configResolved(c) { root = c.root; },
    transformIndexHtml: {
      order: 'post',
      async handler(html, ctx) {
        const files = Object.values(ctx.bundle ?? {});
        const chunk = (re: RegExp) => files.find(c => c.type === 'chunk' && c.facadeModuleId && re.test(c.facadeModuleId))?.fileName;
        const named = (re: RegExp) => files.find(c => re.test(c.fileName))?.fileName;
        const app = chunk(/\/App\.tsx$/), scene = chunk(/\/flight\/scene\.ts$/), three = named(/\/three\.module-[^/]*\.js$/), city = named(/\/rome-[^/]*\.bin$/), wide = named(/\/first-(?!m-)[^/]*\.webp$/), tall = named(/\/first-m-[^/]*\.webp$/);
        const link = html.match(/[ \t]*<link rel="stylesheet"[^>]*href="\/(assets\/index-[^"]+\.css)"[^>]*>\n?/), sheet = files.find(c => c.fileName === link?.[1]);
        if (!app || !scene || !three || !city || !wide || !tall || !link || sheet?.type !== 'asset') throw new Error('first-screen: a file is missing ' + JSON.stringify({app, scene, three, city, wide, tall, css: link?.[1]}));

        const entry = html.match(/[ \t]*<script type="module"[^>]*src="\/(assets\/index-[^"]+\.js)"[^>]*><\/script>\n?/), parts = [...html.matchAll(/[ \t]*<link rel="modulepreload"[^>]*href="\/([^"]+)"[^>]*>\n?/g)];
        if (!entry) throw new Error('first-screen: no bundle in the page');
        const bundle = [entry[1], ...parts.map(x => x[1])];

        const pages = await print(root);
        for (const l of LANGS) {
          pages[l] = pages[l].replace(/<link [^>]*>/g, '').replace(/\/src\/([\w./-]+?)(\.\w+)(?=")/g, (all, name: string, ext: string) => {
            const f = files.find(c => c.type === 'asset' && c.originalFileNames.some(o => o.endsWith(`src/${name}${ext}`)));
            if (!f) throw new Error('first-screen: no built file for ' + all);
            return '/' + f.fileName;
          });
          if (!/<h1>[^<]+<\/h1>/.test(pages[l])) throw new Error('first-screen: no title in ' + l);
        }
        const css = needed(String(sheet.source), Object.values(pages).join(''));
        // where the first screen is not used (a link to a chapter, for one) the still of the city is on the screen before React is
        const still = `html.land #root:empty::before{content:"";position:fixed;inset:0;background:url(/${wide}) center/cover}@media (max-width:767px){html.land #root:empty::before{background-image:url(/${tall})}}`;
        // window.ttBundle(): what the bundle has to wait for. For a guest it is the picture: on a slow line they would share the
        // line and the picture would come twice as late, while the bundle ends at the same time either way.
        const ahead = `(function(){var d=document,h=d.documentElement,B=${JSON.stringify(bundle)},wait=0,call=0,add=function(r,u,a){var l=d.createElement('link');l.rel=r;l.href='/'+u;for(var k in a||{})l.setAttribute(k,a[k]);return d.head.appendChild(l)},pre=function(){B.forEach(function(u){add('modulepreload',u,{crossorigin:''})})},go=function(){if(!wait)return;wait=0;pre();call&&call()};window.ttBundle=function(f){wait?call=f:f()};try{if(!h.classList.contains('land')){pre();if(localStorage.getItem('army_bank_token'))add('modulepreload',${JSON.stringify(app)});return}wait=1;setTimeout(go,1500);var p=add('preload',matchMedia('(max-width: 767px)').matches?${JSON.stringify(tall)}:${JSON.stringify(wide)},{as:'image',fetchpriority:'high'});p.onload=p.onerror=go}catch(e){wait=1;go()}})()`;
        // runs once the stylesheet above it is there; after the bundle, the flight: its code and city, all three at once
        const start = `ttBundle(function(){var d=document,s=d.createElement('script');s.type='module';s.crossOrigin='';s.src='/${bundle[0]}';s.onload=function(){var n=navigator.connection||{},add=function(r,u,a){var l=d.createElement('link');l.rel=r;l.href='/'+u;for(var k in a||{})l.setAttribute(k,a[k]);d.head.appendChild(l)};if(!d.documentElement.classList.contains('land')||matchMedia('(prefers-reduced-motion: reduce)').matches||n.saveData||/(^|-)2g$/.test(n.effectiveType||''))return;add('modulepreload','${three}');add('modulepreload','${scene}');add('preload','${city}',{as:'fetch',crossorigin:''})};d.body.appendChild(s)})`;

        const put = (from: string, to: string) => { if (html.split(from).length !== 2) throw new Error('first-screen: not once in the page: ' + from); html = html.replace(from, () => to); };
        for (const x of [link, entry, ...parts]) put(x[0], '');
        // the picture is asked for before the bundle: `ahead` runs above every other file of the page
        put('<!-- the first screen: styles and picture (web/firstScreen.ts) -->', `<script>${ahead}</script>`);
        put('</head>', `    <style>${css}${still}</style>\n  </head>`);
        // the whole stylesheet holds back only what follows it, and the bundle runs after it
        put('<div id="root"></div>', `<div id="root"></div>\n${LANGS.map(l => `<template id="first-${l}">${pages[l]}</template>`).join('\n')}\n<script>${SHOW}</script>\n${link[0].trim()}\n<script>${start}</script>`);
        return html;
      },
    },
  };
}
