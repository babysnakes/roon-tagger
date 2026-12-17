package lib

import "core:fmt"
import "core:log"
import "core:mem"
import "core:strings"
import "project:lib/errors"
import "project:lib/metaflac"

Work :: struct {
	name:      string,
	movements: []Movement,
}

Movement :: struct {
	name:    string,
	section: Maybe(string),
	track:   ^metaflac.Flac_Metadata,
}

Movement_Builder :: struct {
	with_prefix:    string,
	without_prefix: string,
	prefix:         Prefix,
	section:        Maybe(string),
}

Prefix :: union #no_nil {
	No_Prefix,
	Roman_Prefix,
	Number_Prefix,
}

No_Prefix :: struct {}

Roman_Prefix :: struct {
	suffix: Dot_Or_Colon,
}

Number_Prefix :: struct {
	no_prefix: NO_P,
	suffix:    Dot_Or_Colon,
}

Dot_Or_Colon :: enum {
	None,
	Dot,
	Colon,
}

// the No or No. or No: prefix before numbers
NO_P :: enum {
	None,
	No,
	No_With_Dot,
}

@(private = "file")
Parser :: struct {
	input: string,
	pos:   int,
}

// Identifies all works (as classical music work/movement) in the provided
// consecutive tracks. Optionally search for `section` (this will fail if the section
// does not exist).
//
// An allocator is required, recommended Arena.
identify_works_movements :: proc(
	tracks: Consecutive_Tracks,
	with_section, add_romans: bool,
	allocator: mem.Allocator,
) -> []Work {
	Work_Builder :: struct {
		name:      string,
		movements: [dynamic]Track_Movement,
	}

	Track_Movement :: struct {
		track:    ^metaflac.Flac_Metadata,
		movement: Movement_Builder,
	}

	work_builders := make([dynamic]Work_Builder, allocator)
	current: ^Work_Builder

	for track in tracks {
		log.info("Identify work/movements for:", track.path)
		vorbis := metaflac.vorbis_comment(track)
		title := extract_single_value(TAG_TITLE, vorbis) or_continue
		work, movement, ok := work_movement_from_title(title, with_section, allocator)
		if !ok {
			log.debug("Work/movement identification failed for:", title)
			current = nil
			continue
		}

		// Works are separated either by non-work-movements tracks or by new work name.
		if current == nil || current.name != work {
			// Start a new work
			append(&work_builders, Work_Builder{name = work, movements = make([dynamic]Track_Movement, allocator)})
			current = &work_builders[len(work_builders) - 1]
		}

		tm := Track_Movement{track, movement}
		append(&current.movements, tm)
	}

	works := make([]Work, len(work_builders), allocator)
	works_loop: for wb, i in work_builders {
		base_mv := wb.movements[0].movement
		consistent := true
		for m in wb.movements {
			if !matching_movements(m.movement, base_mv) {
				log.debug("Inconsistent movement layout:", wb.name)
				consistent = false
			}
		}
		if consistent do log.debug("Consistent movement layout:", wb.name)

		w: Work
		w.movements = make([]Movement, len(wb.movements), allocator)
		w.name = wb.name

		for mt, idx in wb.movements {
			m: Movement
			m.track = mt.track
			m.section = mt.movement.section
			if consistent {
				builder := strings.builder_make(allocator)
				if add_romans {
					roman, ok := to_roman_numeral(idx + 1, allocator)
					if !ok do fmt.panicf("index out of range for roman numerals: %d", idx + 1)
					_, err := strings.write_string(&builder, roman)
					if err != .None do fmt.panicf("[Bug]: memory error: %v", err)
					_, err = strings.write_string(&builder, ". ")
					if err != .None do fmt.panicf("[Bug]: memory error: %v", err)
				}
				_, err := strings.write_string(&builder, mt.movement.without_prefix)
				if err != .None do fmt.panicf("[Bug]: memory error: %v", err)
				m.name = strings.to_string(builder)
			} else {
				m.name = mt.movement.with_prefix
			}
			w.movements[idx] = m
		}

		works[i] = w
	}

	return works
}

