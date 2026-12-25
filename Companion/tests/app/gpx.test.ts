// Reading GPX files in WebKit, checked against what the Mac app reads.
import { execFileSync } from 'node:child_process';
import {
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync
} from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { expectClose, nulls } from '../support/assert.ts';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES, ROOT } from '../support/paths.ts';

const t = useCompanion();

/** `just companion-test parity` also hands the plans to the Swift fixture tests. */
const compareSwift = process.env.COMPANION_COMPARE_SWIFT === '1';

function fixtures(folder: string, prefix = ''): string[] {
  return readdirSync(folder, { withFileTypes: true }).flatMap((entry) =>
    entry.isDirectory()
      ? fixtures(path.join(folder, entry.name), prefix + entry.name + '/')
      : entry.name.endsWith('.gpx')
        ? [prefix + entry.name]
        : []
  );
}

test('gpx parity with mac', async () => {
  const expected = JSON.parse(
    readFileSync(path.join(ROOT, 'Tests/GPXFixtures.json'), 'utf8')
  );
  const paths = fixtures(FIXTURES)
    .filter((file) => file.split('/')[0] !== 'large')
    .sort();
  expect(paths).toEqual(Object.keys(expected).sort());
  await t.page.goto(t.url);
  // Pass original bytes through the browser's File API, including BOMs and binary files.
  await t.page.evaluate(() => {
    const files = document.createElement('input');
    files.type = 'file';
    files.multiple = true;
    document.body.append(files);
  });
  const files = t.page.locator('input[multiple]');
  await files.setInputFiles(paths.map((file) => path.join(FIXTURES, file)));
  const results = nulls(
    await files.evaluate(async (input: HTMLInputElement, sampleTimes) => {
      const { readGPX } = (window as any).rideTest.gpx;
      const { RideSession } = (window as any).rideTest.forecast;
      const rows = [];
      for (const file of input.files!) {
        // The Swift fixture suite pins the same waypoint limit.
        let t;
        try {
          t = await readGPX(file, { waypointLimit: 250 });
        } catch (error) {
          if (!(error instanceof rideTest.gpx.GPXCompatibilityError))
            throw error;
          rows.push([
            file.name,
            { error: (error as { reason: string }).reason }
          ]);
          continue;
        }
        // The Mac parity harness explicitly supplies these factory values
        // for missing fields. Only use them here to compare the two models.
        const session =
          t &&
          new RideSession({
            ...t,
            settings:
              t.settings?.sport && t.settings.sport !== 'cycling'
                ? t.settings
                : {
                    ...t.settings,
                    power: t.settings?.power ?? 150,
                    mass: t.settings?.mass ?? 90,
                    bike: t.settings?.bike ?? 'gravel'
                  }
          });
        const plan = session?.plan;
        // The two models can agree at the finish even if earlier errors cancel.
        // Sample at fixed distances, independent of either model's stretch boundaries.
        const samples: number[] = [];
        if (sampleTimes && plan) {
          for (let metres = 50; metres <= t.totalDistance; metres += 50)
            samples.push(session.estimate.movingAt(metres));
        }
        rows.push([
          file.name,
          t && {
            plan: plan && {
              movingEvery50m: samples,
              moving: plan.finish.moving,
              elapsed: plan.finish.elapsed,
              arrivals: plan.waypoints.map((w: any) => w.elapsed),
              margins: [...plan.waypoints, plan.finish].map(
                (w: any) => w.margin
              )
            },
            points: t.points.length,
            surface: t.surface ?? [],
            waypoints: t.waypoints.length,
            kind: t.kind,
            hasLine: t.hasLine,
            km: t.totalDistance / 1000,
            heights: t.hasElevation,
            segments: t.segments.map((segment: unknown[]) => segment.length),
            ascent: t.ascent,
            descent: t.descent,
            kinds: t.waypoints.map((w: any) => w.kind),
            waypointKm: t.waypoints.map((w: any) =>
              w.distance === null ? null : w.distance / 1000
            )
          }
        ]);
      }
      return rows;
    }, compareSwift)
  );
  expect(results.length).toBe(paths.length);
  const plans: Record<string, unknown> = {};
  const surfaces = new Map<string, string[]>();
  paths.forEach((file, index) => {
    const [name, summary] = results[index] as [string, any];
    const message = `file=${file}`;
    expect(name, message).toBe(path.basename(file));
    const row = expected[file];
    if ('error' in row) {
      if (row.error === 'newerReader' || row.error === 'invalidCompatibility')
        expect(summary, message).toEqual({ error: row.error });
      else expect(summary, message).toBeNull();
      return;
    }
    expect(summary, message).not.toBeNull();
    plans[file] = summary.plan;
    expect(summary.points, message).toBe(row.points);
    if (row.surfaceCounts) {
      const counts: Record<string, number> = {};
      for (const kind of summary.surface)
        counts[kind] = (counts[kind] ?? 0) + 1;
      expect(counts, message).toEqual(row.surfaceCounts);
    } else {
      expect(summary.surface, message).toEqual(row.surface ?? []);
    }
    if (summary.surface.length) surfaces.set(file, summary.surface);
    expect(summary.waypoints, message).toBe(row.waypoints ?? 0);
    expect(summary.kind, message).toBe(row.kind ?? 'track');
    expect(summary.hasLine, message).toBe(row.hasLine ?? true);
    expect(summary.segments, message).toEqual(row.segments ?? [row.points]);
    expect(summary.heights, message).toBe(row.heights ?? true);
    expectClose(summary.km, row.km, { delta: Math.max(0.02, row.km * 0.005) });
    for (const key of ['kinds', 'ascent', 'descent']) {
      if (key in row) expect(summary[key], message).toEqual(row[key]);
    }
    if ('waypointKm' in row) {
      expect(summary.waypointKm.length, message).toBe(row.waypointKm.length);
      row.waypointKm.forEach((km: number | null, i: number) => {
        const actual = summary.waypointKm[i];
        if (km === null) expect(actual, message).toBeNull();
        else expectClose(actual, km, { delta: Math.max(0.02, km * 0.005) });
      });
    }
  });

  if (compareSwift) {
    // Compare the two implementations directly, without storing generated expectations.
    const directory = mkdtempSync(path.join(os.tmpdir(), 'companion-times-'));
    try {
      const report = path.join(directory, 'times.json');
      // Like Python's allow_nan=False: JSON.stringify would turn NaN into null without a word.
      writeFileSync(
        report,
        JSON.stringify(plans, (key, value) => {
          if (typeof value === 'number' && !Number.isFinite(value))
            throw new Error(`${key} is ${value}`);
          return value;
        })
      );
      execFileSync('just', ['test', '--filter', 'FixtureFilesTests'], {
        cwd: ROOT,
        env: { ...process.env, GPEEKS_COMPANION_TIMES: report },
        stdio: 'inherit'
      });
      // Reopen the files written by the Mac, with the network unavailable.
      await t.context.setOffline(true);
      for (const [file, original] of surfaces) {
        await files.setInputFiles(path.join(directory, path.basename(file)));
        const saved = await files.evaluate(async (input: HTMLInputElement) => {
          const ride = await rideTest.gpx.readGPX(input.files![0]);
          const session = new rideTest.forecast.RideSession(ride!);
          return {
            surface: ride?.surface,
            moving: session.plan?.finish.moving
          };
        });
        expect(saved.surface, file).toEqual(original);
        const plan = plans[file] as { moving: number } | null;
        if (plan) expectClose(saved.moving!, plan.moving, { delta: 0.01 });
      }
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  }
}, 600_000);

test('gpx parity text and encodings', async () => {
  for (const name of [
    'latin1',
    'utf16',
    'utf8-bom',
    'misleading-declaration',
    'comments',
    'cdata'
  ]) {
    const ride = await t.openRide(`files/${name}.gpx`);
    expect(ride.name, name).toBe('Umlauts äöü');
    const first = name === 'cdata' ? 'Café <Müller> & Co' : 'Café Müller';
    expect(
      ride.waypoints.map((w: any) => w.name),
      name
    ).toEqual([first, 'Mountain Pass']);
  }
  const ride = await t.openRide('waypoints/route-notes.gpx');
  expect(ride.notes).toContain('2.5 bar & <no> mudguards\n\n- lights charged');
  expect(ride.settings.start).toBe('2027-07-23T06:00:00+02:00');
  const names = (await t.openRide('waypoints/names.gpx')).waypoints;
  expect(names[0].name).toBe('Waypoint 1');
  expect(names[3].note).toBe('A note\nof two lines');
  expect(names[10].name).toBe('x'.repeat(300));
});

test('gpx parity xml boundaries', async () => {
  const ride = await t.openRide('files/xml-route-names.gpx');
  expect(ride.name).toBe('Example </name> text');
  expect(
    (await t.openRide('files/xml-metadata-boundaries.gpx')).settings
  ).toBeNull();
  expect(
    (await t.openRide('files/xml-height-boundaries.gpx')).maxElevation
  ).toBe(500);
  const first = (await t.openRide('files/xml-waypoint-fields.gpx'))
    .waypoints[0];
  expect(first.symbol).toBe('Food');
  for (const field of ['elevation', 'note', 'cutoff'])
    expect(first[field], field).toBeNull();
});

test('gpx parity plan', async () => {
  let ride = await t.openRide('files/settings.gpx');
  expect(ride.notes).toBe('');
  const plan = ride.settings;
  expect(plan.sport).toBe('cycling');
  expect(plan.dayNight).toBeTruthy();
  expect(
    [
      'power',
      'mass',
      'bike',
      'maxSpeed',
      'pauseMinutes',
      'fatigue',
      'offset'
    ].map((k) => plan[k])
  ).toEqual([210, 78.5, 'road', 60, 10, 2.5, -1.5]);
  const hiking = (await t.openRide('files/settings-hiking.gpx')).settings;
  expect([hiking.sport, hiking.flatSpeed, hiking.climbRate]).toEqual([
    'hiking',
    4.5,
    350
  ]);
  expect('power' in hiking).toBe(false);
  const run = await t.openRide('files/settings-running.gpx');
  expect(run.settings).toMatchObject({
    sport: 'running',
    flatSpeed: 12,
    climbRate: 500,
    pauseMinutes: 5,
    fatigue: 2,
    offset: -0.1
  });
  expect('power' in run.settings).toBe(false);
  const mixed = await t.openRide('waypoints/cutoffs-mixed-offsets.gpx');
  expect(mixed.settings.cutoff).toBe('2027-07-24T04:00:00Z');
  expect(mixed.waypoints[1].cutoff).toBe('2027-07-23T02:00:00-04:00');
  const odd = (await t.openRide('files/settings-odd.gpx')).settings;
  expect(odd.dayNight).toBeFalsy();
  expect(odd.start).toBeNull();
  expect(odd.unreadableStart).toBe('soon');
  expect(odd.power).toBeNull();
  ride = await t.openRide('waypoints/cutoffs-unreadable.gpx');
  expect(ride.settings.cutoff).toBeNull();
  expect(ride.settings.unreadableCutoff).toBe('Sat noon');
  expect(ride.waypoints.map((w: any) => w.cutoff)).toEqual([
    null,
    null,
    '2027-07-23T09:00:00+02:00'
  ]);
  expect(ride.waypoints[1].unreadableCutoff).toBe('2027-07-23T08:00:00');
  ride = await t.openRide('waypoints/cutoffs-and-stops.gpx');
  expect(ride.waypoints.map((w: any) => w.stop)).toEqual([
    null,
    2700,
    null,
    28800,
    null,
    null
  ]);
  expect(ride.legs.length).toBe(6);
  const stages = (await t.openRide('waypoints/stages.gpx')).waypoints;
  expect(stages.map((w: any) => w.endsStage)).toEqual([
    true,
    true,
    false,
    false,
    true
  ]);
});

test('gpx parity legs', async () => {
  const ride = await t.openRide('waypoints/side-panel.gpx');
  const [spring, hidden, bench, oak, summitPass, top, shop] = ride.waypoints;
  expect(ride.waypoints.length).toBe(7);
  expect(spring.note).toBe('Tap behind the chapel');
  expect(spring.stop).toBe(600);
  expect(hidden.hidden).toBeTruthy();
  expect(bench.symbol).toBe('Mystery');
  expect(oak.symbol).toBeNull();
  expect(summitPass.cutoff).toBe('2027-07-23T12:00:00+02:00');
  expect(top.kind).toBe('checkpoint');
  expect(shop.distance).toBeNull();
  const legs = ride.legs;
  // Python's round() rounds halves to even; none of these distances sits on a half.
  expect(legs.map((x: any) => Math.round(x.distance / 100) / 10)).toEqual([
    1.5, 1.5, 1, 0.8, 0.2, 10
  ]);
  expect(legs.map((x: any) => x.ascent)).toEqual([105, 105, 70, 56, 14, 350]);
  expect(legs.at(-1).descent).toBe(350);
  expectClose(
    legs.reduce((sum: number, x: any) => sum + x.distance, 0),
    ride.totalDistance
  );
  const ends = await t.openRide('waypoints/at-the-ends.gpx');
  expect(ends.legs.length).toBe(1);
  expect(ends.waypoints.length).toBe(4);
  expect(
    (await t.openRide('tracks/no-elevation.gpx')).legs[0].hasElevation
  ).toBeFalsy();
  expect((await t.openRide('tracks/standing-still.gpx')).legs).toEqual([]);
  expect((await t.openRide('tracks/noisy-flat-20km.gpx')).ascent).toBeLessThan(
    20
  );
  const off = await t.openRide('waypoints/off-track.gpx');
  expect(off.legs.length).toBe(5); // The Mac default includes the first four.
});

test('gpx parity missing heights and segment boundaries', async () => {
  // The second segment starts at the same track distance, 160 m higher.
  const ride = await t.openRide('tracks/two-segments.gpx');
  const boundary = await t.page.evaluate(async () => {
    const { currentRide: ride } = (window as any).rideTest.app;
    const { sectionStats } = (window as any).rideTest.track;
    const [a, b] = ride.segments;
    const end = a.at(-1).distance;
    return [end, b[0].distance, sectionStats(ride.points, 0, end).ascent];
  });
  expectClose(boundary[0], ride.totalDistance / 2);
  expect(boundary[0]).toBe(boundary[1]);
  expect(boundary[2]).toBe(160);
  const huge = await t.openRide('broken/huge-numbers.gpx');
  expect([huge.minElevation, huge.maxElevation]).toEqual([100, 500]);
  const partial = await t.openRide('tracks/partial-elevation.gpx');
  expectClose(partial.ascent, 400, { delta: 10 });
});

test('a stale or invalid selected distance falls back to the first visit', async () => {
  await t.page.goto(t.url);
  const result = await t.page.evaluate(() => {
    const stops = [
      'NaN',
      '-1',
      '99999',
      '2223.90',
      '3336.1',
      '0x1.a0fb333333333p+11'
    ].map(
      (d) =>
        `<wpt lat="0" lon="0.01"><extensions><g:waypoint xmlns:g="urn:gpeeks:gpx:1" distance="${d}"/></extensions></wpt>`
    );
    const ride = (window as any).rideTest.gpx.parseGPX(
      `<gpx>${stops.join('')}<trk><trkseg><trkpt lat="0" lon="0"/><trkpt lat="0" lon="0.01"/>
      <trkpt lat="0" lon="0.02"/><trkpt lat="0" lon="0.01"/></trkseg></trk></gpx>`
    );
    return ride.waypoints.map((w: any) => Math.round(w.distance));
  });
  expect(result).toEqual([1112, 1112, 1112, 1112, 1112, 1112]);
});

test('waypoint extension precedence and foreign fields', async () => {
  await t.page.goto(t.url);
  const xml = `<gpx xmlns:x="urn:gpeeks:gpx:1">
            <metadata><extensions><x:notes>inherited prefix</x:notes>
              <x:settings xmlns:x="urn:gpeeks:gpx:1" start="  " cutoff="  Friday  "/></extensions></metadata>
            <wpt lat="0" lon="0"><name>Tap · Stop 5 min</name><sym>Food</sym>
              <cmt>Stop 8 min; Cut-off 2027-01-01T04:30:00Z</cmt>
              <extensions><own:waypoint xmlns:own="urn:gpeeks:gpx:1" kind="water" stop="5"
                sym="Drinking Water" label=" · Stop 5 min" cutoff="bad" hidden="true"/></extensions>
            </wpt>
            <wpt lat="0" lon="0"><name>CAUTION</name><cmt>Stop 12 min</cmt>
              <extensions><outer><x:waypoint xmlns:x="urn:gpeeks:gpx:1" kind="shop"/></outer></extensions>
            </wpt>
            <rte><rtept lat="0" lon="0"/><rtept lat="1" lon="0"/></rte></gpx>`;
  const ride = nulls(
    await t.page.evaluate(
      async (xml) => (window as any).rideTest.gpx.parseGPX(xml),
      xml
    )
  );
  expect(ride.notes).toBe('');
  expect(ride.settings.unreadableStart).toBeNull();
  expect(ride.settings.unreadableCutoff).toBe('Friday');
  expect(ride.waypoints.length).toBe(2);
  const [tap, warning] = ride.waypoints;
  expect([tap.name, tap.symbol, tap.kind]).toEqual([
    'Tap',
    'Drinking Water',
    'water'
  ]);
  expect(tap.stop).toBe(300);
  expect(tap.hidden).toBeTruthy();
  expect(tap.cutoff).toBe('2027-01-01T04:30:00Z');
  expect([warning.stop, warning.kind]).toEqual([720, 'danger']);
});

test('gpx parity planned times', async () => {
  await t.openRide('waypoints/cutoffs-and-stops.gpx');
  const plan = nulls(
    await t.page.evaluate(
      async () => (window as any).rideTest.app.currentSession.plan
    )
  );
  expect(plan.waypoints.length).toBe(6);
  const [first, lunch, second, hotel, late, finish] = plan.waypoints;
  expect([first, second, late, finish].map((p: any) => p.state)).toEqual([
    'ok',
    'tight',
    'late',
    'ok'
  ]);
  expect(lunch.stops).toBe(0);
  expect(lunch.departure - lunch.arrival).toBe(45 * 60);
  expect(hotel.stops).toBe(45 * 60);
  expect(finish.stops).toBe((45 + 480) * 60);
  expectClose(finish.elapsed, finish.moving * (1 + 5 / 60) + finish.stops);
  expect(plan.critical.id).toBe(late.id);
  await t.openRide('waypoints/finish-cutoff.gpx');
  const deadline = nulls(
    await t.page.evaluate(
      async () => (window as any).rideTest.app.currentSession.plan.finish
    )
  );
  expectClose(deadline.margin, 36000 - deadline.elapsed, { places: 5 });
  expect(deadline.margin).toBeGreaterThan(0);
  await t.openRide('waypoints/cutoffs-without-start.gpx');
  const [planned, climb, manual] = nulls(
    await t.page.evaluate(async () => {
      const { currentSession: session } = (window as any).rideTest.app;
      const climb = session.forecast({ distance: 2000, now: 100 });
      const manual = session.forecast({ distance: 2000, now: 100, speed: 35 });
      return [session.plan.finish, climb.finish, manual.finish];
    })
  );
  expect(planned.arrival).toBeNull();
  expect(planned.elapsed).toBeGreaterThan(climb.elapsed);
  expect(climb.elapsed).toBeGreaterThan(manual.elapsed);
});
