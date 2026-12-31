collections_args := "-collection:project=."
vet_args := "-vet -strict-style -vet-tabs -warnings-as-errors"

[private]
@default:
    echo ""
    echo "Project tasks for DotLocal DNS"
    echo ""
    just --list

[doc("Create a debug build of the game")]
[windows]
build:
    odin build cli {{ collections_args }} -debug {{ vet_args }} -out:bin/roon-tagger.exe

[doc("Check all code")]
check:
    odin check cli -collection:project=. -debug {{ vet_args }}

[doc("Run all tests")]
test-all:
    odin test cli {{ collections_args }} {{ vet_args }} --all-packages

[doc("Odin *build* template (with collections) that accepts more arguments (e.g. build test executable)")]
[positional-arguments]
build-args *args='':
    odin build cli {{ collections_args }} "$@"

[doc("Build in release mode")]
release outfile="roon-tagger.exe":
    odin build cli {{ collections_args }} {{ vet_args }} -o:speed -out:bin/{{ outfile }}

[doc("Code metrics")]
metrics:
    tokei --exclude "ext/"

[doc("Code metrics (per file metrics)")]
file-metrics:
    tokei --exclude "ext/" -f

[doc("Generate roles.txt, if manually supplying input make it absolute path")]
[working-directory("resources")]
roles input="roles.json":
    dotnet fsi extract-roles.fsx {{ input }} roles.txt

[doc("Generate completion scripts")]
[working-directory("resources")]
completions:
    complgen --pwsh completions/roon-tagger.ps1 roon-tagger.usage
    complgen --zsh completions/_roon-tagger roon-tagger.usage