// extract work/movement from the title.
work_movement_from_title :: proc(
	title: string,
	with_section := false,
	allocator: mem.Allocator,
) -> (
	work: string,
	mv: Movement_Builder,
	ok: bool,
) {
	parts, a_err := strings.split_n(title, ":", 2, allocator = allocator)
	if a_err != .None do fmt.panicf("[Bug]: memory error: %v", a_err)
	if len(parts) < 2 do return work, mv, false

	work = strings.trim_space(parts[0])
	mv_section := strings.trim_space(parts[1])

	if with_section {
		mv_parts, m_err := strings.split_n(mv_section, ":", 2, allocator = allocator)
		if m_err != .None do fmt.panicf("[Bug]: memory error: %v", m_err)
		if len(mv_parts) < 2 do return work, mv, false

		mv.section = strings.trim_space(mv_parts[0])
		mv_section = strings.trim_space(mv_parts[1])
	}

	mv.with_prefix = strings.trim_space(mv_section)
	p := Parser {
		input = mv_section,
		pos   = 0,
	}
	if rp, r_ok := attempt_roman_prefix(&p); r_ok {
		log.debug("found roman prefix for:", p.input)
		mv.prefix = rp
	} else if np, n_ok := attempt_number_prefix(&p); n_ok {
		log.debug("found number prefix for:", p.input)
		mv.prefix = np
	} else {
		mv.prefix = No_Prefix{}
	}
	mv.without_prefix = strings.trim_space(p.input[p.pos:])

	return work, mv, true
}

// Save the work/movement metadata
apply_work :: proc(work: ^Work) -> ^errors.RT_Error {
	for m in work.movements {
		log.info("Saving work: '", work.name, "' to ", m.track.path, sep = "")
		tags_set_tag(TAG_WORK, work.name, m.track)
		tags_set_tag(TAG_MOVEMENT, m.name, m.track)
		section, s_ok := m.section.?
		if s_ok {
			tags_set_tag(TAG_SECTION, section, m.track)
		} else {
			tags_del_tag(TAG_SECTION, m.track)
		}
	}

	return nil
}

@(private = "file")
// Attempt to extract roman prefix. Assumes trimmed input.
attempt_roman_prefix :: proc(p: ^Parser) -> (r: Roman_Prefix, ok: bool) {
	log.debug("Attempting roman prefix for:", p.input)
	start := p.pos
	no_match: bool
	defer if no_match do p.pos = start

	roman_start := p.pos
	for p.pos < len(p.input) && is_roman(p.input[p.pos]) {
		p.pos += 1
	}
	if p.pos == roman_start {
		no_match = true
		return r, false
	}

	r.suffix = parse_dot_or_colon(p)
	spaces := skip_spaces(p)
	if spaces < 1 {
		no_match = true
		return r, false
	}

	return r, true
}

@(private = "file")
attempt_number_prefix :: proc(p: ^Parser) -> (Number_Prefix, bool) {
	log.debug("Attempting number prefix for:", p.input)
	r: Number_Prefix
	start := p.pos
	no_match: bool
	defer if no_match do p.pos = start

	r.no_prefix = parse_NO(p)

	digit_start := p.pos
	for p.pos < len(p.input) && is_digit(p.input[p.pos]) {
		p.pos += 1
	}
	if p.pos == digit_start {
		no_match = true
		return r, false
	}

	r.suffix = parse_dot_or_colon(p)
	if r.suffix == .None {
		no_match = true
		return r, false
	}

	if spaces := skip_spaces(p); spaces < 1 {
		no_match = true
		return r, false
	}

	return r, true
}

@(private = "file")
matching_movements :: proc(this, other: Movement_Builder) -> bool {
	_, this_ok := this.section.?
	_, other_ok := other.section.?
	return this_ok == other_ok && this.prefix == other.prefix
}

@(private = "file")
parse_NO :: proc(p: ^Parser) -> NO_P {
	if len(p.input) - p.pos < 2 {
		return .None
	}

	start := p.pos
	no_match: bool
	defer if no_match do p.pos = start
	r: NO_P

	no := p.input[p.pos:p.pos + 2]
	if strings.to_lower(no, context.temp_allocator) != "no" {
		no_match = true
		return .None
	}
	p.pos += 2
	r = .No

	if p.input[p.pos] == '.' {
		r = .No_With_Dot
		p.pos += 1
	}

	spaces := skip_spaces(p)
	if spaces < 1 {
		no_match = true
		return .None
	}

	return r
}

@(private = "file")
parse_dot_or_colon :: proc(p: ^Parser) -> Dot_Or_Colon {
	if p.pos >= len(p.input) do return .None

	switch p.input[p.pos] {
	case ':':
		p.pos += 1
		return .Colon
	case '.':
		p.pos += 1
		return .Dot
	}
	return .None
}

@(private = "file")
skip_spaces :: proc(p: ^Parser) -> int {
	start := p.pos
	for p.pos < len(p.input) && is_space(p.input[p.pos]) {
		p.pos += 1
	}
	return p.pos - start
}

@(private = "file")
is_roman :: proc(c: byte) -> bool {
	switch c {
	case 'i', 'v', 'x', 'I', 'V', 'X':
		return true
	}
	return false
}

@(private = "file")
is_space :: proc(c: byte) -> bool {
	switch c {
	case ' ', '\t', '\n', '\r':
		return true
	}
	return false
}

@(private = "file")
is_digit :: proc(c: byte) -> bool {
	return c >= '1' && c <= '9'
}
