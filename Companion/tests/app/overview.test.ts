import { expect, type Page } from '@playwright/test';
import { test } from 'vitest';
import {
  openTimelineWithoutTimes,
  useCompanion
} from '../support/companion.ts';

const t = useCompanion();

async function openOverviewAtStart(page: Page, activity: string) {
  await page.getByRole('button', { name: activity + ' overview' }).tap();
  await page
    .getByRole('dialog', { name: 'Position options' })
    .getByRole('button', { name: activity + ' overview ETA and stops' })
    .tap();
}

test('the arrow shows a live sum of moving time, hourly allowance and remaining breaks', async () => {
  const page = t.page;
  await page.setViewportSize({ width: 320, height: 568 });
  await t.mockRideLocation();
  await page.clock.setFixedTime(new Date('2027-07-23T23:40:00+02:00'));
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await t.openRide('timing/hiking-midnight.gpx');
  await page.locator('#timeline').tap();
  await page.evaluate('sendFix(54.28850,13.09)');
  await openOverviewAtStart(page, 'Hike');
  const sheet = page.getByRole('dialog', { name: 'Hike overview' });
  await expect(sheet).toBeVisible();
  await expect(sheet).toContainText('Hiking midnight · Hiking');
  await expect(sheet).toContainText('00:40 +1');
  await expect(
    sheet.getByRole('img', { name: 'Elevation profile' })
  ).toBeVisible();
  const sum = sheet.locator('tr');
  // 3 km at 5 km/h, 6 min/h and 15 + 5 minutes at two waypoints.
  await expect(sum).toHaveText([
    /Moving time\s*36\s*min/,
    /Stop allowance · 6 min\/h\s*\+\s*4\s*min/,
    /Upcoming planned breaks\s*\+\s*20\s*min/,
    /Time remaining\s*=\s*1\s*h\s*00\s*min/
  ]);
  const positions = await sum.evaluateAll((rows) =>
    rows.map((row) => {
      const text = document.createRange();
      text.selectNodeContents(row.lastElementChild!);
      return text.getBoundingClientRect().right;
    })
  );
  expect(Math.max(...positions) - Math.min(...positions)).toBeLessThan(1);
  await expect(sheet.locator('details')).not.toHaveAttribute('open');
  await sheet.locator('summary').tap();
  await expect(sheet).toContainText('300 m/h');
  expect(
    await sheet.evaluate(
      (el) =>
        el.scrollWidth <= el.clientWidth &&
        [...el.querySelectorAll('.sheet,table')].every(
          (node) => node.scrollWidth <= node.clientWidth
        )
    )
  ).toBe(true);
  // The forecast reaches Km 1 at 23:53:13. Five minutes later, 10 + 5 remain.
  await page.clock.setFixedTime(new Date('2027-07-23T23:53:13+02:00'));
  await page.evaluate('sendFix(54.2975,13.09)');
  await page.clock.setFixedTime(new Date('2027-07-23T23:58:13+02:00'));
  await page.evaluate('sendFix(54.2975,13.09)');
  await expect(sum.nth(2)).toHaveText(/Upcoming planned breaks\s*\+\s*15 min/);
  // Leave early and walk past Km 2 without stopping.
  await page.clock.setFixedTime(new Date('2027-07-24T00:16:13+02:00'));
  await page.evaluate('sendFix(54.311,13.09)');
  await expect(sheet).toContainText('2.5 km covered');
  const marker = sheet.locator('circle');
  await expect(marker).toBeVisible();
  expect(Number(await marker.getAttribute('cx'))).toBeCloseTo((320 * 5) / 6, 1);
  await expect(sum).toHaveCount(3);
  await expect(sum.last()).toHaveText(/Time remaining\s*=\s*7\s*min/);
  await sheet.getByRole('button', { name: 'Close overview' }).tap();
  await page.locator('#rider').tap();
  await expect(sheet.locator('details')).not.toHaveAttribute('open');

  // Arrival replaces the forecast even when the sheet is already open.
  await page.clock.setFixedTime(new Date('2027-07-24T00:22:00+02:00'));
  await page.evaluate('sendFix(54.3155,13.09)');
  await expect(sheet).toContainText('100% of 3.0 km');
  await expect(sheet.getByText('Arrival')).toBeVisible();
  await expect(sheet.getByText('00:22')).toBeVisible();
  await expect(sheet.getByText('ETA')).toBeHidden();
  await expect(sheet.getByRole('table')).toHaveCount(0);
  await expect(sheet).not.toContainText('Set average speed');
});

