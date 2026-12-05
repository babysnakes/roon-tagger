package cli

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:io"
import "project:lib"

//  Convert errors to string (cli package). Note, all converters use temp_allocator by default.
str_error :: proc {
	str_unmarshal_error,
	str_marshal_error,
}

// Converts json unmarshal error to string. Note the default temporary allocator.
str_unmarshal_error :: proc(error: json.Unmarshal_Error, allocator := context.temp_allocator) -> string {
	switch e in error {
	case json.Error:
		return fmt.aprint("JSON error:", e, allocator = allocator)
	case json.Unmarshal_Data_Error:
		return fmt.aprint("Unmarshal Data Error:", e, allocator = allocator)
	case json.Unsupported_Type_Error:
		return fmt.aprintf("Unsupported Json Type (%v), token: (%v)", e.id, e.token)
	case json.Unknown_Field_Error:
		return fmt.aprintf("Unknown Field Error (%v), token: (%v), field: (%s)", e.id, e.token, e.field)
	}
	unreachable()
}

str_marshal_error :: proc(error: json.Marshal_Error, allocator := context.temp_allocator) -> string {
	switch e in error {
	case json.Marshal_Data_Error:
		return fmt.aprintf("Marshal Data Error: %v", e)
	case io.Error:
		return lib.str_error(e)
	case runtime.Allocator_Error:
		return lib.str_error(e)
	}
	unreachable()
}
