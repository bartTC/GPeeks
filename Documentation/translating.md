# Translating

How the texts of GPeeks are translated, and how a language is added. GPeeks is
written in English; German is the one translation so far.

To change existing wording, edit the English source text and its line in every
translation (`Resources/<language>.lproj/Localizable.strings`); keep
placeholders in the same order. A missing translation silently falls back to
English. `just mac run-language <language>` shows the result. To add a language,
follow the checklist below.

## Adding a language

Nothing is compiled: the `.strings` files are copied into the app as they are,
and the system reads them when the app starts. A language is a folder named by
its code (`fr`, `it`, `es`, `pt-BR`) with two files in it. The code is the
language in small letters, then the script and the region if any, joined by
hyphens: `de-AT`, `zh-Hans`, `sr-Latn-RS`. The system does not read a folder
named otherwise (`de_AT`, `de-at`) and shows another language without a word, so
`just mac translation new` refuses such a name and `just mac translation check`
reports a folder that has one.

1. Write the folder, with every text of the source in both files, each still in
   English:

   ```sh
   just mac translation new fr
   ```

2. Translate the right side of every line in both files, by the rules below.
   Leave the left side as it is.

3. Add the language to `CFBundleLocalizations` in `Info.plist`:

   ```xml
   <array><string>en</string><string>de</string><string>fr</string></array>
   ```

4. `WaypointMapping.swift` has the words by which the kind of a waypoint from
   another program is guessed, in English and in each translated language. Add
   those of the new language, where files in it are to be read.

5. Check the files, build and look:

   ```sh
   just mac translation check fr   # lines missing or left over, placeholders that differ
   just mac run-language fr        # builds and opens GPeeks in French
   ```

   A translation is often longer than the English; column titles and buttons are
   where it shows.

`Tools/build.sh` copies everything in `Resources` into the app, so a new folder
needs no other change.

## Words

One thing has one word, in each language: the same English word is translated
the same way everywhere. Which word a language uses for a thing is in its
`Localizable.strings`; what the English word means is in the
[Glossary](glossary.md).

Texts are short and plain: labels, column titles, a sentence in a tooltip at
most. They are the same for every sport, not those of a bike: the names of the
time in motion (riding, walking, running time) are the only texts that depend on
it.

## Rules for the strings file

Each line has a key and a translation and ends with a semicolon. A new
translation starts with the English text on both sides. Replace only the text on
the right.

```text
"Ends a stage" = "Ends a stage";
"%d open on arrival, %d closed, %d unknown" = "%d open on arrival, %d closed, %d unknown";
```

- **The key is the English text exactly as it is in the source**, with every
  space, full stop and placeholder. "…" is one character, not three dots, and
  quotation marks are the curly ones (“ ”) where the source has them. A key that
  differs by a single character finds nothing, and the text is shown in English.
- **When the English text changes**, its line keeps the old key and is not found
  any more. Nothing warns of it in the app: `just mac translation check` lists
  such lines as left over, and the new text as not translated.
- **The file is UTF-8.** Write letters as they are (é, ß, ł); only a quotation
  mark inside a text (`\"`) and a line break (`\n`) need a backslash. Comments
  are `/* … */`.
- **Every line ends with a semicolon.** One that is missing breaks the whole
  file: the app then shows everything in English. `plutil -lint` finds it; the
  hooks run it at each commit, and `just mac translation check` reads the files
  as the system does.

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
  `Resources/en.lproj/Localizable.strings`, the only line there, with a comment
  above it that `just mac translation check` shows in grey beside the English
  text, as it shows the comment of a text in the source.
- `Resources/<language>.lproj/InfoPlist.strings` translates what the system
  shows of the app: the kind of document in Finder ("GPX file") and the question
  before GPeeks may make a note in Notes. Its key,
  `NSAppleEventsUsageDescription`, is a name from `Info.plist`, not an English
  text.

## How it works

**English is in the source**, as the text itself: there are no keys to look up.
The translation of a text is found by the English text. The source is also the
list of texts: `just mac translation check` and `just mac translation new` build
GPeeks with `-emit-localized-strings`, which has the compiler list every literal
that is a text to translate. No translation is the measure of another.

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
  Desktop), a unit, a space. A literal in `Text("…")` would be a text of every
  translation, to be translated as itself.
- A new text in the source needs its line in every translation in the same
  change. A translation that lacks it shows English until it is added;
  `just mac translation check` shows every text beside its translation in each
  language, marks what is missing, and says last of each language whether it is
  complete. The texts are in the order of the source, so that those of one panel
  stand together; `--asc` or `--desc` sorts them by the English text, to find
  one.

`just mac run-language de` and `just mac run-language en` start the app in a
language whatever that of the system, for that start only. GPeeksTest.app takes
the language as well, and a region for numbers and dates:
`just mac ui start route.gpx fr fr_FR`.

## Units and numbers

Units are a setting, not a language: metric or imperial, at first what the
region of the system uses. Everything is kept and calculated in metres; the
units only say how a number is shown. Numbers, dates and times are written as
the system has them (`Format`), so a translation never writes a decimal comma or
a date format of its own.

## What is not translated

- The documents under `Documentation/`, the comments and the names in the code:
  English.
- The credits in About GPeeks: in the words the sources give.
- What is written into the GPX file. Kinds, attributes and the comment of a
  waypoint ("Cut-off …; Stop … min") are the same in every language, so that a
  file reads the same everywhere.
- Names from OpenStreetMap and opening hours, which are shown as they are there.
