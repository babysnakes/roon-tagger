package cli

import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"
import "core:sys/windows"
import "core:terminal/ansi"
import "core:testing"
import "project:lib/errors"

_ :: mem // To prevent -vet to complain about importing mem on non-debug builds

LOG_FILE :: "roon-tagger.log"

main :: proc() {
	// TODO (haim) - tasks for changing subcommand system:
	// - Convert all overLow fields to `files`, make it required, and add
	//   validation fn to make sure all files exist.

	command_idx, help_requested, invalid_flag := parse_main_args()

	if help_requested {main_help(); return}

	if len(invalid_flag) > 0 {
		// TODO (haim) we'll have to decide on a format for reporting parsing error
		report_error(errors.new_error("invalid option: %s", invalid_flag))
		os.exit(-1)
	}

	// subcommands start at index 1
	if command_idx == 0 {main_help(); return}

	cmd_opts, err := parse_subcommand(command_idx)
	if err != nil {report_error(err); os.exit(-1)}
	verbosity := extract_verbosity_level(cmd_opts)
	verbose := verbosity > 0

	// track memory error,
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				total: u32
				for _, entry in track.allocation_map {
					total += u32(entry.size)
				}

				if !verbose do fmt.printfln("\n\n Memory leaks of %d bytes exists! Run with -v for details", total)
				if verbose do fmt.eprintfln("\n\nSee memory leaks below (total: %d bytes):", total)
				for _, entry in track.allocation_map {
					if verbose do fmt.eprintf("%v leaked %v bytes\n", entry.location, entry.size)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}

	// Logging
	logger := log.nil_logger()
	if verbose {
		handle, err := os.open(LOG_FILE, os.O_RDWR | os.O_APPEND | os.O_CREATE)
		fmt.ensuref(err == nil, "Error opening log file: %v", err)
		logger = log.create_file_logger(handle)
		switch verbosity {
		case 1:
			logger.lowest_level = .Info
		case:
			logger.lowest_level = .Debug
		}
	}
	defer if verbose do log.destroy_file_logger(logger)
	context.logger = logger

	// Display UTF-8 characters correctly in the console
	when ODIN_OS == .Windows {windows.SetConsoleOutputCP(.UTF8)}

	r_err := run(&cmd_opts)
	if r_err != nil {report_error(r_err); os.exit(1)}
}

run :: proc(cmd_opts: ^SubCommand_Opts) -> ^errors.RT_Error {
	switch &opts in cmd_opts {
	case View_Options:
		defer delete(opts.overflow)
		view_run(opts) or_return
	case Set_Tags_Options:
		defer delete(opts.overflow)
		set_tags_run(opts) or_return
	case Edit_Titles_Options:
		defer delete(opts.overflow)
		edit_titles_run(opts) or_return
	case Config_Options:
		config_run(opts) or_return
	case Credits_Options:
		defer {
			delete(opts.add)
			delete(opts.del)
			delete(opts.del_raw)
			delete(opts.overflow)
		}
		credits_run(opts) or_return
	case Extract_Works_Options:
		defer delete(opts.overflow)
		extract_works_run(opts) or_return
	}
	return nil
}

report_error :: proc(err: ^errors.RT_Error) {
	defer errors.release_error(err)
	fmt.eprintfln("\n%s: %s", ansi.color("Error", ansi.FG_RED, context.temp_allocator), err.error)
}

@(private = "file")
parse_main_args :: proc(opts := os.args) -> (cmd_id: int, help: bool, invalid: string) {
	help_flags := []string{"-h", "--help"}
	verbose_flags := []string{"-v", "--verbose", "-vv"}

	opts_loop: for item, idx in opts[1:] {
		switch {
		case slice.contains(help_flags, item):
			help = true
			return
		case slice.contains(verbose_flags, item):
			// ignored
			continue opts_loop
		case is_ascii_letter(item[0]):
			cmd_id = idx + 1
			return
		case strings.starts_with(item, "-"):
			// Unknown flag before subcommand
			invalid = item
			return
		}
	}

	return
}

@(private = "file")
is_ascii_letter :: proc(c: u8) -> bool {
	switch c {
	case 'A' ..= 'Z', 'a' ..= 'z':
		return true
	}
	return false
}

@(test)
t_parse_main_args_works_correctly :: proc(t: ^testing.T) {
	data := []struct {
		desc:             string,
		input:            []string,
		expected_cmd:     int,
		expected_help:    bool,
		expected_invalid: string,
	} {
		{desc = "empty args returns default values", input = {"roon-tagger.exe"}},
		{desc = "short help", input = {"roon-tagger.exe", "-h"}, expected_help = true},
		{desc = "long help", input = {"roon-tagger.exe", "--help"}, expected_help = true},
		{desc = "help after subcommand is ignored", input = {"roon-tagger.exe", "subcommand", "-h"}, expected_cmd = 1},
		{desc = "verbose is ignored", input = {"roon-tagger.exe", "-v", "--verbose", "-vv"}},
		{
			desc = "help stops everything else",
			input = {"roon-tagger.exe", "-v", "-h", "command"},
			expected_help = true,
		},
		{desc = "only subcommand", input = {"roon-tagger.exe", "credits"}, expected_cmd = 1},
		{
			desc = "everything after subcommand is ignored",
			input = {"roon-tagger.exe", "-v", "credits", "--add", "some-value", "somefile.flac", "-h"},
			expected_cmd = 2,
		},
		{
			desc = "any unknown option before the subcommand produces an error",
			input = {"roon-tagger.exe", "-v", "-d", "credits"},
			expected_invalid = "-d",
		},
	}

	for test_data in data {
		log.info("testing main cmd argument parser -", test_data.desc)
		idx, help, invalid := parse_main_args(test_data.input)
		testing.expect_value(t, idx, test_data.expected_cmd)
		testing.expect_value(t, help, test_data.expected_help)
		testing.expect_value(t, invalid, test_data.expected_invalid)
	}
}
