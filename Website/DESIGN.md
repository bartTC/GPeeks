# The design of the GPeeks website

How the website in `Website` is to look, and why. It is the reference for every page and
component: a value that is not here is not used, and a new one is added here first.

In short: much white, one near-black ink, one typeface in a medium weight, square pictures,
hairlines, and grey panels that sit off the grid. This document is the source of the design.
A new idea is measured against the principles below and then written down here.

Built so far: the theme, the styles of plain elements, the header, the footer, the title band,
the contour lines, the pages of the documentation, and the whole home page (`src/styles/global.css`,
`src/components`, `src/layouts/Base.astro`, `src/pages`). Everything else is still to come.

## Principles

1. **The app is the picture.** The pages live from large pictures, and these are the
   screenshots of GPeeks (`Screenshots/en`), shown large and never decorated. There are no
   stock photos and no illustrations.
2. **One ink, one typeface.** Near-black on white, a handful of greys, and Mona Sans in two
   weights. Hierarchy comes from size and space, not from colour or bold type.
3. **Colour belongs to the route.** Use track red for route lines and orange for the
   active chapter and link underlines. Keep both accents to thin lines.
4. **Square and flat.** Separate sections with space, a hairline or a grey panel. Reserve
   shadows for app windows and controls. Keep the corners of the original screenshots.
5. **Off the grid on purpose.** A grey panel runs to one edge of the window, and a picture or a
   heading overlaps it. This is what keeps so plain a page from looking like a form. It is
   used once in a section, not everywhere.
6. **It says what is there.** The texts are as plain as the app's: what GPeeks shows and how it
   works it out. No superlatives, no made-up numbers, no quotes from riders who do not exist.
7. **A page works without JavaScript**, and the documentation reads as well as the home page.

## Colour

| Token | Value | Used for |
|---|---|---|
| `--ink` | `#151314` | Headings, buttons, dark bands |
| `--ink-soft` | `#2b2528` | Hover on a dark button, code on a dark band |
| `--text` | `#4d464a` | Running text |
| `--text-muted` | `#766c72` | Captions, dates, labels such as "Step 01" |
| `--line` | `#dbd3d3` | Hairlines, the border of a secondary button |
| `--panel` | `#f5f6f8` | Grey panels, code blocks, table heads |
| `--paper` | `#ffffff` | The page |
| `--track` | `#ff3b30` | The track line: rules and marks, see below |
| `--action` | `#f26500` | Link underlines and the current chapter on Features |
| `--marker` | `#ffe45c` | Behind a marked word, see Marker |

On a dark band the same roles are: `--paper` for headings and buttons, `#dbd3d3` for running
text, `rgb(255 255 255 / 0.2)` for hairlines.

- The greys are warm (a little red in them). Do not mix in a neutral or blue grey, with one
  exception: `--panel` is slightly cool, which sets it apart from white.
- `--track` is the red GPeeks draws a track in. It is a line: the piece of track beside the
  heading of the hero and the marker of the current page in the navigation. It is not a text
  colour (3.5 : 1 on white is too little) and not a background.
- `--text-muted` is the lightest grey that may carry text (5 : 1 on white). A lighter grey
  fails for text and is not in the list.
- **One appearance.** The site is light with dark bands, in light and in dark mode alike.
  A dark variant is a decision for later, not a thing to build half.

## Type

**Mona Sans** (GitHub, SIL Open Font License), the variable font, served from our own site:
no request goes to a font service. Fallback `system-ui, sans-serif`. Code is set in
`ui-monospace, "SF Mono", Menlo, monospace`; no second web font.

Two weights: **500** for headings, buttons and labels, **400** for running text. 700 only for
`<strong>` in running text. No italics for emphasis in headings, no capitals, no letter spacing.

| Style | Phone | Tablet | Desktop | Line height | Weight | Colour |
|---|---|---|---|---|---|---|
| Display | 48 | 72 | 90 | 1.04 | 500 | ink |
| Title | 40 | 57 | 72 | 1.08 | 500 | ink |
| Heading 1 | 34 | 48 | 54 | 1.22 | 500 | ink |
| Heading 2 | 28 | 32 | 34 | 1.29 | 500 | ink |
| Heading 3 | 20 | 22 | 28 | 1.42 | 500 | ink |
| Heading 4 | 18 | 20 | 24 | 1.1 | 500 | ink |
| Text large | 16 | 18 | 18 | 1.66 | 400 | text |
| Text | 16 | 16 | 16 | 1.66 | 400 | text |
| Small | 14 | 14 | 14 | 1.71 | 400 | text-muted |
| Label | 16 | 16 | 18 | 1.1 | 500 | ink |

