# Companion design

A rider takes out the phone for a few seconds. Keep the next waypoint, the
distance left and the estimated riding time together so the rider can read them
without tapping or scrolling. Keep a tight cut-off visible beside the forecast.
Pair status colours with words or symbols. Leave space where a hand moving
unexpectedly on the bike can start a swipe without triggering an action.

Design for portrait on phones. In landscape on a touch device, show **Turn your
phone upright** over the current screen. On rotation back, reveal the same ride
and any open sheet. Leave desktop windows free to resize.

## Language and GPS messages

Show a status message only when it helps the rider decide what to do next or
judge whether to trust a value. Omit labels that merely describe what is already
visible. Keep technical explanations, implementation details and GPS logging
behaviour out of the interface. Skip “How it works” sections.

- If the map background is unavailable, keep drawing the route. Omit the “Route
  only” badge on both the dashboard and the full map. The missing background is
  visible and the label gives the rider no useful next step.
- If GPS accuracy drops, warn the rider that the position may be wrong. The dot
  can still look precise even when the rider cannot improve reception.
- If the rider can fix a problem, offer one clear action. When a setting needs
  changing, give the steps for the device in use.

Start live location when the rider opens a valid GPX. Reuse an existing
permission when changing rides and respect an explicit stop. Put detailed
location status in Settings so the dashboard card stays still. On a restored
ride, reserve “Location disabled” for a deliberate stop. Show “Enable location”
when the rider needs to grant access and “Location blocked” after a denial.
Leave location off after the finish.

Use one persistent orange striped banner above the scrolling track for GPS
issues. Keep it visible during scrolling and use one compact action when the
rider can fix the problem. Distinguish a disabled feature, blocked permission,
an unsuitable preview address and a weak or missing signal. Clear the banner
when a reliable position returns. Keep off-track distances and cut-off warnings
with the active leg.

## Typography

Design for one quick glance at a phone outdoors. Read the screen at arm’s
length. A large tap target still needs a legible label.

Use the system font and keep the root at the browser’s default text size. The
dashboard, timeline, sheets and simulator share the scale in `src/app.css`.
Inherit the surrounding size where possible. When a role needs a different size,
use one of these variables. The pixel equivalents assume a 16 px root.

| Variable | Size | At default | Examples |
| -- | -- | -- | -- |
| `--text-xs` | 0.875rem | 14 px | Time labels, day offsets, leg lengths and the start time |
| `--text-sm` | 1rem | 16 px | Margins, ride estimates, compact break durations and units |
| `--text-base` | 1.125rem | 18 px | Body text, actions, ordinary waypoint names, Start and cut-off times |
| `--text-lg` | 1.25rem | 20 px | Arrival times on the timeline and speed forecast, break input |
| `--text-xl` | 1.5rem | 24 px | Active waypoint name and note, sheet titles and waypoint detail clocks |
| `--text-2xl` | 1.75rem | 28 px | Dashboard distance, ascent and waypoint count |
| `--text-3xl` | 2.375rem | 38 px | Ride title, remaining distance and picker digits |

- Use size, weight and spacing to show what matters. Reserve smaller type for
  secondary markers such as the vertical distance labels. Keep essential
  instructions readable in muted colours in both light and dark mode.
- Give paragraphs a line height around 1.4. Align labels left and times right.
  Use tabular digits so the numbers stay aligned as the estimate changes. Give
  the difference from the previous estimate its own line.
- Keep the same reading size on compact phones. Let sentences wrap, reduce empty
  space and allow vertical scrolling. Keep controls steady as values change.
  Check long values and larger text settings for clipping.

## Reusing controls

Use the same control for the same task across screens. Reuse its shape, colours
and interaction. Introduce a new control only when the existing ones cannot
support the interaction. If a row is crowded, move the control below its label
before adding another size.

The full-size capsule used for waypoint breaks is the default. For a few short
choices beside a label, reuse the compact segmented control from **Appearance**.
It sets the smallest supported size. At the default text size, keep the track at
least 36 px high, the selected capsule at least 32 px high and the labels at
least 16 px. Each option needs a touch target of at least 44 × 44 px. Extend the
target above and below the visible capsule.

