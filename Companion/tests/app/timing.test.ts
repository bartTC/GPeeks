// Independent checks for the GPX files compared with Swift by gpx.test.ts.
import { expect, test } from 'vitest';
import type { Forecast } from '../../src/lib/forecast.ts';
import { useCompanion } from '../support/companion.ts';

const t = useCompanion();

// Each nominal kilometre runs 0.009 degrees due north on a 6,371 km sphere.
const km = (6371 * Math.PI) / 20000;

async function plan(name: string): Promise<Forecast> {
  await t.openRide('timing/' + name + '.gpx');
  const result = await t.page.evaluate(() => rideTest.app.currentSession.plan);
  expect(result, name).not.toBeNull();
  return result;
}

for (const sport of ['hiking', 'running']) {
  const hike = sport === 'hiking';

  test(`gpx parity ${sport} defaults on both sides of the fastest descent`, async () => {
    const { waypoints, finish } = await plan(sport + '-grades');
    const [flat, gentle, steeper, summit, rise] = waypoints.map(
      (w) => w.moving
    );
    // Without a flat speed the defaults are 4.5 and 10 km/h.
    expect(flat).toBeCloseTo(km * (hike ? 800 : 360), 3);
    const fastest = gentle - flat;
    expect(fastest).toBeLessThan(flat);
    expect(steeper - gentle).toBeGreaterThan(fastest);
    expect(finish.moving - rise).toBeGreaterThan(flat);
    // 200 m at 300 or 600 m/h. The following 5% rise is below the limit.
    expect(summit - steeper).toBeCloseTo(hike ? 2400 : 1200, 3);
    expect(rise - summit).toBeGreaterThan(flat);
    expect(rise - summit).toBeLessThan((summit - steeper) / 2);
  });

  test(`gpx parity ${sport} applies both offsets after the ascent limit`, async () => {
    const faster = await plan(sport + '-positive-offset');
    const slower = await plan(sport + '-negative-offset');
    const climb = (p: Forecast) =>
      p.waypoints[3].moving - p.waypoints[2].moving;
    // 200 m at 200 or 400 m/h takes one hour or half an hour before correction.
    const climbingSpeed = hike ? km : 2 * km;
    expect(climb(faster)).toBeCloseTo((3600 * km) / (climbingSpeed + 0.5), 3);
    // Subtracting 1.5 km/h puts both climbs below the 0.9 km/h minimum.
    expect(climb(slower)).toBeCloseTo(4000 * km, 3);
    expect(slower.waypoints[0].moving).toBeCloseTo(
      (3600 * km) / (hike ? 3.5 : 10.5),
      3
    );
  });

  test(`gpx parity ${sport} keeps 60% of both speeds after an hour in motion`, async () => {
    const { waypoints, finish } = await plan(sport + '-fatigue');
    const [stop, base, top] = waypoints;
    expect(base.moving - stop.moving).toBeGreaterThan(stop.moving);
    expect(base.moving).toBeGreaterThan(3600);
    // At 40% loss per hour the last two legs run at the floor. The
    // climb gains 1,000 m at 180 or 360 m/h. The flat is 5 km at 3 or 6 km/h.
    expect(top.moving - base.moving).toBeCloseTo(hike ? 20000 : 10000, 3);
    expect(finish.moving - top.moving).toBeCloseTo(
      km * (hike ? 6000 : 3000),
      3
    );
    expect(finish.stops).toBe(600);
    expect(finish.elapsed).toBeCloseTo(
      finish.moving * (hike ? 1.1 : 1.2) + 600,
      3
    );
  });

  test(`gpx parity ${sport} counts each break once across midnight`, async () => {
    const { waypoints, finish } = await plan(sport + '-midnight');
    // 12 minutes plus 10%, or 6 minutes plus 20%, per kilometre.
    const leg = km * (hike ? 792 : 432);
    const [first, second] = waypoints;
    expect(first.elapsed).toBeCloseTo(leg, 3);
    expect(second.elapsed).toBeCloseTo(2 * leg + 900, 3);
    expect(finish.elapsed).toBeCloseTo(3 * leg + 1200, 3);
    // 23:40 at UTC+2 is 21:40 UTC. The deadlines are 15, 30 and 90 minutes later.
    expect(first.margin).toBeCloseTo(900 - leg, 3);
    expect(second.margin).toBeCloseTo(1800 - (2 * leg + 900), 3);
    expect(finish.margin).toBeCloseTo(5400 - (3 * leg + 1200), 3);
    expect([first.state, second.state, finish.state]).toEqual([
      'tight',
      hike ? 'late' : 'tight',
      'ok'
    ]);
  });
}