Sizes are in px here and in `rem` in the code; between the breakpoints a size grows with
`clamp()` instead of jumping.

- GPeeks, Features and Documentation use Display on phones and tablets and Title on desktop.
- The opening heading also uses Title.
- A heading is short enough for two lines on a desktop, and is set with `text-wrap: balance`.
- Running text is never wider than 580 px next to something else, and 800 px on a page of the
  documentation. The introduction beside the screenshot takes five columns on desktop.
- Numbers that stand below each other (tables, the figures of the app) use
  `font-variant-numeric: tabular-nums`.
- Headings are in sentence case: "Where the water is", not "Where The Water Is".

## Space and grid

- **Container:** 1316 px at most, with 24 px of padding on each side (20 px on a phone). What
  is inside is 1268 px wide at most.
- **Grid:** 12 columns, 24 px between them. Two halves, three thirds, or 5 + 7 for text beside
  a picture.
- **Breakpoints:** phone up to 809 px, tablet 810 to 1199 px, desktop from 1200 px. On a phone
  everything is one column and nothing overlaps.
- **Steps of space:** 4, 8, 12, 16, 20, 24, 32, 40, 48, 64, 80, 100, 124 px. Nothing in between.

| Where | Phone | Tablet | Desktop |
|---|---|---|---|
| Above and below a section | 64 | 100 | 124 |
| Heading of a section to its content | 40 | 48 | 64 |
| Between cards and columns | 24 | 24 | 24 |
| Heading to its text | 16 | 16 | 16 |
| Text to its buttons | 24 | 32 | 32 |
| Between two buttons | 12 | 16 | 16 |

## Shapes

- **Corners:** 0 for pictures, panels, bands, code blocks and tables. Fully round
  (`border-radius: 999px`) for buttons and for the round arrow buttons. The daylight profiles
  at the top of Features match the agent window's 12 px corners, scaled down on phones.
- **Lines:** 1 px in `--line`, across the whole width of what they belong to. A line stands
  above a card, below the header, between the rows of a list. A box with a border on four
  sides does not exist.
- **Shadows** follow the outline of each app window. Use `screenshot-shadow` and let the
  shadow extend past the grid without reducing the picture. Keep the larger shadow on
  the home page beside the devices. The Karoo check already includes a shadow, and the
  screens inside a bike computer sit flush with the case.
- **Icons:** line drawings with a stroke of 1.5 px in `--ink`, 24 px in text and 48 px on a
  card. They are our own SVG files or from one open set, not SF Symbols, which may not be used
  on a website. Which set is still to be decided.

## Pictures

- A screenshot of the app is shown as it was taken by `just screenshots`: the whole window,
  with its own corners and shadow. It lies across the edge of a grey panel or of a dark band,
  not alone on a white page.
- A detail of a screenshot (the profile, the list of climbs) is cut square, without the window,
  and fills its column edge to edge.
- A picture is at least half the container wide. Small pictures in a row of three do not show
  what the app does.
- Every picture has an `alt` text that says what is to be seen in it, and its `width` and
  `height`, so that the page does not jump.
- Nothing is laid over a screenshot: no text, no gradient, no tilt, no device frame.

## Components

### Header

The icon of the app (44 px, exported from `Design/AppIcon.icon` into `src/assets/app-icon.png`)
and the name on the left, Features, MCP and Documentation in the centre and the download link on the right.
The row is 80 px high with a hairline below. On phones the links have a row of their own,
wrapping as needed, and the download stays beside the logo. The header uses the colour of
the band that follows it, without the contour lines.

### Buttons

| Kind | On white | On a dark band |
|---|---|---|
| Primary | ink, white text | white, ink text |
| Secondary | white, 1 px `--line`, ink text | transparent, 1 px white at 40 %, white text |

