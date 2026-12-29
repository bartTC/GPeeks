# The design of the GPeeks website

Use this guide when adding a page, changing a component or choosing a
screenshot. Record new design decisions here and keep the shared values in
`src/styles/global.css`.

Open the [local style guide](http://localhost:4321/styleguide/) to see the
theme, live examples, design rules and source code together.

**Contents**

1. [Principles](#principles) · [Design goals](#design-goals),
   [reuse](#consistency-and-reuse) and [what goes where](#what-goes-where)
2. [Foundations](#foundations) · [Colour](#colour), [type](#typography),
   [grid](#spacing-and-grid), [pictures](#pictures) and [motion](#motion)
3. [Components](#components) · [Page layout](#page-layout),
   [content blocks](#content-blocks), [controls](#controls) and
   [images and demos](#images-and-demos)
4. [Pages](#pages) · [Home](#the-home-page), [Features](#features),
   [Companion](#companion), [MCP](#the-mcp-server), [Download](#download) and
   [Documentation](#documentation)
5. [Implementation](#implementation) · [Files](#file-structure),
   [styling](#styling-conventions) and [adding a component](#adding-a-component)
6. [Checks](#checks) · [Responsive layout](#responsive-layout),
   [accessibility](#accessibility-checks), [content](#content-and-pictures) and
   [catalogue](#component-catalogue)

## Principles

### Design goals

Show what GPeeks does with route data. Name the feature in the heading, show the
result in the app window and explain it in the caption. In a comparison,
identify the setting that changed and its effect on the result.

Keep the site quiet around the pictures. Use the same layout and controls for
similar comparisons, such as departure times and break durations.

### Content and language

Write factual descriptions in plain English. Explain what the app does, what it
displays, how it works and where its limits are.

- Lead with the subject or feature. Use descriptive headings and declarative
  sentences. Keep rhetorical questions, conversational openings, sales pitches
  and promotional claims out of the copy.
- Avoid addressing the reader personally. Do not invent a situation or assume
  what someone wants, thinks or feels. Cut sentences that serve only to build
  rapport.
- Use examples to explain behaviour. Base them on the data in the screenshot or
  demo. For a stop, give the duration and the resulting change in arrival time
  or margin at the next cut-off.
- Name the action in a control or setup instruction. For example, “Open
  Companion” describes what the button does.

Use English for example routes, controls and image descriptions too. Preserve
proper names, credits and verbatim transcripts, including questions in a
conversation.

### Choosing a layout

1. **Use space for hierarchy.** Set Mona Sans in near-black on white. Separate
   sections with space, hairlines or a change of background. Keep the page flat
   and square, preserving the shape and depth of the windows it shows.
2. **Choose the layout for the example.** Use steps for a comparison, a pair for
   two views of one plan, a gallery for independent tools and rows for a quick
   reference. Reserve the slanted grey panels for features with a picture beside
   the explanation.
3. **Give the pictures room.** Show the window, device or panel that displays
   the result. Put the main choice and its caption below the picture. Use small
   dots on the picture for optional views of the same result.
4. **Keep the first view useful.** A reader can follow the page and its links
   without JavaScript. Controls add comparisons, zoom and playback.

### Consistency and reuse

Start with the example and look for the closest match in the
[component catalogue](#components). Keep the position, labels and behaviour of a
familiar control consistent wherever it appears.

| What the reader needs to do            | Start with                          | What changes between examples           |
| -------------------------------------- | ----------------------------------- | --------------------------------------- |
| See what one change does to a plan     | [PictureSteps](#picturesteps)       | Frames, labels and captions             |
| Look at two views of a plan together   | [Pair](#pair)                       | The two pictures and what connects them |
| Explore independent tools in any order | [Gallery](#gallery)                 | The items and their destinations        |
| Switch topics in one picture area      | [FeatureShowcase](#featureshowcase) | The topics and optional views           |
| Find a technical explanation           | [TextLink](#textlink)               | The subject of the linked article       |

To compare arrival times with and without a stop, keep the same window, crop and
controls in both steps. Change the stop and give the new margin at the cut-off
in the caption.

Use existing options and slots before adding a variant. A variant should solve a
recurring layout or interaction problem, such as comparing dialogs over a fixed
window. Keep a change of wording, route or picture on the page. When a new
pattern is warranted, describe when to choose it over its nearest alternative
and give it a live example.

### What goes where

**Page**

: **What to show**

[Home](#the-home-page) · `/`

: Introduce the planner, follow waypoints from the Mac to a bike computer and
link to Features.

[Features](#features) · `/features/`

: Show terrain, time estimates, stops, daylight, cut-offs, assistant planning
and GPX files.

[Companion](#companion) · `/companion/`

: Show the original waypoints and notes in a simulated ride. Give the limits as
much space as the features.

[MCP](#the-mcp-server) · `/mcp/`

: Show the built-in server and an example with an open route before setup.
Describe the optional skill at the end.

[Download](#download) · `/download/`

: List the latest DMG and its changes, followed by earlier versions.

[Documentation](#documentation) · `/docs/`

: Introduce the technical reference and link to the articles maintained with the
code.

Give each detailed example one home. Link directly to it from the other pages.
The concepts behind GPeeks belong beside the features they explain. The optional
skill lives at `/mcp/#skill`. Keep both out of the main navigation.

## Foundations

### Colour

The names below are the suffixes of the Tailwind theme variables in
`global.css`. For example, `ink` is `--color-ink`, used through `text-ink` and
`bg-ink`.

| Name           | Value                    | Used for                                                          |
| -------------- | ------------------------ | ----------------------------------------------------------------- |
| `black`        | `#000000`                | Secondary button fill over contour lines                          |
| `ink`          | `#151314`                | Headings, buttons, dark bands                                     |
| `ink-soft`     | `#2b2528`                | Hover on a dark button                                            |
| `text`         | `#4d464a`                | Running text                                                      |
| `muted`        | `#766c72`                | Secondary labels, contents and credits                            |
| `line`         | `#dbd3d3`                | Hairlines, borders and resting text-link underlines               |
| `panel`        | `#f5f6f8`                | Grey panels, code and table heads                                 |
| `paper`        | `#ffffff`                | Page, titles on dark bands and selected pills                     |
| `on-dark`      | `#dbd3d3`                | Running text on dark bands                                        |
| `line-on-dark` | `rgb(255 255 255 / 0.2)` | Hairlines on dark bands                                           |
| `track`        | `#ff3b30`                | Trail, device arrow, MCP setup line, current page and device view |
| `action`       | `#f26500`                | Hover and focus underlines, active Features chapter               |
| `marker`       | `#ffe45c`                | Highlighter behind a word                                         |

Keep the warm greys and the slightly cool panel in both system appearances. Use
red and orange for marks and lines. Keep their labels in ink or white for
contrast. The lightest text colour on white is `muted`.

### Typography

Serve **Mona Sans** (GitHub, SIL Open Font License) locally from
`@fontsource-variable/mona-sans`. Fall back to `system-ui, sans-serif`. Set code
in `ui-monospace, "SF Mono", Menlo, monospace`. Use 500 for headings, buttons
and labels, 400 for running text and 700 for `<strong>` in prose. Keep headings
in sentence case.

The examples below are rounded pixel sizes at three viewport widths. The theme
uses `rem` and `clamp()` to scale continuously between 390 and 1200 px.

| Style      | 390 px | 810 px | 1200 px | Line height | Weight | Colour |
| ---------- | ------ | ------ | ------- | ----------- | ------ | ------ |
| Display    | 48     | 70     | 90      | 1.04        | 500    | ink    |
| Title      | 40     | 57     | 72      | 1.08        | 500    | ink    |
| Heading 1  | 34     | 44     | 54      | 1.22        | 500    | ink    |
| Heading 2  | 28     | 31     | 34      | 1.29        | 500    | ink    |
| Heading 3  | 20     | 24     | 28      | 1.42        | 500    | ink    |
| Heading 4  | 18     | 21     | 24      | 1.1         | 500    | ink    |
| Text large | 16     | 17     | 18      | 1.66        | 400    | text   |
| Text       | 16     | 16     | 16      | 1.66        | 400    | text   |
| Small      | 14     | 14     | 14      | 1.71        | 400    | muted  |
| Label      | 16     | 17     | 18      | 1.1         | 500    | ink    |

- Match **GPeeks**, **Features**, **Companion**, **MCP Server** and
  **Documentation** at every width with `text-display desktop:text-title`. This
  gives each page a 72 px title on desktop. The introductions on Home, Companion
  and MCP use `text-title` throughout.
- Choose the heading level for the document outline and the size for its role.
  Balance headings across lines. An `h2` starting a chapter can use `text-h1`.
- Use `max-w-measure` (580 px) beside an image, `max-w-lead` (750 px) in the
  hero and `max-w-doc` (800 px) for an article. Align numbers in tables with
  `tabular-nums`.

### Spacing and grid

- **Container.** The page is at most 1316 px wide, including 24 px of padding on
  each side (20 px on phones). That leaves up to 1268 px for content.
- **Grid.** Use 12 columns with 24 px gaps. Use halves, thirds or five columns
  of text beside seven columns of pictures.
- **Breakpoints.** Start with a single column on phones. At 810 px, pairs and
  galleries can sit side by side. At 1200 px, use the full grid for the hero,
  features and article navigation. Keep the hero's overlap onto white at every
  width.
- **Spacing.** Use the 4 px scale. The table gives the defaults for a full
  section. The title bands and compact home page sections use less vertical
  space.

| Where                               | Phone | Tablet | Desktop |
| ----------------------------------- | ----- | ------ | ------- |
| Above and below a section           | 64    | 100    | 124     |
| Heading of a section to its content | 40    | 48     | 64      |
| Between cards and columns           | 24    | 24     | 24      |
| Heading to its text                 | 16    | 16     | 16      |
| Text to its buttons                 | 24    | 32     | 32      |
| Between two buttons                 | 12    | 16     | 16      |

### Shapes

- Keep bands, code blocks, tables and full-width panels square. Use fully round
  buttons, selection pills and circular controls. Preserve the corners of app
  screenshots.
- A 1 px hairline separates the header, cards and list rows. Leave the sides of
  cards open.
- Use simple arrows for links and the custom SVG trail for the brand. Hide
  decorative marks from screen readers.

### Icons and illustrations

Use the same arrow for the same destination throughout a section. In a
[documentation list](#documentation), → leads to an article on the site and ↗ to
a repository file. In product copy, let [TextLink](#textlink) add the
information icon for a documentation link. Keep the whole phrase clickable and
let the words carry the meaning without the icon.

Use [Trail](#trail) and [TrailMarker](#trailmarker) to lead the eye through an
illustration. Keep the red line clear of captions and controls. When a reader
needs to recognise a particular button or menu, show it in the actual app
window. A decorative trail can move to fit the page. A waypoint on a screenshot
must stay on the route as the picture resizes.

### Marker

Use `<mark>` to pick out a word or short phrase, such as “planner” in the
opening. On Features, highlight one phrase per chapter heading. Keep the marked
text in ink even on the dark “Talk to your route” band. Leave documentation and
page titles unmarked.

The uneven yellow stroke in `global.css` extends a quarter of an em past the
text and repeats on each line. Keep the SVG fill and `--color-marker` in sync.

### Links

Use these three link styles consistently.

| Context                                        | Class or selector | At rest                 |
| ---------------------------------------------- | ----------------- | ----------------------- |
| A next step such as “Connect your assistant →” | `.action-link`    | No underline            |
| A reference such as “How the estimate works”   | `.text-link`      | 1 px hairline           |
| An inline link in a documentation article      | `.prose a`        | 1 px in the text colour |

On hover or keyboard focus a 2 px orange line grows from the left across the
full link in 250 ms. Each line of a wrapping link gets its own underline.
Navigation and whole-row links have their own selection and hover treatments.

### Pictures

- Use the supplied app windows and exported profiles in `Screenshots/en`. Show
  the whole window by default. When only one panel matters, show that panel at
  the same crop in every step and in the lightbox. Keep axes, labels and the
  last row visible. Preserve the proportions with `object-contain` inside a
  fixed frame.
- Use `screenshot-shadow` on the hero, feature pictures, comparisons and
  gallery. The two drop shadows follow the window outline and can extend beyond
  the grid. Give the app beside the bike computers the deeper `window-stack`
  shadow. Centre the export window over the map at 88% of the map width. Give it
  its own `screenshot-shadow` in both the page and the lightbox.
- Supply dimensions and responsive image sizes. Describe the visible result in
  the alt text, including the difference between steps. Keep explanatory copy
  and links below a comparison. Make app windows and real device screens
  zoomable with `data-zoom`.

### Motion

| Interaction                         | Timing | Behaviour                                                               |
| ----------------------------------- | ------ | ----------------------------------------------------------------------- |
| Buttons and navigation links        | 200 ms | Change colour or move the arrow.                                        |
| Text and action links               | 250 ms | Grow the orange underline from the left.                                |
| Pills, underlines and chapter jumps | 300 ms | Move and resize the selection as the view changes.                      |
| Documentation articles              | 180 ms | Fade between articles with the sidebar in place.                        |
| Lightbox                            | 150 ms | Fade in the decoded picture and background together. Close immediately. |

Keep sections visible on load. Play the [agent window](#agent) and the
[waypoint menu](#waypointmenu) only in view. With reduced motion, show the
completed conversation, leave the menu open and use ordinary anchor navigation.

### Accessibility

- Keep text contrast at or above 4.5:1. Use a 2 px focus outline in ink on light
  surfaces and white on dark ones. Offset it by 2 px, inside clipped bars as
  needed.
- Give each page one `h1` and keep heading levels in sequence. Use a single link
  for each linked row. Name the subject in each reference link.
- Keep ordinary buttons at least 44 px high. Give every control group a name.
  Keep the visible indicator in sync with the accessible selection. Exclude
  inactive pictures from keyboard navigation.
- Check keyboard navigation, the reduced-motion view and the first view without
  JavaScript when changing an interactive component.

## Components

Keep page layout in the components and the order, copy and links on each page.
The [local style guide](http://localhost:4321/styleguide/) follows the groups
and order below. Each example shows the opening paragraph and folds the rest
under **Design rules**. The page filter follows nested and optional components.
The style guide page is built with the site, for gpeeks.app too, at
`/styleguide/`. It is no page of the site: nothing links to it, the sitemap
leaves it out and it asks robots not to index it.

### Page layout

#### Header

Use the same header on every public page for navigation and the main download.

Keep the 44 px app icon and name together on the left. Centre Features, MCP,
Companion and Documentation and place Download on the right. Mark the current
page with a 2 px track-red rule, including Documentation on an article. The
header is plain ink above the contour band, with a hairline between them.

Use a plain Download link in Label type so the filled button stands out on the
download page. Place a 1 em download icon 8 px after the text. On hover or
keyboard focus, move the arrow 2 px towards the tray. Keep the tray fixed and
omit the movement when reduced motion is enabled.

From tablet width the row is 80 px high. On phones the links have a second row
and the download stays beside the logo. Below 352 px, narrow the navigation type
to keep all four links on one line. Read the links and download target from
`src/site.ts`.

In the browser tab, keep just the orange waypoint and its white ring on a
rounded green-to-teal tile. Omit the route, contour lines and cutlery at this
size. Use `Shared/Icons/favicon.svg` as the source for the 16, 32 and 48 px
sizes in `favicon.ico`.

On an iOS home screen, show the whole app icon:
`Shared/Icons/apple-touch-icon.png`, 180 px, square and opaque to its corners,
which iOS rounds itself. Export it from `Shared/Mac/AppIcon.icon` with
`just repo icons` after the icon changes. The theme colour is ink, since every
page starts on a dark band.

#### ArticleNav

Use the article list to switch topics without returning to the documentation
overview.

Use the categories and optional groups from the Documentation index in
`README.md`. Show the article count beside each category. Open the category
containing the current article and mark the article with a red dot and
medium-weight ink text. Opening another category closes the first. Keep the list
in view as the article scrolls. On phones, put the categories in the Articles
menu. Time breakdown and Companion replay use the compact menu at every width to
keep the full page available for the tools.

Align each group heading with the article titles. Set it in ink at 15 px with
weight 620. Leave 6 px below it and 24 px between groups. Separate categories
with space and reserve the left margin for the current article's red dot.

#### ChapterNav

Give long pages a row of links to their main chapters.

Features, Companion and MCP share `ChapterNav.astro`. Each page supplies its own
ordered list of section IDs and labels. The white bar uses the same marker with
real anchor links. On phones the bar is 56 px high with at least 12 px between
links and scrolls away with the page. From tablet width it sticks to the top, 64
px high with at least 24 px between links. Keep each chapter in a top-level
section.

On Features, Companion and MCP, mark the selected chapter for the entire jump.
Land at the top on phones and below the sticky bar on larger screens. Keep the
active link in view by scrolling the bar horizontally when needed. Let wheel,
touch, keyboard and history navigation interrupt the jump. When the reader
scrolls normally, follow the chapter in view.

Show [BackToTop](#backtotop) only while the bar is sticky.

#### BackToTop

Return to the main header from the footer or a sticky chapter bar.

Once the bar sticks, show the footer’s round `BackToTop.astro` arrow 8 px from
the left edge of the viewport. Keep it outside the scrolling links and reserve
its space when the page margin is too narrow, so the links stay put. The arrow
returns to the main header and moves keyboard focus there.

#### Footer

Collect the project, documentation and privacy links at the end of each page.

Use a white footer with a hairline above it. Put the name and a short
description on the left and three lists on the right, headed GPeeks, Project and
Data & privacy. Below the description, say that GPeeks is free and where its
official downloads are.

Project ends with the legal notice and Data & privacy with the privacy policy, a
section of the same page. Link to the policy through `/go/privacy` throughout
the site. The last row carries the small print as one paragraph, so that it
wraps as one text: the note that GPeeks is a planning aid and independent of the
makers it names, the credits from `Documentation/external-services.md` and a
link to the terms. Wrap it with `text-pretty`. A 48 px circular link back to the
top stands beside it.

#### Hero

Introduce the app on the home page with its name, trail and a complete Mac
window.

The home page starts on the dark contour band. The name and trail sit above the
short description in five columns. The app fills the other seven and reaches 64
px into the white below. Below desktop width the screenshot follows the text,
extending 40 px onto white. On very narrow screens the trail may wrap below the
name. The download stays in the header.

#### TitleBand

Start an overview or a standalone page with its title on a dark band.

- **Overview.** Features, Companion, MCP Server and Documentation use
  `TitleBand.astro` with `overview`. Show only the white title, aligned with the
  logo. Leave 40 px above and below it on phones and 64 px from tablet width.
  Narrow the letters on small screens with the font's width axis so
  “Documentation” fits at the shared size.
- **Interactive tools.** Time breakdown and Companion replay use `compact` with
  24 px above and below Heading 1. Place the article menu opposite the title and
  let it wrap below on phones. Keep the first example within reach on a laptop
  screen.

#### Opening

Introduce Home, Companion or MCP with a short description beside a highlighted
title.

Home, Companion and MCP share `Opening.astro`. Pair a left-aligned Title with
three paragraphs on the right. Align both columns at the top on desktop and
stack them on smaller screens. Highlight one phrase in yellow and use
medium-weight ink for emphasis in the paragraphs.

On Home, allow room for the overlapping hero and highlight “planner”. On MCP,
use `chapterId="overview"` directly below the chapter bar and highlight “AI
assistant”. Leave 40 px below the text on phones and 64 px on larger screens.

#### DarkBand

Place light content over a dark contour map across the full viewport.

Use `DarkBand.astro` for the dark openings, the MCP demonstration within
Features and the closing download bands. The contour lines begin below the
header hairline. `src/contours.ts` uses the dashboard's terrain formula to
generate `contours.svg` at build time. Draw thin white lines at 5.5% opacity and
every fifth line at 11%. Keep them on ink, behind the content.

#### DividerBand

Mark a change of topic within a long page with a short, tilted heading.

Keep the heading to one or two words. Highlight the entire phrase and tilt it
only on desktop. Use the full width of the contour band and leave it free of
supporting text and buttons.

#### CallBand

Close a page with the download and the minimum macOS requirement.

`Base.astro` places the band before the footer on Features, MCP and all
documentation pages. Follow “Plan your next route with GPeeks.” with a hairline,
one Download GPeeks button and the Mac requirement. On Home, pass the compact
variant through the `closing` slot to include the source code and data handling
links.

### Content blocks

#### FeatureChapter

Group related feature examples under one chapter heading.

Place the chapter heading on white above its panels. Start each chapter with the
explanation on the left and the visual on the right. Alternate the sides
automatically between successive panels in that chapter. Keep the grey
background behind the explanation.

#### Feature

Explain one feature beside a screenshot or a comparison.

On desktop give the picture seven columns. Centre the five-column explanation
vertically beside it. Use an `h3` in Heading 2, then 20 px of space before the
Text large paragraphs.

The grey panel extends from the text edge across three fifths of the viewport,
behind part of the picture. Its inner edge slopes by 80 px. Keep the slope in
the same direction on both sides. Leave 20 px between panels.

When stacked, slope the bottom edge of the grey background. Put the explanation
first, then the picture with 32 px between them. Allow 40 px above and below on
phones and 64 px from tablet width.

For a demonstration over a screenshot, use the `picture-overlay` slot of
`Feature.astro`. Let clicks pass through to the screenshot. Mark the part to
keep in the enlarged view with `data-zoom-overlay` and position it relative to
the image.

#### SplitSection

Put a five-column explanation beside a seven-column visual.

Use a slanted panel inside [FeatureChapter](#featurechapter). Pass a title when
the panel needs its own heading. For time estimates, use the chapter heading
alone. Centre the explanation vertically beside the picture and stack it first
on smaller screens.

#### CompanionPhone

Frame the embedded Companion simulator with its own clock and date.

Keep the status bar above the frame. Use simulated time and decorative signal
and battery icons. The surrounding page owns the playback controls.

#### DemoSection

Give one demonstration a full-width background and its own heading.

Use a grey panel for a demonstration with an optional short, centred caption.
When the example already has a heading, omit the separate title above it. For a
pair of views on a dark band, let the pair handle the width and captions.
Highlight a phrase in the heading on Features.

#### FeatureShowcase

Present related features in one shared picture area with a list of topics.

Show one description at a time. From tablet width, give the list five columns
and the selected screenshot seven. On phones place the screenshot under its
description. Open the first topic by default and honour direct links to each
topic. Readers can choose a heading or swipe the picture to change topics.

Keep optional views, such as map styles, beside the explanation as named
buttons. Leave the picture clear for zooming. Keep the current screenshot
visible until the next one is decoded. Switch directly without fading, and
ignore late results after another selection. Use [Gallery](#gallery) when
readers need several pictures visible at once.

#### Gallery

Use a gallery for independent tools that readers can explore in any order.

Give each item its own link target, picture, heading and short explanation. Use
two columns from tablet width. For a comparison within a tile, place the
[step controls](#picturesteps) over the picture to keep headings aligned.

#### Pair

Show two views of the same plan side by side, with captions underneath.

Use `Pair.astro` when two views tell one story. From tablet width a 4:3 frame on
the left takes four of seven columns. The three columns on the right hold
`Devices.astro` or `Agent.astro`. On phones stack the two views, then their
captions.

The home page pair follows the opening without an extra heading. Use `wideSteps`
for the Mac window, its dialog and their captions. The Features pair belongs
under “Talk to your route”. Use one left-aligned caption below both views to
explain what the assistant changes. Place the link below the caption.

#### Section

Introduce a group of related cards with a shared heading and optional lead.

When a section needs a shared introduction, place it **below the heading** at
every screen width. Align their left edges, leave 16 px between them and limit
the text to 800 px with `max-w-doc`. Only the page [opening](#opening) on Home
and MCP places introductory text beside its title.

On the MCP page, use `Section.astro` for Privacy and Skill. Set the title in
Heading 1 and the introduction in Text large. The optional row of cards follows
on white or on a full-width grey panel.

#### Card

Explain one point in a group, with an optional link to more detail.

Give each `Card.astro` a hairline, 24 px of top padding, a Heading 4 and a short
paragraph. Place the optional [TextLink](#textlink) below the copy and align
links at the bottom of each row. Only the link is interactive. Show one card per
row on phones, two on tablets and three on desktop.

#### ReferenceList

Place a heading and an optional short introduction beside a list of operations
or tools.

Keep the introduction in view on desktop and stack the items in a single column
on phones. Give each reference link a descriptive label such as “How elevation
data works”.

- `layout="rows"` is the default for chapters such as GPX files. Place each
  label beside its description and optional reference link from tablet width.
- `layout="side-headings"` gives longer descriptions more room. From 810 px,
  keep the chapter heading in the first four columns and use the other eight for
  the list. Place each label 8 px above its description and limit the text to
  760 px. Use 21 px of padding above and below each entry and 36 to 68 px above
  and below the chapter. Use `subsection` under a shared heading to give each
  list an h3 and each entry an h4.
- `layout="columns"` places terms and definitions in two columns inside a group
  such as MCP tools.

#### SetupSteps

Present a numbered procedure beside an introduction.

Use `SetupSteps.astro` and `SetupStep.astro` for Connect. Keep the title and
introduction in the first four columns. Start the instructions in column six and
join the steps with a red route line. Below desktop width, stack the
instructions under the introduction.

#### SetupStep

Describe one action within a setup list.

Start with a short heading and follow it with directions in Text large. In a
numbered list the marker takes its number from the list. Continue the red line
to the next step and end it at the last marker.

#### MCPTools

Explain what an assistant can do with an open route.

At `#tools`, describe each tool once in everyday language. Group the actions
under Read, Write and Delete. These describe what each tool does. GPeeks has one
switch for the server. Keep `MCPTools.astro` in sync with
`MCPTools.definitions`, using the tool names as link targets and plain labels in
the list. On desktop keep the group heading beside two columns of actions. On
phones use one column.

Place “Take a route report with you” directly after Delete as the fourth row
under Tools. Keep `#route-report` as its link target. Count only tools in the
total above the rows.

### Controls

#### TextLink

Link to a reference from product copy.

Use the link text to describe what the reader will learn. For local
documentation, [InfoIcon](#infoicon) appears before the text with a 6 px gap.
Keep both in one anchor with the usual orange hover and focus underline. Keep
navigation, footer lists and links within the documentation unmarked.

#### Button

Offer a main action and at most one secondary action.

| Kind      | On white                   | On a dark band                                    |
| --------- | -------------------------- | ------------------------------------------------- |
| Primary   | Ink, white text            | White, ink text                                   |
| Secondary | White, 1 px line, ink text | Solid black, 1 px white border at 40%, white text |

Both variants use Label type, a pill shape and 20 px of side padding, increasing
to 28 px on tablets. The standard height is 48 px. The large variant grows to 56
px from tablet width. Only the primary button ends in →. On hover it changes
shade and the arrow moves 4 px right. The secondary button's border gains
contrast.

#### CallToAction

Lead from a finished example to the next page.

Use the simplified elevation profile of the MSR ride as the top edge of a
full-width grey panel. Draw the track in red with [markers](#trailmarker) and
let the yellow sun set behind it. Centre a short Title with one highlighted word
and a single Heading 3 text link with an arrow. Keep this link separate from the
controls above.

#### FileDownload

Offer a downloadable result in a comparison or conversation.

Centre the file icon, filename and optional details in one download link. Use
the extension as the label on the icon. Keep the link available under the first
picture when JavaScript is unavailable.

#### Pagination

Let readers choose a step, device or view without leaving the example.

Reuse `Pagination.astro` for picture steps, bike computer tabs and their screen
choices. The labels stay still while a single `SelectionMarker.astro` moves
behind or below them.

Choose the controls according to what changes the result.

- **Main choice.** Give the options that change the outcome visible labels in
  the large pill below the picture. In Time management, changing the start time
  changes the arrival time at the campground.
- **Optional view.** Use small dots inside the picture for another way to
  inspect the same result. Profile and Stages show the same hike at the selected
  start time. Keep the dots clear of the data and reveal the view name on hover
  or keyboard focus.
- **With both controls**, keep the choices independent. Switching views
  preserves the step and its caption. Changing the step preserves the view.
  Start with a view that explains the comparison on its own. Add the dots only
  when there is another useful view.

| Control                                  | Selection                 | Visible indicator                    |
| ---------------------------------------- | ------------------------- | ------------------------------------ |
| Picture steps                            | `aria-pressed`            | White pill on ink                    |
| Gallery steps and optional picture views | `aria-pressed`            | Short white bar sliding between dots |
| Bike computer                            | `aria-selected`           | White pill on ink                    |
| Waypoints / Map                          | `aria-pressed`            | 2 px track-red underline             |
| Chapter links                            | `aria-current="location"` | 2 px orange underline                |

The pill has 4 px of padding around 40 px buttons. The underlined buttons are 44
px high. With three or four options, reduce the type and padding on smaller
screens. Allow the pill to scroll horizontally before any label wraps.

#### SelectionMarker

Show the active choice with a moving pill, underline or short bar.

Move the marker and adjust its width together in 300 ms. Place it immediately on
initial layout, font changes and resize. Keep the selected text legible in ink.

Keep labels stationary. Use the selected control’s bounds and hide the marker
from screen readers. The controls themselves communicate the selection.

#### Lightbox

Enlarge a screenshot on demand while keeping the reader’s place on the page.

`Lightbox.astro` opens the widest available image in a white, full-window
dialog. Fit the entire picture inside the viewport, with 16 px of space around
it on phones and 40 px from tablet width. Preserve its alt text. When zoom is
available, expose the picture as a button named “Enlarge image” followed by its
description and indicate that it opens a dialog.

Request the largest image only when the reader clicks a `data-zoom` image or
presses Enter or Space. Keep the page visible until the image has decoded. After
150 ms of waiting, show a spinner and a loading label. Reveal the picture and
its white background together. If the large image fails, use the displayed size.

Close immediately with Escape, a click anywhere in the dialog or the 48 px round
close button, even while loading. Leave the logo, trail and device cases out of
the lightbox.

### Images and demos

#### InfoIcon

Mark documentation links and article summaries with a circled i.

Hide the icon from assistive technology. In [TextLink](#textlink), use the
surrounding text colour and size the icon to one em. The link text identifies
the destination. For article summaries, use a 16 px icon in muted.

#### PictureSteps

Compare several states of the same view, with a caption for each result.

Hold the window size, open panels and map position steady where possible. Label
each step with the change, such as “No stop” and “1 h stop”, or a start time. A
caption can then give the result, such as the arrival time and distance covered
in darkness.

- Stack the pictures in one grid cell. The tallest picture sets the height.
  Apply the shadow to the shared frame while it holds a screenshot.
- Preload each picture at the size the browser chooses. Give later steps lower
  priority. Keep the current picture and caption together until the next picture
  is decoded. Only the latest selection may replace them.
- Centre the pill 16 px below the pictures with a 2 px white ring and a shadow.
  Put optional centred captions 16 px below it. Reserve the height of the
  longest caption. Once the picture is ready, politely announce the view,
  position and caption or image description.
- For two views of each step, pass `views` and an `alternate` picture for each
  frame. Follow the [pagination rules](#pagination).
- With `dialogs`, keep the first window visible throughout. Centre the selected
  dialog over it on a 25% black tint. Keep the same layers in the enlarged view.
  Use Small for the caption below the controls.
- In a gallery, use `overlay` to keep headings aligned with neighbouring
  pictures. Centre a compact row of dots 10 px above the bottom edge of the
  image. Keep the 6 px dots inside 24 × 28 px buttons and show the label on
  hover or keyboard focus.
- Change steps with the buttons or a horizontal swipe on the picture. Keep
  vertical scrolling, pinch zoom and tap to enlarge available. Without
  JavaScript, show the first picture and its caption and hide the controls.
- For a downloadable result, supply a `file` instead of an image.
  `FileDownload.astro` centres the file icon, filename and optional details in
  one download link. Keep that link available below the first picture without
  JavaScript.

#### WaypointMenu

Show how to open the context menu on a route and add a waypoint.

Place the overlay in the `picture-overlay` slot of [Feature](#feature). Let the
pointer open the menu on the route and click away every eight seconds while in
view. Keep the menu open in the lightbox, with reduced motion and without
JavaScript. Keep the picture clickable through the overlay.

#### Trail

Connect the name in the hero to the map symbols used in GPeeks.

Use `Trail.astro` beside GPeeks in the hero. This decorative SVG follows the
app's map symbols. The red 3.5 px track starts with a 50 px straight, passes an
orange food stop (`#ff9500`) and ends at a red chequered flag. Both markers have
a white symbol on a 20 px disc, a white ring, a coloured rim and a pointer to
the track.

Scale the drawing from its 262 × 92 view box. Its height is 48 px on phones, 72
px on tablets and 48 px beside the desktop title. Keep its proportions and
colours. Use it once and leave it out of the accessibility tree.

#### TrailMarker

Mark a point on the hero trail or the elevation profile.

Keep the pin upright and the disc round at every width. Anchor the dot to the
track. Use orange for food, ink for a climb and red for a checkpoint. These
markers are decorative.

#### Devices

Show how a route looks on real bike computers and switch between their screens.

The home page pairs the waypoint list in GPeeks with the same plan on a bike
computer. On tablets and desktop a curved red arrow with a white edge points
from the app to the device. Hide it when the two pictures stack.

- In `Devices.astro`, centre the full Hammerhead Karoo or Garmin Edge 1050 frame
  from `src/assets` in the square. Fit the 480 × 800 PNG from
  `Screenshots/Device/Hammerhead` or `Screenshots/Device/Garmin` behind the
  opening in the SVG. The frame rounds the corners. Zoom opens the screen alone.
- Start with Hammerhead and Waypoints. Place Waypoints to the left of Map. Keep
  the chosen view when changing device. Support the arrow keys, Home and End on
  the tabs. Put the tabs before the selected panel in keyboard order.
- Wahoo and Coros invite readers to lend a device or share screenshots through
  GitHub issues. Fit the grey background to the invitation with 24 px corners
  and 32 px vertical padding, increasing to 48 px on desktop. Keep the tabs in
  place and reserve the space for the hidden screen choices.
- On the left, start with “Waypoints”. “Export for Device” opens the Karoo
  preview over the map. Show how a break appears in a waypoint name. Align the
  two pills and keep their choices independent.

#### Device

Illustrate a route on a generic bike computer with a configurable screen.

Supply the speed, distance and upcoming stops as data. Include the units in each
stop’s distance and describe the illustrated route in the alt text. Use
[Devices](#devices) when showing the screen of a specific model.

#### Agent

Play one short exchange alongside the route it changes.

`Agent.astro` illustrates one conversation beside the open route on Features.
Treat the chat as a separate Mac window. Its warm paper (`#faf9f5`), 12 px
corners, shadow, title bar and serif replies belong to this component. Place the
question in a right-aligned bubble (`#f0eee6`) and the answer in short
paragraphs on the left. The white input area shows the connected server and a
send arrow (`#d97757`).

1. Type the question in the input field. Once sent, show it above the reply.
2. Show “Thinking…” for 2.4 seconds. As it disappears, switch the paired app
   window to `wideAfter` and start revealing the answer word by word.
3. Follow new lines inside the chat. Keep the page in place. If the reader
   scrolls up, suspend following and replay until they return to the bottom.
4. Keep the updated route visible throughout the reply. Wait nine seconds before
   replaying the exchange in view, starting with the original route.

Without JavaScript or with reduced motion, allow the chat to grow to fit the
complete exchange and show the final app window immediately.

#### ConversationDemo

Let readers explore a longer transcript alongside a changing app window.

Use the same `WindowTitleBar.astro` as the short [agent window](#agent). From
tablet width, give the image seven columns and the transcript five. Match their
heights. Stack them on phones.

Keep the example in its own folder under `src/assets/`. Give each exchange a
short `###` heading in the Markdown transcript. Use a block quote for the
question, then paragraphs, lists, tables and `####` headings for the reply. In
the example's `index.ts`, pair each heading slug with an image and alt text or a
file in `media`. The headings supply the order and button labels. See
`src/assets/zugspitze/`.

Show the full conversation from the start and let the reader set the pace. When
scrolling by hand, skip steps crossed in less than 75 ms. A button or swipe
selects a step directly and scrolls the transcript to the question in 300 ms.
Keep the page in place. With reduced motion, jump immediately.

#### WindowTitleBar

Give the chat windows a shared Mac title bar.

Use the light variant for the short chat and the dark variant for the
transcript. Centre the title and truncate it before it reaches the three
coloured circles. Keep the decorative controls out of the accessibility tree.

## Pages

Choose the page from [What goes where](#what-goes-where). The sections below
describe the order of the examples and where each one leads. Use the
[component catalogue](#components) for the appearance and behaviour of the parts
they share.

### The home page

1. **Hero.** Show GPeeks, the trail, two sentences about planning long rides,
   hikes and runs, and the complete Mac window. Keep Download in the header.
2. **Opening.** Keep the full three-paragraph introduction on white. It explains
   what happens after someone gets a GPX file and why the waypoints matter.
3. **From Mac to device.** Put the waypoint list and its check beside the bike
   computers.
4. **Explore features.** Follow the example with a separate
   [call to action](#calltoaction). Highlight “more” in “There’s more to your
   route.” and open `/features/` at the top.
5. **Free and open source.** Close with where the plan is saved, a link to data
   handling, Download GPeeks, Source on GitHub and the minimum macOS version.

Keep the full timing comparisons and the assistant conversation on Features.

### Features

Place the chapter bar directly after the title band. Keep the anchors below for
chapter navigation and links shared directly to an example.

| Chapter         | Target           | What the reader can try or see                                                                                                                                     |
| --------------- | ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| The Basics      | `#analysis`      | Browse the map and profile, compare climbs and gradients at `#climbs` and check the surface. See the Finder preview at `#quicklook`.                               |
| Time estimates  | `#time-estimate` | Switch between cycling, hiking and running. Show the inputs and resulting time with each picture.                                                                  |
| Waypoints       | `#waypoints`     | Add a stop at `#waypoint-editor`, find water in Iceland at `#supply` and compare the Generic, Karoo, Garmin and Companion views of Export for Device at `#device`. |
| Time management | `#day-and-night` | Compare three starts on a hike. Follow with the stop in Röbel and the first missed checkpoint at `#cut-offs`.                                                      |
| MCP             | `#mcp`           | Watch an assistant add feed stations and a break to an open plan.                                                                                                  |
| GPX files       | `#files`         | See what stays in the file and how to replace, reverse, correct or share the track and plan.                                                                       |

Keep chapter names in the navigation. Start each chapter with its heading and
yellow highlight. Use [FeatureChapter](#featurechapter) from The Basics through
Time management. End the slanted panels after the cut-off example. Follow with
the dark assistant demonstration and the white file reference.

- **Time management.** Use the same slanted panel as the waypoint examples. Show
  just the bottom 710 px of the screenshots, including in the lightbox. Keep the
  dots clear of the time axis. Start with the 08:00 profile and compare daylight
  at the campground and finish. Round times in the copy to the nearest quarter
  hour and let readers check the exact times in Stages.
- **Waypoints.** Show the search, filter and accepted stops in sequence. End
  with the zoomable Karoo check. Explain what the green and yellow results mean.
- **Talk to your route.** On a dark band, pair the MSR route before and after
  the edit with the chat. Make the assumption about last year's feed stations
  explicit. Show the pause in Röbel and the time left before the last cut-off.
  Place a single left-aligned link to the full `/mcp/` page below the caption.
- **The Basics.** Use [FeatureShowcase](#featureshowcase) for the five topics.
  Start with Apple Maps. Offer map styles by name. Group Climbs, Gradient and
  Average under one heading.
- **Time estimates and files.** Place “Plan at your own pace” above the sport
  comparison. Use a compact list for file operations. Keep the file introduction
  visible beside the list on desktop. Link to the technical articles for
  details.

### The MCP server

Keep just “MCP Server” on the dark contour band. Follow it with the same chapter
bar as Features, from Overview through Demo, Tools, Privacy and Connect to
Skill. Use the [opening](#opening) on white to explain the Model Context
Protocol and the built-in server. Use the lunch stop in Röbel to show how an
assistant can change an open plan and check the new times against cut-offs.

Place a full-width grey [conversation demo](#conversationdemo) at `#example`
after the opening. Follow the Zugspitze route through the hut choices, overnight
stay and lunch break. Show the downloadable four-page print version in the fifth
step. Name the assistant, model and effort setting in a short caption below the
controls.

Follow the example with [MCPTools](#mcptools) at `#tools`. Privacy covers Undo,
saving and data access. Explain Undo with an example of taking back several
waypoints together.

After Privacy, use [SetupSteps](#setupsteps) to explain how to enable the
server, connect the chosen assistant and select an open route by name or by its
window. Group the options for Claude Desktop, ChatGPT and local commands within
step two. Get the machine-specific configuration from the app's settings.

Give `#skill` its own full-width grey [section](#section). Explain that the
skill lets an assistant edit GPX files without a Mac, GPeeks or MCP. Keep the
two-column comparison in a native `details` element below the introduction,
closed by default.

Introduce the three cards with “How it works”. Start with installation in
ChatGPT or Claude Desktop, then show the roadbook and batch editing examples.
Link to the file format from the roadbook card. In the first card, mention
Python and use `Contrib/Skills/gpeeks.zip` for the secondary download button.
Show the version and update date from `Contrib/Skills/gpeeks/manifest.json` 8 px
below the button in Small. Run `just skill zip` after editing the skill. It
updates the manifest and ZIP together, keeping the version for identical
content. Keep the closing action focused on GPeeks.

### Companion

Use the same title band, chapter bar and opening as MCP. Explain what bike
computers may omit, which waypoint details Companion reads from the original GPX
file and how it compares the ride with the plan. Highlight only “Waypoints” in
the opening heading. Keep the link to the app in the closing band.

At `#example`, place the Open Companion button above the simulation in the text
column. Centre the button on phones. On desktop, align a 117 px QR code for the
same URL to the right of the button. Centre “or” between two thin lines above
“Try the simulation”. Inset the lines by 30 px at each end and leave 32 px above
and below the divider. Highlight “simulation”. Introduce the sample GPX file and
explain what affects arrival times in two short paragraphs above the controls.
Link to the simulator’s GPX file directly below the text so readers can open the
same ride on the Mac. Leave 40 px between the download sentence and the playback
panel. The simulator starts paused. Keep the simulated clock and GPS position
explicit in the caption. State that a visitor’s GPX file stays in the browser.

Opening a panel inside the phone must leave the page at the same scroll
position. Keep keyboard focus in the panel and allow normal scrolling on the
surrounding page.

Round both ends of the 6 px playback track and keep the slider’s 44 px touch
area. Point to Play with “Press Play to start a simulated ride.” on first load
and after Reset. Hide the hint when playback starts, the slider moves or a break
is added. Reserve the line so the controls stay in place. If the ride has no
average speed, use the same arrow to explain why Play is disabled until a speed
is set.

Keep playback controls outside the phone so they leave the waypoints clear. Use
one panel on the left from tablet width and above the phone on smaller screens.
Keep Play/Pause, the slider, the three speed icons, a coffee cup and Reset in
one white pill. The cup adds a 30-minute break at the current position without
changing the playback state. Use a sitting, hopping and running rabbit for 60×,
300× and 1000×. Show the selected rabbit in white on ink. Centre one shared
tooltip above the active speed icon, cup or Reset button. Wrap the text on
phones to keep it on screen. Name the action and its speed or duration on hover,
keyboard focus or press. Clear it on pointer exit, blur or Escape. Play and
dragging the slider open the timeline from the dashboard. Use the simulator's
distance and units for the slider's accessible value. The website starts and
resets playback at 1000×. Reset closes open panels and returns to the dashboard
with the current GPX file. One second covers 16 minutes and 40 seconds of riding
time. Keep the selected speed when replacing the GPX. The standalone simulator
keeps its floating controls and starts at 60×.

Show the simulated local time at the top left of the phone. Set the day and
short month beside it at 12 px, vertically centred on the 16 px clock. Use the
same local clock for both when paused, seeking or playing. Signal, Wi-Fi and
battery icons are decorative and use no device information.

Introduce the three lists after the demo with “Companion in detail” on white.
Keep this heading inside the first navigation target. Use a
[ReferenceList](#referencelist) with `layout="side-headings"` and `subsection`
for each list. Show the features in `#features`, offline use and battery usage
on a grey background in `#care`, then the limits in `#limits`. Close with the
Open Companion button in a dark band. Show a QR code for the same app URL on
desktop.

### Download

Keep the Download link at the right edge of the header. On the download page,
put the app icon, version, date, DMG size and Mac requirement beside the latest
changes. Below the file details, name the default map provider. Link to the
privacy policy there and beside the GitHub fallback. Keep the download in view
as the list grows. Stack the two columns on phones. Always show the summary and
the complete list of changes for the current release, with “All changes in
detail” above the list.

Use one collapsed row per previous version with its date, complete changelog and
version-specific DMG. Omit the archive for a single release and leave out the
closing download band. `src/releases.ts` reads published stable releases from
GitHub at build time. Rebuild after publishing a release. If GitHub is
unavailable, offer a link to the releases page.

### Documentation

Explain on white below the title band why these articles cover calculations,
sources, limits and design decisions. Set the introduction in Text large and
align it with the list. Link to separate changelogs for GPeeks for Mac, GPeeks
Companion and the GPeeks skill.

Use the Documentation section of `README.md` for categories (`###`), optional
groups (`####`), link order and descriptions. The changelogs go without a
description, since their titles say enough. `src/docs.ts` matches each source
path to its article. Keep article links on the site, including Working on
GPeeks. A link to a repository file outside the collection goes to GitHub. A
full address is kept as it is, and one of this site opens within it. Missing
articles or unlisted documents stop the build.

On desktop, category headings occupy four columns and lists start in column
five. Stack the category name above its lists on smaller screens. Leave 64 px
between categories, 100 px on desktop. Set group headings in muted Label type
above their lists and leave 40 px between groups. Give each row a title in
Heading 4, an optional description in Text and an arrow at the right. Use → for
a page of this site and ↗ for a repository file or another site.

### Documentation articles

Render `Documentation/*.md` except `Documentation/AGENTS.md` in place. The
repository's `CONTRIBUTING.md` appears at `/docs/contributing/` under its own
heading, “Working on GPeeks”. Keep the dark band compact with “Documentation”
and a link back to all articles. Use the first heading once, above the article
on white. Set the text in `.prose` in Text large at up to 800 px.

When the article has a `summary` in its frontmatter, show it as plain text 20 px
below the title. Use Small in the body text colour with a muted 16 px
[InfoIcon](#infoicon) centred on the first line. Leave 10 px between the icon
and the text. Keep the summary with the title above the tablet contents menu.

When the frontmatter includes `verified`, show “Last verified on 9 December
2026” with the article’s date 8 px below the summary. Use bold Small in ink with
a 16 px circled check mark aligned with the info icon.

Use [ArticleNav](#articlenav) on the left from tablet width. Keep the same order
as the overview and include only links within `/docs/`. When switching articles
with the list pinned, align the next title with the top of the list. Skip the
fade with reduced motion.

- **Phones.** Below 810 px, keep Articles and On this page together in a sticky
  bar above the title. Open one list at a time below the bar, over the text.
  Underline the open menu in red. Keep the current entry in view and close the
  list after a selection, a tap outside or Escape. Show only Articles when the
  page has no chapter list.
- **Changelog.** Split `CHANGELOG.md` into an article each for Mac, Companion
  and the skill. Show published Mac versions with their dates, the summary and
  the list of changes under “All changes in detail”. Group Companion and skill
  changes by month and year. Use a standard bulleted list with a short date at
  the start of each item. Use only versions or months in the contents.
- **Headings.** Use Heading 2 for `##`, Heading 4 for `###` and Label for
  `####`. Leave 64, 40 and 32 px above them respectively.
- **Contents.** When there are at least two `##` or `###` headings, list them
  under “On this page”. Use versions or months for changelogs. On desktop keep
  the list on the right, 24 px from the top of the window. On tablets, move it
  into a sticky menu between the title and the text. Show the current chapter on
  the closed tablet menu. Use Small muted text and indent `###` by 16 px. Mark
  the current chapter with a red dot and medium-weight ink. Keep it visible in
  long lists. Use the same 300 ms scroll as [ChapterNav](#chapternav). Keep the
  chosen heading marked during the scroll and jump immediately with reduced
  motion.
- **Links.** Write Markdown links relative to the source file so they work on
  GitHub. Resolve them against the collection in `src/docs.ts`, preserving
  queries and section anchors. For example,
  `Documentation/architecture.md#the-map` in `CONTRIBUTING.md` opens
  `/docs/architecture/#the-map` on the site. Links to the `Contrib/Skills`
  folder lead to the instructions and download at `/mcp/#skill`.
- **Code.** Set inline code on grey with 2 px vertical and 4 px horizontal
  padding. Give blocks 24 px of padding, 14 px type, the
  `github-light-high-contrast` theme and their own horizontal scroll area.
- **Quotes and lists.** Centre white quotations on ink with 40 px above and
  below. Use muted list markers and 8 px between items.

#### Tables

Use the browser's automatic column layout. Set body cells in Text with tabular
numbers, align them at the top and separate rows with hairlines. Give the header
a grey background and medium weight. Use 12 px vertical and 16 px horizontal
padding. Leave the outside edges open. Balance short lines in documentation
tables and definition lists so a single word or number is less likely to sit
alone on the last line.

In **two-column tables**, a long description can squeeze a command into several
lines. Reserve at least `12ch` for the key. Give the body cells `max-width`
values of `32ch` and `50ch` so their content still determines the split. Short
keys leave more room for the description. Allow long code strings to wrap. On
phones halve the side padding to 8 px and let column headings wrap.

Keep **three or more columns** at their natural widths, with headings on one
line. Every table has a focusable `.table-box` so a wide table scrolls within
the article without widening the page.

#### Definition lists

Write a term on its own line, then a blank line and the definition after `: `.
Set the list like a two-column table, with the same text size, padding and
hairlines. The terms take the width they need, up to 40% of the list. Allow long
code strings to wrap. An entry whose term and definition are both bold is the
heading: give it the grey background and medium weight of a table header.

### Legal notice

Title the page Legal notice. Head its two parts Legal notice (Impressum) and
Privacy policy (Datenschutzerklärung). Set the German name in brackets on a line
of its own below the English one, in Heading 4 and `muted`.

Begin with the project and not with a person: say that GPeeks is open source,
made in spare time by its maintainer and by those who contribute, and not a
company, so that nobody looks for a legal form or a register entry. Mark
“open-source”. Then say that German law asks whoever runs a website to name
themselves, and give the contact details of the maintainer, who alone answers
for the website. Add the privacy policy as a section of the same page at
`#privacy`. Set each heading in the left four columns and its text in the right
eight, and stack them below 1200 px. Take the contact details from the build
variables, so that they stay out of the repository, and name no place in the
privacy policy either. Leave out the call band, and keep the page out of the
sitemap and search results.

### 404

Centre the track spelling 404, a short message and a single link home on the
contour band. Use the `closing` slot so the footer follows the way back to the
start.

### Time breakdown

`/docs/time-breakdown/` splits the duration of a GPX route into riding, fatigue,
stopped time per hour and planned breaks. It uses the available window width.
Keep the desktop columns in narrower windows and let wide data tables scroll
horizontally within the page. There is no separate phone layout.

Example routes, Calculation guide and Speed model share a single panel beside
Open GPX. The active button has a red underline. On narrow screens the three
panel controls stay on one row below Open GPX. The speed model has an explicit
sport selector for cycling, hiking and running. Start with cycling. Opening a
GPX selects its sport and clears the experiments. Previewing a route keeps the
active experiment. Identify the source of the starting values beside the
selector. Only the matching sport starts from the loaded route settings. Keep
each sport’s inputs while switching sports and leave the route calculation and
its selected analysis untouched.

The example browser pairs a searchable list with a single preview. Limit the
height of the list and scroll it independently. Each example has an elevation
profile, a description and a specific result to check. Selecting a row changes
only the preview. Opening it loads the GPX, selects the relevant analysis and
collapses the list. Keep the hint visible with the original settings. Build
previews from the example files and load the selected GPX on demand. Use a solid
Start analysis button in the preview and an outlined Open GPX button above it.

Calculation guide uses the same space as Example routes. Open the topic for the
preview or the loaded example. For a personal GPX, start with stops and breaks.
Keep the topic list and the article independently scrollable. On narrow screens
a select replaces the list. Selecting Calculation guide again or pressing Escape
restores the previous panel. Keep the route search and the current analysis
intact.

The settings have the names and the order of the Mac app. Each value is text
with a dotted underline and turns into a field on a click. Return and leaving
the field keep the change, Escape takes it back. Once something was changed,
show the duration with the values in the file and a button to reset them.

An equals sign marks the moving average as long as it is calculated. Once it is
entered, show the settings that no longer change the duration in grey and offer
to calculate it again.

Take every time from `Companion/src/lib/`. `Website/src/time-breakdown.ts` only
separates and arranges the results, so the page cannot disagree with Companion.
Lead with durations, since the page is for understanding and not for planning.
Clock times belong only where a cut-off needs them.

Fatigue is the difference to Companion's estimate of the same ride at 0 %. Use
ink for riding, the muted colour for fatigue, the action colour for stopped time
and the marker colour for breaks. Show the parts in seconds so that a reader can
add them up.

Surface compares the saved matches with asphalt on a bike or firm ground on
foot. Keep this comparison separate from the duration breakdown, which already
includes the surface. Compare both routes at zero fatigue for each surface
class. Show the remaining effect of fatigue for the route as a whole. With an
entered average, keep both finish times equal and compare intermediate arrivals.
The mountain sample opens this view directly.

Keep the route and settings above the analysis views. Build the selected view on
demand. A reference plan, the comparison recording and experimental inputs stay
in memory only. Opening a route clears them. The speed model also works before a
file is opened. Its overrides apply only to that experiment.

Use a shared distance cursor and a keyboard slider for aligned profiles. Mark a
selected group in yellow and the cursor in red. Pair colour with readouts and
line patterns. Give every time comparison a reference, a sign convention and
units. The CSV keeps the original precision. The validation view compares
matched distances only and reports gaps separately from stopped time.

Group the calculation notes below the tool in the same side-heading reference
lists as Companion. Use the entries slot for articles with worked examples,
tables or formulas. Keep the topic on the left and its calculations on the
right.

### Companion replay

Place the FIT recording and the GPX route above the elapsed time slider. Use the
speed profile to locate stops and label the cursor with the ride clock. Keep the
FIT fix beside the position and forecast returned by Companion. On desktop the
phone stays to the right of both. Stack the phone below on narrow screens. Each
file stays in memory. Play switches to Pause while the recording runs. Pause
holds the current time and position. Reset keeps both files and starts a fresh
simulator.

Accept a single FIT and GPX pair anywhere in Ride files. Validate both before
replacing the open ride. Keep separate file pickers for a single change.

Data and Map share the same playback position. Draw the complete GPX in ink and
the recorded FIT up to the latest fix in orange on the same coordinates. Keep
the GPX wide enough to show on both sides of a matching recording. Follow
centres on the latest fix. Fit all includes both files. Draw the grid, scale and
waypoint names locally without requesting map tiles.

When a website token is configured, offer an **Enable Apple Maps** switch below
the replay map legend. Leave it off by default. State what Apple receives next
to the switch and link to **Privacy Policy**. The embedded Companion uses its
own Apple Maps setting in both the demo and replay. Keep both choices in memory
only. Keep both tracks visible on a grid if the background is unavailable.
Explain the map requests in the shared privacy policy.

## Implementation

Review the example in the style guide alongside the pages that use it. Paths
below start in `Website/`.

### File structure

App screenshots, skills and Markdown sources live in the repository alongside
the app.

**File**

: **Responsibility**

`src/layouts/Base.astro`

: Shared header, footer, lightbox, font, stylesheet and Alpine startup

`../Product.json`

: Project name, description, website, repository, category and free access

`src/data/metadata.json`

: Navigation order, titles and descriptions of the main sections

`src/site.ts`

: Product validation, links and minimum macOS version from `../Info.plist`

`src/metadata.ts`

: Search descriptions, social previews and Schema.org JSON-LD

`src/social.ts`, `src/pages/social/`

: The picture a shared link shows, one for each section, made at build time

`src/styles/global.css`

: Tailwind 4 theme, type, spacing, links, focus, motion, screenshots and article
styles

`src/components/`

: Shared layouts, controls and interaction behaviour

`src/styleguide/Styleguide.astro`

: Live examples for the development server

`src/styleguide/design.ts`, `src/styleguide/Catalogue.astro`

: Component documentation, relationships and filters

`src/styleguide/Foundations.astro`

: Theme colours, type samples, spacing and the responsive grid

`src/pages/`

: Page order, copy, destinations and examples

`src/features.ts`

: Comparison frames, captions, alt text and topics for The Basics

`src/content.config.ts`, `src/markdown.mjs`, `src/docs.ts`

: Article sources, titles, tables, contents, groups and links

Use the product description for the home page. Each article takes its title from
the first Markdown heading and its meta description from the README entry when
available. Otherwise use the opening sentence. Keep release details out of the
site metadata until there is a published release to reference.

The Schema.org entry of the app takes what it says from where the site already
has it: whether it is free from `Product.json`, its languages from the `.lproj`
folders of the app, its screenshots from the pictures of shared links and its
features as the address of the Features page. A download link, a version and
release notes follow with the first release.

Every page but the home page names its place in the site as a Schema.org
breadcrumb: GPeeks, then Documentation above an article, then the page. A shared
link shows a large picture of 1200 × 630 px: a screenshot of the app running off
the right and bottom edges of a dark contour band, with the app icon beside it.
Each section has its own, and every article shows the one of the documentation.
Draw no text on it: the place that shows it puts the title of the page beside
it, and the build server has no Mona Sans to draw with.

### Styling conventions

Use the theme and the shared `page` and `section` utilities first. Keep
measurements specific to an asset or demonstration in its component. Update this
guide alongside changes to shared design values.

Alpine manages local selections, the MCP example and chat playback. Use
`x-cloak` for controls that require JavaScript. Small component scripts handle
the selection marker, chapter navigation, article contents and lightbox.

Keep a page's sequence of examples readable in `src/pages/`. Define stacking,
control spacing and keyboard behaviour in the shared component. Test changes to
a shared component on the other pages listed in the style guide's page filter. A
change to a theme value also needs a check in [Foundations](#foundations) and
the live style guide.

### Adding a component

1. Create the Astro file in `src/components/`.
2. Under [Components](#components), choose a third-level group and add a
   fourth-level heading with the exact filename without `.astro`. Write a short
   paragraph explaining when to use it, then the design rules. The style guide
   reads the groups, order, summary and rules from these headings.
3. Add a matching named slot with a live example in
   `src/styleguide/Styleguide.astro`. Use the component name as the fragment in
   a direct link, for example
   [PictureSteps](http://localhost:4321/styleguide/#PictureSteps).
4. With the development server running, run `just website test live styleguide`
   from the repository root to check the catalogue and interactions.

### Open decisions

A separate dark appearance remains open. The site currently uses one light
appearance with dark contour bands.

## Checks

Choose checks for the layout or interaction that changed. Run
`just website build` from the repository root. The browser checks below use the
development server the user runs with `just website start`.

### Responsive layout

- Check a narrow phone, the 810 px tablet layout and the 1200 px desktop layout.
  Resize across each breakpoint. The first example should still make sense in
  reading order when the columns stack.
- Follow a chapter link and a direct link to an example. Check that the heading
  clears the sticky navigation and the selected chapter stays visible.
- Try the longest heading, label and caption. Switch pictures and check that the
  controls stay under the pointer and the next section stays in place.

### Accessibility checks

- Start at the skip link and use the keyboard through the page. Check the focus
  ring on white, grey and dark bands, including the edges of clipped controls.
  Close an enlarged picture and check where focus returns.
- Check the first view without JavaScript. Follow the links and read the initial
  caption. With reduced motion enabled, check the still versions of the waypoint
  menu and assistant conversation.
- Run `just website test browser accessibility`. Check the
  [accessibility rules](#accessibility) in the affected examples by hand too.

### Content and pictures

- Review the rendered copy against
  [Content and language](#content-and-language). Remove rhetorical questions,
  personal appeals and unsupported claims.
- Check the heading, caption and alt text against the screenshot. Verify the
  route, units, times and selected setting. In a comparison, keep unrelated
  settings fixed so the cause of the difference stays clear.
- Open the lightbox. Check the same step, crop, annotations, last row and axes
  as in the page. Switch steps quickly and verify that the final picture and
  caption belong together.
- Follow each reference to its intended section. For changes to documentation
  links, run `just website test live docs-links`.

### Component catalogue

Open the [local style guide](http://localhost:4321/styleguide/). Find the
component by group and by page. Check the summary, expanded rules and live
example against the place where it is used. Run
`just website test live styleguide` after changing the catalogue or a shared
component.
