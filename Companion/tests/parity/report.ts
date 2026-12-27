/**
 * What `just gpx parity` compares: the same report written by the Mac app
 * (Tests/GPeeksTests/ParityReportTests.swift) and by Companion
 * (report.test.ts), with one entry per file in Fixtures.
 */
import path from 'node:path';
import { readdirSync } from 'node:fs';
import { APP, FIXTURES } from '../support/paths.ts';

const folder = path.join(APP, 'parity-report');
export const SWIFT_REPORT = path.join(folder, 'swift/swift.json');
/** The files the Mac app saved again, under their paths in Fixtures. */
export const SAVED = path.join(folder, 'swift/saved');
export const COMPANION_REPORT = path.join(folder, 'companion/companion.json');

export interface Report {
  files: Record<string, Entry>;
}

export interface Entry {
  /** `knownIssue`: the Mac app does not read the file as it should, see Documentation/known-issues.md. */
  status: 'read' | 'refused' | 'knownIssue';
  sport: string | null;
  surface: string[] | null;
  /** In route order, those off the track last. */
  waypoints: Place[] | null;
  /** Null without a time estimate. */
  plan: Plan | null;
}

/** Null for what the file does not say or the app could not read. */
export interface Place {
  /** With the number both apps give to a waypoint without a name. */
  name: string;
  kind: string;
  symbol: string | null;
  note: string | null;
  lat: number;
  lon: number;
  /** Metres. */
  elevation: number | null;
  /** Metres along the track, null beyond 250 m from it. */
  distance: number | null;
  /** Seconds. */
  stop: number | null;
  /** Seconds since 1970. */
  cutoff: number | null;
  /** The text of a cut-off that is no time. */
  unreadableCutoff: string | null;
  hidden: boolean;
  endsStage: boolean;
}

/** All times in seconds. */
export interface Plan {
  /** Moving time at 50 m, 100 m and so on. */
  movingEvery50m: number[];
  moving: number;
  elapsed: number;
  /** Elapsed time at each waypoint on the track. */
  arrivals: number[];
  /** Time left before the cut-off of each waypoint on the track, then of the finish. */
  margins: (number | null)[];
}

/** The fixtures by their path, without the optional large ones. */
export function fixtures(): string[] {
  return readdirSync(FIXTURES, { recursive: true, encoding: 'utf8' })
    .map((file) => file.split(path.sep).join('/'))
    .filter((file) => file.endsWith('.gpx') && !file.startsWith('large/'))
    .sort();
}
