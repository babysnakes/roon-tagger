package cli

import "base:runtime"
import "core:flags"
import "core:fmt"
import "core:os"
import "core:strings"
import "project:lib"
import "project:lib/dates"
import "project:lib/errors"

SubCommand_Opts :: union #no_nil {
	View_Options,
	Set_Tags_Options,
	Edit_Titles_Options,
	Config_Options,
	Credits_Options,
	Extract_Works_Options,
}

View_Options :: struct {
	verbose:   bool `args:"short=v" usage:"Create roon-tagger.log file in the current directory with diagnostics."`,
	debug:     bool `args:"short=d" usage:Together with verbose increases log verbosity."`,
	command:   string `args:"pos=0,required,hidden"`,
	raw:       bool `args:"short=r" usage:"View raw data instead of formatted."`,
	flac_info: bool `args:"short=f" usage:"View only the flac info (bps, sample rate, etc)."`,
	overflow:  [dynamic]string `usage:"Tracks to view"`,
}

Set_Tags_Options :: struct {
	verbose:      bool `args:"short=v" usage:"Create roon-tagger.log file in the current directory with diagnostics."`,
	debug:        bool `args:"short=d" usage:Together with verbose increases log verbosity."`,
	command:      string `args:"pos=0,required,hidden"`,
	title:        string `usage:"The title of the song"`,
	import_date:  Maybe(dates.Date_Tag) `args:"short=I" usage:"Import date (format: 'yyyy-mm-dd' or 'today')"`,
	release_date: Maybe(dates.Date_Tag) `args:"short=R" usage:"Release date (format: 'yyyy-mm-dd' or 'today')"`,
	year:         int `usage:"Year of release"`,
	composer:     string `usage:"Add composer tag and credit, Separate multiple values by comma"`,
	conductor:    string `usage:"Add conductor tag and credit, Separate multiple values by comma"`,
	overflow:     [dynamic]string `usage:"Files to process"`,
}

Edit_Titles_Options :: struct {
	verbose:  bool `args:"short=v" usage:"Create roon-tagger.log file in the current directory with diagnostics."`,
	debug:    bool `args:"short=d" usage:Together with verbose increases log verbosity."`,
	command:  string `args:"pos=0,required,hidden"`,
	wait:     bool `args:"short=w" usage:"Invoke editor externally, Wait for ENTER to parse new titles"`,
	editor:   string `usage:"Use specified editor to edit titles - command arguments should be separated by commas"`,
	overflow: [dynamic]string `usage:"Files to process"`,
}

Config_Options :: struct {
	verbose:   bool `args:"short=v" usage:"Create roon-tagger.log file in the current directory with diagnostics."`,
	debug:     bool `args:"short=d" usage:Together with verbose increases log verbosity."`,
	command:   string `args:"pos=0,required,hidden"`,
	editor:    string `usage:"Comma separated list of command + options (e.g., \"code,-w,-n\"), should accept file as last argument"`,
	no_editor: bool `args:"short=E" usage:"Delete saved editor"`,
	show:      bool `usage:"Display configuration"`,
}

Credits_Options :: struct {
	verbose:         bool `args:"short=v" usage:"Create roon-tagger.log file in the current directory with diagnostics."`,
	debug:           bool `args:"short=d" usage:Together with verbose increases log verbosity."`,
	command:         string `args:"pos=0,required,hidden"`,
	add:             [dynamic]string `usage:"Add credit in the form of \"person:role1,role2\", multiple occurrences allowed."`,
	del:             [dynamic]string `usage:"Delete credit(s) in the form of \"person:role1,role2\", multiple occurrences allowed."`,
	del_raw:         [dynamic]string `usage:"Delete an exact credit entry, multiple occurrences allowed."`,
	skip_validation: bool `usage:"Don't validate credits against Roon's supported roles"`,
	overflow:        [dynamic]string `usage:"Files to process"`,
}

Extract_Works_Options :: struct {
	verbose:            bool `args:"short=v" usage:"Create roon-tagger.log file in the current directory with diagnostics."`,
	debug:              bool `args:"short=d" usage:Together with verbose increases log verbosity."`,
	command:            string `args:"pos=0,required,hidden"`,
	section:            bool `args:"short=s" usage:"Indicate that the works contains section and not only movement."`,
	add_roman_numerals: bool `args:"short=R" usage:"Prefix all movements with the corresponding roman numeral (e.g. "Prelude" will become "I. Prelude").`,
	overflow:           [dynamic]string `usage:"Files to process"`,
}