## Touch targets

- Give each action one visible control. Keep cards, map previews, row text,
  notes and empty space available for scrolling.
- Use a 44 × 44 CSS pixel target for a single icon. Centre the glyph inside it.
  Keep the target close to the visible control and clear of its neighbours.
- Size text buttons and links to their content with at least 44 pixels of
  height. Use a filled button for the main action. Keep secondary actions
  visually quieter and separate from the primary button.
- Use native buttons, links and labelled inputs. Name icon buttons for screen
  readers and keep keyboard focus visible. Activate on click so a drag can
  cancel a tap before release.

For a two-wheel picker, split the entire picker at the decimal separator or
colon. Each wheel owns its half from top to bottom, including the faded rows and
the edges of the selection bar. Let touches pass through the separator and
units. Keep the text above and below available for scrolling.

Slide every bottom sheet up from below the screen, slowing to a stop as the
background dims. Use the reverse of the closing curve and tie the backdrop
opacity to the visible fraction of the sheet. Skip the animation when the rider
prefers reduced motion.

Give every bottom sheet a centred grip above the title. The whole header,
including the title, accepts a downward drag except where a control takes the
tap. Leave the body available for scrolling and the wheels for picking values.
The close button, a tap on the backdrop and a downward swipe all slide just the
top sheet away. Carry the downward speed into the exit and accelerate until the
sheet clears the screen. A short pull springs back. With reduced motion enabled,
the sheet follows the finger and settles immediately on release. Keep the shared
thresholds and spring settings in `src/components/bottomSheet.ts`.

Open **Set average speed** in the same bottom sheet as waypoint details. Read
the preview upwards like the timeline. Put the finish at the top and the next
waypoint at the bottom. Show **Total planned breaks** on a striped row between
them only while break time remains. On the final leg show the finish once. Keep
the wheels steady as the values change. Tapping outside or closing the sheet
discards the preview. Only **Apply from here** saves the speed.

## Dashboard

Extend the dashboard background behind both Safari bars. Keep the header, ride
card and version status in the visible area.

With no ride open, centre the app icon and name above **Open GPX**. Keep the
contours faint, the settings gear at the top right and location status below the
button. Opening a file must work even when location access is blocked. Show one
ride at a time. Cancelling **Replace GPX** or choosing an invalid file leaves
the current ride in place.

Inset the loaded ride card by 40 px on each side and leave 32 px below the
header. Reduce the insets on narrow phones to keep the three stats readable. On
short screens reduce the gap above the card.

Show one decimal place below 100 km and whole kilometres from 100 km on the
dashboard. Keep the map and timeline at their usual precision. Use the largest
shared size from `--text-2xl` through `--text-base` that fits all three values
with their units and at least 6 px before each divider. Give **Waypoints** its
own row if they still do not fit or the available width falls below 16 rem.

Show **GPX Loaded** with a green check and green text on a white pill in both
themes. A 16 px inset and a 13 px pill radius follow the 29 px map corner.
Centre the track without markers. If the badge would cover it, fit the track
beside or below the badge. Keep the preview available for scrolling and leave
Apple's attribution links accessible.

The waypoint count and chevron open the list. Distance, ascent and the elevation
chart are read-only. Centre **Open timeline** within the card and **Replace
GPX** below it. Leave 16 to 26 pixels between the bottom of the card and the
start of the replacement button. On short screens, let the map shrink before
reducing space between controls.

Pin the version status above the bottom safe area. Let the dashboard scroll
independently above it. Show **You are on the latest version** in muted text.
Keep the Git revision beside it as a read-only label. Require two taps within
450 ms to force a reload. When an update is ready, highlight **Update
available** in blue and allow a single tap to install it. Keep keyboard
activation native.

## Maps, lists and settings

Use the break preview's connected dots for the waypoint list. Put the finish at
the top and the start at the bottom. Show every visible point without an
expansion step. The right column gives distance from the start. Only cut-offs
appear as times. Keep the header in view while scrolling and place off-track
points in a separate section below the route.

