// The sun along the timeline, in Node: when dawn, sunrise, sunset and
// nightfall come, where they are drawn, and the labels for them. The reference
// times for Berlin and March use the formulas of NOAA's Solar Calculator
// (https://gml.noaa.gov/grad/solcalc/calcdetails.html, after Meeus), not with
// the code under test, whose simpler model may differ by some seconds.
import { describe, expect, test } from 'vitest';
import {
  along,
  daylight,
  sunlight,
  type Sample
} from '../../src/lib/daylight.ts';
import type { TrackPoint } from '../../src/lib/types.ts';

const seconds = (iso: string) => Date.parse(iso) / 1000;
const minute = 60;

/** A straight track from one place to another, with a made-up length. */
function track(from: [number, number], to: [number, number], metres = 100_000) {
  return [
    { lat: from[0], lon: from[1], elevation: null, distance: 0 },
    { lat: to[0], lon: to[1], elevation: null, distance: metres }
  ] satisfies TrackPoint[];
}

/**
 * Samples that stay at one distance for a while, drawn one pixel a minute
 * upwards from the bottom at `bottom`, as the timeline runs from the start
 * at the bottom to the finish at the top.
 */
function samples(points: [iso: string, distance: number][], bottom: number) {
  const start = seconds(points[0][0]);
  return points.map(([iso, distance]): Sample => ({
    time: seconds(iso),
    distance,
    y: bottom - (seconds(iso) - start) / minute
  }));
}

const utc = (time: number) => new Date(time * 1000).toISOString().slice(11, 16);

describe('sunlight', () => {
  // Berlin on the longest day of 2027: the sun rises at 04:43 and sets at
  // 21:33 summer time, as published, and it is dark enough for night both
  // before dawn and after nightfall.
  const berlin = track([52.52, 13.405], [52.52, 13.405]);
  const day = samples(
    [
      ['2027-06-21T00:00:00Z', 0],
      ['2027-06-22T00:00:00Z', 0]
    ],
    1440
  );

  test('a day in Berlin has its four events at their times', () => {
    const { events, start, end } = sunlight(berlin, day);
    // Sorted from the top, that is from the latest to the earliest.
    expect(events.map((e) => e.name)).toEqual([
      'Nightfall',
      'Sunset',
      'Sunrise',
      'Dawn'
    ]);
    const expected = {
      Dawn: '2027-06-21T01:52:48Z',
      Sunrise: '2027-06-21T02:43:02Z',
      Sunset: '2027-06-21T19:33:15Z',
      Nightfall: '2027-06-21T20:23:29Z'
    };
    for (const event of events) {
      expect(Math.abs(event.time - seconds(expected[event.name]))).toBeLessThan(
        minute
      );
      expect(event.soft).toBe(
        event.name === 'Dawn' || event.name === 'Nightfall'
      );
      // One pixel a minute from midnight at the bottom.
      expect(event.y).toBeCloseTo(
        1440 - (event.time - seconds('2027-06-21T00:00:00Z')) / minute,
        6
      );
    }
    // Two in the morning and two at night in summer time: night both times.
    expect(start).toBeLessThan(-6);
    expect(end).toBeLessThan(-6);
  });

  // The same sunset as RouteInfoTests.theSunSetsOnTheWay on the Mac: at
  // 53.6° N 13.2° E on 10 December 2026 the sun sets at 15:47 Berlin time.
  test('the sunset on the Mac test is the one here', () => {
    const { events } = sunlight(
      track([53.6, 13.2], [53.6, 13.2]),
      samples(
        [
          ['2026-12-10T14:30:00Z', 0],
          ['2026-12-10T15:10:00Z', 0]
        ],
        40
      )
    );
    expect(events.map((e) => e.name)).toEqual(['Sunset']);
    expect(
      Math.abs(events[0].time - seconds('2026-12-10T14:47:14Z'))
    ).toBeLessThan(minute);
  });

  // Ridden at night from 50° N 0° to 50° N 15° E, then a night's stop there.
  // The sun comes up during the stop, so at the time of the place of the
  // stop, an hour before it would at the start: dawn 04:31 and sunrise 05:04
  // UTC at 15° E.
  test('during a stop the sun is that of the place of the stop', () => {
    const end = 100_000;
    const { events } = sunlight(
      track([50, 0], [50, 15], end),
      samples(
        [
          ['2027-03-19T22:00:00Z', 0],
          ['2027-03-20T00:00:00Z', end],
          ['2027-03-20T08:00:00Z', end]
        ],
        600
      )
    );
    expect(events.map((e) => e.name)).toEqual(['Sunrise', 'Dawn']);
    const [sunrise, dawn] = events;
    expect(Math.abs(dawn.time - seconds('2027-03-20T04:31:25Z'))).toBeLessThan(
      minute
    );
    expect(
      Math.abs(sunrise.time - seconds('2027-03-20T05:03:36Z'))
    ).toBeLessThan(minute);
    // Between the arrival at 480 px and the departure at 0 px, by the time.
    for (const event of events) {
      expect(event.y).toBeCloseTo(
        600 - (event.time - seconds('2027-03-19T22:00:00Z')) / minute,
        6
      );
    }
  });

  // At 78.2° N, in Longyearbyen, the sun does not set in June and stays more
  // than 6° below the horizon at noon in December: 90 − 78.2 − 23.4 = −11.6.
  test('polar day and polar night have no events', () => {
    const svalbard = track([78.2, 15.6], [78.2, 15.6]);
    const june = sunlight(
      svalbard,
      samples(
        [
          ['2027-06-21T00:00:00Z', 0],
          ['2027-06-22T00:00:00Z', 0]
        ],
        1440
      )
    );
    expect(june.events).toEqual([]);
    expect(june.start).toBeGreaterThan(0);
    expect(june.end).toBeGreaterThan(0);
    const december = sunlight(
      svalbard,
      samples(
        [
          ['2027-12-21T00:00:00Z', 0],
          ['2027-12-22T00:00:00Z', 0]
        ],
        1440
      )
    );
    expect(december.events).toEqual([]);
    expect(december.start).toBeLessThan(-6);
    expect(december.end).toBeLessThan(-6);
  });
});

