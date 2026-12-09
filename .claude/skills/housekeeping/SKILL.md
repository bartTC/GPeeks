---
name: housekeeping
description: Housekeeping pass over the GPeeks code - formatting, naming, file structure, dead code and comments brought in line with the conventions the code already follows, with no change in behaviour and no new features. Use when asked to clean up, tidy or do housekeeping on the codebase ("aufräumen", "cleanup pass", "housekeeping").
---

# Housekeeping pass

A housekeeping pass over this macOS app. No behaviour changes, no new features.

## Before editing

1. Read `CLAUDE.md` and skim the project layout (`Sources/GPeeks`, `Documentation/`, `build.sh`,
   `Info.plist`, `Resources/`). Infer the conventions the codebase already mostly follows:
   naming, file structure, MARK sections, access control, error handling. Where it is
   inconsistent, adopt the majority pattern; do not introduce new ones.
2. Write those conventions to `CLEANUP.md` and show them to the user. Start editing only
   after they have agreed.

## Rules

- Never rename anything that is persisted or looked up by string: UserDefaults keys, Codable
  keys, notification names, localization keys, `@objc` selectors, bundle IDs, and the element
  and attribute names GPeeks reads and writes in GPX files and in the suggestions file next
  to a route (`Documentation/reading-and-writing-gpx.md`, `Contrib/Skills/gpeeks-waypoints`).
- Formatting is done by swift-format or SwiftLint with the repo's config, in its own commit,
  not by hand. If the repo has no config, propose one and wait for agreement before running it.
- One commit per topic: formatting, naming, file structure, dead code, comments.
- After each commit's change, build with `./build.sh` and run the tests if the package has a
  test target. Stop and report if anything breaks.
- Delete dead code only if it is provably unreferenced, including from `Info.plist`,
  `Resources/`, string-based lookups and code under `#if TESTHOOKS` (build with
  `./build.sh --test-hooks` to check). Otherwise list it.
- Leave generated and vendored code alone.
- Bigger changes (splitting types, architecture) are listed as suggestions, not done.
- The map rule in `CLAUDE.md` holds here too: a tidy-up of `updateNSView` must not turn a
  diff of annotations or overlays into remove-all and add-all.

## Done when

- The app builds with no new warnings, and the tests are green where there are any.
- The user has a short summary per commit, and a list of the things deliberately left alone:
  dead code that could not be proven unreferenced, and the suggestions for bigger changes.