test('a route without elevation or speed shows progress without inventing a forecast', async () => {
  const page = t.page;
  await t.mockRideLocation();
  await t.openRide('tracks/no-elevation.gpx');
  await openTimelineWithoutTimes(page);
  await page.evaluate('sendFix(54.2705,13.09)');
  await page.locator('#rider').tap();
  const sheet = page.getByRole('dialog', { name: 'Ride overview' });
  await expect(sheet).toBeVisible();
  await expect(sheet).toContainText('5.0 km covered');
  await expect(sheet).toContainText('50% of 10.0 km');
  await expect(sheet.getByRole('img')).toHaveCount(0);
  await expect(sheet.locator('table')).toHaveCount(0);
  await expect(sheet.getByText(/Set average speed/)).toBeVisible();
});

test('a run shows remaining ascent in feet and pace per mile', async () => {
  const page = t.page;
  await page.addInitScript(() =>
    localStorage.setItem('gpeeks-companion:units', 'imperial')
  );
  await t.mockRideLocation();
  await page.emulateMedia({ reducedMotion: 'reduce', colorScheme: 'dark' });
  await t.openRide('timing/running-fatigue.gpx');
  await page.locator('#timeline').tap();
  await page.evaluate('sendFix(54.2255,13.09)');
  await page.locator('#rider').tap();
  const menu = page.getByRole('dialog', { name: 'Position options' });
  await expect(menu).toBeVisible();
  await menu.getByRole('button', { name: 'Run overview ETA and stops' }).tap();
  const sheet = page.getByRole('dialog', { name: 'Run overview' });
  await expect(sheet).toBeVisible();
  await expect(sheet).toContainText('6.2 mi covered');
  await expect(sheet).toContainText('3,281 ft');
  await expect(sheet).not.toContainText('Upcoming planned breaks');
  await sheet.locator('summary').tap();
  await expect(sheet).toContainText('Flat pace');
  await expect(sheet).toContainText('9:39 min/mi');
  await expect(sheet).not.toContainText('Downhill limit');
});

// On a flat hike at 6 km/h, every 100 metres takes one minute.
// Put one optional break halfway along the track.
test.each([
  {
    moving: 9,
    rate: 0,
    stop: 0,
    rows: ['Moving time 9 min', 'Time remaining = 9 min']
  },
  {
    moving: 59,
    rate: 0,
    stop: 1,
    rows: [
      'Moving time 59 min',
      'Upcoming planned breaks + 1 min',
      'Time remaining = 1 h 00 min'
    ]
  },
  {
    moving: 60,
    rate: 5,
    stop: 0,
    rows: [
      'Moving time 1 h 00 min',
      'Stop allowance · 5 min/h + 5 min',
      'Time remaining = 1 h 05 min'
    ]
  },
  {
    moving: 481,
    rate: 2,
    stop: 60,
    rows: [
      'Moving time 8 h 01 min',
      'Stop allowance · 2 min/h + 16 min',
      'Upcoming planned breaks + 1 h 00 min',
      'Time remaining = 9 h 17 min'
    ]
  },
  {
    moving: 600,
    rate: 7,
    stop: 90,
    rows: [
      'Moving time 10 h 00 min',
      'Stop allowance · 7 min/h + 1 h 10 min',
      'Upcoming planned breaks + 1 h 30 min',
      'Time remaining = 12 h 40 min'
    ]
  }
])(
  'time table for $moving moving minutes, $rate min/h and a $stop minute break',
  async ({ moving, rate, stop, rows }) => {
    const page = t.page;
    await t.mockRideLocation();
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.goto(t.url);
    const mid = 54 + (moving * 50) / 111195;
    const end = 54 + (moving * 100) / 111195;
    const xml = `<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">
    <metadata><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" sport="hiking" flatspeed="6" fatigue="0" pause="${rate}"/></extensions></metadata>
    <wpt lat="${mid}" lon="13"><extensions><gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" stop="${stop}"/></extensions></wpt>
    <trk><trkseg>
      <trkpt lat="54" lon="13"><ele>100</ele></trkpt>
      <trkpt lat="${mid}" lon="13"><ele>100</ele></trkpt>
      <trkpt lat="${end}" lon="13"><ele>100</ele></trkpt>
    </trkseg></trk></gpx>`;
    await page.setInputFiles('#file', {
      name: 'Flat.gpx',
      mimeType: 'application/gpx+xml',
      buffer: Buffer.from(xml)
    });
    await t.expectRide(page, 'Flat.gpx');
    await page.locator('#timeline').tap();
    await page.evaluate('sendFix(54,13)');
    await openOverviewAtStart(page, 'Hike');
    const table = page.getByRole('table', {
      name: 'Time remaining to the finish'
    });
    await expect(table).toBeVisible();
    expect(
      await table.locator('tr').evaluateAll((lines) =>
        lines.map((line) =>
          Array.from(line.children, (cell) => cell.textContent?.trim())
            .filter(Boolean)
            .join(' ')
        )
      )
    ).toEqual(rows);
  }
);