Fully round, 48 px high (56 px in the closing band from a tablet on), 28 px of padding
left and right (20 px on a phone),
Label type. A primary button that leads somewhere ends in an arrow "→"; a secondary one has
none. There is one primary button in a group, and at most two buttons side by side. On a
phone they are as wide as the column and stand below each other. Hover: the primary one turns
to `--ink-soft`, the secondary one gets an ink border; the change takes 0.2 s.

A link in running text has a 1 px underline. Action links start without one. On hover or
keyboard focus, let a 2 px orange line grow from the left over 250 ms. Each line of a
wrapping link gets its own underline. With reduced motion, show it immediately.

### Head of a section

A Heading 1 on the left, over five to six columns, and its text either below it or in the last
four columns on the right, level with the heading. Buttons stand below the heading. A section
has no small label above its heading and no number.

### Hero

The home page starts on the dark contour band. The name and trail sit above the short
description in five columns. The app fills the other seven and reaches 64 px into the
white below. Below desktop width the screenshot follows the text, extending 40 px onto
white. On very narrow screens the trail may wrap below the name. The download stays in
the header.

### Trail

The mark of the site (`Trail.astro`): a piece of track with what GPeeks puts on it. It is
drawn for the site, not taken from a screenshot, and it may be used wherever a place wants a sign of the app
instead of a picture: beside a heading, above an empty page, at the end of a section.

- **The track** is a line of 3.5 px in `--track` with round ends. It starts straight and level
  for 50 px and then winds like a path, up to a crest and down through a dip.
- **A waypoint** stands on the crest, half way: food, in orange (`#ff9500`).
- **The finish** is at the end of the line: the chequered flag of a checkpoint, in red
  (`#ff3b30`).
- Both are drawn as GPeeks draws a waypoint on the map: a disc of 20 px in the colour of the
  kind with the symbol in white, a white ring of 1.5 px around it, a frame of 1.5 px in the
  colour again, a pointer below it, and a line of 17 px (black on white) down to a white dot
  on the track.

Rules:

- It is one drawing with one size, set by its height; the width follows. The measures above
  are those at 92 px. Below 48 px the symbols cannot be read: do not use it smaller.
- It stands on `--ink` or on white, never on a picture. Its colours are not changed, and they
  are the only place for the colours of a waypoint on the site.
- At most once in a view. It is not a divider and not a bullet.
- It says nothing, so it is hidden from a screen reader and never a link by itself.
- Other kinds of waypoint or another shape of the line are new variants of the component,
  drawn the same way, not a second drawing somewhere else.

### Opening

The opening pairs a left-aligned Title with three paragraphs on the right. They explain
where the route comes from, how waypoints shape the plan and what travels in the GPX file.
Both columns start at the same height on desktop and stack on smaller screens. Highlight
“planner” in yellow and use medium-weight ink for emphasis in the paragraphs.
The opening ends 40 px above the pictures on phones and 64 px on larger screens.

### Marker

A word marked as with a highlighter: `<mark>`, in `--marker` (`#ffe45c`) behind ink text. It
is one stroke of the pen for each line the words run over: slanted a little, rising to the
right, a bit wider than the words, with uneven ends.

- Written as `<mark>` in the text, with nothing else; the look is in `global.css`.
- The stroke is a drawn shape behind the text that is stretched over each line of the mark by
  itself, so a mark that breaks over two lines is two strokes. Its colour is written into the
  shape and is to be changed together with `--marker`.
- It is as high as the line and reaches a quarter of an em past the words on either side, in
  body text as in a heading.

It is for the few words of a text that a reader who only skims should still catch; a sentence
with a mark has one, a paragraph two at most. It is used in the Opening, and not in the
documentation or on a dark band.

### Section

A part of the home page with a head of its own: a Heading 1 on the left over four columns and
one or two paragraphs in Text large in the six columns next to it, with no column left empty
between them. Below the head, where the section has more to say, a row of cards. On white, or
over the full width on `--panel`, with the space of a section above and below.

### Main features

Below the devices on the home page, six short links lead straight to sections on
Features. Place them in two columns on a grey panel, one on phones. A hairline above
each link and an arrow at the end make the whole row easy to pick out. Keep the link
to the full page beside the heading.

### Feature

