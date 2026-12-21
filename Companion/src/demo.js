import { simulator } from './simulator.js';
import example from '../../Fixtures/waypoints/cutoffs-and-stops.gpx?raw';

// One isolated ride per document. Only the simulator advances its clock.
const sampleTime = Date.parse('2027-07-23T12:00:00Z') / 1000;
let time = sampleTime;
const ticks = new Set();
export const clock = {
  now: () => time,
  onTick(callback) {
    ticks.add(callback);
    return () => ticks.delete(callback);
  },
  at(deadline, callback) {
    const cancel = clock.onTick(() => {
      if (time < deadline) return;
      cancel();
      callback();
    });
    return cancel;
  }
};

let reading;
const watches = new Set();
function deliver(watch) {
  if (reading.coords) watch.success(reading);
  else watch.failure(reading);
}

export const locationSource = {
  secure: true,
  permission: async () => ({ state: 'granted' }),
  source: {
    getCurrentPosition(success, failure) {
      queueMicrotask(() => deliver({ success, failure }));
    },
    watchPosition(success, failure) {
      const watch = { success, failure };
      watches.add(watch);
      queueMicrotask(() => { if (watches.has(watch)) deliver(watch); });
      return watch;
    },
    clearWatch(watch) { watches.delete(watch); }
  }
};

export const preferences = null;
export const demoRide = {
  now: clock.now,
  file: new File([example], 'cutoffs-and-stops.gpx'),
  advance(seconds) {
    if (!Number.isFinite(seconds) || seconds < 0) throw new RangeError('Expected elapsed seconds.');
    time += seconds;
    for (const tick of ticks) tick();
  },
  fix(coords) {
    reading = { timestamp: time * 1000, coords: { accuracy: 6, ...coords } };
    for (const watch of watches) deliver(watch);
  },
  fail(code = 2) {
    reading = { code };
    for (const watch of watches) deliver(watch);
  }
};

// The controls live in the timeline, which exists only after Svelte mounts.
let load;
demoRide.load = (...args) => {
  load ??= simulator(demoRide, (ride, sample) => {
    const planned = Date.parse(ride.settings?.start);
    time = sample ? sampleTime : (Number.isFinite(planned) ? planned : Date.now()) / 1000;
  });
  load(...args);
};
