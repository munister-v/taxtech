import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import path from 'path';
import {defineConfig, type Plugin} from 'vite';

// Starts what the visitor needs in parallel with the entry script instead of after it: the banking app for someone
// signed in (a token in storage); for a guest on the landing, the first picture of the flight, then (once the page itself is
// up, so the title does not wait for them) its code and city, all three at once.
function preloadByVisitor(): Plugin {
  return {
    name: 'preload-by-visitor',
    apply: 'build',
    transformIndexHtml: {
      order: 'post',
      handler(html, ctx) {
        const files = Object.values(ctx.bundle || {});
        const chunk = (re: RegExp) => files.find(c => c.type === 'chunk' && c.facadeModuleId && re.test(c.facadeModuleId))?.fileName;
        const named = (re: RegExp) => files.find(c => re.test(c.fileName))?.fileName;
        const app = chunk(/\/App\.tsx$/), scene = chunk(/\/flight\/scene\.ts$/), three = named(/\/three\.module-[^/]*\.js$/), city = named(/\/rome-[^/]*\.bin$/), wide = named(/\/first-(?!m-)[^/]*\.webp$/), tall = named(/\/first-m-[^/]*\.webp$/);
        if (!app || !scene || !three || !city || !wide || !tall) { ctx.bundle && console.warn('preload-by-visitor: a file is missing', { app, scene, three, city, wide, tall }); return html; }
        const js = `(function(){try{var d=document,h=d.documentElement,add=function(r,u,a){var l=d.createElement('link');l.rel=r;l.href='/'+u;for(var k in a||{})l.setAttribute(k,a[k]);d.head.appendChild(l)};if(!h.classList.contains('land')){if(localStorage.getItem('army_bank_token'))add('modulepreload',${JSON.stringify(app)});return}var m=matchMedia('(max-width: 767px)').matches,n=navigator.connection||{};add('preload',m?${JSON.stringify(tall)}:${JSON.stringify(wide)},{as:'image',fetchpriority:'high'});if(matchMedia('(prefers-reduced-motion: reduce)').matches||n.saveData||/(^|-)2g$/.test(n.effectiveType||''))return;d.addEventListener('DOMContentLoaded',function(){add('modulepreload',${JSON.stringify(three)});add('modulepreload',${JSON.stringify(scene)});add('preload',${JSON.stringify(city)},{as:'fetch',crossorigin:''})})}catch(e){}})()`;
        // the still of the city is on the screen before React is
        const css = `html.land #root:empty::before{content:"";position:fixed;inset:0;background:url(/${wide}) center/cover}@media (max-width:767px){html.land #root:empty::before{background-image:url(/${tall})}}`;
        return html.replace('</head>', `    <style>${css}</style>\n    <script>${js}</script>\n  </head>`);
      },
    },
  };
}

// Мобільний застосунок навчального банку. Збірка лягає поруч із сервером: Flask віддає її з кореня домену.
export default defineConfig({
  plugins: [react(), tailwindcss(), preloadByVisitor()],
  resolve: {
    alias: {
      '@': path.resolve(__dirname, '.'),
    },
  },
  build: {
    outDir: '../server/frontend',
    emptyOutDir: true,
  },
  base: '/',
  server: {
    // API_PROXY=https://bank.munister.com.ua previews the landing with the live shop feed.
    proxy: {'/api': {target: process.env.API_PROXY || 'http://127.0.0.1:5050', changeOrigin: true}},
  },
});
