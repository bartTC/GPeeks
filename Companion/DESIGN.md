# The design of GPeeks Companion

Use this guide when deciding what a rider should see, where a gesture should
work or how a changing estimate should behave. The
[simulator](README.md#simulator) lets you try those decisions on a moving ride.
Keep shared styles in `src/app.css` and record the reason for a screen's special
behaviour here.

**Contents**

1. [Principles](#principles) · [Design goals](#design-goals),
   [designing for a glance](#designing-for-a-glance) and
   [what goes where](#what-goes-where)
2. [Foundations](#foundations) · [Colour](#colour), [type](#typography),
   [layout](#spacing-and-layout), [units](#numbers-and-units) and
   [motion](#motion)
3. [Interaction patterns](#interaction-patterns) ·
   [Gestures](#touch-targets-and-gestures), [sheets](#bottom-sheets),
   [pickers](#wheels-and-pickers) and [warnings](#status-messages-and-warnings)
4. [Screens](#screens) · [Dashboard](#dashboard), [timeline](#timeline),
   [map](#map), [waypoints](#waypoint-list), [speed](#speed-editor),
   [breaks](#break-editor), [alarms](#alarm), [settings](#settings) and
   [simulator](#simulator)
5. [Implementation](#implementation) · [Files](#file-structure),
   [styling](#styling-conventions), [adding a control](#adding-a-control) and
   [adding a screen](#adding-a-screen)
6. [Checks](#checks) · [Screen sizes](#screen-sizes-and-orientation),
   [appearance](#light-and-dark-appearance),
   [accessibility](#accessibility-checks), [touch](#touch-and-scrolling) and
   [ride scenarios](#ride-scenarios)

## Principles

### Design goals

Help a rider decide what to do next. On the approach to a water stop, show how
far away it is. On arrival, help the rider judge whether there is time for lunch
before the next cut-off. After an hour with the phone in a pocket, the rider
should be able to find the active leg at a glance.

### Content and language

Use short English labels that name the value or action. Keep the rider's
waypoint names and notes in their original language. Distinguish what the file
says, what the phone has measured and what Companion forecasts. Use **Planned
break** for the rider's intention and **Arrival** for an estimate.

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

### Designing for a glance

A rider takes out the phone for a few seconds. Keep the next waypoint, the
distance left and the estimated riding time together so the rider can read them
without tapping or scrolling. Keep a tight cut-off visible beside the forecast.
Pair status colours with words or symbols. Leave space where a hand moving
unexpectedly on the bike can start a swipe without triggering an action.

As GPS readings arrive, move the rider pin and keep the estimate in a
predictable place. Put the reasoning behind an estimate in the
[technical reference](../Documentation/companion.md).

### Consistency and specialised interfaces

Use the same control for the same task across screens. Reuse its shape, colours
and interaction. Introduce a new control only when the existing ones cannot
support the interaction. If a row is crowded, move the control below its label
before adding another size.

Choose the layout for the decision. A list gives an overview of the whole route.
The timeline gives the current leg more room and moves a pin through it. The map
shows where the waypoint lies. All three views open the same details, so the
rider can edit a break in the same way from each one.

### What goes where

| Place                                                     | Rider's question                             | What to show                                                                  |
| --------------------------------------------------------- | -------------------------------------------- | ----------------------------------------------------------------------------- |
| [Dashboard](#dashboard)                                   | Is this the ride I meant to open?            | The route outline, title, totals and access to the timeline.                  |
| [Timeline](#timeline)                                     | What comes next and how much time do I have? | The active leg, the next waypoint and its forecast.                           |
| [Ride overview](#ride-overview)                           | How much time do I need to finish?           | Route progress, the finish forecast and the minutes each part adds.           |
| [Map](#map)                                               | Where is this point on the route?            | The route, pins, the rider's position when available and room to pan.         |
| [Waypoint list](#waypoint-list)                           | Where are the stops in my plan?              | Every visible waypoint, distance from the start, cut-offs and planned breaks. |
| [Waypoint details](#waypoint-details)                     | What do I need to know about this stop?      | The full note, times, map links and available break actions.                  |
| [Speed](#speed-editor) and [break](#break-editor) editors | What would this change cost me?              | A preview of the affected arrivals before applying the change.                |
| [Alarm](#alarm)                                           | When should Clock alert me?                  | The selected time on the device clock and the interval until it.              |
| [Settings](#settings)                                     | What should the phone remember across rides? | Appearance, units, location preferences and alarm defaults.                   |

## Foundations

### Colour

Use the following pairs from `src/app.css`. **Auto** follows the system.
**Light** and **Dark** let the rider override it. The time of day along the
route has its own [daylight layer](#daylight).

| Variable        | Light     | Dark      | Role                                                  |
| --------------- | --------- | --------- | ----------------------------------------------------- |
| `--paper`       | `#fff`    | `#161719` | Page and sheet background                             |
| `--ink`         | `#121419` | `#fafafa` | Primary text and numbers                              |
| `--muted`       | `#606873` | `#b6bec7` | Secondary labels and passed waypoints                 |
| `--line`        | `#dce1e6` | `#454950` | Separators and connections between stops              |
| `--wash`        | `#f2f4f7` | `#25262b` | Quiet backgrounds such as the close button in a sheet |
| `--blue`        | `#0067db` | `#61afff` | Active leg, selections and actions                    |
| `--green`       | `#13734a` | `#70dfa9` | Confirmation and spare time                           |
| `--orange`      | `#aa4605` | `#ffaf68` | Off track, uncertain GPS and tight margins            |
| `--destructive` | `#c52a36` | `#ff818b` | Removal and missed cut-offs                           |

Reserve the gold gradient for
[approaching a waypoint](#rider-position-and-movement). At full strength it runs
from `#f1b33c` to `#bd7105` in light mode and from `#ffe39a` to `#ffba37` in
dark mode. Keep the two pins in sync. A rider can be close to the waypoint and
late at the same time. The signed margin must remain readable independently of
the pin colour.

### Typography

Design for one quick glance at a phone outdoors. Read the screen at arm’s
length. A large tap target still needs a legible label.

Use Mona Sans, which Companion brings along, so that text is equally wide on
every device. Its digits of equal width have a slashed zero, the others do not.
`body` therefore sets `tabular-nums` for all text. Do not set another font or
digit style in a component.

Keep the root at the browser’s default text size. The dashboard, timeline,
sheets and simulator share the scale in `src/app.css`. Inherit the surrounding
size where possible. When a role needs a different size, use one of these
variables. The pixel equivalents assume a 16 px root.

| Variable      | Size     | At default | Examples                                                               |
| ------------- | -------- | ---------- | ---------------------------------------------------------------------- |
| `--text-xs`   | 0.875rem | 14 px      | Time labels, day offsets, leg lengths and the start time               |
| `--text-sm`   | 1rem     | 16 px      | Margins, ride estimates, compact break durations and units             |
| `--text-base` | 1.125rem | 18 px      | Body text, actions, ordinary waypoint names, Start and cut-off times   |
| `--text-lg`   | 1.25rem  | 20 px      | Arrival times on the timeline and speed forecast, break input          |
| `--text-xl`   | 1.5rem   | 24 px      | Active waypoint name and note, sheet titles and waypoint detail clocks |
| `--text-2xl`  | 1.75rem  | 28 px      | Dashboard distance, ascent and waypoint count                          |
| `--text-3xl`  | 2.375rem | 38 px      | Ride title, remaining distance and picker digits                       |

- Use size, weight and spacing to show what matters. Reserve smaller type for
  secondary markers such as the vertical distance labels. Keep essential
  instructions readable in muted colours in both light and dark mode.
- Give paragraphs a line height around 1.4. Align labels left and times right.
  Tabular digits keep the numbers aligned as the estimate changes. Give the
  difference from the previous estimate its own line.
- Keep the same reading size on compact phones. Let sentences wrap, reduce empty
  space and allow vertical scrolling. Keep controls steady as values change.
  Check long values and larger text settings for clipping.

### Spacing and layout

Design for portrait on phones. In landscape on a touch device, show **Turn your
phone upright** over the current screen. On rotation back, reveal the same ride
and any open sheet. Leave desktop windows free to resize.

Use the visible space between the phone's safe areas for actions. Backgrounds
can extend behind the browser bars. Keep content clear of the bars at both
scroll limits. When height runs short, reduce unused space first, then let
content scroll. When width runs short, wrap a label or move a value onto a
second line before reducing the type size.

| Element               | Starting size         | What to preserve                                     |
| --------------------- | --------------------- | ---------------------------------------------------- |
| Single icon           | 44 × 44 CSS px        | The whole tap area, including space around the glyph |
| Floating action       | 48 × 48 CSS px        | One target per action on the timeline and map        |
| Main dashboard action | 54 px minimum height  | A readable verb and space to either side             |
| Sheet body            | 1.25 rem side padding | Alignment with the title                             |
| Bottom sheet          | Up to 520 px wide     | A visible backdrop and a reachable close button      |

### Shapes

Use a circle for a single icon and a capsule for a short action or a selection.
Keep a shared outline around related choices and make their separate targets
clear. The main dashboard action has an 18 px corner radius. A bottom sheet
meets the lower edge with square corners and rounds the top two corners by 24
px.

Use connected dots to show stop order. In the timeline, keep the line continuous
through the waypoints. The 130° hatching on a planned break uses a 2 px stripe
in each 8 px repeat. The [daylight band](#daylight) uses the same pattern when
time passes at a standstill.

### Icons and symbols

Keep a waypoint recognisable between the Mac, the phone map and the list. Use
the same motif for the same kind of stop, even when its surrounding shape
changes. Place a flag beside a cut-off and a clock beside an alarm. A chevron on
a note indicates more text or a link or image in the full note. Keep decorative
symbols out of the reading order.

### Numbers and units

Keep the unit beside its value. Use the phone's number formatting and the
selected units consistently in the editor and its preview. For example, after
switching to imperial units, an unchanged speed should reopen at the same
displayed tenth of a mile per hour. See [Display units](README.md#display-units)
for conversion and rounding.

Separate a clock time from a duration. **14:30** identifies an instant on a
particular day. **30 min** describes a stay. Show the day when a forecast
crosses midnight. Preserve the sign and unit of a margin at every text size.

### Motion

Movement helps the rider keep track of the same point through a change. Use a
transition for a change of position or state. Let a routine update to a number
leave the rest of the screen still.

| Change                                          | Timing                                              | With Reduce Motion                             |
| ----------------------------------------------- | --------------------------------------------------- | ---------------------------------------------- |
| [Sheet](#bottom-sheets) opening or closing      | 120 ms for a full sheet height, adjusted on release | Follow the finger and settle immediately       |
| [Position menu](#rider-position-and-movement)   | 160 ms to open, 110 ms to close                     | Open and close immediately                     |
| [Change of leg](#rider-position-and-movement)   | 420 ms                                              | Move rows and rider together immediately       |
| [Approach colour](#rider-position-and-movement) | 600 ms                                              | Apply the current colour immediately           |
| [More stops](#break-editor)                     | 620 ms                                              | Show the additional stops in place immediately |

### Accessibility

Name each control for its action. For example, give a note button the waypoint
name so two **Read note** actions can be distinguished. Give each wheel a name,
current value and range. Announce meaningful changes such as a failure to save a
ride. Let the rider read the changing distance when they choose.

Keep text legible over the lightest and darkest parts of the daylight gradient.
Check the same view in greyscale. A plus or minus sign still tells the rider
which side of a cut-off they are on.

## Interaction patterns

### Buttons and controls

The full-size capsule used for waypoint breaks is the default. For a few short
choices beside a label, reuse the compact segmented control from **Appearance**.
It sets the smallest supported size. At the default text size, keep the track at
least 36 px high, the selected capsule at least 32 px high and the labels at
least 16 px. Each option needs a touch target of at least 44 × 44 px. Extend the
target above and below the visible capsule.

Blue text alone does not read as an action where headings and values are blue
too, as in the active leg. Put an action there in the small raised capsule
`.inline-action`, a quiet version of the floating actions. It is about 32 px
high. The button around it supplies the 44 px target. Blue text without a
capsule is a value in that place.

### Touch targets and gestures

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

### Scrolling and navigation

Give a vertical drag one destination. On the timeline it scrolls the route.
Inside a sheet it scrolls the body, adjusts a wheel or pulls the header down,
depending on where the drag begins. Lock the route behind an open sheet. Closing
a child view should return the rider to the point they were reading.

Keep the way back in a predictable place. Use the same top-right position to
switch between the [timeline](#timeline) and the [map](#map). Keep the
[Find me button](#following-and-free-scrolling) distinct from leaving the
timeline.

### Bottom sheets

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

Use the same bottom sheet and wheels for breaks and alarms. Keep the header and
single primary capsule visible above the safe areas as Safari's controls change
height. Leave at least 44 px of backdrop above the sheet. Scroll the content
between the header and action when space runs out.

Only dismiss on a backdrop tap when the touch begins and ends outside the sheet.
Dragging from an editor into the backdrop must preserve the edit.

### Menus and selections

Use a menu beside its trigger for a short list of destinations, such as the
available map apps. Keep it in the visible viewport as the keyboard or browser
bars move. If there is too little space on one side of the button, open it on
the other side.

Use a segmented control for a small set of persistent choices that fit side by
side. Show the selected value even when the group has no focus. For longer sets
of values such as the GPS distances, use a labelled native dropdown.

### Wheels and pickers

For a two-wheel picker, split the entire picker at the decimal separator or
colon. Each wheel owns its half from top to bottom, including the faded rows and
the edges of the selection bar. Let touches pass through the separator and
units. Keep the text above and below available for scrolling.

Let a tap above or below the selected row choose that value. Support dragging,
scrolling, arrow keys, Home, End and typed digits. Clock wheels wrap around.
Speed wheels stop at the ends of the available range.

### Editing and confirmation

Let the rider explore a change while the original plan stays visible. Keep the
proposed values in the sheet until the rider confirms. Dismissing a preview
leaves the previous choice intact.

| Task                             | While adjusting                                                 | What commits the choice                                    |
| -------------------------------- | --------------------------------------------------------------- | ---------------------------------------------------------- |
| [Speed](#speed-editor)           | Compare the next arrival and finish with the current forecast.  | **Apply from here**                                        |
| [Break](#break-editor)           | Compare later arrivals and margins for the proposed total stay. | **Apply break**, **Update break** or **Remove break**      |
| [Alarm](#alarm)                  | Check the selected time and how far away it is.                 | **Set alarm** requests an alarm independently of the plan. |
| [Appearance or units](#settings) | See the selected option and its effect immediately.             | Selecting the option saves it.                             |

### Status messages and warnings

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

## Screens

Use the [interaction patterns](#interaction-patterns) for behaviours that carry
across screens. The sections below explain what each view needs to show and
which parts change as the ride progresses.

### Dashboard

Help the rider recognise the file before opening the timeline. Keep the whole
ride visible in the preview even when the last recorded position is near the
finish.

Extend the dashboard background behind both Safari bars. Keep the header, ride
card and version status in the visible area.

With no ride open, centre the app icon and name above **Open GPX**. Keep the
contours faint, the settings gear at the top right and location status below the
button. Opening a file must work even when location access is blocked. Show one
ride at a time. Cancelling **Replace GPX** or choosing an invalid file leaves
the current ride in place.

Distinguish a file requiring a newer reader from invalid compatibility data.
Only the former asks the rider to go online and update Companion. Keep the same
distinction when reopening a saved ride offline.

Inset the loaded ride card by 40 px on each side and leave 32 px below the
header. Reduce the insets on narrow phones to keep the three stats readable. On
short screens reduce the gap above the card.

Below the route name, show the activity icon and **Ride**, **Hike** or **Run**.
Follow it with a dot and the planned start in the route's time zone. Abbreviate
the month on narrow screens. Without a planned start, show the activity alone.

Show one decimal place below 100 km and whole kilometres from 100 km on the
dashboard. Keep the map and timeline at their usual precision. Use the largest
shared size from `--text-2xl` through `--text-base` that fits all three values
with their units and at least 6 px before each divider. Give **Waypoints** its
own row if they still do not fit or the available width falls below 16 rem.

Show **GPX Loaded** with a green check and green text on a white pill in both
themes. A 16 px inset and a 13 px pill radius follow the 29 px map corner.
Centre the track without markers. If the badge would cover it, fit the track
beside or below the badge. Always draw the dashboard preview locally from the
GPX track. Keep the preview available for scrolling.

The waypoint count and chevron open the list. Distance, ascent and the elevation
chart are read-only. Centre **Open timeline** within the card and **Replace
GPX** below it. Leave 16 to 26 pixels between the bottom of the card and the
start of the replacement button. On short screens, let the map shrink before
reducing space between controls.

Keep a **Privacy** link in the bottom row with and without a loaded ride. Open
the shared privacy policy separately so the current ride stays open.

Pin the version status above the bottom safe area. Let the dashboard scroll
independently above it. Show **You are on the latest version** in muted text.
Keep the Git revision beside it as a read-only label. Require two taps within
450 ms to force a reload. When an update is ready, highlight **Update
available** in blue and allow a single tap to install it. Keep keyboard
activation native.

### Timeline

Keep the next decision in view. A rider can read ahead to a later cut-off or
scroll back to a note without losing the live position.

- **Reading the route** · [Layout](#layout-and-hierarchy),
  [distances](#distances-and-estimates), [notes](#waypoints-and-notes),
  [cut-offs](#arrival-times-and-cut-offs) and [breaks](#planned-breaks)
- **Tracking progress** · [Daylight](#daylight),
  [rider movement](#rider-position-and-movement) and
  [scrolling](#following-and-free-scrolling)

#### Layout and hierarchy

Read the route upwards. Upcoming waypoints sit above the active leg and passed
waypoints below it. Row height follows the content. Two legs of very different
lengths can occupy the same space.

Let the timeline scroll behind both Safari toolbars. Keep the finish and start
clear of the bars at their respective scroll limits. Float one split capsule at
the top right, below the safe area and any GPS banner. When the ride has notes,
the left button opens **Ride notes** with the full filename. The ellipsis opens
**Alarm**, **Map** and **Back to dashboard** in that order. For missing, empty
or whitespace-only notes, move **Alarm** to the left button and put **Add ride
notes** before **Map** and **Back to dashboard** under the ellipsis. Keep
**Settings** on the dashboard. Give each half a 48 px target and leave the rest
of the width free to scroll. Keep the finish title clear of the capsule and the
active waypoint visible when returning to the rider.

If the ride fits on screen, share the spare height evenly between legs. Keep the
finish at the top and the start just above the bottom safe area. Centre the
estimate in the active leg. Preserve the size of the pins, text and break
stripes. Allow longer rides to scroll without compressing the rows.

Outside the active leg, leave at least 32 px between the last line of one
waypoint and the next heading or the top of the active section. Count the next
heading's top padding towards that gap. Keep the route line continuous.

Keep the active leg flush left and round its lower right corner even at the
start. Put leg lengths vertically between pins on the left, 16 px from the edge.
Show one decimal and the unit on the active leg. Omit the unit on other legs and
round those over 10 km or 10 mi to whole units. Hide a leg label if less than
98% of it is visible so the rider never reads a clipped number.

#### Distances and estimates

Keep the three distance readings distinct.

**Where**

: **What the rider reads**

Left of the line

: The full length of that leg. It stays fixed as the rider moves.

Large number in the active leg

: The remaining distance to the next waypoint.

Above the name in waypoint details

: The waypoint type and its position relative to the rider. Before the first
fix, measure from the start.

For example, with 5.7 km left on a 26.2 km leg, the left label still reads
**26.2 km**. If a water stop is another 30.8 km beyond the next waypoint, its
details read **Water · in 36.5 km**. For remaining distances below one
kilometre, switch to metres. In imperial units, switch to feet below one mile.

Until the first on-track match, keep the arrow level with the Start pin. Leave
all waypoints ahead and their breaks editable. On joining or rejoining the
track, mark every confirmed passage and make the corresponding breaks read-only.

Off track, label the large value **direct** and show the distance **from track**
separately. Both switch between metres and kilometres, or feet and miles, like
the remaining distances. Mark approximate arrivals with **≈**. A fixed cut-off
always keeps its exact time. At a waypoint, replace the remaining distance with
**Reached** and name the next waypoint. At the finish, show **Finished!** alone.
Below it, offer **Reset ride** in an [inline capsule](#buttons-and-controls), so
that a rider whose ride ended too early can start again without leaving the
timeline. It opens the same confirmation as Settings and returns to the start of
the same timeline.

Give the remaining distance the largest type in the active leg. Group the
duration, speed setting and ascent beneath it in one tap target. On narrow
screens, omit the duration icon first, then move ascent to its own line with its
icon. Show the ride average with **Ø** in an
[inline capsule](#buttons-and-controls) between them. Keep it steady as the
terrain changes. When the file lacks the inputs for an estimate, use the same
capsule to ask for the average. Keep this control in the active leg, including
at a stop, and leave the header free for the filename and alarm. Show low GPS
accuracy in the location banner.

#### Waypoints and notes

The waypoint pin opens details. The rider pin can cover either end of the active
leg, so let both names open details while the rider pin is visible. Elsewhere
leave names free for scrolling. Keep the full note scrollable beneath the
heading in details.

Place the note directly below the waypoint name and any break, before the times.
Align it with the name and leave the timeline as the only vertical line. At the
active waypoint use the same size as the name in a lighter weight and a soft
blue. Use `--text-xl` for both the active preview and the full note in waypoint
details. Other timeline previews use `--text-base` in the muted text colour.
Show up to two lines of plain text. Use link labels and image descriptions in
the preview. If the text is cut off or the note has a link or an image to open,
put a chevron on the right and let a tap anywhere on the preview open waypoint
details. Keep vertical swipes available for scrolling.

Use the same Markdown styles for ride notes and waypoint details. Set headings
in bold at the note's text size. Preserve single line breaks and underline links
in blue. Let wide tables scroll within the note. Show the description and host
of each image before loading it. Load only the chosen image on a tap, keep its
aspect ratio and limit its width to the text column.

#### Arrival times and cut-offs

Keep arrival and the deadline close enough to compare at a glance. A rider can
be early at the finish and late at an intermediate check. Keep each margin
beside the relevant cut-off.

At the active and upcoming waypoints, show a single time beside its label. When
several values are available, group the columns on the left at their natural
widths. Put labels above the times and separate the columns with thin vertical
rules. Raise the day offset beside the clock. Give arrival the largest type in
both tables. On narrow screens or when the three columns do not fit, keep both
clocks side by side. Put **Margin** and its value together on the next line,
aligned with the first clock and without a leading rule. Omit missing columns.
Keep **Margin** as the heading on either side of the cut-off. Show spare time
with a plus sign in green, turning orange below 20 minutes. Show a missed
cut-off with a minus sign in red, as in **−18 min**.

After passage, keep the waypoint name, any note, planned break and cut-off. Omit
the distance back to the waypoint and its planned time. The plan does not record
when the rider actually passed the waypoint.

When the rider reaches a planned stop on track, call out the upcoming waypoint
with the smallest margin when it falls below 20 minutes. Name the waypoint in
the warning. See
[Cut-offs and time zones](../Documentation/companion-timing.md#cut-offs-and-time-zones)
for the comparison.

#### Planned breaks

A break shares its waypoint row. For upcoming waypoints centre a striped
duration beside the name, leaving the full width below for the note and times.
Keep the 36 px stripe tappable over 44 px. In the active row, include
**Planned** and the forecast departure when available. After passage, mute the
stripes and retain the duration as a plan. The actual stay may have been shorter
or longer. Tapping the stripes opens waypoint details.

Keep timeline notes below both columns. Open the [break editor](#break-editor)
from [waypoint details](#waypoint-details) so riders can read the note and check
the clock before deciding how long to stay.

#### Daylight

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

#### Rider position and movement

When the rider goes off track, move the centre of the arrow and its tap target 7
px to the right of the line. The offset is the same in either direction and at
any distance. Centre the arrow on the line again when the rider rejoins the
route.

A tap on the arrow opens the [ride overview](#ride-overview) directly unless the
arrow overlaps a waypoint pin. Even a partial overlap offers two choices in a
menu beside the arrow. Put the waypoint name and **Waypoint details** first,
then the overview. Keep the waypoint the rider tapped if a new fix changes the
active leg. Offer the same choice at **Start** while the arrow hides its pin and
at **Finish**, both on approach and after arrival.

Keep the menu tip anchored beside the arrow. Fade the menu and backdrop in as
the menu grows from its tip. Reverse the motion on dismissal and let it finish
before opening the selected sheet.

Allow scrolling from the pin. Move the rider pin along the line while the
estimate stays in place. Place it as far between the two pins of its leg as the
metres ridden say, so that it moves at the pace of the ride and never jumps:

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
  waypoint radius. Using time gives gold the same meaning on foot and on a bike,
  on short legs and long ones. On a leg shorter than five minutes it begins with
  the leg. Without a forecast, the pair turn gold at the radius.
- They stay gold while the rider is at the waypoint. When the next leg begins,
  the rider and the waypoint left behind fade back to blue, without a blink of
  blue as the rows move.
- Let the colour follow the glow with a 0.6 s fade, so that it changes gently
  between fixes; with reduced motion, without one.

#### Following and free scrolling

Follow the active leg until the rider scrolls away. While the rider browses
elsewhere, keep the first visible waypoint at the same offset when the active
leg changes. Restore the same scroll position when the map closes.

Hide the return button while following the rider or while the whole active leg
stays in view. Otherwise point the arrow towards the leg and label it **Back to
start** before the first fix or **Find me** during the ride. Place it 12 px
above the bottom safe area. Raise it only when the simulator dock needs the
space.

### Ride overview

Open the sheet from the position arrow once there is a fix. Keep the forecast
live until arrival. Close it with the close button, a downward drag or a tap
outside to return to the same timeline. Opening or closing the sheet leaves the
plan and the current average alone.

Show distance covered and the share of the route above the profile. Mark the
rider on the profile and colour the covered part blue. Without elevations, omit
the profile and show a dash for ascent. Put ETA first, followed by distance and
ascent left. Without a forecast, show where to set the average. After arrival,
replace ETA with **Arrival** from the final reading and omit the time remaining
and the prompt to set an average.

When the ride has an elevation profile and saved surface matches ahead, draw an
8 px strip below the profile. Keep the same distance scale and leave the part
behind the rider blank. Use solid grey for asphalt, horizontal lines for
compacted ground, dots for gravel, blocks for cobbles and diagonal lines for
dirt. Leave unknown stretches blank.

Right-align the legend below the strip in the smallest text size. Keep each
sample and its label together when wrapping. Label a surface when its remaining
stretches add up to at least 1% of the full route, about 3 px on a phone. Keep
shorter stretches in the strip. Give screen readers the remaining distance on
each surface, including unknown ground.

Below the three figures, align hours and minutes in a sum ending with **Time
remaining**. Leave out zero hours. Show the rate beside **Stop allowance** and
combine the wait still to come with **Upcoming planned breaks**. Omit unused
terms. Keep the read-only settings collapsed on each opening.

### Map

Use the map to answer a spatial question, such as which side of a junction has
water. Keep the line, pins and their connections legible when the background map
is unavailable.

Keep the timeline as the main view. Open the full-screen map over it. Float one
48 px timeline button at the top right in the same style and position as the
timeline actions. Keep the waypoint list on the dashboard. Leave out the
ellipsis. Extend the map behind both Safari bars. Keep the controls and
attribution in reach and fit the route and pins between the controls.

Load Apple Maps only while the full map is open, the device is online and the
rider has enabled Apple Maps in Settings. Release the map on close and keep the
camera position and map type for the next visit.

Show the whole route on first open. On return, keep the zoom and centre on the
rider once. Let riders pan and zoom freely after that. A coloured symbol opens
waypoint details. Match the Mac waypoint motifs on both the online and offline
maps. Mark the start with a green play symbol. Give the symbol and outline the
same category colour on opaque dark grey in both appearances. Keep the symbol on
the left, the cut-off flag and time in the middle and the stage number in a
lighter grey circle on the right. Omit missing fields. A fine line joins the
label to its position on the route. The live position dot is passive. The
dashboard list gives access to points that overlap on the map.

### Waypoint list

Make the sequence of stops easy to scan before a ride.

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

In the dashboard list, only the waypoint pin opens details. Keep the name,
notes, distance and timing free for scrolling.

### Waypoint details

Show the same details whether the rider comes from the timeline, list or map.
Put the waypoint type and its position above the name. Let a long note scroll
below the heading. Restore the underlying view at the same scroll position on
close.

In waypoint details, place the arrival on the left and the cut-off on the right.
Put the day beneath each clock. Centre the margin or lateness between the times,
with a dotted line and a short vertical mark at each end. If only one time is
known, show it beside its label and omit the line.

For **Start**, use the same line in blue for the planned time between the start
on the left and the arrival on the right. Below it, list the distance, the
ascent and the cut-off at the finish. Without a start time or an average, list
whichever of the start and the time to the finish is known and omit the line.
Keep showing the plan during the ride.

In details, keep the map links behind one button beside Close. Show **Add
break** for an editable waypoint without a break. Repeat the stripes on the
editable duration once set. Offer **Undo** in details after removal. Split the
blue capsule when the planned departure can be set in Clock. Separate the
duration and alarm icon with a thin vertical line. Give the icon at least 44 ×
44 px. Centre **Planned Departure** and its time beneath the striped row.

#### Editing details

Keep the pencil beside the map button in waypoint details and beside Close in
ride notes. The first edit of an import explains where changes live. Leave the
sheet in reading mode if the rider cancels the explanation from the pencil.
**Add ride notes** goes straight to the editor after the same explanation.
Return to the timeline when closing an empty note. Keep the filename above ride
notes and edit Markdown as plain text.

Edit the planned time at Start and a single cut-off at Finish. A GPX waypoint at
the end supplies the finish name, type and note. Show its cut-off only when the
file has no finish time. Clearing the time leaves the finish without a cut-off
until the rider sets one or restores the imported values. Show dates alongside
times so the rider can set a deadline on a later day. Keep estimates read-only.

Keep the draft in the same sheet until **Apply**. **Cancel** returns to the
previous values. A failed write keeps the draft open for another attempt.
**Reset point** and **Reset notes** restore the imported values for that sheet.
Planned breaks keep their own editor.

### Speed editor

Show speed for cycling and hiking. For running, show pace in minutes and seconds
per kilometre or mile. Use the same unit on the timeline, in the simulator and
in **Set average pace**. Keep the saved speed unchanged when the wheels still
show the original value. Show how much earlier or later they would arrive. A
speed change applies to the remaining ride.

On the first timeline visit after import, ask for the average if the ride has
neither a calculated nor a saved one. Skip finished rides and routes of zero
length. Use the same wheels with one sentence explaining why the average is
needed. Omit the forecast. Name the selected value in the confirmation button,
such as **Use 25 km/h**. **Continue without times** and dismissal leave the
average unset and the hint on the active leg available. Remember that the
question was shown across reloads and resets of the same import.

When the rider opens **Set average speed** from the active leg, show the full
editor in the same bottom sheet as waypoint details. Read the preview upwards
like the timeline. Put the finish at the top and the next waypoint at the
bottom. Show **Total planned breaks** on a striped row between them only while
break time remains. On the final leg show the finish once. Keep the wheels
steady as the values change. Tapping outside or closing the sheet discards the
preview. In this editor, **Apply from here** saves the speed.

### Break editor

A stop changes the time available at later waypoints. Show the effect on those
arrivals while the rider adjusts the planned duration. At a stop, make the
distinction between the total and the remaining wait clear. If 10 minutes have
elapsed, selecting 20 minutes leaves 10 minutes to wait. See
[Changing a planned break](../Documentation/companion-timing.md#changing-a-planned-break).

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

### Alarm

The timeline opens the alarm with a duration from now or recalls a recent
request. A waypoint can supply its planned departure instead. The picker uses
device time. Keep the selected time steady while the interval counts down.

**Alarm** uses a colon between the wheels. Place the clock icon and remaining
duration before Close, with **Tomorrow** below when needed. Keep the 10, 20 and
30 minute choices in a row under the wheels. Centre **Set alarm** below.

In the iPhone alarm sheet, only **Set alarm** sends the selected time to
Shortcuts. Say **Alarm requested** because Companion cannot verify what Clock
created. Changing the alarm time leaves the planned departure and forecast
intact.

In the simulator, show **Preview only**. See
[Alarm requests and iPhone shortcuts](../Documentation/companion-alarms.md) for
the limits of the handoff.

### Settings

Keep preferences in Settings, reached from the dashboard. Let the rider check
location access and choose how the phone displays the ride without losing their
place in it.

In Settings, align **Dark**, **Light** and **Auto** to the right of
**Appearance** in three equal segments. Use the same width for **Units** with
two equal segments, **Metric** and **Imperial**. Mark the selection with the
same blue capsule used for waypoint breaks. Keep native radio controls for
keyboard and screen reader access. Use a native dropdown on the right for each
distance setting. Keep the text below it free for scrolling.

When a map token is available, put an **Apple Maps** switch below
**Appearance**. Leave it off by default. Explain what Apple receives and link to
**Privacy Policy**. Remember the choice on the device. Keep it in memory only in
the simulator.

Write setting descriptions as direct statements. Explain what the selected value
controls and include only details that help the rider choose a value. Avoid
rhetorical questions and promotional language. For **Track distance limit**,
state when a position counts as **Off track**. Omit how the timeline displays
distances afterwards. For **Waypoint radius**, state only when the next waypoint
counts as **Reached**. For **GPS accuracy**, explain which readings the app
ignores and that it keeps the last reliable position.

### Simulator

Keep the purple playback controls exclusive to the standalone simulator. The
website has a separate panel beside or above the embedded simulator. Both use
the same playback timer and positions. Let the rider drag the pill clear of the
route without activating its buttons. Keep the settings panel beside the pill
and within the safe area. Closing the panel preserves the scroll position and
playback. Hiding the page pauses playback.

In the standalone panel, put the editable simulated speed or pace beside the
distance. Show Companion's average below it. Use **Sync with App** to follow
that average again, or **Use default** when Companion has no average. Keep the
playback multiplier separate from the speed along the route.

Use the real timeline for simulated positions. A rider testing an approach
should see the same pin movement and warnings as on the phone. Keep simulation
controls separate from the actions that edit a ride. See the
[simulator controls](README.md#simulator) for playback and seeking.

## Implementation

### File structure

Paths start in `Companion/`. Use the [source layout](README.md#source-layout) to
find the code behind a screen. Start with the decision that is changing.

**Change**

: **Where to look**

Shared colours, type and controls

: `src/app.css`

Screen structure and local layout

: `src/components/` and the screen's scoped styles

Presentation of the active leg, daylight and scrolling

: `src/state/timeline-controller.ts` and `src/state/timeline.svelte.ts`

Shared interaction with a sheet or menu

: `src/components/bottomSheet.ts`, `dismissOutside.ts` and `openMenu.ts`

Units, durations and clock labels

: `src/lib/numbers.ts` and `src/lib/time.ts`

Simulated positions and playback controls

: `src/simulator/`

Checks on a built phone view

: `tests/app/`

### Styling conventions

Use the [shared CSS conventions](README.md#styles). Start with a text role and a
pair of appearance colours from [Foundations](#foundations). Use relative units
for type. Measure the room left for text after accounting for safe areas and
touch targets. Let names wrap in the available width.

Use the width of the phone for narrow layouts and the dashboard's `phone`
container for short layouts. Honour reduced motion in both CSS and scripted
transitions. Update this guide alongside changes to shared values.

### Shared and local styles

Keep the layout of a single view in its Svelte style block. When a second view
needs the same rule, move it to `src/app.css`. For example, the hatching belongs
to the shared break treatment. The way the stripe meets the upper corner of the
active leg belongs to the timeline.

Keep calculations in the ride model and their presentation in the view. A sheet
can show a shorter version of a duration without changing the duration used for
the forecast.

### Adding a control

1. Name the action and look for the same action in another view. Reuse its
   control, accessible name and behaviour where the task is the same.
2. Decide which part takes a tap, which part scrolls and what happens on
   cancellation. Check the neighbouring targets with a long label.
3. If the behaviour is new and shared, describe it under
   [Interaction patterns](#interaction-patterns). Keep a rule specific to one
   view with that [screen](#screens).
4. Exercise the action and its cancellation in WebKit. Include a drag that
   crosses the control without activating it.

### Adding a screen

1. State the question the rider needs to answer. Check whether an existing view
   already has the context to answer it.
2. Add the rider's question to [What goes where](#what-goes-where). Describe how
   to open and leave the screen under [Screens](#screens). Say which position,
   selection or pending change survives when the rider returns.
3. Describe what the screen shows before the first fix, with missing data and
   during an update where these states matter. Keep the main action reachable on
   a short phone.
4. Add a representative [ride scenario](#ride-scenarios) and cover the behaviour
   in the relevant [tests](README.md#tests).

## Checks

Choose checks for the screen or interaction that changed. Use
`just companion test browser` from the repository root for the built app in
WebKit. Use `just companion sim` to repeat the same approach, stop or change of
leg. Check Safari and Home Screen behaviour on a phone.

### Screen sizes and orientation

At 320 CSS pixels wide, check that **Appearance** and all three choices fit on
one line at the default text size. Test taps on the control and just outside it.
Check that dragging through a list leaves details closed. Verify a two-line ride
title, small portrait screens, Safari toolbars and Home Screen safe areas. Keep
controls reachable when content has to scroll.

Rotate the phone with a sheet open. Check that the portrait prompt covers the
sheet and that the same selection is still there on return. Try a short route
that fits on one screen and a long route with notes on adjacent rows.

### Light and dark appearance

- Try **Auto** across a system appearance change, then **Light** and **Dark**
  explicitly. Check the white GPX badge, muted labels and controls over the map.
- Follow the same leg through dusk in both appearances. Check the active pin,
  the warning banner and the signed margin against each part of the gradient.

### Accessibility checks

With larger text, check that the leg labels, rider pin and daylight marks still
align after a note wraps. With VoiceOver, check that distances have units and a
clear reference point. Avoid announcing every change in metres or reading
decorative labels twice. With Reduce Motion on, check a change of leg while
following the rider and while reading a different waypoint.

Use the keyboard to open a sheet, change a wheel and close the sheet. Check that
focus stays visible and returns to a useful place.

### Touch and scrolling

- Scroll from a waypoint name, a short note and the rider pin. Tap a clipped
  note and check that its full text opens. Drag across the same note and check
  that it stays closed.
- Pull a sheet down a short distance and let go. Then dismiss it from the
  header. Repeat with a break editor over waypoint details. Check that only the
  editor closes and a cancelled change leaves the previous duration.
- Scroll away from the active leg and advance across a waypoint. The first
  visible row should stay in place. Return to the rider and check that the next
  waypoint clears the floating actions.

### Ride scenarios

**Try**

: **What to look for**

Open a ride with location blocked.

: The plan remains readable and the message offers a way to check access.

Move off track, then return.

: The **direct** distance and the offset are distinct. The cut-off stays fixed
as the arrival changes.

Tap the arrow as it covers a waypoint.

: Both destinations open from the menu. The waypoint name still opens details
directly.

Open the overview and pass a planned stop.

: The sum drops the unused wait and keeps the hourly allowance for the moving
time left.

Approach a planned stop, then ride through it.

: The pins turn gold together. The passed stop keeps its muted plan and the
forecast drops the unused wait.

Preview a longer lunch break near a cut-off.

: The later arrival and signed margin change together. Closing without applying
restores the original forecast.

Set a speed on the last leg.

: The preview shows the finish once. The wheels stay still as the comparison
changes.

Stay through twilight or cross midnight.

: A whole twilight at one stop has a stripe. Day offsets remain legible beside
the clocks.

Finish the ride.

: **Finished!** replaces the remaining distance, with **Reset ride** below it.
Live location stops.
