/*

Drop-in replacement for Odin's core:flags, implementing better POSIX/GNU-style --flags

It is intended as a drop-in replacement for [[ core:flags; https://github.com/odin-lang/Odin/tree/master/core/flags ]],
with an better POSIX/GNU-style support.

Parsing Styles:

- `.Odin` (default): `-flag`, `-flag:value`, or `-flag=value`.
- `.Unix`: `--flag`, `--flag=value`, `--flag value`, or a declared short
  option such as `-f`. Boolean short options may be bundled as `-abc`.

In `.Unix`, long options always require two dashes. A single-dash option must
be declared with `args:"short=f"`; `-flag` is not accepted. A short option
that takes a value must be last in a bundle. `--` sends all remaining arguments
to the overflow field.

Struct Tags:

- `name=S`: override the long option name.
- `short=C`: declare a one-character `.Unix` short option.
- `pos=N`: assign positional argument `N`.
- `required`: require the option.
- `hidden`: omit the option from generated usage.
- `manifold=N`: consume multiple values in `.Unix`.
- `file`, `perms`, and `indistinct`: control type-specific parsing.

The separate `usage` tag supplies help text. Field names automatically replace
underscores with dashes. Unassigned positional arguments are stored in an
`overflow` field when one exists.

Use `parse` to handle errors yourself or `parse_or_exit` for a complete CLI
flow with error and help output. See `examples/simple/main.odin` for a minimal
program.
*/
package pflags
