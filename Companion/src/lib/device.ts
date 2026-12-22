// The runtime of the installable app: the real clock, the browser's location
// services and local storage. Vite resolves `#ride-runtime` to this file for
// the ordinary build and to `simulator/demo.ts` for the simulator, so both
// export the same names.

/**
 * The ride's clock, in Unix seconds.
 *
 * Browser fixes and timers use milliseconds; this converts at the edge. `at`
 * runs a callback once at a given time and `onTick` every 15 seconds, to
 * move on what depends on the clock. Both return a function that cancels.
 */
export const clock = {
  now: () => Date.now() / 1000,
  at(time: number, callback: () => void) {
    const id = setTimeout(callback, (time - clock.now()) * 1000);
    return () => clearTimeout(id);
  },
  onTick(callback: () => void) {
    const id = setInterval(callback, 15000);
    return () => clearInterval(id);
  }
};

/**
 * The browser's geolocation and permission APIs.
 *
 * `source` is read when needed and may be missing; `secure` is false over
 * plain HTTP, where browsers refuse location.
 */
export const locationSource = {
  secure: window.isSecureContext,
  get source(): Partial<Geolocation> | undefined {
    return navigator.geolocation;
  },
  permission: () => navigator.permissions.query({ name: 'geolocation' })
};

/** The simulator's controller, null here, which keeps the simulator out of this build. */
export const demoRide: typeof import('../simulator/demo.ts').demoRide | null =
  null;
/** Local storage for small settings, or undefined when the browser blocks it. */
export let preferences: Storage | undefined;
try {
  preferences = localStorage;
} catch {
  /* The browser may block storage. */
}
