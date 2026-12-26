package term

import "core:fmt"
import "core:log"
import "core:strings"
import "core:terminal"
import "core:terminal/ansi"
import "core:unicode/utf8"

// Escape sequences
HIGHLIGHT :: ansi.CSI + ansi.BOLD + ";" + ansi.FG_BLUE + ansi.SGR // bold bright green
RESET :: ansi.CSI + ansi.RESET + ansi.SGR
CLEAR_LINE :: ansi.CSI + "2" + ansi.EL
HIDE_CURSOR :: ansi.CSI + ansi.DECTCEM_HIDE
SHOW_CURSOR :: ansi.CSI + ansi.DECTCEM_SHOW
BOLD_ON :: ansi.CSI + ansi.BOLD + ansi.SGR
BOLD_OFF :: ansi.CSI + ansi.NO_BOLD_FAINT + ansi.SGR

Key :: enum {
	None,
	Up,
	Down,
	Enter,
	Cancel,
}

// Prints the provided text with the provided prefix. If the needs to wrap, it
// aligns correctly after the prefix width.
//
// Notes:
// - The prefix should include any space or other separator before printing the
//   text.
// - Non-printing characters will cause bad formatting. If ANSI codes are added
//   to the prefix, the `prefix_width` must be specified as the actual (without
//   non-printing characters) width in *bytes*.
// - The provided `terminal_width` is only used if the actual width could not be
//   identified.
// - Can panic if the terminal is ridiculously narrow (e.g. 20 characters width)
print_wrapped :: proc(text, prefix: string, terminal_width := 80, prefix_width: Maybe(int) = nil) {
	t_width, _, ok := terminal.get_terminal_size()
	if !ok do t_width = terminal_width
	start_on_next_line := false // not enough space to nicely print
	indent := utf8.rune_count_in_string(prefix)
	pw, pw_ok := prefix_width.?
	if pw_ok do indent = pw
	avail := (t_width - indent)
	if avail < 20 {
		avail = t_width - 10
		start_on_next_line = true
		ensure(avail > 15, "Terminal two narrow to pretty print")
	}

	fmt.print(prefix)
	if start_on_next_line do new_line(indent)

	col := 0
	rest := text
	for word in strings.fields_iterator(&rest) {
		w := word
		w_len := utf8.rune_count_in_string(w)

		if col > 0 {
			if col + 1 + w_len <= avail {
				fmt.print(" ")
				col += 1
			} else {
				new_line(indent)
				col = 0
			}
		}

		for w_len > avail - col {
			cut := byte_offset_of_rune(w, avail - col)
			fmt.print(w[:cut])
			new_line(indent)
			col = 0
			w = w[cut:]
			w_len = utf8.rune_count(w)
		}
		fmt.print(w)
		col += w_len
	}

	fmt.println()
}

// A widget that draws the provided options with the optional initial selected
// option, and let the user use _up/down/j/k_ to move between the options and
// _Enter_ to select. Returns the selected index and success indicator.
select_option :: proc(options: []string, initial_selected := 0) -> (index: int, ok: bool) {
	if len(options) == 0 {
		return -1, false
	}
	if !enable_raw_mode() {
		return -1, false // stdin is not a terminal
	}
	defer disable_raw_mode()

	fmt.print(HIDE_CURSOR)
	defer fmt.print(SHOW_CURSOR)

	selected := initial_selected
	draw_options(options, selected)
	defer fmt.printf(ansi.CSI + "%d" + ansi.CUU + "\r" + ansi.CSI + ansi.ED, len(options))

	for {
		switch read_key() {
		case .Up:
			selected = (selected - 1 + len(options)) % len(options)
		case .Down:
			selected = (selected + 1) % len(options)
		case .Enter:
			return selected, true
		case .Cancel:
			return -1, false
		case .None:
			continue
		}
		// Move the cursor back up to the first option and redraw.
		fmt.printf(ansi.CSI + "%d" + ansi.CUU, len(options))
		draw_options(options, selected)
	}
}

// Prints the provided string but truncate it to specified size.
//
// Note: this function does not handle correctly non-printing characters (e.g.
// ansi escape codes). You can supply optional length of text without these
// characters.
print_truncated :: proc(text: string, max: int, text_length: Maybe(int) = nil) {
	tl, ok := text_length.?
	if !ok do tl = len(text)
	if max >= tl {
		fmt.print(text)
	} else {
		fmt.print(text[:max - 3])
		fmt.print("...")
	}
}

// Wraps the provided text with escape characters to be printed as bold in terminal.
bold :: proc(text: string, allocator := context.allocator) -> string {
	return fmt.aprintf(BOLD_ON + "%s" + BOLD_OFF, text, allocator = allocator)
}

// Prints the provided paragraph treating white spaces (including single newline)
// as single space. For actual newline enter `\n\n`.
print_paragraphs :: proc(text: string) {
	newline_sep := "\n\n"
	rest := text

	for par in strings.split_iterator(&rest, newline_sep) {
		// if len(strings.trim_space(par)) == 0 do continue // in case of extra newlines
		// Note: this assumes print_wrapped does not add spaces by default!
		print_wrapped(par, "")
	}
}

// Construct a bold prefix with bold text and wrapping spaces (to fill out width).
indented_bold_prefix :: proc(s: string, gap_before, width: int, allocator := context.temp_allocator) -> string {
	gap_after := width - (len(s) + gap_before)
	gap_after = max(gap_after, 0)
	s_before, err1 := strings.repeat(" ", gap_before, allocator)
	if err1 != nil do fmt.panicf("[Bug]: memory error: %v", err1)
	s_after, err2 := strings.repeat(" ", gap_after, allocator)
	if err2 != .None do fmt.panicf("[Bug]: memory error: %v", err2)
	return fmt.aprint(s_before, bold(s, allocator), s_after, sep = "", allocator = allocator)
}

// Get the byte index for roon `n` - for multi-bytes characters.
@(private = "file")
byte_offset_of_rune :: proc(s: string, n: int) -> int {
	count := 0
	for _, i in s {
		if count == n {
			return i
		}
		count += 1
	}
	return len(s)
}

@(private = "file")
new_line :: proc(indent: int) {
	fmt.print("\n")
	for _ in 0 ..< indent {
		fmt.print(" ")
	}
}

// Draw the options with marker for selected option
@(private = "file")
draw_options :: proc(options: []string, selected: int) {
	for option, i in options {
		fmt.print("\r" + CLEAR_LINE)
		if i == selected {
			fmt.printf(HIGHLIGHT + "> %s" + RESET + "\n", option)
		} else {
			fmt.printf("  %s\n", option)
		}
	}
}

// Arrow keys arrive as ESC [ A / ESC [ B (or ESC O A / ESC O B).
@(private = "file")
read_key :: proc() -> Key {
	b, ok := read_byte()
	if !ok {
		log.debug("read_byte failed")
		return .Cancel
	}
	switch b {
	case '\r', '\n':
		return .Enter
	case 'j':
		return .Down
	case 'k':
		return .Up
	case 3:
		// Ctrl+C
		log.debug("Ctrl-C was pressed")
		return .Cancel
	case 0x1b:
		// ESC
		b1, ok1 := read_byte()
		if !ok1 || (b1 != '[' && b1 != 'O') {
			return .None
		}
		b2, ok2 := read_byte()
		if !ok2 {
			return .None
		}
		switch b2 {
		case 'A':
			return .Up
		case 'B':
			return .Down
		}
	}
	return .None
}
