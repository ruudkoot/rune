# Checksums

<!-- Area: Data structures, binary, and I/O -->

Portable zero-dependency non-cryptographic checksums and fast hashes: CRC-8,
CRC-16 (IBM/ARC, CCITT/XMODEM, BUYPASS/FLAC), CRC-32 (IEEE 802.3, Ogg, BZip2),
CRC-64-XZ, Adler-32, FNV-1a, xxHash32, xxHash64, and MurmurHash2.

`Crc8`, `Crc16Ibm`, `Crc16Ccitt`, `Crc16Buypass`, `Crc32` (with O(log n) GF(2)
`combine`), `Crc32Ogg`, `Crc32Bzip2`, `Crc64Xz`, `Adler32`, `Fnv1a32`, and
`Fnv1a64` share the uniform `CHECKSUM` interface. `Xxh32`, `Xxh64`, and
`Murmur2` share the uniform `SEEDED_HASH` interface for seeded hashing.
