# TAR Archives

<!-- Area: Compression and archives -->

Pure Standard ML TAR (`.tar`, `.tar.gz`/`.tgz`, `.tar.bz2`, `.tar.xz`/`.txz`,
`.tar.zst`, `.tar.lz4`, `.tar.lzma`, `.tar.Z`) archive reader, constant-memory
streaming reader & writer, surgical updater, and PEP 706 hardened filesystem
extractor built over `lib/compress`, `lib/calendar`, `lib/pretty`, and
`lib/archive`.

The library provides six sealed modules:

- `TarFormat`: wire-format codecs for V7, USTAR (POSIX.1-1988), OldGNU, GNU,
  PAX (POSIX.1-2001), and STAR headers; unsigned and signed header checksums;
  octal and GNU base-256 positive/negative numerics; PAX `'x'`/`'g'` extended
  headers (nanosecond timestamps, `SCHILY.xattr.*`/`LIBARCHIVE.xattr.*`, and
  lossless custom records); GNU `'L'`/`'K'` long names and links; and all four
  GNU sparse formats (OldGNU `'S'`, PAX `0.0`, `0.1`, and `1.0`).
- `TarCodec`: magic auto-detection, path suffix inference, and unified
  streaming outer compression across `Uncompressed`, `Gzip`, `Bzip2`, `Xz`,
  `Zstd`, `Lz4`, `Lzma`, and `UnixCompress` with bomb caps.
- `Tar`: safe-by-default random-access reader with transparent outer
  compression auto-detection, sparse-file inspection and bounded hole
  expansion, structural validation, `Pretty.doc` `tar -tv` listing, one-shot
  creation, and deterministic reproducible builds.
- `TarStream`: constant-memory non-seeking streaming writer (supporting
  regular and PAX 1.0 sparse entries, raw entry copying, and streaming outer
  compression) and 1-byte-chunk-invariant pull reader streaming directly off
  pipes.
- `TarEditor`: transactional surgical archive updater preserving untouched
  uncompressed payloads raw, converting dialects and outer compressions,
  committing crash-atomically, and supporting O(delta) `appendToFile` over
  trailing zero EOA blocks.
- `TarFs`: PEP 706 / CVE-2007-4559 hardened extraction (including constant-memory
  streaming `extractStreamToDir`) and deterministic sorted directory packing
  with optional `(dev, ino)` hardlink detection, Zip-Slip containment,
  symlink-jail and hardlink-jail isolation, device/FIFO rejection, and
  sparse-hole quota enforcement.
