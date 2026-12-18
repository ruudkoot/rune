# Archive foundations

<!-- Area: Compression and archives -->

Shared Standard ML archive primitives factored out for `lib/zip`, `lib/arj`,
`lib/lha`, `lib/7z`, and `lib/tar` (with random-access I/O, bounded reads,
and atomic file writes provided by `lib/io`).

Provides five demand-loaded modules over `lib/binary`, `lib/collections`,
`lib/unicode`, `lib/calendar`, `lib/io`, and `lib/pretty`:

- `ArchivePath`: separator normalization, Zip-Slip path validation
  (`validateSafePath`), relative symlink/hardlink containment
  (`isSafeRelativeSymlinkTarget`), segment splitting, and `filespecPosition`.
- `ArchiveTime`: MS-DOS 16+16 and packed 32-bit timestamps, Windows NTFS
  100-ns FILETIME ticks, and unsigned 32-bit Unix epoch seconds bridged
  directly to `lib/calendar`.
- `ArchiveFs`: canonical-containment `mkdirsSafe` and `createHardlinkSafe`
  (refusing symlink traversal), `checkExisting` overwrite policies, POSIX
  mode conversion with setuid/setgid stripping, timestamp restoration, and
  deterministic sorted directory traversal (`walkDirSorted`).
- `ArchiveLimits`: shared baseline resource limit presets and quota
  validators (`checkEntryCount`, `checkEntrySize`, `checkTotalSize`,
  `checkCompressionRatio`).
- `ArchivePretty`: shared tabular formatting and `Pretty` line-joining helpers
  for archive listings.
