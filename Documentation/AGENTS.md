# Documentation

Follow the [repository instructions](../AGENTS.md) and the guide for the product
being documented. Paths in commands are relative to the repository root.

## Writing documentation

Write in plain English. Before drafting, identify the decision, calculation or
task the reader needs help with. For each detail, ask what the reader would do
or understand differently without it. Keep facts that change a choice, explain a
result, prevent a mistake or make a check reproducible. Cut descriptions of what
happens to be in a file, on a page or in a release when they serve none of those
purposes.

If a fact only explains a precaution, state the precaution directly. In a device
test, “Check the route in the preview without starting navigation” still applies
if the sample follows a road. Keep the two distances to a repeated stop because
the reader needs both to recognise a misplaced stop.

Open with the question the article answers or the task it enables. Keep the
project’s development goals, progress and plans out of the introduction. For
example, a device test guide explains how to test an import and report the
results. How the team intends to use those reports belongs in project planning.

### Technical reference

These rules cover reference articles for GPeeks and Companion. The
[device compatibility tests](#device-compatibility-tests) have separate rules
for instructions and reports. A reader who knows the route should be able to
work out how the app arrived at a result without reading the source. Use
[Surface](surface.md), [Time estimate](time-estimate.md) and
[Speed and moving time](companion-speed.md) as models.

- Describe how the system works, not how the interface looks or is used. This
  holds for the Mac app and Companion alike. The interface has to explain
  itself. Leave out which view shows a value, what a click or tap opens, and
  colours, symbols and animations. The label of a setting or value may be used
  as its name. Rules for the interface of Companion belong in
  [DESIGN.md](../Companion/DESIGN.md). A change to the interface alone needs no
  documentation. Only an article about rendering, such as
  [Rendering and performance](companion-performance.md), describes how a view is
  drawn.
- Keep each article focused on the product it documents. Mention another product
  only when its data or behaviour affects the result being explained. Keep
  website demos and the settings of their sample GPX files on the website. Make
  worked examples self-contained by stating the inputs in the article.
- [The GPeeks file format](file-format.md) is the one reference shared by the
  Mac app, Companion and the skill. Write its rules for a reader and a writer,
  and name a product only where the three differ. What one app does beyond the
  format belongs in that app's article:
  [Opening and saving a GPX file on the Mac](reading-and-writing-gpx.md) or
  [How Companion handles GPX files](companion.md).
- Name articles and sections after the data, calculation or behaviour they
  explain. “How Companion handles GPX files” covers which points count, which
  settings the file supplies and what can be calculated when data is missing.
  Avoid task headings such as “Open a ride” and first-person FAQ questions.
- Write without “you”, “your”, “we” and “our”. Make the app, the file, the route
  or the value the subject, and call people the athlete, the rider or the user.
  Leave out asides, invitations and praise. Quoted questions to an assistant
  keep their words.
- Omit onboarding, step-by-step instructions, support FAQs and troubleshooting
  checklists. Describe a setting by its effect on the result. For a known
  limitation, give the conditions that trigger it and the observable
  consequence.
- Start with what the result means and what it affects. Then follow the data
  from its source through the calculation to the result. Give the reason for a
  rule where it helps explain the outcome.
- For an external service or device integration, state what triggers a request,
  what data crosses the boundary, what the app can verify and what happens when
  the service is unavailable.
- Use the words in the [glossary](glossary.md) and the labels in the app.
  Explain a technical term when it first occurs.
- Give the units, defaults and exact thresholds. Say what happens at the
  boundary. For example, with a waypoint radius of 100 m, a rider who has
  reached the waypoint is still there at 150 m. On a straight road the next leg
  has begun at 151 m past it.
- Use a worked example when it clarifies a rule or calculation. A short formula,
  table or diagram can help. Explain what each quantity or mark means. Leave out
  diagrams of the interface.
- Distinguish measurements, estimates and assumptions. Say where the result can
  be wrong and what the app does with missing or ambiguous data. Check the rules
  and examples against the implementation. Keep source names in a short code
  reference where useful.

### Definition lists and tables

In every Markdown file, use a definition list for a key/value structure: a term
and what it means, such as a recipe, a folder or a setting and its description.
Use a table only for true tabular data, where several columns are compared
across rows. Two columns of a name and its description are a definition list.

Leave a blank line between the term and its definition. Without it, the
formatter joins the two into one line. Keep each term on one line.

Give the list a heading by making the first entry bold, both the term and the
definition. The website renders that entry like the header of a table.

```markdown
**Recipe**

: **What it does**

`just mac build`

: Only builds `GPeeks.app`.
```

### Keeping documentation current

`README.md` lists the documents. `CONTRIBUTING.md` lists the related changes to
make. Use `Documentation/glossary.md` for terminology. Update the relevant
article whenever a threshold, a list of tags or a calculation changes.

### Recording decisions

Write `Documentation/decisions.md` for people who plan, ride, walk or share
routes. Include a choice only if knowing the reason helps someone interpret a
result, understand a limitation or decide what to expect from the app. Name the
goal or trade-off in the heading. Lead with the reason for the choice, then
explain the alternative considered, why it fell short and what the chosen
approach costs. For example, protecting route privacy justifies downloading
whole regions for local searches. Saying only that the Mac reads OpenStreetMap
data leaves the decision unexplained.

Keep the entry short. Link to the relevant article for current behaviour,
calculations and examples. If the text only describes how the app works, move it
there. Explain implementation choices in a comment beside the code, especially
when a future maintainer might undo a workaround. Use
`Documentation/architecture.md` for relationships across components. Check the
rationale against the code, history or an explicit decision. Never invent a
reason or a rejected alternative. Reasons for the changelog, releases, the
website, tooling or how we work belong in the commit message. Leave release
steps, build instructions and test procedures in `CONTRIBUTING.md`. Keep small
interface choices such as key assignments and which lists start collapsed beside
the code that implements them.

### Known issues

Use [Known issues](known-issues.md) for both apps. Record a shared limitation
once, with the effects on each app in the same section. Give a worked example
when the result is surprising. A straightforward display defect can stay brief.
Remove resolved limitations. Track open work in GitHub issues. There is no
`TODO.md`.

In both Decisions and Known issues, start each level-two section with **Mac**,
**Companion** or **Mac & Companion** on its own line. When a decision explains a
limitation, use the same label and a stable marker such as
`<!-- decision: overnight-recovery -->` below it in both sections. Link the
sections in both directions. Unrelated entries need no marker. Run
`just website test fast decisions.test.ts` to check the scope, markers and
links. Review the meaning and numbers across the articles by hand.

## Device compatibility tests

In the [guide to device compatibility tests](device-tests.md), use task
headings, numbered steps, direct instructions and short questions. Keep the
reference articles free of test procedures.

- Ask for separate imports of both formats. Keep each report to one file and one
  transfer method. Describe what to photograph and link to the
  [report prompt](../Fixtures/devices/compatibility-prompt.txt). Leave format
  recommendations out of the report.
- Put each download beside the observations to make. Give only the input values
  needed for comparison. Check names, distances, times and units against the
  downloadable file. Ask for a feature only when the file carries it in a form
  the importer can use. For example, a GPX comment can show text. Use a FIT
  course with separate timer fields to check for a rest timer.
- Ask for what the tester can observe. Separate the import service from the
  device, the list from the map, and text from a timer. Distinguish a missing
  value from a skipped check. Leave file analysis to the maintainers.
- Leave observed results and links to device articles out of the test guide so
  testers can report what they see.
- Explain where to send a report and how to keep private data out of public
  attachments.

## Device articles

Help riders choose a file format and transfer method. Explain what remains,
changes or disappears after import and how that affects the plan.

Compare formats where the choice changes the outcome. For example, a rider who
needs a rest timer must know whether the importer reads a stop as a duration,
shows it as text or drops it. Acceptance of a file alone establishes none of
those outcomes.

The following structure applies only to device articles. Keep test files,
procedures and reporting instructions in the
[device compatibility tests](device-tests.md).

Use the device family for the filename and title, for example `garmin-edge.md`
and “Garmin Edge”. Put the date of the last verification in the frontmatter as
`verified`, for example `verified: 2026-12-08`. Open the article with one short
paragraph stating which model and import method the article covers. If other
models may behave similarly, say which remain untested. Explain each result
where it affects a route.

### From a report to a device article

Start each section with the behaviour a rider can expect and the conditions
under which it occurs. A reader should understand it without seeing the route,
screenshots or report. Leave out the test procedure, the contents of individual
photos and any explanation of why a screenshot was inconclusive. If the
behaviour matters but remains uncertain, say what is unverified.

Use an example only when it adds information. Choose details by what they
explain, then check those details against the original file and report.

- Keep a waypoint name when its spelling or truncation matters. For off-track
  waypoints, give the observed offsets (for example 0 m, 10 m and 50 m). Omit
  marker names and the kilometre along the route. For repeated visits, the
  distances along the route can be essential.
- If an importer reports ascent for a flat route, explain that discrepancy. Omit
  the route length and the ascent recorded on one screen unless they explain a
  calculation.
- Keep input and result distinct. If a number or name is needed, reproduce it
  accurately, including any rounding or truncation. Never substitute invented
  values. Keep the explanation independent of the test guide.
- Use “Waypoint¹” in the symbol table header. Link to the test guide only in the
  footnote below the table explaining where the waypoints come from.

Keep fields used only by GPeeks in the file format reference. Omit speculation
about whether another app or device reads those fields.

Keep observations with the behaviour they describe. Use “Additional Notes” only
for scope or version details that affect several sections. Distinguish the
import service, the device after sync and a direct file import. A result in a
web planner establishes only what that planner does.

Use the following headings in order where relevant. Omit sections that have no
observed behaviour to describe. Keep device import results separate from GPeeks
export substitutions. For a GPX import, pair the actual fields in the file with
the observed result. A value inserted into a name or comment is evidence of text
display only. Document export conventions in the file format reference, and
those of a FIT course in [The FIT course for a Garmin Edge](fit-course.md).

```markdown
## File formats

- Route import – compare accepted file formats in a table for this device. Name
  the service or device that accepts each format. Separate direct import from
  import through a service.
- Evidence – cite manufacturer documentation and distinguish it from verified
  imports. Mark unknown support as unverified. Activity and workout uploads do
  not establish route support.
- Import limits – explain the practical effect of confirmed limits on file size,
  filename, route title, track points and waypoints. Keep each limit tied to its
  import method.

## Waypoints

- Names – maximum length, truncation and special characters
- Types and symbols – values in the imported file, observed markers and missing
  markers
- Position along the track – matching waypoints to the track, outbound and
  return legs, repeated passes
- Distance from the track – handling of waypoints off the track
- Elevation – whether the recorded elevation is retained

## Notes

- Route notes
- Waypoint notes
- Markdown, links and line breaks
- Length limits

## Cut-offs and planned stops

- Planned start time
- Cut-offs at waypoints
- Cut-off at the finish
- Planned stops at waypoints
- Support for native timers in formats that supply them
- Handling of absolute clock times and relative times

## Known issues

- Confirmed limitations
- Data loss on import and re-export
- Known differences between the import service and the device
- Available solutions, where applicable
```

### Editorial review

- Keep “File formats” focused on route import. Summarise the differences that
  matter for choosing a format and link to the relevant sections. Leave out
  GPeeks export capabilities, planned features and blanket recommendations.
- Give each limitation a consequence. If an importer truncates names, explain
  which names become indistinguishable and how to keep them distinct. A later
  sync cannot recover text already discarded on import.
- Mention uncertainty where it affects the choice or the expected result. Group
  related gaps and omit lists of unrelated unknowns. Keep the scope of
  verification next to the result when it affects its interpretation.
- Read the table of contents on its own. Use precise terms such as “Waypoint
  names” and “Position along the track”. Avoid narrative headings such as “Two
  visits to the same place”.
- Lead with the consequence for the rider and the conditions that cause it.
  Remove test chronology, promotional language and descriptions of how the
  result was discovered. Use a short numerical example only to clarify a rule.
- Attribute each result to the file format and transfer method that produced it.
  Compare GPX and FIT side by side where they differ. Distinguish what GPeeks
  writes from what the service retains and what the device displays.
- State the limits of the evidence. A waypoint missing at 50 m establishes the
  result at 50 m. The exact threshold may still be unknown. Never infer lack of
  support from an untested feature.
