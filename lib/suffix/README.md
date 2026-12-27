# Suffix

<!-- Area: Data structures, binary, and I/O -->

Linear-time O(n) SA-IS suffix array construction, Kasai O(n) LCP array, and
Burrows-Wheeler Transform.

Provides `SuffixArray` (`SUFFIX_ARRAY`) with support for arbitrary integer
alphabets via coordinate compression (`buildInt`), byte vectors (`buildBytes`),
byte strings (`buildString`), and Unicode scalar sequences (`buildUtf8`), plus
standalone byte-level `suffixArrayBytes`, `lcpArrayBytes`, `bwt`, and
LF-mapping `invertBwt`.
