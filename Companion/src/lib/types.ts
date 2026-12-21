export interface Coordinates {
  lat: number;
  lon: number;
}
export interface TrackPoint extends Coordinates {
  elevation: number | null;
  distance: number;
}
export type PointID = number | 'start' | 'finish';
export interface Waypoint extends Coordinates {
  id: PointID;
  name: string;
  distance: number | null;
  elevation: number | null;
  kind: string;
  offset: number;
  hidden: boolean;
  note?: string | null;
  stop?: number | null;
  cutoff?: string | null;
  unreadableCutoff?: string | null;
  endsStage?: boolean;
  stageEnd?: boolean | null;
  symbol?: string | null;
  label?: string | null;
  fileTypes?: string[];
}
export type Target = Waypoint & { distance: number };
export interface RideSettings {
  start?: string | null;
  cutoff?: string | null;
  sport?: string;
  flatSpeed?: number | null;
  climbRate?: number | null;
  bike?: 'road' | 'gravel' | 'loaded' | 'mountain' | null;
  mass?: number | null;
  fatigue?: number | null;
  maxSpeed?: number | null;
  power?: number | null;
  offset?: number;
  pauseMinutes?: number | null;
  dayNight?: boolean;
  unreadableStart?: string | null;
  unreadableCutoff?: string | null;
}
export type Ride = NonNullable<ReturnType<typeof import('./gpx.ts').parseGPX>>;
