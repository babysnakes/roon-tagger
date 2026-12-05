#+private file

package cli

import "core:fmt"
import "core:log"
import "core:os"
import "core:path/filepath"
import "core:slice"
import "core:strings"
import "core:terminal/ansi"
import "project:lib"
import "project:lib/errors"
import "project:lib/metaflac"

MAX_FILES :: 100
TITLES_FILE_NAME :: "titles.tmp"

@(private)
edit_titles_run :: proc(opts: Edit_Titles_Options) -> ^errors.RT_Error {
	editor_defined := len(opts.editor) > 0
	requested_editor: []string
	if editor_defined do requested_editor = extract_editor(opts.editor)
	files_count := len(opts.overflow)
	buf_files: [MAX_FILES]^metaflac.Flac_Metadata
	buf_titles: [MAX_FILES]string


	if files_count == 0 {
		log.error("At least one file should be specified")
		return errors.new_error("at least one file should be specified")
	}
	if opts.wait && editor_defined {
		return errors.new_error("--editor and --wait are mutually exclusive")
	}
	if files_count > MAX_FILES {
		return errors.new_error("too many flac files specified (%d), limit is: %d", files_count, MAX_FILES)
	}

	config_dir := get_config_dir() or_return
	config, c_err := load_config(config_dir, context.temp_allocator)
	if c_err != nil do return errors.add_context(c_err, "loading config")
	editor, config_editor_defined := config.editor.?
	files := buf_files[:files_count]
	titles := buf_titles[:files_count]

	for path, idx in opts.overflow {
		meta, err := metaflac.load_metadata_from_file(path)
		if err != nil {
			return errors.new_error("extracting metadata from '%s': %s", path, lib.str_error(err))
		}
		files[idx] = meta
	}
	tracks, ok := lib.to_consecutive_tracks(files, context.temp_allocator)
	if !ok do return errors.new_error("provided tracks are not consecutive")
	defer for f in tracks {
		metaflac.release_metadata(f)
	}

	for m, idx in tracks {
		vorbis := metaflac.vorbis_comment(m)
		title, title_defined := lib.extract_single_value(lib.TAG_TITLE, vorbis)
		if !title_defined do return errors.new_error("track '%s' has no title", m.path)
		titles[idx] = title
	}

	titles_str := strings.join(titles, "\n")
	defer delete(titles_str)
	write_titles(transmute([]byte)titles_str) or_return
	defer {
		d_err := os.remove(TITLES_FILE_NAME)
		if d_err != nil do fmt.panicf("deleting temporary titles file: %v", d_err)
	}

	switch {
	case opts.wait:
		log.debug("Running with `wait` requested")
		err := run_with_wait()
		if err != nil do return errors.add_context(err, "running with wait")
	case editor_defined:
		log.debug("Running with `editor` requested")
		err := run_with_cmd(requested_editor)
		if err != nil do return errors.add_context(err, "running with editor")
	case config_editor_defined:
		log.debug("Running with `editor` by default (editor is defined in config)")
		err := run_with_cmd(editor)
		if err != nil do return errors.add_context(err, "running with editor")
	case:
		fmt.println("Running with `wait` as no editor defined")
		err := run_with_wait()
		if err != nil do return errors.add_context(err, "running with wait")
	}

	new_titles := read_titles() or_return

	if slice.equal(titles, new_titles) {
		fmt.printfln("\n%s: No change Required", ansi.color("Success", ansi.FG_GREEN, context.temp_allocator))
		return nil
	}

	if len(titles) != len(new_titles) {
		return errors.new_error("number of titles doesn't match (expected %d, got %d)", len(titles), len(new_titles))
	}

	for nt, idx in new_titles {
		if nt != titles[idx] {
			meta := tracks[idx]
			log.debug("Updating modified title in '", meta.path, "' to '", nt, "'", sep = "")
			lib.tags_set_tag(lib.TAG_TITLE, nt, meta)
			err := metaflac.save_metadata(meta)
			if err != nil do return errors.new_error("saving file (%s): %s", meta.path, lib.str_error(err))
		}
	}

	fmt.printfln("\n%s: Updated titles", ansi.color("Success", ansi.FG_GREEN, context.temp_allocator))
	return nil
}

// Writes the provided contents to TITLES_FILE_NAME. Fails if already exists.
write_titles :: proc(contents: []byte) -> ^errors.RT_Error {
	permissions := os.Permissions_Read_All + {.Write_User}
	f, err := os.open(TITLES_FILE_NAME, {.Write, .Create, .Excl}, permissions)
	if err != nil {
		return errors.new_error("creating temporary titles file (%s): %s", TITLES_FILE_NAME, lib.str_error(err))
	}
	defer os.close(f)
	_, err = os.write(f, contents)
	if err != nil {
		return errors.new_error("writing to temporary titles file (%s): %s", TITLES_FILE_NAME, lib.str_error(err))
	}

	return nil
}

read_titles :: proc() -> (result: []string, err: ^errors.RT_Error) {
	data, r_err := os.read_entire_file(TITLES_FILE_NAME, context.temp_allocator)
	if r_err != nil do return result, errors.new_error("reading titles file: %s", lib.str_error(r_err))
	s := string(data)
	s = strings.trim_right_space(s)
	s = strings.trim_suffix(s, "\n")
	s = strings.trim_suffix(s, "\r\n")
	result = strings.split(s, "\n", context.temp_allocator)
	for &t in result {
		t = strings.trim_suffix(t, "\r") // if external editor converted to '\r\n'
		t = strings.trim_space(t)
	}
	return
}

run_with_wait :: proc() -> ^errors.RT_Error {
	path, err := filepath.abs(TITLES_FILE_NAME, context.temp_allocator)
	if err != nil do fmt.panicf("converting to absolute path: %v", err)
	fmt.printfln(
		"%s: Edit titles file %s in an external application and press ENTER once done to continue",
		ansi.color("Continue:", ansi.FG_BLUE, context.temp_allocator),
		path,
	)

	buf: [1]byte
	_, r_err := os.read(os.stdin, buf[:])
	if r_err != nil do return errors.new_error("reading ENTER: %s", lib.str_error(r_err))
	return nil
}

run_with_cmd :: proc(cmd: []string) -> ^errors.RT_Error {
	file_slice := []string{TITLES_FILE_NAME}
	full_cmd := slice.concatenate([][]string{cmd, file_slice})
	defer delete(full_cmd)
	process, err := os.process_start({command = full_cmd, stdin = os.stdin, stdout = os.stdout, stderr = os.stderr})
	if err != nil do return errors.new_error("failed to start cmd: %s", lib.str_error(err))
	state, wait_err := os.process_wait(process)
	if wait_err != nil do return errors.new_error("wait failed: %s", lib.str_error(wait_err))
	if state.exit_code != 0 do return errors.new_error("editor exited with non-zero exit code: %d", state.exit_code)
	_ = os.process_terminate(process)
	return nil
}
