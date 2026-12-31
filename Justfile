[default]
[private]
[positional-arguments]
[script("just-more", "--overview")]
default *args:

# List commands with arguments and descriptions.
[positional-arguments]
help *args:
    @just default help "$@"

# Run every test of the repository, as a release does before it builds.
[positional-arguments]
[script("just-more")]
test *args:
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