parse_subcommand :: proc(idx: int, args := os.args) -> (cmd_opts: SubCommand_Opts, err: ^errors.RT_Error) {
	cmd_opts = identify_subcommand(args[idx]) or_return

	switch &opts in cmd_opts {
	case View_Options:
		flags.register_flag_checker(view_cmd_flag_checker)
		flags.parse_or_exit(&opts, args, .Unix)
	case Set_Tags_Options:
		flags.register_type_setter(set_tags_command_type_setter)
		flags.parse_or_exit(&opts, args, .Unix)
	case Edit_Titles_Options:
		flags.parse_or_exit(&opts, args, .Unix)
	case Config_Options:
		flags.parse_or_exit(&opts, args, .Unix)
	case Credits_Options:
		flags.register_flag_checker(credits_cmd_flag_checker)
		flags.parse_or_exit(&opts, args, .Unix)
	case Extract_Works_Options:
		flags.parse_or_exit(&opts, args, .Unix)
	}

	return
}

// Returns the verbosity level of every option of subcommand.
extract_verbosity_level :: proc(opts: SubCommand_Opts) -> int {
	result: int
	verbose: bool
	debug: bool

	switch opt in opts {
	case View_Options:
		verbose = opt.verbose
		debug = opt.debug
	case Set_Tags_Options:
		verbose = opt.verbose
		debug = opt.debug
	case Edit_Titles_Options:
		verbose = opt.verbose
		debug = opt.debug
	case Config_Options:
		verbose = opt.verbose
		debug = opt.debug
	case Credits_Options:
		verbose = opt.verbose
		debug = opt.debug
	case Extract_Works_Options:
		verbose = opt.verbose
		debug = opt.debug
	}

	if verbose {
		result = 1
		if debug do result += 1
	}
	return result
}

validate_overflow :: proc(files: [dynamic]string) -> ^errors.RT_Error {
	if len(files) == 0 do return errors.new_error("missing required files parameter")
	for f in files {
		if !os.exists(f) do return errors.new_error("file '%s' does not exist")
	}
	return nil
}

@(private = "file")
// Returns a default opts struct matching the subcommand.
identify_subcommand :: proc(s: string) -> (opts: SubCommand_Opts, err: ^errors.RT_Error) {
	switch s {
	case "view":
		return View_Options{}, nil
	case "set-tags":
		return Set_Tags_Options{}, nil
	case "edit-titles":
		return Edit_Titles_Options{}, nil
	case "config":
		return Config_Options{}, nil
	case "credits":
		return Credits_Options{}, nil
	case "extract-works":
		return Extract_Works_Options{}, nil
	}

	return opts, errors.new_error("invalid subcommand: %s", s)
}

@(private = "file")
view_cmd_flag_checker :: proc(model: rawptr, name: string, value: any, args_tag: string) -> (error: string) {
	if name == "file" {
		file := value.(string)
		if !os.exists(file) {
			error = fmt.tprintf("File '%s' does not exist!", file)
		}
	}

	return
}

@(private = "file")
set_tags_command_type_setter :: proc(
	data: rawptr,
	data_type: typeid,
	unparsed_value: string,
	args_tag: string,
) -> (
	error: string,
	handled: bool,
	alloc_error: runtime.Allocator_Error,
) {
	if data_type == Maybe(dates.Date_Tag) {
		handled = true
		ptr := cast(^Maybe(dates.Date_Tag))data
		dt, err := dates.parse_date(unparsed_value)
		if err != .None {
			error = fmt.tprintf("Error parsing date: %s", lib.str_error(err))
		} else {
			ptr^ = dt
		}
	}

	return
}

@(private = "file")
credits_cmd_flag_checker :: proc(model: rawptr, name: string, value: any, args_tag: string) -> (error: string) {
	switch name {
	case "add", "del":
		credits := value.([dynamic]string)
		for c in credits {
			parts, err1 := strings.split_n(c, ":", 2)
			if err1 != .None do fmt.panicf("[Bug]: memory error: %v", err1)
			defer delete(parts)
			if len(strings.trim_space(parts[0])) == 0 do return fmt.tprintf("--%s '%s': missing name", name, c)
			if len(parts) < 2 do return fmt.tprintf("--%s '%s': missing credit roles", name, c)
			roles, err2 := strings.split(parts[1], ",")
			if err2 != .None do fmt.panicf("[Bug]: memory error: %v", err2)
			defer delete(roles)
			for r in roles {
				if len(strings.trim_space(r)) == 0 do return fmt.tprintf("--%s '%s': empty role supplied", name, c)
			}
		}

	}
	return
}
