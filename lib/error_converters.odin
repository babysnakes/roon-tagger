package lib

import "base:runtime"
import "core:fmt"
import "core:io"
import "core:log"
import "core:os"
import "dates"
import "metaflac"

// Convert an error to string.
str_error :: proc {
	str_metaflac_error,
	str_os_error,
	str_io_error,
	str_date_error,
}

str_metaflac_error :: proc(
	error: metaflac.Metaflac_Error,
	allocator := context.temp_allocator,
	loc := #caller_location,
) -> string {
	log.error("parsing error", error)

	switch err in error {
	case metaflac.Block_Error:
		return str_block_error(err, loc = loc)
	case metaflac.Flac_Error:
		return str_flack_error(err)
	case os.Error:
		return str_os_error(err)
	case io.Error:
		return str_io_error(err)

	}
	unreachable()
}

str_block_error :: proc(e: metaflac.Block_Error, loc := #caller_location) -> string {
	switch e {
	case .None:
		fmt.panicf("[BUG] running print_block_error on .None", loc = loc)
	case .Stream_Info_Parse_Error:
		return "error parsing stream info"
	case .Vorbis_Comment_Parse_Error:
		return "error parsing vorbis comment"
	}
	unreachable()
}

str_flack_error :: proc(error: metaflac.Flac_Error) -> string {
	switch error {
	case .Not_Flac:
		return "Not a Flac file"
	case .Stream_Info_Error:
		return "Stream info error"
	}
	unreachable()
}

str_os_error :: proc(error: os.Error, allocator := context.temp_allocator, loc := #caller_location) -> string {
	switch e in error {
	case runtime.Allocator_Error:
		fmt.panicf("[BUG] Memory error: %v", e, loc = loc)
	case os.General_Error:
		return fmt.aprintf("Os General Error: %v", e, allocator = allocator)
	case io.Error:
		return str_io_error(e, allocator)
	case os.Platform_Error:
		return fmt.aprintf("OS Platform Error: %v", e, allocator = allocator)
	}
	unreachable()
}

str_io_error :: proc(error: io.Error, allocator := context.temp_allocator) -> string {
	return fmt.aprintf("IO Error: %v", error, allocator = allocator)
}

str_os_platform_error :: proc(error: os.Platform_Error, allocator := context.temp_allocator) -> string {
	return fmt.aprintf("OS Platform Error: %v", error, allocator = allocator)
}

str_date_error :: proc(error: dates.Date_Error, allocator := context.temp_allocator) -> string {
	switch error {
	case .None:
		unreachable()
	case .Invalid_Year:
		return "Invalid year"
	case .Invalid_Month:
		return "Invalid month"
	case .Invalid_Day:
		return "Invalid month"
	case .Invalid_Hour, .Invalid_Minute, .Invalid_Second, .Invalid_Nano, .Invalid_Ordinal, .Invalid_Delta:
		return "Invalid time" // not really applicable in our case
	case .Invalid_Date_Format:
		return "Invalid date format"
	}

	unreachable()
}
