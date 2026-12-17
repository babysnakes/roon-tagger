## Roon Tagger

Sometime in the future it will be a utility for tagging music files with (mostly) Roon specific
metadata. This is a rewrite in Odin, old pre-released binaries can be downloaded from the
[Releases][rel] page.

### Development Setup

- Have the latest _Odin_ version installed.
- Add the `project` collection (`-collection:project=.`) to your various _Odin_ invocations.
- Optionally have _DotNet_ (with _F#_ support) installed (see the section about _roles_ below).
- Optionally install [`just`][just] for running tasks (checkout `justfile`)

#### Importing Roon's supported roles

Use the included _F#_ script to import updated list of _Roon_ supported roles. This happens seldom
but if you need to run it, checkout the instructions in `resources/extract-roles.fsx`.

[rel]: https://github.com/babysnakes/roon-tagger/releases
[just]: https://just.systems/

### Use of AI

With the exception of a single package (see below) the use of AI is limited to

- Help me find the source of bugs, and memory issues.
- Help me understand new concept (for me) in memory management.
- Suggest ideas to implement tasks (e.g. how to write an parser) which I look at and take
  inspiration from but always heavily change it to match my taste.

#### `cli/term` package

The term package is the only package that 80% - 90% is written by Claude. Terminal manipulation is a
subject that I don't want to dive into at the moment and the generated code is small enough and
simple enough so I'm able to understand and modify to match my requirements (with the exception of
the `term_*` platform specific files).
