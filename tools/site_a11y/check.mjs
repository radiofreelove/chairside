// Runs axe-core against every built page of readchairside.com in Chromium.
//
// Usage: node check.mjs [build directory]
// The build directory defaults to ../../site/build/site. Requests are answered
// straight from that directory, so no server is needed. Exits 1 on any
// violation or horizontal overflow.

import { readFile } from 'node:fs/promises';
import { existsSync, statSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const here = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const root = path.resolve(process.argv[2] ?? path.join(here, '../../site/build/site'));
const axeSource = await readFile(require.resolve('axe-core/axe.min.js'), 'utf8');

const origin = 'https://site.test';
const tags = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa', 'best-practice'];
const viewports = [
  { name: 'desktop', width: 1280, height: 900 },
  { name: 'small phone', width: 320, height: 568 },
];
const visits = [
  { path: '/' },
  { path: '/privacy' },
  { path: '/editorial-standards' },
  { path: '/support' },
  { path: '/no-such-page' },
  {
    path: '/',
    note: 'comfort preview set to Warm Paper, largest text, left hand',
    clicks: ['label[for=palette-paper]', 'label[for=size-140]', 'label[for=hand-left]'],
  },
];
const types = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml',
};

if (!existsSync(path.join(root, 'index.html'))) {
  console.error(`No built site at ${root}. Run: dart run chairside_site:build`);
  process.exit(2);
}

/** Maps a URL path to a built file the way the host does (clean URLs). */
function resolve(urlPath) {
  const clean = decodeURIComponent(urlPath);
  const candidates = clean === '/' ? ['index.html'] : [clean.slice(1), `${clean.slice(1)}.html`];
  for (const candidate of candidates) {
    const file = path.join(root, candidate);
    if (file.startsWith(root) && existsSync(file) && statSync(file).isFile()) {
      return { file, status: 200 };
    }
  }
  return { file: path.join(root, '404.html'), status: 404 };
}

const browser = await chromium.launch();
let problems = 0;

for (const viewport of viewports) {
  const context = await browser.newContext({
    viewport: { width: viewport.width, height: viewport.height },
    // The pages forbid all scripts; axe has to be let in for the test.
    bypassCSP: true,
    reducedMotion: 'reduce',
  });
  await context.route('**/*', async (route) => {
    const url = new URL(route.request().url());
    if (url.origin !== origin) {
      problems++;
      console.log(`  external request blocked: ${url.href}`);
      return route.abort();
    }
    const { file, status } = resolve(url.pathname);
    return route.fulfill({
      status,
      body: await readFile(file),
      contentType: types[path.extname(file)] ?? 'application/octet-stream',
    });
  });
  const page = await context.newPage();

  for (const visit of visits) {
    await page.goto(origin + visit.path);
    for (const selector of visit.clicks ?? []) {
      await page.click(selector);
    }
    await page.evaluate(() => document.fonts.ready);
    await page.addScriptTag({ content: axeSource });
    const result = await page.evaluate(
      (runTags) => globalThis.axe.run(document, { runOnly: { type: 'tag', values: runTags } }),
      tags,
    );
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    );
    const label = `${viewport.name} ${visit.path}${visit.note ? ` (${visit.note})` : ''}`;
    console.log(
      `${label}: ${result.violations.length} violations, ${result.passes.length} rules passed, ` +
        `${result.incomplete.length} for manual review`,
    );
    for (const violation of result.violations) {
      problems++;
      console.log(`  ${violation.id} (${violation.impact}): ${violation.help}`);
      for (const node of violation.nodes.slice(0, 5)) {
        console.log(`    ${node.target.join(' ')}`);
      }
    }
    for (const item of result.incomplete) {
      console.log(`  manual review: ${item.id} on ${item.nodes.length} element(s)`);
    }
    if (overflow > 0) {
      problems++;
      console.log(`  horizontal overflow of ${overflow}px`);
    }
  }
  await context.close();
}

await browser.close();
console.log(problems === 0 ? 'Accessibility checks passed.' : `${problems} accessibility problem(s).`);
process.exit(problems === 0 ? 0 : 1);
