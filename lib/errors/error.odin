package errors

import "core:fmt"
import "core:log"
import "core:mem/virtual"
import "core:strings"

// Error as string description with memory management. Needs to be released.
// This should be used on errors going to print error and end the program. It
// makes less sense to use it for holding and manipulating errors.
RT_Error :: struct {
	arena: virtual.Arena,
	error: string,
}

// Create a new `RT_Error` with the provided string format. Also create error
// log from the caller location.
new_error :: proc(format: string, args: ..any, loc := #caller_location) -> ^RT_Error {
	error, m_err := virtual.arena_growing_bootstrap_new(RT_Error, "arena")
	if m_err != .None do fmt.panicf("[BUG] Memory Error: %v", m_err)
	allocator := virtual.arena_allocator(&error.arena)
	error.error = fmt.aprintf(format, ..args, allocator = allocator)
	log.error(error.error, location = loc)
	return error
}

// Prepends the error with the provided context using the a separator. Panics if
// called with nil error.
add_context :: proc(error: ^RT_Error, format: string, args: ..any, sep := ": ", loc := #caller_location) -> ^RT_Error {
	if error == nil do fmt.panicf("[BUG] Calling add_context on nil error", loc = loc)

	allocator := virtual.arena_allocator(&error.arena)
	b := strings.builder_make(allocator)
	fmt.sbprintf(&b, format, ..args)
	strings.write_string(&b, sep)
	strings.write_string(&b, error.error)
	error.error = strings.to_string(b)
	log.error("with context:", error.error, location = loc)
	return error
}

// clears the error's memory.
release_error :: proc(error: ^RT_Error) {
	if error == nil do return
	arena := error.arena
	virtual.arena_destroy(&arena)
}
