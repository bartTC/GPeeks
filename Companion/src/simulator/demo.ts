/**
 * The runtime of the simulator build, in place of `lib/device.ts`, with the
 * same names.
 *
 * The clock stands still until the simulator moves it, location comes from
 * simulated fixes, and nothing is stored. The controls are mounted in the
 * timeline dialog when the first ride opens, and the sample GPX is part of
 * the build.
 */
import { mount } from 'svelte';
import type { RideSession } from '../lib/forecast.ts';
import type { Reading } from '../lib/position.ts';
import Simulator from './Simulator.svelte';
import example from '../../../Fixtures/waypoints/cutoffs-and-stops.gpx?raw';

// One isolated ride per document. Only the simulator advances its clock.
const sampleTime = Date.parse('2027-07-23T12:00:00Z') / 1000;
let time = sampleTime;
const ticks = new Set<() => void>();
/**
 * The simulated clock. Time moves only in the simulator's steps, so `at`
 * fires on the first tick at or after its deadline.
 */
export const clock = {
  now: () => time,
  onTick(callback: () => void) {
    ticks.add(callback);
    return () => ticks.delete(callback);
  },
  at(deadline: number, callback: () => void) {
    const cancel = clock.onTick(() => {
      if (time < deadline) return;
      cancel();
      callback();
    });
    return cancel;
  }
};

interface Watch {
  success: (fix: Reading) => void;
  failure: (error: { code: number }) => void;
}
let reading: Reading | { code: number };
const watches = new Set<Watch>();
function deliver(watch: Watch) {
  if ('coords' in reading) watch.success(reading);
  else watch.failure(reading);
}

/** A location source that always has permission and gives every watch the simulator's latest reading. */
export const locationSource = {
  secure: true,
  permission: async () => ({ state: 'granted' }),
  source: {
    getCurrentPosition(success: Watch['success'], failure: Watch['failure']) {
      queueMicrotask(() => deliver({ success, failure }));
    },
    watchPosition(success: Watch['success'], failure: Watch['failure']) {
      const watch = { success, failure };
      watches.add(watch);
      queueMicrotask(() => {
        if (watches.has(watch)) deliver(watch);
      });
      return watch;
    },
    clearWatch(watch: Watch) {
      watches.delete(watch);
    }
  }
};

/** No storage: the simulator always starts afresh. */
export const preferences = null;
let controls: ReturnType<typeof Simulator> | undefined;
/** The simulator's control over the clock and the fixes, for its controls and for `ride.svelte.ts`. */
export const demoRide = {
  load(session: RideSession, sample: boolean, restart: () => void) {
    // Only the simulator build mounts controls inside the timeline dialog.
    controls ??= mount(Simulator, {
      target: document.querySelector('#ride-timeline')!,
      props: { source: demoRide }
    });
    controls.load(session, sample, restart);
  },
  /** Sets the clock to the sample's fixed noon (UTC), else to the file's planned start, else to now. */
  resetClock(start: string | null | undefined, sample: boolean) {
    const planned = Date.parse(start ?? '');
    time = sample
      ? sampleTime
      : (Number.isFinite(planned) ? planned : Date.now()) / 1000;
  },
  now: clock.now,
  file: new File([example], 'cutoffs-and-stops.gpx'),
  /** Moves the clock on and runs every timer. */
  advance(seconds: number) {
    if (!Number.isFinite(seconds) || seconds < 0)
      throw new RangeError('Expected elapsed seconds.');
    time += seconds;
    for (const tick of ticks) tick();
  },
  /** Sets the clock to a Unix time, also an earlier one, and runs every timer. */
  setTime(seconds: number) {
    if (!Number.isFinite(seconds)) throw new RangeError('Expected a time.');
    time = seconds;
    for (const tick of ticks) tick();
  },
  /** Gives every watch a fix at the simulated time, 6 m accurate unless given. */
  fix(coords: Omit<Reading['coords'], 'accuracy'> & { accuracy?: number }) {
    reading = { timestamp: time * 1000, coords: { accuracy: 6, ...coords } };
    for (const watch of watches) deliver(watch);
  },
  /** Gives every watch a location error, by default "position unavailable". */
  fail(code = 2) {
    reading = { code };
    for (const watch of watches) deliver(watch);
  }
};
