# What is done again and again in this repository. `just` alone lists it.

app := justfile_directory() / "GPeeks.app"

# Lists the recipes.
default:
    @just --list --unsorted

# --- The app

# Builds GPeeks.app.
build:
    Tools/build.sh

# Builds GPeeks.app, quits the running one and opens the new one: with the file given, else with the one opened last.
run file="": build
    @just _open "{{ file }}"

# As `run`, with the app in a language whatever that of the system: `just run-language en`, `just run-language de route.gpx`. Only for this start.
run-language language file="": build
    @just _open "{{ file }}" "{{ language }}"

# Quits the running GPeeks and opens the built one, with the file given or the one opened last, in a language or in that of the system.
[private]
_open file="" language="":
    #!/bin/sh
    set -eu
    file="{{ file }}"
    if [ -z "$file" ]; then
        file=$(defaults export local.gpeeks.viewer - | plutil -extract recentFiles.0 raw -o - - 2>/dev/null || true)
    fi
    osascript -e 'tell application id "local.gpeeks.viewer" to quit' >/dev/null 2>&1 || true
    sleep 1
    set --
    if [ -n "$file" ] && [ -f "$file" ]; then
        set -- "$file"
    fi
    if [ -n "{{ language }}" ]; then
        set -- "$@" --args -AppleLanguages "({{ language }})"
    fi
    open -a "{{ app }}" "$@"

# Opens a copy of a fixture in GPeeks.app by a part of its name: `just fixture overlapping`. Without a name, lists them.
# A copy, in a folder of its own in TMPDIR: what GPeeks saves goes there and not into Fixtures.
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

# Measures GPX reading and writing without changing the input or opening a window.
benchmark-file file:
    swift run -c release GPeeks --benchmark-file "{{ file }}"

# Measures UI-actor calculations on a temporary large plan, in the isolated release test app.
benchmark-calculations: test-app
    python3 Tools/benchmark-plan.py

# --- Tests

# The tests; arguments go to `swift test`: `just test --filter MapUpdate`.
test *args:
    swift test {{ args }}

# Runs the tests and says how much of each source file they ran: `just coverage` prints the table, `just coverage html` opens every line marked.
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

# Opens every fixture in GPeeksTest.app, in the background: it must still answer after each.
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

# Drives GPeeksTest.app: `just ui start file.gpx`, `just ui state`, `just ui map pan 0.5 0`, `just ui shot out.png`, `just ui stop`.
[positional-arguments]
ui *command:
    Tools/uitest "$@"

# Everything before a commit that is more than a line: format, lint, tests, every fixture in the app.
check: format lint test smoke

# Takes the pictures of GPeeks that Screenshots/scenes.txt describes, in English, into Screenshots/en: all of them, or `just screenshots overview climb`.
screenshots *scenes: test-app
    Tools/screenshots {{ scenes }}

# --- The website

# Serves the website in Website for working on it, at http://localhost:4321; it follows every change.
site-start: _site-install
    cd Website && npm run dev

# Says whether the website is being served, and where, without starting it.
site-status:
    cd Website && npx astro dev status

# Prints what the server of the website has logged, without starting it: the last 50 lines, or `just site-logs 200`. Only for a server in the background; one started with `just site-start` logs into its own terminal.
site-logs lines="50":
    cd Website && npx astro dev logs | tail -n {{ lines }}

# Stops the server of the website, when it runs in the background.
site-stop:
    cd Website && npx astro dev stop

# Builds the website into Website/dist.
site-build: _site-install
    cd Website && npm run build

# Builds the website and serves what was built, as it would be published, at http://localhost:4321.
site-preview: site-build
    cd Website && npm run preview

# Installs what the website needs, where it is not there yet.
[private]
_site-install:
    cd Website && { [ -d node_modules ] || npm install; }

# --- Helpers

# Formats the Swift code by the rules in .swift-format.
format:
    swift format format --in-place --recursive Sources Tests

# What the formatter cannot fix.
lint:
    swift format lint --strict --recursive Sources Tests

# Formats the Markdown by the options in .mdformat.toml, as the pre-commit hook does.
format-docs:
    pre-commit run mdformat --all-files

# Every pre-commit hook, over all files.
hooks:
    pre-commit run --all-files

# Checks the translation of a language against the German one: missing and surplus lines, placeholders that differ from the English text. `just translation-check fr`.
translation-check language:
    python3 -I Tools/check-translation.py "{{ language }}"

# Writes the files in Fixtures and their list anew, from Fixtures/make.py.
fixtures:
    python3 Fixtures/make.py

# Writes Fixtures/large/monster.gpx, a route of 3,262 km for trying a large file by hand; not in git.
fixture-large:
    python3 Fixtures/large.py

# Packs Contrib/Skills/gpeeks into Contrib/Skills/gpeeks.zip, the file
# that is uploaded to Claude; again after every change to the skill. Claude refuses a skill
# whose description is longer than 1024 characters, so that is checked first.
skill-zip:
    @python3 -I -c 'import re,sys; d=re.search(r"^description: (.*)$", open(sys.argv[1]).read(), re.M).group(1); sys.exit(f"description of the skill: {len(d)} characters, 1024 at most") if len(d) > 1024 else None' Contrib/Skills/gpeeks/SKILL.md
    cd Contrib/Skills && rm -f gpeeks.zip && zip -qrX gpeeks.zip gpeeks -x '*/__pycache__/*' '*/.DS_Store'

# Brings the fixtures back as they are in git, after GPeeks has written into them.
fixtures-reset:
    git checkout -- Fixtures

# Removes what the builds made.
clean:
    rm -rf .build GPeeks.app GPeeksTest.app Website/dist Website/.astro
