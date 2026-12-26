// The font Companion brings along, so that text has the same width on every device.
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { useCompanion } from '../support/companion.ts';

const t = useCompanion();

test('the font of the app is there offline, with the signs the forecast uses', async () => {
  const page = await t.openControlledPage();
  await t.openRide('waypoints/evening-ride.gpx');
  await expect(page.locator('#storage')).toContainText(
    'Route available offline'
  );
  await t.context.setOffline(true);
  await page.reload();
  await expect(page.locator('#ride-title')).toBeVisible();
  const loaded = await page.evaluate(async () => {
    const [family] = getComputedStyle(
      document.querySelector('#ride-title')!
    ).fontFamily.split(',');
    const result: Record<string, string[]> = {};
    for (const text of ['Ride 0', 'ł', '≈', '−', '→'])
      result[text] = (await document.fonts.load('18px ' + family, text)).map(
        (face) => face.status
      );
    return result;
  });
  // A sign without a face of its own would come from the font of the device.
  for (const [text, faces] of Object.entries(loaded)) {
    expect(faces.length, text).toBeGreaterThan(0);
    expect(new Set(faces), text).toEqual(new Set(['loaded']));
  }
});

test('the title of a dialog keeps clear of the close button on a narrow phone', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto(t.url);
  await page.setInputFiles('#file', {
    name: 'broken.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from('<gpx></gpx>')
  });
  const title = page.locator('#error-title');
  await expect(title).toBeVisible();
  const end = await title.evaluate((element) => {
    const text = document.createRange();
    text.selectNodeContents(element);
    return text.getBoundingClientRect().right;
  });
  const close = await page.locator('#error header button').boundingBox();
  // The focus ring of the button takes 5px of the space between them.
  expect(close!.x - end).toBeGreaterThanOrEqual(12);
});

test('digits are equally wide in text, buttons and lists', async () => {
  const page = t.page;
  await t.openRide('waypoints/evening-ride.gpx');
  await page.locator('#settings').tap();
  for (const selector of ['#distance', '#timeline', '#default-break']) {
    const widths = await page.locator(selector).evaluate((element) => {
      const sample = document.createElement('span');
      const { font, fontVariantNumeric } = getComputedStyle(element);
      Object.assign(sample.style, {
        font,
        fontVariantNumeric,
        position: 'absolute'
      });
      document.body.append(sample);
      const result = ['1111', '0000', '4444'].map((digits) => {
        sample.textContent = digits;
        return sample.getBoundingClientRect().width;
      });
      sample.remove();
      return result;
    });
    expect(widths[1], selector).toBe(widths[0]);
    expect(widths[2], selector).toBe(widths[0]);
  }
});
