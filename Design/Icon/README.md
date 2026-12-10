# App icon

- `../AppIcon.icon` is the icon itself, an Icon Composer document.
  `Tools/build.sh` compiles it into the app. Open it in Icon Composer to change
  the layers, their order, scale and glass.
- The SVG files here are the drawings the layers were made from:
  - `GPeeks-Icon-Wegpunkt.svg`: the feed station waypoint on the track, the
    lower part of the track in the colours of a climb.
  - `GPeeks-Icon-Hoehenlinien.svg`: contour lines on a transparent ground.
  - `GPeeks-Icon-Gruen.svg`: the green ground with its radial glow.

Icon Composer keeps copies of the drawings inside `AppIcon.icon/Assets`. After
changing a drawing here, put it into the layer again in Icon Composer (or
replace the file of the same layer in `Assets`), then build.
