/** Messages shared by the documentation page and its same-origin simulator. */
import type { Ride } from '../lib/types.ts';

/** Unix seconds, degrees, metres, metres per second and watts. */
export interface RecordedFix {
  time: number;
  lat: number;
  lon: number;
  speed?: number;
  accuracy?: number;
  distance: number;
  watts?: number;
  heading?: number;
}

/** One recording per frame. Seeking uses elapsed seconds including gaps. */
export type ReplayCommand =
  | { type: 'recording'; route: Ride; fixes: RecordedFix[] }
  | { type: 'seek'; seconds: number }
  | { type: 'rate'; rate: number }
  | { type: 'toggle-playback' };

/** The latest processed fix and Companion's result at the replay clock. */
export interface ReplayState {
  type: 'replay-state';
  index: number;
  elapsed: number;
  playing: boolean;
  status: string;
  distance: number | null;
  offset?: number;
  target?: string;
  arrival?: string;
}
