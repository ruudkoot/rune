# Compression

Pure Standard ML compression, checksum, filter, facsimile, and row-predictor
codecs for DEFLATE, Deflate64, ZLIB, GZIP, BZip2, LZMA1, LZMA2, XZ, LZ4,
BCJ/BCJ2/Delta, PPMd7, Zstandard, ARJ Methods 1-4, LHA/LHarc/LArc/PMarc
(`-lh1-`, `-lh4-`..`-lh7-`, `-lhx-`, `-lzs-`, `-lz5-`, `-pm2-`), Unix
`compress` `.Z`, TIFF, and PDF streams.

The library provides [`Crc32`](str/Crc32.md) (incremental, slice, and GF(2) `combine`),
[`Crc16`](str/Crc16.md) (CRC-16-IBM/ARC and CRC-16-CCITT), [`Crc64`](str/Crc64.md) (ECMA-182 CRC-64-XZ), and
[`Adler32`](str/Adler32.md) checksums, raw [`Deflate`](str/Deflate.md) (`Store`, `Fast`, `Default`, `Best`) and
constant-memory streaming [`DeflateStream`](str/DeflateStream.md) (including PKWARE Enhanced Deflate /
Deflate64 Method 9 decoding) with bounded output against decompression bombs,
[`Zlib`](str/Zlib.md) framed streams with header inspection and Adler-32 verification,
[`Gzip`](str/Gzip.md) single-member and multi-member streams (one-shot and constant-memory
streaming `inflater`/`deflater`) with deterministic headers,
[`Bzip2`](str/Bzip2.md) (`.bz2` and ZIP Method 12) with worst-case O(N) SA-IS Burrows-Wheeler
Transform, [`Lzma`](str/Lzma.md) (raw LZMA1, standalone `.lzma`, 7z Method `03 01 01`, and
ZIP Method 14) and [`Lzma2`](str/Lzma2.md) (7z Method `21` and XZ framing) sharing an internal
LZMA1 core with pre-allocation dictionary caps, [`Bcj`](str/Bcj.md) (reversible executable
and signal filters: x86, ARM, ARMThumb, ARM64, PowerPC, SPARC, IA64, RISC-V,
Delta, Swap2/Swap4, and 4-stream BCJ2), [`Ppmd`](str/Ppmd.md) (Dmitry Shkarin PPMd Variant H /
`PPMd7` for 7z Method `03 04 01` with pre-allocation memory caps), [`Xz`](str/Xz.md) (XZ File
Format v1.1.0 with None/CRC-32/CRC-64/SHA-256 checks, chained BCJ/Delta+LZMA2
filters, multi-block and concatenated multi-stream decoding, and streaming),
[`Lz4`](str/Lz4.md) (LZ4 Frame Format v1.6.4 + raw blocks, independent and linked 64 KiB
history blocks, XXH32 checksums, skippable frames, and streaming), [`Zstd`](str/Zstd.md)
(RFC 8878 `.zst` and ZIP Method 93) with FSE/tANS, canonical Huffman literals,
repeat offsets, and XXH64 content checksums, [`ArjLz`](str/ArjLz.md) (ARJ Methods 1-4), [`Lzh`](str/Lzh.md)
(LHA/LHarc/LArc/PMarc `-lh1-`, `-lh4-`..`-lh7-`, `-lhx-`, `-lk7-`, `-lzs-`,
`-lz5-`, `-pm2-`) sharing a parameterized MSB-first 3-tree canonical Huffman +
LZSS core with [`ArjLz`](str/ArjLz.md), [`PackBits`](str/PackBits.md) run-length encoding for TIFF and PDF
RunLengthDecode,
[`Lzw`](str/Lzw.md) (MSB-first 9..12-bit TIFF/PDF streams with configurable `earlyChange` and
Unix `compress` `.Z` `1F 9D` LSB-first 9..16-bit block-mode streams), [`Ccitt`](str/Ccitt.md)
ITU-T T.4 (Group 3 1D/2D and Modified Huffman) and T.6 (Group 4 MMR) bilevel
facsimile coding, and [`Predictor`](str/Predictor.md) row differencing for TIFF Horizontal (2),
TIFF Floating-Point (3), and PNG (10..15) filters.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [x](index/x.md)

## Compression

