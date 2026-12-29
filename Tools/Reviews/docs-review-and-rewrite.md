# Review and rewrite documentation

You take each article named in the request through a review and a rewrite, and
leave a page on which the maintainer compares the old text with the new. Two
subagents do the reading and the writing for each article. You brief them, check
what comes back and repair it.

## Why it takes three

**The reviewer** has to know nothing but the articles, or the review is
worthless: it finds the places where a reader without the code gets stuck. You
have read code, history or this conversation, so it cannot be you. It gets
[docs-review.md](docs-review.md) and the name of the article, and not a word
about what you expect it to find.

**The writer** needs the opposite: the code, the tests, the history and every
note there is. It gets [docs-rewrite.md](docs-rewrite.md), the article and the
report.

**You** stand for the facts. A subagent can run on a smaller model than you and
has none of your context. Expect a writer to delete a statement because it found
no evidence in the place it looked, to retell a test where a rule belongs, and
to break markup. Do not pass a rewrite on unread.

## Before you start

1. Work out the list of articles from the request. A pattern such as
   `Documentation/companion-*.md` stands for every file it matches. Say in one
   line which articles these are and how many subagents that makes, then go on.
2. Run `git status --short` on them. The page compares the last commit with the
   working copy, so an article with uncommitted changes shows those as part of
   the rewrite. Say which articles that concerns.
3. Pick a folder outside the repository for the reports, such as the scratch
   folder of the session. Below it is `<reports>`, and `<name>` is the file name
   of an article without `.md`.
4. Note where the pages are to go. If the request names a folder, that is
   `<pages>` below. If it names none, the tool that builds the pages picks one.

The review reports, the writers' reports and what you add to them are in
English, whatever language the user writes in.

## For each article

Run the articles side by side and the steps of one article in order.

### 1. Review

Start a subagent with this request and nothing more:

> Work in `<repository>`. Read `Tools/Reviews/docs-review.md` and do what it
> says for one article: `<article>`. That file is your whole brief. Keep to its
> limits: read no source code, tests, fixtures, tools, history or web pages, and
> change no file in the repository.
>
> Write the report in English. Save it to `<reports>/<name>-review.md` as well
> as giving it as your last message. That is the only file you write.

### 2. Rewrite

When the report is there, read it. Then start a second subagent:

> Work in `<repository>`. Read `Tools/Reviews/docs-rewrite.md` and do what it
> says.
>
> - Article: `<article>`
> - Review report: `<reports>/<name>-review.md`
> - Your report: `<reports>/<name>-report.json`
> - Further sources: `<sources>`

Under further sources, name what you know and the writer cannot find by itself:
notes with measurements, a decision from this conversation, another article
revised in the same run. Where a finding rests on an assumption that you can
already see is wrong, say so here, with the evidence.

### 3. Check

Read `git diff -- <article>` from the first line to the last, beside the
writer's report.

- **Every sentence that is gone or weaker.** The report has to name evidence
  that contradicts it. If it does not, look for the evidence yourself, in the
  history of the article and the sources you named. Without it, put the sentence
  back.
- **Every sentence that is new.** It is a rule with its condition, in the
  present tense, and you can point at what it rests on. A retold test goes back
  to the writer or is rewritten by you.
- **Numbers.** Recompute each count and example that changed.
- **Markup.** The frontmatter and all inline HTML are byte for byte as before,
  tables are whole, and each link in the article points at a heading that
  exists.
- **Headings.** None that another file links to is renamed or gone, which
  `rg -n "<name>.md#" . --glob '!node_modules'` shows.
- **Scope.** `git status --short` shows the article and nothing else of the
  writer's.

Repair small things yourself. Send a larger one back to the same subagent with
the passage and what is wrong with it. When a rewrite fails on most of these
points, rebuild it from the committed article with the findings that hold. That
is faster than repairing it.

Then bring the writer's report up to date:

- add a list `checked` with one line for each thing you put back or repaired
- correct `notes`, `open`, `derived` and `skipped` where your changes made them
  wrong
- add `lead`, one sentence on how this page came about

### 4. Format and test

Once, after the last article:

```sh
just repo format-docs                         # again if it reports changed files
just website test unit doc-index doc-target
just website test fast decisions.test.ts      # if decisions or known issues changed
```

### 5. The page

```sh
just repo compare-docs <article> --report <reports>/<name>-report.json --review <reports>/<name>-review.md
```

Add `--out <pages>` if the request named a folder for the pages. The tool writes
`<name>.html` there and prints the path. Without `--out` the page goes to a
folder in the temporary directory of the system.

## Articles that belong together

Articles rewritten in one run link to each other, and each writer saw the others
as they were before. After the last rewrite, read the new versions against each
other once: the same thresholds, defaults, units and terms, and links that still
point at what the sentence promises. Fix what disagrees, add it to `checked` of
the articles concerned and write their pages again.

## What you report

For each article:

- the path of its page
- how many findings there were, how many were acted on and how many were skipped
- the open facts, since only the user can settle them
- what you put back or repaired after the writer

Then what was run and whether it passed. Commit nothing.
