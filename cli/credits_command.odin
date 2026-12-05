package cli

import "core:fmt"
import "core:slice"
import "core:strings"
import "core:terminal/ansi"
import "project:lib"
import "project:lib/errors"
import "project:lib/metaflac"

credits_run :: proc(opts: Credits_Options) -> ^errors.RT_Error {
	if len(opts.overflow) == 0 {
		return errors.new_error("at least one file should be provided")
	}

	additions: int
	deletions: int

	roles := #load("../resources/roles.txt", string)
	lines: []string
	defer if len(lines) > 0 do delete(lines)

	if len(opts.add) > 0 && !opts.skip_validation {
		lines = strings.split_lines(roles)
	}

	for path, idx in opts.overflow {
		meta, err := metaflac.load_metadata_from_file(path)
		if err != nil do return errors.new_error("extracting metadata from '%s': %s", path, lib.str_error(err))
		defer metaflac.release_metadata(meta)

		// by now we assume that add/del input are formatted correctly, only trimming might be needed.
		for s in opts.add {
			parts, err1 := strings.split_n(s, ":", 2)
			if err1 != .None do fmt.panicf("[Bug]: memory error: %v", err1)
			defer delete(parts)
			roles, err2 := strings.split(parts[1], ",")
			if err1 != .None do fmt.panicf("[Bug]: memory error: %v", err2)
			defer delete(roles)
			for role in roles {
				t_role := strings.trim_space(role)
				if !opts.skip_validation {
					if !slice.contains(lines, t_role) {
						return errors.new_error(`role "%s" is not a valid role according to Roon's wiki`, role)
					}
				}
				lib.tags_add_credit(strings.trim_space(parts[0]), strings.trim_space(role), meta)
				if idx == 0 do additions += 1
			}
		}

		for s in opts.del {
			parts, err1 := strings.split_n(s, ":", 2)
			if err1 != .None do fmt.panicf("[Bug]: memory error: %v", err1)
			defer delete(parts)
			roles, err2 := strings.split(parts[1], ",")
			if err1 != .None do fmt.panicf("[Bug]: memory error: %v", err2)
			defer delete(roles)
			for role in roles {
				r_err := lib.tags_del_credit(strings.trim_space(parts[0]), strings.trim_space(role), meta)
				if r_err != nil do errors.add_context(r_err, "deleting credit")

				if idx == 0 do deletions += 1
			}
		}

		for s in opts.del_raw {
			err := lib.tags_del_credit_raw(s, meta)
			if err != nil do return errors.add_context(err, "deleting credit")

			if idx == 0 do deletions += 1
		}

		save_err := metaflac.save_metadata(meta)
		if save_err != nil {
			return errors.new_error("saving flac metadata '%s': %s", meta.path, lib.str_error(save_err))
		}
	}

	fmt.printfln(
		"%s: Successfully added %d %s and deleted %d %s",
		ansi.color("Success", ansi.FG_GREEN, context.temp_allocator),
		additions,
		lib.pluralize("credit", additions),
		deletions,
		lib.pluralize("credit", deletions),
	)

	return nil
}
