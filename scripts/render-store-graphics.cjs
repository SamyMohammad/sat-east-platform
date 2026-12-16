// Renders docs/store/android/feature-graphic.html to feature-graphic.png
// (1024x500, Play Console). Needs Playwright with Chromium; flatten the alpha
// channel afterwards (Play wants no transparency), e.g. ImageMagick:
//   magick feature-graphic.png -alpha off PNG24:feature-graphic.png
// Usage (repo root): node scripts/render-store-graphics.cjs
const { chromium } = require('playwright');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const dir = path.join(__dirname, '..', 'docs', 'store', 'android');

(async () => {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({
      viewport: { width: 1024, height: 500 },
      deviceScaleFactor: 1,
    });
    await page.goto(pathToFileURL(path.join(dir, 'feature-graphic.html')).href);
    await page.evaluate(() => document.fonts.ready);
    await page
      .locator('.fg')
      .screenshot({ path: path.join(dir, 'feature-graphic.png') });
  } finally {
    await browser.close();
  }
})();
