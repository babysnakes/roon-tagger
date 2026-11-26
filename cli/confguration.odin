package cli

import "core:encoding/json"
import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "project:lib"
import "project:lib/errors"

CLI_CONFIG_FILE_NAME_V1 :: "cli_config_v1.json"

Cli_Config_V1 :: struct {
	editor: Maybe([]string),
}

// Load the config file from within the specified directory. Normalizes the config.
// Returns default config if not exists.
//
// This function allocates temporary data to the `temp_allocator`, it's
// advisable to free it after.
load_config :: proc(
	config_dir: string,
	allocator: mem.Allocator = context.allocator,
) -> (
	config: Cli_Config_V1,
	err: ^errors.RT_Error,
) {
	config_file, p_err := filepath.join({config_dir, CLI_CONFIG_FILE_NAME_V1}, context.temp_allocator)
	if p_err != .None do fmt.panicf("[Bug]: memory error: %v", p_err)
	if !os.exists(config_file) do return
	data, d_err := os.read_entire_file(config_file, context.temp_allocator)
	if d_err != nil do return config, errors.new_error("reading config file: %v", lib.str_error(d_err))

	j_err := json.unmarshal(data, &config, allocator = allocator)
	if j_err != nil do return config, errors.new_error("parsing config file: %v", str_error(j_err))
	_normalize_config(&config)
	return
}

// Saves the config into the specified directory. Normalizes the config.
//
// This function allocates temporary data to the `temp_allocator`, it's
// advisable to free it after.
save_config :: proc(config: ^Cli_Config_V1, config_dir: string) -> (err: ^errors.RT_Error) {
	config_file, p_err := filepath.join({config_dir, CLI_CONFIG_FILE_NAME_V1}, context.temp_allocator)
	if p_err != .None do fmt.panicf("[Bug]: memory error: %v", p_err)
	_normalize_config(config)

	if os.exists(config_file) {
		log.info("Creating a backup of existing config")
		bak_file := strings.concatenate({config_file, ".bak"}, context.temp_allocator)
		err := os.copy_file(bak_file, config_file)
		if err != nil do return errors.new_error("creating backup file: %s", lib.str_error(err))
	}

	if !os.exists(config_dir) {
		log.debug("creating config directory:", config_dir)
		err := os.make_directory_all(config_dir)
		if err != nil do return errors.new_error("creating config directory: %s", lib.str_error(err))
	}

	json_data, j_err := json.marshal(config^, {pretty = true}, context.temp_allocator)
	if j_err != nil {
		return errors.new_error("marshaling config: %s", str_marshal_error(j_err))
	}
	s_err := os.write_entire_file(config_file, json_data)
	if s_err != nil do return errors.new_error("saving config file: %s", lib.str_error(s_err))
	return nil
}

// Extracts the user config directory (cross platform) based on dev/release mode.
//
// Note: Uses `context.temp_allocator`
get_config_dir :: proc() -> (result: string, err: ^errors.RT_Error) {
	// TODO (haim) consider making it more explicit
	config_dir_name := "roon-tagger"
	when ODIN_DEBUG {
		config_dir_name = "roon-tagger-dev"
	}

	user_config_dir, u_err := os.user_config_dir(context.temp_allocator)
	if u_err != nil do return result, errors.new_error("extracting user config: %s", lib.str_error(u_err))
	config_dir, d_err := filepath.join({user_config_dir, config_dir_name}, context.temp_allocator)
	if d_err != .None do fmt.panicf("[Bug]: memory error: %v", d_err)
	return config_dir, nil
}

@(private = "file")
_normalize_config :: proc(conf: ^Cli_Config_V1) {
	editor, defined := conf.editor.?
	if defined && len(editor) == 0 do conf.editor = nil
}
