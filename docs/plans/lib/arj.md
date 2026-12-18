# Roadmap: ARJ Archive Library (`lib/arj`), Shared Archive Foundation (`lib/archive`), `lib/zip` Refactoring, and `lib/compress` (`ArjLz`)

Rune now has a pure Standard ML '97 compression and ZIP archive stack:
portable binary integer/float codecs and growable bounded buffers
([lib/binary](../../../lib/binary/README.md)), persistent maps/sets and sorts
([lib/collections](../../../lib/collections/README.md)), IEEE 802.3 CRC-32
(including `Crc32.combine`), Adler-32, DEFLATE/Deflate64, ZLIB, GZIP, BZip2,
LZMA1, Zstandard, PackBits, LZW, CCITT, and row predictors
([lib/compress](../../../lib/compress/README.md)), strict UTF-8 and ASCII
utilities ([lib/unicode](../../../lib/unicode/README.md)), character encodings
including OEM `Cp437` and `Windows1252`
([lib/encoding](../../../lib/encoding/README.md)), exact calendar/UTC
timestamps ([lib/calendar](../../../lib/calendar/README.md)), Wadler-Lindig
pretty printing ([lib/pretty](../../../lib/pretty/README.md)), and the `lib/zip`
archive library ([lib/zip](../../../lib/zip/README.md),
[zip.md](zip.md)).

However, Rune currently has **no ARJ compression codecs**, **no ARJ archive
library**, and **format-agnostic archive infrastructure currently lives inside
`lib/zip`**:

- `lib/compress` has no implementation of ARJ's two native byte-stream
  compression algorithms: **ARJ Methods 1-3** (LH6/LH7-family LZSS with
  block-adaptive 3-tree MSB-first canonical Huffman coding, `DICSIZ = 26,624`
  up to `32,750` / `65,536` bytes) and **ARJ Method 4** (`encode_f` /
  `decode_f` fast LZSS with truncated unary+binary length and distance codes
  over a `15,872`-byte / 16 KiB window).
- Inside `lib/zip`, roughly **~550 lines of format-independent archive
  infrastructure** -- cross-platform 64-bit `BinPrimIO` random-access sources
  and seekable/streaming sinks (`ZipSource`), MS-DOS 16/32-bit and Windows
  NTFS FILETIME timestamp codecs (`ZipFormat`), Zip-Slip and symlink-jail path
  hygiene (`ZipFormat`), safe canonical-containment directory creation, POSIX
  mode conversion, deterministic sorted directory traversal (`ZipFs`), and
  crash-atomic sibling-temp + `OS.FileSys.rename` commit (`ZipEditor`) -- would
  be verbatim duplicated by `lib/arj` and every subsequent archive format
  (`lib/tar`, `lib/lha`, `lib/cab`, `lib/7z`, `lib/cpio`).
- Programs handling legacy DOS/Windows/OS2/Unix `.arj` archives, self-extracting
  ARJSFX files, multi-volume `.arj`/`.a01`/`.a02` splits, ARJ chapter
  archives, encrypted (Garble / GOST-40 / GOST-256) archives, or `ARJ-PROTECT`
  fault-tolerant archives cannot read, validate, stream, create, repair, or
  surgically update `.arj` files in pure Standard ML.

This roadmap specifies **exactly what belongs in `lib/compress`, what gets
refactored out of `lib/zip` into a lean shared `lib/archive` foundation, and
what belongs in `lib/arj`**, with zero compiler `.plan` churn, full conformance
against well-known ARJ test suites and live reference implementations, and
security-by-default defenses against modern archive and codec attacks:

- **Four-Part Architectural Split & Refactoring (`D1`-`D4`):**
  1. **Inside `lib/compress` (Tier B `Ordinary`, `requires binary collections end`
     -- zero new dependencies, 100% backward compatible):**
     - **`ArjLz :> ARJ_LZ`** (`arj_lz_sig.sml`, `arj_lz.sml`): pure byte-stream
       whole-buffer and constant-memory streaming (`inflater` / `deflater`)
       codecs for **ARJ Methods 1-3** (LH6/LH7-family LZSS + block-adaptive
       3-tree MSB-first canonical Huffman coding, with configurable window cap
       supporting standard `26,624`, open-source ARJ `-hdd32750` `32,750`, and
       ARJZ `65,536` streams) and **ARJ Method 4** (`encode_f` / `decode_f`
       fast LZSS with truncated unary+binary length/offset codes, plus legacy
       ARJ `0.13-0.14` `oldMethod4` decode). Reuses `Deflate.CompressError` for
       uniform error reporting across `lib/compress` and enforces `maxOutput`
       and Huffman/distance-range checks on every symbol.
  2. **New Lean Shared Archive Foundation `lib/archive` (`RuneOnly`,
     `Area: Compression`, `requires binary collections unicode calendar end`):**
     four small, sealed, demand-loaded modules factoring out all
     format-independent archive primitives shared by `lib/zip`, `lib/arj`, and
     future archive libraries:
     - **`ArchiveIo :> ARCHIVE_IO`**: cross-platform 64-bit `BinPrimIO`
       random-access `source`, seekable/streaming `sink`, zero-allocation
       chunked `copyRange`, and crash-atomic `withAtomicFile` (sibling temp +
       `OS.FileSys.rename` with cleanup on exception).
     - **`ArchivePath :> ARCHIVE_PATH`**: Zip-Slip and symlink-jail path
       hygiene (`path_issue`, `path_check`, `validateSafePath`,
       `isSafeRelativeSymlinkTarget`, `normalizeSeparators`, `splitSegments`,
       `filespecPosition`).
     - **`ArchiveTime :> ARCHIVE_TIME`**: MS-DOS 16+16 and packed 32-bit
       date/time (`dosEpoch`, `decodeDosDateTime`, `encodeDosDateTime`,
       `decodeDosPacked32`, `encodeDosPacked32`), Windows NTFS 100-ns FILETIME
       (`ntfsTicksToInstant`, `instantToNtfsTicks`), and unsigned 32-bit Unix
       epoch seconds (`unixU32ToInstant`, `instantToUnixU32`) bridged directly
       to `lib/calendar`.
     - **`ArchiveFs :> ARCHIVE_FS`**: safe filesystem extraction and packing
       primitives (`overwrite_policy`, `symlink_extract_policy`,
       `symlink_pack_policy`, `extract_report`, `pathExists`, `mkdirsSafe`
       enforcing canonical containment and symlink non-traversal,
       `modeBitsToPosix`, `posixModeToWord32`, `applyUnixMode`, `applyMtime`,
       `readSortedNames`, `walkDirSorted`).
  3. **Clean Refactoring of `lib/zip` onto `lib/archive` (zero duplication):**
     - `lib/zip` adds `archive` to `requires`, replaces `ZipSource` with
       `ArchiveIo` directly (per [lib-refactor1.md](lib-refactor1.md) D3 --
       removing the redundant wrapper so `lib/zip` exposes 6 clean modules
       symmetric with `lib/arj`), delegates `ZipFormat` timestamps/path-checks
       to `ArchiveTime` and `ArchivePath` (using SML '97 datatype replication
       `datatype path_issue = datatype ArchivePath.path_issue`), delegates
       `ZipFs` safe directory/mode/walk logic to `ArchiveFs`, and delegates
       `ZipEditor` atomic commits and raw copies to `ArchiveIo.withAtomicFile`
       and `ArchiveIo.copyRange` (~550 LOC removed with zero regressions across
       `tests/lib/zip/*`, `examples/zip/*`, `zip/@bomb-bound`, and `zipconf`).
  4. **Dedicated `lib/arj` (`RuneOnly`, `Area: Compression`,
     `requires binary collections unicode encoding calendar compress pretty archive end`):**
     seven sealed, demand-loaded modules covering reading, validation,
     streaming, creation, surgical lossless updating, encryption, recovery
     records, multi-volume splits, chapter archives, and safe filesystem I/O:
     - **`ArjFormat :> ARJ_FORMAT`**: complete ARJ wire codecs (main header
       `30`/`34` bytes, local header `30`/`34`/`46` bytes `R9_HDR_SIZE`, all
       file types `0..6`, all host OS codes `0..11`, main & local flags incl.
       `ANSICP_FLAG`, `PATHSYM_FLAG`, `DUAL_NAME_FLAG`, `VOLUME_FLAG`,
       `EXTFILE_FLAG`, `PROT_FLAG`, `SECURED_FLAG`, multi-chunk extended
       headers `'U'` UNIX special / `'O'` & `'o'` owner / `'E'` OS/2 EA /
       lossless `ExtUnknown`, DOS vs Unix timestamp dispatch via `ArchiveTime`,
       CP437/Windows-1252 decoding via `lib/encoding`).
     - **`ArjCrypto :> ARJ_CRYPTO`**: streaming & whole-buffer codecs for all
       three historical ARJ encryption modes: Standard Garble (`0`/`1`),
       GOST-40 (`4`, `-hg!`), and GOST-256 / GOST-256-Long (`2`/`3`,
       `ARJCRYPT` `-hg`), implemented in pure SML `Word32` with ARJ's exact
       GOST 28147-89 S-boxes and 2048-round key derivation (zero FFI).
     - **`ArjProtect :> ARJ_PROTECT`**: ARJ-PROTECT (`"PSigx\0"` trailer and
       standalone `.xrj` recovery files) dual-parity XOR + prime-1031 rotated
       diagonal XOR error-correcting records: `inspect`, `verify`, `attach`,
       `createProtectionBytes`, `strip`, and mathematical 1- and 2-sector-per-
       stripe `recoverBytes` / `recoverFile` with pre-allocation bomb caps.
     - **`Arj :> ARJ`**: safe-by-default random-access reader (O(entries)
       header-skipping scan without touching compressed payloads, official
       `ARJTECH.DOC` 7-step SFX stub scan, multi-volume reassembly via
       `openVolumes`/`openVolumeFiles`/`discoverVolumePaths`, chapter archive
       inspection via `chapters`/`entriesInChapter`), validator
       (`defaultLimits`, `strictLimits`, `lenientLimits`, `validate`,
       `verifyAll`), `Pretty.doc` `arj v` listing, payload reading/streaming
       (including `-t1` text-mode CRLF/LF normalization), and one-shot creation
       (`createBytes`, `createFile`, `createVolumes`, `reproducibleWriteOptions`).
     - **`ArjStream :> ARJ_STREAM`**: constant-memory streaming writer
       (automatic local-header backpatching on seekable sinks, bounded single-
       entry buffering on non-seekable pipes, `copyRawEntry`/`copyRawEntryWith`,
       chapter markers, multi-volume splitting `writeVolumes`) and pull-based
       sequential reader (`nextEntry`, `readChunk`, `readAll`, `skipEntry`,
       `finishReader`).
     - **`ArjEditor :> ARJ_EDITOR`**: declarative transactional surgical
       lossless updater (`add*`, `replace*`, `freshenBytes`, `updateBytes`,
       `remove*`, `rename`, `stripPaths`, `setMetadata`, `setEncryption` raw
       garble/ungarble without decompression, `setArchiveComment`,
       `setArchiveName`, `setPrefix`, `addChapter`, `deleteChapter`,
       `setProtectionFactor`, `plan`) copying untouched/renamed/re-timed/
       re-garbled payloads **raw with zero recompression**, committing via
       `ArchiveIo.withAtomicFile` (clearing invalidated `SECURED_FLAG` and
       optionally rebuilding `ARJ-PROTECT`), and supporting $O(\Delta)$
       `appendToFile` directly over the trailing 4-byte EOA marker.
     - **`ArjFs :> ARJ_FS`**: safe directory extraction (`extractToDir`,
       `extractFileToDir`, `extractVolumesToDir`) and deterministic sorted
       packing (`packDir`, `packPaths`) over `ArchiveFs`, adding hardlink-jail
       (`UXSB_HLNK`) and special-device (`UXSB_BLK`/`UXSB_CHR`/`UXSB_FIFO`)
       containment policies.
  5. **Zero churn to compiler or host plans:** zero changes to `lib/binary`,
     `lib/collections`, `lib/unicode`, `lib/encoding`, `lib/digest`,
     `lib/random`, `lib/calendar`, `lib/pretty`, `lib/compiler`, any `.plan`
     file, or [libhosts.sml](../../../tests/runner/libhosts.sml).
- **Four-Layer Conformance, Multi-Engine Differential & Security Verification
  Bar (`M11`-`M13`):**
  1. **Embedded Offline Suites & QuickCheck Laws (`tests/lib/{compress,archive,zip,arj}/`):**
     unit and property tests for `ArjLz` (Methods 1-4, 1-byte chunk invariance,
     block boundaries, `blocksize = 0`, extended 32,750/65,536 windows, legacy
     `oldMethod4`), `ArchiveIo`/`ArchivePath`/`ArchiveTime`/`ArchiveFs`, full
     `lib/zip` regression after refactoring, `ArjFormat`, `ArjCrypto` (Garble,
     GOST-40, GOST-256 KATs), `ArjProtect` (1- and 2-sector damage repair),
     `Arj`/`ArjStream`/`ArjEditor`/`ArjFs`, multi-volume & chapter round-trips,
     and QuickCheck model-equivalence laws.
  2. **Well-Known Conformance Corpora & Live Multi-Engine Differential Harness
     (`bin/rune-external arjconf`):**
     - **Embedded Apache Commons Compress & Reference Wire Corpus (`--no-oracle`):**
       real DOS (`bla.arj`) and Unix (`bla.unix.arj`) reference vectors, all 17
       byte-boundary truncation cases from `ArjArchiveInputStreamTest`, small
       `first_hdr_size` (`0`/`1`/`10`/`29`), missing main header, SFX decoy
       `0x60 0xEA` + bad-CRC decoy header, Methods 0-4, Garble/GOST-40/GOST-256,
       multi-volume, chapters, and ARJ-PROTECT repair vectors.
     - **External Public Corpora (auto-discovered via CLI/env):** Apache
       Commons Compress `src/test/resources/*.arj`, Jason Summers' `Deark` ARJ
       test suite, and `XADMaster`/`goarj`/`unarc-rs` fixtures.
     - **Live Bidirectional Differential Oracles (auto-detected, optional
       `--require-oracles`):**
       - **Open-Source `arj` 3.10.22** (canonical reference: Methods 0-4, `-jm`,
         `-hdd32750`, DOS `-2d` vs Unix timestamps/modes/symlinks/owners,
         comments, `-hy` ANSI CP, `-g` Garble, `-g -hg!` GOST-40, `-g -hg`
         GOST-256 `arjcrypt.so`, `-v` multi-volume, `ac`/`cc`/`dc` chapters,
         `u`/`d`/`n`/`g` updates, `p`/`q` ARJ-PROTECT repair),
       - **7-Zip (`7zz`/`7z` 23.01+)** (independent C++ cross-verification),
       - **The Unarchiver / XADMaster (`unar`/`lsar` 1.10+)** (independent
         Objective-C cross-verification incl. Garble, GOST-40, CP437/Win1252),
       - **Classic `unarj` 2.65** (when installed).
  3. **16 MiB Fixed-Heap Bomb Proof (`arj/@bomb-bound`) & `-O2 --count`
     Benchmarks (`tests/lib/arj/bench.sml`):**
     rejects 14 adversarial ARJ and `ArjLz` attack classes inside a hard 16 MiB
     VM heap, plus deterministic instruction/allocation baselines.
  4. **Three Standalone `RuneOnly` Examples, `runedoc` & Full Regression:**
     including a cross-library `lib/arj` <-> `lib/zip` repacker demonstrating
     seamless sharing of `lib/archive`, full `make docs && make check-docs`,
     and zero regressions across `lib/compress`, `lib/archive`, `lib/zip`,
     `lib/arj`, and all downstream `lib/compress` consumers.

Written on 2026-12-12 against `b45cf02311`.

What it rests on:

- **Codebase audit:** `lib/compress/*`, `lib/zip/*` (all 14 `.sml` files),
  `lib/encoding/encoding_sig.sml`, `lib/binary/*`, `lib/calendar/*`,
  `docs/plans/lib/{zip,lib-refactor1}.md`, `Makefile`, `AGENTS.md`,
  `docs/lib/README.md`, and
  `tests/runner/{libhosts,tools,exampleprojects,external-main,zipconf}.sml`.
- **Authoritative ARJ specifications & reference sources:** Robert K. Jung's
  `ARJTECH.DOC` / `arj.txt` (1993), `UNARJ 2.65` (`UNARJ.C`, `DECODE.C`),
  Open-Source `arj` 3.10.22 (`defines.h`, `arj_arcv.h`, `arj_arcv.c`,
  `arjtypes.c`, `encode.c`, `decode.c`, `ext_hdr.c`, `uxspec.c`, `garble.c`,
  `gost.h`, `gost.c`, `gost40.c`, `gost_t.c`, `arjcrypt.c`, `recovery.c`),
  Jason Summers' `Deark` (`modules/arj.c`), and Apache Commons Compress
  (`ArjArchiveInputStream`, `ArjArchiveInputStreamTest.java`).
- **Host package availability check:** Verified Ubuntu `noble/universe`
  candidates `arj` `3.10.22-27`, `7zip` `23.01+dfsg-11`, and `unar`
  `1.10.7+ds1+really1.10.1-3build1` (none pre-installed yet; see `D12` for
  oracle auto-detection and `--no-oracle` / `--require-oracles` policy).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`arj.md`: `lib/compress` vs `lib/archive` vs `lib/arj` placement & `lib/zip` refactor analysis, `D1`-`D12`, explicit non-goals, complete SML '97 signatures, verification plan) | `b45cf02311` | done 2026-12-12 |