One thing GPeeks does: a screenshot of the whole window over seven columns, and beside it in
the other five a Heading 1, a hairline, and two or three sentences in Text large: one that
says what it is, and a short explanation. The text stands at half the height of the picture.

Behind the text lies a large grey panel. It comes from the edge of the window on the side of
the text, takes three fifths of the window's width and has 40 px more than the picture above
and below. The picture stands mostly on white and lies across the inner edge of the panel. On
a desktop that edge leans by 80 px over the height of the panel, the same way in every
feature, like a slash.

On a phone and a tablet the panel is the whole feature: the picture, and the text below it,
both on grey.

Features stand below each other with 20 px between their panels, the text and the panel on the
right in one and on the left in the next.

### Picture steps

With `frames`, a feature shows two to four pictures of the app in the same place
(`PictureSteps.astro`). Use `Pagination.astro` for the buttons below the pictures and for
both controls on the bike computers. The buttons and chapter links share
`SelectionMarker.astro`. The indicator moves and resizes in 300 ms, immediately on
resize or with reduced motion.

- Centre the bar 16 px below the pictures so the time axis and the last row stay visible.
  The bar is a pill in `--ink` with a white ring of 2 px and a shadow. The selected button
  is white with ink text. The others use `--paper`. Each button is 40 px high.
- Name the difference on the buttons when possible, for example "No stop" and "1 h stop",
  or show the start and arrival times of each plan.
- Optional captions sit 16 px below the bar in Text, centred. All steps reserve the height
  of the longest caption.
- Nothing moves by itself.
- Keep the window size, panels and map position the same between shots where possible.
  Show every picture in full at its own aspect ratio. They share one grid cell as tall as
  the tallest picture so the buttons stay in place.
- Without JavaScript the bar is not there and the first picture stands alone, so the text
  beside it must not depend on the second.

### Pair

A larger section for something that takes two pictures to show, such as an assistant adding stops to a route,
the app and the conversation with the agent (`Pair.astro`). A Heading 1 on top; below it the
two pictures side by side, a wide one (4:3) on the left over four sevenths of the width and a
square one on the right over three, so that both are equally high; below them the text in
Text large, in two columns. Fit each picture in full inside its box. A picture that is
not taken yet is a box in `--panel` that says what will be there.
On a phone the pictures and the columns of text stand below each other.

### Divider band

A title that parts a page in two (`DividerBand.astro`): a dark band in `--ink` over the full
width, with the contour lines, and on it one word or two in Title size, marked as with the
highlighter (ink on `--marker`) and leaning by two degrees. 100 px above and below the
word on a desktop, 64 px on a phone, where it stands straight. Nothing else is on the band: no text, no button.

It stands where a page turns from one kind of content to another and names what comes now,
for example between setup and examples. It is no
heading of a section: a section keeps its heading on the left edge. One on a page is the
rule, and not right after the title band or before the dark band at the end.

### Picture note

The site owner supplies screenshots. Keep the current picture in place until the new
one arrives. Add a short German description of the desired view directly below it with
`PictureNote.astro`. Mention the route, the part of the window in view and the selection.
The local development site marks the note as “Bildwunsch”. It stays out of the production
build. Remove the note when the picture is replaced.

### Device

Show a bike computer in full in a square (`Devices.astro`). Trim the empty space around
the case in the layout. Position the 480 × 800 display over the original picture in
the case's own coordinates. Keep the screen PNGs in `Screenshots/Device` separate so
they can be replaced individually. Clicking the screen opens the original at full size.

Use the dark bar for the device and two text buttons below it for Map and Waypoints.
The white background of the selected name and the red underline of the selected view
slide to the next label and adjust to its width in 300 ms. Snap into place on resize
and for reduced motion. Keep the chosen view when someone switches devices.

Wahoo and Coros each have a short invitation to help test GPeeks. Link to the project's
GitHub issues and hide the view buttons on those two tabs. Show this invitation in both
the local preview and the public build.

The Pair after the opening shows how the waypoints of the plan appear on the handlebar.
It has no title. A curved arrow in the red of the track with a white edge and a shadow points
from the app to the device in the space between the two pictures.
The arrow is not shown on a phone, where the two stand below each other.

On smaller screens the device selector uses Small type and less padding so that the
four names fit below the picture. The selector can scroll inside the column when needed.

