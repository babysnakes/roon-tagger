package lib

import "core:strings"

// A naive pluralize function that adds an 's' the word if not pluralize form provided.
// Note: uses `context.temp_allocator` by default.
pluralize :: proc(s: string, count: int, plural: Maybe(string) = nil, allocator := context.temp_allocator) -> string {
	pl, provided := plural.?
	switch {
	case count == 1:
		return strings.clone(s, allocator)
	case provided:
		return strings.clone(pl, allocator)
	case:
		return strings.concatenate({s, "s"}, allocator)
	}
}

// Converter from int to roman numerals. False status indicates out of range.
to_roman_numeral :: proc(n: int, allocator := context.allocator) -> (string, bool) {
	// Based on an algorithm from:
	// https://github.com/TheAlgorithms/Rust/blob/master/src/conversions/roman_numerals.rs
	if n < 1 || n > 3999 do return "", false

	values := [?]int{1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1}
	numerals := [?]string{"M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"}

	b := strings.builder_make(allocator)
	remaining := n

	for v, i in values {
		for remaining >= v {
			strings.write_string(&b, numerals[i])
			remaining -= v
		}
	}

	return strings.to_string(b), true
}
