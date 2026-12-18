# ZIP archives

<!-- Area: Compression and archives -->

Pure Standard ML ZIP archive reader, validator, constant-memory streamer,
creator, surgical lossless updater, and safe filesystem extractor over
`lib/compress`, `lib/encoding`, `lib/calendar`, and `lib/archive`.

Supports PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1:2015 Document
Container validation, all six standard compression methods (`Store`, `Deflate`,
`Deflate64`, `BZip2`, `LZMA`, `Zstd`) plus pluggable custom codecs, structured
extra fields (`0x0001` ZIP64, `0x000A` NTFS, `0x5455` Extended Timestamp,
`0x7875` Unix UID/GID, `0x7075`/`0x6375` CRC-verified Unicode Path/Comment,
`0x9901` WinZip AES, `0xCAFE` JAR), Traditional PKWARE ZipCrypto and WinZip
AE-1/AE-2 (AES-128/192/256-CTR + PBKDF2-HMAC-SHA1 + constant-time
HMAC-SHA1-80), deterministic reproducible builds, zero-recompression surgical
updates (`ZipEditor`), and safe-by-default defenses against overlapping zip
bombs, decompression bombs, ZipDiff local/central mismatches, Zip-Slip path
traversals, and symlink-jail escapes.
