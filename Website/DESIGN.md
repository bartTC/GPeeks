# The design of the GPeeks website

How the website in `Website` is to look, and why. It is the reference for every page and
component: a value that is not here is not used, and a new one is added here first.

In short: much white, one near-black ink, one typeface in a medium weight, square pictures,
hairlines, and grey panels that sit off the grid. This document is the source of the design.
A new idea is measured against the principles below and then written down here.

Built so far: the theme, the styles of plain elements, the header, the footer, the title band,
the contour lines, the pages of the documentation and the hero of the home page (`src/styles/global.css`,
`src/components`, `src/layouts/Base.astro`, `src/pages`). Everything else is still to come.

## Principles

1. **The app is the picture.** The pages live from large pictures, and these are the
   screenshots of GPeeks (`Screenshots/en`), shown large and never decorated. There are no
   stock photos and no illustrations.
2. **One ink, one typeface.** Near-black on white, a handful of greys, and Mona Sans in two
   weights. Hierarchy comes from size and space, not from colour or bold type.
3. **Colour belongs to the route.** The only colour of the site itself is the red of the track
   on the map, and it is used as a line, never as a surface. Every other colour on a page comes
   from a screenshot.
4. **Square and flat.** No rounded cards, no shadows, no gradients. What separates two things
   is space, a hairline or a grey panel. Only buttons are round.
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

On a dark band the same roles are: `--paper` for headings and buttons, `#dbd3d3` for running
text, `rgb(255 255 255 / 0.2)` for hairlines.

- The greys are warm (a little red in them). Do not mix in a neutral or blue grey, with one
  exception: `--panel` is slightly cool, which sets it apart from white.
- `--track` is the red GPeeks draws a track in. It is a line of 2 px: the rule beside the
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

- Display is for the one heading of the home page. Every other page starts with Heading 1.
- A heading is short enough for two lines on a desktop, and is set with `text-wrap: balance`.
- Running text is never wider than 580 px next to something else, and 800 px on a page of the
  documentation.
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
- **Steps of space:** 4, 8, 12, 16, 24, 32, 40, 48, 64, 80, 100, 124 px. Nothing in between.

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
  (`border-radius: 999px`) for buttons and for the round arrow buttons. Nothing in between.
- **Lines:** 1 px in `--line`, across the whole width of what they belong to. A line stands
  above a card, below the header, between the rows of a list. A box with a border on four
  sides does not exist.
- **Shadows:** none. The one exception is the window of a screenshot, which brings its own.
- **Icons:** line drawings with a stroke of 1.5 px in `--ink`, 24 px in text and 48 px on a
  card. They are our own SVG files or from one open set, not SF Symbols, which may not be used
  on a website. Which set is still to be decided.

## Pictures

- A screenshot of the app is shown as it was taken by `just screenshots`: the whole window,
  with its own corners and shadow, on `--panel` or on a dark band, never on white, where the
  dark window looks cut out.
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
and the name on the left, the navigation beside it, one primary button on the right
("Download"). 100 px high on a desktop, with a hairline below it that runs over the whole width of
the window. Above a dark band it is in plain `--ink` with white text, without the contour lines;
everywhere else it is white with ink text. It does not stick to the top. On a phone the navigation is a list
below the logo that a button opens; without JavaScript it is simply shown.

### Buttons

| Kind | On white | On a dark band |
|---|---|---|
| Primary | ink, white text | white, ink text |
| Secondary | white, 1 px `--line`, ink text | transparent, 1 px white at 40 %, white text |

Fully round, 48 px high (56 px in the header and the hero), 28 px of padding left and right,
Label type. A primary button that leads somewhere ends in an arrow "→"; a secondary one has
none. There is one primary button in a group, and at most two buttons side by side. On a
phone they are as wide as the column and stand below each other. Hover: the primary one turns
to `--ink-soft`, the secondary one gets an ink border; the change takes 0.2 s.

A link in running text is ink and underlined, with the underline 1 px thick and 3 px below the
text. On hover it turns to `--text-muted`.

### Head of a section

A Heading 1 on the left, over five to six columns, and its text either below it or in the last
four columns on the right, level with the heading. Buttons stand below the heading. A section
has no small label above its heading and no number.

### Hero

The home page starts with a dark band in `--ink` over the full width, on which the header
stands too. On the band: the Display heading, with a rule of 2 px in `--track` after its last
word, a text of three lines at most, and later two buttons. Here the rule is the track of a
route; it is the one place where the site draws something of its own.

