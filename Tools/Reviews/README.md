# Reviews

Prompts and tools for reviews that a coding agent runs. Each review is a prompt
in this folder. To start one, tell an agent to read the prompt and name the
files it applies to:

> Read `Tools/Reviews/<prompt>.md` and apply it to `<files>`.

Each review has a command that opens Claude Code with this sentence, such as
`just repo review-docs <files>`.

The prompt says what the agent reads, what it may change and what it reports. A
prompt and the files that belong to it share a prefix, such as `docs-`.

- **[Documentation](#documentation):** Reads articles of `Documentation/` as a
  reader without the code would, rewrites them from the findings and shows the
  old text beside the new.
- **[Summaries](#summaries):** Gives articles of `Documentation/` a short
  summary in their frontmatter.
- **[Release notes](#release-notes):** Writes the introduction of a release from
  the changes under `### [Unreleased]` in `CHANGELOG.md`.

## Documentation

These prompts and a tool take an article of `Documentation/` through a review
and a rewrite. A run changes the articles in the working copy and leaves one
page for each article, with the committed text on the left and the new text on
the right.

The review rests on one idea: the reviewer knows nothing but the articles. An
agent that has changed the code or evaluated a device test reads its own
knowledge into every sentence and cannot see what a reader is missing. A reader
without the code can. [docs-review.md](docs-review.md) explains this at length.

### The files

- **[docs-review-and-rewrite.md](docs-review-and-rewrite.md):** The prompt you
  start a run with. It tells the main agent how to brief the two subagents, how
  to check what comes back and how to build the pages.
- **[docs-review.md](docs-review.md):** The brief of the reviewer. It also works
  alone, for a review without a rewrite.
- **[docs-rewrite.md](docs-rewrite.md):** The brief of the writer, who revises
  one article from a review report.
- **`docs-compare.mjs`:** Builds the page. `just repo compare-docs` runs it.

### Starting a run

Name one article, several or a pattern:

```sh
just repo review-docs Documentation/garmin-edge.md
just repo review-docs Documentation/companion-*.md --out ~/docs-review
```

This opens Claude Code with the prompt and the articles. `--out` names the
folder the pages are kept in. Without it they go to the temporary directory of
the system, and the summary gives their paths.

With another agent, open a session in the repository and say it yourself:

> Read `Tools/Reviews/docs-review-and-rewrite.md` and apply it to
> `Documentation/companion-*.md`. Put the pages in `~/docs-review`.

Write in any language: the reports and the notes on the pages are in English,
like the articles.

- **One article:** review, rewrite, check and page.
- **Several articles:** the same for every article, side by side.

- **The review alone:** a report in the conversation, and no file changes. Ask
  this in a fresh session: an agent that has worked on the article or its code
  is no longer the reader the review needs.

  > Read `Tools/Reviews/docs-review.md` for `Documentation/garmin-edge.md`.

- **The page alone:** for an article you or an agent changed in any other way.

  ```sh
  just repo compare-docs Documentation/garmin-edge.md
  ```

#### Before you start

- **Commit or stash open changes to the articles.** The page compares the last
  commit with the working copy, so an older uncommitted change shows up as part
  of the rewrite.
- **Use an agent that can start subagents.** The run starts two for each
  article: seven articles make fourteen.
- **Have `just` set up** as [CONTRIBUTING.md](../../CONTRIBUTING.md#setting-up)
  describes. The recipe for the page installs the npm packages of the website by
  itself, since it renders Markdown with one of them.

### The run at a glance

```text
          "Read Tools/Reviews/docs-review-and-rewrite.md
           and apply it to Documentation/companion-*.md"
                                 │
                                 ▼
┌─ Main agent ─────────────────────────────────────────────────────┐
│ lists the articles, looks at git status and picks a folder       │
│ for the reports                                                  │
└────────────────────────────────┬─────────────────────────────────┘
                                 │
             ┌───────────────────┼───────────────────┐
             │                   │                   │
         article A           article B           article C   …
             │                   │                   │
             ▼                   ▼                   ▼
┌─ Each article, all at the same time ─────────────────────────────┐
│                                                                  │
│  ┌────────────┐                                                  │
│  │ 1  Review  │  subagent    ──► <name>-review.md                │
│  └─────┬──────┘                                                  │
│        ▼                                                         │
│  ┌────────────┐                                                  │
│  │ 2  Rewrite │  subagent    ──► the article, changed            │
│  └─────┬──────┘                  <name>-report.json              │
│        ▼                                                         │
│  ┌────────────┐                                                  │
│  │ 3  Check   │  main agent  ──► the article, repaired           │
│  └────────────┘                  <name>-report.json, corrected   │
│                                                                  │
└────────────────────────────────┬─────────────────────────────────┘
                                 │
                                 ▼
┌─ Main agent, once for the run ───────────────────────────────────┐
│    Across articles     the new versions, read against each other │
├──────────────────────────────────────────────────────────────────┤
│ 4  Format and test     once, for all articles                    │
├──────────────────────────────────────────────────────────────────┤
│ 5  The page            one for each article                      │
└────────────────────────────────┬─────────────────────────────────┘
                                 │
                                 ▼
                        <pages>/<name>.html
```

### Who reads what

The three roles differ in what they are allowed to know. That is the point of
the split.

| Role       | Reads                                                   | Writes                  | Must not                             |
| ---------- | ------------------------------------------------------- | ----------------------- | ------------------------------------ |
| Reviewer   | The article, the guide, the glossary, linked articles   | The review report       | Read code, tests, history or the web |
| Writer     | The review report, code, tests, history, other articles | The article, its report | Change another file, format or test  |
| Main agent | Everything, and the conversation with you               | Repairs, the pages      | Pass a rewrite on unread, or commit  |

```text
              articles, guide,        code, tests,        the conversation
                  glossary               history              with you
                      │                     │                     │
 Reviewer    ─────────●                     ·                     ·
                      │                     │                     │
 Writer      ─────────●─────────────────────●─────────────────────○
                      │                     │                     │
 Main agent  ─────────●─────────────────────●─────────────────────●

 ● reads   ○ only what the main agent passes on   · never
```

### Step by step

#### Before the first article

The main agent turns the request into a list of articles and says how many
subagents that makes. It runs `git status` on the articles and names those with
uncommitted changes. It picks a folder outside the repository for the reports,
usually the scratch folder of the session.

#### 1. Review

A subagent gets [docs-review.md](docs-review.md), the name of one article and
nothing else, above all no hint of what to find. It reads the article as
somebody who plans or rides a route would, and reports each place where that
reader is misled, stuck or unable to act:

- a report where a description belongs, such as a retold test
- text that needs knowledge the reader does not have
- names and examples that carry no meaning
- links that do not fit, and disagreement between articles

Each finding has the file and line, the quoted passage, the kind, the problem
and what the passage would have to say. The report is saved as
`<name>-review.md`.

#### 2. Rewrite

A second subagent gets [docs-rewrite.md](docs-rewrite.md), the article, the
review report and whatever the main agent knows that is not in the repository.
It checks each finding against the code, the tests and the history, then changes
the article. Its rules:

- Start from the article as it is and change the passages the findings point at.
- A statement in the article counts as established. It goes only when evidence
  contradicts it.
- Answer a doubt with the rule and its boundary, not with the story of a test.
- Never invent a fact. What nobody can supply is stated as unverified.
- Leave weak findings alone and say so.

It writes `<name>-report.json`: a note for each section, the open facts, what it
derived, which findings it skipped and where the evidence is.

#### 3. Check

The main agent reads the whole diff of the article beside that report. The
writer can run on a smaller model and has none of the conversation, so this step
is where its mistakes are caught:

- **A sentence that is gone or weaker:** The report names evidence against it.
  Otherwise the sentence goes back in.
- **A sentence that is new:** It is a rule with its condition, in the present
  tense, and rests on something the main agent can point at.
- **Numbers:** Each count and each worked example that changed is recomputed.
- **Markup:** The frontmatter and all inline HTML are unchanged, tables are
  whole and links point at headings that exist.
- **Headings:** None that another file links to is renamed or gone.
- **Scope:** The writer changed the article and nothing else.

Small faults are repaired on the spot and larger ones go back to the writer. A
rewrite that fails on most points is rebuilt from the committed article with the
findings that hold. The main agent then corrects the report and lists in it what
it put back or repaired.

#### Across articles

Each writer saw the other articles as they were before the run. After the last
rewrite, the main agent reads the new versions against each other once:
thresholds, defaults, units, terms and the links between them.

#### 4. Format and test

Once, after the last article:

```sh
just repo format-docs
just website test unit doc-index doc-target
just website test fast decisions.test.ts      # if decisions or known issues changed
```

These tests check that the articles are listed and that links have a target.
They do not check what an article says.

#### 5. The page

```sh
just repo compare-docs <article> --report <name>-report.json --review <name>-review.md
```

One page for each article goes to the folder named with `--out`. Without it the
page goes to `gpeeks-docs-review` in the temporary directory of the system. The
tool prints the path of each page.

#### The summary

The run ends with a summary in the conversation: for each article the path of
its page, how many findings were acted on and skipped, the open facts and what
was repaired after the writer. Then it says which checks ran and whether they
passed.

### The page

```text
┌────────────────────────────────────────────────────────────────────┐
│ Garmin Edge: before and after                                      │
│ date · file · words before and after · how the page came about     │
├────────────────────────────────────────────────────────────────────┤
│ ┌─ Open facts ───────────────────────────────────────────────────┐ │
│ │ what only the maintainer can settle                            │ │
│ └────────────────────────────────────────────────────────────────┘ │
│ ┌─ Repaired after the rewrite ───────────────────────────────────┐ │
│ │ what the main agent put back or corrected                      │ │
│ └────────────────────────────────────────────────────────────────┘ │
│ ▸ Derived, not tested                                              │
│ ▸ Findings not acted on                                            │
│ ▸ Evidence for statements the review doubted                       │
│ ▸ Review report                                                    │
├────────────────────────────────────────────────────────────────────┤
│ Types and symbols   what changed here, and for which finding       │
│ ┌─ Before ─────────────────────┐  ┌─ After ──────────────────────┐ │
│ │ the section as committed     │  │ the section now              │ │
│ └──────────────────────────────┘  └──────────────────────────────┘ │
│                                                                    │
│ … one such pair for each heading, in the order of the article now  │
└────────────────────────────────────────────────────────────────────┘
```

Sections are matched by their heading. A section that is new has an empty left
side, and one that is gone has an empty right side. The two boxes at the top are
the ones to read first: the open facts are questions to you, and the repairs
show where the writer went wrong.

### What a run leaves behind

- **Working copy:** The rewritten articles, uncommitted. Nothing else in the
  repository changes.
- **The pages folder:** `<name>.html` for each article, in the folder you named
  or in the temporary directory of the system, which the system empties by
  itself. A page stands for itself: the review report and the notes from the
  writer's report are inside it.
- **The reports folder:** `<name>-review.md` and `<name>-report.json` for each
  article. A scratch folder is cleared sooner or later, which loses nothing the
  page does not hold.
- **Git:** No commit and no branch. Committing is yours.

### After a run

1. Read the pages, the two boxes at the top first.
2. Settle the open facts in the same session. The main agent knows which
   sentences depend on each fact and where the others come from.
3. Ask for the pages again if articles changed.
4. Commit. A page built after the commit shows the same text on both sides, so
   keep the pages you still want to read.

For a second opinion on a rewritten article, ask for the review alone in a fresh
session.

## Summaries

This prompt gives an article a summary: one short sentence that says what the
article is about, kept in the frontmatter of its file as the field `summary`.
The text of the article stays as it is, also its opening paragraph.

One subagent writes the summary of one article and reads nothing but that
article, the guide and the glossary. A summary may say only what its article
says, and an agent that knows the code or the other articles adds to it without
noticing. The main agent checks each summary against its article and reads all
of them against each other. A tool writes them into the files.

### The files

- **[docs-summarise.md](docs-summarise.md):** The prompt you start a run with.
- **[docs-summary.md](docs-summary.md):** The brief of the subagent: what a
  summary says, how long it is and how it opens.
- **`docs-summary.mjs`:** Writes a text file as the summary of an article. The
  prompt calls it as `just _repo_summary-write`. It leaves every other field of
  the frontmatter and the text of the article byte for byte, and refuses a text
  that is too long or has markup.

### Starting a run

Name the articles. An article that has a summary keeps it and gets no subagent,
unless `--replace` is given.

```sh
just repo summarise-docs Documentation/*.md
just repo summarise-docs Documentation/companion-*.md --replace
```

This opens Claude Code with the prompt and the articles. With another agent,
give it the prompt yourself:

> Read `Tools/Reviews/docs-summarise.md` and apply it to
> `Documentation/companion-*.md`. Replace existing summaries.

The run changes the frontmatter of the articles and commits nothing. Its summary
in the conversation has the text for each article and what the main agent
changed after a subagent.

`just repo test reviews` runs the tests of the command and of the tool.

## Release notes

`release-notes.md` is the prompt for the paragraph that introduces a release of
the Mac app. The paragraph goes above the list under `### [Unreleased]` in
`CHANGELOG.md`, and a release shows it above “All changes in detail”. The prompt
has no command. Give it to an agent yourself:

> Read `Tools/Reviews/release-notes.md` and do what it says.

The prompt names what the agent reads: the list under `### [Unreleased]` in
`## Mac` of `CHANGELOG.md`, or the newest release section when that list is
empty. Name a version in the request to get the paragraph for that release. The
agent returns the paragraph in the conversation and changes no file.
