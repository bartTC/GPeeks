# What is done again and again in this repository. `just` alone lists it.

# Private recipes of one checkout. Git ignores the file, and it can be missing.
import? 'Justfile.local'

app := justfile_directory() / "GPeeks.app"

# Lists the recipes.
default:
    @just --list --unsorted

# --- The app

# Builds GPeeks.app.
build:
    Tools/build.sh

# Builds and opens GPeeks.app, with the file given or the one opened last.
run file="": build
    @just _open "{{ file }}"

# As `run`, in a language for this start: `just run-language de route.gpx`.
run-language language file="": build
    @just _open "{{ file }}" "{{ language }}"

# Quits GPeeks and opens the build, with a file and a language or none.
[private]
_open file="" language="":
    #!/bin/sh
    set -eu
    file="{{ file }}"
    if [ -z "$file" ]; then
        file=$(defaults export app.gpeeks.GPeeks - | plutil -extract recentFiles.0 raw -o - - 2>/dev/null || true)
    fi
    osascript -e 'tell application id "app.gpeeks.GPeeks" to quit' >/dev/null 2>&1 || true
    sleep 1
    set --
    if [ -n "$file" ] && [ -f "$file" ]; then
        set -- "$file"
    fi
    if [ -n "{{ language }}" ]; then
        set -- "$@" --args -AppleLanguages "({{ language }})"
    fi
    open -a "{{ app }}" "$@"

# The copy is in its own folder in TMPDIR, so saving leaves Fixtures alone.
# Opens a copy of a fixture by part of its name; without one, lists them.
fixture name="":
    #!/bin/sh
    set -eu
    if [ -z "{{ name }}" ]; then
        ls Fixtures/*/*.gpx
        exit 0
    fi
    file=$(ls Fixtures/*/*.gpx | grep -i -- "{{ name }}" | head -1)
    if [ -z "$file" ]; then
        echo "no fixture named like {{ name }}" >&2
        exit 1
    fi
    tmp="${TMPDIR:-/tmp}"
    copies="${tmp%/}/GPeeks fixtures"
    mkdir -p "$copies"
    copy="$copies/$(basename "$file")"
    cp "$file" "$copy"
    echo "$file → $copy"
    open -a "{{ app }}" "$copy"

# What the parser makes of a file, without a window.
stats file:
    "{{ app }}/Contents/MacOS/GPeeks" --stats "{{ file }}"

# Measures reading and writing GPX, without changing the file or a window.
benchmark-file file:
    swift run -c release GPeeks --benchmark-file "{{ file }}"

# Measures UI-actor work on a large temporary plan, in the release test app.
benchmark-calculations: test-app
    python3 Tools/benchmark-plan.py

# --- Tests

# The tests; arguments go to `swift test`: `just test --filter MapUpdate`.
test *args:
    swift test {{ args }}

# Runs the tests with coverage: a table, or `just coverage html` for lines.
coverage format="report":
    #!/bin/sh
    set -eu
    swift test --enable-code-coverage
    dir=$(swift build --show-bin-path)
    binary="$dir/GPeeksTests.xctest/Contents/MacOS/GPeeksTests"
    profile="$dir/codecov/default.profdata"
    ignore='(Tests|\.build)/'
    case "{{ format }}" in
        report)
            xcrun llvm-cov export "$binary" -instr-profile="$profile" -ignore-filename-regex="$ignore" -summary-only \
                | Tools/coverage.py ;;
        html)
            out="$dir/codecov/html"
            xcrun llvm-cov show "$binary" -instr-profile="$profile" -ignore-filename-regex="$ignore" -format=html -output-dir="$out"
            open "$out/index.html" ;;
        *) echo "coverage: report or html, not {{ format }}" >&2; exit 1 ;;
    esac

# Builds GPeeksTest.app, the build a test can drive.
test-app:
    Tools/build.sh --test-hooks

