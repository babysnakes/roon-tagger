package lib

import "core:fmt"
import "core:log"
import "core:mem"
import "core:mem/virtual"
import "core:slice"
import "core:strconv"
import "core:strings"
import "errors"
import "metaflac"

TAG_ALBUM :: "ALBUM"
TAG_ARTIST :: "ARTIST"
TAG_ALBUM_ARTIST :: "ALBUMARTIST"
TAG_COMPOSER :: "COMPOSER"
TAG_CONDUCTOR :: "CONDUCTOR"
TAG_IMPORTDATE :: "IMPORTDATE"
TAG_RELEASEDATE :: "ORIGINALRELEASEDATE"
TAG_PERSONNEL :: "PERSONNEL"
TAG_TITLE :: "TITLE"
TAG_YEAR :: "YEAR"
TAG_TRACK_NUMBER :: "TRACKNUMBER"
TAG_TRACK_TOTAL :: "TRACKTOTAL"
TAG_DISC_NUMBER :: "DISCNUMBER"
TAG_DISC_TOTAL :: "DISCTOTAL"
TAG_WORK :: "WORK"
TAG_MOVEMENT :: "PART"
TAG_SECTION :: "SECTION"

CREDITS_SEPARATOR :: " - "

split_multi_value :: proc(s: string, sep: string = ";", allocator: mem.Allocator) -> [dynamic]string {
	result := make([dynamic]string, allocator)
	s := s
	for str in strings.split_iterator(&s, sep) {
		append(&result, strings.clone(strings.trim_space(str), allocator))
	}

	return result
}

// Adds a specific `PERSONNEL` credit from the supplied `person` / `credit` if not already exists.
tags_add_credit :: proc(person, credit: string, meta: ^metaflac.Flac_Metadata) {
	allocator := virtual.arena_allocator(&meta.arena)
	credit_line, cl_err := strings.concatenate({person, CREDITS_SEPARATOR, credit}, allocator)
	if cl_err != .None do fmt.panicf("[Bug]: memory error: %v", cl_err)
	vc := metaflac.vorbis_comment(meta)

	if credits, ok := &vc.comments[TAG_PERSONNEL]; ok {
		if slice.contains(credits[:], credit_line) do return
		append(credits, credit_line)
	} else {
		new_credits, c_err := make([dynamic]string, allocator)
		if c_err != .None do fmt.panicf("[Bug]: memory error: %v", c_err)
		append(&new_credits, credit_line)
		vc.comments[TAG_PERSONNEL] = new_credits
	}

	log.debug("Added credit:", credit_line)
}

// Remove A SPECIFIC `PERSONNEL` credit from the supplied `person` / 'credit`, Errors if doesn't exist.
tags_del_credit :: proc(person, credit: string, meta: ^metaflac.Flac_Metadata) -> ^errors.RT_Error {
	credit_line, cl_err := strings.concatenate({person, CREDITS_SEPARATOR, credit})
	if cl_err != .None do fmt.panicf("[Bug]: memory error: %v", cl_err)
	defer delete(credit_line)
	return tags_del_credit_raw(credit_line, meta)
}

// Remove A SPECIFIC `PERSONNEL` credit that matches the supplied entry, Errors if doesn't exist.
tags_del_credit_raw :: proc(credit: string, meta: ^metaflac.Flac_Metadata) -> ^errors.RT_Error {
	vc := metaflac.vorbis_comment(meta)
	missing: bool

	if credits, ok := &vc.comments[TAG_PERSONNEL]; ok {
		i, _ := slice.linear_search(credits[:], credit)
		missing = i < 0
		if !missing {
			ordered_remove(credits, i)
			if len(credits) == 0 do delete_key(&vc.comments, TAG_PERSONNEL)
		}
	} else {
		missing = true
	}

	if missing do return errors.new_error("removing credit - could not find credit matching: '%s'", credit)

	return nil
}

// Set/Replace the tag to a single value. Sets the tag to _upper_case_ and trims the value.
//
// **Important**: It's the caller responsibility to have the value lifetime
// longer then the lifetime of the supplied `Flac_Metadata`
tags_set_tag :: proc(tag, value: string, meta: ^metaflac.Flac_Metadata) {
	allocator := virtual.arena_allocator(&meta.arena)
	vc := metaflac.vorbis_comment(meta)
	tag_name := strings.to_upper(tag, allocator)

	if tag_value, ok := &vc.comments[tag_name]; ok {
		clear(tag_value)
		append(tag_value, strings.trim_space(value))
	} else {
		new_value, err := make([dynamic]string, allocator)
		if err != .None do fmt.panicf("[Bug]: memory error: %v", err)
		append(&new_value, strings.trim_space(value))
		vc.comments[tag_name] = new_value
	}
}

