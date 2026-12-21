import { integer } from './numbers.ts';

export function duration(seconds: number) {
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return minutes + ' min';
  return integer(Math.floor(minutes / 60)) + ' h ' + (minutes % 60) + ' min';
}

// Keep times comparable across midnight and mixed GPX offsets. GPX gives
// an offset, not a zone identifier, so use the start offset when available.
export function offsetMinutes(reference?: string | null) {
  const zone = /([+-])(\d\d):?(\d\d)$/.exec(reference ?? '');
  return zone ? (zone[1] === '-' ? -1 : 1) * (Number(zone[2]) * 60 + Number(zone[3])) : 0;
}
