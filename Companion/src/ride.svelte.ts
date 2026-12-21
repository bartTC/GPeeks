import type { RideSession } from './forecast.js';

class ActiveRide {
  // A new session replaces the whole GPX. Never proxy its thousands of points.
  currentSession = $state.raw<RideSession | null>(null);
  get currentRide() {
    return this.currentSession?.ride ?? null;
  }

  visibleWaypoints = $derived(this.currentRide?.waypoints.filter((p: { hidden: boolean }) => !p.hidden) ?? []);

  message = $state('');
  saved = $state(false);
  private timer?: number;

  notice(message: string, saved = false) {
    clearTimeout(this.timer);
    this.message = message;
    this.saved = saved;
    if (saved) this.timer = window.setTimeout(() => this.notice(''), 3500);
  }
}

export const ride = new ActiveRide();
