package cli

import "core:fmt"
import "project:cli/term"

main_help :: proc() {
	text := """
		roon-tagger is a utility to edit (mostly) Roon specific tags in Flac files.
		Among other stuff is import/release date, Roon credits, Classical music work / movements,
		and more.




		Usage: roon-tagger [global-options] subcommand [subcommand options]
		"""


	subcommands := [?][2]string {
		{"set-tags", "Set the value of specific tags"},
		{"edit-titles", "Edit the titles of the provided tracks in a text file"},
		{"credits", "Add / remove credits"},
		{"config", "Configure roon-tagger"},
		{"view", "View metadata of the provided tracks"},
		{"extract-works", "Try to identify work/movements/sections within the provided tracks"},
	}
	cmd_indent: int
	for cmd in subcommands {cmd_indent = max(len(cmd[0]), cmd_indent)}
	cmd_indent += 6 // 4 before and 2 as separator

	options := [?][2]string {
		{"-h | --help", "Display this help"},
		{
			"-v | --verbose",
			"Create roon-tagger.log file in the current directory with diagnostics, multiple times increases verbosity (max: -vv)",
		},
	}
	opts_indent: int
	for opt in options {opts_indent = max(len(opt[0]), opts_indent)}
	opts_indent += 6

	fmt.println()
	term.print_paragraphs(text)
	fmt.println()
	fmt.printfln("%s\n", term.bold("Subcommands:", context.temp_allocator))
	for cmd in subcommands {
		prefix := term.indented_bold_prefix(cmd[0], 4, cmd_indent)
		term.print_wrapped(cmd[1], prefix, prefix_width = cmd_indent)
	}
	fmt.println()
	fmt.printfln("\n%s\n", term.bold("Global Options:", context.temp_allocator))
	for opt in options {
		prefix := term.indented_bold_prefix(opt[0], 4, opts_indent)
		term.print_wrapped(opt[1], prefix, prefix_width = opts_indent)
	}
	fmt.println()
}
