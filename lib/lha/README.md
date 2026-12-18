# LHA archives

<!-- Area: Compression and archives -->

Pure Standard ML LHA, LHarc, LArc, and PMarc archive reader, validator,
constant-memory streamer, creator, surgical lossless updater, and safe
filesystem extractor over `lib/compress`, `lib/encoding`, `lib/calendar`, and
`lib/archive`.

Supports all four LHA header levels (Level 0, Level 1 with `skip_size`
accounting, Level 2 with `0x00` common CRC-16, and Level 3 with 32-bit header
lengths), all standard and classic compression methods (`-lh0-`, `-lh1-`,
`-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`, `-lhx-`, `-lk7-`, `-lhd-`, `-lzs-`,
`-lz4-`, `-lz5-`, `-pm0-`, `-pm2-`), 15 structured extended header types
(including `0x02` `0xFF`-delimited paths, `0x41` Windows FILETIME timestamps,
`0x42` 64-bit file sizes, `0x46` codepage, and `0x50`-`0x54` Unix metadata),
Shift_JIS-safe Japanese filename decoding, Unix `-lhd-` `S_IFLNK` symlinks,
SFX stub scanning, zero-recompression surgical updating and header-level
conversion (`LhaEditor`), and safe-by-default defenses against decompression
bombs, Level 3 header OOM bombs, Zip-Slip traversals, and symlink-jail escapes.
