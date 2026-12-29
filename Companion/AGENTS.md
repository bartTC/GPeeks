# GPeeks Companion

Follow the [repository instructions](../AGENTS.md) as well. Paths below are
relative to `Companion/` unless stated otherwise. Run commands from the
repository root.

## Commands

```sh
just companion                # show all commands and arguments
just companion run [ngrok]    # local preview with an optional HTTPS tunnel
just companion sim [ngrok]    # simulated GPS
just companion fonts [ngrok]  # adjust font sizes in the simulator
just companion build [sim]    # build dist/ or the isolated simulator in dist-demo/
just companion deploy         # have Cloudflare build and publish main as it is on GitHub
just companion format         # format with oxfmt using the repository settings
just companion test           # static checks and all tests
just companion screenshots    # pictures of every screen, on one page
```

See [Run Companion](README.md#run-companion) for setup. Keep tunnel URLs
private. Anyone with the URL can load the build and its browser Maps token.

## Architecture

Companion is a portrait-first Svelte 5 app built with Vite. Use strict
TypeScript. See [Source layout](README.md#source-layout) and
[Comments in code](README.md#comments-in-code).

- Put screens and controls in `src/components/`. Keep the active ride, location,
  settings and displayed values in `src/state/`. Keep full GPX geometry out of
  reactive proxies.
- Put parsing, calculations, GPS matching, storage and map rendering in
  `src/lib/`. Share this logic between the real and simulated runtimes. Keep
  simulated time, positions and controls in `src/simulator/`.
- Preserve the [saved ride](README.md#one-saved-ride) after a cancelled or
  invalid import. Report offline availability only after the GPX transaction
  commits and the worker confirms the assets are cached. Follow
  [Offline and updates](README.md#offline-and-updates) for worker changes.
- Document modules, exports and components. Name the matching Swift file when a
  rule must agree with the Mac app.

## Interface

Follow [DESIGN.md](DESIGN.md) and the [CSS conventions](README.md#styles). Reuse
controls. Keep component styles scoped and shared rules and colour tokens in
`src/app.css`. Check light and dark appearances and reduced motion.

Keep text legible outdoors. Give single icons a 44 × 44 CSS pixel target and
text buttons and links at least 44 pixels of height. Leave space to scroll. Show
status messages when they help the rider act or judge a value.

## Tests

Use [Vitest and WebKit](README.md#tests). Run `just companion test setup` once
to install WebKit. Choose the suite that covers the change.

- `just companion test fast` covers static checks, builds, unit tests and the
  preview server. Test pure calculations in `tests/unit/`.
- `just companion test browser` runs the built app in WebKit. Add interactions
  and offline checks to `tests/app/`. Use `just companion test watch` while
  iterating.
- For GPX changes, follow the
  [shared fixture rules](../AGENTS.md#shared-gpx-fixtures) and
  [parity checks](README.md#gpx-parity).
- For interface changes, use the [design checks](DESIGN.md#checks), including
  narrow screens, taps, scrolling and Home Screen safe areas.

Keep the [ride progress tables](../Documentation/companion-progress.md) and
[regression tests](tests/app/progress.test.ts) in sync. Each row headed by
“Situation” needs one test named after its first cell under the matching section
heading. Check current behaviour independently of the proposed outcomes. Run
`just companion test browser progress.test.ts` to check both the names and the
behaviour.

### Testing the Companion interface

These rules cover the rider interface on the phone and in the simulator,
including the embedded website demo.

The purple playback panel in the standalone simulator is an internal tool for
Companion developers. Assume an iPhone or a desktop browser with room for the
panel. Test its behaviour at a typical size. Limited space on smaller displays
is acceptable. Skip separate small-screen layout checks and workarounds for this
panel. Keep testing the rider interface at narrow widths.

- In WebKit, check that riders can see the correct labels, values, warnings and
  instructions in each relevant state. Pair `toHaveText` or `toContainText` with
  `toBeVisible` for on-screen messages. Check accessible names and screen reader
  announcements separately.
- Trigger the action or event that changes the state. Check that the previous
  message disappears or is replaced and that the related controls are available
  or disabled as expected. For example, deny location access and check for
  “Location blocked”. Grant access and check that “Location allowed” replaces
  it.
- Test shared Companion controls once in a representative example. Add cases
  where the same component receives different data or responds to different
  events that change what the rider sees or can do.
