# Compression

<!-- Area: Compression and archives -->

Pure Standard ML compression, filter, facsimile, and row-predictor codecs
for DEFLATE, Deflate64, ZLIB, GZIP, BZip2, LZMA1, LZMA2, XZ, LZ4, BCJ/BCJ2/Delta,
PPMd7, Zstandard, Brotli, ARJ Methods 1-4, LHA/LHarc/LArc/PMarc
(`-lh1-`, `-lh4-`..`-lh7-`, `-lhx-`, `-lzs-`, `-lz5-`, `-pm2-`), Unix
`compress` `.Z`, TIFF, and PDF streams (building on `lib/checksum` for CRC-32,
CRC-64-XZ, Adler-32, XXH32, and XXH64 integrity verification).

The library provides raw `Deflate` (`Store`, `Fast`, `Default`, `Best`) and
constant-memory streaming `DeflateStream` (including PKWARE Enhanced Deflate /
Deflate64 Method 9 decoding) with bounded output against decompression bombs,
`Zlib` framed streams with header inspection and Adler-32 verification,
`Gzip` single-member and multi-member streams (one-shot and constant-memory
streaming `inflater`/`deflater`) with deterministic headers,
`Bzip2` (`.bz2` and ZIP Method 12) with worst-case O(N) SA-IS Burrows-Wheeler
Transform, `Lzma` (raw LZMA1, standalone `.lzma`, 7z Method `03 01 01`, and
ZIP Method 14) and `Lzma2` (7z Method `21` and XZ framing) sharing an internal
LZMA1 core with pre-allocation dictionary caps, `Bcj` (reversible executable
and signal filters: x86, ARM, ARMThumb, ARM64, PowerPC, SPARC, IA64, RISC-V,
Delta, Swap2/Swap4, and 4-stream BCJ2), `Ppmd` (Dmitry Shkarin PPMd Variant H /
`PPMd7` for 7z Method `03 04 01` with pre-allocation memory caps), `Xz` (XZ File
Format v1.1.0 with None/CRC-32/CRC-64/SHA-256 checks, chained BCJ/Delta+LZMA2
filters, multi-block and concatenated multi-stream decoding, and streaming),
`Lz4` (LZ4 Frame Format v1.6.4 + raw blocks, independent and linked 64 KiB
history blocks, XXH32 checksums, skippable frames, and streaming), `Zstd`
(RFC 8878 `.zst` and ZIP Method 93) with FSE/tANS, canonical Huffman literals,
repeat offsets, and XXH64 content checksums, `Brotli` (RFC 7932 `.br`
decompression with static dictionary and 121 transforms, plus valid
uncompressed/Huffman compression with bounded output caps), `ArjLz` (ARJ
Methods 1-4), `Lzh` (LHA/LHarc/LArc/PMarc `-lh1-`, `-lh4-`..`-lh7-`, `-lhx-`,
`-lk7-`, `-lzs-`, `-lz5-`, `-pm2-`) sharing a parameterized MSB-first 3-tree
canonical Huffman + LZSS core with `ArjLz`, `PackBits` run-length encoding for
TIFF and PDF RunLengthDecode, `Lzw` (MSB-first 9..12-bit TIFF/PDF streams with
configurable `earlyChange` and Unix `compress` `.Z` `1F 9D` LSB-first 9..16-bit
block-mode streams), `Ccitt` ITU-T T.4 (Group 3 1D/2D and Modified Huffman)
and T.6 (Group 4 MMR) bilevel facsimile coding, and `Predictor` row
differencing for TIFF Horizontal (2), TIFF Floating-Point (3), and PNG (10..15)
filters.
