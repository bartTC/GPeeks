// The shapes shared by the parser, the forecast, the GPS tracker and the views.
// Distances are metres along the track, elevations metres above sea level.

/** A position in degrees, as a GPX file gives it in `lat` and `lon`. */
export interface Coordinates {
  lat: number;
  lon: number;
}
/**
 * A recorded track or route point with its distance from the start.
 *
 * `distance` adds up the edges within each segment but not the jump between
 * two segments, so both ends of a gap share one distance. `elevation` is null
 * where the file gives none or an implausible one.
 */
export interface TrackPoint extends Coordinates {
  elevation: number | null;
  distance: number;
}
/**
 * Identifies a waypoint by its 1-based place once sorted along the route, or
 * the start and finish that the timeline and the GPS tracker add.
 */
export type PointID = number | 'start' | 'finish';
/**
 * A waypoint of the file, placed on the track.
 *
 * `distance` is the metres along the track to the nearest track point, or
 * null when the waypoint lies farther from the track than the import limit;
 * `offset` is how far it lies from that point. A hidden waypoint stays off the
 * map and the timeline, but its stop still costs time in the forecast, as on
 * the Mac. `stop` is the planned break in seconds and `cutoff` an ISO time
 * that keeps the file's offset. A cut-off that could not be read is kept as
 * text in `unreadableCutoff`, so it can be shown as invalid instead of being
 * dropped without a word.
 *
 * `label` is what GPeeks appended to the name for a device, already taken
 * off `name`. `symbol` and `fileTypes` are the file's `sym` and `type`;
 * `stageEnd` is the file's own choice and `endsStage` the effective one.
 */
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
/** A waypoint known to lie on the track, so it has a distance. */
export type Target = Waypoint & { distance: number };
/**
 * The plan of one route, as GPeeks saves it in `gpeeks:settings`.
 *
 * Only the inputs of the chosen sport's model are filled in. Start and
 * cut-off keep the offset written in the file; values that could not be read
 * are kept as `unreadableStart` and `unreadableCutoff`. `offset` is the
 * rider's speed correction in km/h, `pauseMinutes` the pause per hour of
 * moving time, and `fatigue` the power lost per hour, in per cent. The
 * Companion models only cycling; for hiking and running it needs a speed
 * from the rider.
 */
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
/**
 * A parsed GPX file as `parseGPX` returns it: its name, notes and settings,
 * and the measured track with its waypoints and legs.
 */
export type Ride = NonNullable<ReturnType<typeof import('./gpx.ts').parseGPX>>;