const cyclingFields = (cutoff: string) => [
  ['Average speed', '20 km/h'],
  ['Bike', 'Gravel'],
  ['Total weight', '90 kg'],
  ['Power', '150 W'],
  ['Downhill limit', '45 km/h'],
  ['Fatigue', '1% per hour'],
  ['Speed correction', '0 km/h'],
  ['Stopped time per hour', '5 min/h'],
  ['Planned start', '06:00'],
  ['Finish cut-off', cutoff]
];

test.each([
  {
    activity: 'Ride',
    file: 'waypoints/finish-cutoff.gpx',
    lat: 53.4155,
    fields: cyclingFields('16:00')
  },
  {
    activity: 'Ride',
    file: 'waypoints/cutoffs-unreadable.gpx',
    lat: 54.2255,
    fields: cyclingFields('Invalid')
  },
  {
    activity: 'Hike',
    file: 'timing/hiking-midnight.gpx',
    lat: 54.2885,
    fields: [
      ['Average speed', '5 km/h'],
      ['Flat speed', '5 km/h'],
      ['Maximum ascent', '300 m/h'],
      ['Fatigue', '0% per hour'],
      ['Speed correction', '0 km/h'],
      ['Stopped time per hour', '6 min/h'],
      ['Planned start', '23:40'],
      ['Finish cut-off', '01:10 +1']
    ]
  },
  {
    activity: 'Run',
    file: 'timing/running-midnight.gpx',
    lat: 54.2885,
    fields: [
      ['Average pace', '6:00 min/km'],
      ['Flat pace', '6:00 min/km'],
      ['Maximum ascent', '600 m/h'],
      ['Fatigue', '0% per hour'],
      ['Speed correction', '0 km/h'],
      ['Stopped time per hour', '12 min/h'],
      ['Planned start', '23:40'],
      ['Finish cut-off', '01:10 +1']
    ]
  },
  {
    activity: 'Ride',
    file: 'tracks/no-elevation.gpx',
    lat: 54.2255,
    fields: [['Average speed', '–']]
  }
])(
  '$activity settings are read-only and use the current average for $file',
  async ({ activity, file, lat, fields }) => {
    const page = t.page;
    await t.mockRideLocation();
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await t.openRide(file);
    if (file === 'tracks/no-elevation.gpx')
      await openTimelineWithoutTimes(page);
    else await page.locator('#timeline').tap();
    await page.evaluate((latitude) => sendFix(latitude, 13.09), lat);
    await expect(page.locator('#rider')).toBeVisible();
    if (file.startsWith('waypoints/')) {
      await page.locator('#pace').tap();
      await page
        .getByRole('spinbutton', { name: 'Whole km/h' })
        .pressSequentially('20');
      await page.getByRole('spinbutton', { name: 'Tenths' }).press('Home');
      await page.getByRole('button', { name: 'Apply from here' }).tap();
    }
    await openOverviewAtStart(page, activity);
    const details = page
      .getByRole('dialog', { name: activity + ' overview' })
      .locator('details');
    await expect(details.locator('summary')).toHaveText(activity + ' settings');
    await expect(details.locator('dl')).toBeHidden();
    await details.locator('summary').tap();
    await expect(details.locator('dl')).toBeVisible();
    await expect(details.locator('dt,dd')).toHaveText(fields.flat());
    await expect(details.locator('button,input,select,textarea')).toHaveCount(
      0
    );
  }
);