### Agent window

A made-up window of an agent at work (`Agent.astro`), where a recording would stand: square,
and drawn after a chat app on the Mac. It is a picture of another program, so its colours,
its round corners and its serif are that program's and are written in the component; they are
not in the theme and are used nowhere else.

- The window: warm white (`#faf9f5`), corners of 12 px, a hairline and a shadow; a title bar
  with the three coloured dots of a Mac window and the name of the app in the middle.
- The question is a bubble on the right (`#f0eee6`, corners of 16 px), in our sans.
- The answer stands on the left without a bubble, in a serif: a sentence, a short list, a
  closing sentence.
- At the bottom is the field for the question, white with corners of 16 px. Below its text: a
  chip identifying the connected MCP server and a square button in the accent (`#d97757`)
  with an arrow up. Give the chat enough height for the full answer on narrow screens.

It plays one exchange:

1. The question is typed letter by letter into the field.
2. It is sent: the field is empty again, the question is a bubble, and "Thinking…" stands
   there for two and a half seconds beside a dot in the accent.
3. The answer comes word by word.
4. It says that it is done. In a Pair the wide picture then dims for a moment, and becomes the picture of what the agent did (`wideAfter`).

As the answer appears, scroll only the conversation. Scrolling up pauses following
and replay until the reader returns to the bottom. After nine seconds the exchange
starts again. Without JavaScript or with reduced motion the window expands to show
the whole exchange and its final picture at once. Keep the figures in the answer
consistent with the accompanying picture.

### Lightbox

Every picture of the app can be seen large (`Lightbox.astro`, on every page): a click on it
opens it over the whole window, on white and with nothing else, in the largest size there is
of it and never larger than the window. Over the picture the pointer is a magnifying glass.

- A second click, on the picture or on the white around it, closes it; so does Escape, and so
  does the button in the upper right corner: round, 48 px, white with a hairline and a ×.
- A picture takes part by the attribute `data-zoom`. The hero, a feature, picture steps and
  the wide picture of a pair have it; the app icon and the trail do not.
- With the keyboard a picture is reached with Tab and opened with Enter.
- Nothing fades or grows: it is there at once and gone at once.

### Card

One point of a section. A hairline on top, then 24 px of space, a Heading 4 and a text of two
to four lines in Text. Where the card leads somewhere, an arrow "↗" stands in its top right
corner and the whole card is the link. Three in a row on a desktop, two on a tablet, one on a
phone. An icon above the heading is for later, when the set of icons is chosen.

### Grey panel

A surface in `--panel` behind a part of a section. It starts at one edge of the window and
ends inside the grid, at a column. The picture or the text of the section overlaps its inner
edge by one or two columns. Left and right take turns down the page.

### Figures

A large number (Heading 1 on a phone, Display size 72 on a desktop, weight 500) with a Text
line below it, and a hairline between two of them. Only for numbers that are true and say
something about the app. If there are none, the component is not used.

### Steps

For a sequence, such as: open the route, look at it, write the waypoints for the device. A
tall picture on the left over four columns; on the right a row for each step with its name
(Heading 3), "Step 01" in Small below it, and its text in the right half. A hairline between
the rows that runs on to the right edge of the window.

### Dark band

A band in `--ink` over the full width, once on a page and before the footer (`CallBand.astro`):
a Display-sized sentence, a hairline, then the button to download on the left and a short text
on the right. For the one thing the page asks of the reader, which is to download GPeeks.

### The home page

Open with what you can plan on a Mac. Show how an existing GPX track becomes a plan
by setting a pace and adding stops. Pair the app with a bike computer and follow it
with the six feature links. Keep the timing examples and the assistant conversation
on Features. Close with a compact band for the download, source, system requirement
and a short note about where the plan is saved.

### The MCP server

The navigation calls the page MCP and links to `/mcp/`.
The dark opening pairs the name of the server and a question about a missed cut-off with
the app window showing the answer. The first action jumps to setup. The second opens the
server documentation.

Keep all three connection steps visible. A red route line joins the numbered stops.
Group setup instructions by assistant. The settings in GPeeks supply the correct
path for the user's Mac.

