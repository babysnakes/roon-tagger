package cli

import "core:fmt"
import "core:log"
import vmem "core:mem/virtual"
import "core:strings"
import "core:terminal/ansi"
import "project:lib"
import "project:lib/errors"
import "project:lib/metaflac"
import "term"

extract_works_run :: proc(opts: Extract_Works_Options) -> ^errors.RT_Error {
	tracks_count := len(opts.overflow)

	if tracks_count == 0 {
		log.error("At least one file should be specified")
		return errors.new_error("at least one file should be specified")
	}

	arena: vmem.Arena
	arena_err := vmem.arena_init_growing(&arena)
	defer vmem.arena_destroy(&arena)
	if arena_err != .None do fmt.panicf("[Bug]: memory error: %v", arena_err)
	allocator := vmem.arena_allocator(&arena)
	files, m_err := make([]^metaflac.Flac_Metadata, tracks_count, allocator)
	if m_err != .None do fmt.panicf("[Bug]: memory error: %v", m_err)

	for path, idx in opts.overflow {
		meta, err := metaflac.load_metadata_from_file(path)
		if err != nil {
			return errors.new_error("extracting metadata from '%s': %s", path, lib.str_error(err))
		}
		files[idx] = meta
	}
	tracks, ok := lib.to_consecutive_tracks(files, allocator)
	if !ok do return errors.new_error("provided tracks are not consecutive")

	works := lib.identify_works_movements(tracks, opts.section, opts.add_roman_numerals, allocator)
	fmt.println()

	if len(works) == 0 {
		fmt.printfln("%s No work found", ansi.color("✓", ansi.FG_GREEN))
		return nil
	}

	for work in works {
		print_work(work)
		fmt.println()
	}

	all_works_option := []string{"Save all works", "Edit each work individually", "Cancel"}
	selected, s_ok := term.select_option(all_works_option)
	if !s_ok do return errors.new_error("Console output error")
	fmt.println()
	switch selected {
	case 0:
		// Save all works
		for &w in works {
			lib.apply_work(&w)
			for &m in w.movements {
				err := metaflac.save_metadata(m.track)
				if err != nil do return errors.new_error("saving file (%s): %s", m.track.path, lib.str_error(err))
			}
		}
		fmt.printfln("%s: All works saved successfully", ansi.color("Success", ansi.FG_GREEN))
		return nil
	case 1:
		// Edit each work individually
		builder := strings.builder_make(allocator)
		for &w in works {
			cancelled := run_select_on_single_work(&w, &builder) or_return
			if cancelled do break
		}
		fmt.println(strings.to_string(builder))
	case 2:
		// Cancel
		fmt.printfln("%s Operation cancelled", ansi.color("✓", ansi.FG_GREEN))
		return nil
	}

	return nil
}

// Displays save menu for a single work. Cancelled indicates whether the user
// requested to cancel all further works.
@(private = "file")
run_select_on_single_work :: proc(
	work: ^lib.Work,
	output_builder: ^strings.Builder,
) -> (
	cancelled: bool,
	e: ^errors.RT_Error,
) {
	log.info("Processing single work:", work.name)
	options := []string{"Save this work", "Skip this work (without saving)", "Cancel all"}

	print_work(work^)
	fmt.println()

	selected, ok := term.select_option(options)
	if !ok do return cancelled, errors.new_error("Console output error")

	switch selected {
	case 0:
		// Save this work
		lib.apply_work(work)
		for &m in work.movements {
			err := metaflac.save_metadata(m.track)
			if err != nil do return cancelled, errors.new_error("saving file (%s): %s", m.track.path, lib.str_error(err))
		}
		strings.write_string(output_builder, ansi.color("✓", ansi.FG_GREEN))
		strings.write_string(output_builder, " Work ")
		strings.write_string(output_builder, ansi.color(work.name, ansi.ITALIC))
		strings.write_string(output_builder, " saved\n")
	case 1:
		// Skip this work
		strings.write_string(output_builder, ansi.color("✓", ansi.FG_GREEN))
		strings.write_string(output_builder, " Work ")
		strings.write_string(output_builder, ansi.color(work.name, ansi.ITALIC))
		strings.write_string(output_builder, " ignored\n")
	case 2:
		strings.write_string(output_builder, ansi.color("✓", ansi.FG_GREEN))
		strings.write_string(output_builder, " Cancelling all further works\n")
		cancelled = true
	}

	return cancelled, nil
}

@(private = "file")
print_work :: proc(w: lib.Work) {
	work_prefix := fmt.aprintf("| %s ", ansi.color("*", ansi.FG_CYAN), allocator = context.temp_allocator)
	term.print_wrapped(w.name, work_prefix, prefix_width = 3)
	section: string

	for m, i in w.movements {
		m_section, ok := m.section.?
		if ok {
			if m_section != section {
				term.print_wrapped(m_section, "|>  ")
				section = m_section
			}
		}

		prefix := fmt.aprintf("|-> %d: ", i + 1, allocator = context.temp_allocator)
		term.print_wrapped(m.name, prefix)
	}
}