# Opens every fixture in GPeeksTest.app; it must still answer after each.
smoke: test-app
    #!/bin/sh
    set -eu
    Tools/uitest start
    trap 'Tools/uitest stop >/dev/null 2>&1 || true' EXIT
    for file in Fixtures/*/*.gpx; do
        case "$file" in Fixtures/large/*) continue ;; esac
        Tools/uitest "open $PWD/$file" >/dev/null
        sleep 0.7
        if ! Tools/uitest state 2>/dev/null | grep -q '"ok":true'; then
            echo "no answer after $file: has it crashed?" >&2
            trap - EXIT
            exit 1
        fi
        echo "ok  $file"
    done

# Drives GPeeksTest.app: `just ui start file.gpx`, `just ui help`.
[positional-arguments]
ui *command:
    Tools/uitest "$@"

# Everything before a commit: format, lint, tests, every fixture in the app.
check: format lint test smoke

# Takes the pictures in Screenshots/scenes.txt, or only those named.
screenshots *scenes: test-app
    Tools/screenshots {{ scenes }}

# Opens the English test app for screenshots by hand; the Iceland map first.
[positional-arguments]
screenshot-window scene="map": test-app
    Tools/screenshots --open "$1"

# --- Companion

# Run Companion with automatic builds. Options: ngrok and sim, in either order.
[positional-arguments]
companion *options:
    @node Companion/tools/preview.ts "$@"

# Build the installable app or the isolated simulator (sim).
[positional-arguments]
companion-build mode="": _companion-install
    #!/usr/bin/env bash
    set -eu
    cd Companion
    case "$1" in
      "") npm run build ;;
      sim) npm run build -- --mode demo ;;
      *) echo "Usage: just companion-build [sim]" >&2; exit 2 ;;
    esac

# Takes pictures of Companion on se, pro (default), pro-max; words pick scenes.
[positional-arguments]
companion-screenshots *device_and_words: _companion-install
    node Tools/companion-screenshots.mjs "$@"

# Run all Companion tests or choose fast, browser, setup or watch.
[positional-arguments]
companion-test *args: _companion-install
    #!/usr/bin/env bash
    set -eu
    suite="${1:-all}"
    if (( $# )); then shift; fi
    if [[ "$suite" != browser && "$suite" != watch && $# != 0 ]]; then
      echo "Only the browser and watch suites accept test filters." >&2
      exit 2
    fi
    case "$suite" in
      all|fast|browser|setup|watch) ;;
      *) echo "Usage: just companion-test [fast|browser|setup|watch]" >&2; exit 2 ;;
    esac
    bin=Companion/node_modules/.bin
    case "$suite" in
      setup)
        # Playwright's WebKit depends on system libraries that Ubuntu does not preinstall.
        if [[ "$(uname)" == Linux ]]; then exec "$bin/playwright" install --with-deps webkit; fi
        exec "$bin/playwright" install webkit ;;
      watch) cd Companion && exec node_modules/.bin/vitest "$@" ;;
    esac
    if [[ "$suite" == all || "$suite" == fast ]]; then
      (cd Companion && npm run check)
    fi
    case "$suite" in
      all) cd Companion && node_modules/.bin/vitest run ;;
      fast) cd Companion && node_modules/.bin/vitest run --project build --project unit ;;
      browser) cd Companion && node_modules/.bin/vitest run --project app "$@" ;;
    esac

# Compare the Mac app with Companion, or one step: swift, companion, compare.
[positional-arguments]
parity step="":
    #!/usr/bin/env bash
    set -eu
    report=Companion/parity-report
    case "$1" in
      "") just parity swift; just parity companion; just parity compare ;;
      # Apart from _companion-install: the macOS job in test-parity.yml has no Node set up.
      swift)
        rm -rf "$report/swift"
        mkdir -p "$report/swift"
        GPEEKS_PARITY_REPORT="$PWD/$report/swift" swift test --filter ParityReportTests
        # A filter that matches no test succeeds too.
        [ -f "$report/swift/swift.json" ] || { echo "The Mac app wrote no report." >&2; exit 1; } ;;
      companion|compare)
        just _companion-install
        if [ "$1" = companion ]; then rm -rf "$report/companion"; test=report; else test=compare; fi
        cd Companion && node_modules/.bin/vitest run --config vitest.parity.config.ts "$test.test" ;;
      *) echo "Usage: just parity [swift|companion|compare]" >&2; exit 2 ;;
    esac

[private]
_companion-install:
    @cd Companion && { [ -x node_modules/.bin/vite ] && [ -x node_modules/.bin/svelte-check ] && [ -x node_modules/.bin/vitest ] && [ -x node_modules/.bin/playwright ] || npm ci; }

# --- The website

# Serves the website at http://localhost:4321, following every change.
site-start: _site-install
    cd Website && npm run dev

# Says whether the website is being served, and where, without starting it.
site-status:
    cd Website && npx astro dev status

# The last lines a server of the website in the background has logged.
site-logs lines="50":
    cd Website && npx astro dev logs | tail -n {{ lines }}

# Stops the server of the website, when it runs in the background.
site-stop:
    cd Website && npx astro dev stop

# Builds the website into Website/dist.
site-build: _site-install
    cd Website && npm run build

# Run all website tests or choose unit, fast, browser, live, watch or setup.
[positional-arguments]
site-test *args: _site-install
    #!/usr/bin/env bash
    set -eu
    suite="${1:-all}"
    if (( $# )); then shift; fi
    case "$suite" in
      setup) exec Website/node_modules/.bin/playwright install webkit ;;
      unit) set -- --project unit "$@" ;;
      all|fast|browser)
        just site-build
        unset SITE_URL
        case "$suite" in
          all|fast) npm run check:tests --prefix Website ;;
        esac
        case "$suite" in
          fast) set -- --project unit --project build "$@" ;;
          browser) set -- --project browser "$@" ;;
        esac ;;
      live|watch)
        export SITE_URL="${SITE_URL:-http://localhost:4321}"
        set -- --project unit --project browser "$@" ;;
      *) echo "Usage: just site-test [unit|fast|browser|live|watch|setup] [filters...]" >&2; exit 2 ;;
    esac
    cd Website
    if [[ "$suite" == watch ]]; then exec node_modules/.bin/vitest --watch "$@"; fi
    exec node_modules/.bin/vitest run "$@"

# Builds the website and serves it as published, at http://localhost:4321.
site-preview: site-build
    cd Website && npm run preview

# Exports the shared 180 px Apple touch icon for the website and Companion.
icons:
    #!/usr/bin/env bash
    set -euo pipefail
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    # iOS rounds the corners itself, so the icon goes in square and without its own
    # rounded edge: exported larger and cut to 180 px from the middle.
    "/Applications/Icon Composer.app/Contents/Executables/ictool" Shared/Mac/AppIcon.icon \
        --export-image --output-file "$tmp/icon.png" --platform iOS --rendition Default \
        --width 216 --height 216 --scale 1 >/dev/null
    sips -c 180 180 "$tmp/icon.png" --out Shared/Icons/apple-touch-icon.png >/dev/null

# Installs what the website needs, where it is not there yet.
[private]
_site-install:
    cd Website && { [ -x node_modules/.bin/astro ] && [ -x node_modules/.bin/vitest ] && [ -x node_modules/.bin/playwright ] || npm ci; }

# --- Helpers

# Formats the Swift code by the rules in .swift-format.
format:
    swift format format --in-place --recursive Sources Tests

# What the formatter cannot fix.
lint:
    swift format lint --strict --recursive Sources Tests

# Format tracked Markdown files outside Fixtures/.
format-docs:
    pre-commit run oxfmt-markdown --all-files

# Format the Companion code with the repository's oxfmt settings.
format-companion:
    pre-commit run oxfmt-companion --all-files

# Format the website code, including Astro templates.
format-website:
    pre-commit run oxfmt-website --all-files

# Every pre-commit hook, over all files.
hooks:
    pre-commit run --all-files

# Texts beside their translations, all or the named languages; --asc/--desc.
translation-check *languages:
    @uv run --quiet --script Tools/check-translation.py check {{ languages }}

# Starts a language: every text of the source, in English, to translate.
translation-new language:
    @uv run --quiet --script Tools/check-translation.py new "{{ language }}"

# Writes the files in Fixtures and their list anew, from Fixtures/make.py.
fixtures:
    python3 Fixtures/make.py

# Writes Fixtures/large/monster.gpx, 3,262 km, for a large file; not in git.
fixture-large:
    python3 Fixtures/large.py

# Test the skill package and both GPX scripts without changing the download.
skill-test:
    @python3 -I Tests/test_skill.py

# Packs the skill and its version manifest for the website, after a change.
skill-zip:
    @python3 -I Tools/skill-zip.py Contrib/Skills

# Brings the fixtures back as they are in git, after GPeeks wrote into them.
fixtures-reset:
    git checkout -- Fixtures

# Creates .worktrees/<name> on the branch <name>, with all it needs to start.
[positional-arguments]
worktree name:
    #!/usr/bin/env bash
    set -euo pipefail
    # The main checkout, also when this is run inside another worktree.
    cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
    dir=".worktrees/$1"
    if git show-ref --quiet --verify "refs/heads/$1"; then
        git worktree add "$dir" "$1"
    else
        git worktree add -b "$1" "$dir" main
    fi
    # check-ignore keeps to files git ignores; it exits with 1 when there are none.
    git ls-files -z --others --ignored --exclude-from=.worktreeinclude \
        | { git check-ignore -z --stdin || [ $? = 1 ]; } \
        | while IFS= read -r -d '' file; do
            mkdir -p "$dir/$(dirname "$file")"
            cp -p "$file" "$dir/$file"
        done
    cd "$dir"
    just _companion-install _site-install
    echo
    echo "Ready: cd $PWD"

# Removes what the builds made.
clean:
    rm -rf .build GPeeks.app GPeeksTest.app GPeeks.dmg Website/dist Website/.astro

# --- Releases

# Releases a new version of GPeeks: `just release 1.0`.
release version:
    #!/bin/sh
    set -eu
    if [ -n "$(git status --porcelain)" ]; then
        echo "the tree has changes: commit them first" >&2
        exit 1
    fi
    if [ "$(git branch --show-current)" != main ]; then
        echo "a release is made on main" >&2
        exit 1
    fi
    if git rev-parse -q --verify "refs/tags/v{{ version }}" >/dev/null; then
        echo "the tag v{{ version }} is there already" >&2
        exit 1
    fi
    # A push that GitHub refuses would leave the commit and the tag here, to be taken back by hand.
    git fetch -q origin main
    if ! git merge-base --is-ancestor origin/main HEAD; then
        echo "main on GitHub has commits that are not here: git pull --rebase first" >&2
        exit 1
    fi
    python3 -I Tools/release.py cut "{{ version }}"
    git commit -q CHANGELOG.md Info.plist -m "GPeeks {{ version }}" -m "What was under Unreleased in CHANGELOG.md is now the section of {{ version }}, and Info.plist has that version. The tag v{{ version }} on this commit makes GitHub build, notarize and publish it (.github/workflows/release.yml)."
    git tag -a "v{{ version }}" -m "GPeeks {{ version }}"

    echo
    echo "GPeeks {{ version }}, build $(git rev-list --count HEAD), commit $(git rev-parse --short HEAD), tag v{{ version }}"
    echo
    echo "The page of the release, from CHANGELOG.md:"
    echo
    python3 -I Tools/release.py notes "{{ version }}" | sed 's/^/    /'
    echo
    echo "Pushed, the tag starts the workflow Release on GitHub, which:"
    echo "  1. checks that the tag, Info.plist and the changelog name the same version"
    echo "  2. runs the tests, the linter and every fixture in the app"
    echo "  3. builds GPeeks.app for Apple silicon and Intel, signed with the Developer ID"
    echo "  4. has Apple notarize the app, packs GPeeks.dmg and has that notarized"
    echo "  5. publishes the release v{{ version }} with GPeeks.dmg and the text above"
    echo "  6. has Cloudflare build the website anew"
    echo
    printf "Push main and v{{ version }} to GitHub now? [y/N] "
    read -r answer
    case "$answer" in
        y | Y | yes | j | J | ja)
            git push --atomic origin main:refs/heads/main "refs/tags/v{{ version }}"
            echo
            echo "Pushed. The run: https://github.com/bartTC/GPeeks/actions/workflows/release.yml"
            ;;
        *)
            echo
            echo "Not pushed. Later:  git push --atomic origin main:refs/heads/main refs/tags/v{{ version }}"
            echo "Or take it back:    git tag -d v{{ version }} && git reset --hard HEAD~1"
            ;;
    esac

# Check release notes and version changes in temporary copies.
release-test:
    @python3 -I Tests/test_release.py

# Prints the text of a release's page on GitHub.
release-notes version:
    @python3 -I Tools/release.py notes "{{ version }}"

# Builds GPeeks.app as it is published.
release-build:
    Tools/build.sh --release "$(git rev-list --count HEAD)"

# Packs the release build into GPeeks.dmg.
dmg:
    Tools/dmg.sh

# Draws the window of GPeeks.dmg anew, after its picture or layout changed.
dmg-window:
    Tools/dmg-window.sh

# Has Apple notarize GPeeks.app or GPeeks.dmg.
notarize file:
    Tools/notarize.sh "{{ file }}"

# Check the time model and the interactive analysis on the running website.
time-analysis:
    just site-test live analysis.test.ts time-breakdown