| Signature |  |
| --- | --- |
| [`ADLER32`](sig/ADLER32.md) | Adler-32 checksum (RFC 1950) used in ZLIB streams. |
| [`ARJ_LZ`](sig/ARJ_LZ.md) | Pure Standard ML ARJ compression and bounded decompression codecs for ARJ Methods 1-3 (LH6/LH7-family LZSS with block-adaptive 3-tree MSB-first canonical Huffman coding) and ARJ Method 4 (`encode_f` / `decode_f` fast LZSS with truncated unary+binary length and distance codes). |
| [`BCJ`](sig/BCJ.md) | Pure Standard ML reversible pre-compression executable and signal filters (7z and XZ BCJ x86/ARM/ARMThumb/ARM64/PPC/SPARC/IA64/RISC-V, Delta, Swap2/Swap4, and 4-stream BCJ2). |
| [`BROTLI`](sig/BROTLI.md) | RFC 7932 Brotli (`.br` and HTTP `Content-Encoding: br`) compression and bounded decompression. |
| [`BZIP2`](sig/BZIP2.md) | BZip2 (`.bz2` and ZIP Method 12) compression and bounded decompression. |
| [`CCITT`](sig/CCITT.md) | ITU-T T.4 (Group 3) and ITU-T T.6 (Group 4) bilevel facsimile codec. |
| [`CRC16`](sig/CRC16.md) | 16-bit cyclic redundancy checks: CRC-16-IBM / ARC (reflected polynomial 0xA001, init 0x0000, used by LHA / LHarc / LArc / PMarc) and CRC-16-CCITT (MSB-first polynomial 0x1021, XMODEM). |
| [`CRC32`](sig/CRC32.md) | IEEE 802.3 CRC-32 checksum (RFC 1952, reflected polynomial 0xEDB88320). |
| [`CRC64`](sig/CRC64.md) | 64-bit cyclic redundancy check: ECMA-182 CRC-64-XZ. |
| [`CRC8`](sig/CRC8.md) | 8-bit cyclic redundancy check: CRC-8/SMBUS/FLAC (MSB-first polynomial 0x07, init 0x00, Check = 0xF4, used by RFC 9639 FLAC frame headers). |
| [`DEFLATE`](sig/DEFLATE.md) | RFC 1951 raw DEFLATE compression and bounded decompression. |
| [`DEFLATE_STREAM`](sig/DEFLATE_STREAM.md) | Constant-memory streaming RFC 1951 DEFLATE compression and decompression, with opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decompression. |
| [`GZIP`](sig/GZIP.md) | RFC 1952 GZIP single-member and multi-member stream compression and decoding. |
| [`LZ4`](sig/LZ4.md) | Pure Standard ML LZ4 Frame Format v1.6.4 (`.lz4` and `.tar.lz4`) and raw LZ4 block compression and bounded streaming decompression. |
| [`LZH`](sig/LZH.md) | Pure Standard ML LHA / LHarc / LArc / PMarc byte-stream compression and bounded decompression codecs. |
| [`LZMA`](sig/LZMA.md) | LZMA1 compression and bounded decompression for raw streams, standalone `.lzma` (`LZMA_Alone`), and PKWARE APPNOTE section 5.8 ZIP Method 14. |
| [`LZMA2`](sig/LZMA2.md) | Pure Standard ML LZMA2 framing codec (7z Method `21` and XZ LZMA2 filter). |
| [`LZW`](sig/LZW.md) | MSB-first 9..12-bit variable-width LZW codec for TIFF and PDF streams. |
| [`PACK_BITS`](sig/PACK_BITS.md) | TIFF PackBits and PDF RunLengthDecode byte-oriented run-length codec. |
| [`PPMD`](sig/PPMD.md) | Pure Standard ML Dmitry Shkarin PPMd Variant H (`PPMd7`, 7z Method `03 04 01`) context-modeling compression and bounded decompression. |
| [`PREDICTOR`](sig/PREDICTOR.md) | Row differencing predictors for TIFF 6.0, Tech Note 3, and PDF streams. |
| [`XZ`](sig/XZ.md) | XZ File Format v1.1.0 compression and bounded streaming decompression. |
| [`ZLIB`](sig/ZLIB.md) | RFC 1950 ZLIB stream framing over DEFLATE with Adler-32 verification. |
| [`ZSTD`](sig/ZSTD.md) | RFC 8878 Zstandard (`.zst` and ZIP Method 93) compression and bounded decompression. |

---

<sub>Generated by runedoc; do not edit.</sub>
