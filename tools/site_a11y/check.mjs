// Runs axe-core against every built page of readchairside.com in Chromium.
//
// Usage: node check.mjs [build directory]
// The build directory defaults to ../../site/build/site. Requests are answered
// straight from that directory, so no server is needed. Exits 1 on any
// violation or horizontal overflow, and when a step of the app preview does
// not show or hide what it should.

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
const comfortClicks = ['label[for=palette-paper]', 'label[for=size-140]', 'label[for=hand-left]', 'label[for=contrast-more]'];
const visits = [
  { path: '/', visible: ['.card-a'], hidden: ['.card-b', '.card-end', '.sheet-filter'] },
  { path: '/about' },
  { path: '/editorial-standards' },
  { path: '/corrections' },
  { path: '/accessibility' },
  { path: '/privacy' },
  { path: '/support' },
  { path: '/no-such-page' },
  {
    path: '/',
    note: 'Warm Paper, high contrast, largest text, left hand',
    clicks: comfortClicks,
    visible: ['.card-a', '.next-2'],
  },
  {
    path: '/',
    note: 'study notes open, nod and listen on',
    clicks: ['.card-a .app-notes summary', 'label[for=nod-a]', 'label[for=listen-a]'],
    visible: ['.card-a .app-terms', '.card-a .when-nodded', '.card-a .when-listening'],
    hidden: ['.card-a .when-saved'],
  },
  {
    path: '/',
    note: 'next card, then the end card, then back to top',
    clicks: ['label[for=pos-2]'],
    visible: ['.card-b', '.next-end-b'],
    hidden: ['.card-a', '.card-end'],
    then: {
      clicks: ['label[for=pos-end-b]'],
      visible: ['.card-end', '.back-top'],
      hidden: ['.card-a', '.card-b', '.end-visit'],
      then: { clicks: ['label[for=pos-1]'], visible: ['.card-a'], hidden: ['.card-end'] },
    },
  },
  {
    path: '/',
    note: 'filter sheet open',
    clicks: ['label[for=sheet-filter]'],
    visible: ['.sheet-filter', '.scrim'],
  },
  {
    path: '/',
    note: 'story saved, Saved filter chosen',
    clicks: ['label[for=save-a]', 'label[for=sheet-filter]', 'label[for=f-saved]', 'label[for=done-filter]'],
    visible: ['.card-a', '.card-a .when-saved', '.show-f-saved', '.next-end-a'],
    hidden: ['.sheet-filter', '.card-b'],
    then: {
      clicks: ['label[for=pos-end-a]'],
      visible: ['.card-end', '.end-visit'],
      then: {
        clicks: ['label[for=sheet-visit-end]'],
        visible: ['.sheet-visit', '.visit-a'],
        hidden: ['.visit-empty'],
      },
    },
  },
  {
    path: '/',
    note: 'Supportive Care filter',
    clicks: ['label[for=sheet-filter]', 'label[for=f-supportive]', 'label[for=done-filter]'],
    visible: ['.card-b'],
    hidden: ['.card-a'],
  },
  {
    path: '/',
    note: 'a topic with no stories',
    clicks: ['label[for=sheet-filter]', 'label[for=f-breast]', 'label[for=done-filter]'],
    visible: ['.card-empty', '.empty-topic'],
    hidden: ['.card-a', '.card-b', '.empty-saved'],
  },
  {
    path: '/',
    note: 'Clinic Visit Prep with a saved story',
    clicks: ['label[for=pos-2]', 'label[for=save-b]', 'label[for=sheet-visit]', '.visit-list summary'],
    visible: ['.sheet-visit', '.visit-b', '.visit-line-b'],
    hidden: ['.visit-a', '.visit-empty'],
  },
  {
    path: '/',
    note: 'Comfort sheet open',
    clicks: ['label[for=palette-paper]', 'label[for=sheet-comfort]'],
    visible: ['.sheet-comfort', '.v-paper'],
    hidden: ['.v-dark'],
  },
  {
    path: '/',
    note: 'About sheet open',
    clicks: ['label[for=sheet-about]'],
    visible: ['.sheet-about'],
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
    await page.evaluate(() => document.fonts.ready);
    await page.addScriptTag({ content: axeSource });
    let step = visit;
    let stepNumber = 0;
    while (step) {
      for (const selector of step.clicks ?? []) {
        await page.locator(selector).first().click();
      }
      for (const selector of step.visible ?? []) {
        if (!(await page.locator(selector).first().isVisible())) {
          problems++;
          console.log(`  expected visible: ${selector}`);
        }
      }
      for (const selector of step.hidden ?? []) {
        if (await page.locator(selector).first().isVisible()) {
          problems++;
          console.log(`  expected hidden: ${selector}`);
        }
      }
      const result = await page.evaluate(
        (runTags) => globalThis.axe.run(document, { runOnly: { type: 'tag', values: runTags } }),
        tags,
      );
      const overflow = await page.evaluate(
        () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
      );
      const label = `${viewport.name} ${visit.path}${visit.note ? ` (${visit.note}${stepNumber ? `, step ${stepNumber + 1}` : ''})` : ''}`;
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
      step = step.then;
      stepNumber++;
    }
  }
  await context.close();
}

await browser.close();
console.log(problems === 0 ? 'Accessibility checks passed.' : `${problems} accessibility problem(s).`);
process.exit(problems === 0 ? 0 : 1);
