# Summary of an article

You write the summary of one article of the GPeeks documentation. GPeeks is a
macOS app for looking at GPX routes of long-distance rides and walks, and
Companion is its phone app. You change no file in the repository. You hand in
one short text.

## What the summary is for

The summary stands apart from the article: in small type above it on the
website, and wherever articles are listed. A reader uses it to decide whether
this is the article they need. So it says what the article is about, and it does
not teach what the article teaches.

It is not the introduction. The article keeps its opening paragraph, and the
summary is written anew beside it.

## What to read

Read the article named in the request from the first line to the last. Read
`Documentation/AGENTS.md` for the kinds of article there are, and
`Documentation/glossary.md` for the words to use.

Read nothing else: no other article, also none that this one links to, no source
code, tests, tools or git history, and no web pages. A summary may say only what
its article says. With one article in mind, nothing else can get into it.

If the article already has a summary in the frontmatter at its top, do not use
it as a source and do not start from it.

## What it says

- **The subject and what the article covers of it.** Name the thing and the
  questions the article answers about it. The headings of the article show its
  range: a summary covers the whole of it, not the first section.
- **Whom it is for**, where the article has one kind of reader: somebody who
  tests a cycling computer, a translator, a contributor.
- **Its limits**, in a second paragraph, and only where a reader would otherwise
  open the wrong article: what the article covers only for one device or one way
  of importing, or what belongs to its subject and has an article of its own.
  Name such an article by its title. Most summaries need no second paragraph.

Leave out:

- anything the article does not say, however sure you are of it
- thresholds, defaults, measurements and dates. They live in the article and
  change there. Names of devices, services, file formats and sports are fine
- how the article is built ("the first section", "a table lists")
- praise and promises ("comprehensive", "everything about", "learn how")

## How it is written

- **Plain text in English.** No Markdown, no code font, no links, no HTML. Do
  not write the names of elements, attributes, functions or files: say "the
  description of a waypoint", not its element.
- **One or two paragraphs, 80 words at most in all.** Aim for 25 to 50 words.
- **Open with the subject.** Begin with How, What, Which, Where or Why and the
  thing itself: "How GPeeks estimates moving time …", "What a Hammerhead Karoo
  shows of a route …". This first clause may end in a colon and the points
  covered. Never begin with the article ("This article describes …").
- **Whole sentences after that**, in the present tense.
- **The words of the glossary and the labels of the app.** One thing has one
  name.

## Examples

For an article on the time estimate:

> How GPeeks estimates moving time for cycling, hiking and running: which
> settings the estimate starts from, how gradient, surface and fatigue change
> the speed, and where the result can be wrong.
>
> Arrival times, planned stops and daylight build on this estimate and are
> described in Times of day, daylight and stages.

For a device article:

> What a Hammerhead Karoo shows of a route from GPeeks when it is imported
> through the Hammerhead Dashboard: which waypoints appear and with which
> symbol, and how names, notes, cut-offs and planned stops arrive.

These fail:

> This article provides a comprehensive overview of the time estimate.

It names the article instead of the subject, praises it, and says nothing of
what it covers.

> GPeeks assumes 150 W and 90 kg for cycling and limits hiking to 300 m of
> ascent per hour.

It retells facts of the article, with numbers that change there, and leaves the
reader without an idea of the article's range.

> How `TimeEstimate` works, see the [settings](time-estimate.md#settings).

It has code font and a link, and names a part of the source code.

## What you hand in

Save the summary to the file the request names: the paragraphs, with an empty
line between two, and nothing else. No title, no quotation marks around it.

Make your last message the summary, followed by one line for each doubt you had:
a part of the article you left out on purpose, or a subject you could not name
in the words of the glossary.
