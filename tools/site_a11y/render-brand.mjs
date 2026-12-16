// Renders the website's social card and touch icon, and the repository's
// social preview image, from the templates in brand/. Run from this folder:
//
//     npm ci && npm run brand
//
// The images are committed; run this only when the wording or the mark
// changes. See docs/website.md, "Images".
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { chromium } from 'playwright';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..');
const fonts = pathToFileURL(join(root, 'site', 'web', 'fonts')).href;
const card = readFileSync(join(here, 'brand', 'card.html'), 'utf8');

const jobs = [
  {
    out: join(root, 'site', 'web', 'social-card.png'),
    width: 1200,
    height: 630,
    headlineSize: 62,
    sublineSize: 26,
    headline: 'Calm daily cancer research news',
    subline:
      'Six plain-language stories at most, each checked against its source and approved by a person. Nothing tracked.',
  },
  {
    out: join(root, 'docs', 'assets', 'github-social-preview.png'),
    width: 1280,
    height: 640,
    headlineSize: 50,
    sublineSize: 25,
    headline: 'Daily cancer research news, every number checked by code',
    subline: 'Flutter and Dart. Signed static editions. An app that collects nothing. MIT licensed.',
  },
];

const work = mkdtempSync(join(tmpdir(), 'chairside-brand-'));
const browser = await chromium.launch();
try {
  for (const job of jobs) {
    const html = card
      .replaceAll('FONTS', fonts)
      .replace('HEADLINE_SIZE', String(job.headlineSize))
      .replace('SUBLINE_SIZE', String(job.sublineSize))
      .replace('WIDTH', String(job.width))
      .replace('HEIGHT', String(job.height))
      .replace('HEADLINE', job.headline)
      .replace('SUBLINE', job.subline);
    const file = join(work, 'card.html');
    writeFileSync(file, html);
    const page = await browser.newPage({
      viewport: { width: job.width, height: job.height },
      deviceScaleFactor: 1,
    });
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: job.out });
    await page.close();
    console.log(`Wrote ${job.out}`);
  }
  const page = await browser.newPage({
    viewport: { width: 180, height: 180 },
    deviceScaleFactor: 1,
  });
  await page.goto(pathToFileURL(join(here, 'brand', 'icon.html')).href);
  const icon = join(root, 'site', 'web', 'apple-touch-icon.png');
  await page.screenshot({ path: icon });
  console.log(`Wrote ${icon}`);
} finally {
  await browser.close();
}