describe('polar daylight', () => {
  const night = 'var(--night)';
  const day = 'var(--paper)';
  const twilight = 'light-dark(#ffe3bf,#4c3021)';
  const whiteNight = ['Sunset', 'Sunrise'];
  const polarWinter = ['Dawn', 'Nightfall'];
  const summer = ['Sunset', 'Nightfall', 'Dawn', 'Sunrise'];
  const winter = ['Dawn', 'Sunrise', 'Sunset', 'Nightfall'];

  // At the solstices the lowest summer elevation is about |latitude| − 66.56°,
  // the highest winter elevation 66.56° − |latitude|. Straddle both the
  // −6° and −0.833° thresholds. Start summer rides at noon, winter at midnight.
  for (const hemisphere of ['north', 'south']) {
    const north = hemisphere === 'north';
    test.each([
      { latitude: 52.52, summer, winter },
      { latitude: 60.3, summer, winter },
      { latitude: 60.9, summer: whiteNight, winter },
      { latitude: 62, summer: whiteNight, winter },
      { latitude: 65.5, summer: whiteNight, winter },
      { latitude: 66, summer: [], winter },
      { latitude: 66.56, summer: [], winter },
      { latitude: 67.2, summer: [], winter },
      { latitude: 67.6, summer: [], winter: polarWinter },
      { latitude: 69.65, summer: [], winter: polarWinter },
      { latitude: 72.3, summer: [], winter: polarWinter },
      { latitude: 72.9, summer: [], winter: [] },
      { latitude: 78.2, summer: [], winter: [] },
      { latitude: 90, summer: [], winter: [] }
    ])(`at $latitude° ${hemisphere} in both seasons`, (row) => {
      const lat = north ? row.latitude : -row.latitude;
      const route = track([lat, 0], [lat, 0]);
      for (const season of ['summer', 'winter'] as const) {
        const warm = season === 'summer';
        const month = warm === north ? '06' : '12';
        const start = seconds(`2027-${month}-21T${warm ? '12' : '00'}:00:00Z`);
        // Leave enough room even for two labels an hour apart.
        const ride = [
          { time: start, distance: 0, y: 4420 },
          { time: start + 86400, distance: 100_000, y: 100 }
        ];
        const expected = row[season];
        const view = daylight(route, ride, 4520, utc);
        expect(view.labels.map((l) => l.name).reverse(), season).toEqual(
          expected
        );
        expect(view.topColour).toBe(warm ? day : night);
        expect(view.background.includes(day)).toBe(
          warm || expected.includes('Sunrise')
        );
        expect(view.background.includes(night)).toBe(
          !warm || expected.includes('Nightfall')
        );
        expect(view.background.includes(twilight)).toBe(expected.length > 0);
        expect(view.edges).toEqual([]);
      }
    });
  }

  const tromso = track([69.65, 18.96], [69.65, 18.96]);
  test.each([
    ['05-17', '05-17'],
    ['07-24', '07-26']
  ])(
    'three days across the midnight sun boundary from %s',
    (date, crossingDate) => {
      const start = seconds('2027-' + date + 'T12:00:00Z');
      const ride = [
        { time: start, distance: 0, y: 4400 },
        { time: start + 3 * 86400, distance: 100_000, y: 80 }
      ];
      const { events } = sunlight(tromso, ride);
      expect(events.map((e) => e.name).reverse()).toEqual(whiteNight);
      for (const event of events)
        expect(new Date(event.time * 1000).toISOString().slice(5, 10)).toBe(
          crossingDate
        );
      expect(daylight(tromso, ride, 4500, utc).background).not.toContain(night);
    }
  );

  test('each winter day in Tromsø has twilight at midday without sunrise', () => {
    const ride = samples(
      [
        ['2027-12-21T00:00:00Z', 0],
        ['2027-12-24T00:00:00Z', 100_000]
      ],
      4420
    );
    const view = daylight(tromso, ride, 4520, utc);
    expect(view.labels.map((l) => l.name).reverse()).toEqual([
      ...polarWinter,
      ...polarWinter,
      ...polarWinter
    ]);
    expect(view.background).not.toContain(day);
    const bands = view.background.split(twilight);
    expect(bands).toHaveLength(4);
    for (const band of bands) expect(band).toContain(night);
  });

  test('a whole day near the pole can stay in twilight', () => {
    const pole = track([89, 0], [89, 0]);
    const ride = samples(
      [
        ['2027-03-12T00:00:00Z', 0],
        ['2027-03-13T00:00:00Z', 100_000]
      ],
      1440
    );
    const view = daylight(pole, ride, 1440, utc);
    expect(view.labels).toEqual([]);
    expect(view.background).toBe(
      `linear-gradient(${twilight} 0px,${twilight} 1440px)`
    );
  });

  test.each([
    [65, 67],
    [67, 65]
  ])('crossing from %i° to %i° under the midnight sun', (from, to) => {
    const ride = samples(
      [
        ['2027-06-21T18:00:00Z', 0],
        ['2027-06-22T06:00:00Z', 100_000]
      ],
      720
    );
    const view = daylight(track([from, 0], [to, 0]), ride, 720, utc);
    expect(view.background).toBe(`linear-gradient(${day} 0px,${day} 720px)`);
  });

  test.each([
    [66, 69.65],
    [69.65, 66]
  ])('crossing from %s° to %s° in winter', (from, to) => {
    const ride = samples(
      [
        ['2027-12-21T06:00:00Z', 0],
        ['2027-12-21T18:00:00Z', 100_000]
      ],
      820
    );
    const view = daylight(track([from, 0], [to, 0]), ride, 920, utc);
    expect(view.labels.map((l) => l.name).reverse()).toEqual(polarWinter);
    expect(view.background).toContain(twilight);
    expect(view.background).not.toContain(day);
  });

  test.each([
    ['05', '11', 'Dawn', twilight],
    ['11', '17', 'Nightfall', night]
  ])(
    'a partial winter ride in Tromsø from %s to %s has only %s',
    (from, to, event, finish) => {
      const ride = samples(
        [
          [`2027-12-21T${from}:00:00Z`, 0],
          [`2027-12-21T${to}:00:00Z`, 100_000]
        ],
        460
      );
      const view = daylight(tromso, ride, 560, utc);
      expect(view.labels.map((l) => l.name)).toEqual([event]);
      expect(view.topColour).toBe(finish);
      expect(view.background).toContain(twilight);
      expect(view.background).toContain(night);
      expect(view.background).not.toContain(day);
    }
  );

  test.each([
    [62, '2027-06-21T18:00:00Z', day],
    [69.65, '2027-12-21T06:00:00Z', night]
  ] as const)(
    'a stop spanning all of twilight at %s° leaves the road unchanged',
    (lat, iso, colour) => {
      const ride = [0, 1, 11, 12].map((hours, i) => ({
        time: seconds(iso) + hours * 3600,
        distance: [0, 1000, 1000, 2000][i],
        y: [500, 300, 300, 100][i]
      }));
      const view = daylight(track([lat, 0], [lat, 0]), ride, 600, utc);
      expect(view.labels).toEqual([]);
      expect(view.edges).toEqual([]);
      expect(view.background).not.toContain(twilight);
      expect(view.topColour).toBe(colour);
    }
  );

  // Both ends of the five-minute interval have the same light. Check against
  // the same model sampled every ten seconds: an interpolation test, not a
  // claim that the sun's position is accurate to a thousandth of a degree.
  test.each([
    ['2027-12-21T11:55:00Z', 67.399, 67.4, ['Sunset', 'Sunrise']],
    ['2027-06-22T00:00:00Z', 60.565, 60.566, ['Dawn', 'Nightfall']]
  ] as const)(
    'two crossings between five-minute samples at %s',
    (iso, lat, beyond, expected) => {
      const start = seconds(iso);
      const ride = Array.from({ length: 31 }, (_, i) => ({
        time: start + i * 10,
        distance: 0,
        y: 300 - i * 10
      }));
      const route = track([lat, 0], [lat, 0]);
      const reference = sunlight(route, ride);
      expect(reference.events.map((e) => e.name)).toEqual(expected);
      const sparse = [ride[0], ride[30]];
      const { events } = sunlight(route, sparse);
      expect(events.map((e) => e.name)).toEqual(expected);
      for (const [i, event] of events.entries())
        expect(Math.abs(event.time - reference.events[i].time)).toBeLessThan(
          minute
        );
      expect(sunlight(track([beyond, 0], [beyond, 0]), sparse).events).toEqual(
        []
      );
    }
  );
});

