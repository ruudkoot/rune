# Compression

<!-- Area: Compression -->

Pure Standard ML compression, checksum, facsimile, and row-predictor codecs
for DEFLATE, Deflate64, ZLIB, GZIP, BZip2, LZMA, Zstandard, TIFF, and PDF
streams.

The library provides `Crc32` (incremental, slice, and GF(2) `combine`) and
`Adler32` checksums, raw `Deflate` (`Store`, `Fast`, `Default`, `Best`) and
constant-memory streaming `DeflateStream` (including PKWARE Enhanced Deflate /
Deflate64 Method 9 decoding) with bounded output against decompression bombs,
`Zlib` framed streams with header inspection and Adler-32 verification,
`Gzip` single-member and multi-member streams with deterministic headers,
`Bzip2` (`.bz2` and ZIP Method 12) with worst-case O(N) SA-IS Burrows-Wheeler
Transform, `Lzma` (raw LZMA1, standalone `.lzma`, and ZIP Method 14) with
pre-allocation dictionary caps, `Zstd` (RFC 8878 `.zst` and ZIP Method 93)
with FSE/tANS, canonical Huffman literals, repeat offsets, and XXH64 content
checksums, `PackBits` run-length encoding for TIFF and PDF RunLengthDecode,
`Lzw` MSB-first 9..12-bit variable-width streams with configurable
`earlyChange`, `Ccitt` ITU-T T.4 (Group 3 1D/2D and Modified Huffman) and T.6
(Group 4 MMR) bilevel facsimile coding, and `Predictor` row differencing for
TIFF Horizontal (2), TIFF Floating-Point (3), and PNG (10..15) filters.