Keep a planned break and its waypoint in one list item with one dot. Where the
timeline places the break beside the name, the dashboard uses the top of the
same card. Reading upwards, riders see the waypoint, its striped **Planned
break** band with the duration, then the next leg. The tinted background joins
the band to the waypoint below it. Extend the background into the side margins
so names and distances keep their column edges with or without a break. Align
durations to the same right edge as distances.

Keep the timeline as the main view. Open the full-screen map over it. Float one
48 px timeline button at the top right in the same style and position as the
timeline actions. Keep the waypoint list on the dashboard. Leave out the
ellipsis. Extend the map behind both Safari bars. Keep the controls and
attribution in reach and fit the route and pins between the controls.

Show the whole route on first open. On return, keep the zoom and centre on the
rider once. Let riders pan and zoom freely after that. A coloured symbol opens
waypoint details. Match the Mac waypoint motifs on both the online and offline
maps. Mark the start with a green play symbol. Keep the waypoint symbol at the
left of the white pill, the cut-off flag and time in the middle and the stage
number in a dark circle at the right. Omit missing fields. A fine line joins the
label to its position on the route. The live position dot is passive. The
dashboard list gives access to points that overlap on the map. In the dashboard
list, only the waypoint pin opens details. Keep the name, notes, distance and
timing free for scrolling.

In Settings, align **Dark**, **Light** and **Auto** to the right of
**Appearance** in three equal segments. Directly below it, use the same width
for **Units** with two equal segments, **Metric** and **Imperial**. Mark the
selection with the same blue capsule used for waypoint breaks. Keep native radio
controls for keyboard and screen reader access. Use a native dropdown on the
right for each distance setting. Keep the text below it free for scrolling.

Write setting descriptions as direct statements. Explain what the selected value
controls and include only details that help the rider choose a value. Avoid
rhetorical questions and promotional language. For **Track distance limit**,
state when a position counts as **Off track**. Omit how the timeline displays
distances afterwards. For **Waypoint radius**, state only when the next waypoint
counts as **Reached**. For **GPS accuracy**, explain which readings the app
ignores and that it keeps the last reliable position.

## Timeline

Read the route upwards. Upcoming waypoints sit above the active leg and passed
waypoints below it. Row height follows the content. Two legs of very different
lengths can occupy the same space.

Let the timeline scroll behind both Safari toolbars. Keep the finish and start
clear of the bars at their respective scroll limits. Float one split capsule at
the top right, below the safe area and any GPS banner. When the ride has notes,
the left button opens **Ride notes** with the full filename. The ellipsis opens
**Alarm**, **Map** and **Back to dashboard** in that order. For missing, empty
or whitespace-only notes, move **Alarm** to the left button and keep **Map** and
**Back to dashboard** under the ellipsis. Keep **Settings** on the dashboard.
Give each half a 48 px target and leave the rest of the width free to scroll.
Keep the finish title clear of the capsule and the active waypoint visible when
returning to the rider.

If the ride fits on screen, share the spare height evenly between legs. Keep the
finish at the top and the start just above the bottom safe area. Centre the
estimate in the active leg. Preserve the size of the pins, text and break
stripes. Allow longer rides to scroll without compressing the rows.

Outside the active leg, leave at least 32 px between the last line of one
waypoint and the next heading or the top of the active section. Count the next
heading's top padding towards that gap. Keep the route line continuous.

### Distances and estimates

Keep the three distance readings distinct.

| Where | What the rider reads |
| -- | -- |
| Left of the line | The full length of that leg. It stays fixed as the rider moves. |
| Large number in the active leg | The remaining distance to the next waypoint. |
| Above the name in waypoint details | The waypoint type and its position relative to the rider. Before the first fix, measure from the start. |

For example, with 5.7 km left on a 26.2 km leg, the left label still reads
**26.2 km**. If a water stop is another 30.8 km beyond the next waypoint, its
details read **Water · in 36.5 km**. For remaining distances below one
kilometre, switch to metres. In imperial units, switch to feet below one mile.

Off track, label the large value **direct** and show the distance **from track**
separately. Mark approximate arrivals with **≈**. A fixed cut-off always keeps
its exact time. At a waypoint, replace the remaining distance with **Reached**
and name the next waypoint. At the finish, show **Finished!** and the total
distance.

