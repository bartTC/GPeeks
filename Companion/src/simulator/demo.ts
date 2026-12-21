import { mount } from 'svelte';
import type { RideSession } from '../lib/forecast.ts';
import type { Reading } from '../lib/position.ts';
import Simulator from './Simulator.svelte';
import example from '../../../Fixtures/waypoints/cutoffs-and-stops.gpx?raw';

// One isolated ride per document. Only the simulator advances its clock.
const sampleTime = Date.parse('2027-07-23T12:00:00Z') / 1000;
let time = sampleTime;
const ticks = new Set<() => void>();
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

export const preferences = null;
let controls: ReturnType<typeof Simulator> | undefined;
export const demoRide = {
  load(session: RideSession, sample: boolean, restart: () => void) {
    // Only the simulator build mounts controls inside the timeline dialog.
    controls ??= mount(Simulator, {
      target: document.querySelector('#ride-timeline')!,
      props: { source: demoRide }
    });
    controls.load(session, sample, restart);
  },
  resetClock(start: string | null | undefined, sample: boolean) {
    const planned = Date.parse(start ?? '');
    time = sample ? sampleTime : (Number.isFinite(planned) ? planned : Date.now()) / 1000;
  },
  now: clock.now,
  file: new File([example], 'cutoffs-and-stops.gpx'),
  advance(seconds: number) {
    if (!Number.isFinite(seconds) || seconds < 0) throw new RangeError('Expected elapsed seconds.');
    time += seconds;
    for (const tick of ticks) tick();
  },
  fix(coords: Omit<Reading['coords'], 'accuracy'> & { accuracy?: number }) {
    reading = { timestamp: time * 1000, coords: { accuracy: 6, ...coords } };
    for (const watch of watches) deliver(watch);
  },
  fail(code = 2) {
    reading = { code };
    for (const watch of watches) deliver(watch);
  }
};
