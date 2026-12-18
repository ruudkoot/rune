# Roadmap: TAR Archive Library (`lib/tar`) and `lib/compress` (`Crc64`, Streaming `Gzip`, `Xz`, `Lz4`, Unix `.Z` `Lzw`)

**Status:** Complete (`M0`-`M11` implemented and verified, 2026-12-12; see `## At the close`).

Rune now has a pure Standard ML '97 compression and multi-format archive stack:
portable binary codecs and bounded byte buffers
([lib/binary](../../../lib/binary/README.md)), persistent maps/sets and sorts
([lib/collections](../../../lib/collections/README.md)), IEEE 802.3 CRC-32,
CRC-16, Adler-32, DEFLATE/Deflate64, ZLIB, GZIP, BZip2, LZMA1, LZMA2,
BCJ/BCJ2/Delta/Swap filters, PPMd7, Zstandard, ARJ Methods 1-4 (`ArjLz`),
LHA/LHarc/LArc/PMarc (`Lzh`), PackBits, MSB-first LZW, CCITT, and row
predictors ([lib/compress](../../../lib/compress/README.md)), strict UTF-8 and
ASCII utilities ([lib/unicode](../../../lib/unicode/README.md)), character
encodings ([lib/encoding](../../../lib/encoding/README.md)), exact calendar/UTC
nanosecond timestamps ([lib/calendar](../../../lib/calendar/README.md)),
Wadler-Lindig pretty printing ([lib/pretty](../../../lib/pretty/README.md)),
the shared archive foundation ([lib/archive](../../../lib/archive/README.md):
`ArchiveIo`, `ArchivePath`, `ArchiveTime`, `ArchiveFs`, `ArchiveAes`),
`lib/zip` ([zip.md](zip.md)), `lib/arj` ([arj.md](arj.md)), `lib/lha`
([lha.md](lha.md)), and `lib/7z` ([7zip.md](7zip.md)).

However, Rune currently has **no TAR (`.tar`, `.tar.gz`/`.tgz`, `.tar.bz2`,
`.tar.xz`/`.txz`, `.tar.zst`, `.tar.lz4`, `.tar.lzma`, `.tar.Z`) archive
library**, **no standalone XZ container codec (`Xz`)**, **no CRC-64-XZ
checksum (`Crc64`)**, **no LZ4 Frame/Block codec (`Lz4`)**, **no streaming API
on `Gzip`**, and **no Unix `compress` `.Z` (`1F 9D`) LSB-first LZW support**:

- `lib/compress` ALREADY ships `Lzma2` and all 11 `Bcj` executable/signal
  filters (`X86`, `PowerPc`, `Ia64`, `Arm`, `ArmThumb`, `Sparc`, `Arm64`,
  `RiscV`, `Delta`, `Swap2`, `Swap4`), which are the exact inner codecs of the
  **XZ File Format v1.1.0** (`.xz` and `.tar.xz`). Adding `Crc64` (ECMA-182
  CRC-64-XZ) and `Xz` in `lib/compress` turns those codecs into a complete,
  standalone `.xz` encoder and bounded streaming decoder!
- `lib/compress/gzip.sml` currently exposes only whole-buffer `compress` /
  `decompress`, even though `DeflateStream` already provides constant-memory
  streaming `inflater` / `deflater` in the same library. Adding streaming
  `newInflater`/`inflateChunk`/`inflateInto`/`newDeflater`/`deflateChunk` to
  `Gzip` enables true O(1)-memory streaming for `.tar.gz` / `.tgz` tarballs
  and HTTP/file streams!
- `lib/compress` has no **LZ4** (`04 22 4D 18` LZ4 Frame Format v1.6.4 + raw
  block LZ4), widely used for modern fast `.tar.lz4` tarballs, container
  layers, and Linux initramfs images.
- `lib/compress/lzw.sml` currently supports only MSB-first 9..12-bit TIFF/PDF
  LZW; adding classic Unix `compress` `.Z` (`1F 9D` LSB-first 9..16-bit
  block-mode LZW) directly onto `Lzw` unlocks legacy `.tar.Z` / `.taz`
  archives with zero new modules.
- `lib/archive` (`ArchiveIo`, `ArchivePath`, `ArchiveTime`, `ArchiveFs`) is
  already complete and can be reused **verbatim with zero modifications** by
  `lib/tar`!

This roadmap specifies:

1. **Reusable codec extensions inside `lib/compress`** (Tier B `Ordinary`,
   `requires binary collections digest end`, zero edits to `lib/digest` and
   zero `.plan` / `lib-hosts` churn):
   - **`Crc64 :> CRC64`** (`lib/compress/crc64{_sig,}.sml`): ECMA-182
     CRC-64-XZ (`0xC96C5795D7870F42` reflected, Check(`"123456789"`) =
     `0x995DC9BBDF1939FA`), incremental/slice/array-slice/whole-buffer;
   - **`Gzip :> GZIP` streaming upgrade** (`lib/compress/gzip{_sig,}.sml`):
     constant-memory streaming `inflater` (multi-member `.gz` aware) and
     `deflater` built over existing `DeflateStream` and `Crc32`, upgrading to
     opaque sealing (`:> GZIP`, keeping `header`/`stats` transparent) with 100%
     backward compatibility;
   - **`Xz :> XZ`** (`lib/compress/xz{_sig,}.sml`): full XZ File Format v1.1.0
     composing existing `Lzma2`, `Bcj`, `Crc32`, `Crc64`, and `Sha256` from
     `lib/digest` (zero duplicated SHA-256!), supporting all 4 Check types
     (`None`, `Crc32`, `Crc64`, `Sha256`), up to 4 chained filters
     (`BCJ`/`Delta` with arbitrary 4-byte `startOffset` on decode + `LZMA2`),
     multi-block & concatenated multi-stream `.xz`, streaming
     `inflater`/`deflater`, and `maxDictSize`/`maxOutput` bomb caps;
   - **`Lz4 :> LZ4`** (`lib/compress/lz4_xxh32.sml` internal +
     `lib/compress/lz4{_sig,}.sml`): full LZ4 Frame Format v1.6.4
     (`04 22 4D 18`, XXH32 header/block/content checksums, independent &
     linked blocks up to 4 MiB, skippable frames, multi-frame concatenation,
     raw `compressBlock`/`decompressBlock`, streaming `inflater`/`deflater`,
     `maxBlockSize`/`maxOutput` bomb caps);
   - **`Lzw` Unix `.Z` upgrade** (`lib/compress/lzw{_sig,}.sml`): additive
     `isUnixCompress`, `compressUnix`, `decompressUnix` (`1F 9D` LSB-first
     9..16-bit block-mode LZW with `maxOutput` cap).
2. **A complete, security-first `lib/tar` library** (`RuneOnly`,
   `Area: Compression`, six sealed modules over `lib/archive`, `lib/compress`,
   `lib/unicode`, `lib/calendar`, `lib/pretty` -- no unnecessary `encoding`,
   `digest`, or `random` dependencies):
   - `TarFormat :> TAR_FORMAT` (all 6 dialects: V7, USTAR, OldGNU, GNU, POSIX
     PAX, STAR; unsigned & signed checksums; octal & GNU base-256
     positive/negative numerics; PAX `'x'`/`'g'` extended headers with
     nanosecond timestamps, `SCHILY.xattr.*`/`LIBARCHIVE.xattr.*`, and lossless
     custom PAX records; GNU `'L'`/`'K'` long names/links; all 4 sparse formats:
     OldGNU `'S'`, PAX `0.0`, PAX `0.1`, PAX `1.0`),
   - `TarCodec :> TAR_CODEC` (transparent outer compression wrapper & magic
     auto-detection across `Uncompressed`, `Gzip`, `Bzip2`, `Xz`, `Zstd`,
     `Lz4`, `Lzma`, and `UnixCompress`, plus extension inference and streaming
     encode/decode pipelines with unified bomb caps),
   - `Tar :> TAR` (safe-by-default random-access reader with auto-detected
     outer compression, sparse inspection & bounded hole materialization,
     validator, `Pretty.doc` `tar -tv` listing, one-shot creation across all
     dialects & compressions, deterministic reproducible builds),
   - `TarStream :> TAR_STREAM` (true O(1)-memory non-seeking streaming writer
     supporting regular & PAX 1.0 sparse entries, `copyRawEntry`, and streaming
     compressed output `.tar.{gz,bz2,xz,zst,lz4}`; plus true 1-byte-chunk
     invariant pull reader streaming directly off pipes without buffering the
     tarball in RAM!),
   - `TarEditor :> TAR_EDITOR` (transactional surgical updater copying
     untouched uncompressed entries raw with zero buffering, transparent
     recompression/conversion across dialects & outer codecs, crash-atomic
     `commitAtomic`, and true $O(\Delta)$ `appendToFile` seeking directly over
     the trailing zero EOA blocks of uncompressed `.tar` files!),
   - `TarFs :> TAR_FS` (PEP 706 / CVE-2007-4559 hardened safe filesystem
     extraction -- including streaming pipe extraction `extractStreamToDir` --
     and deterministic sorted packing with optional `(dev, ino)` hardlink
     detection, enforcing Zip-Slip containment, safe `"."`/`"./"` root
     handling, `SymlinkReject`/`SymlinkExtractSafe`,
     `HardlinkReject`/`HardlinkExtractSafe`, `SpecialReject`/`SpecialIgnore`,
     setuid/setgid stripping, and sparse-hole quota enforcement!).
3. **Exhaustive conformance & live multi-engine differential testing** against
   well-known public TAR/XZ/LZ4 suites (**Go `archive/tar/testdata`** ~40
   fixtures covering V7/USTAR/GNU/PAX/STAR/xattrs/all 4 sparse formats/negative
   cases, plus **`libarchive`** & **`Apache Commons Compress`** TAR/XZ/LZ4
   fixtures) and **live independent reference implementations** (**GNU `tar`
   1.35**, **`bsdtar`/`libarchive` 3.7.2**, **Python 3 `tarfile` + PEP 706**,
   **`xz` 5.4.5**, **`lz4` 1.9.4**, **`ncompress` 5.0**, **`gzip`**,
   **`bzip2`**, **`zstd` 1.5.5**), plus a 16 MiB fixed-heap 15-vector bomb
   proof (`tar/@bomb-bound`), QuickCheck property suites, `-O2 --count`
   benchmarks, and three standalone `RuneOnly` examples under `examples/tar/`.

---

## Executive Summary & Milestones

