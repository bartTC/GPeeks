// Writes what Companion reads and works out from every file in Fixtures.
import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { nulls } from '../support/assert.ts';
import { useCompanion } from '../support/companion.ts';
import { FIXTURES } from '../support/paths.ts';
import { COMPANION_REPORT, fixtures, type Entry } from './report.ts';

const t = useCompanion();

test('writes the report', async () => {
  const paths = fixtures();
  await t.page.goto(t.url);
  await t.page.evaluate(() => {
    const files = document.createElement('input');
    files.type = 'file';
    files.multiple = true;
    document.body.append(files);
  });
  const input = t.page.locator('input[multiple]');
  await input.setInputFiles(paths.map((file) => path.join(FIXTURES, file)));
  const entries: Entry[] = nulls(
    await input.evaluate(async (input: HTMLInputElement) => {
      const { readGPX, GPXCompatibilityError } = rideTest.gpx;
      const { RideSession } = rideTest.forecast;
      const refused = {
        status: 'refused',
        sport: null,
        surface: null,
        waypoints: null,
        plan: null
      };
      const entries: any[] = [];
      for (const file of input.files!) {
        let ride;
        try {
          // TestDefaults pins the same waypoint limit for the Mac app.
          ride = await readGPX(file, { waypointLimit: 250 });
        } catch (error) {
          if (!(error instanceof GPXCompatibilityError)) throw error;
        }
        if (!ride) {
          entries.push(refused);
          continue;
        }
        const sport = ride.settings?.sport ?? 'cycling';
        // The factory values of the Mac app, which Companion does not assume for a ride.
        const settings =
          sport !== 'cycling'
            ? ride.settings
            : {
                ...ride.settings,
                power: ride.settings?.power ?? 150,
                mass: ride.settings?.mass ?? 90,
                bike: ride.settings?.bike ?? 'gravel'
              };
        const session = new RideSession({ ...ride, settings });
        const plan = session.plan;
        // Fixed distances, independent of either model's stretches: two models can
        // agree at the finish even if earlier errors cancel.
        const samples: number[] = [];
        if (plan)
          for (let metres = 50; metres <= ride.totalDistance; metres += 50)
            samples.push(session.estimate.movingAt(metres));
        entries.push({
          status: 'read',
          sport,
          surface: ride.surface ?? [],
          waypoints: ride.waypoints.map((w: any) => ({
            name: w.name,
            kind: w.kind,
            symbol: w.symbol,
            note: w.note,
            lat: w.lat,
            lon: w.lon,
            elevation: w.elevation,
            distance: w.distance,
            stop: w.stop,
            // Companion keeps the text of the file, the Mac app a date.
            cutoff: w.cutoff && Date.parse(w.cutoff) / 1000,
            unreadableCutoff: w.unreadableCutoff,
            hidden: w.hidden,
            endsStage: w.endsStage
          })),
          plan: plan && {
            movingEvery50m: samples,
            moving: plan.finish.moving,
            elapsed: plan.finish.elapsed,
            arrivals: plan.waypoints.map((w: any) => w.elapsed),
            margins: [...plan.waypoints, plan.finish].map((w: any) => w.margin)
          }
        });
      }
      return entries;
    })
  );
  expect(entries.length).toBe(paths.length);
  const files = Object.fromEntries(paths.map((file, i) => [file, entries[i]]));
  mkdirSync(path.dirname(COMPANION_REPORT), { recursive: true });
  writeFileSync(
    COMPANION_REPORT,
    // JSON.stringify would turn NaN into null without a word.
    JSON.stringify({ files }, (key, value) => {
      if (typeof value === 'number' && !Number.isFinite(value))
        throw new Error(`${key} is ${value}`);
      return value;
    })
  );
}, 120_000);
