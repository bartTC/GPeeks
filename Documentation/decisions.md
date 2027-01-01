---
summary: >-
  Why GPeeks for Mac and Companion work as they do, and what each design
  decision means for people who plan, follow or share routes.
---

# Decisions

This page explains the design decisions behind GPeeks for Mac and Companion.
Each section describes the problem, why one approach was chosen over another and
what that choice means for people who plan, follow or share routes.

<!--
Each level-two heading starts one decision. Put the product on the next
paragraph in bold (Mac, Companion or Mac & Companion). For a decision with
a known limitation, put a unique decision marker below the product and
repeat both in the matching section of known-issues.md. Link the sections
in both directions. Keep the rationale here and the consequences there.
Website/tests/build/decisions.test.ts checks
the markers, products and links with just website test fast decisions.test.ts.
-->

## Stop duration cannot predict recovery

**Mac & Companion**

<!-- decision: overnight-recovery -->

Resetting fatigue at midnight would restore power even during a continuous ride.
Using the length of a stop would treat eight hours waiting for repairs like
eight hours of sleep. Both apps therefore carry fatigue forward based on moving
time since the start of the route.

A plan could specify how much fatigue the athlete expects to lose at a
particular stop. The file records only the duration, and GPS readings cannot
establish recovery. Carrying fatigue forward can make both apps
[overestimate the time needed after sleep](known-issues.md#time-estimate).

## A waypoint belongs to one pass

**Mac & Companion**

<!-- decision: waypoint-pass -->

A GPX waypoint gives a location. Where the route visits it twice, the
coordinates alone cannot identify the intended visit. A
[selected position](file-format.md#a-selected-position-along-the-track), the
distance along the track stored with the waypoint, preserves the choice. Without
one, both apps use the nearest recorded track point and keep the first on a tie.
This gives a single place for the stop and cut-off without counting the same
stop on every pass. The [planned stop](known-issues.md#repeated-roads) can fall
on the wrong visit even when live GPS readings distinguish the two passes.

## Keeping hidden waypoints off GPS displays

**Mac & Companion**

<!-- decision: hidden-waypoints -->

GPS devices can display every waypoint and ignore a visibility flag. Unless
Include hidden waypoints is on for the route
([`includehidden`](file-format.md#the-settings-of-the-route)), the Mac stores
hidden waypoints separately in the file's metadata. Both apps can still account
for a stop there without adding a visible waypoint. A program that discards
extensions can
[remove both the waypoint and its planned stop](known-issues.md#waypoints-and-the-file).

## A route is written for one device

**Mac**

GPS devices do not agree on waypoint types. The Hammerhead Dashboard shows a
waypoint only with one of
[its own types](hammerhead-karoo.md#types-and-symbols). A setting of the app
would rewrite every route on its next save, including one prepared for another
device. The device is therefore part of the route and saved
[in the GPX](file-format.md#the-settings-of-the-route).

Choosing another device changes only the fields that other programs read. The
plan stays in GPeeks' own fields, the `gpeeks:` extensions of the
[file format](file-format.md), so a file written for one device opens as the
same plan when it is written for another. Export for Device writes a copy for
the chosen device and leaves the open route as it is. The copy never replaces a
file that is open.

## Reproducing a plan on another device

**Mac & Companion**

The same file needs to give the same plan on another device. Keeping the sport
and athlete settings only in local preferences would make the estimate depend on
the last route opened there. Saving the [settings in the GPX](file-format.md)
lets the Mac reopen a plan without a separate route database. Only an attribute
that the file leaves out, or sets outside its range, falls back to the app's
last value for that sport
([the settings of the route](file-format.md#the-settings-of-the-route)).
Companion can reproduce it offline and keep
[progress and local changes](companion-data.md) on the device.

The cost is that the settings travel with the file. Whoever receives the GPX can
read the weight and power it was planned with, and sees the sender's estimate
until they enter their own settings.

## Surface matches travel with the plan

**Mac & Companion**

<!-- decision: saved-surface -->

Companion needs to reproduce the Mac estimate offline without downloading
regional maps. Saving the
[surface along the route](file-format.md#saved-surface) in the GPX lets both
apps use the same ground conditions even if one device has newer maps. Reversing
a loop leaves its length and endpoints unchanged but puts the surfaces in the
opposite order. Both apps therefore check the points of the track in order
before using the saved matches. GPeeks reverses the saved matches together with
the track. After another program has reversed the track, the check fails and the
route opens without saved surface.

Saving the result also preserves any errors in it. Without a usable match, the
[two estimates can differ](known-issues.md#surface).

## Route notes preserve the original description

**Mac & Companion**

An event organiser may already have described the course in the GPX `<desc>`
element. Reusing it for the athlete's notes would overwrite that description and
could display personal notes as the course description in another program. Both
apps read the notes separately from `gpeeks:notes`. Anyone with the file can
still read them.

## Compatibility depends on the plan in the file

**Mac & Companion**

Rejecting every file saved by a newer release would block plans that older
versions can still use. Allowing every save could erase settings that an older
version does not understand.

The file therefore records
[separate requirements for reading and writing](file-format.md#file-compatibility).
The Mac can open a plan read-only when saving would risk data loss. Companion
only needs to read it. A plan that needs a higher reader level than the app
supports, or whose declaration is invalid, is not opened, and both apps keep the
current route open.

## Moving speed needs a plan or a manual average

**Companion**

<!-- decision: moving-average -->

Track timestamps can describe a previous ride with its own stops. Two live
positions taken hours apart also give no reliable split between moving and
stopped time. Using the elapsed time as riding time would count those stops
again when applying the planned stops. A file without the
[inputs of the speed model](companion-speed.md#files-without-an-estimate)
therefore gives no moving average, and Companion forecasts no times until the
rider enters one. Companion keeps the
[moving average](known-issues.md#missing-moving-speed) fixed until the rider
changes it.

## Confirmed waypoint passages are final

**Companion**

<!-- decision: confirmed-passages -->

Riding back to a passed waypoint should neither reopen the stop nor add it to
the forecast twice. Companion keeps the last confirmed passage even if a later
position falls on an earlier leg. This preserves the order of stops at the cost
of
[underestimating the distance after a turn back](known-issues.md#backtracking).

## Route privacy in surface and supply searches

**Mac**

GPeeks keeps the route private when looking up surfaces and places of supply.
Sending the track to a search service would reveal the planned route, including
where the athlete starts and finishes.

The Mac searches regional OpenStreetMap files locally.
[Geofabrik](external-services.md#geofabrik-download-server) sees which regions
the Mac requests. The track coordinates stay on the Mac. This costs bandwidth
and disk space even when a route crosses only a corner of a region, so GPeeks
asks before downloading the files.

## Avoiding false opening times

**Mac**

Outdated hours in OpenStreetMap can hide the only shop on a long stretch. GPeeks
keeps every matching [supply suggestion](supply.md) in the search and the gap
calculation. The athlete still needs to check whether a stop will be open.

A rider relying on a shop for supplies may have no alternative if it is closed.
Applying a weekday schedule while ignoring a seasonal restriction could send the
rider to a closed shop. GPeeks treats the whole schedule as unknown when it
encounters a restriction it cannot parse.

Public holidays are a [known exception](supply.md#opening-hours). GPeeks lacks a
local holiday calendar and does not read a rule such as `PH off`. On a holiday a
place therefore counts as open with its weekday hours, even where the shop is
closed.

## Update checks keep file details private

**Mac**

A newer release can still lack the reader or writer level a plan needs. The
reader level is the least a release must support to understand the plan; the
writer level is the least it must support to keep the plan through an edit
([file compatibility](file-format.md#file-compatibility)). The Mac downloads the
same [update information](external-services.md#software-updates) as every other
installation and compares the requirements locally. The website never receives
the file name, coordinates or required levels.

This keeps file compatibility checks available offline. An update notification
leaves the choice of downloading and installing the release to the user.

## Preserving GPX data from other programs

**Mac**

Adding a planned stop should preserve the original track and data such as sensor
readings from a bike computer. Rebuilding the file from the fields GPeeks
understands could discard those readings or round coordinates. GPeeks
[edits the original file text](reading-and-writing-gpx.md#why-the-file-is-not-written-with-a-parser)
so unfamiliar data can survive a save.

The cost is that GPeeks never tidies a file. Whatever another program wrote
stays in it, including data no device needs, and is passed on with every copy.

## A failed save must leave the plan open

**Mac**

Closing a window while a save is still running could discard edits if the write
fails. Waiting for every automatic save would interrupt work on large files.
[Automatic saves](architecture.md#from-a-file-to-the-window) therefore run in
the background. Later edits remain unsaved until a write includes them.

An explicit save or discard waits for any active write to finish. This can delay
closing the window, but a failed save leaves the athlete able to retry.

## Assistants work on the open plan

**Mac**

An assistant needs the same estimates and unsaved edits as the athlete. Reading
the GPX from disk would miss recent changes. Exporting calculated values to a
second file would leave two copies to keep in sync.

The [assistant](mcp-server.md#how-it-works) therefore works on the open plan.
The app must be running with Enable MCP server switched on, but edits appear
immediately and can be undone. A
[route report](mcp-server.md#a-report-on-a-route) uses the same calculations,
although the assistant can still copy a figure incorrectly.

## Route pictures are drawn independently of the window

**Mac**

Framing a climb for a report should leave the athlete's view of the route in
place. A screenshot would depend on the size and visibility of the window.
GPeeks draws the [map or elevation profile](mcp-server.md#a-picture) separately
at a fixed size. A report can show the full climb even when the window is small,
without requiring permission to record the screen.

## Display changes have the same effect in reports and on screen

**Mac**

A picture of a climb can omit its flag if climb flags are hidden. Overrides that
apply only to an exported picture would leave the same climb without its flag
when the assistant shows it in the window.

An assistant therefore uses the same
[display settings](mcp-server.md#what-the-window-draws) for both. A change made
for a picture stays in effect across windows until the assistant or the athlete
restores the earlier settings. Units and climb thresholds stay under the
athlete's control because they change the meaning of the figures.