| Milestone | Scope | Key Deliverable | Verification Gate |
|---|---|---|---|
| **M0** | Roadmap & architecture | Commit `docs/plans/lib/tar.md` (`lib/compress` + `lib/tar`) | Pure ASCII, zero contradictions |
| **M1** | `lib/compress`: `Crc64` + Streaming `Gzip` + Unix `.Z` `Lzw` | `crc64{_sig,}.sml`, streaming `inflater`/`deflater` on `Gzip`, `decompressUnix`/`compressUnix` on `Lzw` | `tests/lib/compress/{crc64,gzip_stream,lzw_unix}.sml` + existing `gzip`/`lzw`/`svg`/`pdf` 0 regressions |
| **M2** | `lib/compress`: `Xz` (XZ File Format v1.1.0) | `xz{_sig,}.sml` composing `Lzma2` + `Bcj` + `Crc32` + `Crc64` + `Sha256` from `lib/digest` (all 4 check types, chained filters, multi-stream, streaming, dict/output caps) | `tests/lib/compress/xz.sml` + live bidirectional parity with `xz 5.4.5` |
| **M3** | `lib/compress`: `Lz4` (LZ4 Frame v1.6.4 + Raw Block) | `lz4_xxh32.sml` (internal) + `lz4{_sig,}.sml` (XXH32 header/block/content checksums, independent & linked blocks, skippable frames, multi-frame, streaming, bomb caps) | `tests/lib/compress/lz4.sml` + live bidirectional parity with `lz4 1.9.4` |
| **M4** | `lib/tar`: `TarFormat` | `lib/tar/{library.build,README.md,tar_format{_sig,}.sml}` (V7/USTAR/OldGNU/GNU/PAX/STAR, octal + base-256, signed/unsigned checksum, PAX `'x'`/`'g'` + xattrs + ns timestamps, GNU `'L'`/`'K'`, all 4 sparse formats) | `tests/lib/tar/format.sml` + `RUNE_LINT=2 --basis-check --library tar` |
| **M5** | `lib/tar`: `TarCodec` | `lib/tar/tar_codec{_sig,}.sml` (magic detection, path extension mapping, streaming encode/decode across all 8 outer compressions with bomb caps) | `tests/lib/tar/codec.sml` |
| **M6** | `lib/tar`: `Tar` (core reader, sparse handler, validator, creator) | `lib/tar/tar{_sig,}.sml` (auto-detect open, sparse inspection & bounded expansion, `defaultLimits`/`strictLimits`/`lenientLimits`, `validate`/`verifyAll`, `Pretty.doc`, one-shot create, reproducible builds) | `tests/lib/tar/core.sml` + `tests/lib/tar/dialects_and_sparse.sml` |
| **M7** | `lib/tar`: `TarStream` | `lib/tar/tar_stream{_sig,}.sml` (O(1)-memory streaming writer + PAX 1.0 sparse writer + `copyRawEntry` + 1-byte-chunk-invariant streaming pull reader over pipes & compressed streams) | `tests/lib/tar/stream_editor_fs.sml` (streaming section) |
| **M8** | `lib/tar`: `TarEditor` | `lib/tar/tar_editor{_sig,}.sml` (zero-copy raw payload preservation on uncompressed `.tar`, format/compression conversion, `commitAtomic`, $O(\Delta)$ `appendToFile` over trailing EOA zero blocks) | `tests/lib/tar/stream_editor_fs.sml` (editor section) |
| **M9** | `lib/tar`: `TarFs` | `lib/tar/tar_fs{_sig,}.sml` (PEP 706 / CVE-2007-4559 hardened extraction incl. streaming `extractStreamToDir`, deterministic sorted `packDir`/`packPaths` with optional hardlink `(dev, ino)` detection) | `tests/lib/tar/stream_editor_fs.sml` (filesystem & security section) |
| **M10** | Property suites, 16 MiB bomb proof, benchmarks & live multi-engine `tarconf` | `tests/lib/tar/{props,bench}.sml`, `tests/runner/{tar-bomb-bound,tarconf}.sml` (`--no-oracle` embedded Go `archive/tar/testdata` + `libarchive` golden fixtures + live GNU `tar`/`bsdtar`/Python `tarfile`/`xz`/`lz4`/`ncompress`) | `tar/@bomb-bound` 15/15 in 16 MiB heap; `bin/rune-external tarconf` 100% pass; `-O2 --count` baseline recorded |
| **M11** | 3 `RuneOnly` examples, wiring, docs & full regression | `examples/tar/*`, `Makefile`, `AGENTS.md`, `tests/runner/{tools,exampleprojects,external-main}.sml`, `make docs && make check-docs` | All `compress`/`archive`/`zip`/`arj`/`lha`/`7z`/`tar`/downstream tests & docs 100% green |

---

## Architecture & Key Design Decisions

### D1: Clean Boundary Between `lib/compress`, `lib/archive`, and `lib/tar`

Every container-independent compression stream and checksum belongs in
`lib/compress`, shared archive/filesystem hygiene stays in `lib/archive`
(reused verbatim with ZERO edits!), and TAR container framing lives cleanly in
`lib/tar`:

```
  lib/binary   lib/collections   lib/unicode   lib/encoding   lib/calendar   lib/pretty
      |               |               |             |              |             |
      +-------+-------+               |             |              |             |
              |                       |             |              |             |
              v                       |             |              |             |
      lib/compress (Tier B Ordinary)  |             |              |             |
      - Crc32, Crc16, Adler32         |             |              |             |
      - Crc64 (NEW: ECMA-182 XZ)      |             |              |             |
      - Deflate, DeflateStream (+64)  |             |              |             |
      - Zlib, Bzip2, Zstd, Lzma       |             |              |             |
      - Lzma2, Bcj (+BCJ2), Ppmd      |             |              |             |
      - Gzip (UPGRADED: streaming!)   |             |              |             |
      - Xz (NEW: XZ v1.1.0 over       |             |              |             |
            Lzma2+Bcj+Crc32+Crc64)    |             |              |             |
      - Lz4 (NEW: LZ4 Frame v1.6.4 +  |             |              |             |
             raw block + XXH32)       |             |              |             |
      - Lzw (UPGRADED: Unix .Z 1F 9D) |             |              |             |
      - ArjLz, Lzh, PackBits, Ccitt   |             |              |             |
              |                       |             |              |             |
              |   +-------------------+-------------+--------------+             |
              |   |                                                              |
              |   v                                                              |
              |  lib/archive (UNCHANGED, reused verbatim!)                       |
              |  - ArchiveIo, ArchivePath, ArchiveTime, ArchiveFs, ArchiveAes    |
              |     |           |           |           |           |            |
              +--+--+-----+-----+-----+-----+-----+-----+-----------+------------+
                 |        |           |           |                 |
                 v        v           v           v                 v
              lib/zip  lib/arj     lib/lha     lib/7z            lib/tar (NEW, RuneOnly)
                                                                 - TarFormat
                                                                 - TarCodec
                                                                 - Tar
                                                                 - TarStream
                                                                 - TarEditor
                                                                 - TarFs
```

- **Why `Crc64`, streaming `Gzip`, `Xz`, `Lz4`, and Unix `.Z` `Lzw` belong in
  `lib/compress`:**
  1. All five are standalone, container-independent single-stream formats used
     far beyond TAR (standalone `.xz`, `.lz4`, `.gz`, `.Z` files, HTTP
     transfer encoding, database snapshots, Linux packages, container images).
  2. `Xz` directly composes `Lzma2`, `Bcj`, `Crc32`, and `Crc64` already inside
     `lib/compress` plus `Sha256` from the zero-dependency `lib/digest`
     library (`lib/compress/library.build` simply becomes
     `requires binary collections digest end` -- zero edits to `lib/digest`,
     zero `.plan` or `tests/runner/libhosts.sml` churn, and zero changes to
     downstream `lib/png`/`lib/tiff`/`lib/opentype`/`lib/arj`/`lib/lha`
     since `requires` is non-transitive; only `Makefile` `docs_lib` for
     `compress` and `tests/runner/tools.sml` `exampleLibraries "compress"` add
     `digest`).
  3. Upgrading `Gzip` with streaming `inflater`/`deflater` over existing
     `DeflateStream` (and opaque sealing `:> GZIP` with transparent `header`
     and `stats`) benefits all Rune users while keeping 100% backward
     compatibility with existing `Gzip` callers (`svg`, `pdf`,
     `tests/lib/compress`).
- **Why `lib/archive` needs ZERO modifications (and why
  `tests/runner/archivecheck.sml` stays independent):**
  `ArchiveIo` (`fromBytes`, `fromFile`, `fromReader`, `toBytes`, `toFile`,
  `toOutstream`, `copyRange`, `withAtomicFile`), `ArchivePath`
  (`validateSafePath`, `isSafeRelativeSymlinkTarget`, `splitSegments`),
  `ArchiveTime`, and `ArchiveFs` (`mkdirsSafe`, `applyUnixMode`, `applyMtime`,
  `walkDirSorted`) already provide every shared primitive `lib/tar` needs, and
  Rune's Basis `Posix.FileSys` (`link`, `symlink`, `stat`, `lstat`, `ST.dev`,
  `ST.ino`, `ST.nlink`, `openf`, `ftruncate`) and `Posix.IO` (`lseek`,
  `writeVec`, `fsync`) already supply everything needed for hardlink packing/
  extraction and $O(\Delta)$ `TarEditor.appendToFile`! Rune's test runner also
  has a minimal 22-line USTAR checker (`tests/runner/archivecheck.sml` used by
  `distchecks.sml`) that intentionally stays independent so `bin/rune-test`
  does not depend on `lib/tar`.

### D2: `RuneOnly` Policy for `lib/tar` and `examples/tar/`

- `lib/compress` remains Tier B `Ordinary` (pure Basis-only SML '97, no `Int`
  width assumptions, pure 7-bit ASCII, zero `_prim`).
- `lib/tar` and the three standalone example projects under `examples/tar/`
  follow the `RuneOnly` policy (matching `lib/archive`, `lib/zip`, `lib/arj`,
  `lib/lha`, and `lib/7z` in `AGENTS.md`). `lib/tar` is wired into `Makefile`,
  `AGENTS.md`, and `tests/runner/{tools,exampleprojects,external-main}.sml`
  with zero `.plan` or `tests/runner/libhosts.sml` edits.

### D3: Complete `lib/compress` Codecs (`Crc64`, Streaming `Gzip`, `Xz`, `Lz4`, Unix `.Z` `Lzw`)

1. **`Crc64 :> CRC64` (`lib/compress/crc64{_sig,}.sml`):**
   - ECMA-182 reflected polynomial `0xC96C5795D7870F42`, `init = 0xFFFFFFFFFFFFFFFF`,
     `xorout = 0xFFFFFFFFFFFFFFFF`, Check(`"123456789"`) = `0x995DC9BBDF1939FA`
     (exact `xz` CRC-64!).
   - 256-entry `Word64.word vector` lookup table, exposing `xzInit`,
     `xzUpdateByte`, `xzUpdateSlice`, `xzUpdate`, `xzUpdateArraySlice`,
     `xzFinalize`, `xzCompute`, `xzComputeSlice`, `xzComputeString`.
2. **Streaming `Gzip` (`lib/compress/gzip{_sig,}.sml`):**
   - Keeps every existing function unchanged and adds constant-memory streaming
     `inflater` (state machine parsing RFC 1952 header flags `FTEXT`/`FHCRC`/
     `FEXTRA`/`FNAME`/`FCOMMENT`, streaming body through `DeflateStream`,
     verifying 8-byte `CRC32` + `ISIZE` trailer, and looping seamlessly onto
     concatenated multi-member GZIP streams!) and streaming `deflater` (emits
     RFC 1952 header, streams chunks via `DeflateStream.newDeflater`, emits
     8-byte `CRC32` + `ISIZE` trailer on `finishDeflate`).
3. **`Xz :> XZ` (`lib/compress/xz{_sig,}.sml`):**
   - Implements the complete official **XZ File Format v1.1.0**:
     - 12-byte Stream Header (`FD 37 7A 58 5A 00` + 2-byte Stream Flags +
       CRC-32),
     - Multibyte integer (VLI) codec (`0 .. 2^63 - 1` up to 9 bytes),
     - Multi-Block Streams with Block Header (`headerSize = (b0 + 1) * 4`,
       flags with 1..4 chained filters, optional Compressed Size and
       Uncompressed Size, filter list matching XZ Filter IDs: `0x21` LZMA2,
       `0x03` Delta, `0x04` x86 BCJ, `0x05` PowerPC, `0x06` IA64, `0x07` ARM,
       `0x08` ARMThumb, `0x09` SPARC, `0x0A` ARM64, `0x0B` RISC-V with optional
       4-byte `startOffset`, zero padding, CRC-32),
     - All 4 Check types verified on decode and selectable on encode:
       `CheckNone` (`0x00`), `CheckCrc32` (`0x01`), `CheckCrc64` (`0x04`,
       default matching `xz`!), and `CheckSha256` (`0x0A`, computed directly
       via `Sha256` from `lib/digest` with zero duplicated SHA-256 code!),
     - Block Padding (0..3 zero bytes to 4-byte multiple),
     - Index (`0x00` indicator, `numRecords`, exact verification of every
       Block's `(UnpaddedSize, UncompressedSize)` against actual decoded bytes,
       0..3 zero pad, CRC-32),
     - 12-byte Stream Footer (CRC-32 + `BackwardSize` matching exact Index
       length + Stream Flags matching Stream Header + `"YZ"` magic `59 5A`),
     - Stream Padding (multiples of 4 zero bytes) and concatenated multi-stream
       `.xz` files!
     - Pre-allocation `maxDictSize` (default `64 MiB`) and `maxOutput` bomb
       guards enforced BEFORE allocating any LZMA2 dictionary!
