#!/usr/bin/env node
/**
 * render_overlays.mjs
 *
 * Renders the 65s vertical explainer's text-overlay PNGs (transparent,
 * 1080x1920) using Playwright + a local Chromium build. Self-contained:
 * fonts are loaded via @font-face from local TTF files, no network calls.
 *
 * Usage:
 *   node render_overlays.mjs [--fonts-dir DIR] [--out-dir DIR] [--chromium PATH] [--only ov01,ov08]
 *
 * Env fallbacks (used when the matching flag is omitted):
 *   FONTS_DIR       default: <script dir>/fonts
 *   OUT_DIR         default: <script dir>/overlays
 *   CHROMIUM_PATH   default: auto-detect under PLAYWRIGHT_BROWSERS_PATH or /opt/pw-browsers
 *
 * Requires the `playwright` package to be resolvable (set NODE_PATH to its
 * global install location if it is not a local project dependency), e.g.:
 *   NODE_PATH=/opt/node22/lib/node_modules node render_overlays.mjs
 */

import { fileURLToPath } from 'node:url';
import path from 'node:path';
import fs from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));

// ---------- arg / env parsing ----------
function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--fonts-dir') out.fontsDir = argv[++i];
    else if (a === '--out-dir') out.outDir = argv[++i];
    else if (a === '--chromium') out.chromium = argv[++i];
    else if (a === '--only') out.only = argv[++i].split(',').map((s) => s.trim()).filter(Boolean);
  }
  return out;
}
const args = parseArgs(process.argv.slice(2));

const FONTS_DIR = path.resolve(args.fontsDir || process.env.FONTS_DIR || path.join(__dirname, 'fonts'));
const OUT_DIR = path.resolve(args.outDir || process.env.OUT_DIR || path.join(__dirname, 'overlays'));

function findChromium() {
  if (args.chromium) return args.chromium;
  if (process.env.CHROMIUM_PATH) return process.env.CHROMIUM_PATH;
  const base = process.env.PLAYWRIGHT_BROWSERS_PATH || '/opt/pw-browsers';
  if (fs.existsSync(base)) {
    const entries = fs.readdirSync(base).filter((d) => d.startsWith('chromium') && !d.includes('headless'));
    for (const e of entries) {
      const p = path.join(base, e, 'chrome-linux', 'chrome');
      if (fs.existsSync(p)) return p;
    }
  }
  return undefined; // let Playwright fall back to its own resolution
}
const CHROMIUM_PATH = findChromium();

fs.mkdirSync(OUT_DIR, { recursive: true });

// ---------- font loading (base64 data URIs so @font-face is 100% self-contained) ----------
function fontDataUri(file) {
  const p = path.join(FONTS_DIR, file);
  const buf = fs.readFileSync(p);
  return `data:font/ttf;base64,${buf.toString('base64')}`;
}

const CINZEL = fontDataUri('Cinzel-Variable.ttf');
const SOURCE_SANS = fontDataUri('SourceSans3-Variable.ttf');
const NOTO_NASKH = fontDataUri('NotoNaskhArabic-Variable.ttf');

// Cinzel / Source Sans 3 / Noto Naskh Arabic ship from google/fonts as single
// *variable* TTFs (wght axis). We reference the same file twice per family
// with different font-weight declarations so CSS "font-weight: 400/700" (or
// 600) resolves to distinct instances of the variable font — Chromium's
// variable-font engine interpolates correctly from one file.
const FONT_FACES = `
@font-face {
  font-family: 'Cinzel';
  src: url('${CINZEL}') format('truetype-variations'), url('${CINZEL}') format('truetype');
  font-weight: 400 900;
  font-style: normal;
}
@font-face {
  font-family: 'Source Sans 3';
  src: url('${SOURCE_SANS}') format('truetype-variations'), url('${SOURCE_SANS}') format('truetype');
  font-weight: 200 900;
  font-style: normal;
}
@font-face {
  font-family: 'Noto Naskh Arabic';
  src: url('${NOTO_NASKH}') format('truetype-variations'), url('${NOTO_NASKH}') format('truetype');
  font-weight: 400 700;
  font-style: normal;
}
`;