describe('daylight', () => {
  const berlin = track([52.52, 13.405], [52.52, 13.405]);
  const day = samples(
    [
      ['2027-06-21T00:00:00Z', 0],
      ['2027-06-22T00:00:00Z', 0]
    ],
    1440
  );

  test('no samples leave the background unset', () => {
    expect(daylight(berlin, [], 500, utc)).toEqual({
      height: 500,
      background: '',
      topColour: '',
      edges: [],
      labels: []
    });
  });

  test.each([
    ['00:00', 'var(--night)'],
    ['02:00', 'light-dark(#ffe3bf,#4c3021)'],
    ['12:00', 'var(--paper)']
  ])(
    'one fix at %s UTC shows the local light without any crossings',
    (time, background) => {
      const fix = {
        time: seconds('2027-06-21T' + time + ':00Z'),
        distance: 0,
        y: 450
      };
      expect(daylight(berlin, [fix], 500, utc)).toEqual({
        height: 500,
        background,
        topColour: background,
        edges: [],
        labels: []
      });
    }
  );

  // Nightfall is drawn at about 216 px and sunset at about 267 px; sunrise
  // and dawn, at about 1277 and 1327 px, would run past a timeline 1000 px
  // high and are left out.
  test('labels past the height are left out and a pair is linked', () => {
    const { labels, background } = daylight(berlin, day, 1000, utc);
    expect(labels.map((l) => [l.name, l.time])).toEqual([
      ['Nightfall', '20:23'],
      ['Sunset', '19:33']
    ]);
    const [nightfall, sunset] = labels;
    expect(nightfall.soft).toBe(true);
    expect(sunset.soft).toBe(false);
    expect(nightfall.link).toBeNull();
    // The marks enclose exactly the gradient, with both labels outside.
    expect(nightfall.above).toBe(true);
    expect(sunset.above).toBe(false);
    expect(sunset.link).toBe(nightfall.y);
    expect(sunset.y - nightfall.y).toBeCloseTo(50, 0);
    expect(background).toContain('var(--night) ' + nightfall.y + 'px');
    expect(background).toContain('var(--paper) ' + sunset.y + 'px');
    // The night at the first sample continues below it.
    expect(background).toMatch(/^linear-gradient\(var\(--night\) 0px,/);
    expect(background).toMatch(/var\(--night\) 1440px\)$/);
  });

  // Ridden on after sunset in Berlin, at 21:40 summer time: twilight now.
  // With no earlier fix, the first known colour fills the space below.
  test('twilight continues below the first fix', () => {
    const { background } = daylight(
      berlin,
      samples(
        [
          ['2027-06-21T19:40:00Z', 0],
          ['2027-06-21T21:00:00Z', 0]
        ],
        80
      ),
      1000,
      utc
    );
    expect(background).toContain('light-dark(#ffe3bf,#4c3021) 80px');
    expect(background).not.toContain('var(--paper)');
  });

  test('a narrow twilight band stays at the two calculated crossings', () => {
    const ride = [
      { time: seconds('2027-06-21T19:00:00Z'), distance: 0, y: 240 },
      { time: seconds('2027-06-21T21:00:00Z'), distance: 30000, y: 200 }
    ];
    const { events } = sunlight(berlin, ride);
    const { labels } = daylight(berlin, ride, 350, utc);
    expect(labels.map((l) => l.y)).toEqual(events.map((e) => e.y));
    expect(labels[1].y - labels[0].y).toBeLessThan(30);
  });

  test('sunset still brings twilight when the sun never reaches nightfall', () => {
    const north = track([62, 0], [62, 0]);
    const ride = samples(
      [
        ['2027-06-21T18:00:00Z', 0],
        ['2027-06-22T06:00:00Z', 0]
      ],
      820
    );
    const { background, labels } = daylight(north, ride, 900, utc);
    expect(labels.map((l) => l.name)).toEqual(['Sunrise', 'Sunset']);
    expect(background).toContain('#ffe3bf');
    expect(background).not.toContain('var(--night)');
  });

  // Ten minutes before sunset in Berlin (19:33 UTC), the rider at 200 px:
  // every pixel below the sunset mark must still be daylight.
  test('the evening colours start at sunset', () => {
    const { background, labels } = daylight(
      berlin,
      samples(
        [
          ['2027-06-21T19:23:00Z', 0],
          ['2027-06-21T21:00:00Z', 0]
        ],
        200
      ),
      1000,
      utc
    );
    const sunset = labels.find((label) => label.name === 'Sunset')!;
    expect(sunset.y).toBeCloseTo(190, 0);
    expect(
      background.endsWith('var(--paper) ' + sunset.y + 'px,var(--paper) 200px)')
    ).toBe(true);
  });
});