4. **`Lz4 :> LZ4` (`lib/compress/lz4_xxh32.sml` internal + `lib/compress/lz4{_sig,}.sml`):**
   - Implements both raw LZ4 block (`compressBlock` / `decompressBlock`) and
     the complete **LZ4 Frame Format v1.6.4**:
     - Magic `04 22 4D 18` + skippable frames `0x184D2A50..0x184D2A5F`,
     - FLG byte (version `01`, `B.Indep`, `B.Checksum`, `C.Size`, `C.Checksum`,
       `DictID`), BD byte (`BlockMaxSize`: 64 KiB, 256 KiB, 1 MiB, 4 MiB),
       optional 8-byte `ContentSize`, 1-byte **XXH32** `(xxh32 >> 8) & 0xFF`
       Header Checksum!
     - Internal pure-SML `Lz4Xxh32` (`lib/compress/lz4_xxh32.sml`, matching
       `lib/compress/zstd_xxh64.sml`, verified against official xxHash32
       vectors!) for header, per-block, and content checksums!
     - Supports both **independent blocks** and **dependent/linked blocks**
       (64 KiB rolling history carried across consecutive LZ4 blocks!),
       uncompressed block bit (`0x80000000`), `0x00000000` EndMark, optional
       4-byte Content Checksum, and concatenated multi-frame `.lz4` streams!
     - Enforces `maxBlockSize` and `maxOutput` caps BEFORE allocating block
       buffers!
5. **Unix `compress` `.Z` (`lib/compress/lzw{_sig,}.sml`):**
   - Adds `isUnixCompress`, `compressUnix`, and `decompressUnix` supporting
     classic Unix `compress` (`1F 9D`, flags byte: `maxBits` `9..16` in bits
     `0..4`, `blockMode` in bit `7` enabling clear code `256` with 8-code
     bit-group alignment, LSB-first code packing, KwKwK handling, and strict
     `maxOutput` bomb cap!).

### D4: Complete TAR Wire Format Coverage (`TarFormat`)

Verified byte-for-byte against POSIX.1-1988, POSIX.1-2001 PAX, GNU tar 1.35,
Go `archive/tar`, and `libarchive`:

1. **All Six Dialects (`V7`, `Ustar`, `OldGnu`, `Gnu`, `Pax`, `Star`):**
   - **Dialect auto-detection on read:** inspects bytes `257..264` (`"ustar\000"`
     + `"00"` -> `Ustar` / `Star` if `508..511 = "tar\0"` / `Pax` if `'x'`/`'g'`
     preceded; `"ustar "` + `" \0"` -> `OldGnu` / `Gnu`; all-zero magic -> `V7`).
   - **Header checksum (bytes `148..155`):** computes BOTH standard unsigned
     byte sum and historical signed-char byte sum (treating bytes `148..155` as
     eight `0x20` spaces), rejecting any corrupted header block!
   - **Numeric fields (`mode`, `uid`, `gid`, `size`, `mtime`, `devmajor`,
     `devminor`):**
     - Standard NUL/space-padded ASCII octal (tolerating leading/trailing
       spaces and NULs, as well as empty all-zero fields -> `0`),
     - **GNU base-256 binary encoding:** high byte `0x80` (positive big-endian)
       and `0xFF` (negative 2's complement big-endian, e.g., pre-1970 mtime!),
     - Rejects negative `size` (matching Go `archive/tar`'s `neg-size.tar`!).
2. **PAX (`'x'` & `'g'`) Extended Headers:**
   - Exact `"<len> <key>=<value>\n"` parser validating `<len>` digits,
     single space, `=`, trailing `\n`, no truncated/oversized record, and
     enforcing `maxPaxBytes` (default `1 MiB`) and `maxPaxRecords` (default
     `4096`) against header-memory OOM bombs!
   - Applies global `'g'` records to all subsequent entries until overridden by
     a newer `'g'` record or a per-file `'x'` record (empty value `key=` clears
     a global override per POSIX.1-2001!).
   - Decodes and encodes:
     - `path`, `linkpath` (arbitrary UTF-8 length),
     - `size` (`IntInf.int`, > 8 GiB supported seamlessly!),
     - `mtime`, `atime`, `ctime` (full **nanosecond precision** decimal seconds
       `[-]sec[.frac]` bridged directly to `DateTime.instant`!),
     - `uid`, `gid`, `uname`, `gname`, `comment`,
     - `SCHILY.xattr.<k>` and `LIBARCHIVE.xattr.<k>` exposed cleanly as
       `xattrs : (string * Word8Vector.vector) list`,
     - All remaining PAX records preserved losslessly in `paxRecords`.
   - On write under `FormatPax` (default!): automatically emits a minimal `'x'`
     PAX extended header ONLY when needed (path > 100 B or non-ASCII or not
     USTAR-splittable, linkpath > 100 B, size >= 8 GiB, uid/gid > `2097151`,
     sub-second/negative timestamps, xattrs, sparse map, or custom `paxRecords`)
     while still filling valid USTAR fallback fields in the 512-byte base
     header!
3. **GNU Long Names (`'L'`), Long Links (`'K'`), and All 4 Sparse Formats:**
   - Parses chained `'L'`/`'K'` metadata headers (trimming trailing NULs,
     capped by `maxMetaBytes`) and emits `'L'`/`'K'` cleanly under `FormatGnu`!
   - Parses ALL FOUR GNU sparse formats cleanly into a unified validated
     `sparse_entry = {offset : IntInf.int, length : IntInf.int}` list +
     `realSize : IntInf.int`:
     - **OldGNU `'S'`** (inline 4 descriptors at `386..481` + `isextended`
       chained 512-byte extension blocks of 21 descriptors each),
     - **PAX `GNU.sparse` `0.0`** (repeated `GNU.sparse.offset` /
       `GNU.sparse.numbytes` + `GNU.sparse.size`),
     - **PAX `GNU.sparse` `0.1`** (`GNU.sparse.map` comma-separated pairs +
       `GNU.sparse.size`),
     - **PAX `GNU.sparse` `1.0`** (`GNU.sparse.major=1`, `GNU.sparse.minor=0`,
       `GNU.sparse.name`, `GNU.sparse.realsize`, plus the 512-byte-padded
       newline-delimited integer sparse map prefix at the start of the entry's
       data stream!).
   - Validates every sparse map strictly: monotonic non-overlapping ranges,
     `length >= 0`, `offset + length <= realSize`, `sum(length) <= physicalSize`,
     and `List.length map <= maxSparseEntries`!
   - Emits canonical **PAX `GNU.sparse` `1.0`** on write via `addSparseEntry`!

### D5: Security-First Defaults Against All TAR, Sparse & Compression Bomb Classes

| Attack Class | Reference / Vector | Defense in `lib/compress`, `lib/archive` & `lib/tar` |
|---|---|---|
| High-ratio `.tar.{gz,bz2,xz,zst,lz4,Z}` decompression bombs | < 1 KiB -> gigabytes | Outer stream `maxStreamBytes` (default `1 GiB`) + per-entry `maxEntryUncompressed` (`256 MiB`) + `maxTotalUncompressed` (`1 GiB`) + `maxCompressionRatio` (`1000` above `1 MiB`) enforced during streaming decode! |
| **Uncompressed TAR sparse-file bomb** (`GNU.sparse.realsize = 100 GiB` in a 1 KiB `.tar`!) | Classic TAR sparse DoS | Enforces `realSize <= maxEntryUncompressed`, cumulative `<= maxTotalUncompressed`, and `sparseCount <= maxSparseEntries` (`4096`) BEFORE materializing holes! |
| Crafted `XZ` 4 GiB LZMA2 dict OOM / `LZ4` block OOM | Codec header OOM | `maxDictSize` (`64 MiB`) and `maxBlockSize` (`4 MiB`) enforced BEFORE allocating buffers! |
| Crafted `PAX` `'x'`/`'g'` or GNU `'L'`/`'K'` 2 GiB metadata header OOM | TAR metadata OOM bomb | `maxMetaBytes` (`1 MiB`) and `maxPaxRecords` (`4096`) enforced BEFORE reading metadata payload (`HeaderLimitExceeded`)! |
| Entry-count flood (`100,000` tiny 512-byte headers) | Metadata memory DoS | `maxEntries` (`65536`) enforced during scan (`EntryLimitExceeded`). |
| Negative `size`, corrupt octal/base-256, invalid checksum, truncated data block | Go `archive/tar` `neg-size.tar` & malformed corpora | Rejected strictly with `CorruptHeader` / `Truncated`. |
| Zip-Slip traversal (`../../evil`, `/etc/passwd`, `C:\evil`, NUL in `path`, PAX `path` traversal) | CVE-2007-4559 / Snyk Zip Slip | Enforces `ArchivePath.validateSafePath` AFTER applying PAX/GNU long-name overrides (safely treating root `"."`/`"./"` directory as a no-op!) and `ArchiveFs.mkdirsSafe` canonical containment! |
| Two-entry symlink-jail escape (`lnk -> ../../tmp` + `lnk/pwn`) | Classic TAR extraction attack | `TarFs` defaults to `symlinks = SymlinkReject`; under `SymlinkExtractSafe`, verifies target via `ArchivePath.isSafeRelativeSymlinkTarget` and `mkdirsSafe` refuses symlink traversal! |
| Hardlink-jail escape (`link` pointing to `/etc/passwd` or `../../secret`) | PEP 706 hardlink attack | `TarFs` defaults to `hardlinks = HardlinkReject`; under `HardlinkExtractSafe`, validates link target via `ArchivePath.validateSafePath`, verifies canonical containment inside `destDir`, refuses symlinks/dirs! |
| Device node & FIFO creation (`TypeChar`, `TypeBlock`, `TypeFifo`) | PEP 706 special-file attack | `TarFs` defaults to `specialFiles = SpecialReject` (never calls `mknod`!), with opt-in `SpecialIgnore`. |
| Setuid/setgid privilege escalation (`0o4755` / `0o2755`) | PEP 706 mode attack | `stripSpecialModeBits = true` by default via `ArchiveFs.applyUnixMode`. |

### D6: Streaming (`TarStream`), Surgical Updating (`TarEditor`), and Reproducible Builds

1. **True O(1)-Memory Streaming (`TarStream`):**
   - TAR is natively a sequential stream format! Unlike ZIP/7z, `TarStream`
     NEVER needs to seek or buffer a whole archive or entry when writing or
     reading uncompressed OR compressed (`.tar.gz`, `.tar.bz2`, `.tar.xz`,
     `.tar.zst`, `.tar.lz4`) streams!
   - `beginEntry w hdr` requires `#size hdr` (known upfront per TAR header
     layout) and streams chunks straight through the outer `TarCodec` deflater
     in O(1) memory, padding the final partial 512-byte block on `endEntry`
     (strictly asserting exact `#size hdr` bytes were written!).
   - `TarStream.newReader` / `readFromInstream` auto-detects outer compression
     from the first 6 bytes of the stream, decodes the outer stream chunk by
     chunk, parses TAR headers (handling `'g'`/`'x'`/`'L'`/`'K'`/sparse
     transparently), and guarantees **1-byte chunk invariance**!
2. **Surgical Lossless Updating (`TarEditor`):**
   - For uncompressed `.tar`: untouched, renamed, and metadata-only entries
     copy raw 512-byte-aligned payload spans directly via `ArchiveIo.copyRange`
     with ZERO buffering!
   - **`appendToFile opts path additions` ($O(\Delta)$):** on an uncompressed
     `.tar` archive with clean trailing zero EOA blocks (and no global `'g'`
     header interfering with appended entries), seeks directly to the first
     trailing zero block via `Posix.FileSys.openf` + `lseek`, writes ONLY the
     new entries + two 512-byte zero EOA blocks in **$O(\Delta)$** time!
     Automatically falls back to `commitAtomic` for compressed tarballs or
     non-standard EOA!
   - Also supports lossless conversion between dialects (`convertFormat`: e.g.
     `OldGnu` -> `Pax`, `Ustar` -> `Pax`) and outer compressions
     (`setCompression`: e.g. `.tar.gz` -> `.tar.xz` or `.tar.zst`!).
3. **Reproducible Deterministic Builds (`Tar.reproducibleWriteOptions`):**
   - Sorts entries in deterministic lexicographic UTF-8 byte order,
   - Emits `FormatPax` with pinned `1970-01-01T00:00:00Z` (or `fixedTime`),
     zeroed `uid = 0`, `gid = 0`, `uname = ""`, `gname = ""`, canonical POSIX
     permissions (`0644` file / `0755` dir / `0777` symlink), deterministic
     outer compression headers (`Gzip.defaultHeader`, deterministic `Xz`/`Zstd`/
     `Lz4`/`Bzip2`), and guarantees bit-for-bit identical tarballs across runs!

### D7: Explicit Non-Goals (Scope Discipline)

1. **No `mknod` device creation or `chown` root privilege syscalls:** `Tar`
   preserves `devMajor`/`devMinor`/`uid`/`gid`/`uname`/`gname` faithfully in
   metadata and round-trips them cleanly, while `TarFs` never attempts root-only
   `mknod`/`chown` calls.
2. **No GNU multi-volume tape splitting (`TypeMultiVol` `'M'`):** Recognized as
   a distinct typeflag on inspection/validation, without tape-prompt interactive
   splitting.
3. **No `cpio` or `ar` formats in this roadmap:** Separate formats outside
   `lib/tar`.

### D8: Verification, Oracle Availability & Quality Bar

Every milestone must pass before dependent milestones close:
- Pure 7-bit ASCII across all `.sml`, `.build`, and `.md` files; zero `_prim`;
  no top-level `open`; zero compiler warnings (`RUNE_LINT=2`).
- `make docs && make check-docs` passes across `lib/compress` and `lib/tar`.
- **Dual-mode conformance (`bin/rune-external tarconf`):**
  - `--no-oracle` runs 100% deterministically offline using embedded official
    **Go `archive/tar/testdata`** fixtures (V7, USTAR, GNU, PAX, PAX global,
    STAR, xattrs, GNU long names/links, OldGNU & PAX 0.0/0.1/1.0 sparse,
    hardlinks, symlinks, negative-size rejection) + official `.tar.gz` /
    `.tar.bz2` / `.tar.xz` / `.tar.zst` / `.tar.lz4` / `.tar.Z` golden
    fixtures!
  - Default mode auto-detects installed host oracles (GNU `tar` 1.35,
    `bsdtar`/`libarchive` 3.7.2, Python 3 `tarfile` + PEP 706, `xz` 5.4.5,
    `lz4` 1.9.4, `ncompress` 5.0, `zstd` 1.5.5) and external corpora
    (`--go-tar-dir`, `--libarchive-dir`, `--commons-dir`, `--corpus-dir`),
    running live bidirectional differential verification for each detected
    engine and reporting `SKIP` with install commands for absent ones.
  - `--require-oracles` fails if GNU `tar`, `bsdtar`, `python3`, `xz`, or
    `lz4` is missing.
- 16 MiB fixed-heap `tar/@bomb-bound` (`--heap-size 16777216`) rejects all 15
  adversarial attack classes cleanly.
- `tests/lib/tar/bench.sml` records deterministic `-O2 --count` baselines.
- Full regression green across `lib/compress/*`, `lib/archive/*`, `lib/zip/*`,
  `lib/arj/*`, `lib/lha/*`, `lib/7z/*`, `lib/tar/*`,
  `lib/examples/{zip,arj,lha,7z,tar}/*`, `examples/inventory`, `zipconf`,
  `arjconf`, `lhaconf`, `sevenzipconf`, `tarconf`, and downstream
  `lib/{png,tiff,svg,pdf}/*`.

---

## Public Signatures (Pure SML '97)

### Part A: Extensions & Refactoring in `lib/compress` (Tier B `Ordinary`, `requires binary collections digest end`)

#### A.0 Updated `lib/compress/library.build`

Update `requires binary collections end` to
`requires binary collections digest end` (reusing `Sha256` from zero-dependency
`lib/digest` for XZ Check `0x0A`, with zero changes to `lib/digest` or any
`.plan` file), add `structure Crc64, signature CRC64`, `structure Xz,
signature XZ`, and `structure Lz4, signature LZ4` to `exports`, and add
`crc64_sig.sml`, `crc64.sml`, `xz_sig.sml`, `xz.sml`, `lz4_xxh32.sml`
(internal), `lz4_sig.sml`, and `lz4.sml` under `annotate "demand"`.

#### A.1 New `lib/compress/crc64_sig.sml` (`CRC64`)

```sml
(* 64-bit cyclic redundancy check: ECMA-182 CRC-64-XZ (reflected polynomial
   0xC96C5795D7870F42, init/xorout 0xFFFFFFFFFFFFFFFF, Check = 0x995DC9BBDF1939FA),
   the default integrity check of the XZ file format.

   Area: Compression *)
signature CRC64 =
sig
  (* Initial running CRC-64-XZ state (`0wxFFFFFFFFFFFFFFFF`). *)
  val xzInit : Word64.word

  (* `xzUpdateByte (crc, b)` advances running CRC-64-XZ state `crc` by byte `b`. *)
  val xzUpdateByte : Word64.word * Word8.word -> Word64.word

  (* `xzUpdateSlice (crc, sl)` advances running CRC-64-XZ state `crc` over slice `sl`. *)
  val xzUpdateSlice : Word64.word * Word8VectorSlice.slice -> Word64.word

  (* `xzUpdate (crc, v)` advances running CRC-64-XZ state `crc` over vector `v`. *)
  val xzUpdate : Word64.word * Word8Vector.vector -> Word64.word

  (* `xzUpdateArraySlice (crc, sl)` advances running CRC-64-XZ state `crc` over mutable slice `sl`. *)
  val xzUpdateArraySlice : Word64.word * Word8ArraySlice.slice -> Word64.word

  (* `xzFinalize crc` completes running CRC-64-XZ state `crc` by XORing with `0xFFFFFFFFFFFFFFFF`. *)
  val xzFinalize : Word64.word -> Word64.word

  (* `xzCompute v` computes the CRC-64-XZ checksum of `v`.

     Example: `xzCompute (Byte.stringToBytes "123456789") = 0wx995DC9BBDF1939FA` *)
  val xzCompute : Word8Vector.vector -> Word64.word

  (* `xzComputeSlice sl` computes the CRC-64-XZ checksum of slice `sl`. *)
  val xzComputeSlice : Word8VectorSlice.slice -> Word64.word

  (* `xzComputeString s` computes the CRC-64-XZ checksum of raw bytes of `s`.

     Example: `xzComputeString "123456789" = 0wx995DC9BBDF1939FA` *)
  val xzComputeString : string -> Word64.word
end
```

#### A.2 Additive Streaming API on `lib/compress/gzip_sig.sml` (`GZIP`)

```sml
  (* Mutable constant-memory streaming GZIP decoder (supports concatenated multi-member `.gz` streams). *)
  type inflater

  (* Mutable constant-memory streaming GZIP encoder. *)
  type deflater

  (* Byte counters and completion status of a streaming GZIP codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* `newInflater {maxOutput}` allocates a constant-memory streaming GZIP decoder capped at `maxOutput` total bytes across all members. *)
  val newInflater : {maxOutput : IntInf.int option} -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit` in constant memory. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` ended cleanly on a verified GZIP member trailer boundary. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion flag of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater level` allocates a streaming GZIP encoder with `defaultHeader`. *)
  val newDeflater : Deflate.level -> deflater

  (* `newDeflaterWithHeader (level, hdr)` allocates a streaming GZIP encoder with explicit header `hdr`. *)
  val newDeflaterWithHeader : Deflate.level * header -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted GZIP bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes DEFLATE, writes the 8-byte CRC-32 + ISIZE trailer, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion flag of `def`. *)
  val deflaterStats : deflater -> stats
