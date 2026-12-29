---
summary: >-
  What Companion asks of the iPhone's Clock app when the rider requests an
  alarm, and why it cannot confirm that the alarm exists.
---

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

**Shortcuts action**

: **Input and result**

Get Dates from Input

: Interprets the time in **Shortcut Input**.

Create Alarm

: Creates one enabled, non-repeating alarm labelled **GPeeks** at that time.
Existing alarms remain in place.

Open Tab

: Opens the Alarms tab in Clock, where the actual result is visible.

## Departure and device time

A waypoint request is a request for an alarm at the end of a planned break. It
starts from the
[estimated departure](companion-timing.md#changing-a-planned-break) after that
break. Companion rounds that instant to the nearest minute and takes the hour
and minute in the device's time zone. Companion displays the departure itself in
the [offset of the planned start](companion-timing.md#cut-offs-and-time-zones).
A departure at 22:23 with an offset of UTC+02:00 therefore gives `21:23` on a
device at UTC+01:00.

Since the request carries no date, the next occurrence of that local minute must
equal the rounded departure. A waypoint request is therefore possible only for a
departure later than the current time and at most 24 hours ahead. At 21:10 a
departure at 21:23 today is 13 minutes away. A departure at 21:23 tomorrow is 24
hours and 13 minutes away and cannot be represented. A waypoint without a
planned break or without an estimated departure has no waypoint request.
Companion repeats the check when sending the request so that a departure that
has just passed cannot silently move to the next day. It then sends nothing. A
local minute skipped by a clock change has no valid target that day, and
Companion sends no request for it.

A timeline request is a request for an alarm at a time the rider chooses,
independent of any waypoint. It starts from the device time plus the **Default
alarm duration**, a setting of 5 to 120 minutes in steps of 5 with a default of
20 minutes. For less than two minutes after a timeline request, the next
timeline request for the same ride starts from the earlier target instead if it
is still in the future. Companion holds that target in memory only, so a restart
of the application discards it. The rider can change the time of either kind of
request before it is sent. Each request can create a separate alarm, so two
requests for the same time can leave two alarms.

## Confirmation and platform limits

The URL provides no result to Companion. Companion knows that the request was
handed over, but not whether the alarm exists. A missing, renamed or changed
shortcut is indistinguishable from a working one. What iOS does with a request
for a shortcut that it cannot run is unverified. The shortcut test uses the same
URL with a time ten minutes ahead and can create a real alarm. After the test
the rider can mark the shortcut as working, and Companion
[saves that mark](companion-data.md#data-on-the-device) on the device. The mark
records the rider's confirmation of the test. Companion sends requests with or
without it and cannot detect later changes to the shortcut.

Changing or removing a break does not update or cancel an alarm. Conversely, an
alarm request has no effect on a departure, cut-off or forecast. The simulator,
which replays a ride with simulated time and positions, previews the time
without sending a request. Companion has no Android integration for creating
alarms.

## Code reference

In `Companion/src/`, `lib/alarm.ts` defines the URL and resolves the next local
time. `components/WaypointDetails.svelte` checks departures,
`components/AlarmPicker.svelte` issues requests and
`components/AlarmSetup.svelte` defines the shortcut test.
