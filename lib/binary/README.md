# Binary

<!-- Area: Data structures and binary -->

Portable zero-dependency binary integer and IEEE-754 floating-point codecs,
growable bounded byte buffers, RFC 4648 Base64, and fast hexadecimal codecs.

`Binary` provides bounds-checked big-endian and little-endian integer readers
and writers, 31-bit-safe word conversions, byte swaps, and lookup-table bit
reversal. `BinaryFloat` packs and unpacks IEEE-754 binary32 and binary64 values
in pure Standard ML so all hosts agree bit-for-bit. `ByteBuf` implements a
mutable growable `Word8Array` buffer with bomb-resistance caps, backpatching,
alignment padding, and overlapping LZ77 self-copies. `Base64` and `Hex` encode
and decode wire byte sequences with strict or configurable validation.
