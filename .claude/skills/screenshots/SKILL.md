---
name: screenshots
description: Takes the pictures of GPeeks for the website and the README - retakes the ones there are, adds a new scene, or brings in a new route for a new kind of picture - with `just screenshots`, `Screenshots/scenes.txt` and GPeeksTest.app, and says how the work is shared with the user, who arranges the app by hand. Use when asked for screenshots or pictures of the app ("Screenshots", "Bilder", "neue Szene", "take the pictures again"), or to add a GPX file to the routes the pictures are taken of.
---

# Pictures of GPeeks

The pictures are not taken by hand. `Screenshots/scenes.txt` describes each one as a scene: a
route, the size of the window, and the commands that bring the app to what the picture shows.
`just screenshots` starts GPeeksTest.app anew for each scene and each language, tells it those
commands and takes the picture from the screen, into `Screenshots/<language>/<scene>.png`. So
a picture can be taken again at any time, and in every language, after the app has changed.

The work is shared. The user decides what a picture shows and arranges it with the mouse; you
prepare the route, open the app, write down what they arranged and take the pictures. Read the
comment at the top of `Screenshots/scenes.txt` and the docstring of `Tools/screenshots` before
the first step: they are the reference, and this skill does not repeat them.

## Which of the three is asked for

1. **The pictures there are, again** (the app looks different now): `just screenshots`, or
   `just screenshots overview stages` for some of them. Nothing else changes. Go to "Taking
   the pictures".
2. **A new scene of a route that is there**: go to "Arranging a scene with the user".
3. **A new kind of picture**, of a topic no route in `Screenshots` shows well (supply in
   Iceland, a mountain stage, a gravel route): first "A new route", then the scene.

If it is not clear which, ask one question: what the picture is to show, and of which route.

## A new route

The routes are in the repository and will be published with it, so a file of the user's own is
not copied as it is. Look at it first: everything that is not a `<wpt>` or a `<trkpt>`, one
track point, and the waypoints.

Take out or reset what says something about a person or a ride, and nothing else:

- **Times of the track points** (`<time>`): they say when someone rode or planned. Remove.
- **Rider and bike** in `gpeeks:settings`: to the values GPeeks starts with, as in
  `Screenshots/MSR 2027.gpx` (`power="150" mass="90" bike="road"`).
- **Names of people, e-mail addresses, links to an account** in `<metadata>` and `<author>`.
  The name of the program that wrote the file stays.
- A start or an end at someone's front door: say so and ask, do not cut the track yourself.

Then what makes the picture good, which is not anonymising, and which the user decides. Say
what you see and ask:

- **The start time**: a date in the season the event is ridden in, and in the future. Opening
  hours and daylight depend on it (a place open from April to September is shut in December).
- **The language of texts kept in the file**: notes and names of waypoints are in the file and
  show the same in every language. English is the choice for both pictures.

Write the file to `Screenshots/<name>.gpx` under the name the picture should show in the title
bar. Check it with `xmllint --noout` and with
`GPeeks.app/Contents/MacOS/GPeeks --stats <file>`: the distance, the climbing and the number
of waypoints must be those of the original. Add a scene to `scenes.txt` that so far has only
its name and `file <name>.gpx`, and commit.

Tell the user exactly what was changed, with the numbers (how many times removed, which
values before and after), and what was left as it is.

## Arranging a scene with the user

1. Open the route in the test app and bring it to the front, so that the user can work in it:

   ```sh
   just test-app
   just ui start "'Screenshots/Iceland Ring Road.gpx'"
   just ui window size 1440 900
   just ui activate
   ```

   A file name with a space needs both pairs of quotes: the recipe hands its words on unquoted.
   Check with `just ui state` that the file is open (`file`, `track`, `waypoints`); a start
   with a path that was not found still answers and leaves an empty window.
2. Tell the user it is open, in what state (size of the window, what is switched on), and what
   you will do when they say they are done. Then wait. Do not arrange the picture yourself and
   do not take one yet.
3. The user arranges it: the part of the map, panels, what is shown, the size of the window.
   They say when it is as they want it, often with something to add ("like this, but with the
   supply panel open").
4. Read what they arranged, before anything else touches the app:

   ```sh
   just ui scene     # the lines for scenes.txt
   just ui state     # what the model and the map hold
   ```

5. Write the lines into the scene, below its `file` line. Compare them with what the user said
   and with `state`: `scene` writes down settings, the size of the window and the place of the
   map. What is open only for the moment is not always in it. A popover or panel the user
   wants open gets its own line (`supply panel on`) before the `wait`; so does something set
   off as under the mouse (`hover stage 2`, `hover waypoint 3 list`). `just ui help`, with the
   app running, lists what the app can be told.
6. `just ui stop`. Never leave the test app open.

A picture that needs something the app cannot be told yet (a panel with no command, a state
`scene` does not print) gets a new command in `TestHooks.swift`, and where it belongs to what
a scene is, a line from `scene`. That is a change to the app: build, test and commit it by the
rules of `CLAUDE.md`, before the scene that uses it.

## Taking the pictures

```sh
just screenshots supply      # or without a name: all of them
```

- This is the one thing here that takes the screen and the keyboard: GPeeksTest.app comes to
  the front for each picture, and the app that had the keyboard gets it back at the end.
  Nothing may lie over its window meanwhile. So take pictures only when they were asked for,
  and when the user has just said the scene is ready, not while they may be typing elsewhere.
- It builds the test app, stops one that is running, and starts a fresh one for each picture,
  with settings of its own. What the user arranged by hand is gone then: read `scene` first.
- A scene that loads something (surface, supply) is waited for; map data that is not on the
  disk is not downloaded by itself, and the picture then shows no suggestions.

Then look at the pictures yourself (`Read` the PNG), at least one language, and compare with
what was asked for: the right route and part of the map, the panel open, numbers that make
sense, no labels lying on each other, nothing cut off, the map drawn and not grey. Say which
picture you looked at and which you did not.

## Committing

The route, `scenes.txt` and the pictures are outside `Website`, so each step is committed
right away, as `CLAUDE.md` says: the new route with its bare scene, a change to the route, the
finished scene with its pictures. The check for large files leaves the pictures out. Putting
a picture into a page of the website is work on the website and waits for the user.

## What to tell the user

After each step, short and in their language:

- what was done, and what was only looked at or not checked;
- what the picture shows, in a sentence, and anything in it they may not like (labels on each
  other, a text in the wrong language, a place shown as closed);
- what is committed and whether the tree is clean;
- what you are waiting for, if anything.

A choice that is theirs (the date, the language of the notes, another part of the map) is
named with what it would change, not made silently.
