// Regenerates every icon/favicon/share image from docs/brand/*.svg and og.html
// using headless Chrome (set CHROME to the executable if it is not in the
// default Windows location).   node tool/brand/render.mjs
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const chrome = process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const tmp = path.join(root, 'build', 'brand-tmp');
mkdirSync(tmp, { recursive: true });

function shot(html, out, w, h, transparent = false) {
  const page = path.join(tmp, `p-${Math.random().toString(36).slice(2)}.html`);
  writeFileSync(page, html);
  mkdirSync(path.dirname(out), { recursive: true });
  execFileSync(chrome, [
    '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
    `--window-size=${w},${h}`, transparent ? '--default-background-color=00000000' : '--default-background-color=ffffffff',
    `--screenshot=${out}`, pathToFileURL(page).href,
  ], { stdio: 'ignore' });
}
const svg = (name) => readFileSync(path.join(root, 'docs/brand', name), 'utf8');
const wrap = (inner, size) =>
  `<!doctype html><style>html,body{margin:0;background:transparent}svg{display:block;width:${size}px;height:${size}px}</style>${inner}`;

const any = svg('icon.svg'), mask = svg('icon-maskable.svg');
const web = path.join(root, 'web');
for (const s of [192, 512]) {
  shot(wrap(any, s), path.join(web, `icons/Icon-${s}.png`), s, s, true);
  shot(wrap(mask, s), path.join(web, `icons/Icon-maskable-${s}.png`), s, s);
}
shot(wrap(any, 64), path.join(web, 'favicon.png'), 64, 64, true);
shot(wrap(mask, 180), path.join(web, 'icons/apple-touch-icon.png'), 180, 180);
writeFileSync(path.join(web, 'icon.svg'), any);

// Android legacy launcher icons
const res = path.join(root, 'android/app/src/main/res');
for (const [dir, s] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
  shot(wrap(any, s), path.join(res, `mipmap-${dir}/ic_launcher.png`), s, s, true);
}

// Android splash glyph: white bolt on transparent (288px = 96dp @ xxhdpi)
const bolt = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M11 21h-1l1-7H7.5c-.58 0-.57-.32-.38-.66.19-.34.05-.08.07-.12C8.48 10.94 10.42 7.54 13 3h1l-1 7h3.5c.49 0 .56.33.47.51l-.07.15C12.96 17.55 11 21 11 21z"/></svg>';
shot(wrap(bolt, 288), path.join(res, 'drawable-xxhdpi/splash_icon.png'), 288, 288, true);

// Share preview (Open Graph / Twitter), 1200x630
shot(readFileSync(path.join(root, 'docs/brand/og.html'), 'utf8').replaceAll('../screenshots/', pathToFileURL(path.join(root, 'docs/screenshots')).href + '/'),
  path.join(web, 'og-image.png'), 1200, 630);
console.log('brand assets written');
