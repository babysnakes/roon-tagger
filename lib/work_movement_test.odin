#+test
package lib

import "core:log"
import "core:testing"
import "metaflac"
import "project:lib"

extract_from_title_input := []struct {
	input:          string,
	work:           string,
	section:        string,
	without_prefix: string,
	with_prefix:    string,
	prefix:         Prefix,
} {
	{
		input = "The Work: II: The title",
		work = "The Work",
		without_prefix = "The title",
		with_prefix = "II: The title",
		prefix = Roman_Prefix{suffix = .Colon},
	},
	{
		input = "The Work: II The title",
		work = "The Work",
		without_prefix = "The title",
		with_prefix = "II The title",
		prefix = Roman_Prefix{suffix = .None},
	},
	{
		input = "The Work: IIThe title",
		work = "The Work",
		without_prefix = "IIThe title",
		with_prefix = "IIThe title",
		prefix = No_Prefix{},
	},
	{
		input = "The Work: no index title",
		work = "The Work",
		without_prefix = "no index title",
		with_prefix = "no index title",
		prefix = No_Prefix{},
	},
	{
		input = "The Work: 2 digit as first char in title",
		work = "The Work",
		without_prefix = "2 digit as first char in title",
		with_prefix = "2 digit as first char in title",
		prefix = No_Prefix{},
	},
	{
		input = "The Work: 2. digit as index",
		work = "The Work",
		without_prefix = "digit as index",
		with_prefix = "2. digit as index",
		prefix = Number_Prefix{suffix = .Dot},
	},
	{
		input = "The Work: No. 2. digit as index",
		work = "The Work",
		without_prefix = "digit as index",
		with_prefix = "No. 2. digit as index",
		prefix = Number_Prefix{no_prefix = .No_With_Dot, suffix = .Dot},
	},
	{
		input = "The Work: No 2. digit as index",
		work = "The Work",
		without_prefix = "digit as index",
		with_prefix = "No 2. digit as index",
		prefix = Number_Prefix{no_prefix = .No, suffix = .Dot},
	},
	// partial prefixes should not fail the parsing
	{
		input = "The Work: 1I title one",
		work = "The Work",
		without_prefix = "1I title one",
		with_prefix = "1I title one",
		prefix = No_Prefix{},
	},
	{
		input = "The Work: I1 title one",
		work = "The Work",
		without_prefix = "I1 title one",
		with_prefix = "I1 title one",
		prefix = No_Prefix{},
	},
}

extract_from_title_input_with_section := []struct {
	input:   string,
	work:    string,
	section: string,
	prefix:  Prefix,
} {
	{
		input = "The Work: The Section: II: The title",
		work = "The Work",
		section = "The Section",
		prefix = Roman_Prefix{suffix = .Colon},
	},
}

@(test)
t_work_movement_from_title_should_behave_correctly :: proc(t: ^testing.T) {
	for sample in extract_from_title_input {
		log.info("testing input:", sample.input)
		work, mv, ok := work_movement_from_title(sample.input, false, context.temp_allocator)
		testing.expect(t, ok, "parsing should succeed")
		testing.expect_value(t, work, sample.work)
		testing.expect_value(t, mv.prefix, sample.prefix)
		testing.expect_value(t, mv.with_prefix, sample.with_prefix)
		testing.expect_value(t, mv.without_prefix, sample.without_prefix)
	}
}

@(test)
t_work_moment_from_title_should_parse_section_correctly :: proc(t: ^testing.T) {
	for sample in extract_from_title_input_with_section {
		work, mv, ok := work_movement_from_title(sample.input, true, context.temp_allocator)
		testing.expect(t, ok, "parsing should succeed")
		testing.expect_value(t, mv.section, sample.section)
		testing.expect_value(t, work, sample.work)
		testing.expect_value(t, mv.prefix, sample.prefix)
	}
}

