# GPeeks website

Follow the [repository instructions](../AGENTS.md) as well. Run commands from
the repository root.

## Website copy

Follow [Content and language](DESIGN.md#content-and-language) for all website
copy, including headings, introductions, captions and page descriptions. State
what the app does, what it shows and where its limits are. Use facts from the
app or the example on the page.

Do not open with a story, ask rhetorical questions, address the reader
personally or use promotional language. Keep direct instructions for controls
and setup. Preserve verbatim transcripts.

## Privacy

Follow the [privacy policy](src/pages/legal-notice.astro). Avoid setting
cookies, storing data in visitors' browsers, counting or tracking visitors, or
loading resources from other servers in the browser. Check new and updated
dependencies for these behaviours. If a change could conflict with the policy,
warn the user before proceeding and suggest a compliant alternative.

## Development server

The user starts the website with `just website start` in their own terminal. Do
not start, stop or restart it, or start an Astro server in the background
(`astro dev --background`, `astro preview`). Check whether it is running with
`just website status`. Ask the user for logs from their terminal if needed. To
view a page, use the running server. If it is stopped, ask the user to start it.

Use `just website logs` for logs from a background instance. Leave
`just website start`, `just website stop` and `just website preview` to the
user.

## Building and testing

- Use `just website format` for website code and `just repo format docs` for
  Markdown. Run `just website test` to check a static build independently of the
  development server.
- Run `just website build` before committing website changes. It builds
  `Website/dist/` without starting a server.
- Run `just repo icons` to export the iOS home screen icon after the app icon
  changes.
- Use [Vitest and WebKit](README.md#tests). Put calculations in `tests/unit/`,
  checks of generated files in `tests/build/` and interactions in
  `tests/browser/`. Use `just website test setup` to install WebKit.
- Check the relevant tests in `Website/tests/`. For a new component, follow
  [Adding a component](DESIGN.md#adding-a-component) and check the catalogue and
  interactions with the user's running server.

### Testing website pages and components

- Review static website copy on the rendered page. Do not write automated tests
  just to repeat static headings, paragraphs, captions, link labels or their
  absence. Avoid locking in paragraph counts, emphasis or line breaks.
- Test shared website components once in a representative example. Add
  page-specific checks for distinct interactions, integration or layout risks.
  Prefer roles, link destinations and stable identifiers over sentences or long
  alt text.
- Check text when it conveys a result or a state change, such as a calculated
  arrival, a disabled control’s explanation or a screen reader announcement.
  Exercise the transition that makes the text appear. Keep checks for accessible
  names, working links, downloads and generated metadata focused on the
  behaviour they protect.
- In the embedded ride demo, test how the page controls the simulator and shows
  its state. For example, check that Reset restores the start time and Play
  hint. Review the introductory paragraphs by eye.

## Pages and components

Keep the website's Node dependencies and `package.json` in `Website/`.
`Website/src/content.config.ts` reads articles directly from `Documentation/`.
The first heading supplies the title. Follow the
[writing guidelines](../Documentation/AGENTS.md#writing-documentation) for
article changes.

Use [DESIGN.md](DESIGN.md) for pages, components and screenshots. Record new
design decisions there and keep shared values in
`Website/src/styles/global.css`.

## Astro documentation

Consult the [Astro documentation](https://docs.astro.build) before working on
the following topics in `Website/`:

- [Adding pages, dynamic routes, or middleware](https://docs.astro.build/en/guides/routing/)
- [Working with Astro components](https://docs.astro.build/en/basics/astro-components/)
- [Using React, Vue, Svelte, or other framework components](https://docs.astro.build/en/guides/framework-components/)
- [Adding or managing content](https://docs.astro.build/en/guides/content-collections/)
- [Adding styles or using Tailwind](https://docs.astro.build/en/guides/styling/)
- [Supporting multiple languages](https://docs.astro.build/en/guides/internationalization/)