Keep the active leg flush left and round its lower right corner even at the
start. Put leg lengths vertically between pins on the left, 16 px from the edge.
Show one decimal and the unit on the active leg. Omit the unit on other legs and
round those over 10 km or 10 mi to whole units. Hide a leg label if less than
98% of it is visible so the rider never reads a clipped number.

Give the remaining distance the largest type in the active leg. Group the
duration, speed setting and ascent beneath it in one tap target. Separate the
values on the same line with dots. On narrow screens, omit the duration icon
first, then move ascent to its own line with its icon. Show the ride average
with **Ø** in blue. Keep it steady as the terrain changes. When the file lacks
the inputs for an estimate, use the same blue tap target to ask for the average.
Keep this control in the active leg, including at a stop, and leave the header
free for the filename and alarm. Show low GPS accuracy in the location banner.

### Waypoint details and notes

The waypoint pin opens details. When the rider reaches an intermediate waypoint,
the rider pin can cover the waypoint pin. Let the name open details there too.
Elsewhere leave names free for scrolling. Keep the full note scrollable beneath
the heading in details.

Place the note directly below the waypoint name and any break, before the times.
Align it with the name and leave the timeline as the only vertical line. At the
active waypoint use the same size as the name in a lighter weight and a soft
blue. Use `--text-xl` for both the active preview and the full note in waypoint
details. Other timeline previews use `--text-base` in the muted text colour.
Show up to two lines. When the text is cut off, put a chevron on the right and
let a tap anywhere on the preview open the waypoint details. Keep vertical
swipes available for scrolling.

At the active and upcoming waypoints, show a single time beside its label. When
several values are available, group the columns on the left at their natural
widths. Put labels above the times and separate the columns with thin vertical
rules. Raise the day offset beside the clock. Give arrival the largest type in
both tables. On narrow screens, keep both clocks side by side and put the margin
on its own line. Omit missing columns. Keep **Margin** as the heading on either
side of the cut-off. Show spare time with a plus sign in green, turning orange
below 20 minutes. Show a missed cut-off with a minus sign in red, as in **−18
min**.

In waypoint details, place the arrival on the left and the cut-off on the right.
Put the day beneath each clock. Centre the margin or lateness between the times,
with a dotted line and a short vertical mark at each end. If only one time is
known, show it beside its label and omit the line.

### Breaks and alarms

A break shares its waypoint row. For upcoming waypoints centre a striped
duration beside the name, leaving the full width below for the note and times.
Keep the 36 px stripe tappable over 44 px. In the active row, include
**Planned** and the forecast departure when available. After passage, mute the
stripes and retain the duration as a plan. The actual stay may have been shorter
or longer. Tapping the stripes opens waypoint details.

In details, keep the map links behind one button beside Close. Show **Add
break** for an editable waypoint without a break. Repeat the stripes on the
editable duration once set. Offer **Undo** in details after removal. Split the
blue capsule when the planned departure can be set in Clock. Separate the
duration and alarm icon with a thin vertical line. Give the icon at least 44 ×
44 px. Centre **Planned Departure** and its time beneath the striped row. Keep
timeline notes below both columns.

Use the same bottom sheet and wheels for breaks and alarms. Keep the header and
single primary capsule visible above the safe areas as Safari's controls change
height. Leave at least 44 px of backdrop above the sheet. Scroll the content
between the header and action when space runs out.

**Planned break** uses hours and minutes with unit labels. Give the wheels 176
px when the forecast fits. Let them shrink to 144 px before scrolling the
content between the header and action. Put the waypoint name and arrival above
the heading and the remove button beside Close. Below the four presets, stripe
the proposed departure and show elapsed and remaining time at a reached
waypoint. Show the finish first in blue. Pair the muted current arrival with the
proposed arrival and put its signed margin below. Place **More stops** beside
the dotted line in each gap, aligned with the waypoint names. Expand the stops
in place over 620 ms and remove the button as the gap opens. Reset on the next
visit. Respect Reduce Motion.

**Alarm** uses a colon between the wheels. Place the clock icon and remaining
duration before Close, with **Tomorrow** below when needed. Keep the 10, 20 and
30 minute choices in a row under the wheels. Centre **Set alarm** below.

