---
summary: >-
  How the texts of GPeeks are translated, and how a language is added.
---

# Translating

How the texts of GPeeks are translated, and how a language is added. GPeeks is
written in English and translated into German.

To change existing wording, edit the English text in the Swift source and its
line in every translation (`Resources/<language>.lproj/Localizable.strings`).
The English text is the key of that line, so the key changes with it. Keep the
placeholders; where a language needs them in another order, number them (see
[Placeholders](#placeholders)). A missing translation silently falls back to
English. `just mac run-language <language>` shows the result. To add a language,
follow the checklist below.

## Adding a language

Nothing is compiled: the `.strings` files are copied into the app as they are,
and the system reads them when the app starts. A language is a folder named by
its code (`fr`, `it`, `es`, `pt-BR`) with two files in it: `Localizable.strings`
and `InfoPlist.strings`. The code is the language in small letters, then the
script and the region if any, joined by hyphens: `de-AT`, `zh-Hans`,
`sr-Latn-RS`. The system does not read a folder named otherwise (`de_AT`,
`de-at`) and shows another language without reporting an error, so
`just mac translation new` refuses such a name and `just mac translation check`
reports a folder that has one.

1. Write the folder: `Localizable.strings` with every text of the app, and
   `InfoPlist.strings` with the texts of `Info.plist`, each still in English:

   ```sh
   just mac translation new fr
   ```

2. Translate the right side of every line in both files, by the rules below.
   Leave the left side as it is.

3. Add the language to `CFBundleLocalizations` in `Info.plist`:

   ```xml
   <array><string>en</string><string>de</string><string>fr</string></array>
   ```

4. `Sources/GPeeks/WaypointMapping.swift` has the words by which the kind of a
   waypoint from another program is guessed, in English and in each translated
   language: `types` for its `<sym>` and `<type>`, and `names` for its name,
   read only where those two give no match. Add those of the new language, where
   files in it are to be read: in lower case, with a space for `_` and `-`. A
   word matches anywhere in the text, and the first row with a match decides.

5. Check the files, build and look:

   ```sh
   just mac translation check fr   # lines missing or left over, placeholders that differ
   just mac run-language fr        # builds and opens GPeeks in French
   ```

   A translation is often longer than the English; column titles and buttons are
   where it shows.

`Tools/build.sh` copies everything in `Resources` into the app, so a new folder
needs no change to the build.

## Words

One thing has one word, in each language: the same English word is translated
the same way everywhere. Which word a language uses for a thing is in its
`Localizable.strings`; what the English word means is in the
[Glossary](glossary.md).

Texts are short and plain: labels, column titles, a sentence in a tooltip at
most. The texts do not depend on the sport, with one exception: the names of the
time in motion (riding, walking and running time) follow the sport.

## Rules for the strings file

Each line has a key and a translation and ends with a semicolon. A new
translation starts with the English text on both sides. Replace only the text on
the right.

```text
"Ends a stage" = "Ends a stage";
"%d open on arrival, %d closed, %d unknown" = "%d open on arrival, %d closed, %d unknown";
```

- **The key is the English text exactly as it is in the Swift source**, with
  every space, full stop and placeholder. "…" is one character, not three dots,
  and quotation marks are the curly ones (“ ”) where the Swift source has them.
  A key that differs by a single character finds nothing, and the text is shown
  in English.
- **When the English text changes**, its line keeps the old key and is not found
  any more. Nothing warns of it in the app: `just mac translation check` lists
  such lines as left over, and the new text as not translated.
- **The file is UTF-8.** Write letters as they are (é, ß, ł); only a quotation
  mark inside a text (`\"`) and a line break (`\n`) need a backslash. Comments
  are `/* … */`.
- **Every line ends with a semicolon.** One that is missing breaks the whole
  file: the app then shows everything in English. `plutil -lint` finds it; the
  pre-commit hooks (`just repo hooks`) run it on each commit, and
  `just mac translation check` reads the files as the system does.

### Placeholders

- `%@` stands for a text: a name, a distance with its unit, a time, a date,
  already written the way the user's region writes them. `%d` stands for a whole
  number.
- The translation has the same placeholders as the key, as many and of the same
  kind.
- Where a language needs them in another order, number them: `%1$@`, `%2$@`.
  Then every placeholder of that line has its number.
- There are no plural rules: `"%d suggestions"` is one text for every number.
  Choose words that read well for 1 as for 20, or put the number after a colon
  (`"Suggestions: %d"`).
- A `%` that is not a placeholder, as in "60 %", stays as it is.

### What is a key and what is not

- Units are not translated: km, m, mi, ft, km/h, W, kg are the same in every
  language. The one exception is `gain.unit`, the unit of metres climbed: "m" in
  English, "Hm" in German. Its key is not an English text, so English has it in
  `Resources/en.lproj/Localizable.strings`, with a comment above it that
  `just mac translation check` shows beside the English text, as it shows the
  comment of a text in the Swift source.
- `Resources/<language>.lproj/InfoPlist.strings` translates what the system
  shows of the app: the kind of document in Finder ("GPX file") and the question
  before GPeeks may make a note in Notes. Its key,
  `NSAppleEventsUsageDescription`, is a name from `Info.plist`, not an English
  text.

## How it works

**English is in the Swift source**, as the text itself: there are no keys to
look up. The translation of a text is found by the English text. The Swift
source is also the list of texts: `just mac translation check` and
`just mac translation new` build GPeeks with `-emit-localized-strings`, which
has the compiler list every literal that is a text to translate. The Swift
source is the measure: each translation is checked against it, not against
another translation.

- A text in a SwiftUI view (`Text("Stages")`, `Button("Save")`,
  `Toggle("Ends a stage", …)`) is translated by itself: a string literal there
  is a `LocalizedStringKey`.
- Any other string goes through `L("…")` (`Format.swift`): a text put together
  with `String(format:)`, the title of an alert, the title of a kind. `L` takes
  a `String.LocalizationValue`, not a `String`: a literal, or a parameter of
  that type that is given one (`label(_ key:)` in `ClimbList.swift`), so that
  the compiler sees every text. A key made of a `String` at run time
  (`LocalizedStringKey(variable)`) is one the check cannot see; translate the
  text where it is written instead.
- `Text(variable)` with a `String` is shown as it is: right for a text that is
  in the user's language already.
- Numbers go into a text with `String(format: L("%d suggestions"), count)`, not
  by interpolation. `Text("\(count) suggestions")` would look for the key
  `"%lld suggestions"`, which the strings files do not have.
- `Text(verbatim:)` is for what must not be translated: a name (GPeeks, Claude
  Desktop), a unit, a space. A literal in `Text("…")` would be a text to
  translate in every language.
- A new text in the Swift source needs its line in every translation in the same
  change. A translation that lacks it shows English until it is added;
  `just mac translation check` shows every text beside its translation in each
  language, marks what is missing, and says last of each language whether it is
  complete. The texts are in the order of the Swift source, so that those of one
  panel stand together. To find one, sort them by the English text with `--asc`
  or `--desc`, as in `just mac translation check fr --asc`.

`just mac run-language de` and `just mac run-language en` start the app in a
language whatever that of the system, for that start only. `just mac ui start`
starts GPeeksTest.app, the test build of the app, and takes a language and a
region for numbers and dates after the file:
`just mac ui start route.gpx fr fr_FR`.

## Units and numbers

Units are a setting, not a language: metric or imperial, by default what the
region of the system uses. Everything is kept and calculated in metres; the
units only say how a number is shown. Numbers, dates and times are written as
the system has them (`Format`), so a translation never writes a decimal comma or
a date format of its own.

## What is not translated

- The documents under `Documentation/`, the comments and the names in the code:
  English.
- The credits in About GPeeks: the statements the data sources ask for, in the
  words they give (`Credits` in `Sources/GPeeks/Services.swift`).
- What is written into the GPX file. Kinds, attributes and the comment of a
  waypoint (its `<cmt>`, "Cut-off …; Stop … min") are the same in every
  language, so that a file reads the same everywhere.
- Names from OpenStreetMap and opening hours, which are shown as they are there.