// ---------- brand tokens ----------
const COLORS = {
  white: '#ffffff',
  silver: '#d0d0d0',
  blue: '#4f5bb4',
};
const TEXT_SHADOW = '0 2px 12px rgba(0,0,0,.55)';

const BASE_CSS = `
  * { margin: 0; padding: 0; box-sizing: border-box; }
  html, body {
    width: 1080px;
    height: 1920px;
    background: transparent;
    overflow: hidden;
  }
  body {
    font-family: 'Source Sans 3', sans-serif;
    color: ${COLORS.white};
  }
  .stage {
    position: relative;
    width: 1080px;
    height: 1920px;
  }
  .block {
    position: absolute;
    left: 0;
    width: 1080px;
    text-align: center;
  }
  .cinzel {
    font-family: 'Cinzel', serif;
    font-weight: 700;
    text-transform: uppercase;
  }
  .label {
    font-family: 'Source Sans 3', sans-serif;
    font-weight: 600;
    text-transform: uppercase;
    letter-spacing: 0.2em;
  }
  .rule {
    height: 3px;
    background: ${COLORS.blue};
    margin: 18px auto 0;
  }
  .shadow { text-shadow: ${TEXT_SHADOW}; }
  .rtl { direction: rtl; unicode-bidi: isolate; }
`;

function wrap(bodyHtml, extraCss = '') {
  return `<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
${FONT_FACES}
${BASE_CSS}
${extraCss}
</style>
</head>
<body>
${bodyHtml}
</body>
</html>`;
}

// ---------- overlay definitions ----------
// Safe zone: text kept below y=220 and above y=1580 (per brand rules).
// Default placement: lower-third block centered around y ~= 1380-1550.

const overlays = {};

overlays.ov01 = wrap(`
<div class="stage">
  <div class="block shadow" style="top: 1370px;">
    <div class="label" style="font-size:44px; color:${COLORS.white};">BUILD YOUR OWN AI ASSISTANT</div>
    <div class="rule" style="width:220px;"></div>
    <div class="rtl" dir="rtl" lang="ar" style="margin-top:34px; font-family:'Noto Naskh Arabic', serif; font-size:40px; color:${COLORS.silver}; font-weight:500; line-height:1.5; padding:0 90px;">
      ماذا لو استطعت بناء مساعد ذكي يبدأ العمل قبلك؟
    </div>
  </div>
</div>
`);

overlays.ov02 = wrap(`
<div class="stage">
  <div class="block cinzel shadow" style="top: 1400px; font-size:56px; letter-spacing:0.04em;">
    LEARN <span style="color:${COLORS.blue};">&rarr;</span> BUILD <span style="color:${COLORS.blue};">&rarr;</span> APPLY
  </div>
</div>
`);

overlays.ov03 = wrap(`
<div class="stage">
  <div class="shadow label" style="position:absolute; left:80px; top:280px; text-align:left; font-size:36px; color:${COLORS.silver};">
    YOU BUILD THIS
  </div>
</div>
`);

overlays.ov04 = wrap(`
<div class="stage">
  <div class="block shadow" style="top: 1360px;">
    <div class="cinzel" style="font-size:64px;">AI DASHBOARDS</div>
    <div style="margin-top:22px; font-family:'Source Sans 3', sans-serif; font-weight:400; font-size:34px; color:${COLORS.silver}; text-transform:none; letter-spacing:normal;">
      Your data. Your KPIs. Your dashboard.
    </div>
  </div>
</div>
`);

function roleCard(title) {
  return wrap(`
<div class="stage">
  <div class="block cinzel shadow" style="top: 1400px; font-size:58px;">
    ${title}
    <div class="rule" style="width:220px;"></div>
  </div>
</div>
`);
}
overlays.ov05 = roleCard('SALES AI ASSISTANT');
overlays.ov06 = roleCard('HR AI ASSISTANT');
overlays.ov07 = roleCard('FINANCE AI ASSISTANT');

