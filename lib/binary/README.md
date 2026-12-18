# Binary

<!-- Area: Data structures, binary, and I/O -->

Portable zero-dependency binary integer and IEEE-754 floating-point codecs,
byte buffers and cursors, bit readers/writers, LEB128, PEM, Base64, and Hex.

`Binary` provides bounds-checked big-endian and little-endian vector and array
integer codecs, 31-bit-safe word conversions, byte swaps, and lookup-table bit
reversal. `BinaryFloat` packs and unpacks IEEE-754 binary32 and binary64 values
in pure Standard ML so all hosts agree bit-for-bit. `ByteBuf` implements a
mutable growable `Word8Array` buffer with bomb-resistance caps and backpatching,
while `ByteReader` provides an immutable sequential slice cursor. `BitReader`
and `BitWriter` handle plain MSB-first and LSB-first bit packing. `Leb128`
encodes and decodes arbitrary-precision variable-length integers, and `Base64`,
`Pem`, and `Hex` provide RFC 4648/7468 wire codecs.
