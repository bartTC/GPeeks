// Compares the two reports, then opens the files saved by the Mac app in Companion.
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { expect } from '@playwright/test';
import { test } from 'vitest';
import { expectClose } from '../support/assert.ts';
import { useCompanion } from '../support/companion.ts';
import { compareReports } from './compare.ts';
import {
  COMPANION_REPORT,
  SAVED,
  SWIFT_REPORT,
  fixtures,
  type Report
} from './report.ts';

const t = useCompanion();

function report(file: string): Report {
  if (!existsSync(file))
    throw new Error(
      `${file} is missing. \`just gpx parity\` writes both reports.`
    );
  return JSON.parse(readFileSync(file, 'utf8'));
}

test('both apps read and calculate the same', () => {
  const { differences, waypoints, plans, samples } = compareReports(
    report(SWIFT_REPORT),
    report(COMPANION_REPORT),
    fixtures()
  );
  if (differences.length)
    throw new Error(`The apps differ:\n${differences.join('\n')}`);
  expect(Object.keys(plans).sort()).toEqual(['cycling', 'hiking', 'running']);
  const total = Object.values(plans).reduce((sum, count) => sum + count, 0);
  console.log(
    `Compared ${waypoints} waypoints, ${total} route plans and ${samples} moving times.`
  );
});

test('Companion reads the files saved by the Mac app', async () => {
  const saved = Object.entries(report(COMPANION_REPORT).files).filter(
    ([, entry]) => entry.surface?.length
  );
  expect(saved.length).toBeGreaterThan(0);
  await t.page.goto(t.url);
  await t.page.evaluate(() => {
    const file = document.createElement('input');
    file.type = 'file';
    file.id = 'saved';
    document.body.append(file);
  });
  const input = t.page.locator('#saved');
  await t.context.setOffline(true);
  for (const [file, original] of saved) {
    await input.setInputFiles(path.join(SAVED, file));
    const ride = await input.evaluate(async (input: HTMLInputElement) => {
      const ride = await rideTest.gpx.readGPX(input.files![0]);
      const session = new rideTest.forecast.RideSession(ride!);
      return {
        surface: ride?.surface,
        moving: session.plan?.finish.moving
      };
    });
    expect(ride.surface, file).toEqual(original.surface);
    if (original.plan)
      expectClose(ride.moving!, original.plan.moving, { delta: 0.01 });
  }
  console.log(`Opened ${saved.length} files saved by the Mac app.`);
}, 120_000);