overlays.ov08 = wrap(`
<div class="stage">
  <div class="block cinzel shadow" style="top: 300px; font-size:64px;">AGENTIC AI</div>
  <div class="block label shadow" style="top: 1400px; font-size:38px; color:${COLORS.white}; line-height:1.6; padding:0 40px;">
    READ <span style="color:${COLORS.blue};">&rarr;</span> ANALYZE <span style="color:${COLORS.blue};">&rarr;</span> CREATE <span style="color:${COLORS.blue};">&rarr;</span> UPDATE <span style="color:${COLORS.blue};">&rarr;</span> ACT
  </div>
</div>
`);

overlays.ov09 = wrap(`
<div class="stage">
  <div class="block cinzel shadow" style="top: 1350px; font-size:54px; line-height:1.35;">
    ONE PROGRAM.<br>ENDLESS USE CASES.
  </div>
</div>
`);

overlays.ov10 = wrap(`
<div class="stage">
  <div class="block shadow" style="top: 1380px;">
    <div class="cinzel" style="font-size:56px;">PRACTICAL AGENTIC AI</div>
    <div style="margin-top:22px; font-family:'Source Sans 3', sans-serif; font-weight:400; font-size:34px; color:${COLORS.silver}; text-transform:none; letter-spacing:normal;">
      Built around your work.
    </div>
  </div>
</div>
`);

overlays.ov11a = wrap(`
<div class="stage">
  <div class="block cinzel shadow" style="top: 860px; font-size:72px;">DON'T JUST LEARN AI.</div>
</div>
`);

overlays.ov11b = wrap(`
<div class="stage">
  <div class="block cinzel shadow" style="top: 850px; font-size:88px;">
    BUILD YOURS.
    <div class="rule" style="width:260px;"></div>
  </div>
</div>
`);

overlays.ov11c = wrap(`
<div class="stage">
  <div class="block shadow" style="top: 850px;">
    <div class="cinzel" style="font-size:52px;">AGENTIC AI FOR BUSINESS</div>
    <div style="margin-top:30px; font-family:'Source Sans 3', sans-serif; font-weight:400; font-size:30px; color:${COLORS.silver}; text-transform:none; letter-spacing:normal; line-height:1.6; padding:0 70px;">
      Build Assistants <span style="color:${COLORS.blue};">&bull;</span> Automate Workflows <span style="color:${COLORS.blue};">&bull;</span> Create Dashboards <span style="color:${COLORS.blue};">&bull;</span> Solve Real Business Challenges
    </div>
    <div class="label" style="margin-top:36px; font-size:34px; color:${COLORS.white};">
      BRING AGENTIC AI INTO YOUR ORGANIZATION
    </div>
  </div>
</div>
`);

// ---------- render ----------
async function main() {
  const { chromium } = require('playwright');
  const launchOpts = { args: ['--font-render-hinting=none', '--force-color-profile=srgb'] };
  if (CHROMIUM_PATH) launchOpts.executablePath = CHROMIUM_PATH;

  const browser = await chromium.launch(launchOpts);
  const page = await browser.newPage({
    viewport: { width: 1080, height: 1920 },
    deviceScaleFactor: 1,
  });

  const names = args.only && args.only.length ? args.only : Object.keys(overlays);
  const results = [];

  for (const name of names) {
    const html = overlays[name];
    if (!html) {
      console.error(`[skip] unknown overlay name: ${name}`);
      continue;
    }
    await page.setContent(html, { waitUntil: 'load' });
    await page.evaluate(async () => {
      if (document.fonts && document.fonts.ready) await document.fonts.ready;
    });
    const outPath = path.join(OUT_DIR, `${name}.png`);
    await page.screenshot({ path: outPath, omitBackground: true });
    const stat = fs.statSync(outPath);
    results.push({ name, path: outPath, bytes: stat.size });
    console.log(`[ok] ${name}.png  (${stat.size} bytes)`);
  }

  await browser.close();
  console.log(`\nRendered ${results.length} overlay(s) to ${OUT_DIR}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
