#+build linux, darwin
package term

import "core:sys/posix"

@(private = "file")
original_termios: posix.termios

// Turns off line buffering, echo and Ctrl+C signals so single key
// presses can be read.
@(private)
enable_raw_mode :: proc() -> bool {
	if posix.tcgetattr(posix.STDIN_FILENO, &original_termios) != .OK {
		return false
	}
	raw := original_termios
	raw.c_lflag -= {.ICANON, .ECHO, .ISIG}
	raw.c_cc[.VMIN] = 1
	raw.c_cc[.VTIME] = 0
	return posix.tcsetattr(posix.STDIN_FILENO, .TCSANOW, &raw) == .OK
}

@(private)
disable_raw_mode :: proc() {
	posix.tcsetattr(posix.STDIN_FILENO, .TCSANOW, &original_termios)
}

@(private)
read_byte :: proc() -> (b: u8, ok: bool) {
	n := posix.read(posix.STDIN_FILENO, &b, 1)
	return b, n == 1
}