Below the text stands a screenshot of the whole window, as wide as the container; on a
desktop it stands 80 px in from each side. It hangs
out of the band by the space of a section, onto a grey panel that follows the band: the
window lies across the edge between the two.

### Card

For what GPeeks shows (the profile, the climbs, the supply, the time estimate). A hairline on
top, then 24 px of padding, an icon of 48 px, a Heading 4, a text of three or four lines. Where
the card leads to a document, an arrow "↗" stands in its top right corner and the whole card is
the link. Three in a row on a desktop, two on a tablet, one on a phone. The columns may start
at different heights (48 px apart); the rows of one column do not.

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

A band in `--ink` over the full width, once on a page and before the footer: a Display-sized
sentence, a hairline, then the buttons on the left and a short text on the right. For the one
thing the page asks of the reader, which is to download GPeeks or to read its source.

### Footer

White, with a hairline above it that runs over the whole width of the window. The name and one sentence on the left, two or three short
lists of links on the right (the documentation, the source, the licences), and a last line in
Small with the credits that `Documentation/external-services.md` asks for.

### Contour lines

Every dark band at the top of a page has the contour lines of a made-up landscape on it, the
same ones the dashboard of GPeeks draws behind its cards: thin white lines at 5.5 %, every
fifth one a little thicker at 11 %. They are decoration and lie on `--ink` only, never on
white or grey, and never on a picture.

They are not a picture somebody drew: `src/contours.ts` works them out with the formula of
`ContourBackground` in `Sources/GPeeks/Dashboard.swift`, and the build writes them into one
file, `contours.svg`. The glow the dashboard has behind its lines is left out, since the site
has no gradients. `DarkBand.astro` is the band with the lines. The header above it is plain ink, without lines; the hairline below
the header is where they begin.

### Title band

What a page of text starts with: a dark band in `--ink` over the full width, on which the
header stands too, in white. On it the title of the page as a Heading 1 in white, in the same
column as the text below, and under the title a line in Label type that says where the page
belongs ("Documentation", a link to the list). No picture.

### A page of the documentation

The documents of `Documentation/` are rendered as they are, so their look is the look of plain
Markdown. It is the class `prose` in `global.css`.

- A title band, then one column of 800 px in the middle of the page. The text does not use
  the whole width.
- The first heading of the document is its title and stands on the band, not in the text.
- Running text is Text large. `##` is a Heading 2 with 64 px above it, `###` a Heading 4 with
  40 px, `####` a Label with 32 px: the steps are larger than between the headings of a
  section, so that three levels can be told apart in a long text.
- **Tables:** no outer border, a hairline below every row, the head in weight 500 on
  `--panel`, cells in Text with 12 px by 16 px of padding, set at the top. A wide table
  scrolls in itself.
- **Code:** inline on `--panel` with 2 px by 4 px of padding, in ink; a block on `--panel` with
  24 px of padding, square, 14 px, and it scrolls in itself. Syntax is coloured by one light
  theme (`github-light`).
- **Quotes:** a block in `--ink` with white text set in the middle, 40 px of padding above and
  below.
- **Lists:** the marker in `--text-muted`, 8 px between items.
- **Links:** ink and underlined, as everywhere in running text.

The list of the documents has the same band and column: one row for each document, its title
as a Heading 4 with an arrow "↗" at the right end, and a hairline between the rows.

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
- Space is Tailwind's scale of 4 px, of which only the steps above are used: 1, 2, 3, 4, 6, 8,
  10, 12, 16, 20, 25 and 31.
- A value in square brackets (`w-[37px]`, `text-[#333]`) is a value that is not in this
  document, and is not written.
- `page` is the container and `section` the space above and below a section; both are
  utilities of our own in `global.css`. The styles of plain elements (headings, focus) are in
  its base layer.
- A component of this document is one `.astro` file in `src/components`, named as it is here
  (`Card.astro`, `GreyPanel.astro`), with Tailwind classes in its markup and no `<style>`.
- **Alpine** for the little that needs JavaScript, such as opening the navigation on a phone.
  It is added with the first component that needs it. **HTMX** only if a page ever has to
  fetch something, which is not expected.
- The font comes from a package (`@fontsource-variable/mona-sans`) and is built into the site.

## What is still open

- Which icons: our own drawings or one open set.
- Whether there are figures worth showing on the home page.
- The favicon is still the one of the Astro starter; it is to be the icon of the app.
- A dark variant of the whole site.
