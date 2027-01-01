# Shared artwork

Edit the originals here. Relative links in [Website](../Website/README.md) and
[Companion](../Companion/README.md) select the files each build needs. Both
builds ship ordinary files and work independently.

## Artwork

The three SVG drawings in `Artwork/` are the source layers of the
[Mac app icon](Mac/AppIcon.icon).

- `green.svg` is the green background and its radial glow.
- `contours.svg` draws contour lines on a transparent ground. Companion also
  uses it behind the dashboard and map. The website
  [generates its own contours](../Website/src/contours.ts) for dark bands and
  social cards.
- `waypoint.svg` shows the feed station and a track in the colours of a climb.

## Icons

Keep the web exports in `Icons/`. Only the Apple touch icon has an automated
export in the repository.

- `favicon.svg` is the simplified browser icon for both products. Render it at
  16, 32 and 48 px and package all three sizes in `favicon.ico`.
- `apple-touch-icon.png` is the square, opaque 180 px icon for both products.
  Run `just repo icons` from the repository root on macOS with Icon Composer
  installed. The recipe exports the iOS icon at 216 px and crops the centre.
- `app-icon.png` is the 256 px app icon with transparent corners for the website
  header, download page, metadata and social cards.
- `icon-192.png` and `icon-512.png` are the 192 and 512 px PNG exports for the
  [Companion manifest](../Companion/public/manifest.webmanifest).

After replacing the exports, run `just website test` and `just companion test`.
The build watch paths are listed in the
[website README](../Website/README.md#build-watch-paths) and
[Companion README](../Companion/README.md#build-watch-paths).

## Waypoint icons

Edit the SVGs in [Icons/Waypoints](Icons/Waypoints/) to change the waypoint
symbols in both apps. Name each file after its GPX kind, such as `water.svg`.
Use a single path on a 24 × 24 grid with `currentColor` and the even-odd fill
rule. Both maps use the six-digit sRGB values in
[colours.json](Icons/Waypoints/colours.json) for the symbol and waypoint outline
on an opaque dark grey background.

Use [adjustments.json](Icons/Waypoints/adjustments.json) to fine-tune a drawing
in the Mac sidebar and both maps. `size` adds to the width and height before
centring. Positive `x` moves the drawing right and positive `y` moves it down.
Values are in Mac points or CSS pixels. Omitted kinds use the full size with no
offset.

The Mac build copies these files into GPeeks and its Quick Look extension.
Companion bundles the paths through the link in `src/lib/waypoint-icons` so the
map and timeline can show them offline.

## Mac

- `Mac/AppIcon.icon` is the Icon Composer document that `just mac build`
  compiles into the app. It keeps copies of the drawings in its own `Assets/`
  folder. After editing an original in `Artwork/`, replace its copy in Icon
  Composer. Use the document to adjust layer order, scale and glass.
- `Mac/dmg/background.tiff` and `Mac/dmg/DS_Store` supply the background and
  Finder window layout for the disk image. Run `just release dmg window` on a
  Mac with a display to recreate them after a layout change.

The web builds watch `Artwork/` and `Icons/`. Editing the Icon Composer document
alone leaves the web exports unchanged.