```

#### A.3 New `lib/compress/xz_sig.sml` (`XZ`)

```sml
(* Pure Standard ML XZ File Format v1.1.0 (`.xz` and `.tar.xz`) compression and
   bounded streaming decompression over `Lzma2`, `Bcj`, `Crc32`, and `Crc64`.

   Supports single-stream and concatenated multi-stream `.xz` files, all four
   XZ integrity check types (`None`, `Crc32`, `Crc64`, `Sha256`), chained
   filter pipelines (up to 4 filters: BCJ/Delta + LZMA2), Stream Padding,
   strict Index verification, and pre-allocation `maxDictSize` + `maxOutput`
   bomb caps.

   Area: Compression *)
signature XZ =
sig
  (* Mutable constant-memory streaming XZ decoder state. *)
  type inflater

  (* Mutable constant-memory streaming XZ encoder state. *)
  type deflater

  (* XZ integrity check type (`Stream Flags` byte 1, bits 0..3). *)
  datatype check =
      CheckNone    (* 0x00 *)
    | CheckCrc32   (* 0x01 *)
    | CheckCrc64   (* 0x04, default matching `xz` *)
    | CheckSha256  (* 0x0A *)

  (* Byte counters and completion status of a streaming XZ codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for XZ compression. *)
  type encode_options = {
    lzma2 : Lzma2.encode_options,
    filters : Bcj.filter list,
    check : check,
    blockSize : int option
  }

  (* Default XZ encode options: `Lzma2.defaultEncodeOptions`, no pre-filters, `CheckCrc64`, single block (`NONE`). *)
  val defaultEncodeOptions : encode_options

  (* Options for bounded XZ decompression. *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    verifyCheck : bool,
    concatenated : bool
  }

  (* Default XZ decode options: `maxOutput = SOME Deflate.defaultMaxOutput`, `maxDictSize = SOME Lzma.defaultMaxDictSize`, `verifyCheck = true`, `concatenated = true`. *)
  val defaultDecodeOptions : decode_options

  (* `isXz data` is `true` iff `data` starts with the 6-byte XZ magic `FD 37 7A 58 5A 00`.

     Example: `isXz (compress defaultEncodeOptions (Byte.stringToBytes "hello xz"))` *)
  val isXz : Word8Vector.vector -> bool

  (* `compress opts data` encodes `data` into a complete XZ v1.1.0 stream.

     Example: `decompress (compress defaultEncodeOptions (Byte.stringToBytes "hello xz world!")) = Byte.stringToBytes "hello xz world!"` *)
  val compress : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes an XZ stream under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on invalid headers, `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, `"XZ-CHECK"`, `"XZ-INDEX"`, or truncated streams. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes an XZ stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a constant-memory streaming XZ decoder configured by `opts`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` ended cleanly after a verified Stream Footer and optional 4-byte Stream Padding. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a streaming XZ encoder configured by `opts`. *)
  val newDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns emitted XZ bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the final Block, writes the Check, Index, and Stream Footer, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
```

#### A.4 New `lib/compress/lz4_sig.sml` (`LZ4`)

```sml
(* Pure Standard ML LZ4 Frame Format v1.6.4 (`.lz4` and `.tar.lz4`) and raw
   LZ4 block compression and bounded streaming decompression.

   Supports independent and dependent (linked 64 KiB history) blocks up to
   4 MiB, XXH32 header/block/content checksums, optional 64-bit content size,
   skippable frames (`0x184D2A50..0x184D2A5F`), concatenated multi-frame `.lz4`
   streams, and `maxBlockSize` + `maxOutput` bomb caps.

   Area: Compression *)
