/**
 * Pictures of every screen of Companion, to look through at a glance.
 *
 *   just companion screenshots                every scene on an iPhone Pro
 *   just companion screenshots se             on another device: se, pro, pro-max
 *   just companion screenshots se timeline    scenes whose name contains a word
 *
 * Builds the app, opens a made-up tour and takes each scene below, light and
 * dark. The pictures go to a folder per device in Companion/screenshots/, which
 * git ignores, beside an index.html that shows them all. A run without words
 * deletes the pictures of its devices first.
 *
 * A new picture is one more entry in SCENES.
 */
import { spawnSync } from 'node:child_process';
import {
  cp,
  mkdir,
  mkdtemp,
  readFile,
  readdir,
  rm,
  writeFile
} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const app = path.join(import.meta.dirname, '../Companion');
const output = path.join(app, 'screenshots');
const load = (file) => import(pathToFileURL(path.join(app, file)).href);
const { webkit } = await load('node_modules/playwright/index.mjs');
const { build } = await load('tests/support/build.ts');
const { TestServer } = await load('tests/support/server.ts');

/**
 * The whole screen in CSS pixels, as in an app opened from the Home Screen.
 * iOS keeps the top for its status bar, and the page starts below it. The page
 * reaches the bottom edge, where the Home indicator lies over its safe area.
 */
const DEVICES = {
  se: {
    name: 'iPhone SE',
    folder: 'iphone-se',
    width: 375,
    height: 667,
    top: 20,
    bottom: 0,
    density: 2
  },
  pro: {
    name: 'iPhone Pro',
    folder: 'iphone-pro',
    width: 402,
    height: 874,
    top: 62,
    bottom: 34,
    density: 3
  },
  'pro-max': {
    name: 'iPhone Pro Max',
    folder: 'iphone-pro-max',
    width: 440,
    height: 956,
    top: 62,
    bottom: 34,
    density: 3
  }
};
const words = process.argv.slice(2);
const wanted = words.filter((word) => !DEVICES[word]);
const devices = words
  .filter((word) => DEVICES[word])
  .map((word) => DEVICES[word]);
if (!devices.length) devices.push(DEVICES.pro);
const THEMES = ['light', 'dark'];
const AT_ONCE = 6;

// --- The tour

const LENGTH = 180; // km
const STEP = 0.2; // km between two points
const day = (date, time) => '2027-07-' + date + 'T' + time + ':00+02:00';
const START = day(23, '06:00');

/** The line of the tour: it winds and climbs, and never crosses itself. */
const LINE = [];
for (let km = 0, lat = 53, lon = 12.6; km <= LENGTH + 0.001; km += STEP) {
  const ele =
    260 +
    150 * Math.sin(km / 9) +
    90 * Math.sin(km / 3.7 + 1) +
    60 * Math.sin(km / 23);
  LINE.push({ km, lat, lon, ele });
  const heading = 0.7 + 0.95 * Math.sin(km / 14) + 0.55 * Math.sin(km / 4.3);
  lat += (STEP * Math.cos(heading)) / 111.2;
  lon += (STEP * Math.sin(heading)) / (111.2 * Math.cos((lat * Math.PI) / 180));
}
const pointAt = (km) => LINE[Math.min(LINE.length - 1, Math.round(km / STEP))];

const WAYPOINTS = [
  {
    km: 18,
    name: 'Village pump',
    kind: 'water',
    note: 'Behind the chapel. Turn the handle twice, the water takes a moment.'
  },
  {
    km: 42,
    name: 'Old Harbour',
    kind: 'checkpoint',
    cutoff: day(23, '10:30'),
    note: 'Stamp card at the kiosk.'
  },
  { km: 63, name: 'Bakery Lindner', kind: 'food', stop: 30 },
  {
    km: 88,
    name: 'Windmill Hill',
    kind: 'checkpoint',
    cutoff: day(23, '11:20')
  },
  { km: 104, name: 'Bike shop', kind: 'shop' },
  { km: 121, name: 'Lakeside Hotel', kind: 'lodging', stop: 420 },
  { km: 146, name: 'Chapel Spring', kind: 'water' },
  {
    km: 158,
    name: 'Ferry to the Island',
    kind: 'ferry',
    cutoff: day(23, '21:00')
  },
  { km: LENGTH, name: 'Finish', kind: 'checkpoint', cutoff: day(24, '12:00') }
];

