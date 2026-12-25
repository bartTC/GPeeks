import { expect } from '@playwright/test';
import type { Companion } from './companion.ts';

// After one hour the remaining 34, 31 or 28 km take 81.6, 74.4 or 67.2
// minutes at the saved 25 km/h. Both builds must show the same arrivals.
export const speedScenarios = [
  { kmh: 22, afterHalfHour: '11:18', afterHour: '11:22' },
  { kmh: 25, afterHalfHour: '11:14', afterHour: '11:14' },
  { kmh: 28, afterHalfHour: '11:11', afterHour: '11:07' }
];

/** Import a straight 56 km route without elevations and confirm 25 km/h. */
export async function openSpeedRide(t: Companion) {
  const { page } = t;
  const points = Array.from(
    { length: 561 },
    (_, i) => `<trkpt lat="${53 + (i * 100) / 111195}" lon="13"/>`
  ).join('');
  await page.setInputFiles('#file', {
    name: '56km.gpx',
    mimeType: 'application/gpx+xml',
    buffer: Buffer.from(`<gpx version="1.1"><metadata><extensions>
      <g:settings xmlns:g="urn:gpeeks:gpx:1" start="2027-07-23T09:00:00+02:00"/>
      </extensions></metadata><trk><trkseg>${points}</trkseg></trk></gpx>`)
  });
  await t.expectRide(page, '56km.gpx');
  await page.locator('#timeline').tap();
  await page.getByRole('button', { name: 'Use 25 km/h' }).tap();
  const finish = page.locator('.finish .timing');
  await expect(finish).toBeVisible();
  await expect(finish).toHaveText('11:14');
  return finish;
}