signature LZ4 =
sig
  (* Mutable constant-memory streaming LZ4 Frame decoder state. *)
  type inflater

  (* Mutable constant-memory streaming LZ4 Frame encoder state. *)
  type deflater

  (* LZ4 Frame maximum block size selector (`BD` bits 4..6). *)
  datatype block_max_size =
      Block64K
    | Block256K
    | Block1M
    | Block4M

  (* Byte counters and completion status of a streaming LZ4 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for LZ4 Frame compression. *)
  type encode_options = {
    blockMaxSize : block_max_size,
    blockIndependent : bool,
    blockChecksum : bool,
    contentChecksum : bool
  }

  (* Default LZ4 Frame encode options: `Block4M`, independent blocks, `contentChecksum = true`. *)
  val defaultEncodeOptions : encode_options

  (* Options for bounded LZ4 Frame decompression. *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxBlockSize : int option,
    verifyChecksums : bool
  }

  (* Default LZ4 Frame decode options: `maxOutput = SOME Deflate.defaultMaxOutput`, `maxBlockSize = SOME 4194304`, `verifyChecksums = true`. *)
  val defaultDecodeOptions : decode_options

  (* `isLz4 data` is `true` iff `data` starts with LZ4 Frame magic `04 22 4D 18` or a skippable frame magic.

     Example: `isLz4 (compress defaultEncodeOptions (Byte.stringToBytes "hello lz4"))` *)
  val isLz4 : Word8Vector.vector -> bool

  (* `compressBlock data` encodes `data` as a single raw LZ4 block (no frame header). *)
  val compressBlock : Word8Vector.vector -> Word8Vector.vector

  (* `decompressBlock {data, maxOutput}` decodes a single raw LZ4 block bounded by `maxOutput`.

     Example: `decompressBlock {data = compressBlock (Byte.stringToBytes "lz4 block lz4 block"), maxOutput = SOME 64} = Byte.stringToBytes "lz4 block lz4 block"` *)
  val decompressBlock : {data : Word8Vector.vector, maxOutput : int option} -> Word8Vector.vector

  (* `compress opts data` compresses `data` into a complete LZ4 Frame v1.6.4 stream.

     Example: `decompress (compress defaultEncodeOptions (Byte.stringToBytes "hello lz4 frame!")) = Byte.stringToBytes "hello lz4 frame!"` *)
  val compress : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a single- or multi-frame LZ4 stream under `defaultDecodeOptions`. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes an LZ4 stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a constant-memory streaming LZ4 Frame decoder. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` ended cleanly on a verified LZ4 frame EndMark + optional content checksum. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion flag of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a constant-memory streaming LZ4 Frame encoder. *)
  val newDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed LZ4 blocks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any partial block, emits EndMark + optional XXH32 content checksum, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion flag of `def`. *)
  val deflaterStats : deflater -> stats
end
```

#### A.5 Additive Unix `.Z` Support on `lib/compress/lzw_sig.sml` (`LZW`)

```sml
  (* `isUnixCompress data` is `true` iff `data` begins with Unix `compress` `.Z` magic `1F 9D`. *)
  val isUnixCompress : Word8Vector.vector -> bool

  (* `compressUnix {maxBits} data` encodes `data` in Unix `compress` `.Z` (`1F 9D` LSB-first 9..16-bit block-mode LZW) format.

     Example: `decompressUnix {maxOutput = SOME 1024} (compressUnix {maxBits = 16} (Byte.stringToBytes "unix compress .Z unix compress .Z")) = Byte.stringToBytes "unix compress .Z unix compress .Z"` *)
  val compressUnix : {maxBits : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressUnix {maxOutput} data` decodes a Unix `compress` `.Z` (`1F 9D`) stream bounded by `maxOutput`. *)
  val decompressUnix : {maxOutput : IntInf.int option} -> Word8Vector.vector -> Word8Vector.vector
```

---

### Part B: New `lib/tar` Archive Library (`RuneOnly`, `Area: Compression`)

#### B.0 `lib/tar/library.build`

```sml
requires binary collections unicode calendar compress pretty archive end
exports (signature TAR_FORMAT, structure TarFormat,
         signature TAR_CODEC, structure TarCodec,
         signature TAR, structure Tar,
         signature TAR_STREAM, structure TarStream,
         signature TAR_EDITOR, structure TarEditor,
         signature TAR_FS, structure TarFs)
annotate "demand" in
  tar_format_sig.sml
  tar_format.sml
  tar_codec_sig.sml
  tar_codec.sml
  tar_sig.sml
  tar.sml
  tar_stream_sig.sml
  tar_stream.sml
  tar_editor_sig.sml
  tar_editor.sml
  tar_fs_sig.sml
  tar_fs.sml
end
```

#### B.1 `lib/tar/tar_format_sig.sml` (`TAR_FORMAT`)

```sml
(* TAR wire-format types and codecs: V7, USTAR (POSIX.1-1988), OldGNU, GNU,
   PAX (POSIX.1-2001), and STAR; octal & GNU base-256 numerics; unsigned &
   signed header checksums; PAX `'x'`/`'g'` key-value records (nanosecond
   timestamps, xattrs, custom records); GNU `'L'`/`'K'` long names/links;
   and all four GNU sparse formats (OldGNU `'S'`, PAX 0.0, 0.1, 1.0).

   Area: Compression *)
