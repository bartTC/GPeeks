// The reactive state of the open timeline, filled by the timeline controller and
// rendered by the Timeline component.

/**
 * The texts of one timeline row, worked out by the timeline controller.
 *
 * `index` counts from the start row, `metres` is the length of the leg that
 * ends here, and `inspect` and `alarm` open the details and the alarm sheet.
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
  arrival: string;
  deadline: string;
  buffer: string;
  urgency: string;
  departure: string;
  inspect: () => void;
  alarm: () => void;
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
  near: '' as '' | 'target' | 'previous',
  resting: false,
  done: false,
  off: false,
  atStart: false,
  speed: '',
  hiddenPin: true,
  editable: false,
  label: '',
  remaining: '',
  estimate: '',
  gain: '',
  visit: '',
  warning: '',
  distance: '',
  total: '',
  time: '',
  hasDistance: false,
  hasTime: false
});
