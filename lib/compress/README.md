# Compression

<!-- Area: Compression -->

Pure Standard ML RFC 1951 DEFLATE, RFC 1950 ZLIB, and RFC 1952 GZIP
compression and decompression, with IEEE 802.3 CRC-32 and Adler-32 checksums.

The library provides `Crc32` and `Adler32` incremental checksums, raw
`Deflate` compression (`Store`, `Fast`, `Default`, `Best`) and bounded
decompression with a default 256 MiB output cap against decompression bombs,
`Zlib` framed streams with header inspection and Adler-32 verification, and
`Gzip` single-member and multi-member streams with deterministic headers.