signature TAR_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check = datatype ArchivePath.path_check

  (* Standard TAR 512-byte block size. *)
  val blockSize : int

  (* TAR archive dialect. *)
  datatype format =
      FormatV7
    | FormatUstar
    | FormatOldGnu
    | FormatGnu
    | FormatPax
    | FormatStar

  (* Logical TAR member type (`typeflag` byte). *)
  datatype entry_type =
      TypeRegular
    | TypeHardlink
    | TypeSymlink
    | TypeCharDev
    | TypeBlockDev
    | TypeDirectory
    | TypeFifo
    | TypeContiguous
    | TypeGnuSparse
    | TypeVolumeHeader
    | TypeOther of char

  (* One allocated data region inside a sparse TAR file. *)
  type sparse_entry = {
    offset : IntInf.int,
    length : IntInf.int
  }

  (* Decoded logical TAR entry metadata (after merging `'g'`/`'x'`/`'L'`/`'K'`/sparse headers). *)
  type header = {
    format : format,
    entryType : entry_type,
    name : string,
    linkName : string,
    mode : Word32.word,
    uid : IntInf.int,
    gid : IntInf.int,
    uname : string,
    gname : string,
    size : IntInf.int,
    physicalSize : IntInf.int,
    mtime : DateTime.instant,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    sparseMap : sparse_entry list option,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  (* Raw parsed 512-byte block before merging metadata extensions (`'x'`, `'g'`, `'L'`, `'K'`). *)
  datatype raw_block =
      ZeroBlock
    | PaxLocalBlock of {size : IntInf.int}
    | PaxGlobalBlock of {size : IntInf.int}
    | GnuLongNameBlock of {size : IntInf.int}
    | GnuLongLinkBlock of {size : IntInf.int}
    | EntryBlock of {
        header : header,
        oldGnuSparse : sparse_entry list,
        oldGnuSparseExtended : bool,
        oldGnuRealSize : IntInf.int option
      }

  (* ---- Block, Checksum, PAX & Sparse Codecs ---- *)

  (* `isZeroBlock v` is `true` iff all 512 bytes of `v` are `0w0`. *)
  val isZeroBlock : Word8Vector.vector -> bool

  (* `padToBlock n` rounds byte count `n` up to the next multiple of `512`.

     Example: `padToBlock (IntInf.fromInt 513) = IntInf.fromInt 1024` *)
  val padToBlock : IntInf.int -> IntInf.int

  (* `formatName f` returns a human-readable dialect label (`"PAX"`, `"USTAR"`, `"GNU"`, ...). *)
  val formatName : format -> string

  (* `parseRawBlock block512` parses and checksum-verifies one 512-byte TAR header block. *)
  val parseRawBlock : Word8Vector.vector -> raw_block

  (* `parseOldGnuSparseExt block512` parses one 512-byte OldGNU sparse extension block (up to 21 entries + `isExtended` flag). *)
  val parseOldGnuSparseExt : Word8Vector.vector -> {entries : sparse_entry list, extended : bool}

  (* `parsePaxRecords {data, maxRecords}` parses a PAX `'x'` or `'g'` payload into `(key, value)` pairs.

     Example: `parsePaxRecords {data = Byte.stringToBytes "11 path=a\n", maxRecords = 64} = [("path", "a")]` *)
  val parsePaxRecords : {data : Word8Vector.vector, maxRecords : int} -> (string * string) list

  (* `encodePaxRecords recs` serializes `(key, value)` pairs into exact length-prefixed PAX records. *)
  val encodePaxRecords : (string * string) list -> Word8Vector.vector

  (* `parsePaxTimestamp s` parses a PAX floating-decimal Unix timestamp (with optional sign and nanoseconds) into `DateTime.instant`. *)
  val parsePaxTimestamp : string -> DateTime.instant option

  (* `formatPaxTimestamp inst` formats `DateTime.instant` as a minimal canonical PAX decimal timestamp. *)
  val formatPaxTimestamp : DateTime.instant -> string

  (* `validateSparseMap {entries, realSize, physicalSize, maxEntries}` verifies monotonicity, non-overlap, and bounds of a sparse map. *)
  val validateSparseMap : {
    entries : sparse_entry list,
    realSize : IntInf.int,
    physicalSize : IntInf.int,
    maxEntries : int
  } -> unit

  (* `encodePaxSparse10Prefix {entries}` encodes a GNU PAX 1.0 sparse map prefix padded to a 512-byte block boundary. *)
  val encodePaxSparse10Prefix : sparse_entry list -> Word8Vector.vector

  (* `parsePaxSparse10Prefix {data, maxEntries}` parses a GNU PAX 1.0 sparse map prefix, returning `(entries, dataOffset)`. *)
  val parsePaxSparse10Prefix : {data : Word8Vector.vector, maxEntries : int} -> sparse_entry list * int

  (* `applyMetadata {base, globalPax, localPax, longName, longLink, oldGnuSparse, oldGnuRealSize, maxSparseEntries}` merges metadata records onto `base`. *)
  val applyMetadata : {
    base : header,
    globalPax : (string * string) list,
    localPax : (string * string) list,
    longName : string option,
    longLink : string option,
    oldGnuSparse : sparse_entry list,
    oldGnuRealSize : IntInf.int option,
    maxSparseEntries : int
  } -> header * {isPaxSparse10 : bool}

  (* `encodeHeaderBlocks {format, header}` encodes one logical TAR entry (emitting `'x'`/`'L'`/`'K'` metadata headers when needed) into 512-byte-aligned header bytes. *)
  val encodeHeaderBlocks : {format : format, header : header} -> Word8Vector.vector

  (* `endOfArchiveBlocks` is the standard 1024-byte (two zero blocks) TAR End-Of-Archive trailer. *)
  val endOfArchiveBlocks : Word8Vector.vector

  (* `isRootDotPath s` is `true` for canonical `"."` / `"./"` root directory entries produced by `tar -cf a.tar .`. *)
  val isRootDotPath : string -> bool

  (* `validateSafePath name` validates and normalizes a TAR member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
```

#### B.2 `lib/tar/tar_codec_sig.sml` (`TAR_CODEC`)

```sml
(* Outer compression auto-detection and unified streaming wrap/unwrap layer for
   `lib/tar` across Uncompressed, GZIP, BZip2, XZ, Zstandard, LZ4, LZMA, and
   Unix `.Z` (`compress`).

   Area: Compression *)
signature TAR_CODEC =
sig
  (* Outer compression format wrapping a TAR byte stream. *)
  datatype compression =
      Uncompressed
    | Gzip of Deflate.level
    | Bzip2 of int
    | Xz of Xz.encode_options
    | Zstd of Zstd.encode_options
    | Lz4 of Lz4.encode_options
    | Lzma of Lzma.encode_options
    | UnixCompress

  (* Mutable streaming outer decoder state. *)
  type decoder

  (* Mutable streaming outer encoder state. *)
  type encoder

  (* Bounds enforced during outer stream decompression. *)
  type decode_limits = {
    maxStreamBytes : IntInf.int option,
    maxDictSize : int,
    maxLz4BlockSize : int
  }

  (* Default decode limits: `maxStreamBytes = SOME 1 GiB`, `maxDictSize = 64 MiB`, `maxLz4BlockSize = 4 MiB`. *)
  val defaultDecodeLimits : decode_limits

  (* `compressionName c` returns a short display name (`"none"`, `"gzip"`, `"bzip2"`, `"xz"`, `"zstd"`, `"lz4"`, `"lzma"`, `"compress"`). *)
  val compressionName : compression -> string

  (* `detectCompression headerBytes` sniffs outer compression from the leading magic bytes (first >= 6 bytes).

     Example: `detectCompression (Gzip.compress Deflate.Default (Byte.stringToBytes "tar")) = Gzip Deflate.Default` *)
  val detectCompression : Word8Vector.vector -> compression

  (* `compressionFromPath path` infers outer compression from common tarball suffixes (`.tar.gz`, `.tgz`, `.tar.xz`, `.txz`, `.tar.bz2`, `.tar.zst`, `.tar.lz4`, `.tar.lzma`, `.tar.Z`, `.tar`).

     Example: `compressionName (compressionFromPath "release.tar.xz") = "xz"` *)
  val compressionFromPath : string -> compression

  (* `compressBytes c data` wraps raw TAR bytes `data` in outer compression `c`. *)
  val compressBytes : compression -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressBytes {compression, limits} data` unwraps outer compression `compression` under `limits`. *)
  val decompressBytes : {compression : compression, limits : decode_limits} -> Word8Vector.vector -> Word8Vector.vector

  (* `newDecoder {compression, limits}` allocates a streaming outer decoder for `compression`. *)
  val newDecoder : {compression : compression, limits : decode_limits} -> decoder

  (* `decodeChunk (dec, sl)` feeds compressed bytes `sl` and returns decoded TAR bytes + completion flag. *)
  val decodeChunk : decoder * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `finishDecode dec` asserts clean stream termination and verified outer checksums. *)
  val finishDecode : decoder -> unit

  (* `newEncoder c` allocates a streaming outer encoder for `c`. *)
  val newEncoder : compression -> encoder

  (* `encodeChunk (enc, sl)` feeds raw TAR bytes `sl` and returns compressed output chunks. *)
  val encodeChunk : encoder * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishEncode enc` flushes the outer stream, writes its footer/checksum, and seals `enc`. *)
  val finishEncode : encoder -> Word8Vector.vector
end
```

#### B.3 `lib/tar/tar_sig.sml` (`TAR`)

```sml
(* Safe-by-default random-access TAR archive reader (with transparent outer
   compression auto-detection), validator, sparse-file handler, inspector,
   and one-shot creator across V7, USTAR, OldGNU, GNU, POSIX PAX, and STAR.

   Area: Compression *)
signature TAR =
sig
  (* An open random-access TAR archive (backed directly by `ArchiveIo.source` for `.tar` or bounded decoded stream for compressed tarballs). *)
  type archive

  (* Structured failure categories raised by `Tar`, `TarStream`, `TarEditor`, and `TarFs`. *)
  datatype error_kind =
      NotATar
    | Truncated
    | CorruptHeader
    | CorruptPax
    | CorruptSparse
    | DuplicateEntry
    | UnsafePath of TarFormat.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | DictLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedFeature of string
    | IoError

  (* Raised on malformed tarballs, security-limit violations, or I/O errors. *)
  exception TarError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Resource and security limits enforced during open, decode, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxStreamBytes : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxMetaBytes : int,
    maxPaxRecords : int,
    maxSparseEntries : int,
    maxDictSize : int,
    maxLz4BlockSize : int,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool,
    requireTwoZeroBlocks : bool
  }

  (* Safe general-purpose default limits (caps entries, entry/total sizes, sparse holes, PAX meta, XZ/LZ4 memory). *)
  val defaultLimits : limits

  (* Strict POSIX limits (forbids trailing non-zero bytes, duplicate names, requires two zero EOA blocks). *)
  val strictLimits : limits

  (* Lenient recovery limits (larger quotas while preserving OOM & sparse bomb guards). *)
  val lenientLimits : limits

  (* Options for opening and reading a TAR archive. *)
  type read_options = {
    limits : limits,
    compressionOverride : TarCodec.compression option
  }

  (* Default read options: `defaultLimits`, auto-detected outer compression. *)
  val defaultReadOptions : read_options

  (* Metadata for one entry indexed in a TAR archive. *)
  type entry = {
    index : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    header : TarFormat.header,
    name : string,
    entryType : TarFormat.entry_type,
    linkName : string,
    mode : Word32.word,
    uid : IntInf.int,
    gid : IntInf.int,
    uname : string,
    gname : string,
    size : IntInf.int,
    physicalSize : IntInf.int,
    mtime : DateTime.instant,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    sparseMap : TarFormat.sparse_entry list option,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  (* Severity of an archive validation finding. *)
  datatype issue_severity = SeverityError | SeverityWarning

  (* One structured finding returned by `validate`. *)
  type validation_issue = {
    severity : issue_severity,
    kind : error_kind,
    entry : string option,
    message : string
  }

  (* Summary returned by `validate`. *)
  type validation_report = {
    valid : bool,
    issues : validation_issue list
  }

  (* Options for creating or writing a TAR archive. *)
  type write_options = {
    format : TarFormat.format,
    compression : TarCodec.compression,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool
  }

  (* Default write options: `FormatPax`, `Uncompressed`. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, `FormatPax`, pinned 1970-01-01 epoch, uid/gid 0, canonical perms. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    entryType : TarFormat.entry_type,
    linkName : string,
    mode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    uname : string,
    gname : string,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "src/main.sml") = "src/main.sml"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory `.tar` or compressed tarball under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory tarball under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens an on-disk `.tar` or compressed tarball under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens an on-disk tarball under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens a tarball backed by `src` under `opts`. *)
  val openSource : read_options -> ArchiveIo.source -> archive

  (* `close arch` closes the underlying `ArchiveIo.source` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `compression arch` returns the detected or configured outer compression of `arch`. *)
  val compression : archive -> TarCodec.compression

  (* `entryCount arch` returns the number of entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all entries of `arch` in archive order. *)
  val entries : archive -> entry list

  (* `entryAt (arch, i)` returns the `i`-th entry (0-based). *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `validate arch` performs a non-throwing structural and security audit of `arch`. *)
  val validate : archive -> validation_report

  (* `toPretty arch` renders a `tar -tv`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` reads the logical bytes of `e` (expanding sparse holes with zeros within `maxEntryUncompressed`).

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi tar"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi tar"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and decodes it as strict UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams logical chunks of `e` (expanding sparse holes in O(1) memory) to `emit`. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamRawPayload (arch, e, emit)` streams the raw stored on-disk payload bytes of `e` without expanding sparse holes. *)
  val streamRawPayload : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete `.tar` (or compressed tarball) in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete tarball directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit
end
```

#### B.4 `lib/tar/tar_stream_sig.sml` (`TAR_STREAM`)

```sml
(* Constant-memory non-seeking TAR streaming writer (supporting raw `.tar` and
   streaming `.tar.{gz,bz2,xz,zst,lz4}`, PAX 1.0 sparse entries, and raw copy)
   and 1-byte-chunk-invariant pull reader streaming directly off pipes.

   Area: Compression *)
signature TAR_STREAM =
sig
  (* Mutable streaming TAR writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks in O(1) memory. *)
  type entry_writer

  (* Mutable pull-based sequential TAR reader (auto-detects outer compression). *)
  type reader

  (* Handle for reading one streamed entry's logical bytes sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader`. *)
  type stream_summary = {
    entriesRead : int,
    compression : TarCodec.compression
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a constant-memory streaming TAR writer targeting `sink` (seekable or non-seekable pipe). *)
  val newWriter : Tar.write_options -> ArchiveIo.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming TAR writer. *)
  val writeToFile : Tar.write_options -> string -> writer

  (* `writeToOutstream opts outs` wraps a non-seekable `BinIO.outstream` as a streaming TAR writer. *)
  val writeToOutstream : Tar.write_options -> BinIO.outstream -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the tarball bytes.

     Example: `let val (w, done) = writeToBytes Tar.defaultWriteOptions in addEntry w (Tar.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Tar.entryCount (Tar.openBytes (done ())) end = 1` *)
  val writeToBytes : Tar.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Tar.entry_header * Word8Vector.vector -> unit

  (* `addSparseEntry w {header, realSize, regions}` writes a GNU PAX 1.0 sparse file whose allocated data spans are `regions`. *)
  val addSparseEntry :
    writer -> {
      header : Tar.entry_header,
      realSize : IntInf.int,
      regions : {offset : IntInf.int, data : Word8Vector.vector} list
    } -> unit

  (* `addDirectory w name` writes a directory entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a symbolic link entry. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addHardlink w {name, target}` writes a hard link entry. *)
  val addHardlink : writer -> {name : string, target : string} -> unit

  (* `beginEntry w (hdr, size)` begins streaming exactly `size` uncompressed bytes in O(1) memory. *)
  val beginEntry : writer -> Tar.entry_header * IntInf.int -> entry_writer

  (* `writeChunk (ew, sl)` streams uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` asserts exact `size` bytes were written, emits 512-byte padding, and closes `ew`. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e, overrideOpt)` copies `e`'s payload directly from `arch` into `w` in constant memory with optional header override. *)
  val copyRawEntry : writer -> Tar.archive * Tar.entry * Tar.entry_header option -> unit

  (* `finishWriter w` emits the 1024-byte zero EOA trailer, finishes outer compression, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Streaming Pull Reader (O(1) Memory, 1-Byte Chunk Invariant) ---- *)

  (* `newReader opts pullChunk` creates a sequential pull reader over `pullChunk` (auto-detecting outer compression from leading bytes). *)
  val newReader : Tar.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull reader over `BinIO.instream`. *)
  val readFromInstream : Tar.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull reader over `data`. *)
  val readFromBytes : Tar.read_options -> Word8Vector.vector -> reader

  (* `nextEntry r` advances to the next member header in `r`, returning `NONE` at EOA. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the decoded `TarFormat.header` of `se`. *)
  val entryInfo : stream_entry -> TarFormat.header

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` logical bytes from `se` (expanding sparse holes in O(1) memory). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains all remaining logical bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread payload and padding bytes of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` drains to EOA, verifies outer stream integrity/checksums, and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
```

#### B.5 `lib/tar/tar_editor_sig.sml` (`TAR_EDITOR`)

