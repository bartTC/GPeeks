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
import { localTime, nextAlarm } from '../lib/alarm.ts';
import { offsetMinutes } from '../lib/time.ts';
import type { RideSession } from '../lib/forecast.ts';
import type { Ride } from '../lib/types.ts';
import type { Reading } from '../lib/position.ts';
import type { DisplayUnits } from '../lib/numbers.ts';
import Simulator from './Simulator.svelte';
import example from '#sample.gpx?raw';

// One isolated ride per document. Only the simulator moves its clock.
let time = Date.now() / 1000;
let offset: number | undefined;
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

/**
 * The alarm preview follows the minute shown in the simulator. A dated
 * ride uses the fixed GPX offset, independent of the device's time zone
 * and summer time. Undated rides follow the device's local calendar.
 */
export const alarmClock = {
  now: () => new Date(Math.round(time / 60) * 60000),
  onTick: clock.onTick,
  parts(date: Date) {
    if (offset == null) return localTime(date);
    const wall = new Date(date.getTime() + offset * 60000);
    return {
      hour: wall.getUTCHours(),
      minute: wall.getUTCMinutes(),
      day: wall.getUTCDate()
    };
  },
  next(now: Date, hour: number, minute: number) {
    if (offset == null) return nextAlarm(now, hour, minute);
    const wall = new Date(now.getTime() + offset * 60000);
    wall.setUTCHours(hour, minute, 0, 0);
    const target = new Date(wall.getTime() - offset * 60000);
    if (target <= now) target.setUTCDate(target.getUTCDate() + 1);
    return target;
  }
};

/** The callbacks registered by one simulated geolocation request. */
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
      const initial = reading;
      queueMicrotask(() => {
        if (reading && watches.has(watch) && initial === reading)
          deliver(watch);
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
  replay: window.frameElement?.hasAttribute('data-replay') ?? false,
  replayPlaying: false,
  async openReplay(activate: (route: Ride) => void) {
    const { connect } = await import('./replay.ts');
    connect(activate);
  },
  get playing(): boolean {
    return controls?.isPlaying() ?? demoRide.replayPlaying;
  },
  load(
    session: RideSession,
    restart: () => void,
    getUnits: () => DisplayUnits
  ) {
    if (demoRide.replay) {
      demoRide.resetClock(session.ride.settings?.start);
      restart();
      return;
    }
    // Only the simulator build mounts controls inside the timeline dialog.
    controls ??= mount(Simulator, {
      target: document.querySelector('#ride-timeline')!,
      props: { source: demoRide, getUnits }
    });
    controls.load(session, restart);
  },
  /** Sets the clock to the file's planned start, else to now. */
  resetClock(start: string | null | undefined) {
    const planned = Date.parse(start ?? '');
    offset = start ? offsetMinutes(start) : undefined;
    time = (Number.isFinite(planned) ? planned : Date.now()) / 1000;
  },
  offsetAt(seconds: number) {
    return offset ?? -new Date(seconds * 1000).getTimezoneOffset();
  },
  now: clock.now,
  file: new File([example], __SAMPLE_NAME__),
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
