# Archive foundations

<!-- Area: Compression -->

Shared pure Standard ML archive primitives factored out for `lib/zip`,
`lib/arj`, `lib/lha`, `lib/7z`, and future archive libraries (`lib/tar`).

Provides five demand-loaded modules over `lib/binary`, `lib/collections`,
`lib/unicode`, and `lib/calendar`:

- `ArchiveIo`: cross-platform 64-bit `BinPrimIO` random-access byte sources,
  multi-volume concatenation (`concatSources`), seekable and streaming byte
  sinks, zero-allocation chunked range copying (`copyRange`), and crash-atomic
  sibling-temp replacement (`withAtomicFile`).
- `ArchivePath`: separator normalization, Zip-Slip path validation
  (`validateSafePath`), relative symlink/hardlink containment
  (`isSafeRelativeSymlinkTarget`), segment splitting, and `filespecPosition`.
- `ArchiveTime`: MS-DOS 16+16 and packed 32-bit timestamps, Windows NTFS
  100-ns FILETIME ticks, and unsigned 32-bit Unix epoch seconds bridged
  directly to `lib/calendar`.
- `ArchiveFs`: canonical-containment `mkdirsSafe` (refusing symlink traversal),
  POSIX mode conversion with setuid/setgid stripping, timestamp restoration,
  and deterministic sorted directory traversal (`walkDirSorted`).
- `ArchiveAes`: FIPS 197 AES-128/192/256 block cipher (encrypt & decrypt),
  AES-CBC (for 7z `7zAES`), and little-endian 128-bit CTR (for WinZip AE-1/AE-2).