On a grey panel, the group states a start time. The assistant checks it against the last
cable car in their notes and offers to make a change. The buttons switch the conversation
and the app window together, from the original plan to the one the group agreed to.
Give examples of what the assistant can do with the open plan, including Route report.
Explain what happens to edits and route data beside links to the relevant documentation.

Keep the skill for work on a closed file at the end, with a secondary download button.
The ZIP comes from `Contrib/Skills` when the site is built. There is only one copy.

### The page of the features

The dark opening leads to six chapters at `/features/`. A white row of links stays at
the top as the page scrolls. A thin orange line marks the current chapter. Selecting a
link scrolls to the chapter in the same 300 ms as the line moves. On small screens
the links scroll horizontally to keep the selection in view. Each chapter starts with
its number and name, followed by a question or an action.

1. Daylight and time planning. Show the app's exported profile across the page, with a choice
   of three start times below it. Pair the stage table and cut-offs with their explanations.
2. Waypoints and supply. Walk through a search for water, show the waypoint editor and
   finish with a zoomable Karoo check at `#device`. The home page shows real device
   screens. The check shows the names and types GPeeks writes and predicts Karoo symbols.
3. MCP. On the dark contour band, show the assistant and the open route together. Keep
   the explanation and the link to the connection instructions below the pictures.
4. Route analysis. Use a two-column gallery with a full app window and a short explanation
   for each feature. On phones each item has a row of its own.
5. Time estimates. Use the picture controls to switch between the three sports.
6. GPX files and exports. Keep the final reference compact, with links to the full details.

Keep each image whole. Buttons sit below the image. When space is tight, reduce the
horizontal padding on the buttons and allow the group to scroll. A section at a link target
starts below the navigation. Explain the time at each point in the daylight chapter
and how the plan travels with the file in the GPX chapter.

### Footer

White, with a hairline above it that runs over the whole width of the window. The name and one sentence on the left, two or three short
lists of links on the right (navigation, project, data and privacy), and a last line in
Small with the credits that `Documentation/external-services.md` asks for.

### Contour lines

Every dark band has the contour lines of a made-up landscape on it, the
same ones the dashboard of GPeeks draws behind its cards: thin white lines at 5.5 %, every
fifth one a little thicker at 11 %. They are decoration and lie on `--ink` only, never on
white or grey, and never on a picture.

They are not a picture somebody drew: `src/contours.ts` works them out with the formula of
`ContourBackground` in `Sources/GPeeks/Dashboard.swift`, and the build writes them into one
file, `contours.svg`. The glow the dashboard has behind its lines is left out, since the site
has no gradients. `DarkBand.astro` is the band with the lines. The header above it is plain ink, without lines; the hairline below
the header is where they begin.

### Title band

Features and Documentation share the same dark title band. Show only the white
title at the same size as GPeeks on the home page, with 40 px above and below on
phones and 64 px from tablet width. On narrow phones, use the width axis of Mona
Sans to fit Documentation on one line while keeping the same type size.
The introduction to the documentation and the link to Features sit on white below
the band, aligned with the list of documents.

Individual articles use Heading 1 with a link back to Documentation underneath
in Label type.

The title stands at the left edge of the container, straight below the logo, on every page.
That edge is the line all headings of a page keep to: the title on the band, the heading of
each section, the name of each group. Text and lists start at a second line, the fifth column
of the grid. So a page has two edges and no more, and a heading always stands out to the left
of what it is the heading of. Nothing is centred, and no heading is moved by a margin of its
own.

### The list of the documents

"Documentation" (`docs/index.astro`) lists the documents in groups, each built as a section
is: the name of the group as a Heading 2 in the first four columns, and from the fifth column
a row for each document between hairlines, with its title in Heading 4, one line about it in
Text where there is one, and an arrow at the right (→ for a page of the site, ↗ for a file on
GitHub). 100 px between the groups. On a phone and a tablet the name stands above its list.

The groups, their order and the lines about the documents are those of the section
"Documentation" of `README.md`, which the site reads (`docs.ts`); there is no second list. A
document that the README does not list stops the build.

### A page of the documentation

The site renders the Markdown files in `Documentation/` and the repository's
`CONTRIBUTING.md` in place. The latter appears at `/docs/contributing/` under its
own heading, “Working on GPeeks”. All articles use the `prose` class in `global.css`.