```sml
(* Surgical lossless TAR archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata & PAX record patches, dialect
   conversion, and outer recompression while streaming untouched entries raw,
   committing crash-atomically, and supporting O(delta) append onto
   uncompressed `.tar` files.

   Area: Compression *)
signature TAR_EDITOR =
sig
  (* Mutable transactional edit session over an existing TAR archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | Replace of string
    | Add of string
    | Remove of string

  (* Summary of queued edits before committing. *)
  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    mode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    uname : string option,
    gname : string option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    xattrs : (string * Word8Vector.vector) list option,
    paxRecords : (string * string) list option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory tarball for surgical editing under `Tar.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory tarball for editing under `opts`. *)
  val openBytesWith : Tar.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk tarball for surgical editing under `Tar.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk tarball for editing under `opts`. *)
  val openFileWith : Tar.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Tar.archive` (does not close `arch`). *)
  val openArchive : Tar.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Tar.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Tar.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a symbolic link entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addHardlink ed {name, target}` queues adding a hard link entry. *)
  val addHardlink : editor -> {name : string, target : string} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/bytes (mirroring `tar -u`). *)
  val updateBytes : editor -> Tar.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries. *)
  val freshenBytes : editor -> Tar.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (Tar.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (streaming payload raw). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries. *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating timestamps, permissions, ownership, xattrs, or PAX records on `name`. *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `plan ed` returns a non-mutating summary of all queued edits. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated tarball into a new byte vector.

     Example: `let val a0 = Tar.createBytes Tar.defaultWriteOptions [{header = Tar.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Tar.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Tar.defaultWriteOptions ed in Tar.entryCount (Tar.openBytes a1) end = 2` *)
  val commitToBytes : Tar.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated tarball to `outPath` (leaving source intact). *)
  val commitToFile : Tar.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `ArchiveIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Tar.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(delta) directly over the trailing zero EOA blocks of an uncompressed `.tar`.

     Falls back cleanly to `commitAtomic` for compressed tarballs or archives with global PAX headers. *)
  val appendToFile : Tar.write_options -> string -> Tar.entry_spec list -> unit
end
```

#### B.6 `lib/tar/tar_fs_sig.sml` (`TAR_FS`)

```sml
(* PEP 706 / CVE-2007-4559 hardened filesystem extraction (including O(1)-memory
   streaming pipe extraction) and deterministic sorted directory packing for
   `lib/tar` built over `ArchiveFs`.

   Enforces Zip-Slip containment (safely handling `"."`/`"./"` root entries),
   symlink-jail isolation, hardlink-jail isolation, device/FIFO rejection,
   setuid/setgid stripping, and `Tar.limits` quotas across regular files and
   expanded sparse holes.

   Area: Compression *)
signature TAR_FS =
sig
  (* Policy when an extraction target path already exists on disk (shared with `ArchiveFs`). *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy

  (* Policy for symbolic links encountered during extraction (shared with `ArchiveFs`). *)
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy

  (* Policy for symbolic links encountered during directory packing (shared with `ArchiveFs`). *)
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  (* Policy for hard links (`TypeHardlink`) encountered during extraction. *)
  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  (* Policy for device nodes and FIFOs (`TypeCharDev`, `TypeBlockDev`, `TypeFifo`) during extraction. *)
  datatype special_file_policy =
      SpecialReject
    | SpecialIgnore

  (* Summary returned by TAR directory extraction routines (extends `ArchiveFs.extract_report` with `hardlinksCreated`). *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    hardlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Options for extracting a tarball to a directory. *)
  type extract_options = {
    readOptions : Tar.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    hardlinks : hardlink_extract_policy,
    specialFiles : special_file_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (TarFormat.header -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, `HardlinkReject`, `SpecialReject`, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into a tarball. *)
  type pack_options = {
    writeOptions : Tar.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    detectHardlinks : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Tar.defaultWriteOptions`, `PackFollow`, empty dirs included, hardlink detection enabled. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Tar.archive, destDir : string} -> extract_report

  (* `extractStreamToDir opts {reader, destDir}` safely extracts a streaming `TarStream.reader` directly to `destDir` in O(1) memory. *)
  val extractStreamToDir : extract_options -> {reader : TarStream.reader, destDir : string} -> extract_report

  (* `extractFileToDir opts {path, destDir}` streams and safely extracts on-disk tarball `path` (`.tar`, `.tar.gz`, `.tar.xz`, `.tar.zst`, `.tar.bz2`, `.tar.lz4`, ...) directly to `destDir`. *)
  val extractFileToDir : extract_options -> {path : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outPath}` deterministically packs `sourceDir` into `outPath` in O(1) memory (auto-selecting compression if configured in `writeOptions`). *)
  val packDir : pack_options -> {sourceDir : string, outPath : string} -> unit

  (* `packPaths opts {items, outPath}` packs explicit `(archiveName, diskPath)` pairs into `outPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outPath : string} -> unit
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan

### 1. Embedded Offline Unit & Property Suites (`M1`-`M10`)

- **`tests/lib/compress/crc64.sml`:** Check(`"123456789"`) =
  `0x995DC9BBDF1939FA`, empty/single-byte/slice/mutable-array-slice/incremental
  equivalence.
- **`tests/lib/compress/gzip_stream.sml`:** 1-byte, 7-byte, and 251-byte
  streaming chunk invariance for single-member and concatenated multi-member
  GZIP streams, header flags (`FHCRC`/`FEXTRA`/`FNAME`/`FCOMMENT`), trailer
  CRC-32/ISIZE rejection, `maxOutput` bomb cap.
- **`tests/lib/compress/lzw_unix.sml`:** Unix `compress` `.Z` (`1F 9D`)
  round-trips across `maxBits = 9, 12, 16`, block-mode clear code `256` +
  8-code alignment on long payloads, KwKwK pattern, `maxOutput` bomb cap.
- **`tests/lib/compress/xz.sml`:**
  - All 4 Check types (`CheckNone`, `CheckCrc32`, `CheckCrc64`, `CheckSha256`),
  - Chained filters (`BCJ X86 + LZMA2`, `ARM64 + LZMA2`, `Delta 4 + LZMA2`),
  - Multi-block streams + concatenated multi-stream `.xz` with 4-byte Stream
    Padding,
  - 1-byte and 7-byte streaming chunk invariance,
  - `maxDictSize` OOM cap (4 GiB dictProp rejected BEFORE allocation!),
    `maxOutput` bomb cap, corrupt Check/Index/Footer rejection.
- **`tests/lib/compress/lz4.sml`:**
  - Raw `compressBlock`/`decompressBlock` round-trips,
  - Independent & dependent (linked 64 KiB history) frames across `Block64K`..
    `Block4M`, block checksums + content checksums, skippable frames,
    concatenated multi-frame `.lz4`,
  - 1-byte and 7-byte streaming chunk invariance,
  - `maxBlockSize` / `maxOutput` bomb caps and XXH32 mismatch rejection.
- **`tests/lib/tar/`:**
  - `format.sml`: all 6 dialects (V7, USTAR, OldGNU, GNU, PAX, STAR), unsigned
    & signed header checksums, octal & GNU base-256 positive/negative numerics,
    PAX `'x'`/`'g'` records + nanosecond timestamps + `SCHILY.xattr.*` +
    `LIBARCHIVE.xattr.*`, GNU `'L'`/`'K'` long names/links, all 4 sparse formats
    (OldGNU `'S'`, PAX `0.0`, `0.1`, `1.0`) + invalid/overlapping sparse map
    rejection.
  - `codec.sml`: magic detection, path extension mapping, streaming wrap/unwrap
    round-trips across all 8 outer compressions (`Uncompressed`, `Gzip`,
    `Bzip2`, `Xz`, `Zstd`, `Lz4`, `Lzma`, `UnixCompress`).
  - `core.sml` & `dialects_and_sparse.sml`: empty archive, all 6 dialects,
    > 255-byte UTF-8 paths & symlink targets, nanosecond timestamps, sparse
    hole expansion & `sparseMap` inspection, `defaultLimits`/`strictLimits`/
    `lenientLimits`, `validate`, `Pretty.doc` `tar -tv` listing, reproducible
    determinism across all compressions.
  - `stream_editor_fs.sml`: O(1)-memory non-seeking pipe `TarStream` writer &
    1-byte-chunk pull reader across `.tar`, `.tar.gz`, `.tar.bz2`, `.tar.xz`,
    `.tar.zst`, `.tar.lz4`; PAX 1.0 `addSparseEntry`; `TarEditor` add/replace/
    update/freshen/remove/rename/stripPaths/setMetadata/dialect & compression
    conversion/`commitAtomic`/$O(\Delta)$ `appendToFile` on uncompressed `.tar`;
    `TarFs` recursive pack (with `(dev, ino)` hardlink detection) & streaming
    extract, safe `"."`/`"./"` root handling, and PEP 706 / CVE-2007-4559
    Zip-Slip, symlink-jail, hardlink-jail, and device-node blocking!
  - `props.sml`: deterministic seeded randomized property tests:
    - `Xz`, `Lz4`, streaming `Gzip`, and Unix `.Z` `Lzw` 7-byte chunk
      round-trips,
    - `Tar` <-> `TarStream` 1-byte-pull equivalence across dialects & outer
      compressions,
    - `TarEditor` random edits matching a pure reference model.

### 2. Well-Known Conformance Corpora & Live Multi-Engine Differential Suite (`bin/rune-external tarconf`, `M10`)

Wired into `tests/runner/tarconf.sml` and `tests/runner/external-main.sml`
supporting `--no-oracle`, `--require-oracles`, `--tar-bin`, `--bsdtar-bin`,
`--python-bin`, `--xz-bin`, `--lz4-bin`, `--compress-bin`, `--go-tar-dir`,
`--libarchive-dir`, `--commons-dir`, `--corpus-dir`, `--only GROUP`, and
`--list`:

1. **`offline-go-and-libarchive-golden` (`--no-oracle` deterministic):**
   - Embedded official **Go `archive/tar/testdata`** fixtures (`v7.tar`,
     `ustar.tar`, `gnu.tar`, `pax.tar`, `pax-global-records.tar`,
     `pax-records.tar`, `star.tar`, `sparse-formats.tar` covering OldGNU +
     PAX 0.0/0.1/1.0, `xattrs.tar`, `hardlink.tar`, `gnu-utf8.tar`,
     `neg-size.tar` negative check, `pax-bad-hdr-file.tar` negative check) +
     authentic `.tar.gz`, `.tar.bz2`, `.tar.xz` (CRC-64 + BCJ+LZMA2 + SHA-256),
     `.tar.zst`, `.tar.lz4`, and `.tar.Z` golden fixtures!
2. **`external-corpora` (auto-discovered via `--go-tar-dir` / `--libarchive-dir` / `--commons-dir` / `--corpus-dir`):**
   - Walks the full Go `archive/tar/testdata` (~40 `.tar` files) and
     `libarchive` TAR/XZ/LZ4 fixtures!
3. **`oracle-gnu-tar` (Live Bidirectional GNU `tar` 1.35):**
   - **Reference -> Rune:** GNU `tar` creating `--format=v7`, `ustar`,
     `oldgnu`, `gnu`, `posix` (PAX), `--sparse` (PAX 1.0, 0.1, 0.0), long
     >200-byte UTF-8 paths/links, hardlinks, symlinks, `--gzip`, `--bzip2`,
     `--xz`, `--zstd` -> decoded & verified by Rune `Tar` + `TarStream`!
   - **Rune -> Reference:** GNU `tar -tf` / `tar -xf` verifying Rune-created
     V7/USTAR/GNU/PAX tarballs, PAX 1.0 sparse files, xattrs, `.tar.gz`/
     `.tar.bz2`/`.tar.xz`/`.tar.zst`, `TarEditor`, and $O(\Delta)$ `appendToFile`!
4. **`oracle-libarchive` (Live Bidirectional `bsdtar` 3.7.2):**
   - Bidirectional `.tar`, `.tar.gz`, `.tar.bz2`, `.tar.xz`, `.tar.zst`,
     `.tar.lz4`, `.tar.Z`, PAX nanosecond timestamps, xattrs, and sparse files!
5. **`oracle-python-tarfile` (Live Bidirectional Python 3 `tarfile` + PEP 706):**
   - Bidirectional verification of USTAR/GNU/PAX + `.tar.gz`/`.tar.bz2`/
     `.tar.xz` including Python 3.12's strict `extractall(filter="data")`!
6. **`oracle-xz-lz4-compress` (Live Standalone `xz` 5.4.5, `lz4` 1.9.4, `ncompress` 5.0):**
   - Direct bidirectional standalone verification of `Xz` (CRC-32, CRC-64,
     SHA-256, BCJ+LZMA2, ARM64+LZMA2, Delta+LZMA2, multi-stream), `Lz4`
     (64K..4M, independent & linked `-BD`, block/content checksums), and Unix
     `.Z` `Lzw`!

### 3. 16 MiB Fixed-Heap Bomb Proof (`tar/@bomb-bound`) & Benchmarks (`M10`)

- `tests/runner/tar-bomb-bound.sml` runs under `--heap-size 16777216` (16 MiB)
  and asserts clean `TarError` / `CompressError` rejection across **15
  adversarial attack classes**:
  1. High-ratio `.tar.gz` decompression bomb,
  2. High-ratio `.tar.xz` decompression bomb,
  3. High-ratio `.tar.lz4` decompression bomb,
  4. High-ratio `.tar.zst` decompression bomb,
  5. High-ratio `.tar.Z` LZW decompression bomb,
  6. **Uncompressed TAR sparse-file bomb** (`GNU.sparse.realsize = 100 GiB` in
     < 2 KiB `.tar`!),
  7. Crafted `XZ` 4 GiB LZMA2 dictionary OOM bomb (rejected before allocation),
  8. Crafted `PAX` `'x'` 2 GiB metadata header OOM bomb (`HeaderLimitExceeded`),
  9. Crafted GNU `'L'` long-name OOM bomb (`HeaderLimitExceeded`),
  10. Overlapping / non-monotonic / out-of-bounds sparse map (`CorruptSparse`),
  11. Entry-count metadata flood (> `maxEntries`),
  12. Corrupt header checksum / negative size (`neg-size.tar`) / bad `XZ`
      CRC-64 & `LZ4` XXH32 checksums,
  13. Zip-Slip traversal (`../../evil`, `/etc/passwd`, PAX `path` traversal,
      NUL byte),
  14. Two-entry symlink-jail escape (`lnk -> ../../tmp` + `lnk/pwn`) +
      hardlink-jail escape (`hl -> ../../etc/passwd`),
  15. Device node / FIFO (`TypeCharDev`/`TypeBlockDev`/`TypeFifo`) rejected by
      default `SpecialReject`.
- `tests/lib/tar/bench.sml`: deterministic `-O2 --count` benchmark covering
  `Xz`, `Lz4`, streaming `Gzip`, 100-entry PAX `.tar` / `.tar.gz` / `.tar.xz` /
  `.tar.lz4` creation, O(1)-memory streaming pull scan, and `TarEditor`
  surgical update + $O(\Delta)$ `appendToFile`.

### 4. Standalone `RuneOnly` Examples, Wiring & Documentation (`M11`)

Three standalone `RuneOnly` examples under `examples/tar/` registered in
`tests/runner/exampleprojects.sml`:

1. **`examples/tar/inspect_and_extract.{build,sml}`:** opens a PAX `.tar.xz`
   archive with UTF-8 paths, nanosecond timestamps, xattrs, and safe relative
   symlinks, prints its `Pretty.doc` `tar -tv` listing, validates it, and
   streams it safely to disk via `TarFs.extractStreamToDir`.
2. **`examples/tar/streaming_and_sparse.{build,sml}`:** streams deterministic
   reproducible `.tar.gz`, `.tar.xz` (BCJ+LZMA2 + CRC-64), `.tar.zst`, and
   `.tar.lz4` tarballs containing PAX 1.0 sparse files via `TarStream`, and
   verifies every byte through the 1-byte-chunk pull reader.
3. **`examples/tar/surgical_update_and_repack.{build,sml}`:** surgically edits
   a `.tar` archive with `TarEditor` (renames, patches PAX xattrs/timestamps,
   replaces, removes, runs $O(\Delta)$ `appendToFile`, converts to `.tar.zst`
   and `.tar.xz` atomically), and repacks cleanly across `lib/tar`, `lib/7z`,
   `lib/zip`, `lib/arj`, and `lib/lha` over shared `lib/archive`!

Wiring checklist for `M11`:
- `lib/compress/{library.build,README.md,crc64{_sig,}.sml,gzip{_sig,}.sml,xz{_sig,}.sml,lz4_xxh32.sml,lz4{_sig,}.sml,lzw{_sig,}.sml}`
- `lib/tar/{library.build,README.md,tar_*_sig.sml,tar_*.sml}`
- `Makefile` (`REPL_LIBS`, `docs_lib` for both `compress` (`--library-docs digest ../digest`) and `tar`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`, `bin/rune-external`)
- `AGENTS.md` (add `lib/tar` and `examples/tar/` to the `RuneOnly` policy list)
- `tests/runner/{tools,exampleprojects,external-main,tarconf,tar-bomb-bound}.sml` (`exampleLibraries "compress"` + `"tar"`, `replLibs`, `tar/@bomb-bound`)
- `make docs && make check-docs` (generates `docs/lib/tar/`, updates
  `docs/lib/compress/`, and `docs/lib/README.md`)
- Full regression across `lib/compress/*`, `lib/archive/*`, `lib/zip/*`,
  `lib/arj/*`, `lib/lha/*`, `lib/7z/*`, `lib/tar/*`,
  `lib/examples/{zip,arj,lha,7z,tar}/*`, `examples/inventory`, `zipconf`,
  `arjconf`, `lhaconf`, `sevenzipconf`, `tarconf`, and downstream
  `lib/{png,tiff,svg,pdf}/*`.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Subtle XZ Index `UnpaddedSize` or 4-byte Block/Stream Padding mismatch vs `xz` 5.4.5 | Medium | High | Compute exact `UnpaddedSize = headerLen + compressedLen + checkSize` (excluding 0..3 pad bytes!) and verify bidirectionally against `xz -t`, `xz -lv`, and `bsdtar` across single/multi-block & chained filters. |
| LZ4 dependent-block (`B.Indep = 0`) 64 KiB cross-block history or XXH32 checksum edge cases | Medium | High | Test both `-BI` (independent) and `-BD` (linked) blocks across > 128 KiB multi-block payloads bidirectionally against official `lz4 1.9.4`. |
| Subtle PAX `'g'` global record override/clear (`key=`) or GNU PAX 1.0 sparse map 512-byte padding bug | Medium | High | Verify directly against Go `archive/tar/testdata` (`pax-global-records.tar`, `sparse-formats.tar` covering all 4 sparse formats) and live GNU `tar` 1.35 + `bsdtar`. |
| Uncompressed sparse-file bomb (`realsize = 100 GiB`) bypassing outer compression caps | Medium | High | Enforce `maxEntryUncompressed`, `maxTotalUncompressed`, and `maxSparseEntries` on `realSize` BEFORE materializing holes; cover explicitly in 16 MiB `tar/@bomb-bound`. |
| Streaming `Gzip` multi-member boundary regression on existing `lib/compress` / `svg` / `pdf` callers | Low | High | Preserve every existing `Gzip` signature unchanged, delegate streaming inflate/deflate cleanly to `DeflateStream`, and gate `M1` on 100% green `lib/compress/*`, `lib/svg/*`, and `lib/pdf/*`. |
| Tarball root `"."` / `"./"` entries (standard `tar -cf a.tar .`) wrongly failing Zip-Slip check | Low | Medium | Recognize normalized root `"."` / `"./"` directory entries cleanly in `TarFormat.isRootDotPath` and skip them safely in `TarFs.extractToDir` while keeping every `..` / absolute / drive check strict. |

---

## At the close

All milestones `M0`-`M11` landed cleanly in pure 7-bit ASCII Standard ML '97 with zero `_prim`, zero `RUNE_LINT=2` warnings, zero modifications to `lib/archive` or `lib/digest`, and zero compiler `.plan` or `tests/runner/libhosts.sml` churn:

- **`lib/compress` (`M1`-`M3`, Tier B `Ordinary`, `requires binary collections digest end`):**
  - Added `Crc64 :> CRC64` (ECMA-182 CRC-64-XZ, `0x995DC9BBDF1939FA` check vector).
  - Upgraded `Gzip :> GZIP` with constant-memory streaming `inflater` (1-byte chunk invariant, multi-member `.gz`, all RFC 1952 header flags, `CRC32`/`ISIZE` verification, `maxOutput` cap) and `deflater` over `DeflateStream`.
  - Added Unix `compress` `.Z` (`1F 9D` LSB-first 9..16-bit block-mode LZW with 8-code group alignment and `gzip/unlzw.c` 9-bit `CLEAR` compatibility) to `Lzw`.
  - Implemented `Xz :> XZ` (XZ File Format v1.1.0 composing `Lzma2`, `Bcj`, `Crc32`, `Crc64`, and `Sha256` from `lib/digest`; all 4 check types, chained filters with arbitrary `startOffset` on decode, multi-block and concatenated multi-stream `.xz`, streaming, `maxDictSize`/`maxOutput` caps).
  - Implemented `Lz4 :> LZ4` + internal `Lz4Xxh32` (raw blocks + LZ4 Frame Format v1.6.4, independent and linked 64 KiB history blocks up to 4 MiB, header/block/content XXH32 checksums, skippable frames, multi-frame streaming, `maxBlockSize`/`maxOutput` caps).
- **`lib/tar` (`M4`-`M9`, `RuneOnly`, `Area: Compression`):**
  - Six sealed modules (`TarFormat`, `TarCodec`, `Tar`, `TarStream`, `TarEditor`, `TarFs`) over `lib/archive` (reused verbatim), `lib/compress`, `lib/unicode`, `lib/calendar`, and `lib/pretty`.
  - Covers all 6 dialects (`V7`, `USTAR`, `OldGNU`, `GNU`, `PAX`, `STAR`), octal + GNU base-256 positive/negative numerics, unsigned & signed header checksums, PAX `'x'`/`'g'` headers (nanosecond timestamps, `SCHILY.xattr.*`, `LIBARCHIVE.xattr.*`), GNU `'L'`/`'K'` long names/links, all 4 GNU sparse formats (with GNU `tar` 1.35-compatible 512-byte aligned PAX 1.0 sparse emission + unaligned sparse reading), skippable-frame-aware outer codec sniffing across all 8 outer compressions, O(1)-memory non-seeking streaming writer & pull reader, surgical updater with true $O(\Delta)$ `appendToFile` over trailing zero EOA blocks, and PEP 706 / CVE-2007-4559 hardened filesystem extraction + deterministic `(dev, ino)` hardlink-aware packing.
- **Verification & Conformance (`M10`-`M11`):**
  - `bin/rune-test run 'lib/compress/*' 'lib/archive/*' 'lib/zip/*' 'lib/arj/*' 'lib/lha/*' 'lib/7z/*' 'lib/tar/*' 'lib/examples/zip/*' 'lib/examples/arj/*' 'lib/examples/lha/*' 'lib/examples/7z/*' 'lib/examples/tar/*' 'examples/inventory'`: **99/99 PASS** (including 16 MiB fixed-heap `tar/@bomb-bound` rejecting all 15 adversarial vectors and 3 `RuneOnly` examples under `examples/tar/`).
  - `bin/rune-test run 'lib/png/*' 'lib/tiff/*' 'lib/svg/*' 'lib/pdf/*'`: **61/61 PASS**.
  - `bin/rune-external tarconf --require-oracles`: **6/6 PASS (0 fail, 0 skip)** across 19 embedded Go `archive/tar` + `libarchive` golden fixtures (`--no-oracle`), **74 valid + 25 negative** external Go `archive/tar/testdata` + `libarchive` fixtures, **19/19** live bidirectional checks with GNU `tar 1.35` (incl. PAX 1.0/0.1/0.0 sparse & $O(\Delta)$ `appendToFile`), **14/14** live bidirectional checks with `bsdtar/libarchive 3.7.2` (`.tar`/`.gz`/`.bz2`/`.xz`/`.zst`/`.lz4`/`.Z`), live bidirectional Python 3 `tarfile` + PEP 706 `extractall(filter='data')`, and 6 live standalone codec parity checks (`xz 5.4.5`, `lz4 1.9.4`, `ncompress 5.0`).
  - `zipconf` (**2/2 PASS**), `arjconf` (**2/2 PASS**), `lhaconf`, `sevenzipconf`, and `tarconf` (`--no-oracle` PASS).
  - `tests/lib/tar/bench.sml` deterministic `-O2 --count` baseline: `72,217,900 instructions, 21,779,144 bytes, 55,286 objects`.
  - `make docs && make check-docs`: **12/12 PASS** (`docs/lib/tar/` 43 files, `docs/lib/compress/` 72 files, `docs/lib/README.md` updated).