// Deletes a tag completely from vorbis.
tags_del_tag :: proc(tag: string, meta: ^metaflac.Flac_Metadata) {
	vc := metaflac.vorbis_comment(meta)
	log.debug("Deleting tag:", tag)
	delete_key(&vc.comments, tag)
}

tags_set_int_tag :: proc(tag: string, value: int, meta: ^metaflac.Flac_Metadata) {
	allocator := virtual.arena_allocator(&meta.arena)
	new_value := strings.clone(fmt.tprint(value), allocator)
	tags_set_tag(tag, new_value, meta)
}

// Extracts the track, total_tracks, and disc number from the metadata.
// Returns '0' for every missing value.
// Returns `!ok` if value exists but not number.
get_track_ordering :: proc(meta: ^metaflac.Flac_Metadata) -> (track, total_tracks, disc: int, ok: bool) {
	log.debugf("Extracting ordering of track: %s", meta.path)
	vc := metaflac.vorbis_comment(meta)
	track = extract_num_tag(TAG_TRACK_NUMBER, vc) or_return
	total_tracks = extract_num_tag(TAG_TRACK_TOTAL, vc) or_return
	disc = extract_num_tag(TAG_DISC_NUMBER, vc) or_return
	ok = track >= 0 && total_tracks >= 0 && disc >= 0
	log.debug("track: ", track, ", total_tracks: ", total_tracks, ", disc: ", disc, ", ok: ", ok, sep = "")
	return
}

// Compare the ordering of 2 tracks. Track without specified track/disc is considered as track 0 and disc 0.
//
// Note: ignores invalid values, treats them as 0
cmp_track_ordering :: proc(track1, track2: ^metaflac.Flac_Metadata) -> slice.Ordering {
	tr1, _, disc1, ok1 := get_track_ordering(track1)
	if !ok1 do tr1, disc1 = 0, 0
	tr2, _, disc2, ok2 := get_track_ordering(track2)
	if !ok2 do tr2, disc2 = 0, 0

	if tr1 == tr2 && disc1 == disc2 do return slice.Ordering.Equal
	if disc1 == disc2 {
		if tr1 > tr2 do return .Greater
		if tr1 < tr2 do return .Less
		unreachable()
	} else {
		if disc1 > disc2 do return .Greater
		if disc1 < disc2 do return .Less
		unreachable()
	}
}

// Extracts a single numeric value from tag. Ignores other values if exists.
extract_num_tag :: proc(tag: string, vorbis: ^metaflac.Vorbis_Comment_Block) -> (val: int, ok: bool) {
	raw := vorbis.comments[tag]
	if len(raw) == 0 do return 0, true
	return strconv.parse_int(raw[0])
}

// Extracts a value which is assumed to be single string. Ignores other values if exists.
// Returns defined indicator
extract_single_value :: proc(tag: string, vorbis: ^metaflac.Vorbis_Comment_Block) -> (val: string, defined: bool) {
	values := vorbis.comments[tag] or_return
	if len(values) == 0 do return
	return values[0], true
}

// Returns all tag values as a single string merged by the provided `sep`.
tags_merge_multi_values :: proc(
	tag: string,
	vorbis: ^metaflac.Vorbis_Comment_Block,
	sep := ", ",
	allocator := context.allocator,
) -> (
	r: string,
	ok: bool,
) {
	values := vorbis.comments[tag] or_return
	result, err := strings.join(values[:], sep, allocator)
	if err != nil do fmt.panicf("[Bug]: memory error: %v", err)
	return result, true
}

// Converts the credits tag to a map with role (e.g. Vocals) as key. Returns
// empty map if no credits exist.
tags_credits_by_role :: proc(
	vc: ^metaflac.Vorbis_Comment_Block,
	allocator: mem.Allocator,
) -> (
	res: map[string][dynamic]string,
	ok: bool,
) {
	res = make(map[string][dynamic]string, allocator)
	raw_credits, c_ok := vc.comments[TAG_PERSONNEL]
	if !c_ok do return res, false

	for credit in raw_credits {
		idx := strings.index(credit, CREDITS_SEPARATOR)
		if idx < 1 || len(credit) < idx + len(CREDITS_SEPARATOR) {
			log.error("Bad credit format:", credit)
			return res, false
		}

		person := credit[:idx]
		role := credit[idx + len(CREDITS_SEPARATOR):]
		_, vals, new, err := map_entry(&res, role)
		if err != .None do fmt.panicf("[Bug]: memory error: %v", err)
		if new do vals^ = make([dynamic]string, allocator)
		append(vals, person)
	}

	return res, true
}
