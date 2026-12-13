#+feature dynamic-literals
#+test
package lib

import "core:testing"

@(test)
t_to_roman_numeral_happy_path :: proc(t: ^testing.T) {
	test_data := map[int]string {
		3    = "III",
		12   = "XII",
		65   = "LXV",
		125  = "CXXV",
		744  = "DCCXLIV",
		1168 = "MCLXVIII",
		2023 = "MMXXIII",
	}
	defer delete(test_data)

	for n, r in test_data {
		result, ok := to_roman_numeral(n, context.temp_allocator)
		testing.expectf(t, ok, "Failed to convert %d", n)
		testing.expectf(t, result == r, "expected 'to_roman_numeral(%d)' to match '%x' but got '%s'", n, r, result)
	}
}
