# ARJ archives

<!-- Area: Compression and archives -->

Pure Standard ML ARJ archive reader, validator, constant-memory streamer,
creator, surgical lossless updater, fault-tolerant recovery engine, and safe
filesystem extractor over `lib/compress`, `lib/encoding`, `lib/calendar`, and
`lib/archive`.

Supports Robert K. Jung's `ARJTECH.DOC` and open-source `arj` 3.10.22 formats,
all five standard compression methods (`Store` 0, `CompressedMost` 1,
`Compressed` 2, `CompressedFaster` 3, `CompressedFastest` 4), DOS and Unix
timestamps, OEM CP437 and ANSI Windows-1252 (`ANSICP_FLAG`), extended headers
(`'U'` UNIX special files, `'O'`/`'o'` owner, `'E'` OS/2 EA, lossless unknown
preservation), self-extracting SFX scanning, multi-volume `.arj`/`.a01`/`.a02`
splitting and reassembly, ARJ 2.50+ chapter archives, Standard Garble / GOST-40
/ GOST-256 (`ARJCRYPT`) encryption, `ARJ-PROTECT` (`"PSigx\0"` / `.xrj`)
dual-parity 2-sector-per-stripe repair, zero-recompression surgical updates
(`ArjEditor`), and safe-by-default defenses against decompression bombs,
header floods, Zip-Slip traversals, symlink-jail escapes, hardlink-jail
escapes, and device-node injection.