| M1 | `lib/compress` `ArjLz :> ARJ_LZ`: whole-buffer & constant-memory streaming ARJ Methods 1-3 (LH6/LH7-family LZSS + 3-tree MSB-first canonical Huffman, `26,624` / `32,750` / `65,536` windows) and Method 4 (`encode_f`/`decode_f` fast LZSS + legacy `oldMethod4`) with bomb guards | M0 | done 2026-12-12 |
| M2 | New shared archive foundation `lib/archive` (`RuneOnly`, `Area: Compression`): `ArchiveIo` (`source`/`sink`/`copyRange`/`withAtomicFile`), `ArchivePath` (Zip-Slip & symlink-jail hygiene, `filespecPosition`), `ArchiveTime` (DOS/NTFS/Unix32 <-> `lib/calendar`), and `ArchiveFs` (safe `mkdirsSafe`, POSIX modes, sorted `walkDirSorted`) | M0 | done 2026-12-12 |
| M3 | Refactor `lib/zip` onto `lib/archive`: remove duplicated `ZipSource`, delegate `ZipFormat` timestamps/path-checks (`= datatype`), `ZipFs` safe filesystem primitives, and `ZipEditor` atomic commit/raw copy (~550 LOC removed); verify 100% green on `lib/zip/*`, `examples/zip/*`, `zip/@bomb-bound`, and `zipconf` | M2 | done 2026-12-12 |
| M4 | `lib/arj` wire format (`ArjFormat :> ARJ_FORMAT`): main (`30`/`34` B) & local (`30`/`34`/`46` B `R9_HDR_SIZE`) headers, all flags (`ANSICP`, `PATHSYM`, `DUAL_NAME`, `VOLUME`, `EXTFILE`, `PROT`, `SECURED`), multi-chunk extended headers (`'U'`/`'O'`/`'o'`/`'E'`/`ExtUnknown`), DOS/Unix timestamps (`ArchiveTime`), CP437/Win1252 (`lib/encoding`), and path hygiene (`ArchivePath`) | M2 | done 2026-12-12 |
| M5 | `lib/arj` encryption (`ArjCrypto :> ARJ_CRYPTO`): pure-SML streaming & whole-buffer Standard Garble (`0`/`1`), GOST-40 (`4`), and GOST-256 / GOST-256-Long (`2`/`3` `ARJCRYPT`, GOST 28147-89 CFB + 2048-round KDF) | M4 | done 2026-12-12 |
| M6 | `lib/arj` recovery records (`ArjProtect :> ARJ_PROTECT`): ARJ-PROTECT (`"PSigx\0"` trailer & `.xrj`) dual-parity XOR + prime-1031 rotated diagonal XOR creation, verification, stripping, and 1- or 2-sector-per-stripe mathematical repair with OOM caps | M4 | done 2026-12-12 |
| M7 | `lib/arj` core reader, validator & one-shot builder (`Arj :> ARJ`): O(entries) header-skipping index, `ARJTECH.DOC` 7-step SFX scan, multi-volume reassembly (`openVolumes`/`discoverVolumePaths`), chapter queries, `defaultLimits`/`strictLimits`/`lenientLimits`, `validate`/`verifyAll`, `Pretty.doc` listing, Methods 0-4 + text-mode normalization, `createBytes`/`createFile`/`createVolumes` & `reproducible` mode | M1, M4, M5, M6 | done 2026-12-12 |
| M8 | `lib/arj` constant-memory streaming (`ArjStream :> ARJ_STREAM`): streaming writer (seek-backpatch on seekable sinks, bounded single-entry buffer on pipes, `copyRawEntry`/`copyRawEntryWith`, chapter marks, `writeVolumes` multi-volume splitting) & pull reader (`nextEntry`/`readChunk`/`readAll`/`skipEntry`/`finishReader`) | M7 | done 2026-12-12 |
| M9 | `lib/arj` surgical lossless updater (`ArjEditor :> ARJ_EDITOR`): declarative transactional edits (`add*`, `replace*`, `freshenBytes`, `updateBytes`, `remove*`, `rename`, `stripPaths`, `setMetadata`, raw `setEncryption` garble/ungarble, comments/name/prefix, `addChapter`/`deleteChapter`, `setProtectionFactor`, `plan`), zero-recompression raw copy, crash-atomic `commitAtomic` (`ArchiveIo.withAtomicFile`), and O(delta) `appendToFile` | M6, M8 | done 2026-12-12 |
| M10 | `lib/arj` safe filesystem bridge (`ArjFs :> ARJ_FS`): Zip-Slip, symlink-jail, hardlink-jail (`UXSB_HLNK`), and device-node-safe `extractToDir`/`extractFileToDir`/`extractVolumesToDir`, and deterministic sorted `packDir`/`packPaths` over `ArchiveFs` | M8 | done 2026-12-12 |
| M11 | Embedded offline unit & QuickCheck suites (`tests/lib/compress/arj_lz.sml`, `tests/lib/archive/suite.sml`, `tests/lib/arj/{format,crypto,protect,core,stream_editor_fs,multivol_chapter,props}.sml`) | M1, M3, M5, M6, M9, M10 | done 2026-12-12 |
| M12 | External conformance & live multi-engine differential harness (`bin/rune-external arjconf`: embedded Commons Compress & reference corpus, optional external corpora, live `arj` 3.10.22 + `7zz` + `unar`/`lsar` + `unarj`, `--no-oracle` & `--require-oracles`), 16 MiB fixed-heap `arj/@bomb-bound` (14 classes), and `-O2 --count` benchmarks (`tests/lib/arj/bench.sml`) | M11 | done 2026-12-12 |
| M13 | Wiring, 3 `RuneOnly` examples (`examples/arj/*` incl. `lib/arj` <-> `lib/zip` repacker over `lib/archive`), `Makefile`, `AGENTS.md`, `tests/runner/{tools,exampleprojects,external-main}.sml`, `make docs && make check-docs`, and full regression across `compress`, `archive`, `zip`, `arj`, and downstream `compress` consumers | M12 | done 2026-12-12 |

Parallelism in the DAG (`M1` and `M2` are independent; after `M2`, `M3` and `M4` run in parallel; after `M4`, `M5` and `M6` run in parallel; after `M8`, `M9` and `M10` run in parallel):

```mermaid
flowchart TD
  M0["M0: Roadmap & signatures"]
  M1["M1: lib/compress ArjLz (Methods 1-3 + Method 4)"]
  M2["M2: lib/archive (ArchiveIo, ArchivePath, ArchiveTime, ArchiveFs)"]
  M3["M3: Refactor lib/zip onto lib/archive"]
  M4["M4: lib/arj ArjFormat (headers, ext hdrs, flags)"]
  M5["M5: lib/arj ArjCrypto (Garble, GOST-40, GOST-256)"]
  M6["M6: lib/arj ArjProtect (PSigx/.xrj dual-parity repair)"]
  M7["M7: lib/arj Arj (reader, SFX, multi-vol, chapters, create)"]
  M8["M8: lib/arj ArjStream (streaming read/write + writeVolumes)"]
  M9["M9: lib/arj ArjEditor (surgical lossless update + append)"]
  M10["M10: lib/arj ArjFs (safe extract incl. hardlink jail & pack)"]
  M11["M11: Offline unit & QuickCheck suites"]
  M12["M12: arjconf (corpora + arj/7zz/unar), 16 MiB bomb proof & bench"]
  M13["M13: Wiring, 3 RuneOnly examples, runedoc & regressions"]

  M0 --> M1
  M0 --> M2
  M2 --> M3
  M2 --> M4
  M4 --> M5
  M4 --> M6
  M1 --> M7
  M4 --> M7
  M5 --> M7
  M6 --> M7
  M7 --> M8
  M6 --> M9
  M8 --> M9
  M8 --> M10
  M1 --> M11
  M3 --> M11
  M5 --> M11
  M6 --> M11
  M9 --> M11
  M10 --> M11
  M11 --> M12
  M12 --> M13
```

---

## Placement Analysis, Refactoring & Architectural Decisions (`D1`-`D12`)

### D1: What Goes Under `lib/compress` vs `lib/archive` vs `lib/arj` (and Refactoring `lib/zip`)

Five repository boundaries were evaluated against Rune's dependency DAG,
portability tiers ([lib-refactor1.md](lib-refactor1.md) D2), API cleanliness
policy ([lib-refactor1.md](lib-refactor1.md) D3), and compiler `.plan` files:

| Component | Home | Verdict & Rationale |
|---|---|---|
| ARJ Methods 1-3 (LH6/LH7-family LZSS + 3-tree MSB-first canonical Huffman) & Method 4 (`encode_f`/`decode_f` fast LZSS), whole-buffer + constant-memory streaming | **`lib/compress` (`ArjLz :> ARJ_LZ`)** | Pure byte-stream compression transforms over `Word8Vector`/`Word8VectorSlice`. Adds **zero new dependencies** (`requires binary collections end` stays unchanged), keeps `lib/compress` in Tier B (`Ordinary`, 0 `.plan` files), preserves 100% compatibility with `png`, `tiff`, `opentype`, `svg`, `pdf`, and `zip`, and lays an immediately reusable foundation for future `lib/lha` (`-lh5-`/`-lh6-`/`-lh7-`) and standalone retro unpackers. Under `annotate "demand"`, non-ARJ callers never load `ArjLz`. |
| 64-bit `BinPrimIO` random-access `source` / seekable `sink` / `copyRange` / `withAtomicFile`, Zip-Slip & symlink-jail `ArchivePath`, MS-DOS / NTFS / Unix32 `ArchiveTime`, and safe `ArchiveFs` (`mkdirsSafe`, POSIX modes, sorted `walkDirSorted`) | **`lib/archive`** (new lean shared library; `lib/zip` refactored onto it) | Currently ~550 LOC of 100% format-independent archive I/O, timestamp, path-security, and safe-filesystem code live inside `lib/zip`. Copying them into `lib/arj` would duplicate security-critical code (Zip-Slip, symlink non-traversal, crash-atomic rename). Extracting them into a tiny 4-module `lib/archive` (`requires binary collections unicode calendar end`, `RuneOnly`, `Area: Compression`) mirrors how `lib/entities` serves `markdown` + `xml` and `lib/exif`/`lib/icc`/`lib/image` serve `png` + `jpeg` + `tiff`. Every future archive library (`tar`, `lha`, `cab`, `7z`, `cpio`) plugs straight into `lib/archive`. |
| ARJ container format (headers, flags, extended headers, SFX scanning, multi-volume splits, chapter archives, Garble/GOST-40/GOST-256 encryption, ARJ-PROTECT recovery records, streaming, surgical updating, safe ARJ extraction/packing) | **`lib/arj`** (dedicated library) | An ARJ file is a rich multi-file container with headers, timestamps, legacy codepages, encryption, recovery records, and filesystem metadata -- not a byte-stream codec. Putting ARJ inside `lib/compress` would pull `encoding`, `calendar`, `pretty`, and `archive` into Tier-B `lib/compress`. Keeping `lib/arj` beside `lib/zip` above `lib/compress` + `lib/archive` gives clean architectural symmetry. |
| IEEE 802.3 CRC-32 & OEM CP437 / Windows-1252 character sets | **Existing `lib/compress` (`Crc32`) & `lib/encoding` (`Cp437`, `Windows1252`)** | **Zero edits required!** `lib/compress`'s `Crc32` already supports incremental updates, slice hashing, and GF(2) `combine` (for multi-volume verification); `lib/encoding` already supports `Cp437`, `Windows1252`, `Utf8`, `Iso8859_1`, and `MacRoman`. |
| ARJ encryption (Garble, GOST-40, GOST-256) & ARJ-PROTECT CRC-16 (`^ 0xAAAA`) | **Inside `lib/arj` (`ArjCrypto`, `ArjProtect`)** | Legacy format-specific ciphers (ARJ XOR garble, ARJ's custom GOST 28147-89 CFB + KDF) and ARJ-PROTECT's non-CCITT CRC-16 belong solely to ARJ; keeping them in `lib/arj` preserves zero churn in Tier-A `lib/digest` and all 6 compiler `.plan` files. |

```mermaid
flowchart LR
  subgraph TierA["Tier A: 6-Host Portable (0 deps, untouched)"]
    bin["lib/binary"]
    col["lib/collections"]
    uni["lib/unicode"]
    dig["lib/digest"]
    rnd["lib/random"]
    prt["lib/pretty"]
  end

  subgraph TierB["Tier B: Ordinary (minimal additive extension)"]
    enc["lib/encoding (Cp437, Windows1252 -- untouched)"]
    cmp["lib/compress (+ArjLz, Crc32 untouched)"]
    media["png, tiff, opentype, svg, pdf (unchanged)"]
  end

  subgraph TierC["Tier C: RuneOnly (Area: Compression)"]
    cal["lib/calendar (untouched)"]
    arc["lib/archive (NEW: ArchiveIo, ArchivePath, ArchiveTime, ArchiveFs)"]
    zip["lib/zip (REFACTORED onto lib/archive: 6 sealed modules)"]
    arj["lib/arj (NEW: 7 sealed modules)"]
    fut["future: lib/tar, lib/lha, lib/cab, lib/7z, lib/cpio"]
  end

  bin --> cmp
  col --> cmp
  uni --> enc
  cmp --> media
  bin --> arc
  col --> arc
  uni --> arc
  cal --> arc
  arc --> zip
  cmp --> zip
  enc --> zip
  dig --> zip
  rnd --> zip
  prt --> zip
  arc --> arj
  cmp --> arj
  enc --> arj
  prt --> arj
  arc -.-> fut
  cmp -.-> fut
```

**`Area:` classification:** Both `lib/archive/README.md` and `lib/arj/README.md`
use `<!-- Area: Compression -->` and are listed directly beside `compress` and
`zip` in `Makefile` `DOCS_OVERVIEW`, so `docs/lib/README.md` presents a cohesive
`## Compression` section (`compress`, `archive`, `zip`, `arj`).

### D2: `RuneOnly` Policy for `lib/archive` & `lib/arj` vs Tier-B `Ordinary` Preservation for `lib/compress`

- **`lib/archive` and `lib/arj` are explicitly `RuneOnly`** (added to the
  `RuneOnly` policy list in [AGENTS.md](../../../AGENTS.md), matching `zip`,
  `calendar`, `yaml`, `toml`, `markdown`, `asn1`, `ini`, `sgml`, and `idna`):
  Rune alone builds and tests `lib/archive`, `lib/arj`, and `examples/arj/*`
  (`gate = RuneOnly` in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)),
  while `make test-lib-hosts`, compiler host builds, and `make check-cross`
  leave them out. [libhosts.sml](../../../tests/runner/libhosts.sml) stays
  untouched.
- **`lib/compress` remains Tier B (`Ordinary`)** with zero new dependencies, so
  all existing `Ordinary` examples and `make check-cross` across all seven Rune
  compiler builds stay 100% intact.
- **32-bit and big-endian Rune VM portability (`make test-portability`):**
  every module in `lib/compress`, `lib/archive`, and `lib/arj` stays pure 7-bit
  ASCII Standard ML '97, zero `_prim`, deterministic, uses `IntInf.int` for all
  byte offsets, sizes, and totals (never overflowing 31-bit `int` on 2-4 GiB
  ARJ entries or multi-volume spans), uses `Word32.word` / `Word8.word` for all
  bitwise CRC / Huffman / LZSS / GOST 28147-89 arithmetic, and uses
  `Binary.*LE` / `ByteBuf.*LE` for endian-independent wire encoding.

### D3: Refactoring `lib/zip` onto `lib/archive` (Clean Zero-Duplication Policy)

Following [lib-refactor1.md](lib-refactor1.md) D3 (Rune optimizes for the
cleanest, most idiomatic API rather than keeping redundant compatibility
wrappers):

1. **`ZipSource` replaced cleanly by `ArchiveIo`:**
   - Codebase audit confirms only **one line** outside `lib/zip/`
     (`tests/lib/zip/stream_editor_fs.sml` line 17) directly names `ZipSource`,
     and **zero** lines in `examples/zip/` do.
   - Removing `lib/zip/zip_source{_sig,}.sml` shrinks `lib/zip` from 7 modules
     to **6 crisp modules** (`ZipFormat`, `ZipCrypto`, `Zip`, `ZipStream`,
     `ZipEditor`, `ZipFs`), with `Zip.openSource : read_options ->
     ArchiveIo.source -> archive` and `ZipStream.newWriter : Zip.write_options
     -> ArchiveIo.sink -> writer`.
   - Callers of `Zip.openBytes`, `Zip.openFile`, `Zip.withArchive`,
     `ZipStream.writeToFile`, `ZipStream.writeToBytes`, `ZipEditor.*`, and
     `ZipFs.*` continue to work with `libraries zip end` (zero new caller
     imports); callers who supply custom `ArchiveIo.fromReader` or
     `ArchiveIo.toWriter` simply add `archive` (and can pass the exact same
     `ArchiveIo.source` / `ArchiveIo.sink` to both `Zip` and `Arj`!).
2. **Zero-duplication delegation with SML '97 datatype replication:**
   - `ZipFormat` replicates `datatype path_issue = datatype ArchivePath.path_issue`
     and `datatype path_check = datatype ArchivePath.path_check`, delegating
     `dosEpoch`, `decodeDosDateTime`, `encodeDosDateTime`, `ntfsTicksToInstant`,
     `instantToNtfsTicks` to `ArchiveTime.*` and `validateSafePath`,
     `isSafeRelativeSymlinkTarget` to `ArchivePath.*`.
   - `ZipFs` replicates `overwrite_policy`, `symlink_extract_policy`,
     `symlink_pack_policy` from `ArchiveFs`, shares `type extract_report =
     ArchiveFs.extract_report`, and delegates `pathExists`, `mkdirsSafe`,
     `modeBitsToPosix`, `posixModeToWord32`, `applyUnixMode`, `applyMtime`,
     `readSortedNames`, and `walkDirSorted` to `ArchiveFs`.
   - `ZipEditor` delegates sibling-temp crash-atomic commits to
     `ArchiveIo.withAtomicFile` and chunked raw entry copies to
     `ArchiveIo.copyRange`.
