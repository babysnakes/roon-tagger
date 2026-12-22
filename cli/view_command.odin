package cli

import "core:fmt"
import "core:mem"
import vmem "core:mem/virtual"
import "core:path/filepath"
import "core:strings"
import "core:terminal"
import "core:terminal/ansi"
import "project:cli/term"
import "project:lib"
import "project:lib/errors"
import "project:lib/metaflac"

view_run :: proc(opts: View_Options) -> ^errors.RT_Error {
	if len(opts.overflow) == 0 {
		return errors.new_error("at least one file should be provided")
	}

	width, _, t_ok := terminal.get_terminal_size()
	if !t_ok do width = 80

	arena: vmem.Arena
	defer vmem.arena_destroy(&arena)
	a_err := vmem.arena_init_growing(&arena)
	if a_err != .None do fmt.panicf("[Bug]: memory error: %v", a_err)
	allocator := vmem.arena_allocator(&arena)

	for path in opts.overflow {
		defer vmem.arena_free_all(&arena)
		meta, err := metaflac.load_metadata_from_file(path)
		if err != nil do return errors.new_error("extracting metadata from '%s': %s", path, lib.str_error(err))
		defer metaflac.release_metadata(meta)
		fmt.println()
		switch {
		case opts.raw:
			print_raw(meta)
		case opts.flac_info:
			print_flac_info(meta, allocator)
		case:
			pretty_print(meta, width, allocator)
		}
	}

	return nil
}

@(private = "file")
pretty_print :: proc(meta: ^metaflac.Flac_Metadata, width: int, allocator: mem.Allocator) {
	vc := metaflac.vorbis_comment(meta)
	to_print := make([dynamic][2]string, allocator)

	colored_prefix := ansi.color("->", ansi.FG_BLUE, allocator)
	fmt.printf("%s ", colored_prefix)
	path_name := filepath.stem(meta.path)
	colored_path := ansi.color(path_name, ansi.FG_YELLOW, allocator)
	term.print_truncated(colored_path, width - 4, len(path_name))
	fmt.println()
	fmt.println()

	album := lib.extract_single_value(lib.TAG_ALBUM, vc) or_else "Empty"
	append(&to_print, {"Album", album})
	artists := lib.tags_merge_multi_values(lib.TAG_ARTIST, vc, allocator = allocator) or_else "Empty"
	append(&to_print, {"Artist", artists})
	title := lib.extract_single_value(lib.TAG_TITLE, vc) or_else "Empty"
	append(&to_print, {"Title", title})
	composers, c_ok := lib.tags_merge_multi_values(lib.TAG_COMPOSER, vc, allocator = allocator)
	if c_ok do append(&to_print, {"Composer", composers})
	work, wr_ok := lib.extract_single_value(lib.TAG_WORK, vc)
	if wr_ok {
		append(&to_print, {"Work", work})
		movement := lib.extract_single_value(lib.TAG_MOVEMENT, vc) or_else "Undefined!"
		append(&to_print, {"Movement", movement})
		section, s_ok := lib.extract_single_value(lib.TAG_SECTION, vc)
		if s_ok do append(&to_print, {"Section", section})
	}
	tn, tn_ok := lib.extract_single_value(lib.TAG_TRACK_NUMBER, vc)
	if tn_ok do append(&to_print, {"Track Number", tn})
	dn, dn_ok := lib.extract_single_value(lib.TAG_DISC_NUMBER, vc)
	if dn_ok do append(&to_print, {"Disc Number", dn})
	id, id_ok := lib.extract_single_value(lib.TAG_IMPORTDATE, vc)
	if id_ok do append(&to_print, {"Import Date", id})
	rd, rd_ok := lib.extract_single_value(lib.TAG_RELEASEDATE, vc)
	if rd_ok do append(&to_print, {"Release Date", rd})
	y, y_ok := lib.extract_single_value(lib.TAG_YEAR, vc)
	if y_ok do append(&to_print, {"Year", y})

	indent: int
	for pair in to_print {
		indent = max(len(pair[0]), indent)
	}
	indent += 3 // single space before and two space separator

	credits, cr_ok := lib.tags_credits_by_role(vc, allocator)
	if !cr_ok {
		fmt.eprintln(
			ansi.color("Error:", ansi.FG_RED, allocator),
			"credits contains invalid credit format. Run with higher verbosity to log error.",
		)
		return
	}

	for pair in to_print {
		spaces, sp_err := strings.repeat(" ", indent - (len(pair[0]) + 1), allocator)
		if sp_err != .None do fmt.panicf("[Bug]: memory error: %v", sp_err)
		prefix := fmt.aprintf(" %s%s", term.bold(pair[0], allocator), spaces, allocator = allocator)
		term.print_wrapped(pair[1], prefix, prefix_width = indent)
	}
	fmt.println()

	if len(credits) > 0 {
		fmt.printfln(" %s", term.bold("Credits:", allocator))
		for k, vs in credits {
			fmt.println(strings.repeat(" ", indent, allocator), term.bold(k, allocator), sep = "")
			vs_prefix := fmt.aprintf("%s* ", strings.repeat(" ", indent + 2, allocator), allocator = allocator)
			for v in vs {
				term.print_wrapped(v, vs_prefix)
			}
		}
	}
	fmt.println()
}

@(private = "file")
print_raw :: proc(meta: ^metaflac.Flac_Metadata) {
	colored_prefix := ansi.color("->", ansi.FG_BLUE, context.allocator)
	defer delete(colored_prefix)
	fmt.printf("%s ", colored_prefix)
	path_name := filepath.stem(meta.path)
	colored_path := ansi.color(path_name, ansi.FG_YELLOW, context.allocator)
	defer delete(colored_path)
	fmt.println(colored_path)

	fmt.println("\nBlocks:")
	for b in meta.blocks {
		metaflac.print_block(b)
		fmt.println()
	}

	fmt.printfln("Total metadata size: %d bytes", meta.length)
	fmt.println()
}

@(private = "file")
print_flac_info :: proc(meta: ^metaflac.Flac_Metadata, allocator: mem.Allocator) {
	si := metaflac.stream_info(meta)

	fmt.printfln(" %s", term.bold("Flac:", allocator))
	fmt.printfln("    Sample rate:       %d", si.sample_rate)
	fmt.printfln("    Bits per sample:   %d", si.bits_per_sample)
	fmt.printfln("    Channels:          %d", si.num_channels)
	fmt.println()
}
