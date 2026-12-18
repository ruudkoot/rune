# Source Positions

<!-- Area: Data structures, binary, and I/O -->

Portable source positions, byte and bit spans, and caret-underlined diagnostic
rendering shared across text and binary parsers, validators, and lossless CST
editors.

`SourcePos` defines a canonical `pos` record with 31-bit-safe `IntInf.int` byte
offsets, 0..7 bit offsets for bit-oriented formats, and 1-based line and column
numbers, along with `span`, `'cat diagnostic`, span constructors, line
extraction, single-line and source-excerpt diagnostic formatting, and binary hex
dumps.