3. **Verification gate for `M3`:** `bin/rune-test run 'lib/archive/*' 'lib/zip/*'
   'lib/examples/zip/*'` and `bin/rune-external zipconf` MUST pass 100% before
   `M4` relies on `lib/archive`.

### D4: ARJ Compression Codecs Inside `lib/compress` (`ArjLz :> ARJ_LZ`)

`lib/compress` adds `arj_lz_sig.sml` and `arj_lz.sml` (keeping
`requires binary collections end`) implementing BOTH ARJ compression families:

1. **ARJ Methods 1-3 (`Method1` Best, `Method2` Normal, `Method3` Fast):**
   - **Wire format (shared decoder across Methods 1-3, verified against
     `UNARJ 2.65` `DECODE.C`, `arj 3.10.22` `encode.c`, and `Deark`):**
     - **MSB-first** bitstream (opposite of DEFLATE's LSB-first!).
     - No End-Of-Block symbol: stream terminates strictly at exact
       `expectedSize : IntInf.int` uncompressed bytes (stored in the ARJ local
       header's `origsize`).
     - Block-structured: each block begins with a 16-bit `blocksize` (number of
       literal/match tokens; `0` means `65536` in historical decoders -- handled
       safely with an explicit progress check to prevent zero-output infinite
       loops!), followed by three canonical MSB-first Huffman trees:
       1. Code-length `T` tree: `NT = 19`, `TBIT = 5`, `i_special = 3` (2-bit
          zero-skip after index 3); 3-bit unary-extended code lengths (`7` +
          leading `1` bits). If `n = 0`, single constant symbol read in 5 bits.
       2. Literal/length `C` tree: `NC = 510` (`0..255` literals; `256..509`
          match lengths `3..256` via `len = c - 253`), `CBIT = 9`; code lengths
          RLE-coded via `T` tree (`0` = 1 zero, `1` + 4 bits = `3..18` zeros,
          `2` + 9 bits = `20..531` zeros, `c >= 3` = length `c - 2`). Max code
          length `16` bits; 12-bit primary lookup table (`4096`) + binary-tree
          overflow (`left`/`right`) for lengths `13..16`.
       3. Distance-width `P` tree: `NP = 17` (`MAXDICBIT + 1`), `PBIT = 5`,
          `i_special = -1`. Decoded symbol `j = 0` -> distance offset `0`
          (distance `1`); `j >= 1` -> `(1 << (j - 1)) + getbits(j - 1)`
          (covering offsets `0..65535`).
     - Sliding dictionary window: standard ARJ uses `26,624` bytes (`DICSIZ`),
       open-source ARJ `-hdd32750` extends up to `32,750`, and `ARJZ` (`ver=51`)
       extends up to `65,536` (`LH7`). `ArjLz` uses a `32,768`-byte ring buffer
       by default (or `65,536` when `windowSize = 65536`), validating every
       back-reference distance against both `windowSize` and bytes written so
       far (`"ARJ-BAD-DISTANCE"` on pre-start references in strict mode, or
       `0x00` fill in lenient mode).
   - **Encoder (`Method1` / `Method2` / `Method3`):**
     - Mirrors `arj 3.10.22` `encode.c` effort profiles while staying 100%
       deterministic and strictly `<= 26,624` distance (`DICSIZ - 2 = 26,622`)
       for universal compatibility with `arj`, `unarj`, `7-Zip`, `unar`, and
       DOS ARJ 1.x-2.x:
       - `Method1` ("Compressed Most"): lazy matching, `26,622`-byte window,
         deep 3-byte hash-chain search (`260` probes).
       - `Method2` ("Compressed"): lazy matching, `20,480`-byte window, medium
         search (`72` probes).
       - `Method3` ("Compressed Faster"): greedy matching, `8,192`-byte window,
         shallow search (`32` probes).
     - Emits optimal length-limited (<= 16-bit) canonical Huffman blocks (up to
       `16,384` tokens per block, zero-padded to byte boundary at EOF), using
       `make_len` Kraft-sum adjustment matching `arj/encode.c`.
     - Note: ARJ archivers automatically fall back to Method 0 (`Store`) when
       compressed output exceeds `origsize`; `Arj` performs that exact
       unpackable fallback cleanly at the archive layer (unless disabled).
2. **ARJ Method 4 (`Method4` -- "Compressed Fastest", `encode_f` / `decode_f`):**
   - **MSB-first** bitstream, no Huffman tables, `15,872`-byte (`16,384` ring
     buffer) window:
     - **Length code (`STRTL = 0, STOPL = 7`):** read `1` bits until first `0`
       or 7 ones (`ones` in `0..7`; in legacy ARJ `0.13-0.14` `oldMethod4 =
       true`, `ones = 7` also consumes one trailing `0` bit). If `ones = 0` ->
       code `0` -> read 8-bit literal byte. Else read `ones` extra bits ->
       `code = (1 << ones) - 1 + extra` (`1..254`), match length `= code + 2`
       (`3..256`).
     - **Offset code (`STRTP = 9, STOPP = 13`):** read `1` bits until first `0`
       or 4 ones (`ones` in `0..4`; extra `0` bit in `oldMethod4`). Read
       `9 + ones` extra bits -> `offset = (1 << (9 + ones)) - 512 + extra`
       (`0..15871`), distance `= offset + 1` (`1..15872`).
   - Constant-memory streaming `inflater` and `deflater` with 1-byte chunk
     invariance and greedy hash-chain matching (`15,800`-byte max distance,
     matching `arj/encode.c` `encode_f()`).
3. **Internal design for future `lib/lha` reuse:** The MSB-first 3-tree
   canonical Huffman table builder (`makeTable` / `buildCodeLengths`) inside
   `arj_lz.sml` is written cleanly without global mutable state so future
   `-lh5-`/`-lh6-`/`-lh7-` support in `lib/compress` can share it directly.

### D5: Complete ARJ Wire Format Coverage (`ArjFormat`)

Verified byte-for-byte against `ARJTECH.DOC`, `arj 3.10.22` (`defines.h`,
`arj_arcv.c`, `arjtypes.c`, `uxspec.c`), `UNARJ 2.65`, and `Deark`:

1. **Header Framing & Strict Bounds:**
   - Every header starts with LE `0xEA60` (`0x60 0xEA`) + 16-bit LE
     `basicHdrSize`.
   - `basicHdrSize = 0` is the End-Of-Archive (EOA) marker (4 bytes total).
   - Valid headers MUST satisfy `30 <= firstHdrSize <= basicHdrSize - 2` and
     `basicHdrSize <= 2600` (strictly rejecting Apache Commons Compress's small
     `first_hdr_size` `0/1/10/29` and oversized header DoS cases!).
   - Both the `basicHdrSize` body AND every extended header block are verified
     against their trailing **4-byte LE IEEE CRC-32** (explicitly avoiding
     early `UNARJ.C`'s 2-byte extended-header CRC bug!).
2. **Main Header (`fileType = 2`) & Version-Dependent Field Decoding:**
   - Correctly distinguishes historic vs modern meanings of shared header slots:
     - `flags & 0x02`: `OLD_SECURED_FLAG` when `archiverVer < 9` (or `50..99`),
       vs `ANSICP_FLAG` (Windows-1252) when `9 <= archiverVer <= 49` or `>= 100`.
     - `flags & 0x08`: `PROT_FLAG` (ARJ-PROTECT) in Main Header vs
       `EXTFILE_FLAG` (continued from previous volume) in Local Header.
     - `flags & 0x40`: `SECURED_FLAG` (ARJ-SECURITY v2 envelope at
       `securityEnvelopePos`, length `securityEnvelopeLen`, `archiveSize` in
       `origsize` slot).
     - `modifiedTime`: present when `archiverVer >= 6` and not `OLD_SECURED`.
     - `encryptionVer` (byte 32) & `lastChapter` (byte 33): present when
       `8 <= archiverVer <= 49` or `>= 100`.
     - `firstHdrSize >= 34` (`FIRST_HDR_SIZE_V`): `protectionFactor` (byte 34),
       `flags2` (byte 35, bit 0 = `SFXSTUB_FLAG`), `reserved16` (bytes 36-37).
3. **Local Header (`fileType` `0..6`) & Revision-9 Extra Fields (`R9_HDR_SIZE = 46`):**
   - `firstHdrSize = 30`: standard header.
   - `firstHdrSize = 34` with `EXTFILE_FLAG`: `extFilePos` (4-byte LE resume
     offset in logical file).
   - `firstHdrSize >= 46` (`R9_HDR_SIZE`, ARJ 2.62+/3.x): `extFilePos` (4B),
     `atime` (4B), `ctime` (4B), `origSizeFull` (4B, total size across volumes
     or `0`).
   - Preserves any trailing unknown bytes in `rawExtraData` for lossless edits.
   - Handles `DUAL_NAME_FLAG` (`0x80`): exposes both primary and alternate
     (short/long) filename fields and validates path safety on BOTH.
4. **Timestamps (`ArchiveTime` -> `lib/calendar`):**
   - **Critical ARJ interoperability rule (verified in `arjtypes.c` and
     `Deark`):**
     - When `hostOs in {Unix, NeXt}` AND `11 <= archiverVer <= 49` (open-source
       ARJ on Unix, e.g., Commons Compress `bla.unix.arj`!), all 4-byte
       timestamps (`createdTime`, `modifiedTime`, `mtime`, `atime`, `ctime`)
       are **unsigned 32-bit Unix epoch seconds** (`1970..2106`, UTC
       `DateTime.instant`).
     - Otherwise (DOS, OS/2, Win95, Win32, older ARJ `< 11`), all 4-byte
       timestamps are **MS-DOS packed 32-bit local wall-clock timestamps**
       (`(dosDate << 16) | dosTime`, `1980..2107`, `DateTime.plain`), with
       `0x00000000` meaning unset (`NONE`).
   - Every `Arj.entry` exposes BOTH `rawTimestamp : Word32.word` (needed as
     `garble_ftime` for GOST-40/GOST-256 key derivation!),
     `dosTime : DateTime.plain option`, and `utcTime : DateTime.instant option`
     (plus `atime` / `ctime` when present in `R9_HDR_SIZE` headers), with
     `effectiveUtcTime : entry -> DateTime.instant`.
5. **Character Encodings (`lib/encoding`):**
   - Main header `ANSICP_FLAG` (`0x02`, `archiverVer >= 9`) set -> default
     `Encoding.Windows1252`; otherwise default `Encoding.Cp437` (overridable in
     `read_options` to `Utf8`, `Iso8859_1`, `MacRoman`, etc., matching `arj`
     and Apache Commons Compress's CP437 default!).
   - Always preserves `rawName : Word8Vector.vector` and `rawComment` alongside
     decoded UTF-8 strings.
6. **Extended Header Sub-Blocks (`'U'`, `'O'`, `'o'`, `'E'`, `ExtUnknown`):**
   - Implements open-source ARJ's exact multi-chunk extended header protocol
     (`[len: u16LE][id: u8][continued: u8][payload][crc32: u32LE]`), reassembling
     continued blocks cleanly across chunks and bounding total extended header
     count/bytes against DoS.
   - Structured codecs for:
     - `'U'` (`UXSPECIAL_ID`): `UxFifo`, `UxHardlink of string`,
       `UxSymlink of string`, `UxBlockDev of Word8Vector.vector`,
       `UxCharDev of Word8Vector.vector` (exact 3-bit ID + 5-bit / 16-bit size
       encoding from `uxspec.c`).
     - `'O'` (`OWNER_ID`): `{user : string, group : string option}`.
     - `'o'` (`OWNER_ID_NUM`): `{uid : Word32.word, gid : Word32.word}`.
     - `'E'` (`EA_ID`): OS/2 Extended Attributes (method byte + 16-bit LE
       uncompressed size + payload, preserved losslessly).
     - `ExtUnknown of {id : Word8.word, data : Word8Vector.vector}` (lossless
       preservation).
7. **SFX Stub Scanning (`ARJTECH.DOC` 7-Step Algorithm):**
   - Scans forward from byte `0` up to `maxScanBytes` (default `1 MiB`, `0` in
     `strictLimits`) for `0x60 0xEA`, checking `30 <= basicHdrSize <= 2600`,
     `30 <= firstHdrSize <= basicHdrSize - 2`, `fileType = 2` (Main Header),
     and exact 32-bit Header CRC-32; on any failure resumes at `pos + 1`.
   - Exposes `prefixLength` / `prefixBytes` and cleanly skips fake `0x60 0xEA`
     bytes, false `0x60 0xEA 0x00 0x00` EOA markers inside EXE stubs, and
     bad-CRC decoy headers (matching Apache Commons Compress
     `testSelfExtractingArchive`).

### D6: Encryption Scope (`ArjCrypto` -- Standard Garble, GOST-40, GOST-256 / GOST-256-Long)

All three ARJ encryption schemes are compact, fully documented in open-source
`arj` 3.10.22 (`garble.c`, `gost.c`, `gost40.c`, `gost_t.c`, `arjcrypt.c`), and
implemented in ~220 LOC of pure `Word32` SML with zero FFI:

1. **`StandardGarble` (`encryptionVer = 0` or `1`, `arj -g<pw>`):**
   - Streaming byte-wise XOR with `(passwordModifier + password[i mod len]) & 0xFF`.
   - Clearly documented as legacy weak obfuscation provided for archive
     interoperability.
2. **`Gost40` (`encryptionVer = 4`, ARJ 2.61+ `arj -g<pw> -hg!`):**
   - GOST 28147-89 64-bit CFB cipher with ARJ's exact 8x16 S-box (`seed`),
     11-bit left rotation (`GSH_BITS = 11`), `default_key = [3,10,6,12,5,9,0,7]`,
     5-byte folded password expansion (`key[i mod 5] += pw[i] << (i mod 7)` for
     `i = 0..63`), 2048-iteration key-derivation feedback loop over
     `l_modifier = [rawMtimeU32, signExtendI8ToU32(passwordModifier)]`, and
     chunk-invariant 8-byte CFB feedback state.
3. **`Gost256` (`encryptionVer = 2`, ARJ 2.55+) & `Gost256Long` (`encryptionVer = 3`, ARJ 2.62d+ `ARJCRYPT` `arj -g<pw> -hg`):**
   - Same GOST 28147-89 CFB core with 32-byte (`Gost256`) and up to 64-byte
     (`Gost256Long`, second 2048-round pass over bytes `32..63` when password
     length `> 32`) key derivation -- enabling full pure-SML read AND write of
     strong-encrypted ARJ archives without loading `arjcrypt.so`!
4. **Password verification:** ARJ does not store a MAC or password verifier;
   decryption validates stream integrity via decompression validity + exact
   uncompressed size + exact 32-bit file CRC-32, reporting `WrongPassword`
   distinctly from unencrypted `ChecksumMismatch` when an encrypted entry fails
   CRC-32 or stream decoding.

### D7: ARJ-PROTECT Dual-Parity Recovery Records (`ArjProtect`) & ARJ-SECURITY Handling

1. **ARJ-PROTECT (`PROT_FLAG = 0x08`, `"PSigx\0"` trailer or external `.xrj`):**
   - Exact wire-compatible implementation of `arj 3.10.22` `recovery.c`:
     - Prime stripe padding `protpadSize = nextPrime(1024) = 1031` (`pad1Size = 11`).
     - Non-CCITT CRC-16 (`^ 0xAAAA`) combined with IEEE CRC-32 per 1024-byte
       sector stored redundantly across `single_pad` (low 16 bits) and
       `single_pad_r` (high 16 bits) with magic `0x1111`.
     - Two independent parity stripes per block: horizontal XOR (`protpad`) and
       cyclically-rotated diagonal XOR (`protpad_r`), each protected by its own
       32-bit CRC.
     - Detects corrupted sectors and mathematically recovers up to **two
       damaged 1024-byte sectors per recovery stripe** (or one damaged sector
       even if one parity stripe itself is damaged!).
     - Pre-allocation bomb caps (`maxProtectionBlocks`, `maxRecoverBytes`) stop
       crafted `total_blocks` / `orig_ifile_size` headers from causing OOM.
2. **ARJ-SECURITY Envelopes (`SECURED_FLAG = 0x40`, `OLD_SECURED_FLAG = 0x02`):**
   - Fully inspects and exposes `securityInfo` (`version`, `archiveSize`,
     `envelopeOffset`, `envelopeLength`, `rawEnvelope`), validates bounds, and
     preserves envelopes on read-only inspection.
   - On surgical edit or SFX relocation (`ArjEditor`), automatically clears
     `SECURED_FLAG` / `OLD_SECURED_FLAG` and zeroes security envelope fields
     (matching `Deark`'s relocator and `arj`'s integrity rules so modified
     archives are never falsely rejected as tampered).

### D8: Multi-Volume Archives & Chapter Archives (Native ARJ Specialties)

1. **Multi-Volume Reading & Creation (`.arj`, `.a01`, `.a02`, ..., `.a99`, `.b00`):**
   - **`Arj.openVolumes` / `Arj.openVolumeFiles` / `Arj.discoverVolumePaths`:**
     opens ordered volume sequences, tracks per-volume main headers, and
     seamlessly reassembles split files (`VOLUME_FLAG = 0x04` ->
     `EXTFILE_FLAG = 0x08`), strictly verifying:
     - `fragment.extFilePos = cumulativeUncompressedBytes` (rejecting gaps,
       overlaps, or out-of-order continuations with `CorruptMultiVolume`),
     - matching entry filename and file type across fragments,
     - exact per-fragment CRC-32 AND combined whole-file CRC-32 (via
       `Crc32.combine`!),
     - while also exposing `fragments : archive * entry -> fragment list` for
       forensic inspection.
   - **`ArjStream.writeVolumes` / `Arj.createVolumes`:** splits outgoing
     archives across fixed-size volumes (`maxVolumeBytes >= 10000`, matching
     `MIN_VOLUME_SIZE = 10000`), automatically splitting large entries across
     volume boundaries with exact `VOLUME_FLAG`, `EXTFILE_FLAG`, `extFilePos`,
     and per-fragment CRCs, and writing the final volume with `VOLUME_FLAG`
     cleared!
2. **Chapter Archives (ARJ 2.50+ `ARJT_CHAPTER = 5`, `<<<001>>>`..`<<<250>>>`):**
   - Tracks `firstChapter` (`1..250`), `lastChapter` (`1..250`), and chapter
     marker entries (`<<<NNN>>>`), exposing `chapterCount`, `chapters`, and
     `entriesInChapter (arch, chap)`.
   - `ArjEditor` supports creating chapter archives (`convertToChapterArchive`),
     committing edits as a new chapter (`addChapter` -- retaining prior
     versions untouched and incrementing `lastChapter` on unchanged entries,
     matching `arj ac`!), and pruning chapters (`deleteChapter`, matching
     `arj dc`!).

### D9: Security-First Defaults Against All ARJ & Codec Attack Classes

| Attack Class | Reference / Vector | Defense in `lib/compress`, `lib/archive` & `lib/arj` |
|---|---|---|
| High-ratio Method 1-3 & Method 4 decompression bombs | Kilobyte stream -> gigabytes | Per-entry (`maxEntryUncompressed = 256 MiB`), archive-total (`maxTotalUncompressed = 1 GiB`), entry-count (`maxEntries = 65536`), and compression-ratio (`maxCompressionRatio = 1000` above `1 MiB`) caps enforced inside `ArjLz`, `Arj`, `ArjStream`, and `ArjFs`. |
| Crafted `ArjLz` Huffman tree & `blocksize = 0` / bad-distance attacks | Oversubscribed/incomplete trees, `c_len` run overflow past `NC=510`, pre-start LZSS back-ref | Strict Kraft-sum & bounds validation on `T`/`C`/`P` trees (`"ARJ-BAD-TABLE"`), progress enforcement on zero-token loops, and pre-start distance check (`"ARJ-BAD-DISTANCE"`). |
| Small/oversized ARJ headers & boundary truncations | Apache Commons Compress `testSmallFirstHeaderSize`, `testTruncated*Header` | Enforces `30 <= firstHdrSize <= basicHdrSize - 2` and `basicHdrSize <= 2600`; rejects truncated headers/CRCs/payloads cleanly with `Truncated` / `CorruptHeader`. |
| Extended-header chain floods & infinite continuations | Crafted multi-thousand extended header loops | Caps `maxExtendedHeaders = 64` and `maxExtendedHeaderBytes = 65536` per header (`HeaderLimitExceeded`). |
| SFX fake `0x60 0xEA` / bad-CRC scan DoS | Decoy signatures inside large EXE/garbage files | `maxScanBytes` (default `1 MiB`, `0` in `strictLimits`) + full `ARJTECH.DOC` 7-step size/type/CRC-32 verification. |
| Zip-Slip path traversal (`../../evil`, `a\..\b`, `C:\evil`, `/abs`, NUL) & `DUAL_NAME` path confusion | Snyk Zip Slip (2018), ARJ DOS backslash & dual-name headers | `ArchivePath.validateSafePath` normalizes `\` -> `/`, rejects traversal/drive/absolute/NUL/control chars on BOTH primary and dual filenames; `ArchiveFs.mkdirsSafe` enforces canonical containment. |
| Symlink-jail & **Hardlink-jail (`UXSB_HLNK`)** escapes + device node injection (`UXSB_BLK`/`UXSB_CHR`/`UXSB_FIFO`) | ARJ 2.77+ `'U'` UNIX special files (`uxspec.c`) | `ArjFs` defaults to `symlinks = SymlinkReject`, `hardlinks = HardlinkReject`, `specialDevices = SpecialReject`; even under `SymlinkExtractSafe` / `HardlinkExtractSafe`, targets stay strictly within `destDir` and extraction never traverses an existing symlink. |
| Multi-volume `extFilePos` gap / overlap / fragment spoofing | Malformed `.a01` continuation headers | Strictly checks `extFilePos = cumulativeUncompressed` and filename/type continuity across fragments (`CorruptMultiVolume`). |
| Crafted `ARJ-PROTECT` header OOM bomb | Huge `total_blocks` or `orig_ifile_size` in `"PSigx\0"` block | `ArjProtect` enforces `maxProtectionBlocks` and `maxRecoverBytes` BEFORE allocating parity buffers (`ProtectLimitExceeded`). |

Three built-in limit profiles:
- `Arj.defaultLimits`: safe general-purpose defaults (allows SFX scan <= 1 MiB,
  enforces all bomb/header/ratio/extended-header caps, allows duplicate names
  for chapter archives, forbids corrupt CRCs and invalid paths on extraction).
- `Arj.strictLimits`: forbids SFX prefix (`maxScanBytes = 0`), trailing bytes,
  duplicate names (outside chapters), and pre-start LZSS distances.
- `Arj.lenientLimits`: forensic/legacy recovery (permits trailing junk,
  `Encoding.Replace` fallback, larger SFX scan up to 16 MiB, legacy `oldMethod4`
  and `0x00`-filled pre-start distances while retaining memory caps).

### D10: Surgical Lossless Updating (`ArjEditor`) & Streaming Write Semantics (`ArjStream`)

1. **Streaming writes on seekable vs non-seekable sinks (`ArjStream`):**
   - Unlike ZIP, ARJ has no trailing Data Descriptor: `compsize`, `origsize`,
     `file_crc`, and `header_crc` live in the local header *before* compressed
     data.
   - When `ArchiveIo.isSeekable sink = true` (disk files and `toBytes`):
     `beginEntry` writes a placeholder local header, `writeChunk` streams
     compressed bytes directly in O(1) memory, and `endEntry` backpatches
     `compsize`, `origsize`, `file_crc`, and `header_crc` via `ArchiveIo.patchAt`!
   - When `ArchiveIo.isSeekable sink = false` (pipes / `BinIO.outstream`):
     `beginEntry` buffers one entry's compressed stream up to
     `maxStreamBufferBytes` (default `64 MiB`), then emits the complete header
     + payload cleanly -- never emitting invalid zeroed ARJ headers.
2. **Surgical lossless updates (`ArjEditor`):**
   - Untouched entries, renamed entries, path-stripped entries (`stripPaths`),
     metadata/comment-updated entries, chapter-retagged entries, AND
     encrypted/decrypted entries (`setEncryption`, mirroring `arj g`!) stream
     their compressed payload bytes **raw without decompression or
     recompression** (preserving unknown compression methods `> 4` and unknown
     extended headers!).
   - **`commitAtomic`:** writes via `ArchiveIo.withAtomicFile` (sibling temp +
     `OS.FileSys.rename`), automatically updates `modifiedTime` in the main
     header, clears any invalidated `SECURED_FLAG`, and optionally attaches a
     fresh `ARJ-PROTECT` recovery record.
   - **`appendToFile`:** for pure additions on an existing disk `.arj` without
     trailing `ARJ-PROTECT` / `ARJ-SECURITY`, seeks directly to the 4-byte EOA
     marker (`0x60 0xEA 0x00 0x00`), streams only the new entries + new 4-byte
     EOA, and backpatches main-header `modifiedTime` in **$O(\Delta)$** time!

### D11: Explicit Non-Goals (Scope Discipline)

1. **No forging commercial ARJ-SECURITY v2 cryptographic signatures:** ARJ
   Software's private signing key for commercial `ARJ-SECURITY` v2 certificates
   is proprietary and unpublished. `lib/arj` inspects, validates bounds of, and
   preserves existing security envelopes on read, and cleanly clears
   `SECURED_FLAG` on edit/relocation.
2. **No MS-DOS/Windows PE executable SFX stub *generation* (`ARJSFX.EXE`):**
   `lib/arj` reads, validates, preserves, replaces, and strips arbitrary
   prepended SFX stubs (`prefixBytes` / `setPrefix`), without bundling x86
   binary stub executables.
3. **No OS/2 filesystem Extended Attribute (`'E'`) OS syscall restoration:**
   `'E'` EA extended headers are parsed, exposed, and round-tripped losslessly
   (including optional decompression of EA payloads), without OS/2-only EA
   syscalls.
4. **No `REARJ` interactive CLI or `ARJDISP` screen-driver execution:**
   `lib/arj` is a pure library; a small standalone `examples/arj/` program
   demonstrates programmatic `lib/arj` <-> `lib/zip` conversion instead.
5. **No TAR, LHA/LZH, CAB, 7z, or RAR containers in this roadmap:** Separate
   future archive libraries sitting beside `lib/zip` and `lib/arj` over
   `lib/archive` and `lib/compress`.

### D12: Verification, Oracle Availability & Quality Bar

Every milestone must pass before dependent milestones close:
- Pure 7-bit ASCII across all `.sml`, `.build`, and `.md` files; zero `_prim`;
  no top-level `open`; zero compiler warnings (`RUNE_LINT=2`).
- `make docs && make check-docs` passes with every signature member documented
  and every `Example:` verified across `lib/compress`, `lib/archive`,
  `lib/zip`, and `lib/arj`.
- **Oracle availability & dual-mode conformance (`bin/rune-external arjconf`):**
  - `--no-oracle` runs 100% deterministically offline using embedded golden
    reference archives (generated by DOS ARJ & open-source `arj` 3.10.22) and
    all Apache Commons Compress edge cases.
  - Default mode auto-detects installed host oracles (`arj` 3.10.22, `7zz`/`7z`
    23.01+, `unar`/`lsar` 1.10+, `unarj` 2.65) and external corpora
    (`--commons-dir`, `--deark-dir`, `--corpus-dir`), running full live
    bidirectional differential verification for every detected oracle and
    reporting `SKIP` with install instructions (`sudo apt-get install arj 7zip
    unar`) for absent ones.
  - `--require-oracles` fails if `arj`, `7zz`/`7z`, or `unar` is missing (used
    when verifying full live multi-engine parity).
- 16 MiB fixed-heap `arj/@bomb-bound` (`--heap-size 16777216`) rejects all 14
  adversarial attack classes cleanly.
- `tests/lib/arj/bench.sml` records deterministic `-O2 --count` baselines.
- Full regression green across `lib/compress/*`, `lib/archive/*`, `lib/zip/*`,
  `lib/arj/*`, `lib/examples/{zip,arj}/*`, `examples/inventory`, `zipconf`, and
  downstream `lib/{png,tiff,opentype,svg,pdf}/*`.

---

## Public Signatures (Pure SML '97)

### Part A: Extension to `lib/compress` (Tier B `Ordinary`, `requires binary collections end`)

#### A.0 Updated `lib/compress/library.build`

Add `structure ArjLz, signature ARJ_LZ` to `exports` and `arj_lz_sig.sml`,
`arj_lz.sml` to `annotate "demand"` (zero changes to `requires binary
collections end`).

#### A.1 `lib/compress/arj_lz_sig.sml` (`ARJ_LZ`)

```sml
(* Pure Standard ML ARJ compression and bounded decompression codecs for
   ARJ Methods 1-3 (LH6/LH7-family LZSS with block-adaptive 3-tree MSB-first
   canonical Huffman coding) and ARJ Method 4 (`encode_f` / `decode_f` fast
   LZSS with truncated unary+binary length and distance codes).

   Maintains a fixed sliding window with constant-memory streaming, 1-byte
   chunk invariance, strict output caps, and Huffman/distance validation
   against decompression bombs.

   Area: Compression *)
signature ARJ_LZ =
sig
  (* Mutable streaming ARJ decoder state. *)
  type inflater

  (* Mutable streaming ARJ encoder state. *)
  type deflater

  (* ARJ compression method and effort selector.

     `Method1` ("Compressed Most", 26,622-byte window, lazy deep search),
     `Method2` ("Compressed", 20,480-byte window, lazy medium search),
     `Method3` ("Compressed Faster", 8,192-byte window, greedy search),
     `Method4` ("Compressed Fastest", 15,800-byte window, no Huffman tables). *)
  datatype method =
      Method1
    | Method2
    | Method3
    | Method4

  (* Byte counters and completion status of a streaming ARJ codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for bounded ARJ decompression.

     `method` selects the wire algorithm (`Method1`/`Method2`/`Method3` share
     the 3-tree Huffman decoder; `Method4` selects `decode_f`).
     `expectedSize` is the exact uncompressed byte count from the ARJ file
     header (ARJ streams carry no EOF marker).
     `maxOutput` caps decoded output bytes (`SOME n` or `NONE`).
     `windowSize` selects the dictionary ring size (`26624` standard, `32750`
     for open-source ARJ `-hdd32750`, up to `65536` for ARJZ `ver=51`).
     `strictDistances` rejects LZSS distances referencing bytes prior to stream
     start when `true` (default), or zero-fills them when `false`.
     `oldMethod4` enables the legacy ARJ `0.13-0.14` (`archiverVer = 1`)
     Method 4 extra-zero-bit quirk when `true`. *)
  type decode_options = {
    method : method,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    windowSize : int,
    strictDistances : bool,
    oldMethod4 : bool
  }

  (* Standard ARJ Methods 1-3 dictionary size (`26624` bytes).

     Example: `defaultWindowSize = 26624` *)
  val defaultWindowSize : int

  (* Extended ARJ dictionary size for open-source ARJ `-hdd32750` (`32750` bytes). *)
  val extendedWindowSize : int

  (* ARJZ LH7-compatible dictionary size (`65536` bytes). *)
  val arjzWindowSize : int

  (* `defaultDecodeOptions (m, expectedSize)` builds safe default decode options for method `m` and exact output length `expectedSize`.

     Example: `#windowSize (defaultDecodeOptions (Method1, IntInf.fromInt 100)) = 26624` *)
  val defaultDecodeOptions : method * IntInf.int -> decode_options

  (* `compress m data` compresses `data` using ARJ method `m` (`Method1`..`Method4`).

     Example: `decompress (Method1, IntInf.fromInt 19) (compress Method1 (Byte.stringToBytes "hello arj hello arj")) = Byte.stringToBytes "hello arj hello arj"` *)
  val compress : method -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress (m, expectedSize) data` decompresses one ARJ stream using `defaultDecodeOptions (m, expectedSize)`.

     Raises: `Deflate.CompressError` on malformed trees/bitstreams, `"ARJ-BAD-TABLE"`,
     `"ARJ-BAD-DISTANCE"`, `"TRUNCATED"`, or `"OUTPUT-LIMIT"`. *)
  val decompress : method * IntInf.int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses `data` under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decompresses one ARJ stream from `sl`, returning `{data, consumed}`. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a constant-memory streaming ARJ decoder configured by `opts`.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `expectedSize < 0`,
     `maxOutput` is negative, or `windowSize < 16384 orelse windowSize > 65536`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` feeds compressed slice `sl` into `inf`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` inflates `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` produced exactly `expectedSize` bytes.

     Raises: `Deflate.CompressError` with `"TRUNCATED"` if fewer bytes were produced. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns total input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater m` allocates a constant-memory streaming ARJ encoder for method `m`. *)
  val newDeflater : method -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed compressed output bytes.

     Raises: `Deflate.CompressError` with `"ARJ-FINISHED"` if called after `finishDeflate`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any buffered tokens, zero-pads the final byte, and seals `def`.

     Example: `let val d = newDeflater Method4 val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "fast arj fast arj")) val b = finishDeflate d in decompress (Method4, IntInf.fromInt 17) (Word8Vector.concat [a, b]) = Byte.stringToBytes "fast arj fast arj" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
```

---

### Part B: Shared Archive Foundation `lib/archive` (`RuneOnly`, `Area: Compression`)

#### B.0 `lib/archive/library.build`

```sml
(* Shared pure Standard ML archive foundation (docs/plans/lib/arj.md):
   cross-platform 64-bit random-access I/O and atomic file replacement,
   Zip-Slip and symlink-jail path hygiene, MS-DOS / NTFS / Unix timestamp
   bridges to lib/calendar, and safe filesystem extraction and directory
   packing primitives shared by lib/zip, lib/arj, and future archive formats. *)
requires binary collections unicode calendar end
exports (signature ARCHIVE_IO, structure ArchiveIo,
         signature ARCHIVE_PATH, structure ArchivePath,
         signature ARCHIVE_TIME, structure ArchiveTime,
         signature ARCHIVE_FS, structure ArchiveFs)
annotate "demand" in
  archive_io_sig.sml
  archive_io.sml
  archive_path_sig.sml
  archive_path.sml
  archive_time_sig.sml
  archive_time.sml
  archive_fs_sig.sml
  archive_fs.sml
end
```

#### B.1 `lib/archive/archive_io_sig.sml` (`ARCHIVE_IO`)

```sml
(* Cross-platform 64-bit random-access byte sources, seekable/streaming byte
   sinks, zero-allocation raw range copying, and crash-atomic file replacement
   shared across Rune archive libraries.

   Area: Compression *)
signature ARCHIVE_IO =
sig
  (* A random-access read-only byte source with known total byte size. *)
  type source

  (* A sequential byte sink with optional random-access backpatching support. *)
  type sink

  (* `fromBytes v` wraps `v` as a zero-copy in-memory random-access source.

     Example: `size (fromBytes (Byte.stringToBytes "ARJ")) = IntInf.fromInt 3` *)
  val fromBytes : Word8Vector.vector -> source

  (* `fromFile path` opens `path` for 64-bit random-access reading via `BinPrimIO`.

     Raises: `IO.Io` / `OS.SysErr` if `path` cannot be opened or is not seekable. *)
  val fromFile : string -> source

  (* `fromReader {size, readAt, close}` wraps a custom random-access reader. *)
  val fromReader : {
    size : IntInf.int,
    readAt : IntInf.int * int -> Word8Vector.vector,
    close : unit -> unit
  } -> source

  (* `size src` returns the total byte length of `src`. *)
  val size : source -> IntInf.int

  (* `readAt (src, offset, len)` reads up to `len` bytes from `src` starting at `offset`.

     Raises: `Subscript` if `offset < 0` or `len < 0`. *)
  val readAt : source * IntInf.int * int -> Word8Vector.vector

  (* `readExact (src, offset, len)` reads exactly `len` bytes starting at `offset`.

     Raises: `IO.Io` if fewer than `len` bytes are available. *)
  val readExact : source * IntInf.int * int -> Word8Vector.vector

  (* `closeSource src` releases any underlying OS handle (idempotent). *)
  val closeSource : source -> unit

  (* `toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector.

     Example: `let val (s, finish) = toBytes () in writeBytes (s, Byte.stringToBytes "ab"); patchAt (s, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "Z")); Byte.bytesToString (finish ()) end = "Zb"` *)
  val toBytes : unit -> sink * (unit -> Word8Vector.vector)

  (* `toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`. *)
  val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)

  (* `toFile path` opens or truncates `path` as a seekable binary file sink. *)
  val toFile : string -> sink

  (* `toOutstream out` wraps a sequential (non-seekable) `BinIO.outstream` as a streaming sink. *)
  val toOutstream : BinIO.outstream -> sink

  (* `toWriter {write, seekAndWrite, flush, close}` wraps a custom byte sink. *)
  val toWriter : {
    write : Word8VectorSlice.slice -> unit,
    seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option,
    flush : unit -> unit,
    close : unit -> unit
  } -> sink

  (* `position s` returns the total number of sequential bytes written to `s`. *)
  val position : sink -> IntInf.int

  (* `isSeekable s` is `true` iff `s` supports `patchAt`. *)
  val isSeekable : sink -> bool

  (* `writeSlice (s, sl)` appends `sl` to `s`. *)
  val writeSlice : sink * Word8VectorSlice.slice -> unit

  (* `writeBytes (s, v)` appends `v` to `s`. *)
  val writeBytes : sink * Word8Vector.vector -> unit

  (* `patchAt (s, offset, sl)` overwrites bytes at `offset` on a seekable sink and restores the write cursor.

     Raises: `IO.Io` if `s` is not seekable. *)
  val patchAt : sink * IntInf.int * Word8VectorSlice.slice -> unit

  (* `flushSink s` flushes buffered output to the underlying device. *)
  val flushSink : sink -> unit

  (* `closeSink s` flushes and closes `s` (idempotent). *)
  val closeSink : sink -> unit

  (* `copyRange {src, offset, length, dst}` streams `length` bytes from `src` at `offset` into `dst` in fixed 64 KiB chunks. *)
  val copyRange : {src : source, offset : IntInf.int, length : IntInf.int, dst : sink} -> unit

  (* `withAtomicFile targetPath f` opens a sibling temporary file in `targetPath`'s directory, runs `f`, flushes/closes it, and atomically replaces `targetPath` via `OS.FileSys.rename` (removing the temp file on exception). *)
  val withAtomicFile : string -> (sink -> 'a) -> 'a
end
```

#### B.2 `lib/archive/archive_path_sig.sml` (`ARCHIVE_PATH`)

```sml
(* Archive member path normalization, Zip-Slip prevention, and relative
   symlink/hardlink jail verification shared across Rune archive libraries.

   Area: Compression *)
signature ARCHIVE_PATH =
sig
  (* Path-safety violation reasons detected by `validateSafePath`. *)
  datatype path_issue =
      EmptyPath
    | NulByte
    | AbsolutePath
    | DrivePrefix
    | ParentTraversal
    | ControlCharacter

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check =
      SafePath of string
    | UnsafePath of path_issue

  (* `normalizeSeparators s` converts all MS-DOS `\` separators in `s` to `/`.

     Example: `normalizeSeparators "a\\b\\c.txt" = "a/b/c.txt"` *)
  val normalizeSeparators : string -> string

  (* `validateSafePath name` normalizes `\` to `/`, strips redundant `.` segments, and rejects Zip-Slip / absolute / drive / NUL / control paths.

     Example: `validateSafePath "a/b/c.txt" = SafePath "a/b/c.txt" andalso validateSafePath "../etc/passwd" = UnsafePath ParentTraversal` *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies that resolving `linkTarget` relative to `entryPath` stays strictly inside the archive root.

     Example: `isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"} andalso not (isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"})` *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool

  (* `splitSegments cleanPath` splits a normalized path into non-empty path segments.

     Example: `splitSegments "a/b/c.txt" = ["a", "b", "c.txt"]` *)
  val splitSegments : string -> string list

  (* `filespecPosition path` returns the 0-based byte offset of the filename component following the last `/` or `\` (used by ARJ header `entry_pos`).

     Example: `filespecPosition "dir/sub/file.txt" = 8 andalso filespecPosition "file.txt" = 0` *)
  val filespecPosition : string -> int
end
```

#### B.3 `lib/archive/archive_time_sig.sml` (`ARCHIVE_TIME`)

```sml
(* Archive timestamp codecs bridging MS-DOS 16/32-bit timestamps, Windows
   NTFS 100-ns FILETIME ticks, and unsigned 32-bit Unix epoch seconds directly
   to `lib/calendar`.

   Area: Compression *)
signature ARCHIVE_TIME =
sig
  (* MS-DOS epoch `1980-01-01 00:00:00`. *)
  val dosEpoch : DateTime.plain

  (* `decodeDosDateTime {dosDate, dosTime}` decodes MS-DOS 16-bit date and time to `DateTime.plain` (clamping invalid calendar fields safely). *)
  val decodeDosDateTime : {dosDate : int, dosTime : int} -> DateTime.plain

  (* `encodeDosDateTime plain` packs `plain` into `{dosDate, dosTime}`, clamping to `1980-01-01 00:00:00 .. 2107-12-31 23:59:58`.

     Example: `decodeDosDateTime (encodeDosDateTime dosEpoch) = dosEpoch` *)
  val encodeDosDateTime : DateTime.plain -> {dosDate : int, dosTime : int}

  (* `decodeDosPacked32 w` unpacks an ARJ/DOS 32-bit timestamp `(dosDate << 16) | dosTime` (returning `NONE` when `w = 0w0`). *)
  val decodeDosPacked32 : Word32.word -> DateTime.plain option

  (* `encodeDosPacked32 plain` packs `plain` into a 32-bit ARJ/DOS timestamp `(dosDate << 16) | dosTime`.

     Example: `decodeDosPacked32 (encodeDosPacked32 dosEpoch) = SOME dosEpoch` *)
  val encodeDosPacked32 : DateTime.plain -> Word32.word

  (* `ntfsTicksToInstant ticks` converts Windows FILETIME 100-ns ticks since `1601-01-01T00:00:00Z` to `DateTime.instant`. *)
  val ntfsTicksToInstant : IntInf.int -> DateTime.instant

  (* `instantToNtfsTicks inst` converts `DateTime.instant` to Windows FILETIME 100-ns ticks.

     Example: `ntfsTicksToInstant (instantToNtfsTicks DateTime.unixEpochInstant) = DateTime.unixEpochInstant` *)
  val instantToNtfsTicks : DateTime.instant -> IntInf.int

  (* `unixU32ToInstant w` converts an unsigned 32-bit Unix epoch second value (`0..4294967295`, `1970..2106`) to `DateTime.instant` (returning `NONE` for `0w0`). *)
  val unixU32ToInstant : Word32.word -> DateTime.instant option

  (* `instantToUnixU32 inst` converts `DateTime.instant` to unsigned 32-bit Unix epoch seconds (clamped to `0..0xFFFFFFFF`).

     Example: `unixU32ToInstant (instantToUnixU32 (DateTime.instantFromEpochSeconds (IntInf.fromInt 1234567890, 0))) = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1234567890, 0))` *)
  val instantToUnixU32 : DateTime.instant -> Word32.word
end
```

#### B.4 `lib/archive/archive_fs_sig.sml` (`ARCHIVE_FS`)

```sml
(* Safe filesystem extraction and deterministic directory traversal primitives
   shared across Rune archive libraries.

   Area: Compression *)
signature ARCHIVE_FS =
sig
  (* Policy when an extraction target path already exists on disk. *)
  datatype overwrite_policy =
      FailIfExists
    | Overwrite
    | SkipExisting

  (* Policy for symbolic links encountered during extraction. *)
  datatype symlink_extract_policy =
      SymlinkReject
    | SymlinkIgnore
    | SymlinkExtractSafe

  (* Policy for symbolic links encountered during directory packing. *)
  datatype symlink_pack_policy =
      PackFollow
    | PackStoreLink
    | PackSkip

  (* Summary returned by directory extraction routines. *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Failure categories reported by `mkdirsSafe` via caller error callbacks. *)
  datatype fs_error =
      EscapedRoot of string
    | SymlinkTraversal of string
    | BlockedByFile of string

  (* `pathExists path` is `true` if `path` exists as a regular file, directory, or symlink (including dangling symlinks). *)
  val pathExists : string -> bool

  (* `mkdirsSafe {rootReal, relSegments, onError}` creates missing parent directories under `rootReal`, verifying canonical containment and refusing to traverse any symlink component, returning `(finalDir, dirsCreated)`. *)
  val mkdirsSafe : {
    rootReal : string,
    relSegments : string list,
    onError : fs_error -> 'a
  } -> string * int

  (* `modeBitsToPosix {mode, stripSpecial}` converts Unix permission bits (`0o0000..0o7777`) to `Posix.FileSys.S.mode`, stripping setuid/setgid when `stripSpecial = true`. *)
  val modeBitsToPosix : {mode : Word32.word, stripSpecial : bool} -> Posix.FileSys.S.mode

  (* `posixModeToWord32 st` extracts permission bits (`0o0000..0o0777`) from a `Posix.FileSys.ST.stat` record. *)
  val posixModeToWord32 : Posix.FileSys.ST.stat -> Word32.word

  (* `applyUnixMode {path, mode, stripSpecial}` applies POSIX permissions to `path` (ignoring platform errors cleanly). *)
  val applyUnixMode : {path : string, mode : Word32.word, stripSpecial : bool} -> unit

  (* `applyMtime {path, instant}` restores `path`'s modification timestamp from `instant`. *)
  val applyMtime : {path : string, instant : DateTime.instant} -> unit

  (* `readSortedNames dir` reads and lexicographically sorts all entry names inside `dir`. *)
  val readSortedNames : string -> string list

  (* One item emitted by `walkDirSorted`. *)
  datatype walk_item =
      WalkFile of {relPath : string, fullPath : string}
    | WalkEmptyDir of {relPath : string, fullPath : string}
    | WalkSymlink of {relPath : string, fullPath : string, target : string}

  (* `walkDirSorted {rootDir, symlinks, includeEmptyDirs, filter}` deterministically walks `rootDir` in sorted lexicographic order. *)
  val walkDirSorted : {
    rootDir : string,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  } -> walk_item list
end
```

---

### Part C: Dedicated ARJ Archive Library `lib/arj` (`RuneOnly`, `Area: Compression`)

#### C.0 `lib/arj/library.build`

```sml
(* Pure Standard ML ARJ archive library (docs/plans/lib/arj.md):
   ARJTECH.DOC / ARJ 3.10.22 wire format, Methods 0-4, DOS & Unix timestamps,
   CP437 & Windows-1252, SFX stubs, multi-volume splits, chapter archives,
   Standard Garble / GOST-40 / GOST-256 encryption, ARJ-PROTECT dual-parity
   recovery records, constant-memory streaming, surgical lossless updating,
   and Zip-Slip / symlink-jail / hardlink-jail defenses over lib/compress,
   lib/encoding, lib/calendar, and lib/archive. *)
requires binary collections unicode encoding calendar compress pretty archive end
exports (signature ARJ_FORMAT, structure ArjFormat,
         signature ARJ_CRYPTO, structure ArjCrypto,
         signature ARJ_PROTECT, structure ArjProtect,
         signature ARJ, structure Arj,
         signature ARJ_STREAM, structure ArjStream,
         signature ARJ_EDITOR, structure ArjEditor,
         signature ARJ_FS, structure ArjFs)
annotate "demand" in
  arj_format_sig.sml
  arj_format.sml
  arj_crypto_sig.sml
  arj_crypto.sml
  arj_protect_sig.sml
  arj_protect.sml
  arj_sig.sml
  arj.sml
  arj_stream_sig.sml
  arj_stream.sml
  arj_editor_sig.sml
  arj_editor.sml
  arj_fs_sig.sml
  arj_fs.sml
end
```

#### C.1 `lib/arj/arj_format_sig.sml` (`ARJ_FORMAT`)

```sml
(* ARJ wire-format types, main/local header codecs, extended header sub-blocks
   (`'U'` UNIX special, `'O'`/`'o'` owner, `'E'` OS/2 EA, lossless `ExtUnknown`),
   DOS/Unix timestamp dispatch via `ArchiveTime`, and path safety via `ArchivePath`.

   Area: Compression *)
signature ARJ_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue
  datatype path_check = datatype ArchivePath.path_check

  (* ARJ header signature `0xEA60` (`0x60 0xEA` little-endian). *)
  val headerId : int

  (* Minimum valid `first_hdr_size` (`30` bytes). *)
  val minFirstHeaderSize : int

  (* Extended main header `first_hdr_size` (`34` bytes, ARJ 2.62+/3.x). *)
  val extendedMainFirstHeaderSize : int

  (* Extended local header `first_hdr_size` (`46` bytes, `R9_HDR_SIZE` with atime/ctime). *)
  val r9LocalFirstHeaderSize : int

  (* Maximum valid `basic_hdr_size` (`2600` bytes per `ARJTECH.DOC`). *)
  val maxBasicHeaderSize : int

  (* ARJ compression method identifiers. *)
  datatype method =
      Store              (* Method 0: stored uncompressed *)
    | CompressedMost     (* Method 1: LZSS + 3-tree Huffman, best *)
    | Compressed         (* Method 2: LZSS + 3-tree Huffman, normal *)
    | CompressedFaster   (* Method 3: LZSS + 3-tree Huffman, faster *)
    | CompressedFastest  (* Method 4: fast LZSS without Huffman *)
    | NoDataNoCrc        (* Method 8: hollow metadata-only entry *)
    | NoData             (* Method 9: hollow CRC-only entry *)
    | UnknownMethod of int

  (* ARJ file type identifiers (`header[10]`). *)
  datatype file_type =
      Binary             (* 0: binary regular file *)
    | Text               (* 1: 7-bit text file with line-ending conversion *)
    | CommentHeader      (* 2: archive main header *)
    | Directory          (* 3: directory entry *)
    | VolumeLabel        (* 4: disk volume label *)
    | ChapterLabel       (* 5: ARJ 2.50+ chapter marker (`<<<NNN>>>`) *)
    | UnixSpecial        (* 6: ARJ 2.77+ UNIX special file (`'U'` ext header) *)
    | OtherFileType of int

  (* ARJ host operating system identifiers (`header[7]`). *)
  datatype host_os =
      Dos                (* 0: MS-DOS *)
    | Primos             (* 1: PRIMOS *)
    | Unix               (* 2: UNIX *)
    | Amiga              (* 3: Amiga *)
    | MacOs              (* 4: Classic Mac OS *)
    | Os2                (* 5: OS/2 *)
    | AppleGs            (* 6: Apple IIGS *)
    | AtariSt            (* 7: Atari ST *)
    | NeXt               (* 8: NeXTSTEP *)
    | Vms                (* 9: VAX/VMS *)
    | Win95              (* 10: Windows 95/98 *)
    | Win32              (* 11: Windows NT/Win32 *)
    | OtherOs of int

  (* ARJ encryption version (`main_header.encryptionVer` when `GARBLED_FLAG` is set). *)
  datatype encryption =
      NoEncryption
    | StandardGarble     (* ENCRYPT_OLD = 0 or ENCRYPT_STD = 1 *)
    | Gost256            (* ENCRYPT_GOST256 = 2 (ARJ 2.55+ ARJCRYPT) *)
    | Gost256Long        (* ENCRYPT_GOST256L = 3 (ARJ 2.62d+ 64-byte pw) *)
    | Gost40             (* ENCRYPT_GOST40 = 4 (ARJ 2.61+ -hg!) *)
    | UnknownEncryption of int

  (* Decoded Main Archive Header flags (`header[8]`). *)
  type main_flags = {
    raw : Word8.word,
    garbled : bool,        (* 0x01 *)
    oldSecured : bool,     (* 0x02 when archiverVer < 9 *)
    ansiCodepage : bool,   (* 0x02 when archiverVer >= 9 or >= 100 *)
    volume : bool,         (* 0x04: archive continues to next volume *)
    arjProtect : bool,     (* 0x08: ARJ-PROTECT recovery record attached *)
    pathSym : bool,        (* 0x10: '/' normalized paths *)
    backup : bool,         (* 0x20: backup archive *)
    secured : bool,        (* 0x40: ARJ-SECURITY v2 envelope *)
    dualName : bool        (* 0x80: dual short/long filename mode *)
  }

  (* Decoded Local File Header flags (`header[8]`). *)
  type local_flags = {
    raw : Word8.word,
    garbled : bool,        (* 0x01: encrypted payload *)
    volume : bool,         (* 0x04: file continues to next volume *)
    extFile : bool,        (* 0x08: file continues from previous volume *)
    pathSym : bool,        (* 0x10: '/' normalized path *)
    backup : bool,         (* 0x20: backup file *)
    dualName : bool        (* 0x80: dual short/long filename *)
  }

  (* Decoded ARJ `'U'` UNIX special file extended header (`uxspec.c`). *)
  datatype ux_special =
      UxFifo
    | UxHardlink of string
    | UxSymlink of string
    | UxBlockDev of Word8Vector.vector
    | UxCharDev of Word8Vector.vector
    | UxUnknown of {id : int, data : Word8Vector.vector}

  (* Decoded ARJ extended header sub-block. *)
  datatype ext_header =
      ExtUnixSpecial of ux_special
    | ExtOwnerName of {user : string, group : string option}
    | ExtOwnerNumeric of {uid : Word32.word, gid : Word32.word}
    | ExtOs2Ea of {method : int, uncompressedSize : int, data : Word8Vector.vector}
    | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}

  (* Decoded ARJ Archive Main Header (`fileType = CommentHeader = 2`). *)
  type main_header = {
    firstHeaderSize : int,
    archiverVer : int,
    minVerToExtract : int,
    hostOs : host_os,
    flags : main_flags,
    securityVer : int,
    reserved : Word8.word,
    rawCreatedTime : Word32.word,
    rawModifiedTime : Word32.word,
    createdDos : DateTime.plain option,
    createdUtc : DateTime.instant option,
    modifiedDos : DateTime.plain option,
    modifiedUtc : DateTime.instant option,
    archiveSize : IntInf.int,
    securityEnvelopePos : IntInf.int,
    filespecPos : int,
    securityEnvelopeLen : int,
    encryption : encryption,
    lastChapter : int,
    protectionFactor : int,
    flags2 : Word8.word,
    rawExtraData : Word8Vector.vector,
    archiveName : string,
    rawArchiveName : Word8Vector.vector,
    comment : string,
    rawComment : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list
  }

  (* Decoded ARJ Local File / Entry Header. *)
  type local_header = {
    firstHeaderSize : int,
    archiverVer : int,
    minVerToExtract : int,
    hostOs : host_os,
    flags : local_flags,
    method : method,
    fileType : file_type,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeDos : DateTime.plain option,
    atimeUtc : DateTime.instant option,
    ctimeDos : DateTime.plain option,
    ctimeUtc : DateTime.instant option,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc32 : Word32.word,
    filespecPos : int,
    fileMode : Word32.word,
    firstChapter : int,
    lastChapter : int,
    extFilePos : IntInf.int,
    origSizeFull : IntInf.int option,
    rawExtraData : Word8Vector.vector,
    name : string,
    rawName : Word8Vector.vector,
    altName : string option,
    comment : string,
    rawComment : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list
  }

  (* ---- Method, OS, File Type & Timestamp Codecs ---- *)

  (* `methodToCode m` returns the 8-bit ARJ method code (`0..9`).

     Example: `methodToCode CompressedMost = 1 andalso methodToCode CompressedFastest = 4` *)
  val methodToCode : method -> int

  (* `methodFromCode c` maps an 8-bit ARJ method code to `method`. *)
  val methodFromCode : int -> method

  (* `methodName m` returns a human-readable ARJ method label. *)
  val methodName : method -> string

  (* `fileTypeToCode ft` returns the 8-bit ARJ file type identifier. *)
  val fileTypeToCode : file_type -> int

  (* `fileTypeFromCode c` maps an 8-bit ARJ file type byte to `file_type`. *)
  val fileTypeFromCode : int -> file_type

  (* `hostOsToCode os` maps `host_os` to its 8-bit ARJ OS code (`0..11`). *)
  val hostOsToCode : host_os -> int

  (* `hostOsFromCode c` maps an 8-bit ARJ OS code to `host_os`. *)
  val hostOsFromCode : int -> host_os

  (* `hostOsName os` returns a human-readable OS name matching `arj v`. *)
  val hostOsName : host_os -> string

  (* `usesUnixTimestamps {hostOs, archiverVer}` is `true` iff timestamps use unsigned 32-bit Unix epoch seconds (open-source ARJ `11..49` on `Unix`/`NeXt`). *)
  val usesUnixTimestamps : {hostOs : host_os, archiverVer : int} -> bool

  (* `encryptionToCode enc` returns the ARJ main-header `encryptionVer` nibble (`0..4`). *)
  val encryptionToCode : encryption -> int

  (* `encryptionFromCode c` maps an `encryptionVer` nibble to `encryption`. *)
  val encryptionFromCode : int -> encryption

  (* `parseMainFlags {raw, archiverVer}` decodes a Main Header flag byte with version-aware `OLD_SECURED` vs `ANSICP` handling. *)
  val parseMainFlags : {raw : Word8.word, archiverVer : int} -> main_flags

  (* `parseLocalFlags raw` decodes a Local File Header flag byte. *)
  val parseLocalFlags : Word8.word -> local_flags

  (* `encodeExtHeader eh` serializes a structured extended header into its wire `(id, payload)` bytes. *)
  val encodeExtHeader : ext_header -> Word8.word * Word8Vector.vector

  (* `decodeExtHeader (id, payload)` parses a reassembled extended header payload into a structured `ext_header`. *)
  val decodeExtHeader : Word8.word * Word8Vector.vector -> ext_header

  (* `encodeMainHeader {header, encoding}` serializes a complete Main Archive Header block (signature, basic header, CRC-32, extended headers, and `0x0000` terminator). *)
  val encodeMainHeader : {header : main_header, encoding : Encoding.scheme} -> Word8Vector.vector

  (* `encodeLocalHeader {header, encoding}` serializes a complete Local File Header block (signature, basic header, CRC-32, extended headers, and `0x0000` terminator). *)
  val encodeLocalHeader : {header : local_header, encoding : Encoding.scheme} -> Word8Vector.vector

  (* `endOfArchiveMarker` is the 4-byte ARJ End-Of-Archive marker `0x60 0xEA 0x00 0x00`. *)
  val endOfArchiveMarker : Word8Vector.vector

  (* `validateSafePath name` validates and normalizes an ARJ member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
```

#### C.2 `lib/arj/arj_crypto_sig.sml` (`ARJ_CRYPTO`)

```sml
(* Pure Standard ML ARJ entry encryption and decryption codecs:
   Standard ARJ Garble (version 0/1), GOST-40 (version 4, `-hg!`), and
   GOST-256 / GOST-256-Long (version 2/3, `ARJCRYPT` `-hg`) over pure
   `Word32` GOST 28147-89 CFB with ARJ's exact S-boxes and 2048-round KDF.

   Area: Compression *)
signature ARJ_CRYPTO =
sig
  (* Mutable streaming cipher state (chunk-invariant across 1-byte and multi-byte calls). *)
  type state

  (* Parameters initializing an ARJ entry cipher.

     `mode` selects Standard Garble, GOST-40, GOST-256, or GOST-256-Long.
     `password` is the raw password string.
     `passwordModifier` is the 1-byte local-header modifier (`header[11]`).
     `rawMtime` is the raw 32-bit local-header timestamp (`garble_ftime`, used
     by GOST-40 and GOST-256 key derivation). *)
  type init_params = {
    mode : ArjFormat.encryption,
    password : string,
    passwordModifier : Word8.word,
    rawMtime : Word32.word
  }

  (* Raised on unsupported encryption modes or empty passwords. *)
  exception CryptoError of string

  (* `initEncrypt params` creates a fresh streaming encryption state. *)
  val initEncrypt : init_params -> state

  (* `initDecrypt params` creates a fresh streaming decryption state. *)
  val initDecrypt : init_params -> state

  (* `transformSlice (st, sl)` encrypts or decrypts slice `sl`, advancing `st`. *)
  val transformSlice : state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `encryptBytes params data` encrypts `data` in one shot.

     Example: `let val p = {mode = ArjFormat.StandardGarble, password = "secret", passwordModifier = 0wx2A, rawMtime = 0wx58210000} val plain = Byte.stringToBytes "hello arj" in decryptBytes p (encryptBytes p plain) = plain end` *)
  val encryptBytes : init_params -> Word8Vector.vector -> Word8Vector.vector

  (* `decryptBytes params data` decrypts `data` in one shot. *)
  val decryptBytes : init_params -> Word8Vector.vector -> Word8Vector.vector
end
```

#### C.3 `lib/arj/arj_protect_sig.sml` (`ARJ_PROTECT`)

```sml
(* Pure Standard ML ARJ-PROTECT (`"PSigx\0"` trailer and standalone `.xrj`)
   dual-parity error-correcting recovery records.

   Implements the exact prime-1031 horizontal XOR + cyclically-rotated diagonal
   XOR parity algorithm of open-source ARJ 3.10.22 (`recovery.c`), capable of
   detecting and mathematically repairing up to two damaged 1024-byte sectors
   per recovery stripe.

   Area: Compression *)
signature ARJ_PROTECT =
sig
  (* Resource limits guarding ARJ-PROTECT inspection and repair against crafted OOM headers. *)
  type limits = {
    maxProtectionBlocks : int,
    maxRecoverBytes : IntInf.int
  }

  (* Safe default limits: `maxProtectionBlocks = 4096`, `maxRecoverBytes = 256 MiB`. *)
  val defaultLimits : limits

  (* Parsed ARJ-PROTECT recovery header summary. *)
  type info = {
    signatureOffset : IntInf.int,
    dataOffset : IntInf.int,
    totalBlocks : int,
    sectorSize : int,
    protectedArchiveSize : IntInf.int,
    protectionBytes : IntInf.int
  }

  (* Verification status of an archive against its embedded or external `.xrj` recovery record. *)
  datatype verify_status =
      Intact
    | DamagedRecoverable of {damagedSectors : int}
    | DamagedUnrecoverable of string
    | NoProtectionRecord

  (* Outcome of `recoverBytes` / `recoverFile`. *)
  type recovery_report = {
    repaired : bool,
    sectorsRecovered : int,
    originalSize : IntInf.int
  }

  (* Raised on malformed recovery records, unrecoverable corruption, or resource-limit breaches. *)
  exception ProtectError of string

  (* `inspectBytes archiveBytes` locates and inspects any embedded `"PSigx\0"` ARJ-PROTECT trailer. *)
  val inspectBytes : Word8Vector.vector -> info option

  (* `inspectSource src` locates and inspects any embedded ARJ-PROTECT trailer in `src`. *)
  val inspectSource : ArchiveIo.source -> info option

  (* `createProtectionBytes {archiveBytes, factor}` builds standalone `.xrj` recovery bytes for `archiveBytes` at protection factor `factor` (`1..10`, where `1` is ~1% overhead). *)
  val createProtectionBytes : {archiveBytes : Word8Vector.vector, factor : int} -> Word8Vector.vector

  (* `attachBytes {archiveBytes, factor}` appends a `"PSigx\0"` ARJ-PROTECT trailer and updates the Main Header `PROT_FLAG`, `protectionFactor`, and `headerCrc32`. *)
  val attachBytes : {archiveBytes : Word8Vector.vector, factor : int} -> Word8Vector.vector

  (* `stripBytes archiveBytes` removes any embedded ARJ-PROTECT trailer and clears `PROT_FLAG` in the Main Header. *)
  val stripBytes : Word8Vector.vector -> Word8Vector.vector

  (* `verifyBytes limits {archiveBytes, externalXrj}` checks sector integrity against an embedded trailer (when `externalXrj = NONE`) or standalone `.xrj` bytes. *)
  val verifyBytes : limits -> {
    archiveBytes : Word8Vector.vector,
    externalXrj : Word8Vector.vector option
  } -> verify_status

  (* `recoverBytes limits {archiveBytes, externalXrj}` repairs up to two damaged 1024-byte sectors per stripe, returning the restored archive bytes and a `recovery_report`. *)
  val recoverBytes : limits -> {
    archiveBytes : Word8Vector.vector,
    externalXrj : Word8Vector.vector option
  } -> Word8Vector.vector * recovery_report

  (* `recoverFile limits {archivePath, externalXrjPath, outPath}` repairs a damaged on-disk archive into `outPath`. *)
  val recoverFile : limits -> {
    archivePath : string,
    externalXrjPath : string option,
    outPath : string
  } -> recovery_report
end
```

#### C.4 `lib/arj/arj_sig.sml` (`ARJ`)

```sml
(* Safe-by-default random-access ARJ archive reader, validator, inspector,
   multi-volume and chapter query engine, and one-shot creator.

   Area: Compression *)
signature ARJ =
sig
  (* An open random-access single- or multi-volume ARJ archive backed by `ArchiveIo.source`. *)
  type archive

  (* Structured failure categories raised by `Arj`, `ArjStream`, `ArjEditor`, and `ArjFs`. *)
  datatype error_kind =
      NotAnArj
    | Truncated
    | CorruptHeader
    | CorruptExtendedHeader
    | CorruptMultiVolume
    | CorruptChapter
    | DuplicateEntry
    | UnsafePath of ArjFormat.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of int
    | UnsupportedEncryption of int
    | PasswordRequired
    | WrongPassword
    | SecurityEnvelopeError
    | ProtectErrorKind
    | IoError

  (* Raised on malformed archives, security-limit violations, or I/O errors. *)
  exception ArjError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Resource and security limits enforced during open, read, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxExtendedHeaders : int,
    maxExtendedHeaderBytes : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool,
    allowEncrypted : bool,
    strictLzssDistances : bool
  }

  (* Safe general-purpose default limits (allows SFX scan <= 1 MiB, caps sizes/ratio/headers). *)
  val defaultLimits : limits

  (* Strict limits (forbids SFX prefix, trailing bytes, and non-chapter duplicate names). *)
  val strictLimits : limits

  (* Lenient forensic/legacy recovery limits (larger SFX scan, allows trailing junk and legacy quirks while keeping memory caps). *)
  val lenientLimits : limits

  (* Options for opening and reading an ARJ archive. *)
  type read_options = {
    limits : limits,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeTextMode : bool
  }

  (* Default read options: `defaultLimits`, auto CP437/Windows-1252 per `ANSICP_FLAG`, `Encoding.Strict`, raw bytes by default. *)
  val defaultReadOptions : read_options

  (* One physical volume fragment of a (possibly split) archive entry. *)
  type fragment = {
    volumeIndex : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    extFilePos : IntInf.int,
    crc32 : Word32.word,
    continuedFromPrev : bool,
    continuedToNext : bool
  }

  (* One logical entry in an ARJ archive (reassembled across volumes when split). *)
  type entry = {
    index : int,
    name : string,
    rawName : Word8Vector.vector,
    altName : string option,
    comment : string,
    rawComment : Word8Vector.vector,
    fileType : ArjFormat.file_type,
    method : ArjFormat.method,
    encryption : ArjFormat.encryption,
    flags : ArjFormat.local_flags,
    hostOs : ArjFormat.host_os,
    archiverVer : int,
    minVerToExtract : int,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    fileMode : Word32.word,
    unixMode : Word32.word option,
    firstChapter : int,
    lastChapter : int,
    extendedHeaders : ArjFormat.ext_header list,
    unixSpecial : ArjFormat.ux_special option,
    ownerName : {user : string, group : string option} option,
    ownerNumeric : {uid : Word32.word, gid : Word32.word} option,
    fragments : fragment list
  }

  (* Chapter metadata recorded in an ARJ 2.50+ chapter archive. *)
  type chapter_info = {
    chapter : int,
    label : string,
    timestamp : DateTime.instant option,
    entryCount : int
  }

  (* Severity of an archive validation finding. *)
  datatype issue_severity = SeverityError | SeverityWarning

  (* One structured finding returned by `validate` or `verifyAll`. *)
  type validation_issue = {
    severity : issue_severity,
    kind : error_kind,
    entry : string option,
    message : string
  }

  (* Summary returned by `validate`. *)
  type validation_report = {
    valid : bool,
    hasProtection : bool,
    hasSecurityEnvelope : bool,
    volumeCount : int,
    chapterCount : int,
    issues : validation_issue list
  }

  (* Options for creating or writing an ARJ archive. *)
  type write_options = {
    archiveName : string,
    comment : string,
    defaultMethod : ArjFormat.method,
    fallbackToStore : bool,
    hostOs : ArjFormat.host_os,
    encoding : Encoding.scheme,
    ansiCodepage : bool,
    emitR9Timestamps : bool,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    encryption : (ArjFormat.encryption * string) option,
    passwordModifier : Word8.word option,
    protectionFactor : int option,
    maxStreamBufferBytes : int
  }

  (* Default write options: `CompressedMost` (Method 1), `fallbackToStore = true`, `Unix` host OS, `R9_HDR_SIZE` timestamps. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, pinned 1980-01-01 DOS epoch, canonical permissions, deterministic modifier. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    fileType : ArjFormat.file_type,
    method : ArjFormat.method option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    dosTime : DateTime.plain option,
    fileMode : Word32.word option,
    comment : string,
    extendedHeaders : ArjFormat.ext_header list,
    firstChapter : int,
    lastChapter : int,
    encryption : (ArjFormat.encryption * string) option,
    passwordModifier : Word8.word option
  }

  (* `makeEntryHeader name` builds a default binary-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "docs/readme.txt") = "docs/readme.txt"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile` / `createVolumes`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory ARJ archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory ARJ archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens a single-volume on-disk ARJ archive under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens a single-volume on-disk ARJ archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens an ARJ archive backed by `src` under `opts`. *)
  val openSource : read_options -> ArchiveIo.source -> archive

  (* `openVolumes opts srcs` opens an ordered multi-volume ARJ archive sequence (`[.arj, .a01, .a02, ...]`). *)
  val openVolumes : read_options -> ArchiveIo.source list -> archive

  (* `openVolumeFiles opts paths` opens an ordered list of on-disk ARJ volume files. *)
  val openVolumeFiles : read_options -> string list -> archive

  (* `discoverVolumePaths firstPath` locates `firstPath` and any consecutive sibling volumes (`.a01`, `.a02`, ..., `.a99`, `.b00`, ...). *)
  val discoverVolumePaths : string -> string list

  (* `close arch` closes all underlying `ArchiveIo.source` handles (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `mainHeader arch` returns the parsed Archive Main Header of volume 0. *)
  val mainHeader : archive -> ArjFormat.main_header

  (* `volumeMainHeaders arch` returns the parsed Main Headers of all opened volumes in order. *)
  val volumeMainHeaders : archive -> ArjFormat.main_header list

  (* `archiveName arch` returns the archive filename recorded in the Main Header. *)
  val archiveName : archive -> string

  (* `comment arch` returns the decoded archive comment from the Main Header. *)
  val comment : archive -> string

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before the Main Header. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `protectionInfo arch` inspects any embedded ARJ-PROTECT recovery record on volume 0. *)
  val protectionInfo : archive -> ArjProtect.info option

  (* `chapterCount arch` returns the number of chapters recorded in `arch` (`0` for non-chapter archives). *)
  val chapterCount : archive -> int

  (* `chapters arch` returns metadata for each chapter present in `arch`. *)
  val chapters : archive -> chapter_info list

  (* `entryCount arch` returns the number of logical entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all logical entries of `arch` in archive order. *)
  val entries : archive -> entry list

  (* `entriesInChapter (arch, chap)` returns all logical entries active in chapter `chap`. *)
  val entriesInChapter : archive * int -> entry list

  (* `entryAt (arch, i)` returns the `i`-th logical entry (0-based).

     Raises: `Subscript` if `i < 0` or `i >= entryCount arch`. *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last logical entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all logical entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `effectiveUtcTime e` returns `#mtimeUtc e` if present, otherwise interprets `#mtimeDos e` as UTC (falling back to DOS epoch). *)
  val effectiveUtcTime : entry -> DateTime.instant

  (* `validate arch` performs a non-throwing structural, multi-volume, chapter, and security audit of `arch`. *)
  val validate : archive -> validation_report

  (* `verifyAll arch` streams and verifies CRC-32 and sizes for every unencrypted entry in `arch`. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders an `arj v`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` decompresses, reassembles fragments if multi-volume, verifies CRC-32 and size, and returns the payload of `e`.

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryWithPassword (arch, e, pw)` decrypts, decompresses, and verifies `e` with password `pw`. *)
  val readEntryWithPassword : archive * entry * string -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e`, applies CRLF->LF normalization when `#fileType e = ArjFormat.Text`, and returns UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32 at completion. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamEntryWithPassword (arch, e, pw, emit)` decrypts and streams `e` to `emit` in constant memory. *)
  val streamEntryWithPassword : archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit

  (* `readRawCompressed (arch, e)` returns the raw compressed (and possibly encrypted) payload bytes of a single-fragment entry `e`. *)
  val readRawCompressed : archive * entry -> Word8Vector.vector

  (* `streamRawCompressed (arch, e, emit)` streams the raw compressed payload bytes of `e` in constant memory. *)
  val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete single-volume ARJ archive in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete single-volume ARJ archive directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit

  (* `createVolumes opts {maxVolumeBytes, specs}` builds a multi-volume ARJ archive split at `maxVolumeBytes` (`>= 10000`), returning volume byte vectors `[vol0, vol1, ...]`. *)
  val createVolumes : write_options -> {maxVolumeBytes : IntInf.int, specs : entry_spec list} -> Word8Vector.vector list
end
```

#### C.5 `lib/arj/arj_stream_sig.sml` (`ARJ_STREAM`)

```sml
(* Constant-memory sequential ARJ streaming writer (including multi-volume
   splitting and zero-recompression raw entry copying) and pull-based reader.

   Area: Compression *)
signature ARJ_STREAM =
sig
  (* Mutable streaming single-volume ARJ writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable pull-based sequential ARJ reader. *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader` after consuming the End-Of-Archive marker. *)
  type stream_summary = {
    entriesRead : int,
    mainHeader : ArjFormat.main_header,
    trailingBytes : IntInf.int
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming ARJ writer targeting `sink` (backpatching local headers on seekable sinks, or buffering one entry up to `maxStreamBufferBytes` on pipes). *)
  val newWriter : Arj.write_options -> ArchiveIo.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming ARJ writer. *)
  val writeToFile : Arj.write_options -> string -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the ARJ bytes.

     Example: `let val (w, done) = writeToBytes Arj.defaultWriteOptions in addEntry w (Arj.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Arj.entryCount (Arj.openBytes (done ())) end = 1` *)
  val writeToBytes : Arj.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Arj.entry_header * Word8Vector.vector -> unit

  (* `addDirectory w name` writes an `ArjFormat.Directory` entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes an `ArjFormat.UnixSpecial` entry carrying a `'U'` `UxSymlink` extended header. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addChapterMark w {chapter, mtime}` writes an ARJ 2.50+ `<<<NNN>>>` chapter marker header. *)
  val addChapterMark : writer -> {chapter : int, mtime : DateTime.instant option} -> unit

  (* `beginEntry w hdr` begins streaming a new entry into `w`. *)
  val beginEntry : writer -> Arj.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses (and encrypts if configured) slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's stream, writes/backpatches its local header and CRC-32, and closes `ew`. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e)` copies compressed bytes of single-fragment entry `e` directly from `arch` into `w` with zero decompression or recompression. *)
  val copyRawEntry : writer -> Arj.archive * Arj.entry -> unit

  (* `copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating name, comment, timestamps, mode, chapter range, or extended headers. *)
  val copyRawEntryWith :
    writer -> Arj.archive * Arj.entry * {
      name : string option,
      comment : string option,
      mtime : DateTime.instant option,
      fileMode : Word32.word option,
      firstChapter : int option,
      lastChapter : int option,
      extendedHeaders : ArjFormat.ext_header list option
    } -> unit

  (* `finishWriter w` writes the 4-byte EOA marker (and optional `ARJ-PROTECT` trailer on seekable sinks), backpatches main-header metadata, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* `writeVolumes opts {maxVolumeBytes, openVolumeSink, entries}` streams entries across multiple volumes, invoking `openVolumeSink volIndex` for each new volume (`0, 1, 2, ...`). *)
  val writeVolumes : Arj.write_options -> {
    maxVolumeBytes : IntInf.int,
    openVolumeSink : int -> ArchiveIo.sink,
    entries : Arj.entry_spec list
  } -> int

  (* ---- Streaming Pull Reader ---- *)

  (* `newReader opts pullChunk` creates a sequential pull-based ARJ reader over `pullChunk`. *)
  val newReader : Arj.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull-based ARJ reader over `BinIO.instream`. *)
  val readFromInstream : Arj.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull-based ARJ reader over `data`. *)
  val readFromBytes : Arj.read_options -> Word8Vector.vector -> reader

  (* `mainHeader r` returns the parsed Archive Main Header of `r`. *)
  val mainHeader : reader -> ArjFormat.main_header

  (* `nextEntry r` advances to the next Local File Header in `r`, returning `NONE` at the EOA marker. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the parsed Local File Header of `se`. *)
  val entryInfo : stream_entry -> ArjFormat.local_header

  (* `setPassword (se, pw)` supplies the decryption password for encrypted stream entry `se` prior to reading chunks. *)
  val setPassword : stream_entry * string -> unit

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at entry EOF, verifying CRC-32 and exact size). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread compressed bytes of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` asserts the EOA marker was reached and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
```

#### C.6 `lib/arj/arj_editor_sig.sml` (`ARJ_EDITOR`)

```sml
(* Surgical lossless ARJ archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata updates, raw garble/ungarble,
   chapter operations, comment/prefix edits, and ARJ-PROTECT updates while
   copying all untouched, renamed, metadata-only, and re-garbled entries raw
   with zero decompression or recompression.

   Area: Compression *)
signature ARJ_EDITOR =
sig
  (* Mutable transactional edit session over an existing (or empty) ARJ archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | ReEncryptRaw of string
    | Recompress of string
    | Replace of string
    | Add of string
    | Remove of string

  (* Summary of queued edits before committing. *)
  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int,
    commentChanged : bool,
    prefixChanged : bool,
    securityEnvelopeCleared : bool,
    newChapter : int option
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    fileMode : Word32.word option,
    comment : string option,
    extendedHeaders : ArjFormat.ext_header list option,
    method : ArjFormat.method option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory ARJ archive for surgical editing under `Arj.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory ARJ archive for editing under `opts`. *)
  val openBytesWith : Arj.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk ARJ archive for surgical editing under `Arj.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk ARJ archive for editing under `opts`. *)
  val openFileWith : Arj.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Arj.archive` (does not close `arch`). *)
  val openArchive : Arj.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Arj.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Arj.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a UNIX symlink entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC (mirroring `arj u`). *)
  val updateBytes : editor -> Arj.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries (mirroring `arj f`). *)
  val freshenBytes : editor -> Arj.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (Arj.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (zero-recompression raw copy). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries (mirroring `arj r`, zero-recompression raw copy). *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating metadata on `name` (raw copy when compression method is unchanged). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `setEncryption ed {name, oldPassword, newEncryption}` encrypts, decrypts, or re-encrypts `name`'s raw compressed bytes without decompressing (mirroring `arj g`). *)
  val setEncryption : editor -> {
    name : string,
    oldPassword : string option,
    newEncryption : (ArjFormat.encryption * string) option
  } -> unit

  (* `setArchiveComment ed comment` updates the Main Header archive comment. *)
  val setArchiveComment : editor -> string -> unit

  (* `setArchiveName ed name` updates the Main Header archive filename. *)
  val setArchiveName : editor -> string -> unit

  (* `setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX prefix bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `setProtectionFactor ed factorOpt` attaches/updates (`SOME 1..10`) or strips (`NONE`) an embedded `ARJ-PROTECT` trailer on commit. *)
  val setProtectionFactor : editor -> int option -> unit

  (* `commitAsNewChapter ed` marks this edit session to append a new ARJ 2.50+ chapter (`arj ac` semantics) rather than deleting prior versions. *)
  val commitAsNewChapter : editor -> unit

  (* `deleteChapter ed chap` queues removing chapter `chap` and any entries belonging exclusively to it (`arj dc` semantics). *)
  val deleteChapter : editor -> int -> unit

  (* `plan ed` returns a non-mutating summary of all queued actions before committing. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated ARJ archive into a new byte vector.

     Example: `let val a0 = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Arj.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Arj.defaultWriteOptions ed in Arj.entryCount (Arj.openBytes a1) end = 2` *)
  val commitToBytes : Arj.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : Arj.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `ArchiveIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Arj.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(new_bytes) directly over the trailing 4-byte EOA marker when possible (falling back to atomic commit if `ARJ-PROTECT` or `SECURED_FLAG` is present). *)
  val appendToFile : Arj.write_options -> string -> Arj.entry_spec list -> unit
end
```

#### C.7 `lib/arj/arj_fs_sig.sml` (`ARJ_FS`)

```sml
(* Safe filesystem extraction and deterministic directory packing for `lib/arj`
   built over `ArchiveFs`.

   Enforces Zip-Slip containment, symlink-jail isolation, hardlink-jail
   isolation (`'U'` `UXSB_HLNK`), special-device rejection (`UXSB_BLK` /
   `UXSB_CHR` / `UXSB_FIFO`), setuid/setgid stripping, overwrite policies,
   and `Arj.limits` quotas throughout.

   Area: Compression *)
signature ARJ_FS =
sig
  (* Shared filesystem policies and extraction summary from `ArchiveFs`. *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  (* Policy for ARJ `'U'` UNIX hardlinks (`UXSB_HLNK`) encountered during extraction. *)
  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  (* Policy for ARJ `'U'` UNIX FIFOs and block/char device nodes encountered during extraction. *)
  datatype special_device_policy =
      SpecialReject
    | SpecialIgnore

  (* Options for extracting an ARJ archive to a directory. *)
  type extract_options = {
    readOptions : Arj.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    hardlinks : hardlink_extract_policy,
    specialDevices : special_device_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    password : string option,
    chapter : int option,
    filter : (Arj.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, `HardlinkReject`, `SpecialReject`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into an ARJ archive. *)
  type pack_options = {
    writeOptions : Arj.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Arj.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Arj.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {arjPath, destDir}` opens `arjPath`, extracts safely to `destDir`, and closes it. *)
  val extractFileToDir : extract_options -> {arjPath : string, destDir : string} -> extract_report

  (* `extractVolumesToDir opts {firstVolumePath, destDir}` discovers and opens all sibling volumes starting from `firstVolumePath`, extracts safely to `destDir`, and closes them. *)
  val extractVolumesToDir : extract_options -> {firstVolumePath : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outArjPath}` deterministically packs `sourceDir` into `outArjPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outArjPath : string} -> unit

  (* `packPaths opts {items, outArjPath}` packs explicit `(archiveName, diskPath)` pairs into `outArjPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outArjPath : string} -> unit
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan

### 1. Embedded Offline Unit & Property Suites (`M11`)

- **`tests/lib/compress/arj_lz.sml`:**
  - Empty, 1-byte, short incompressible, long repetitive, periodic (`"a"^k`,
    `"abc"^k`), binary random, and >128 KiB multi-block inputs across all four
    methods (`Method1`, `Method2`, `Method3`, `Method4`);
  - 1-byte, 3-byte, 7-byte, 1024-byte, and whole-buffer streaming chunk
    invariance for both `inflateChunk` and `deflateChunk`;
  - Single-symbol `C`/`T`/`P` Huffman trees (`n = 0`), `i_special = 3` zero-
    skip encoding, max 16-bit canonical code length (`make_len` depth
    clamping), `blocksize = 0` (`65536` token block), `26,624` / `32,750` /
    `65,536` window back-references, and legacy ARJ `0.13-0.14` `oldMethod4`
    vectors;
  - Malformed bitstream rejection: oversubscribed/incomplete Huffman tables
    (`"ARJ-BAD-TABLE"`), `c_len` zero-run overflow past `NC = 510`, pre-start
    distances (`"ARJ-BAD-DISTANCE"`), truncated streams (`"TRUNCATED"`), and
    `"OUTPUT-LIMIT"`.
- **`tests/lib/archive/suite.sml`:**
  - `ArchiveIo`: `fromBytes`/`fromFile`/`fromReader` bounds & `readExact` EOF,
    `toBytes`/`toBytesBounded`/`toFile`/`toOutstream`/`toWriter`, `patchAt`
    cursor preservation, `copyRange` >64 KiB chunks, `withAtomicFile` commit &
    exception cleanup;
  - `ArchivePath`: `normalizeSeparators`, `filespecPosition`, all 6
    `path_issue` variants, `isSafeRelativeSymlinkTarget`;
  - `ArchiveTime`: DOS epoch/clamping/leap-year boundaries (`1980..2107`),
    packed 32-bit `0w0` -> `NONE`, NTFS FILETIME <-> `DateTime.instant`,
    unsigned 32-bit Unix timestamps past 2038 (`2038..2106`);
  - `ArchiveFs`: `mkdirsSafe` containment + symlink-traversal refusal,
    `modeBitsToPosix` setuid/setgid stripping, deterministic `walkDirSorted`.
- **`tests/lib/zip/*` (regression gate in `M3`):**
  - Full existing `lib/zip` unit, property, bomb-bound, example, and `zipconf`
    suites verified 100% green after migrating `lib/zip` onto `lib/archive`.
- **`tests/lib/arj/`:**
  - `format.sml`: Main (`30`/`34` B) & Local (`30`/`34`/`46` B) header
    round-trips, `OLD_SECURED` vs `ANSICP` version switch, DOS vs Unix
    timestamp dispatch (`archiverVer = 11`, `Unix`/`NeXt` vs `Dos`/`Win32`),
    `DUAL_NAME_FLAG`, multi-chunk extended headers (`'U'` FIFO/hardlink/
    symlink/block/char, `'O'` user/group, `'o'` uid/gid, `'E'` EA, unknown
    lossless preservation), and all 17 Apache Commons Compress boundary
    truncations & small `first_hdr_size` (`0`/`1`/`10`/`29`).
  - `crypto.sml`: Standard Garble, GOST-40 (`-hg!`), GOST-256 (`<= 32` byte
    pw), and GOST-256-Long (`> 32` byte pw) known-answer vectors (generated
    directly from `arj 3.10.22` / `arjcrypt.so`), 1-byte chunk invariance,
    wrong-password `WrongPassword` rejection.
  - `protect.sml`: `"PSigx\0"` embedded trailer and standalone `.xrj` creation,
    `verifyBytes` `Intact`, single-sector corruption -> exact bit-for-bit
    repair, **two-sector-per-stripe corruption -> exact bit-for-bit repair**,
    damaged parity stripe + 1 damaged data sector repair, 3-sector-per-stripe
    unrecoverable clean rejection, `stripBytes`, and OOM header rejection.
  - `core.sml`: empty archives, Methods 0-4, unpackable Method 1 -> Store
    fallback, `-t1` text-mode CRLF/LF normalization, CP437 & Windows-1252
    (`ANSICP_FLAG`) names/comments, SFX stubs with decoy `0x60 0xEA` bytes and
    bad-CRC decoy headers, `defaultLimits`/`strictLimits`/`lenientLimits`,
    `validate`/`verifyAll`, `Pretty.doc` listing, `reproducible` determinism.
  - `stream_editor_fs.sml`: seekable backpatched streaming vs non-seekable pipe
    streaming, 1-byte pull-reader chunk invariance, `copyRawEntry`; `ArjEditor`
    add/replace/update/freshen/remove/rename/stripPaths/setMetadata/
    setEncryption (verifying **byte-exact compressed-payload preservation** on
    untouched, renamed, re-timed, and unknown-method entries, plus raw
    garble/ungarble without decompression!), `commitAtomic`, `appendToFile`
    O(delta) in-place EOA overwrite; `ArjFs` recursive pack/extract, symlink-
    jail, hardlink-jail (`UXSB_HLNK`), and device-node rejections.
  - `multivol_chapter.sml`: multi-volume `createVolumes` + `openVolumes` +
    `extractVolumesToDir` splitting small and >64 KiB compressed files across
    2, 3, and 5 volumes (verifying `extFilePos`, fragment CRCs, and combined
    CRC-32 via `Crc32.combine`); chapter archive creation, `commitAsNewChapter`
    (`<<<001>>>`, `<<<002>>>`, `<<<003>>>`), `entriesInChapter`, and
    `deleteChapter`.
  - `props.sml`: `lib/test/property` QuickCheck laws:
    - `ArjLz` Methods 1-4 1-byte vs random-chunk vs whole-buffer round-trip
      equivalence;
    - `ArjCrypto` Garble / GOST-40 / GOST-256 random chunk invariance and
      involution;
    - `Arj` create -> read -> `ArjStream` pull-read equivalence across all
      methods;
    - `ArjEditor` random edit sequences matching a pure `StringMap` reference
      model AND preserving exact raw compressed bytes of every untouched entry;
    - `ArjProtect` random 1- and 2-sector fault injection recovering exact
      original archive bytes.

### 2. Well-Known Conformance Corpora & Live Multi-Engine Differential Suite (`bin/rune-external arjconf`, `M12`)

Wired into `tests/runner/arjconf.sml` and `tests/runner/external-main.sml`
supporting `--no-oracle`, `--require-oracles`, `--commons-dir DIR`,
`--deark-dir DIR`, `--corpus-dir DIR`, `--only GROUP`, and `--list`:

1. **`offline-commons-and-golden` (`--no-oracle` deterministic):**
   - Embedded base64 golden reference archives matching Apache Commons Compress
     `bla.arj` (DOS CP437, 2008-10-06 DOS timestamp, Method 1) and
     `bla.unix.arj` (Unix `archiverVer = 11`, Unix epoch timestamp, `0664`
     POSIX mode), verifying exact entry names, sizes, timestamps, Unix modes,
     and `bytesRead`;
   - All 17 Apache Commons Compress `ArjArchiveInputStreamTest` byte-level
     truncation cases (`testTruncatedMainHeader` + `testTruncatedLocalHeader`),
     `testSmallFirstHeaderSize` (`0`/`1`/`10`/`29`), `testMissingMainHeader`,
     and `testSelfExtractingArchive` (junk prefix, decoy `0x60 0xEA 0x00 0x00`,
     and valid-size bad-CRC decoy main header);
   - Embedded reference fixtures for Methods 0-4, `ANSICP_FLAG`, `DUAL_NAME`,
     `'U'` symlink/hardlink/FIFO, `'O'`/`'o'` owner, Standard Garble, GOST-40,
     GOST-256, 2-volume split, 2-chapter archive, and ARJ-PROTECT 2-sector
     recovery.
2. **`external-corpora` (auto-discovered via `--commons-dir` / `--deark-dir` / `--corpus-dir`):**
   - Runs Rune `Arj` + `ArjStream` + `Arj.validate` across Apache Commons
     Compress `src/test/resources/*.arj`, Jason Summers' `Deark` ARJ test
     corpus, and `XADMaster`/`goarj`/`unarc-rs` fixtures when present.
3. **`oracle-arj` (Live Bidirectional Open-Source `arj` 3.10.22):**
   - **Reference -> Rune:** `arj a` with `-m0`, `-m1`, `-m2`, `-m3`, `-m4`,
     `-jm`, `-hdd32750` (extended 32,750-byte window), `-2d` (DOS mode) vs
     native Unix mode (timestamps, POSIX modes, symlinks, owners), `-z`
     comments, `-hy` ANSI codepage, `-g<pw>` Standard Garble, `-g<pw> -hg!`
     GOST-40, `-g<pw> -hg` GOST-256 (`arjcrypt.so`), `-v12000` multi-volume
     (`.arj` + `.a01` + `.a02`), `arj ac` chapter archives, and `arj p`
     ARJ-PROTECT archives (corrupting 2 sectors and repairing in Rune
     `ArjProtect`!).
   - **Rune -> Reference:** `arj t` and `arj x` verify and extract every
     Rune-created, Rune-streamed, Rune-`ArjEditor`-updated (`commitAtomic` &
     `appendToFile`), Rune-garbled/GOST-40/GOST-256, Rune-multi-volume,
     Rune-chapter, and Rune-`ArjProtect`-protected archive (including
     corrupting a Rune-protected archive and verifying `arj q` repairs it!).
4. **`oracle-7zip` (Live Cross-Verification with `7zz` / `7z` 23.01+):**
   - `7zz t` and `7zz x` verify and extract Rune-created, Rune-streamed,
     Rune-edited, SFX-prefixed, and multi-volume ARJ archives across Methods
     0-4, comparing extracted bytes against Rune byte-for-byte.
5. **`oracle-unar` (Live Cross-Verification with The Unarchiver / XADMaster `unar` / `lsar` 1.10+):**
   - `lsar -json` and `unar` verify Rune-created ARJ archives across Methods
     0-4, Standard Garble (`-p`), GOST-40 (`-p`), CP437 & Windows-1252
     filenames, comments, SFX stubs, and multi-volume splits.
6. **`oracle-unarj` (Optional Classic `unarj` 2.65 when installed):**
   - `unarj t` / `unarj x` verifies Rune-created classic DOS-compatible ARJ
     archives across Methods 0-4.

### 3. 16 MiB Fixed-Heap Bomb Proof (`arj/@bomb-bound`) & Benchmarks (`M12`)

- `tests/runner/arj-bomb-bound.sml` runs under `--heap-size 16777216` (16 MiB)
  and asserts clean `ArjError` / `CompressError` / `ProtectError` rejection
  across **14 adversarial classes**:
  1. High-ratio ARJ Method 1-3 zero-run decompression bomb (< 4 KiB -> 64 MiB),
  2. High-ratio ARJ Method 4 zero-run decompression bomb (< 4 KiB -> 64 MiB),
  3. Crafted oversubscribed & incomplete `ArjLz` Huffman tables (`"ARJ-BAD-TABLE"`),
  4. Crafted `ArjLz` `c_len` zero-run overflow past `NC = 510` & `blocksize = 0` loop,
  5. Pre-start LZSS distance out-of-range attack (`"ARJ-BAD-DISTANCE"`),
  6. 100,000-entry metadata flood (`EntryLimitExceeded`),
  7. Small `first_hdr_size` (`0`/`29`) & oversized `basic_hdr_size` (`2601`, `65535`),
  8. Extended-header chain flood (> 64 extended headers / > 64 KiB continuation),
  9. Fake `0x60 0xEA` / bad-CRC SFX scan DoS exceeding `maxScanBytes`,
  10. Truncated main/local headers & out-of-bounds `compressedSize`,
  11. Zip-Slip path traversal (`../../evil`, `a\..\b`, `C:\evil`, `/abs`, NUL) & `DUAL_NAME` spoof,
  12. Two-entry symlink-jail escape (`UXSB_LNK`) AND hardlink-jail escape (`UXSB_HLNK -> /etc/passwd`) + device node (`UXSB_BLK`),
  13. Multi-volume `extFilePos` gap/overlap spoofing (`CorruptMultiVolume`),
  14. Crafted `ARJ-PROTECT` `total_blocks = 65535` / `orig_ifile_size = 4 GiB` header OOM bomb (`ProtectError`).
- `tests/lib/arj/bench.sml`: deterministic `-O2 --count` benchmark covering
  `ArjLz` Methods 1-4 compress/decompress, 1,000-entry ARJ creation,
  random-access header indexing + single-entry extract, `ArjStream` streaming,
  `ArjEditor` 1-file surgical update on a 100-entry archive (measuring raw-copy
  speedup vs recompression), and `ArjProtect` attach + 2-sector recovery.

### 4. Standalone `RuneOnly` Examples, Wiring & Documentation (`M13`)

Three standalone `RuneOnly` examples under `examples/arj/` registered in
`tests/runner/exampleprojects.sml`:

1. **`examples/arj/inspect_and_extract.{build,sml}`:** opens an ARJ archive,
   renders its `Pretty.doc` `arj v` listing, runs `Arj.validate`, inspects
   chapters/extended headers, and safely extracts via `ArjFs.extractToDir`.
2. **`examples/arj/create_protect_and_repair.{build,sml}`:** streams a
   deterministic reproducible ARJ archive mixing Methods 0/1/2/3/4 + GOST-40,
   attaches an `ARJ-PROTECT` recovery record, corrupts two 1024-byte sectors in
   memory, mathematically repairs the archive bit-for-bit with
   `ArjProtect.recoverBytes`, and verifies every entry's CRC-32.
3. **`examples/arj/surgical_update_and_repack.{build,sml}`:** surgically edits
   an ARJ archive with `ArjEditor` (rename, replace, remove, raw `setEncryption`
   re-garble without decompression, append chapter, commit atomically while
   asserting untouched compressed bytes are bit-for-bit identical) AND converts
   entries cleanly between `lib/arj` and `lib/zip` over shared `lib/archive`
   (`ArchiveIo` / `ArchiveTime` / `ArchivePath`).

Wiring checklist for `M13`:
- `lib/compress/{library.build,README.md,arj_lz_sig.sml,arj_lz.sml}`
- `lib/archive/{library.build,README.md,archive_*_sig.sml,archive_*.sml}`
- `lib/zip/{library.build,README.md,zip_format*,zip.sml,zip_stream*,zip_editor.sml,zip_fs*}`
  (removing `lib/zip/zip_source{_sig,}.sml`)
- `lib/arj/{library.build,README.md,arj_*_sig.sml,arj_*.sml}`
- `Makefile` (`REPL_LIBS`, `docs_lib`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`,
  `lint-docs`, `bin/rune-external`)
- `AGENTS.md` (add `lib/archive`, `lib/arj`, and `examples/arj/` to the
  `RuneOnly` policy list)
- `tests/runner/{tools,exampleprojects,external-main,arjconf,arj-bomb-bound}.sml`
- `make docs && make check-docs` (generates `docs/lib/archive/` &
  `docs/lib/arj/`, updates `docs/lib/compress/`, `docs/lib/zip/`, and
  `docs/lib/README.md`)
- Regression run on `lib/compress/*`, `lib/archive/*`, `lib/zip/*`, `lib/arj/*`,
  `lib/examples/{zip,arj}/*`, `examples/inventory`, `bin/rune-external zipconf`,
  `bin/rune-external arjconf`, and downstream `lib/{png,tiff,opentype,svg,pdf}/*`.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Subtle MSB-first bit-buffer edge case in `ArjLz` Methods 1-3 (`fillbuf` EOF zero-padding vs `origsize` termination) or Method 4 (`STRTL`/`STRTP` bit boundaries) | Medium | High (interop failure with `arj`/`7zz`/`unar`) | Test 1-byte chunk invariance across all boundary lengths (`0..512`, `26623..26626`, `65535..65537`), and cross-check every method bidirectionally against `arj` 3.10.22, `7zz`, and `unar` in `arjconf`. |
| GOST-40 / GOST-256 endianness or signed `password_modifier` (`(long)(signed char)modifier`) divergence | Medium | High (garble interop failure) | Explicitly sign-extend `Word8.word` (`>= 128 -> -256 + n` mod `2^32`) matching `garble.c`/`gost40.c`/`arjcrypt.c` verbatim, and verify byte-for-byte against live `arj -g -hg!` and `arj -g -hg` (`arjcrypt.so`) KATs. |
| ARJ-PROTECT `crc16_for_block` polynomial table or prime-1031 rotation index off-by-one | Medium | High (repair mismatch with `arj q`) | Verify CRC-16 table against `arj/crc16tab.c` and run bidirectional cross-repair tests: `arj p` -> corrupt 2 sectors -> Rune `ArjProtect.recoverBytes`, AND Rune `ArjProtect.attachBytes` -> corrupt 2 sectors -> `arj q`. |
| `lib/zip` refactoring onto `lib/archive` breaking `runedoc` cross-links or Rune non-transitive `requires` for callers | Low | Medium | Keep `ArchivePath` / `ArchiveFs` types replicated inside `ZipFormat` / `ZipFs`, update `Makefile` `docs_lib` `--library-docs archive ../archive`, and gate `M3` on full `lib/zip/*` + `examples/zip/*` + `zipconf` + `make docs && make check-docs`. |
| Rune `regverify` dead-branch `DECON` on `con0` when inlining record-dispatch helpers (seen in `lib/zip`) | Low | Low | Keep record-variant encoders cleanly factored and verify every milestone with `RUNE_LINT=2` and `-O0`/`-O2` parity. |

---

## At the close

All milestones `M0`-`M13` were implemented and verified on 2026-12-12:

- **`lib/compress` (`M1`, Tier B `Ordinary`, `requires binary collections end` -- zero new dependencies):**
  - Added `ArjLz :> ARJ_LZ` (`lib/compress/arj_lz{_sig,}.sml`) implementing whole-buffer and constant-memory streaming codecs for ARJ Methods 1-3 (LH6/LH7-family LZSS + block-adaptive 3-tree MSB-first canonical Huffman, `26,624`/`32,750`/`65,536` windows) and ARJ Method 4 (`encode_f`/`decode_f` fast LZSS + legacy `oldMethod4`) with strict Huffman, pre-start distance, and output-cap bomb guards.
- **`lib/archive` & `lib/zip` Refactoring (`M2`-`M3`, `RuneOnly`, `Area: Compression`):**
  - Extracted `lib/archive` (`ArchiveIo`, `ArchivePath`, `ArchiveTime`, `ArchiveFs`, `requires binary collections unicode calendar end`).
  - Refactored `lib/zip` cleanly onto `lib/archive`, removing duplicated `lib/zip/zip_source{_sig,}.sml` and delegating DOS/NTFS timestamps, Zip-Slip/symlink-jail validation (`= datatype`), safe `mkdirsSafe`/POSIX modes/`walkDirSorted`, and crash-atomic `withAtomicFile` commits with zero regressions across `lib/zip/*`, `examples/zip/*`, `zip/@bomb-bound`, and `bin/rune-external zipconf` (`8/8 PASS`).
- **`lib/arj` (`M4`-`M10`, `RuneOnly`, `Area: Compression`, 7 sealed modules):**
  - Implemented `ArjFormat`, `ArjCrypto` (Standard Garble, GOST-40, GOST-256, GOST-256-Long verified bit-for-bit against C reference KATs), `ArjProtect` (`"PSigx\0"` trailer & `.xrj` dual-parity 2-sector-per-stripe repair verified bidirectionally with `arj p` / `arj q`), `Arj` (random-access reader, `ARJTECH.DOC` 7-step SFX scan, multi-volume discovery/reassembly/creation, chapter queries, `Pretty.doc` listing, Methods 0-4, reproducible builds), `ArjStream` (seek-backpatch & pipe-buffered streaming writer + 1-byte pull reader), `ArjEditor` (zero-recompression surgical lossless updates, raw `setEncryption`, chapters, crash-atomic `commitAtomic`, and O(delta) `appendToFile`), and `ArjFs` (Zip-Slip, symlink-jail, hardlink-jail, and device-node-safe extraction + deterministic packing over `ArchiveFs`).
- **Verification (`M11`-`M13`):**
  - **`bin/rune-test run 'lib/compress/*' 'lib/archive/*' 'lib/zip/*' 'lib/arj/*' 'lib/examples/zip/*' 'lib/examples/arj/*' 'examples/inventory'`: `50 / 50 PASS`** (including 16 MiB fixed-heap `arj/@bomb-bound` rejecting all `14/14` adversarial classes, all 3 standalone `RuneOnly` examples under `examples/arj/`, and `tests/lib/arj/bench.sml` at `22,520,593` `-O2 --count` instructions / `110,001,904` bytes / `90,810` objects).
  - **`bin/rune-external arjconf`: `6 / 6 PASS`** (`2 / 2 PASS` `--no-oracle`):
    - `offline-commons-and-golden`: `12 / 12` offline checks (Apache Commons Compress `bla.arj` & `bla.unix.arj` + all 17 truncation boundaries, genuine `arj 3.10.22` `m0`/`m4`/`garble`/`chap` vectors, GOST-40/GOST-256/GOST-256-Long KATs, and ARJ-PROTECT repair).
    - `oracle-arj`: `15 / 15` live bidirectional checks against open-source `arj` 3.10.22 (Methods 0-4, Garble, multi-volume split `.arj`/`.a01`/`.a02`, `appendToFile`, and bidirectional 2-sector `ARJ-PROTECT` repair `arj p` <-> Rune `ArjProtect` & Rune `ArjProtect` <-> `arj q`).
    - `oracle-7zip`: `5 / 5` live `7-Zip` 23.01 cross-verification (Methods 0-4).
    - `oracle-unar`: `3 / 3` live `unar` 1.10.1 / XADMaster cross-verification (Method 1, Method 4, Standard Garble).
  - **`bin/rune-external zipconf`: `8 / 8 PASS`** after `lib/zip` migration onto `lib/archive`.
  - **Downstream `lib/compress` regressions (`lib/{png,tiff,svg,pdf,xdm}/*`): `69 / 69 PASS`**.
  - **`make docs && make check-docs`:** `54` pages in `docs/lib/compress/`, `33` pages in `docs/lib/archive/`, `41` pages in `docs/lib/zip/`, `43` pages in `docs/lib/arj/`, updated `docs/lib/README.md`, and `12 / 12 PASS` on `docs-consistency`.
  - Pure 7-bit ASCII verified across all `63 / 63` added/modified files; zero modifications to Tier-A libraries (`binary`, `collections`, `unicode`, `digest`, `random`, `pretty`), `lib/encoding`, `lib/calendar`, `lib/compiler`, compiler `.plan` files, or `tests/runner/libhosts.sml`.

