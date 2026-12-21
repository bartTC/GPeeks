// The ride uses Unix seconds. Browser fixes and timers use milliseconds.
export const clock = {
  now: () => Date.now() / 1000,
  at(time, callback) {
    const id = setTimeout(callback, (time - clock.now()) * 1000);
    return () => clearTimeout(id);
  },
  onTick(callback) {
    const id = setInterval(callback, 15000);
    return () => clearInterval(id);
  }
};

export const locationSource = {
  secure: window.isSecureContext,
  get source() { return navigator.geolocation; },
  permission: () => navigator.permissions.query({ name: 'geolocation' })
};

export const demoRide = null;
export let preferences;
try { preferences = localStorage; } catch { /* The browser may block storage. */ }
