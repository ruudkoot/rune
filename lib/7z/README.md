# 7z archives

<!-- Area: Compression and archives -->

Pure Standard ML 7z (`.7z`) archive reader, validator, single-pass solid-block
extractor, streaming writer/reader, surgical lossless updater, and safe
filesystem extractor over `lib/compress`, `lib/encoding`, `lib/digest`,
`lib/random`, `lib/calendar`, and `lib/archive`.

Supports the complete `7zFormat.txt` container (32-byte `SignatureHeader`,
`REAL_UINT64`, general Folder Coder DAGs including 4-stream `BCJ2`,
`StreamsInfo`, `FilesInfo`, UTF-16LE filenames, Windows NTFS FILETIME
timestamps, POSIX `0x8000` mode / `S_IFLNK` symlinks, `kAnti` markers,
compressed and encrypted `kEncodedHeader`), all standard compression methods
(`Copy`, `LZMA2`, `LZMA1`, `PPMd7`, `BZip2`, `Deflate`, `Deflate64`, `Zstd`),
all 11 single-stream pre-compression filters (`X86`, `Arm`, `ArmThumb`,
`Arm64`, `PowerPc`, `Sparc`, `Ia64`, `RiscV`, `Delta`, `Swap2`, `Swap4`) plus
4-stream `BCJ2`, `7zAES` (`06 F1 07 01`) AES-256-CBC encryption for both
payloads and headers, `.7z.001` multi-volume split archives, SFX stub scanning,
solid and non-solid creation, surgical zero-recompression updating
(`SevenZipEditor`), and safe-by-default defenses against decompression bombs,
dictionary/PPMd/header OOM bombs, KDF CPU DoS, DAG cycles, Zip-Slip traversals,
and symlink-jail escapes.
