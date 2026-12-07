# Compression

<!-- Area: Compression -->

Pure Standard ML compression, checksum, facsimile, and row-predictor codecs
for DEFLATE, ZLIB, GZIP, TIFF, and PDF streams.

The library provides `Crc32` and `Adler32` incremental checksums, raw
`Deflate` compression (`Store`, `Fast`, `Default`, `Best`) and bounded
decompression with a default 256 MiB output cap against decompression bombs,
`Zlib` framed streams with header inspection and Adler-32 verification,
`Gzip` single-member and multi-member streams with deterministic headers,
`PackBits` run-length encoding for TIFF and PDF RunLengthDecode, `Lzw`
MSB-first 9..12-bit variable-width streams with configurable `earlyChange`,
`Ccitt` ITU-T T.4 (Group 3 1D/2D and Modified Huffman) and T.6 (Group 4 MMR)
bilevel facsimile coding, and `Predictor` row differencing for TIFF
Horizontal (2), TIFF Floating-Point (3), and PNG (10..15) filters.
