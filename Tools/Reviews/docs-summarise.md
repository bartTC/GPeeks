# Summaries for documentation

You give each article named in the request a summary: one short sentence in the
frontmatter of its file that says what the article is about. A subagent writes
the summary of one article. You brief the subagents, check what comes back, and
a tool writes it into the files.

## What the request says

- **The articles.** Files or a pattern such as `Documentation/companion-*.md`.
- **Whether to replace existing summaries.** Yes or no. If the request does not
  say, it is no: an article that has a summary keeps it and gets no subagent.

## Why a subagent writes it, and only one

A summary may say only what its article says. You have read code, other articles
or this conversation, and what you know from there gets into a summary without
your noticing. A subagent that has the one article and nothing else cannot add
to it. So you do not write summaries. You check them.

One subagent for each article is enough. Nothing has to be looked up in the
code, since what is not in the article does not belong in its summary.

## Before you start

1. Work out the list of articles from the request. A pattern stands for every
   file it matches, except `AGENTS.md`, which is no article.
2. Unless the request says to replace, leave out each article whose file begins
   with frontmatter that has a `summary` field with text. Say in one line how
   many subagents that makes and which articles keep their summary, then go on.
3. Pick a folder outside the repository for the texts, such as the scratch
   folder of the session. Below it is `<texts>`, and `<name>` is the file name
   of an article without `.md`.

Everything written in a run is in English, whatever language the user writes in.

## For each article

Run the articles side by side.

### 1. Write

Start a subagent with this request and nothing more:

> Work in `<repository>`. Read `Tools/Reviews/docs-summary.md` and do what it
> says for one article: `<article>`. That file is your whole brief. Save the
> summary to `<texts>/<name>.txt`. That is the only file you write: change no
> file in the repository.

Say nothing about what you expect the summary to contain.

### 2. Check

Read the text beside its article.

- **Every statement is in the article.** Go through the summary clause by clause
  and find the passage for each. What has none goes out, also when you know it
  to be true: the summary would promise what the article does not hold.
- **It holds for the whole article.** Compare it with the headings. A summary
  that fits the first section alone is rewritten. It does not name every
  heading: add no clause for a section it leaves out.
- **It keeps the rules of the brief**, [docs-summary.md](docs-summary.md): plain
  text, the opening, one sentence of 30 words at most, the words of the
  glossary, no thresholds or dates, no other article named. Count the words
  yourself: the tool accepts longer texts.

Repair a small fault in the text file yourself. For a larger one, send the text
back to the same subagent with the clause and what is wrong with it.

## All summaries side by side

Each subagent saw one article, so the summaries can differ in length and tone,
and two of them can claim the same subject. After the last one, read all texts
against each other once:

- the same word for the same thing in every summary
- openings of the same kind
- no summary several times as long as the rest without a reason in its article
- where two articles border on each other, each summary shows which side it has
  by its own subject, without naming the other article

Change the text files where they disagree.

## Into the articles

For each article, with `--replace` at the end if the request says to replace:

```sh
just _repo_summary-write <article> <texts>/<name>.txt
```

The tool writes the summary into the frontmatter and leaves every other field
and the text of the article as they are. It refuses a text that is too long or
has markup and says why: correct the text file and run it again. It refuses an
article that has a summary unless `--replace` is given. Write no frontmatter by
hand.

Then, once:

```sh
just repo format-docs                        # again if it reports changed files
just website test unit doc-index doc-target
```

Look at `git diff`. Each article has gained the lines of its summary at the top
and has lost none, unless a summary was replaced.

## What you report

- for each article, its summary
- what you changed after a subagent, and why
- the articles that kept the summary they had
- the doubts the subagents reported, where one is a question to the user

Then what was run and whether it passed. Commit nothing.
