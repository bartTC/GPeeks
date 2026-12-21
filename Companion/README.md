# GPeeks Companion

A standalone, portrait-first web app for opening a GPX file on a phone. The
first version shows the filename and point counts. The
[design previews](CONCEPT/CONCEPT.md) stay separate from the app. No package
installation is needed.

## Run locally

From the repository root, run `just companion`. Open the printed localhost
address on the Mac. On the same network, scan the QR code with an iPhone to try
the layout and file picker. Location and offline installation require a trusted
HTTPS origin on the phone. The local HTTP address on the LAN is for previewing
the interface.

- `just companion-build` builds the static site in `.build/companion/`. Run it
  again after editing `Companion/src/`.
- `just companion-test` checks the package, cache version, icons and preview
  server.
- `just companion-demo dashboard` and `just companion-demo timeline` serve the
  original design previews.

## Local data

Open GPX reads the selected file on the device. It checks for at least two
points with valid coordinates in one track segment or route. An invalid file
leaves the previous summary visible. The app keeps no file history or persistent
GPX copy. Keep the original downloaded in Files to reopen it offline.

The start screen checks location permission without asking for coordinates. Only
the button inside Location access requests a single fix. Coordinates are
discarded. File selection works without location permission.

## Offline and updates

Publish the contents of `.build/companion/` together over HTTPS at a dedicated
origin or under a directory ending in a slash. Serve `sw.js` as JavaScript and
allow revalidation. Avoid rewriting or transforming the built files. Their
contents determine the cache version and integrity values.

The worker installs the full app in a versioned cache. A failed download or
mismatched asset leaves the working version active. A successful update waits
for the previous version’s pages to close. Installation never forces a reload.
The operating system or the rider can clear the cache.

For an iPhone check, open the HTTPS URL in Safari and add it to the Home Screen.
Launch it once online, allow the cache to finish, then quit and reopen in
Airplane Mode. Try a downloaded file, a malformed file and the same valid file
again. Check both colour schemes and rotate back to portrait.
