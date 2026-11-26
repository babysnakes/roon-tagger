package cli

import "core:fmt"
import "core:path/filepath"
import "project:lib"
import "project:lib/errors"
import "project:lib/metaflac"

view_flac :: proc(path: string) -> ^errors.RT_Error {
	full_path, path_err := filepath.abs(path)
	if path_err != nil do return errors.new_error("parsing path (%s) %v", path, lib.str_error(path_err))
	defer delete(full_path)

	fmt.printfln("parsing file: %s", full_path)
	meta, err := metaflac.load_metadata_from_file(full_path)
	defer metaflac.release_metadata(meta)
	if err != nil {
		return errors.new_error("loading metadata from %s: %s", meta.path, lib.str_error(err))
	}

	fmt.printfln("Total metadata size: %d bytes", meta.length)
	fmt.println("\nBlocks:")
	for b in meta.blocks {
		metaflac.print_block(b)
		fmt.println("")
	}

	return nil
}