describe('behind the rider', () => {
  const berlin = track([52.52, 13.405], [52.52, 13.405]);

  // Ridden by day from 19:00 UTC at 300 px, sunset at 19:33, the rider at
  // 20:00 in twilight at 240 px, the finish at 21:00 at 180 px. The sunset
  // is drawn where the rider was at its time, about 267 px, with daylight below it;
  // its label stays linked to nightfall, still ahead at 20:23.
  test('the road ridden is coloured by when the rider was there', () => {
    const { background, labels } = daylight(
      berlin,
      samples(
        [
          ['2027-06-21T19:00:00Z', 0],
          ['2027-06-21T20:00:00Z', 0],
          ['2027-06-21T21:00:00Z', 0]
        ],
        300
      ),
      1000,
      utc,
      seconds('2027-06-21T20:00:00Z')
    );
    expect(labels.map((label) => label.name)).toEqual(['Nightfall', 'Sunset']);
    expect(labels[1].link).toBe(labels[0].y);
    const sunset = background.match(
      /light-dark\(#ffe3bf,#4c3021\) ([\d.]+)px,var\(--paper\) ([\d.]+)px/
    )!;
    expect(Number(sunset[1])).toBeGreaterThan(labels[0].y);
    expect(Number(sunset[1])).toBeLessThan(labels[1].y);
    expect(Number(sunset[2])).toBeCloseTo(266.75, 0);
    expect(background).toMatch(/var\(--paper\) 300px\)$/);
  });

  test('passing sunset and nightfall preserves the labels and gradient', () => {
    const ride = samples(
      [
        ['2027-06-21T18:00:00Z', 0],
        ['2027-06-21T19:23:00Z', 0],
        ['2027-06-21T20:00:00Z', 0],
        ['2027-06-21T20:40:00Z', 0],
        ['2027-06-21T21:00:00Z', 0]
      ],
      300
    );
    const views = ride.map(({ time }) =>
      daylight(berlin, ride, 500, utc, time)
    );
    expect(views[0].labels.map((label) => label.time)).toEqual([
      '20:23',
      '19:33'
    ]);
    for (const view of views) expect(view).toEqual(views[0]);
  });

  test('after sunrise the night behind the rider is still visible', () => {
    const morning = samples(
      [
        ['2027-06-21T01:00:00Z', 0],
        ['2027-06-21T03:30:00Z', 0],
        ['2027-06-21T04:30:00Z', 0]
      ],
      300
    );
    const before = daylight(berlin, morning, 500, utc);
    const after = daylight(berlin, morning, 500, utc, morning[1].time);
    expect(before.labels.map((l) => l.name)).toEqual(['Sunrise', 'Dawn']);
    expect(after.labels).toEqual(before.labels);
    const [rise, dawn] = after.labels;
    expect(rise.above).toBe(true);
    expect(dawn.above).toBe(false);
    expect(dawn.link).toBe(rise.y);
    expect(
      after.background.startsWith(
        'linear-gradient(var(--paper) 0px,var(--paper) ' +
          rise.y +
          'px,light-dark(#ffe3bf,#4c3021)'
      )
    ).toBe(true);
    expect(after.background).toBe(before.background);
    expect(after.background).toMatch(/var\(--night\) 300px\)$/);
  });

  test('a first fix at night has no white seam at the rider or start', () => {
    const night = samples(
      [
        ['2027-06-21T21:00:00Z', 0],
        ['2027-06-21T22:00:00Z', 0]
      ],
      300
    );
    expect(daylight(berlin, night, 500, utc).background).toBe(
      'linear-gradient(var(--night) 0px,var(--night) 300px)'
    );
  });

  test('a wait at the start leaves the colour at departure below the pin', () => {
    const departure = seconds('2027-06-21T21:00:00Z');
    const ride = [
      { distance: 0, time: departure - 3 * 3600, y: 300 },
      { distance: 0, time: departure, y: 300 },
      { distance: 20000, time: departure + 3600, y: 120 }
    ];
    const view = daylight(berlin, ride, 350, utc, departure);
    expect(view.background).toEqual(
      daylight(berlin, ride.slice(1), 350, utc).background
    );
    expect(view.background).not.toContain('var(--paper)');
    expect(view.labels.map((label) => label.name)).toEqual([
      'Nightfall',
      'Sunset'
    ]);
    const [nightfall, sunset] = view.labels;
    expect(sunset.compact).toBe(true);
    expect(sunset.link).toBe(nightfall.y);
    expect(sunset.y).toBe(300);
  });

  test.each([
    ['dusk', '18:00', '19:00', '20:40', '21:00', 'night', 'paper'],
    ['dawn', '00:00', '01:00', '03:30', '04:30', 'paper', 'night']
  ])(
    'a stop spanning %s has a single hatched edge',
    (_, start, arrive, leave, finish, above, below) => {
      const ride = [start, arrive, leave, finish].map((t, i) => ({
        time: seconds('2027-06-21T' + t + ':00Z'),
        distance: [0, 1000, 1000, 2000][i],
        y: [300, 240, 240, 200][i]
      }));
      for (const { time } of ride) {
        const view = daylight(berlin, ride, 500, utc, time);
        expect(view.labels).toEqual([]);
        expect(view.edges).toEqual([240]);
        expect(view.background).toContain(
          'var(--' + above + ') 240px,var(--' + below + ') 240px'
        );
        expect(view.background).not.toContain('light-dark');
      }
    }
  );

  test('a stop from day through night to day leaves no seam', () => {
    const ride = [
      { time: seconds('2027-06-21T18:00:00Z'), distance: 0, y: 300 },
      { time: seconds('2027-06-21T19:00:00Z'), distance: 1000, y: 240 },
      { time: seconds('2027-06-22T04:00:00Z'), distance: 1000, y: 240 },
      { time: seconds('2027-06-22T05:00:00Z'), distance: 2000, y: 200 }
    ];
    const view = daylight(berlin, ride, 500, utc);
    expect(view.edges).toEqual([]);
    expect(view.labels).toEqual([]);
  });
});

