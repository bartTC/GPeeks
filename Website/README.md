# GPeeks website

Astro builds the static site from pages in `Website/` and content shared with
the Mac app. Use a full checkout so the build can read the documentation,
screenshots, product data and downloads.

## Run the website

Use Node.js 22.23.4 or newer, npm and [just](https://just.systems). Run commands
from the repository root. The first start or build installs dependencies. After
a lockfile change, run `npm ci --prefix Website`.

```sh
just site-start    # http://localhost:4321/
just site-status   # check the server from another terminal
```

Astro watches for changes. Keep the server running for browser tests and stop it
with Ctrl+C. Local builds use example contact details when both legal notice
variables are unset.

## Source layout

| Path in `Website/` | Responsibility |
| -- | -- |
| `src/pages/` | Routes, page copy and section order |
| `src/layouts/Base.astro` | Shared page structure and Alpine startup |
| `src/components/` | Reusable Astro components |
| `src/styles/global.css` | Tailwind theme and shared styles |

Check the [local style guide](http://localhost:4321/styleguide/) before adding a
component. Its catalogue pairs the [design rules](DESIGN.md#components) with
examples in `src/styleguide/Styleguide.astro`. When
[adding a component](DESIGN.md#adding-a-component), use the filename without
`.astro` for both the heading and the slot name.

### Documentation

Astro reads [Documentation](../Documentation/) and
[CONTRIBUTING.md](../CONTRIBUTING.md) directly. Add each new article to the
[documentation index](../README.md#documentation) in the root README. The build
checks the links and uses the same groups and order on the site. The first
heading supplies the article title. A summary after the link in the index
overrides the opening sentence.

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
just site-build     # write Website/dist/ without starting a server
just site-preview   # rebuild and serve the static output
```

The download page fetches public GitHub releases at build time. If the request
fails, the page links to GitHub. Cloudflare serves `Website/dist/` with the
[cache headers](public/_headers). Production builds require `IMPRINT_ADDRESS`
and `IMPRINT_EMAIL`. Cloudflare branch previews link to the published legal
notice.

After an app icon change, run `just site-icons` on macOS with Icon Composer
installed. Companion shares the generated Apple touch icon. After editing the
downloadable skill, run `just skill-zip` before building.

## Tests

Run the release tests with Node.js. The Python metadata check reads the latest
build and needs no server.

```sh
node --test Website/tests/releases.test.mjs
just site-build
python3 Website/tests/metadata.py
```

For browser checks, leave `just site-start` running on port 4321. Run the
relevant [Playwright scripts](tests/) with uv from a second terminal. The
accessibility check also reads the built pages in `Website/dist/`.

```sh
uv run --with playwright playwright install webkit  # once per Playwright version
uv run Website/tests/docs_links.py
uv run Website/tests/styleguide.py
uv run Website/tests/accessibility.py
```

See [Design checks](DESIGN.md#checks) for responsive layouts, keyboard access
and screenshots.
