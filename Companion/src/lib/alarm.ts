// The phone's Clock app takes a local time even for a ride planned in another zone.

/** The `shortcuts://` link that runs the GPeeks Alarm shortcut with an HH:mm time. */
export function shortcutURL(time: string) {
  return (
    'shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=' +
    encodeURIComponent(time)
  );
}

/** Local calendar fields for the wheels and the next-day label. */
export function localTime(date: Date) {
  return {
    hour: date.getHours(),
    minute: date.getMinutes(),
    day: date.getDate()
  };
}

/**
 * The next time the phone's clock shows `hour:minute`, today or tomorrow.
 * Returns null for a time skipped when summer time begins.
 */
export function nextAlarm(now: Date, hour: number, minute: number) {
  const target = new Date(now);
  target.setHours(hour, minute, 0, 0);
  if (target <= now) {
    target.setDate(target.getDate() + 1);
    target.setHours(hour, minute, 0, 0);
  }
  return target.getHours() === hour && target.getMinutes() === minute
    ? target
    : null;
}
