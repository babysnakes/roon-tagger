package cli

import "core:fmt"
import "core:mem"

@(private = "file")
track: mem.Tracking_Allocator

// Add tracking allocator to context.allocator. Assign the result to
// `context.allocator`. Cleans up after itself.
@(deferred_in = report_memory_leaks)
track_memory :: proc(verbose: bool) -> mem.Allocator {
	mem.tracking_allocator_init(&track, context.allocator)
	return mem.tracking_allocator(&track)
}

@(private = "file")
report_memory_leaks :: proc(verbose: bool) {
	defer mem.tracking_allocator_destroy(&track)
	if len(track.allocation_map) == 0 do return

	total: u32
	for _, entry in track.allocation_map do total += u32(entry.size)

	if !verbose do fmt.printfln("\n\n Memory leaks of %d bytes exists! Run with -v for details", total)
	if verbose do fmt.eprintfln("\n\nSee memory leaks below (total: %d bytes):", total)
	for _, entry in track.allocation_map {
		if verbose do fmt.eprintf("%v leaked %v bytes\n", entry.location, entry.size)
	}
}
