# GPeeks

## Git

Commit every change right away, as soon as it is built and the app is relaunched: one commit
per change the user asked for. Do not collect changes or wait to be asked.

If a change turns out wrong or the user does not want it, either amend the commit (a
correction to what was just committed) or revert it (the change is to go). Do not leave
uncommitted work in the tree.

## Map: never redraw what has not changed

Whenever something on the map changes (annotations, labels, flags, overlays, the track's
lines), take off only what has gone and put on only what is new. Do not write
`removeAnnotations(all)` followed by `addAnnotations(all)`, nor the same for overlays:
everything on the map flickers once, and the user sees it at every click. This mistake has
been made and reported many times.

- Keep the existing objects by an id, compare each with its new value, and reuse the ones
  that are equal (see the supply flags in `TrackMapView.updateNSView`).
- Where only the look of one changes, draw that view's image again; do not replace the annotation.
- Check this before building any change that touches `updateNSView` or adds a new kind of
  thing to the map, and for every setting that changes what the map shows.