@(test)
t_identify_work_movements_with_prefix_success :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)
	track1 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track1)
	track2 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track2)
	track3 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track3)
	track4 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track4)
	track5 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track5)

	set_ordering_for_track(1, 3, 1, track1)
	set_title(track1, "The Work: No 1. The first movement")
	set_ordering_for_track(2, 3, 1, track2)
	set_title(track2, "The Work: No 2. The second movement")
	set_ordering_for_track(3, 3, 1, track3)
	set_title(track3, "A new work: i. Single movement work")
	set_ordering_for_track(1, 5, 2, track4)
	set_title(track4, "Yet another work: I Another title 1")
	set_ordering_for_track(2, 5, 2, track5)
	set_title(track5, "Yet another work: II Another title 2")

	tracks: []^metaflac.Flac_Metadata = {track1, track2, track3, track4, track5}
	consecutive, ok := to_consecutive_tracks(tracks, context.temp_allocator)
	ensure(ok, "not consecutive")
	works := identify_works_movements(consecutive, false, false, context.temp_allocator)

	testing.expect(t, len(works) == 3, "non-matching number of works")
	w1 := works[0]
	testing.expect_value(t, w1.name, "The Work")
	testing.expect(t, len(w1.movements) == 2, "non-matching number of movements to work 1")
	testing.expect_value(t, w1.movements[0].name, "The first movement")
	w2 := works[1]
	testing.expect_value(t, w2.name, "A new work")
	testing.expect(t, len(w2.movements) == 1, "non-matching number of movements to work 2")
	testing.expect_value(t, w2.movements[0].name, "Single movement work")
	w3 := works[2]
	testing.expect_value(t, w3.name, "Yet another work")
	testing.expect(t, len(w3.movements) == 2, "non-matching number of movements to work 3")
	testing.expect_value(t, w3.movements[0].name, "Another title 1")
}

@(test)
t_identify_work_prefix_with_inconsistent_prefix :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)
	track1 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track1)
	track2 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track2)

	set_ordering_for_track(1, 3, 1, track1)
	set_title(track1, "The Work: No 1. The first movement")
	set_ordering_for_track(2, 3, 1, track2)
	set_title(track2, "The Work: No. 2. The second movement")

	tracks: []^metaflac.Flac_Metadata = {track1, track2}
	consecutive, ok := to_consecutive_tracks(tracks, context.temp_allocator)
	ensure(ok, "not consecutive")
	works := identify_works_movements(consecutive, false, false, context.temp_allocator)

	testing.expect_value(t, len(works), 1)
	w := works[0]
	testing.expect_value(t, len(w.movements), 2)
	testing.expect_value(t, w.movements[0].name, "No 1. The first movement")
}

@(test)
t_identify_work_prefix_non_work_in_the_middle_of_work_split_works_to_two :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)
	track1 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track1)
	track2 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track2)
	track3 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track3)
	track4 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track4)
	track5 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track5)

	set_ordering_for_track(1, 3, 1, track1)
	set_title(track1, "The Work: No 1. The first movement")
	set_ordering_for_track(2, 3, 1, track2)
	set_title(track2, "The Work: No 2. The second movement")
	set_ordering_for_track(3, 3, 1, track3)
	set_title(track3, "A non-work track")
	set_ordering_for_track(1, 5, 2, track4)
	set_title(track4, "The Work: No 3. The third movement")
	set_ordering_for_track(2, 5, 2, track5)
	set_title(track5, "The Work: No 4. The fourth movement")

	tracks: []^metaflac.Flac_Metadata = {track1, track2, track3, track4, track5}
	consecutive, ok := to_consecutive_tracks(tracks, context.temp_allocator)
	ensure(ok, "not consecutive")
	works := identify_works_movements(consecutive, false, false, context.temp_allocator)

	testing.expect_value(t, len(works), 2)
	w1 := works[0]
	testing.expect_value(t, len(w1.movements), 2)
	w2 := works[1]
	testing.expect_value(t, len(w2.movements), 2)
	testing.expect_value(t, w1.name, w2.name)
}

@(test)
t_identify_work_with_add_romans_and_section :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)
	track1 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track1)
	track2 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track2)

	set_ordering_for_track(1, 3, 1, track1)
	set_title(track1, "The Work: Scene I: No 1. The first movement")
	set_ordering_for_track(2, 3, 1, track2)
	set_title(track2, "The Work: Scene II: No 2. The second movement")

	tracks: []^metaflac.Flac_Metadata = {track1, track2}
	consecutive, ok := to_consecutive_tracks(tracks, context.temp_allocator)
	ensure(ok, "not consecutive")
	works := identify_works_movements(consecutive, true, true, context.temp_allocator)

	testing.expect_value(t, len(works), 1)
	w := works[0]
	testing.expect_value(t, w.name, "The Work")
	testing.expect_value(t, w.movements[0].section, "Scene I")
	testing.expect_value(t, w.movements[0].name, "I. The first movement")
	testing.expect_value(t, w.movements[1].section, "Scene II")
	testing.expect_value(t, w.movements[1].name, "II. The second movement")
}

