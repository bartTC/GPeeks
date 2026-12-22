// The sun along the timeline, in Node: when dawn, sunrise, sunset and
// nightfall come, where they are drawn, and the labels for them. Every time
// expected here was worked out with the formulas of NOAA's Solar Calculator
// (https://gml.noaa.gov/grad/solcalc/calcdetails.html, after Meeus), not with
// the code under test, whose simpler model may differ by some seconds.
import { describe, expect, test } from 'vitest';
import { daylight, sunlight, type Sample } from '../../src/lib/daylight.ts';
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

describe('daylight', () => {
  const berlin = track([52.52, 13.405], [52.52, 13.405]);
  const day = samples(
    [
      ['2027-06-21T00:00:00Z', 0],
      ['2027-06-22T00:00:00Z', 0]
    ],
    1440
  );

  test('fewer than two samples draw nothing', () => {
    expect(daylight(berlin, day.slice(0, 1), 500, utc)).toEqual({
      height: 500,
      background: '',
      labels: []
    });
    expect(daylight(berlin, [], 500, utc).labels).toEqual([]);
  });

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
    // The dotted line runs from the end of the label of nightfall.
    expect(sunset.link).toBe(nightfall.y + 31);
    // 50 minutes apart are 50 px, too close for two labels: they keep 35 px
    // clear beside their 31 px.
    expect(sunset.y - nightfall.y).toBeGreaterThanOrEqual(66);
    // Night at both ends of the day.
    expect(background).toMatch(/^linear-gradient\(var\(--night\) 0px,/);
    expect(background).toMatch(/var\(--night\) 100%\)$/);
  });
});
