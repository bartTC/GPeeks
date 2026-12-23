# Alarm requests and iPhone shortcuts

An alarm is a request to the iPhone's Clock app through Apple Shortcuts.
Companion calculates the time. A shortcut named **GPeeks Alarm** creates the
alarm. Once created, the alarm belongs to Clock and has no link back to the ride
or its [planned breaks](companion-timing.md).

## Time passed to Shortcuts

The request carries one value, a local time in 24-hour `HH:mm` format. For 22:23
the complete URL is

```text
shortcuts://run-shortcut?name=GPeeks%20Alarm&input=text&text=22%3A23
```

The URL contains no date, UTC offset, waypoint name or coordinates. The shortcut
on the device determines what happens to the text. Companion expects three
actions in order.

| Shortcuts action     | Input and result                                                                                            |
| -------------------- | ----------------------------------------------------------------------------------------------------------- |
| Get Dates from Input | Interprets the time in **Shortcut Input**.                                                                  |
| Create Alarm         | Creates one enabled, non-repeating alarm labelled **GPeeks** at that time. Existing alarms remain in place. |
| Open Tab             | Opens the Alarms tab in Clock, where the actual result is visible.                                          |

## Departure and device time

A waypoint request starts from the estimated departure after a planned stop.
Companion rounds that instant to the nearest minute and takes the hour and
minute in the device's time zone. A departure at 22:23 with an offset of
UTC+02:00 therefore gives `21:23` on a device at UTC+01:00.

Since the request carries no date, the next occurrence of that local minute must
equal the rounded departure. At 21:10 a departure at 21:23 today is 13 minutes
away. A departure at 21:23 tomorrow cannot be represented yet. Companion repeats
the check when sending the request so that a departure that has just passed
cannot silently move to the next day. A local minute skipped by a clock change
has no valid target that day.

A timeline request starts from the device time plus a configurable duration,
initially 20 minutes. For less than two minutes after a timeline request, the
same session reuses that target if it is still in the future. Each request can
create a separate alarm.

## Confirmation and platform limits

The URL provides no result to Companion. **Alarm requested** records the
handoff. The shortcut test uses the same URL with a time ten minutes ahead and
can create a real alarm. The saved readiness flag records the rider's
confirmation of the test. It cannot detect later changes to the shortcut.

Changing or removing a break does not update or cancel an alarm. Conversely, an
alarm request has no effect on a departure, cut-off or forecast. The simulator
previews the time without sending the ride alarm. Companion has no Android
integration for creating alarms.

## Code reference

In `Companion/src/`, `lib/alarm.ts` defines the URL and resolves the next local
time. `components/WaypointDetails.svelte` checks departures,
`components/AlarmPicker.svelte` issues requests and
`components/AlarmSetup.svelte` defines the shortcut test.
