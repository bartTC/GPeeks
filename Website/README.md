# GPeeks website

Astro builds the static site from pages in `Website/` and content shared with
the Mac app. Use a full checkout so the build can read the documentation,
screenshots, product data and downloads.

## Run the website

Use Node.js 22.23.4 or newer, npm, [just](https://just.systems) 1.60 or later
and [just-more](https://pypi.org/project/just-more/). See the
[setup instructions](../CONTRIBUTING.md#setting-up). Run commands from the
repository root. The first start or build installs dependencies. After a
lockfile change, run `npm ci --prefix Website`.

```sh
just website start    # http://localhost:4321/
just website status   # check the server from another terminal
```

Astro watches for changes. Keep the server running for live tests and watch
mode. Stop it with Ctrl+C. Local builds use example contact details when both
legal notice variables are unset.

### Apple Maps

For the Companion demo and replay, copy [`.env.example`](.env.example) to
`Website/.env.local` and set `GPEEKS_MAPKIT_TOKEN` to a public MapKit JS token
for localhost. Reload the page after changing the local token. Set the same
variable for the website domain in the build environment. The website reads its
own token independently of Companion. The token makes Apple Maps available in
the simulator settings and as a separate switch on the replay map. Both are off
by default.

The token is visible in the generated HTML. Restrict it to the intended domains
and never supply a signing key. Without a token or when Apple Maps is
unavailable, both pages draw the tracks locally.

## Source layout

**Path in `Website/`**

: **Responsibility**

`src/pages/`

: Routes, page copy and section order

`src/layouts/Base.astro`

: Shared page structure and Alpine startup

`src/components/`

: Reusable Astro components

`src/styles/global.css`

: Tailwind theme and shared styles

Run `just website format` for Astro, TypeScript, JavaScript, CSS and JSON. Run
`just repo format-docs` for Markdown. Both use the shared Oxfmt configuration.

Check the [local style guide](http://localhost:4321/styleguide/) before adding a
component. Its catalogue pairs the [design rules](DESIGN.md#components) with
examples in `src/styleguide/Styleguide.astro`. When
[adding a component](DESIGN.md#adding-a-component), use the filename without
`.astro` for both the heading and the slot name.

### Stable links for installed apps

Cloudflare reads [`public/_redirects`](public/_redirects) from the static build.
Keep the paths below stable across releases. Use temporary redirects (302) so
that a browser can pick up a new destination when a page moves. Publish and
check each new path before releasing a Mac app that uses it. The local
development and test servers also apply the internal `/go/` redirects from this
file.

**Path**

: **Destination**

`/go/docs`

: The documentation index.

`/go/privacy`

: The privacy policy in the legal notice.

`/go/skill`

: The page or section with the skill ZIP and installation instructions.

`/go/download`

: The Mac download page with the current version and release notes.

`/go/latest.dmg`

: The latest published Mac disk image.

`/go/updates`

: The latest published Mac version and its requirements as JSON.

`/go/changelog`

: Up to five Mac release summaries in a standalone HTML document.

### Mac update checks

The download page and both update files share the published releases from
`src/published.ts`. Keep the feed independent of the current branch's
`Info.plist`. The release tool places the minimum macOS version and GPX support
levels in a hidden comment in each GitHub release. Version 1.0 predates that
comment. A missing release or invalid metadata for a later version produces JSON
`null`, which the app treats as a failed check.

Keep the JSON fields compatible with shipped readers. The app compares versions
and file requirements locally. The HTML has no scripts or linked resources. The
download action belongs to the Mac app. Publish and verify the two redirects
before distributing the first Mac release with update checks.

### Companion demo

The website builds the Companion simulator before `npm run dev` and
`npm run build`. The first run installs Companion’s locked dependencies if
needed. After changing Companion’s lockfile, run `npm ci --prefix Companion`. To
refresh the simulator while Astro is running, run
`npm run demo --prefix Website`.

The website build uses `src/assets/msr.gpx`, a copy of the MSR 2027 route from
the home page with example waypoint notes. The embedding page supplies the
website’s Maps token to the simulator. The generated files in
`public/ride-demo/` stay out of Git.

### Documentation

Astro reads [Documentation](../Documentation/) and
[CONTRIBUTING.md](../CONTRIBUTING.md) directly. Add each new article to the
[documentation index](../README.md#documentation) in the root README. Use `###`
for a category and `####` for an optional group within it. Put article links in
a bulleted list under either heading. The overview and the sidebar follow the
order of the headings and links. Only pages in `/docs/` appear in the sidebar.

The build checks the links. The first heading supplies the article title. The
optional `summary` in the Markdown frontmatter appears below it. Set `verified`
to the last verification date in `YYYY-MM-DD` format to show it below the
summary. For the meta description, a summary after the link in the index
overrides the opening sentence. List an interactive tool by its full address, as
Time breakdown is. The three changelog links point into
[CHANGELOG.md](../CHANGELOG.md). Their descriptions for search engines are in
[src/docs.ts](src/docs.ts).

The [device compatibility tests](../Documentation/device-tests.md) link to the
generated files in [Fixtures/devices](../Fixtures/devices/). The website serves
that directory through `public/device-tests` and turns the relative GPX and FIT
links into downloads. Keep filenames stable because a device can use the
filename as the course name. Edit the GPX plan in `Fixtures/devices` and run
`just gpx generate` to rebuild the FIT course from that file. Record GPX import
results in `Tests/GPXFixtures.json` and check FIT course fields in
`tests/build/device-tests.test.ts`. Use synthetic coordinates and record the
service, device, firmware and date with each result.

The [report prompt](../Fixtures/devices/compatibility-prompt.txt) opens as plain
text. Keep its reference values in sync with both downloads. The guide links
directly to the GitHub issue editor.

### Product and website metadata

[Product.json](../Product.json) supplies the product name, home page
description, URLs, category and whether the app is free. In
[Info.plist](../Info.plist), keep `CFBundleDisplayName` in sync with the product
name. The site reads the minimum macOS version from `LSMinimumSystemVersion`.

Edit page titles, navigation labels and descriptions in
[src/data/metadata.json](src/data/metadata.json).
[src/metadata.ts](src/metadata.ts) combines these values for search results,
social previews and structured data.

## Build for distribution

```sh
just website build     # write Website/dist/ without starting a server
just website preview   # rebuild and serve the static output
just website deploy    # have Cloudflare build and publish main as it is on GitHub
```

The download page fetches public GitHub releases at build time. If the request
fails, the page links to GitHub. Serve `Website/dist/` with the
[cache headers](public/_headers). Production builds require `IMPRINT_ADDRESS`
and `IMPRINT_EMAIL`. Branch previews link to the published legal notice.

The site links to the [shared icons](../Shared/README.md) from `public/` and
`src/assets/`. After an app icon change, run `just repo icons` on macOS with
Icon Composer installed to refresh the Apple touch icon. After editing the
downloadable skill, run `just skill zip` before building.

### Build watch paths

Use these paths to trigger a build when a file changes. Each path starts at the
repository root. A trailing `/*` includes all subdirectories. No exclusions are
needed. Changes confined to `Shared/Mac/` skip this build.

```text
Website/*
Companion/src/*
Companion/public/*
Companion/tools/*
Companion/package.json
Companion/package-lock.json
Companion/vite.config.js
Shared/Artwork/*
Shared/Icons/*
Documentation/*
CHANGELOG.md
CONTRIBUTING.md
README.md
Product.json
Info.plist
Resources/*
Screenshots/*
Contrib/Skills/gpeeks.zip
Contrib/Skills/gpeeks/manifest.json
```

The site reads the minimum macOS version from `Info.plist` and lists the
languages from the `.lproj` directories in `Resources/` in its structured data.
The root README supplies the documentation index. A Companion release updates
the website through `CHANGELOG.md`. A Mac release also triggers the website
build through the release workflow's deploy hook.

## Tests

[The website workflow](../.github/workflows/test-website.yml) runs three Vitest
projects. [Unit tests](tests/unit/) exercise calculations, changelogs and
release data. [Build tests](tests/build/) check the generated pages, sitemap and
images. [Browser tests](tests/browser/) use Playwright to drive WebKit,
including accessibility checks with axe. Run the same checks from the repository
root.

```sh
just website test setup        # install WebKit once per Playwright version
just website test              # type-check tests, build and run all three projects
just website test unit         # unit tests without a build
just website test fast         # type-check tests, build and run unit and build tests
just website test browser      # build and run WebKit tests
just website test browser lightbox  # filter by test filename
```

The [test server](tests/support/server.ts) serves one build of `Website/dist/`
on a temporary loopback port. Each test opens a fresh browser context. Changes
to the shared GPX fixtures also trigger the website workflow.

### Live tests

With `just website start` already running, use
`just website test live styleguide` for a single check or
`just website test watch picture-steps` to rerun tests on changes. Both commands
accept Vitest filters. Without a filter they run the unit and browser projects.
Set `SITE_URL` if the server uses a different address. The accessibility suite
takes its list of pages from `Website/dist/`, so it needs a current
`just website build` even in live mode.

`just website time-analysis` runs the model tests and the interactive time
breakdown against the running site.

See [Design checks](DESIGN.md#checks) for responsive layouts, keyboard access
and screenshots.
