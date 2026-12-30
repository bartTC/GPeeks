[default]
[private]
[positional-arguments]
[script("just-more", "--overview")]
default *args:
    [Applications.mac]
    recipe = "mac"
    help = "Build, run and test GPeeks for Mac."

    [Applications.companion]
    recipe = "companion"
    help = "Build and test Companion and its simulator."

    [Applications.website]
    recipe = "website"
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

# List commands with arguments and descriptions.
help:
    @just default --expanded

# Run every test of the repository, as a release does before it builds.
[positional-arguments]
[script("just-more")]
test *args:
    [Tests.""]
    recipe = "_test"
    help = "Run every test of the repository, as a release does before it builds."

[private]
_test:
    @Tools/publish.py test

# Print shell completions or install automatic Fish completion.
[positional-arguments]
completions *args:
    @just default --completions "$@"

app := justfile_directory() / "GPeeks.app"

import 'Just/Justfile.mac'
import 'Just/Justfile.companion'
import 'Just/Justfile.website'
import 'Just/Justfile.gpx'
import 'Just/Justfile.skill'
import 'Just/Justfile.repo'
import 'Just/Justfile.release'

# Recipes specific to this checkout.
import? 'Justfile.local'
