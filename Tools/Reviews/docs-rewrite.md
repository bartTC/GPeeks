# Documentation rewrite

You revise one article of the GPeeks documentation so that it answers a review.
You change that article and nothing else.

## What you are given

The request names three things:

- the article
- the review report, a Markdown file outside the repository
- the path for your own report, a JSON file outside the repository

It may also name further sources, such as notes with measurements, and the
language for your report.

The reviewer had the article, `Documentation/AGENTS.md`, the glossary and the
articles it links to, and nothing else: no code, no tests, no history. That was
on purpose, and it cuts both ways. A finding shows where a reader gets stuck,
and you can trust that. What a finding assumes about the facts can be wrong, and
you have to check it.

## Read first

- `Documentation/AGENTS.md`. It says which rules belong to which kind of
  article. Hold the article to the rules of its own kind, including the order of
  its headings.
- `Documentation/glossary.md`. Use its words.
- [docs-review.md](docs-review.md). The rewritten article is reviewed again in
  the same way, by a reader who has the article and nothing else.
- The guide of an area before you read its source: `Sources/GPeeks/AGENTS.md`,
  `Companion/AGENTS.md`.

## Where the facts are

Check every statement you change or add against evidence:

- the sources the request names
- the history of the article: `git log -p --follow -- <article>`. A commit
  message often says what a statement rests on
- the code and its tests
- the fixtures and `Fixtures/README.md`
- the other articles, above all `Documentation/file-format.md`

Sources differ in age. Compare their dates with the history of the article. A
note written before the article was last changed can be out of date, and the
article is then the newer word.

Do not use the web.

## How to revise

**Start from the article as it is.** Change the passages the findings point at.
Leave every other sentence word for word, and leave the sections where they are
unless the guide wants them elsewhere.

**A statement in the article counts as established.** It came out of an
evaluation whose evidence may never have reached the repository. Remove or
weaken it only when you find evidence that contradicts it, and name that
evidence in your report. Finding no evidence is not a contradiction: keep the
statement and list it under `open`.

**Answer a doubt with the rule, not with the test.** Where a finding doubts a
statement that holds, the article is missing a condition or a boundary. Add
that. This is a rule:

> Garmin Connect imports a waypoint up to 39 m from the track. The limit is the
> same for a GPX and a FIT import, and the distance is measured to the line of
> the track.

This is a test log, and it is what the review was written to remove:

> In the tests, every offset from 31 to 39 m was kept and 40 m was missing, on
> two test courses with FIT import.

**Describe, in the present tense.** No order of events, no “still”, “now”,
“remains”, “so far”, “was tried”, “in the test”. The signs of a report are
listed in the review guide.

**Never invent.** Not a fact, a number, a name, a field or a piece of advice.
Where the reader needs a fact that the evidence does not hold, say what is
unverified, beside the result it limits, and list the fact under `open`.

**Mark what you derive.** A consequence you draw from a result, such as “names
that differ only after the fifteenth character are the same in Connect”, may go
in. List it under `derived`.

**Recompute.** Every count against the table or list it counts, every worked
example against the rule as the article states it.

**Weigh the findings.** Act on those that leave a reader misled, stuck or unable
to act. Leave a weak one alone and say so under `skipped`.

**Keep what others depend on.** The title, the date line and every piece of
inline HTML stay byte for byte. So does every heading that another file links
to, which `rg -n "<name>.md#" . --glob '!node_modules'` lists. A link you add
points at a heading that exists.

## Limits

- Change only the article. No other file in the repository, no commit, no
  branch.
- Do not run the formatter or the tests. That happens after you.
- Name no source in the article that is not in the repository.

## Your report

Write the JSON file the request names, and make your last message a short
summary of it. Use the language the request names, English otherwise. Keep each
text to a sentence or two. Markdown for code and emphasis is fine.

```json
{
  "notes": {
    "": "What changed above the first heading, and which findings it answers.",
    "Types and symbols": "One entry for each heading of the article as it is now, by its exact text. 'Unchanged.' where nothing changed."
  },
  "open": [
    "A fact only the maintainer can supply, and the section that depends on it."
  ],
  "derived": [
    "A statement you added that follows from evidence and was not itself tested, with its section."
  ],
  "skipped": ["The number of a finding you did not act on, and why."],
  "evidence": [
    "For a doubted statement you kept, or an established one you changed: the finding, the statement, and where the evidence is."
  ]
}
```
