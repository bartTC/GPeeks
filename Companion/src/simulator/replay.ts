/** Replay a recording on the real tracker, with no synthetic route positions. */
import { tick } from 'svelte';
import {
  currentPosition,
  positionEvents,
  setActiveRide
} from '../state/location.svelte.ts';
import { timelineClock } from '../lib/time.ts';
import type { Ride } from '../lib/types.ts';
import { demoRide } from './demo.ts';
import type { RecordedFix, ReplayCommand, ReplayState } from './recording.ts';

/** Only the embedding documentation page can supply the ride and control time. */
export function connect(activate: (route: Ride) => void) {
  let fixes: RecordedFix[] = [];
  let index = -1;
  let rate = 60;
  let last = 0;
  let frame = 0;
  let destination = 0;

  function report() {
    const gps = currentPosition;
    if (!gps || index < 0) return;
    const { status, distance, offset, target, at } = gps.state;
    const now = demoRide.now();
    const format = timelineClock(gps.session.ride.settings?.start, now);
    const forecast = gps.forecast();
    const next = forecast?.next;
    const message: ReplayState = {
      type: 'replay-state',
      index,
      playing: demoRide.replayPlaying,
      elapsed: now - fixes[0].time,
      status,
      distance,
      offset,
      target: at ? gps.targets[gps.index + 1]?.name : target?.name,
      arrival:
        next?.arrival == null
          ? undefined
          : (forecast?.approximate ? '≈ ' : '') + format(next.arrival)
    };
    window.parent.postMessage(message, location.origin);
  }

  function run() {
    if (document.hidden) return;
    const gps = currentPosition!;
    const start = performance.now();
    const end = fixes.at(-1)!.time;
    if (demoRide.replayPlaying) {
      // Match the simulator's refresh interval while keeping long seeks responsive.
      if (start - last < 120 && destination === demoRide.now()) {
        frame = requestAnimationFrame(run);
        return;
      }
      destination = Math.min(end, destination + ((start - last) * rate) / 1000);
      last = start;
    }
    // Process every fix in order, even during a long seek. Only the last one
    // of a batch needs a UI refresh. Yield between batches to keep Reset and
    // a second seek responsive on long tracks.
    while (index + 1 < fixes.length && fixes[index + 1].time <= destination) {
      const { time, lat, lon, speed, heading, accuracy = 6 } = fixes[++index];
      const coords = {
        latitude: lat,
        longitude: lon,
        speed,
        heading,
        accuracy
      };
      const more =
        index + 1 < fixes.length && fixes[index + 1].time <= destination;
      if (more && performance.now() - start < 12) {
        gps.update({ timestamp: time * 1000, coords }, time);
        continue;
      }
      demoRide.setTime(time);
      demoRide.fix(coords);
      if (more) {
        frame = requestAnimationFrame(run);
        return;
      }
    }
    // During a recording gap the watch gets no new fix. Its usual expiry
    // timer decides when the last location becomes stale.
    if (demoRide.now() !== destination) demoRide.setTime(destination);
    if (destination >= end) demoRide.replayPlaying = false;
    report();
    if (demoRide.replayPlaying) frame = requestAnimationFrame(run);
  }

  function seek(seconds: number) {
    cancelAnimationFrame(frame);
    demoRide.replayPlaying = false;
    destination = Math.min(
      fixes.at(-1)!.time,
      fixes[0].time + Math.max(0, seconds)
    );
    if (index >= 0 && destination < demoRide.now()) {
      // Waypoint visits depend on the approach, including at crossings.
      const { session } = currentPosition!;
      session.trail.length = 0;
      setActiveRide(session, undefined, () => {});
      index = -1;
    }
    run();
  }

  window.addEventListener(
    'message',
    async (event: MessageEvent<ReplayCommand>) => {
      if (event.origin !== location.origin || event.source !== window.parent)
        return;
      const data = event.data;
      if (data?.type === 'recording' && !fixes.length) {
        fixes = data.fixes;
        activate(data.route);
        seek(0);
        await tick();
        document.querySelector<HTMLButtonElement>('#timeline')?.click();
        // Speed and break edits in the phone change arrivals while stationary.
        positionEvents.addEventListener('change', () => {
          if (!demoRide.replayPlaying) queueMicrotask(report);
        });
        document.addEventListener('close', report, true);
      } else if (
        data?.type === 'rate' &&
        [1, 60, 300, 1000].includes(data.rate)
      )
        rate = data.rate;
      else if (
        fixes.length &&
        data?.type === 'seek' &&
        Number.isFinite(data.seconds)
      )
        seek(data.seconds);
      else if (fixes.length && data?.type === 'toggle-playback') {
        cancelAnimationFrame(frame);
        if (demoRide.replayPlaying) {
          // A long batch may still have fixes waiting. Resume at the last
          // processed fix without counting the time spent paused.
          demoRide.replayPlaying = false;
          destination = demoRide.now();
        } else if (demoRide.now() < fixes.at(-1)!.time) {
          demoRide.replayPlaying = true;
          last = performance.now();
          frame = requestAnimationFrame(run);
        }
        report();
      }
    }
  );
  document.addEventListener('visibilitychange', () => {
    if (!fixes.length) return;
    cancelAnimationFrame(frame);
    if (document.hidden) {
      demoRide.replayPlaying = false;
      report();
    } else frame = requestAnimationFrame(run);
  });
  window.parent.postMessage({ type: 'replay-ready' }, location.origin);
}