describe('along', () => {
  // A leg of 3 km from 1000 s to 2000 s, drawn from 300 px up to 0 px. The
  // first kilometre is a climb that takes as long as the other two: the
  // moving times are 0, 600, 900 and 1200 s at 0, 1, 2 and 3 km. The
  // forecast's own 1000 s for the leg stay, shared out 2:1:1.
  const movingAt = (metres: number) =>
    metres <= 1000 ? metres * 0.6 : 600 + (metres - 1000) * 0.3;
  const leg: Sample[] = [
    { distance: 0, time: 1000, y: 300 },
    { distance: 3000, time: 2000, y: 0 }
  ];

  test('a sample a kilometre, timed by the moving times', () => {
    expect(along(leg, movingAt)).toEqual([
      { distance: 0, time: 1000, y: 300 },
      { distance: 1000, time: 1500, y: 200 },
      { distance: 2000, time: 1750, y: 100 },
      { distance: 3000, time: 2000, y: 0 }
    ]);
  });

  test('a stop and an even pace add nothing', () => {
    const stop: Sample[] = [
      { distance: 3000, time: 2000, y: 0 },
      { distance: 3000, time: 2600, y: -40 }
    ];
    expect(along(stop, movingAt)).toEqual(stop);
    expect(along(leg)).toEqual(leg);
  });
});