- A title band, then one column of 800 px at most that starts at the fifth column of the grid,
  to the right of the line the title stands on. The text does not use the whole width.
- The first heading of the document is its title and stands on the band, not in the text.
- Running text is Text large. `##` is a Heading 2 with 64 px above it, `###` a Heading 4 with
  40 px, `####` a Label with 32 px: the steps are larger than between the headings of a
  section, so that three levels can be told apart in a long text.
- On a desktop the four columns left of the text hold the contents of the document: its
  `##` and `###` headings as links, in Small type and `--text-muted`, the `###` ones set in
  by 16 px, 8 px between them, in three columns' width. The list stays in view while the text
  scrolls, and scrolls in itself where it is longer than the window. The heading being read is
  in ink and weight 500. Below the list, after 24 px and a hairline, is a link back to the list of the documents, in
  the same type. A document with fewer than two headings has no list. Not on a phone or a tablet. The headings are those
  Astro gives with a rendered document, and a few lines of script mark the one being read:
  no library is needed for it.
- **Tables:** no outer border, a hairline below every row, the head in weight 500 on
  `--panel`, cells in Text with 12 px by 16 px of padding, set at the top. In two-column
  tables, give the first column at least `12ch`. Use maximum widths of `32ch` and `50ch`
  on the body cells so long descriptions still leave room for commands. Let long file
  names and commands wrap inside their cells. On phones, allow headings to wrap and
  reduce the side padding in these tables to 8 px. A wide table scrolls in itself.
- **Code:** inline on `--panel` with 2 px by 4 px of padding, in ink; a block on `--panel` with
  24 px of padding, square, 14 px, and it scrolls in itself. Syntax is coloured by one light
  theme (`github-light`).
- **Quotes:** a block in `--ink` with white text set in the middle, 40 px of padding above and
  below.
- **Lists:** the marker in `--text-muted`, 8 px between items.
- **Links** use the same underline as links in running text. Keep Markdown links relative
  to the source file for GitHub. The site uses the documentation collection to find the
  corresponding page and preserve any section anchor (`docs.ts`).

## Motion

- Colours of links and buttons change in 0.2 s. An arrow in a button moves 4 px to the right
  on hover.
- Nothing fades or slides in while scrolling, and nothing moves by itself: the page is to be
  all there when it is loaded.
- With `prefers-reduced-motion` there is no movement at all.

## Accessibility

- Text has a contrast of at least 4.5 : 1, which the colours above keep to when they are used
  as the table says.
- Every link and button shows a focus ring: 2 px in `--ink` (white on a dark band), 2 px away
  from the element.
- A button is at least 44 px high. A card that is a link is one link, not three.
- Headings follow one another without a gap in their levels, and a page has one `<h1>`.

## In the code

- **Tailwind** (version 4) for all CSS. The values above are its theme, in one file,
  `src/styles/global.css`, loaded by `Base.astro`. Tailwind's own colours, type sizes,
  breakpoints, radii and shadows are switched off there, so a class can only name what this
  document has: `text-ink`, `bg-panel`, `border-line`, `text-h1`, `tablet:`, `desktop:`.
- Space is Tailwind's scale of 4 px, of which only the steps above are used: 1, 2, 3, 4, 5, 6, 8,
  10, 12, 16, 20, 25 and 31.
- A value in square brackets (`w-[37px]`, `text-[#333]`) is a value that is not in this
  document, and is not written.
- `page` is the container and `section` the space above and below a section; both are
  utilities of our own in `global.css`. The styles of plain elements (headings, focus) are in
  its base layer.
- A component of this document is one `.astro` file in `src/components`, named as it is here
  (`Card.astro`, `GreyPanel.astro`), with Tailwind classes in its markup and no `<style>`.
- **Alpine** for the little that needs JavaScript: so far the buttons of the picture steps. It is
  started in `Base.astro`. What only works with it has the attribute `x-cloak` and is not
  shown without it. **HTMX** only if a page ever has to
  fetch something, which is not expected.
- The font comes from a package (`@fontsource-variable/mona-sans`) and is built into the site.

## What is still open

- Which icons: our own drawings or one open set.
- Whether there are figures worth showing on the home page.
- The favicon is still the one of the Astro starter; it is to be the icon of the app.
- A dark variant of the whole site.
