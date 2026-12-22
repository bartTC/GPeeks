import { integer } from './numbers.ts';

/** A duration rounded to the minute, as "45 min" or "2 h 5 min". */
export function duration(seconds: number) {
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return minutes + ' min';
  return integer(Math.floor(minutes / 60)) + ' h ' + (minutes % 60) + ' min';
}

/**
 * The UTC offset of an ISO time in minutes, or 0 when it has none.
 *
 * GPX gives an offset, not a zone identifier. The times of a ride are shown
 * in the offset of its planned start, so they stay comparable across
 * midnight and when the file mixes offsets.
 */
export function offsetMinutes(reference?: string | null) {
  const zone = /([+-])(\d\d):?(\d\d)$/.exec(reference ?? '');
  return zone
    ? (zone[1] === '-' ? -1 : 1) * (Number(zone[2]) * 60 + Number(zone[3]))
    : 0;
}
