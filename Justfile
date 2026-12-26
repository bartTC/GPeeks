[default]
[private]
[positional-arguments]
[script("uv", "run", "--quiet", "--script", "Tools/just-menu.py")]
default *args:
    [Applications.mac]
    recipe = "mac"
    help = "Build, run and test the macOS app."

    [Applications.companion]
    recipe = "companion"
    help = "Preview, build and test the phone app and simulator."

    [Applications.site]
    recipe = "site"
    help = "Develop, build and test the website."

    [Development.gpx]
    recipe = "gpx"
    help = "Manage fixtures, inspect GPX files and compare results."

    [Development.skill]
    recipe = "skill"
    help = "Test and package the GPeeks skill."

    [Development.repo]
    recipe = "repo"
    help = "Manage worktrees, formatting and repository checks."

    [Distribution.release]
    recipe = "release"
    help = "Prepare, build, sign and publish a Mac release."

# Show the complete command tree with arguments.
help:
    @just default --tree

# Print shell completions or install automatic Fish completion.
[positional-arguments]
completions *args:
    @just default --completions "$@"

app := justfile_directory() / "GPeeks.app"

import 'Just/Justfile.mac'
import 'Just/Justfile.companion'
import 'Just/Justfile.site'
import 'Just/Justfile.gpx'
import 'Just/Justfile.skill'
import 'Just/Justfile.repo'
import 'Just/Justfile.release'

# Recipes specific to this checkout.
import? 'Justfile.local'
