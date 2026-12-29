# Summary of an article

You write the summary of one article of the GPeeks documentation. GPeeks is a
macOS app for looking at GPX routes of long-distance rides and walks, and
Companion is its phone app. You change no file in the repository. You hand in
one sentence.

## What the summary is for

The summary stands apart from the article: in small type above it on the
website, and wherever articles are listed. A reader takes it in at a glance and
decides whether this is the article they need. So it names what the article is
about. It does not teach what the article teaches, and it does not list what is
in it.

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

- **The subject.** Name the thing and the one or two questions a reader opens
  the article for. The headings show the range of the article: choose what holds
  for the whole of it, not for the first section alone, and do not go through
  the sections one by one.
- **Its limit**, inside the same sentence, where the article covers its subject
  for one device or one way of importing only: "imported as GPX through the
  Hammerhead Dashboard".

Leave out:

- anything the article does not say, however sure you are of it
- thresholds, defaults, measurements and dates. They live in the article and
  change there. Names of devices, services, file formats and sports are fine
- other articles: a summary names none, also none that the article points to
- whom the article is for
- how the article is built ("the first section", "a table lists", "it also
  covers")
- praise and promises ("comprehensive", "everything about", "learn how")

## How it is written

- **Plain text in English.** No Markdown, no code font, no links, no HTML. Do
  not write the names of elements, attributes, functions or files: say "the
  description of a waypoint", not its element.
- **One sentence, 30 words at most.** Aim for 15 to 25 words. A summary that
  needs more is listing the article: cut it down to what a reader would look the
  article up for.
- **Open with the subject.** Begin with How, What, Which, Where or Why and the
  thing itself: "How GPeeks estimates moving time …", "What a Hammerhead Karoo
  shows of a route …". The sentence may go on after a comma with one more
  question, or after a colon with a few points. Never begin with the article
  ("This article describes …").
- **The present tense.**
- **The words of the glossary and the labels of the app.** One thing has one
  name.

## Examples

For an article on the surface:

> How GPeeks matches a track to roads and paths in OpenStreetMap, and when those
> matches can be wrong.

For a device article:

> What a Hammerhead Karoo shows of a route from GPeeks imported as GPX through
> the Hammerhead Dashboard: waypoints, notes, cut-offs and planned stops.

These fail:

> How GPeeks works out the surface of each stretch of a route from
> OpenStreetMap: how the track is matched to nearby ways, how their tags give a
> surface kind, and which map data a lookup needs. It also covers saved surface
> matches, removing them, and where the result can be wrong.
>
> How the surface changes the time is described in Time estimate.

It goes through the sections of the article, has two paragraphs and names
another article. The first example says what a reader needs of it in one
sentence.

> This article provides a comprehensive overview of the time estimate.

It names the article instead of the subject, praises it, and says nothing of
what it covers.

> GPeeks assumes 150 W and 90 kg for cycling and limits hiking to 300 m of
> ascent per hour.

It retells facts of the article, with numbers that change there, and leaves the
reader without an idea of the article's subject.

> How `TimeEstimate` works, see the [settings](time-estimate.md#settings).

It has code font and a link, and names a part of the source code.

## What you hand in

Save the summary to the file the request names: the sentence and nothing else.
No title, no quotation marks around it.

Make your last message the summary, followed by one line for each doubt you had:
a part of the article you left out on purpose, or a subject you could not name
in the words of the glossary.
