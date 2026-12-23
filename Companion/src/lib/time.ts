/** Format ride times, durations and cut-off margins from seconds for display. */
import { integer } from './numbers.ts';

/** A duration rounded to the minute, as "45 min" or "2 h 5 min". */
export function duration(seconds: number) {
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return minutes + ' min';
  return integer(Math.floor(minutes / 60)) + ' h ' + (minutes % 60) + ' min';
}

/** Omit zero minutes after whole hours in compact labels, keeping "0 min" on its own. */
export function shortDuration(seconds: number) {
  return duration(seconds).replace(/ 0 min$/, '');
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

/** Signed time remaining before a cut-off, rounded to the minute. */
export function signedMargin(seconds: number) {
  const sign = seconds < 0 ? '−' : seconds > 0 ? '+' : '';
  return sign + shortDuration(Math.abs(seconds));
}

/** The timeline and break editor use the same ride clock, including day offsets. */
export function timelineClock(start: string | null | undefined, base: number) {
  const shift = offsetMinutes(start);
  const minutes = (t: number) =>
    Math.round(t / 60) +
    (start ? shift : -new Date(t * 1000).getTimezoneOffset());
  const day = Math.floor(minutes(base) / 1440);
  return (seconds: number) => {
    const m = minutes(seconds);
    const days = Math.floor(m / 1440) - day;
    const stamp = new Date(m * 60000).toISOString().slice(11, 16);
    return (
      stamp +
      (days && Math.abs(days) < 100 ? (days > 0 ? ' +' : ' ') + days : '')
    );
  };
}