@(test)
t_apply_metadata_saves_all_tracks :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)
	track1 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track1)
	track2 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track2)

	set_ordering_for_track(1, 3, 1, track1)
	set_title(track1, "The Work: Scene I: No 1. The first movement")
	set_ordering_for_track(2, 3, 1, track2)
	set_title(track2, "The Work: Scene II: No 2. The second movement")

	tracks: []^metaflac.Flac_Metadata = {track1, track2}
	consecutive, ok := to_consecutive_tracks(tracks, context.temp_allocator)
	ensure(ok, "not consecutive")
	works := identify_works_movements(consecutive, true, false, context.temp_allocator)

	testing.expect_value(t, len(works), 1)
	w := works[0]
	lib.apply_work(&w)
	testing.expect_value(t, len(w.movements), 2)

	vo1 := metaflac.vorbis_comment(w.movements[0].track)
	work1, w_ok1 := lib.extract_single_value(lib.TAG_WORK, vo1)
	testing.expect(t, w_ok1, "couldn't extract work")
	testing.expect_value(t, work1, "The Work")
	movement1, m_ok1 := lib.extract_single_value(lib.TAG_MOVEMENT, vo1)
	testing.expect(t, m_ok1, "couldn't extract movement")
	testing.expect_value(t, movement1, "The first movement")
	section1, s_ok1 := lib.extract_single_value(lib.TAG_SECTION, vo1)
	testing.expect(t, s_ok1, "couldn't extract section")
	testing.expect_value(t, section1, "Scene I")

	vo2 := metaflac.vorbis_comment(w.movements[0].track)
	work2, w_ok2 := lib.extract_single_value(lib.TAG_WORK, vo2)
	testing.expect(t, w_ok2, "couldn't extract work")
	testing.expect_value(t, work2, "The Work")
	movement2, m_ok2 := lib.extract_single_value(lib.TAG_MOVEMENT, vo2)
	testing.expect(t, m_ok2, "couldn't extract movement")
	testing.expect_value(t, movement2, "The first movement")
	section2, s_ok2 := lib.extract_single_value(lib.TAG_SECTION, vo2)
	testing.expect(t, s_ok2, "couldn't extract section")
	testing.expect_value(t, section2, "Scene I")
}

@(test)
t_apply_metadata_deletes_previous_section_if_not_needed :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)
	track1 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track1)
	track2 := metaflac.get_sample_small_metadata()
	defer metaflac.release_metadata(track2)

	set_ordering_for_track(1, 3, 1, track1)
	set_title(track1, "The Work: No 1. The first movement")
	lib.tags_set_tag(lib.TAG_SECTION, "The Section", track1)
	set_ordering_for_track(2, 3, 1, track2)
	set_title(track2, "The Work: No 2. The second movement")
	lib.tags_set_tag(lib.TAG_SECTION, "The Section", track2)

	tracks: []^metaflac.Flac_Metadata = {track1, track2}
	consecutive, ok := to_consecutive_tracks(tracks, context.temp_allocator)
	ensure(ok, "not consecutive")
	works := identify_works_movements(consecutive, false, true, context.temp_allocator)

	testing.expect_value(t, len(works), 1)
	w := works[0]
	lib.apply_work(&w)
	vo1 := metaflac.vorbis_comment(w.movements[0].track)
	vo2 := metaflac.vorbis_comment(w.movements[1].track)
	testing.expect(t, lib.TAG_SECTION not_in vo1.comments, "Vorbis contains section but shouldn't")
	testing.expect(t, lib.TAG_SECTION not_in vo2.comments, "Vorbis contains section but shouldn't")
}

set_title :: proc(track: ^metaflac.Flac_Metadata, title: string) {
	tags_set_tag(TAG_TITLE, title, track)
}
