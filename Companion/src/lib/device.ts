// The ride uses Unix seconds. Browser fixes and timers use milliseconds.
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

export const locationSource = {
  secure: window.isSecureContext,
  get source(): Partial<Geolocation> | undefined {
    return navigator.geolocation;
  },
  permission: () => navigator.permissions.query({ name: 'geolocation' })
};

export const demoRide: typeof import('../simulator/demo.ts').demoRide | null = null;
export let preferences: Storage | undefined;
try {
  preferences = localStorage;
} catch {
  /* The browser may block storage. */
}
