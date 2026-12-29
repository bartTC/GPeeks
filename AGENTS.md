# GPeeks

GPeeks is a macOS app (macOS 14 and later) for looking at GPX routes of
long-distance and multi-day adventures, by bike or on foot: map, elevation
profile, climbs, waypoints, a time estimate, the surface and places of supply
from OpenStreetMap. It is published, from version 1.0 on: the file format and
the settings are fixed. A change to either has to keep reading what a released
version wrote, and needs a release, whose changelog names it.

## Before you start

Follow these shared rules and read the instructions for each area your change
affects, even when working from the repository root or in a shared directory.

- [Mac app](Sources/GPeeks/AGENTS.md) covers Swift, the app interface, maps,
  localisation, screenshots and packaging. It also applies to `Package.swift`,
  `Tests/GPeeksTests/`, `Resources/` and Mac tools in `Tools/`.
- [Companion](Companion/AGENTS.md) covers the phone app, simulator, preview
  server in `Companion/tools/`, QR generator and screenshots in `Tools/` and
  Companion tests.
- [Website](Website/AGENTS.md) covers Astro pages, the style guide, website
  tests, documentation rendering and the development server.
- [Documentation](Documentation/AGENTS.md) covers writing and maintaining
  articles, decisions, known issues and device references.

For shared GPX changes, read both app guides. Before writing or revising public
documentation, read the documentation guide and the guide for the product being
documented. The
[rules for definition lists and tables](Documentation/AGENTS.md#definition-lists-and-tables)
apply to every Markdown file. Paths in commands are relative to the repository
root.

## Language

Write everything in this repository in English, regardless of the language of
the conversation. This includes source code, comments, filenames, app text, the
website and its local style guide, documentation, tools, downloads, tests,
fixtures, example routes and text in screenshots. Use English for commit
messages and GitHub content too. Preserve proper names, original source credits
and verbatim transcripts such as the Zugspitze demo.

Write design notes, mockup text and concept documents in English too. Translate
German drafts before adding them to the repository.

Only the Mac app is localised. Its guide covers translation files.

## Commands

Follow [Setting up](CONTRIBUTING.md#setting-up) to install `just` and
`just-more`. Run commands through `just`. Run it without arguments for the main
menus or use `just help` for all commands. Add a recipe for any helper used
repeatedly and invoke it through that recipe.

```sh
just test                 # run every test of the repository, as a release does
just repo hooks           # run all pre-commit hooks
just skill zip            # rebuild Contrib/Skills/gpeeks.zip after every change to the skill
just release publish 1.0  # test and build the release 1.0 of main on this Mac, then ask
                          # before pushing main and v1.0 and publishing it on GitHub
```

Run `just repo format-docs` for Markdown. Each project guide lists its build and
test commands.

## Tests

- **Codex on macOS.** Request `require_escalated` on the first attempt for any
  command that launches Playwright's WebKit, including `just test`,
  `just companion test`, `just companion test browser`, `just website test`,
  `just companion screenshots` and one-off scripts that call `webkit.launch()`.
  The Codex sandbox blocks macOS services that WebKit needs at startup, so
  WebKit aborts and macOS shows a crash dialog.
- **Every bug gets a test.** Before fixing a bug, write a test that fails
  because of it, see it fail, then fix the bug; the test stays. A fix without a
  test is not done. Where a bug cannot be reached by a test yet, say so plainly
  instead of leaving the test out silently, and say what would have to change
  for it to be reachable.
- A new piece of logic (reading, writing, working something out) gets its tests
  with it.
- **Say which tests.** The report of a fix or a change names the tests written
  for it, says whether they were seen to fail first, and says what was only
  tried by hand and has no test. The user is not to have to ask.
- A test says what must be so, worked out by hand; it does not copy what the
  code gives today.

### Shared GPX fixtures

`Fixtures/README.md` describes each sample and what to check by hand.
`FixtureFilesTests` opens them in the Mac app through to the map.
`Companion/tests/app/gpx.test.ts` reads them in WebKit.

For each new case, edit `Fixtures/make.py`, run `just gpx generate` to
regenerate the files and index, then record the expected import result by hand
in `Tests/GPXFixtures.json`. Run `just gpx parity` to compare both apps. Keep
the optional large examples separate.

## Code comments

Comments are read by someone opening this file months from now, with no
knowledge of this conversation or of what the code looked like before. Write
only comments that help that reader. If the code is self-explanatory, add no
comment.

### What a comment is for

A comment explains why the code is the way it is when that isn't obvious from
the code itself: a constraint, an invariant, a workaround, a non-obvious
tradeoff. Describe the code as it is now, in present tense.

### What stays out of the code

Anything about how we got here belongs in the reply to the user or in the commit
message, never in a comment. That includes: what was changed, fixed, added, or
removed; what the previous version did; what the user asked for; what was tried
first; and references to "the issue", "the new approach", or "as requested".

### How to write one

When a comment explains a choice, write it as one plain statement: what was
chosen, then the constraint that forces it. Name things exactly ("GitHub's macOS
runners", "Ubuntu 24.04's packaged just") instead of alluding to them. Don't
narrate a sequence of events, and don't use pronouns or shorthand whose meaning
depends on the conversation rather than on the code. Write idiomatic English,
even if the conversation is in another language.

### Check before saving

Reread each comment you added and ask: would this make sense to someone who
never saw this conversation, and does it tell them something the code doesn't?
If not, delete it or rewrite it.

### Examples

Bad (history of the change):

```text
// Fixed: now using a Map instead of the array to avoid the O(n²) bug
// Changed per user request to retry 3 times
// New helper function for the refactor
```

Bad (right content, told as a story):

```text
# Linux, because a Mac at GitHub is often not to be had. The job then
# ends without a single test, and a broken one goes unnoticed.
```

Good:

```text
// Map lookup keeps this O(n); the list can reach ~50k entries.
// Retries cover the upstream API's transient 503s during deploys.
# Linux rather than macOS: GitHub's macOS runners are often unavailable,
# and the job then ends without running any tests, which hides breakage.
# Ubuntu 24.04's packaged just is too old for our Justfile, so install
# it from Homebrew, which is on the runner image but not on PATH.
```

## Changelog

Update [CHANGELOG.md](CHANGELOG.md) using the
[changelog rules](CONTRIBUTING.md#changelog). Write one short English sentence
per user-visible change. Skip website changes and internal maintenance.

Not every commit needs an entry. Decide from the context, ideally at the end of
a session, when it is clear what the work amounts to for the user. Write one
entry for the specific problem that was solved or the feature that was added,
however many commits it took. Leave out steps on the way and fixes to something
that was not yet published.

- **Mac app.** Add changes under `### [Unreleased]` in `## Mac`. Before a
  release, write a summary above the list and show it to the user. Keep the list
  and leave `just release publish` to them.
- **Companion and the skill.** Add changes directly under `## Companion` or
  `## Skill`. They have no versions and no `[Unreleased]` section, since each
  change is live once it is pushed.

Put the newest change at the top of its list. Start each bullet with the date in
`[YYYY-MM-DD]` and an action verb such as Added or Fixed. Record a shared
feature once for each app.

## Git

Commit only when the user asks. Then run the relevant checks in the project
guides and look at whether the uncommitted work should be split by context into
several commits:

- If it belongs together, commit it.
- If it should be several commits, list them with their titles and the files or
  changes in each, and ask the user to confirm. Commit nothing before that.

If a change turns out wrong or the user does not want it, either amend the
commit (a correction to what was just committed) or revert it (the change is to
go).

**A commit message is a title and a description.** The title is one short line,
70 characters at most, that says what is so now, in the words of somebody who
uses the app. After an empty line comes the description, which may be as long as
it takes:

- what changed, and above all why it was done;
- what was thought about on the way: the other ways that were looked at, and
  what was decided not to do and for what reason, so that nobody has to guess
  later or tries it again;
- the tests, and what was only tried by hand.

The log has commits that are one line of many hundreds of characters. They are
no model: do not take the shape of a message from the commits before it.

**Issues and comments on GitHub are shown first.** Write out the title and the
whole text in the conversation and create nothing until the user has read it and
said yes, even when they asked for it. A change they ask for is shown again
before it goes up.

**A pull request is opened as soon as the user asks for one.** Push the branch
and open it without showing the text first. Then give the link, the title and
the text. Update the title and the text without asking when later commits make
them wrong. Open none unasked, and leave merging to the user.

### Worktrees

Work in the checkout the session was started in. Create a worktree when the user
asks for a branch or a worktree, or when another session is working in the same
checkout. Each session gets its own.

```sh
just repo worktree surface-fix   # .worktrees/surface-fix on the branch surface-fix
cd .worktrees/surface-fix
```

- Use the recipe, not `git worktree add` or a worktree feature of your own tool.
  It copies the ignored files listed in `.worktreeinclude` and installs the npm
  packages. Add a file there when a new worktree cannot do without it.
- A new branch starts from the last commit on the local `main`. Uncommitted
  changes in the main checkout are not in it; say so when the work needs them.
- Edit, test and commit inside the worktree. Leave the files of the main
  checkout and of other worktrees alone.
- Port 4321 of the website, port 8767 of Companion and the settings of
  `GPeeksTest.app` are shared by all worktrees. When one is in use, do not stop
  what another session started.
- When the user wants the branch on `main`, run `git rebase main` in the
  worktree, then `git merge --ff-only <name>` in the main checkout. No merge
  commits.
- Remove a worktree only when the user asks, with
  `git worktree remove .worktrees/<name>`. This also deletes the copied ignored
  files, so first name any that were changed there.

## GitHub Actions

The user starts every run. Do not start or rerun one (`gh run rerun`,
`gh workflow run`), and do not wait for one to end: no `gh run watch`, no
`gh pr checks --watch`, no script that asks again and again. While a script
waits, the user cannot talk to the session.

When a run has failed, read its log once, say what failed and give the exact
step to take. After a push, say what was pushed and end the turn; look at the
result of its runs only when asked.
