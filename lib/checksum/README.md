# Checksums

<!-- Area: Data structures, binary, and I/O -->

Portable zero-dependency non-cryptographic checksums and fast hashes: CRC-8,
CRC-16 (IBM/ARC, CCITT/XMODEM, BUYPASS/FLAC), CRC-32 (IEEE 802.3, Ogg, BZip2),
CRC-64-XZ, Adler-32, xxHash32, xxHash64, FNV-1a, and MurmurHash2.

`Crc8`, `Crc16Ibm`, `Crc16Ccitt`, `Crc16Buypass`, `Crc32` (with O(log n) GF(2)
`combine`), `Crc32Ogg`, `Crc32Bzip2`, `Crc64Xz`, and `Adler32` share the uniform
`CHECKSUM` interface. `Xxh32` and `Xxh64` provide seeded persistent streaming
and one-shot `XXHASH` digests, while `Fnv1a` and `Murmur2` provide fast
non-cryptographic hashing for tables, deduplication, and protocols.