On iPhone, only **Set alarm** sends the selected time to Shortcuts. Say **Alarm
requested** because Companion cannot verify what Clock created. Changing the
alarm time leaves the planned departure and forecast intact.

### Daylight

Use the full width behind the track to show
[light along the route](../Documentation/companion-timing.md#daylight-along-the-route).
Keep the rider's chosen appearance. Continue the finish colour behind Safari's
status bar. Align the right-hand marks with the edges of twilight as the
forecast changes. Put the earlier time below the band and the later one above
it. Join the marks with dots. When space is tight, move the icon beside its
time, then omit labels that would overlap.

When a whole twilight passes during a stop, use the same 130° stripes as the
break for a 12 px band above the row. Omit both times. If the stay spans dusk
and dawn and the light is the same on departure, omit the band too.

### Rider position and scrolling

Keep the rider pin passive. Allow scrolling from the pin and pass taps through
to any waypoint underneath. Move the rider pin along the line while the estimate
stays in place. Place it as far between the two pins of its leg as the metres
ridden say, so that it moves at the pace of the ride and never jumps:

- Keep it on the start pin for the first 50 metres, then show its position along
  the leg.
- It does not stop short of the next waypoint. It reaches the pin at the
  waypoint itself and covers it, and stays in sight there.
- Past the pin it waits on it until the departure buffer is ridden, even while
  the rider moves on: a short pause the radius and the buffer explain. Running
  on past the pin at the scale of the old leg would make it fall back when the
  next leg begins at another scale.
- When the next leg begins, the rows move, and when a label at the waypoint
  takes another height, they shift. Nothing jumps: the pins, the leg lengths,
  the estimate and the highlight of the active leg glide in 0.42 s from where
  they were to their new places, and the rider glides with the pin it waited on
  to its place on the new leg. The whole timeline seems to scroll on. With
  reduced motion, everything moves at once.
- Add half the selected waypoint radius, up to 50 m, to find the outer boundary.
  Crossing it on the incoming leg restores the distance to the current waypoint.
  Crossing it on the outgoing leg advances to the next waypoint. Keep the same
  behaviour for waypoints with and without a break.
- The rider and the pin of the next waypoint turn from blue to gold together.
  The glow begins five minutes before the forecast arrival and is full at the
  waypoint radius. Time, not distance, so that gold means the same on foot and
  on a bike, and on a short leg and a long one. On a leg shorter than five
  minutes it begins with the leg. Without a forecast, the pair turn gold at the
  radius.
- They stay gold while the rider is at the waypoint. When the next leg begins,
  the rider and the waypoint left behind fade back to blue, without a blink of
  blue as the rows move.
- Let the colour follow the glow with a 0.6 s fade, so that it changes gently
  between fixes; with reduced motion, without one.

Follow the active leg until the rider scrolls away. While the rider browses
elsewhere, keep the first visible waypoint at the same offset when the active
leg changes. Restore the same scroll position when the map closes.

Hide the return button while following the rider or while the whole active leg
stays in view. Otherwise point the arrow towards the leg and label it **Back to
start** before the first fix or **Find me** during the ride. Place it 12 px
above the bottom safe area. Raise it only when the simulator dock needs the
space.

## Simulator

Keep the purple playback controls exclusive to the simulator. Let the rider drag
the pill clear of the route without activating its buttons. Keep the settings
panel beside the pill and within the safe area. Closing the panel preserves the
scroll position and playback. Hiding the page pauses playback.

## Checks

At 320 CSS pixels wide, check that **Appearance** and all three choices fit on
one line at the default text size. Test taps on the control and just outside it.
Check that dragging through a list leaves details closed. Verify a two-line ride
title, small portrait screens, Safari toolbars and Home Screen safe areas. Keep
controls reachable when content has to scroll.

With larger text, check that the leg labels, rider pin and daylight marks still
align after a note wraps. With VoiceOver, check that distances have units and a
clear reference point. Avoid announcing every change in metres or reading
decorative labels twice. With Reduce Motion on, check a change of leg while
following the rider and while reading a different waypoint.
