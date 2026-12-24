// The reactive state of the open timeline, filled by the timeline controller and
// rendered by the Timeline component.
import type { remainingMinutes } from '../lib/forecast.ts';

/**
 * The texts of one timeline row, worked out by the timeline controller.
 *
 * `index` counts from the start row, `metres` is the length of the leg that
 * ends here, and `inspect` opens the waypoint details.
 */
export interface WaypointRow {
  index: number;
  name: string;
  kind: string;
  endpoint: string;
  note: string;
  stop: string;
  metres: number;
  reached: boolean;
  label: string;
  ago: string;
  arrivalLabel: string;
  arrival: string;
  deadline: string;
  invalidCutoff: boolean;
  buffer: string;
  urgency: string;
  departure: string;
  inspect: () => void;
}

/**
 * The displayed values of the open timeline.
 *
 * Only the displayed values are reactive. Keep the route geometry, location
 * history and measured elements out of the component's state.
 */
export const timeline = $state({
  daylight: null as ReturnType<
    typeof import('../lib/daylight.ts').daylight
  > | null,
  rows: [] as WaypointRow[],
  jump: '',
  index: 1,
  glow: 0,
  passedGlow: 0,
  done: false,
  off: false,
  atStart: false,
  speed: '',
  hiddenPin: true,
  covered: 0,
  eta: '',
  minutes: null as ReturnType<typeof remainingMinutes> | null,
  label: '',
  remaining: '',
  estimate: '',
  gain: '',
  visit: '',
  warning: ''
});
