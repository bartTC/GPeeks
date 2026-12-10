# Translating

How the texts of GPeeks are translated, and how a language is added. GPeeks is
in English and German.

To change existing wording, edit the English source text and its matching German
line in `Resources/de.lproj/Localizable.strings`; keep placeholders in the same
order. A missing translation silently falls back to English. Use the
[Glossary](glossary.md) for consistent terms and `just run-language de` to check
the result. To add a language, follow the checklist below.

## Adding a language

1. Copy `Resources/de.lproj` to a folder of the new language, such as
   `fr.lproj`, and translate the right side of every line in both files.
2. Add the language to `CFBundleLocalizations` in `Info.plist`.
3. `WaypointMapping.swift` has the words by which the kind of a waypoint from
   another program is guessed, in English and German. Add those of the new
   language, where files in it are to be read.
4. Build and look: `just run-language fr`. German is longer than English, and a
   language may be longer still; column titles and buttons are where it shows.

`Tools/build.sh` copies everything in `Resources` into the app, so a new folder
needs no other change.

## Words

One thing has one word, in each language. [Glossary](glossary.md) lists them.

## How it works

**English is in the source**, as the text itself: there are no keys to look up.
The translation of a text is found by the English text.

- A text in a SwiftUI view (`Text("Stages")`, `Button("Save")`,
  `Toggle("Ends a stage", …)`) is translated by itself.
- Any other string goes through `L("…")` (`Format.swift`): a text put together
  with `String(format:)`, the title of an alert, the title of a kind. A string
  that is not wrapped is shown in English in every language.
- `Text(verbatim:)` is for what must not be translated.

**German** is in `Resources/de.lproj/Localizable.strings`, one line for each
text:

```text
"Ends a stage" = "Etappenziel";
"%d open on arrival, %d closed, %d unknown" = "%d bei Ankunft geöffnet, %d geschlossen, %d unbekannt";
```

- The left side is the English text exactly as it is in the source, with its
  `%@` and `%d`. The right side has the same placeholders in the same order.
- A text without a line is shown in English. Nothing warns of it: **a new text
  needs its German line.**
- `Resources/en.lproj/Localizable.strings` has only the few texts whose key is
  not the text itself (`"gain.unit"`, which is "m" in English and "Hm" in
  German).
- `Resources/de.lproj/InfoPlist.strings` translates what the system shows of the
  app.

`just run-language de` and `just run-language en` start the app in a language
whatever that of the system. The hooks check the files with `plutil -lint`: a
missing semicolon breaks the whole file.

## Units and numbers

Units are a setting, not a language: metric or imperial, at first what the
region of the system uses. Everything is kept and calculated in metres; the
units only say how a number is shown. Numbers, dates and times are written as
the system has them (`Format`).

## What is not translated

- The documents under `Documentation/`, the comments and the names in the code:
  English.
- The credits in About GPeeks: in the words the sources give.
- What is written into the GPX file. Kinds, attributes and the comment of a
  waypoint ("Cut-off …; Stop … min") are the same in every language, so that a
  file reads the same everywhere.
- Names from OpenStreetMap and opening hours, which are shown as they are there.