const escape = (text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;');
const NS = 'xmlns:gpeeks="urn:gpeeks:gpx:1"';

function gpx({
  name = 'Baltic Lakes Loop',
  sport = 'cycling',
  start = START,
  heights = true,
  waypoints = WAYPOINTS,
  notes = ''
} = {}) {
  const attributes = {
    sport,
    start,
    daynight: 'true',
    ...(sport === 'cycling'
      ? { power: 150, mass: 90, bike: 'gravel', maxspeed: 45 }
      : {
          flatspeed: sport === 'running' ? 10 : 5,
          climbrate: sport === 'running' ? 600 : 300
        }),
    pause: 5,
    fatigue: 1
  };
  const settings = Object.entries(attributes)
    .filter(([, value]) => value)
    .map(([key, value]) => key + '="' + value + '"')
    .join(' ');
  const points = waypoints.map((w) => {
    const { lat, lon } = pointAt(w.km);
    const more =
      (w.cutoff ? ' cutoff="' + w.cutoff + '"' : '') +
      (w.stop ? ' stop="' + w.stop + '"' : '');
    return (
      '<wpt lat="' +
      lat.toFixed(6) +
      '" lon="' +
      lon.toFixed(6) +
      '"><name>' +
      escape(w.name) +
      '</name>' +
      (w.note ? '<desc>' + escape(w.note) + '</desc>' : '') +
      '<extensions><gpeeks:waypoint ' +
      NS +
      ' kind="' +
      w.kind +
      '"' +
      more +
      '/></extensions></wpt>'
    );
  });
  const line = LINE.map(
    (p) =>
      '<trkpt lat="' +
      p.lat.toFixed(6) +
      '" lon="' +
      p.lon.toFixed(6) +
      '">' +
      (heights ? '<ele>' + p.ele.toFixed(1) + '</ele>' : '') +
      '</trkpt>'
  );
  return (
    '<?xml version="1.0" encoding="UTF-8"?>\n' +
    '<gpx version="1.1" creator="Companion screenshots" xmlns="http://www.topografix.com/GPX/1/1"><metadata><name>' +
    escape(name) +
    '</name>' +
    '<extensions><gpeeks:settings ' +
    NS +
    ' ' +
    settings +
    '/>' +
    (notes
      ? '<gpeeks:notes ' + NS + '>' + escape(notes) + '</gpeeks:notes>'
      : '') +
    '</extensions></metadata>' +
    points.join('') +
    '<trk><trkseg>' +
    line.join('') +
    '</trkseg></trk></gpx>'
  );
}

const EVERY_KIND = [
  'food',
  'water',
  'shop',
  'toilet',
  'lodging',
  'shelter',
  'camping',
  'checkpoint',
  'turnaround',
  'summit',
  'danger',
  'parking',
  'ferry',
  'transport',
  'fuel',
  'other'
].map((kind, i) => ({
  km: 6 + i * 11,
  name: kind[0].toUpperCase() + kind.slice(1),
  kind
}));

/** The waypoints of the tour with nothing but a name and a kind. */
const BARE = WAYPOINTS.slice(0, -1).map(({ km, name, kind }) => ({
  km,
  name,
  kind
}));
/** The bare waypoints, each with what is listed for its kilometre. */
const withDetails = (details) =>
  BARE.map((waypoint) => ({ ...waypoint, ...details[waypoint.km] }));
const FINISH = WAYPOINTS.at(-1);

const CUTOFFS = {
  18: { cutoff: day(23, '07:30') },
  42: { cutoff: day(23, '10:30') },
  63: { cutoff: day(23, '10:00') },
  88: { cutoff: day(23, '11:20') },
  // Cannot be read as a time.
  104: { cutoff: 'noon' },
  121: { cutoff: day(23, '11:30') },
  146: { cutoff: day(23, '13:05') },
  158: { cutoff: day(23, '21:00') }
};
const BREAKS = {
  18: { stop: 5 },
  63: { stop: 30 },
  88: { stop: 20 },
  121: { stop: 420 },
  146: { stop: 10 },
  158: { stop: 75 }
};
const NOTES = {
  18: { note: 'Drinking water.' },
  42: { note: 'Stamp card at the kiosk.' },
  63: {
    note: 'Opens at 06:00. Order at the side window, the main door stays closed until eight.'
  },
  88: { note: 'Behind the mill.' },
  121: {
    note: 'Reception closes at 22:00. After that, take the key from the box beside the garage. The code is in the booking.'
  },
  158: { note: 'Runs every 30 minutes.' }
};
/** Everything a waypoint can have, on every waypoint, with long names. */
const EVERYTHING = [
  {
    km: 18,
    name: 'Village pump behind the old chapel',
    kind: 'water',
    cutoff: day(23, '07:30'),
    stop: 5,
    note: 'Turn the handle twice, the water takes a moment. Leave some for the horses.'
  },
  {
    km: 42,
    name: 'Old Harbour checkpoint and café',
    kind: 'checkpoint',
    cutoff: day(23, '10:30'),
    stop: 15,
    note: 'Stamp card at the kiosk. The café beside it has cake and a socket for charging.'
  },
  {
    km: 63,
    name: 'Bakery Lindner on the market square',
    kind: 'food',
    cutoff: day(23, '10:00'),
    stop: 30,
    note: 'Opens at 06:00. Order at the side window, the main door stays closed until eight.'
  },
  {
    km: 88,
    name: 'Windmill Hill checkpoint and viewpoint',
    kind: 'checkpoint',
    cutoff: day(23, '11:20'),
    stop: 20,
    note: 'Behind the mill. Show the tracker, then sign the list. The last climb before it is gravel.'
  },
  {
    km: 104,
    name: 'Bike shop and repair station Northfield',
    kind: 'shop',
    cutoff: day(23, '11:25'),
    stop: 95,
    note: 'Closed for lunch from 12:00 to 13:00. Ring the bell for urgent repairs.'
  },
  {
    km: 121,
    name: 'Lakeside Hotel and Campsite',
    kind: 'lodging',
    cutoff: day(23, '13:00'),
    stop: 450,
    note: 'Reception closes at 22:00. After that, take the key from the box beside the garage.'
  },
  {
    km: 146,
    name: 'Chapel Spring at the forest edge',
    kind: 'water',
    cutoff: day(24, '01:30'),
    stop: 10,
    note: 'The path to the spring is steep and slippery at night. Walk the last metres.'
  },
  {
    km: 158,
    name: 'Ferry to the Island of Saint Margaret',
    kind: 'ferry',
    cutoff: day(24, '00:30'),
    stop: 75,
    note: 'Runs every 30 minutes until midnight, then once an hour. Bikes go on last.'
  },
  {
    km: LENGTH,
    name: 'Finish at the Northern Lakes stadium',
    kind: 'checkpoint',
    cutoff: day(24, '12:00'),
    note: 'Hand in the tracker at the tent. Showers and food are in the hall behind it.'
  }
];

// --- What a scene can do

const openTimeline = async (page) => {
  await page.locator('#timeline').tap();
  await page.locator('#ride-timeline[open]').waitFor();
};
/** Without heights the app asks for a speed. Without one it shows no times. */
const openWithoutTimes = async (page) => {
  await openTimeline(page);
  await page.getByRole('button', { name: 'Continue without times' }).tap();
  await page.locator('.speed-sheet').waitFor({ state: 'hidden' });
};
/** The whole timeline at the same place, with other waypoints. */
const stage = (waypoints, more = {}) => ({
  ride: { waypoints },
  km: 71,
  time: day(23, '09:45'),
  steps: openTimeline,
  whole: true,
  ...more
});
const action = (page, name) =>
  page
    .locator(
      'nav[aria-label="Timeline actions"] button[aria-label="' + name + '"]'
    )
    .tap();
const more = (page, name) =>
  action(page, 'More').then(() =>
    page
      .locator('dialog.menu[open]')
      .getByRole('button', { name, exact: true })
      .tap()
  );
const waypoint = (page, name) =>
  page
    .locator('#ride-timeline .waypoint')
    .filter({ hasText: name })
    .locator('button')
    .first()
    .tap();
const miles = async (page) => {
  await page.locator('#settings').tap();
  await page.locator('#units label').last().tap();
  await page.locator('#preferences [data-dismiss]').tap();
  await page.locator('#preferences').waitFor({ state: 'hidden' });
};

const stopLocation = async (page) => {
  await page.locator('#settings').tap();
  await page.locator('#location').tap();
  await page.getByRole('button', { name: 'Stop live location' }).tap();
};

/**
 * ride        what differs from the tour above; null for none
 * km, time    where the rider is and when; without km there is no GPS fix
 * aside       metres beside the route
 * accuracy    of the fix, in metres
 * failure     a geolocation error code after the fix; 3 is a timeout
 * permission  of location: granted (default), prompt or denied
 * steps       what to tap, from the dashboard
 * shows       a text that has to be on the screen, so that a scene that no
 *             longer reaches its state is reported
 * whole       the whole page instead of what fits on the screen
 */
const SCENES = {
  Dashboard: {
    'dashboard-empty': { ride: null, shows: 'Open GPX' },
    'dashboard-ride': { shows: 'Route available offline' },
    'dashboard-long-title': {
      ride: {
        name: 'The Great Northern Lakes and Forests Bikepacking Challenge 2027'
      },
      shows: 'Route available offline'
    },
    'dashboard-no-start-no-heights': {
      ride: { start: '', heights: false },
      shows: 'Route available offline'
    },
    'dashboard-hike': {
      ride: { sport: 'hiking', name: 'Lakes Trail' },
      shows: 'Hike'
    },
    'dashboard-run-miles': {
      ride: { sport: 'running', name: 'Lakes Ultra' },
      steps: miles,
      shows: 'mi'
    },
    'dashboard-waypoints': {
      steps: (page) => page.locator('#ride-points').tap(),
      shows: 'Village pump'
    },
    'dashboard-settings': {
      km: 71,
      time: day(23, '09:20'),
      steps: (page) => page.locator('#settings').tap(),
      shows: 'Appearance'
    },
    'dashboard-location': {
      ride: null,
      permission: 'prompt',
      steps: (page) => page.locator('#location').tap(),
      shows: 'Location access'
    },
    'dashboard-bad-file': {
      ride: null,
      file: '<gpx></gpx>',
      shows: 'Cannot open GPX'
    }
  },
  Timeline: {
    'timeline-speed-prompt': {
      ride: { heights: false },
      steps: openTimeline,
      shows: 'average speed'
    },
    'timeline-location-off': {
      steps: async (page) => {
        await stopLocation(page);
        await openTimeline(page);
      },
      shows: 'Location disabled'
    },
    'timeline-location-blocked': {
      permission: 'denied',
      steps: openTimeline,
      shows: 'Location blocked'
    },
    'timeline-searching': { steps: openTimeline, shows: 'Finding location' },
    'timeline-low-accuracy': {
      km: 30,
      time: day(23, '07:25'),
      accuracy: 900,
      steps: openTimeline,
      shows: 'Low GPS accuracy'
    },
    'timeline-no-signal': {
      km: 30,
      time: day(23, '07:25'),
      failure: 3,
      steps: openTimeline,
      shows: 'No GPS signal'
    },
    'timeline-start': {
      km: 0,
      time: START,
      steps: openTimeline,
      shows: 'Village pump'
    },
    'timeline-next-has-note': {
      km: 9,
      time: day(23, '06:25'),
      steps: openTimeline,
      shows: 'Behind the chapel'
    },
    'timeline-under-way': {
      km: 71,
      time: day(23, '09:45'),
      steps: openTimeline,
      shows: 'Windmill Hill'
    },
    'timeline-close-to-waypoint': {
      km: 87.4,
      time: day(23, '10:40'),
      steps: openTimeline,
      shows: 'Windmill Hill'
    },
    'timeline-at-break': {
      km: 63,
      time: day(23, '09:00'),
      steps: openTimeline,
      shows: 'Bakery Lindner'
    },
    'timeline-cutoff-missed': {
      km: 80,
      time: day(23, '11:40'),
      steps: openTimeline,
      shows: '−'
    },
    'timeline-night': {
      km: 135,
      time: day(23, '23:10'),
      steps: openTimeline,
      shows: 'Chapel Spring'
    },
    'timeline-off-track': {
      km: 71,
      aside: 1800,
      time: day(23, '09:45'),
      steps: openTimeline,
      shows: 'direct'
    },
    'timeline-last-leg': {
      km: 170,
      time: day(24, '05:30'),
      steps: openTimeline,
      shows: 'Finish'
    },
    'timeline-finished': {
      km: LENGTH,
      time: day(24, '06:20'),
      steps: openTimeline,
      shows: 'Finished!'
    },
    'timeline-no-start': {
      ride: { start: '' },
      km: 71,
      time: day(23, '09:45'),
      steps: openTimeline,
      shows: 'Windmill Hill'
    },
    'timeline-run-miles': {
      ride: { sport: 'running', name: 'Lakes Ultra' },
      km: 30,
      time: day(23, '09:30'),
      steps: async (page) => {
        await miles(page);
        await openTimeline(page);
      },
      shows: '/mi'
    },
    'timeline-whole': {
      km: 71,
      time: day(23, '09:45'),
      steps: openTimeline,
      shows: 'Finish',
      whole: true
    },
    'timeline-every-kind': {
      ride: { waypoints: EVERY_KIND },
      km: 0,
      time: START,
      steps: openTimeline,
      shows: 'Toilet',
      whole: true
    }
  },
  'Waypoints, from least to most': {
    'stage-no-waypoints': stage([], {
      ride: { waypoints: [], start: '', heights: false },
      steps: openWithoutTimes,
      shows: 'Finish'
    }),
    'stage-names-only': stage(BARE, {
      ride: { waypoints: BARE, start: '', heights: false },
      steps: openWithoutTimes,
      shows: 'Windmill Hill'
    }),
    'stage-cutoffs-without-arrivals': stage(BARE, {
      ride: {
        waypoints: [...withDetails(CUTOFFS), FINISH],
        start: '',
        heights: false
      },
      steps: openWithoutTimes,
      shows: 'Cut-off'
    }),
    'stage-arrivals': stage(BARE, { shows: 'Arrival' }),
    'stage-cutoffs': stage([...withDetails(CUTOFFS), FINISH], {
      shows: 'Invalid cut-off'
    }),
    'stage-breaks': stage(withDetails(BREAKS), { shows: '7 h break' }),
    'stage-notes': stage(withDetails(NOTES), { shows: 'Behind the mill' }),
    'stage-everything': stage(EVERYTHING, { shows: 'Saint Margaret' }),
    'stage-everything-off-track': stage(EVERYTHING, {
      aside: 1800,
      shows: 'direct'
    }),
    'stage-minimal-at-waypoint': stage(BARE, {
      ride: { waypoints: BARE, start: '', heights: false },
      km: 63,
      time: day(23, '09:00'),
      steps: openWithoutTimes,
      shows: 'Reached'
    }),
    'stage-everything-at-waypoint': stage(EVERYTHING, {
      km: 63,
      time: day(23, '09:00'),
      shows: 'Reached'
    })
  },
  'From the timeline': {
    'sheet-waypoint': {
      km: 30,
      time: day(23, '07:25'),
      steps: async (page) => {
        await openTimeline(page);
        await waypoint(page, 'Old Harbour');
      },
      shows: 'Planned break'
    },
    'sheet-waypoint-break': {
      km: 45,
      time: day(23, '08:10'),
      steps: async (page) => {
        await openTimeline(page);
        await waypoint(page, 'Bakery Lindner');
      },
      shows: 'Planned Departure'
    },
    'sheet-break': {
      km: 45,
      time: day(23, '08:10'),
      steps: async (page) => {
        await openTimeline(page);
        await waypoint(page, 'Bakery Lindner');
        await page.locator('.break-field').tap();
        await page.locator('#break-editor').waitFor();
      }
    },
    'sheet-speed': {
      km: 71,
      time: day(23, '09:45'),
      steps: async (page) => {
        await openTimeline(page);
        await page.locator('#pace').tap();
      },
      shows: 'Total planned breaks'
    },
    'sheet-alarm': {
      km: 71,
      time: day(23, '09:45'),
      steps: async (page) => {
        await openTimeline(page);
        await action(page, 'Alarm');
        await page.locator('#alarm-sheet').waitFor();
      }
    },
    'sheet-overview': {
      km: 71,
      time: day(23, '09:45'),
      steps: async (page) => {
        await openTimeline(page);
        await page.locator('#rider').tap();
        await page.locator('#overview-title').waitFor();
      }
    },
    'sheet-position-menu': {
      km: 63,
      time: day(23, '09:00'),
      steps: async (page) => {
        await openTimeline(page);
        await page.locator('#rider').tap();
      },
      shows: 'Waypoint details'
    },
    'sheet-more': {
      km: 71,
      time: day(23, '09:45'),
      steps: async (page) => {
        await openTimeline(page);
        await action(page, 'More');
      },
      shows: 'Back to dashboard'
    },
    'sheet-notes': {
      ride: {
        notes:
          'Collect the tracker before 05:30.\n\nThe forest road after the hotel is closed on weekdays. Follow the signs along the lake instead.'
      },
      km: 71,
      time: day(23, '09:45'),
      steps: async (page) => {
        await openTimeline(page);
        await action(page, 'Ride notes');
      },
      shows: 'Collect the tracker'
    },
    'sheet-map': {
      km: 71,
      time: day(23, '09:45'),
      steps: async (page) => {
        await openTimeline(page);
        await more(page, 'Map');
        await page.locator('#map-stage').waitFor();
      }
    },
    'sheet-reset': {
      km: LENGTH,
      time: day(24, '06:20'),
      steps: async (page) => {
        await openTimeline(page);
        await page.getByRole('button', { name: 'Reset ride' }).first().tap();
      },
      shows: 'Clear your progress'
    }
  }
};

// --- Taking the pictures

/** Location under control of the script; runs in the page before the app. */
function mockLocation(permission) {
  Object.defineProperty(navigator, 'permissions', {
    value: { query: async () => ({ state: permission }) }
  });
  Object.defineProperty(navigator, 'geolocation', {
    value: {
      watchPosition(next, fail) {
        window.sendFix = (latitude, longitude, accuracy) =>
          next({
            timestamp: Date.now(),
            coords: {
              latitude,
              longitude,
              accuracy,
              speed: null,
              heading: null
            }
          });
        window.failFix = (code) => fail({ code });
        if (permission === 'denied') setTimeout(() => window.failFix(1));
        return 1;
      },
      clearWatch() {}
    }
  });
}

async function take(browser, url, scene, file, device, theme) {
  const context = await browser.newContext({
    viewport: { width: device.width, height: device.height - device.top },
    deviceScaleFactor: device.density,
    colorScheme: theme,
    reducedMotion: 'reduce',
    hasTouch: true,
    isMobile: true,
    locale: 'en-GB',
    timezoneId: 'Europe/Berlin'
  });
  try {
    const page = await context.newPage();
    page.setDefaultTimeout(8000);
    const errors = [];
    page.on('pageerror', (error) => errors.push(error.message));
    await page.clock.setFixedTime(scene.time ?? day(22, '19:00'));
    await page.addInitScript(mockLocation, scene.permission ?? 'granted');
    await page.goto(url);
    await page.addStyleTag({
      content: `:root { --safe-area-inset-bottom: ${device.bottom}px }`
    });
    if (scene.ride !== null || scene.file) {
      await page.setInputFiles('#file', {
        name: 'tour.gpx',
        mimeType: 'application/gpx+xml',
        buffer: Buffer.from(scene.file ?? gpx(scene.ride))
      });
      await page.locator(scene.file ? '#error' : '#dashboard').waitFor();
    }
    if (scene.km !== undefined) {
      const { lat, lon } = pointAt(scene.km);
      const aside =
        (scene.aside ?? 0) / (111200 * Math.cos((lat * Math.PI) / 180));
      await page.waitForFunction(() => window.sendFix);
      const fix = (lon, accuracy) =>
        page.evaluate((fix) => window.sendFix(...fix), [lat, lon, accuracy]);
      // The rider leaves the route from where the app last saw them on it.
      if (aside) await fix(lon, 5);
      await fix(lon + aside, scene.accuracy ?? 5);
    }
    if (scene.failure)
      await page.evaluate((code) => window.failFix(code), scene.failure);
    await scene.steps?.(page);
    if (scene.shows)
      await page.waitForFunction(
        (text) =>
          document.body.innerText.toLowerCase().includes(text.toLowerCase()),
        scene.shows
      );
    await page.evaluate(() => document.fonts.ready);
    // A picture of the whole page has no scroll position: the actions stay at
    // the top, there is no way back to the rider to offer, and no leg label is
    // cut off by the edge of the screen, where the app hides it.
    if (scene.whole) {
      await page.addStyleTag({
        content: `.timeline-header { position: relative !important }
          #find-me { display: none !important }
          .leg { opacity: 1 !important }`
      });
      await page.evaluate(() => window.scrollTo(0, 0));
    }
    await page.waitForTimeout(350);
    await page.screenshot({ path: file, fullPage: scene.whole });
    if (errors.length) throw new Error(errors.join('; '));
    // iOS gives its status bar the colour of the light at the finish while that
    // is at the top.
    return await page.evaluate((whole) => {
      const light = document.querySelector('.finish-light');
      if (!light) return;
      const { top, bottom } = light.getBoundingClientRect();
      // The map covers the timeline, which stays open below it.
      const seen = document.elementFromPoint(1, 1)?.closest('#ride-timeline');
      if (whole || (seen && top <= 0 && bottom > 0))
        return getComputedStyle(light).backgroundColor;
    }, scene.whole);
  } finally {
    await context.close();
  }
}

const picture = (device, name, theme) =>
  path.join(device.folder, name + '_' + theme + '.png');

/** Redraws one line of the terminal. Elsewhere, such as in a log, it is silent. */
function progress(done, total, text) {
  if (!process.stdout.isTTY) return;
  const width = 30;
  const filled = total ? Math.round((done / total) * width) : 0;
  const bar = '█'.repeat(filled) + '░'.repeat(width - filled);
  const count = total ? ` ${done}/${total}` : '';
  process.stdout.write(`\r\x1b[K${bar}${count}  ${text}`);
}
const clearProgress = () => {
  if (process.stdout.isTTY) process.stdout.write('\r\x1b[K');
};

/**
 * Builds the app with variables in place of env(safe-area-inset-…), which is
 * always 0 in Playwright's WebKit and cannot be set there.
 */
async function buildWithSafeAreas(folder) {
  // The copy has to sit in the app folder, where the config's paths resolve.
  const copy = await mkdtemp(path.join(app, '.release-'));
  try {
    const source = path.join(copy, 'src');
    await cp(path.join(app, 'src'), source, { recursive: true });
    for (const name of await readdir(source, { recursive: true })) {
      if (!/\.(css|svelte)$/.test(name)) continue;
      const file = path.join(source, name);
      const text = await readFile(file, 'utf8');
      await writeFile(
        file,
        text.replace(/env\((safe-area-inset-[a-z]+)\)/g, 'var(--$1, 0px)')
      );
    }
    await build(folder, { source });
  } finally {
    await rm(copy, { recursive: true, force: true });
  }
}

const names = Object.values(SCENES).flatMap(Object.keys);
const chosen = names.filter(
  (name) => !wanted.length || wanted.some((word) => name.includes(word))
);
if (!chosen.length) {
  console.error('No scene is called that. There are:\n  ' + names.join('\n  '));
  process.exit(2);
}
for (const { folder } of devices) {
  if (!wanted.length)
    await rm(path.join(output, folder), { recursive: true, force: true });
  await mkdir(path.join(output, folder), { recursive: true });
}

const dist = await mkdtemp(path.join(os.tmpdir(), 'companion-screenshots-'));
const server = new TestServer();
const problems = [];
// Kept in a file, since the page also shows pictures of earlier runs.
const finishFile = path.join(output, 'finish-colours.json');
const finishColours = JSON.parse(
  await readFile(finishFile, 'utf8').catch(() => '{}')
);
let browser;
try {
  progress(0, 0, 'Building Companion …');
  await buildWithSafeAreas(dist);
  for (const name of await readdir(dist)) {
    const data = await readFile(path.join(dist, name));
    server.files.set('/ride/' + name, data);
    if (name === 'index.html') server.files.set('/ride/', data);
  }
  await server.start();
  browser = await webkit.launch();
  const jobs = Object.values(SCENES)
    .flatMap(Object.entries)
    .filter(([name]) => chosen.includes(name))
    .flatMap(([name, scene]) =>
      devices.flatMap((device) =>
        THEMES.map((theme) => ({ name, scene, device, theme }))
      )
    );
  const total = jobs.length;
  let done = 0;
  progress(done, total, '');
  await Promise.all(
    Array.from({ length: AT_ONCE }, async () => {
      for (let job; (job = jobs.shift());) {
        const { name, scene, device, theme } = job;
        const file = path.join(output, picture(device, name, theme));
        const url = server.origin + '/ride/';
        try {
          finishColours[picture(device, name, theme)] = await take(
            browser,
            url,
            scene,
            file,
            device,
            theme
          );
        } catch (error) {
          const reason = error.message.split('\n')[0];
          problems.push(`${name}, ${device.name}, ${theme}: ${reason}`);
        }
        progress(++done, total, name);
      }
    })
  );
  clearProgress();
  console.log(
    total - problems.length + ' of ' + total + ' pictures in ' + output
  );
} finally {
  clearProgress();
  await browser?.close();
  await server.stop();
  await rm(dist, { recursive: true, force: true });
}

// --- The page to look through

const files = new Set(await readdir(output, { recursive: true }));
await writeFile(finishFile, JSON.stringify(finishColours));
const scenes = Object.assign({}, ...Object.values(SCENES));
const icon = (name) => `<svg class="${name}"><use href="#${name}"/></svg>`;
/** The status bar of iOS, which is not part of a picture. */
function statusBar(device, { time = day(22, '19:00'), km }) {
  const clock = new Date(time).toLocaleTimeString('en-GB', {
    timeZone: 'Europe/Berlin',
    hour: '2-digit',
    minute: '2-digit'
  });
  const arrow = km === undefined ? '' : icon('arrow');
  const reception = icon('signal') + icon('wifi');
  return device === DEVICES.se
    ? `<div class="status"><span>${reception}</span><b>${clock}</b><span>${arrow}${icon('battery')}</span></div>`
    : `<div class="status"><span><b>${clock}</b>${arrow}</span><span>${reception}${icon('battery')}</span></div>`;
}
const figure = (device, name, theme) => {
  const file = picture(device, name, theme);
  if (!files.has(file)) return '';
  const title = `${name} · ${device.name} · ${theme}`;
  const finish = finishColours[file]
    ? `; --finish: ${finishColours[file]}`
    : '';
  const style = `--width: ${device.width}px; --height: ${device.height}px; --status-height: ${device.top}px${finish}`;
  return `<a href="${file}" class="${device.folder} ${theme}" title="${title}" style="${style}">${statusBar(device, scenes[name])}<img loading="lazy" src="${file}" alt=""></a>`;
};
const figures = (name) =>
  Object.values(DEVICES)
    .flatMap((device) => THEMES.map((theme) => figure(device, name, theme)))
    .join('');
// The page opens with a device just taken, the iPhone Pro if it is among them.
// One without pictures says how to take them.
const first = devices.includes(DEVICES.pro) ? DEVICES.pro : devices[0];
const choices = Object.entries(DEVICES)
  .map(([word, device]) => {
    const state = !files.has(device.folder)
      ? 'disabled'
      : device === first
        ? 'checked'
        : '';
    const title =
      state === 'disabled' ? `just companion screenshots ${word}` : '';
    return `<label title="${title}"><input type="radio" name="device" value="${device.folder}" ${state}>${device.name}</label>`;
  })
  .join('');
const sections = Object.entries(SCENES)
  .map(
    ([title, scenes]) =>
      '<h2>' +
      title +
      '</h2><div class="scenes">' +
      Object.keys(scenes)
        .map(
          (name) =>
            '<section><h3>' +
            name.replace(/^[a-z]+-/, '').replaceAll('-', ' ') +
            '</h3><div>' +
            figures(name) +
            '</div></section>'
        )
        .join('') +
      '</div>'
  )
  .join('');
const template = await readFile(
  path.join(import.meta.dirname, 'companion-screenshots.html'),
  'utf8'
);
await writeFile(
  path.join(output, 'index.html'),
  template
    .replace('<!-- taken -->', () =>
      new Date().toLocaleString('en-GB', {
        dateStyle: 'long',
        timeStyle: 'short'
      })
    )
    .replace('<!-- devices -->', () => choices)
    .replace('<!-- scenes -->', () => sections)
);
// Before the exit code, so that the page also opens when a scene has failed.
spawnSync('open', [path.join(output, 'index.html')]);
if (problems.length) {
  console.error('Not taken:\n  ' + problems.join('\n  '));
  process.exitCode = 1;
}
