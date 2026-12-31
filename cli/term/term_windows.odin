#+build windows
package term

import win "core:sys/windows"

@(private = "file")
original_in_mode: win.DWORD
@(private = "file")
original_out_mode: win.DWORD

// Fixes displaying UTF-8 characters in console on windows.
windows_display_utf8_correctly :: proc() {
	win.SetConsoleOutputCP(.UTF8)
}

// Reads keys one at a time as VT sequences (so arrows arrive as ESC [ A)
// and lets the console interpret the ANSI escape codes we print.
@(private)
enable_raw_mode :: proc() -> bool {
	stdin := win.GetStdHandle(win.STD_INPUT_HANDLE)
	stdout := win.GetStdHandle(win.STD_OUTPUT_HANDLE)
	if !win.GetConsoleMode(stdin, &original_in_mode) {
		return false
	}
	win.GetConsoleMode(stdout, &original_out_mode)

	in_mode := original_in_mode
	in_mode &~= win.ENABLE_LINE_INPUT | win.ENABLE_ECHO_INPUT | win.ENABLE_PROCESSED_INPUT
	in_mode |= win.ENABLE_VIRTUAL_TERMINAL_INPUT
	win.SetConsoleMode(stdout, original_out_mode | win.ENABLE_VIRTUAL_TERMINAL_PROCESSING)
	return bool(win.SetConsoleMode(stdin, in_mode))
}

@(private)
disable_raw_mode :: proc() {
	win.SetConsoleMode(win.GetStdHandle(win.STD_INPUT_HANDLE), original_in_mode)
	win.SetConsoleMode(win.GetStdHandle(win.STD_OUTPUT_HANDLE), original_out_mode)
}

@(private)
read_byte :: proc() -> (b: u8, ok: bool) {
	n: win.DWORD
	if !win.ReadFile(win.GetStdHandle(win.STD_INPUT_HANDLE), &b, 1, &n, nil) {
		return 0, false
	}
	return b, n == 1
}
