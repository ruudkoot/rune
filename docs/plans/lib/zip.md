# Roadmap: ZIP Archive Library (`lib/zip`) and `lib/compress` (`DeflateStream`, `Bzip2`, `Lzma`, `Zstd`) / `lib/encoding` Foundations

Rune has a mature, pure Standard ML '97 compression and binary foundation:
portable binary integer/float codecs and growable bounded buffers
([lib/binary](../../../lib/binary/README.md)), persistent maps/sets and sorts
([lib/collections](../../../lib/collections/README.md)), IEEE 802.3 CRC-32,
Adler-32, raw RFC 1951 DEFLATE, RFC 1950 ZLIB, RFC 1952 GZIP, PackBits, LZW,
CCITT T.4/T.6, and TIFF/PNG row predictors
([lib/compress](../../../lib/compress/README.md)), strict UTF-8 and ASCII
utilities ([lib/unicode](../../../lib/unicode/README.md)), streaming character
encodings ([lib/encoding](../../../lib/encoding/README.md)), cryptographic
digests and HMAC ([lib/digest](../../../lib/digest/README.md)), deterministic
PRNG ([lib/random](../../../lib/random/README.md)), exact calendar/UTC
timestamps ([lib/calendar](../../../lib/calendar/README.md)), and Wadler-Lindig
pretty printing ([lib/pretty](../../../lib/pretty/README.md)). However, Rune
currently has **no ZIP archive library**, **no streaming DEFLATE codec**, and
**no BZip2, LZMA, or Zstandard codecs**:

- `lib/compress` exposes only whole-buffer `Deflate.compress` and
  `Deflate.decompressSlice`: decompressing or compressing a large archive entry
  (or streaming a ZIP entry whose compressed size sits in a trailing Data
  Descriptor) requires buffering the entire payload in memory, and `lib/compress`
  lacks Enhanced Deflate / Deflate64 (ZIP Method 9), BZip2 (ZIP Method 12 /
  `.bz2`), LZMA (ZIP Method 14 / `.lzma`), and Zstandard (RFC 8878 / ZIP
  Method 93 / `.zst`).
- `lib/encoding` covers UTF-8/16/32, ASCII, ISO-8859-1/15, Windows-1252, and
  MacRoman, but lacks IBM PC OEM Code Page 437 (`Cp437`), the historical
  default filename and comment encoding of PKWARE APPNOTE.TXT section 6.3.2.
- Programs working with ZIP archives, OOXML (`.docx`/`.xlsx`/`.pptx`), ODF
  (`.odt`/`.ods`), EPUB, JAR/APK, Python wheels, or Rune distribution packages
  cannot read, inspect, validate, stream, create, extract, or surgically update
  `.zip` files in pure Standard ML.

This roadmap specifies **exactly what belongs in `lib/compress` versus
`lib/zip`** (plus one small `Cp437` addition to `lib/encoding`), how the
design integrates cleanly with Rune's existing libraries with zero duplication
and zero compiler/host-plan churn, and how to verify it against well-known ZIP
and compression test suites and eight live reference implementations:

- **Architectural Split (`D1`-`D4`):**
  1. **Inside `lib/compress` (Tier B `Ordinary`, `requires binary collections end`
     -- zero new dependencies, 100% backward compatible):** pure byte-stream
     compression and checksum upgrades reusable across ZIP, future TAR/HTTP/
     Parquet, and standalone `.bz2` / `.lzma` / `.zst` tools:
     - `Crc32` extensions: `computeSlice`, `updateArraySlice`, and `combine`
       (zlib GF(2) matrix squaring over `IntInf.int` lengths for >4 GiB ZIP64).
     - `DeflateStream :> DEFLATE_STREAM`: constant-memory chunked RFC 1951
       streaming `inflater` and `deflater` (32 KiB circular sliding window,
       1-byte chunk invariance, exact `consumed` byte count at stream end for
       ZIP Data Descriptors, `IntInf.int` output caps), plus opt-in **Deflate64
       / Enhanced Deflate (ZIP Method 9)** bounded decompression (64 KiB
       sliding window, distance codes 30-31, length 285 extra bits) while
       keeping existing `Deflate.decompress` strictly RFC 1951.
     - `Bzip2 :> BZIP2`: pure-SML standalone `.bz2` (single- and multi-stream)
       and **ZIP Method 12** encoder and bounded streaming/whole-buffer decoder
       with worst-case `O(N)` SA-IS Burrows-Wheeler Transform, multi-table
       canonical Huffman coding, MSB-first block/stream CRC-32, and strict
       decompression-bomb caps during RLE1 expansion.
     - `Lzma :> LZMA`: pure-SML **LZMA1** range-coded engine supporting raw
       LZMA1 streams, standalone `.lzma` (`LZMA_Alone`) files, and **ZIP Method
       14** (4-byte ZIP LZMA version/props-size header + 5-byte props + both
       General Purpose Bit Flag bit 1 EOPM-terminated and known-size-terminated
       streams), with pre-allocation `maxDictSize` and `maxOutput` bomb guards.
     - `Zstd :> ZSTD`: full pure-SML **RFC 8878 Zstandard** (`.zst` single-
       and multi-frame + skippable frames `0x184D2A50..5F` + **ZIP Method 93**)
       encoder and bounded streaming/whole-buffer decoder covering Raw/RLE/
       Compressed blocks, 1- and 4-stream canonical Huffman literals (including
       treeless blocks and FSE/direct weight tables), FSE/tANS sequence tables
       (predefined, RLE, FSE-compressed, repeat modes), repeat offsets
       (`rep1`/`rep2`/`rep3` incl. `ll = 0` rules), internal 64-bit `XXH64`
       content checksums, and pre-allocation `maxWindowBytes` + `maxOutput`
       bomb guards.
  2. **Inside `lib/encoding` (Tier B `Ordinary`, `requires unicode end`):**
     add `Cp437` (official Unicode Consortium `CP437.TXT` 128-entry high-byte
     mapping + IANA aliases `"ibm437"`, `"cp437"`, `"437"`), matching the
     `MacRoman` addition in [lib-refactor1.md](lib-refactor1.md) D5, plus the
     3-line arm in `lib/xdm/xdm_serialize.sml`.
  3. **Dedicated `lib/zip` (`RuneOnly`, `Area: Compression`,
     `requires binary collections unicode encoding digest random calendar compress pretty end`):**
     seven sealed, demand-loaded modules covering reading, validation,
     constant-memory streaming, creation, surgical lossless updating, optional
     encryption, and safe filesystem archiving/extraction:
     - `ZipSource`: cross-platform 64-bit random-access byte sources
       (`Word8Vector.vector`, `BinPrimIO` files across Linux/macOS/Windows,
       custom readers) and seekable/non-seekable sinks.
     - `ZipFormat`: PKWARE APPNOTE.TXT 6.3.10 wire codecs, ZIP64 (`0x0001`),
       NTFS (`0x000A`), Info-ZIP Extended Timestamps (`0x5455`), Unix UID/GID
       (`0x7875`), Unicode Path (`0x7075`) & Unicode Comment (`0x6375`) with
       CRC-32 verification, WinZip AES (`0x9901`), JAR (`0xCAFE`), lossless
       `ExtraUnknown`, `lib/calendar` timestamp bridges, POSIX/DOS permissions,
       and Zip-Slip path hygiene.
     - `ZipCrypto`: Traditional PKWARE ZipCrypto (read/write, including bit-3
       `dosTime` check-byte rule) and WinZip AE-1/AE-2 AES-128/192/256-CTR +
       PBKDF2-HMAC-SHA1 + HMAC-SHA1-80 (using `lib/digest`'s `HmacFn` over a
       private `Sha1` and `ConstantTime.equal` -- zero edits to `lib/digest`
       or compiler `.plan` files!).
     - `Zip`: safe-by-default random-access reader, inspector, ISO/IEC
       21320-1:2015 validator, security guard (`O(N log N)` overlapping-entry
       bomb detector defeating Fifield's `overlap.zip`/`zbsm`/`zblg`/`zbxl`,
       Local-vs-Central consistency check defeating ZipDiff, ratio/size/entry
       caps), all six standard compression methods built in (`Store` 0,
       `Deflate` 8, `Deflate64` 9, `Bzip2` 12, `Lzma` 14, `Zstd` 93) plus a
       pure pluggable `codec` table for custom methods, `Pretty.doc` listing,
       one-shot creation, and deterministic `reproducible` archive mode.
     - `ZipStream`: constant-memory pull-based streaming reader (handles both
       signatured and signatureless 32/64-bit Data Descriptors + trailing
       Central Directory audit across Store/Deflate/Deflate64/Bzip2/Lzma/Zstd)
       and streaming writer (Data Descriptors or seek-backpatch, auto-ZIP64,
       zero-recompression `copyRawEntry`).
     - `ZipEditor`: declarative transactional surgical updater (`add*`,
       `replace*`, `remove*`, `rename`, `setMetadata`, `setArchiveComment`,
       `setPrefix`, `plan`) that copies untouched, renamed, and re-timed
       entries **raw with zero decompression/recompression** (even for unknown
       compression methods), preserves SFX prefixes and unknown extra fields,
       commits crash-atomically via sibling temp file + `OS.FileSys.rename` (or
       purely in memory), and supports fast `O(delta + CD)` `appendToFile`.
     - `ZipFs`: Zip-Slip-proof and symlink-jail-proof directory extraction and
       deterministic sorted directory packing over `OS.FileSys`/`Posix.FileSys`.
  4. **Zero churn to compiler or host plans:** zero changes to `lib/unicode`,
     `lib/digest`, `lib/calendar`, `lib/compiler`, `rune.plan`, `runedoc.plan`,
     `runeffi.plan`, `rhc.plan`, `rprolog.plan`, `rscheme.plan`,
     [libhosts.sml](../../../tests/runner/libhosts.sml), or any existing
     consumer of `lib/compress` (`png`, `tiff`, `opentype`, `svg`, `pdf`).
- **Four-Layer Conformance, Multi-Engine Differential & Security Verification
  Bar (`M12`-`M14`):**
  1. **Embedded Offline Suites & QuickCheck Laws (`tests/lib/{compress,encoding,zip}/`):**
     unit + property suites covering `DeflateStream` 1-byte chunk invariance,
     Deflate64, `Bzip2` SA-IS BWT + periodic/boundary blocks, `Lzma` raw/alone/
     ZIP14 (bit-1 EOPM and known-size), `Zstd` RFC 8878 frames/skippable/FSE/
     Huffman/repeat-offsets/XXH64, `Cp437`, NIST FIPS 197 AES-128/192/256 KATs,
     RFC 6070 PBKDF2-HMAC-SHA1 KATs, WinZip AE-1/AE-2 vectors, ZIP64 edge
     cases, ISO/IEC 21320-1 profiles, surgical lossless update invariants, and
     QuickCheck round-trip/edit laws.
  2. **Well-Known Conformance Corpora & Live 8-Engine Differential Harness
     (`bin/rune-external zipconf`):**
     - **Go 1.22 `archive/zip/testdata`** (all 33 fixtures pre-installed locally
       at `$(go env GOROOT)/src/archive/zip/testdata`, covering 7-Zip, Info-ZIP,
       macOS, Windows 7/XP, WinRAR, WinZip timestamps & UTF-8, SFX prefix,
       trailing junk, signatureless Data Descriptors, and ZIP64);
     - **NIH `libzip` `regress/`**, **`yauzl` `test/{success,failure}/`**,
       **`zip-rs` `tests/data/`**, **`minizip-ng` `test/`**, **Facebook `zstd`
       decodecorpus/golden**, and **Snyk `zip-slip-vulnerability`** fixtures
       (auto-discovered via CLI/env or skipped cleanly in `--no-oracle` mode);
     - **Live bidirectional differential interoperability** against eight
       pre-installed host engines: **Info-ZIP `zip` 3.0 / `unzip` 6.00 /
       `zipinfo`**, **Python 3.12 `zipfile` (`STORED`/`DEFLATED`/`BZIP2`/`LZMA`)**,
       **Go 1.22 `archive/zip`**, **OpenJDK 21 `java.util.zip` / `jar`**,
       **Perl `Archive::Zip` 1.68**, **C `bzip2` 1.0.8 / `libbz2`**,
       **`xz` 5.4.5 / `liblzma`**, and **`zstd` 1.5.5 / `libzstd`**.
  3. **16 MiB Fixed-Heap Bomb & ZipDiff Proof (`zip/@bomb-bound`) +
     `-O2 --count` Benchmarks (`tests/lib/zip/bench.sml`):**
     rejects 14 adversarial attack classes inside a hard 16 MiB VM heap
     (David Fifield's overlapping non-recursive 32-bit & ZIP64 zip bombs,
     DEFLATE / BZip2 / LZMA / Zstd decompression & oversized-dictionary/window
     bombs, 100k-entry metadata floods, fake EOCD signature comment spoofing,
     ZipDiff local/central mismatches, Zip-Slip traversal & backslash/drive
     spoofs, symlink-jail escapes, malformed ZIP64/extra-field truncation, and
     oversized comment/extra floods).
  4. **Standalone `RuneOnly` Examples, `runedoc` & Downstream Regression:**
     three standalone examples under `examples/zip/`, full `make docs && make
     check-docs`, and zero regressions across `lib/compress`, `lib/encoding`,
     `lib/xdm`, `lib/png`, `lib/tiff`, `lib/opentype`, `lib/svg`, and `lib/pdf`.

Written on 2026-12-12 against `9efdc7cf11`.

What it rests on:

- **Codebase audit:** `lib/compress/*` (all 22 files), `lib/binary/*`,
  `lib/collections/*`, `lib/encoding/{encoding_sig,encoding}.sml`,
  `lib/digest/{library.build,digest_sig,hmac_sig}.sml`,
  `lib/calendar/date_time_sig.sml`,
  `lib/basis/{binio,runefile,position,sig_os_file_sys,sig_posix_io,sig_posix_file_sys}.sml`,
  `lib/xdm/xdm_serialize.sml`, all 6 `.plan` files, `Makefile`, `AGENTS.md`,
  `docs/lib/README.md`, `docs/plans/lib/{lib-refactor1,idna}.md`, and
  `tests/runner/{libhosts,tools,exampleprojects,external-main,archivecheck}.sml`.
- **Specifications:** PKWARE APPNOTE.TXT 6.3.10 (including section 5.8 LZMA
  Method 14 and Method 93 Zstandard), ISO/IEC 21320-1:2015 (Document Container
  File -- Part 1: Core), RFC 1951 (DEFLATE), RFC 8878 (Zstandard), 7-Zip LZMA
  SDK specification, Info-ZIP APPNOTE extensions (`0x5455`, `0x7075`, `0x6375`,
  `0x7875`), WinZip AE-1/AE-2 Encryption Specification (`0x9901`), NIST FIPS
  197 (AES), RFC 2898 / RFC 8018 (PBKDF2), David Fifield's "A Better Zip Bomb"
  (WOOT '19), Snyk Zip Slip (2018), and ZipDiff (USENIX Security '25).
- **Pre-installed host oracle & corpus verification:** Confirmed live
  availability on this machine of Info-ZIP `zip` 3.0 & `unzip` 6.00 &
  `zipinfo`, Python 3.12.3 `zipfile`/`zlib`/`bz2`/`lzma`, Go 1.22.2
  `archive/zip` (plus all 33 fixtures in
  `/usr/lib/go-1.22/src/archive/zip/testdata`), OpenJDK 21
  `java.util.zip`/`jar`, Perl `Archive::Zip` 1.68, `bzip2` 1.0.8 /
  `libbz2.so.1.0`, `xz` 5.4.5 / `liblzma.so.5`, `zstd` 1.5.5 / `libzstd.so.1`,
  `libz.so.1`, `libdeflate0`, and `libminizip.so.1`.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`zip.md`: `lib/compress` vs `lib/zip` placement analysis, `D1`-`D13`, explicit non-goals, complete SML '97 signatures incl. `DeflateStream`, `Bzip2`, `Lzma`, `Zstd`, verification plan) | `9efdc7cf11` | done 2026-12-12 |
| M1 | `lib/compress` streaming & checksum core: `Crc32` (`computeSlice`, `updateArraySlice`, `combine`), `DeflateStream :> DEFLATE_STREAM` (chunked RFC 1951 `inflater`/`deflater`, 1-byte chunk invariance, exact `consumed` byte count, opt-in `deflate64` Method 9 decode) | M0 | done 2026-12-12 |
| M2 | `lib/compress` `Bzip2 :> BZIP2`: standalone `.bz2` single/multi-stream & ZIP Method 12 codec (`O(N)` SA-IS BWT, MTF, RLE1/RLE2, multi-table Huffman, MSB-first block/stream CRC-32, bounded streaming & whole-buffer decode) | M0 | done 2026-12-12 |
| M3 | `lib/compress` `Lzma :> LZMA`: raw LZMA1, standalone `.lzma` (`LZMA_Alone`), and ZIP Method 14 encoder & bounded streaming/whole-buffer decoder (4-byte ZIP header + 5-byte props, both bit-1 EOPM and known-size termination, `maxDictSize` & `maxOutput` bomb guards) | M0 | done 2026-12-12 |
| M4 | `lib/compress` `Zstd :> ZSTD`: full RFC 8878 `.zst` (single/multi-frame + skippable frames) & ZIP Method 93 encoder & bounded streaming/whole-buffer decoder (FSE/tANS, 1/4-stream Huffman & treeless literals, repeat offsets, internal 64-bit `XXH64`, `maxWindowBytes` & `maxOutput` bomb guards) | M0 | done 2026-12-12 |
| M5 | `lib/encoding` `Cp437` addition (`IBM437` official 128-entry high-byte table, IANA aliases, `lib/xdm/xdm_serialize.sml` 3-line arm, `tests/lib/encoding` coverage) | M0 | done 2026-12-12 |
| M6 | `lib/zip` I/O & wire format: `ZipSource :> ZIP_SOURCE` (cross-platform `BinPrimIO` 64-bit random-access file, memory, custom reader, seekable/non-seekable sinks) & `ZipFormat :> ZIP_FORMAT` (APPNOTE 6.3.10 headers, 8 structured extra fields + `ExtraUnknown`, `lib/calendar` timestamps, POSIX/DOS attributes, Zip-Slip path hygiene) | M1, M5 | done 2026-12-12 |
| M7 | `lib/zip` encryption: `ZipCrypto :> ZIP_CRYPTO` (Traditional PKWARE ZipCrypto incl. bit-3 check byte + WinZip AE-1/AE-2 AES-128/192/256-CTR + internal `Sha1` over `lib/digest`'s `HmacFn` + PBKDF2-HMAC-SHA1 + `ConstantTime.equal` HMAC-SHA1-80 + deterministic salt/IV option) | M6 | done 2026-12-12 |
| M8 | `lib/zip` core reader, validator & one-shot builder (`Zip :> ZIP`): fake-EOCD-proof backward scan, SFX `baseOffset`, ZIP64, `O(N log N)` overlap detection, Local/Central consistency check, `defaultLimits`/`strictLimits`/`iso21320Limits`/`lenientLimits`, all 6 built-in methods (`Store`, `Deflate`, `Deflate64`, `Bzip2`, `Lzma`, `Zstd`) + pluggable `codec` table, `validate`/`verifyAll`, `Pretty.doc` listing, `createBytes`/`createFile` & deterministic `reproducible` mode | M1, M2, M3, M4, M6, M7 | done 2026-12-12 |
| M9 | `lib/zip` constant-memory streaming (`ZipStream :> ZIP_STREAM`): streaming writer (`beginEntry`/`writeChunk`/`endEntry`, Data Descriptor vs seek-backpatch, auto-ZIP64, zero-recompression `copyRawEntry`) & pull reader (`nextEntry`/`readChunk`/`skipEntry`/`finishReader`, signatured & signatureless 32/64-bit Data Descriptors across all built-in methods, trailing CD verification) | M8 | done 2026-12-12 |
| M10 | `lib/zip` surgical lossless updater (`ZipEditor :> ZIP_EDITOR`): declarative transactional edits (`add*`, `replace*`, `remove*`, `rename`, `setMetadata`, `setArchiveComment`, `setPrefix`, `plan`), zero-recompression raw copy for untouched & renamed/re-timed entries, crash-atomic sibling-temp + `OS.FileSys.rename` commit (`commitAtomic`), pure `commitToBytes`, and fast `O(delta + CD)` `appendToFile` | M9 | done 2026-12-12 |
| M11 | `lib/zip` safe filesystem bridge (`ZipFs :> ZIP_FS`): Zip-Slip & symlink-jail-proof `extractToDir`/`extractEntry` (canonical prefix containment, no-follow traversal, overwrite policies, setuid-stripped permissions, mtime restoration, bomb quotas) & deterministic sorted `packDir`/`packPaths` | M9 | done 2026-12-12 |
| M12 | Embedded offline unit & QuickCheck suites (`tests/lib/compress/{deflate_stream,bzip2,lzma,zstd}.sml`, `tests/lib/encoding/{suite,props}.sml`, `tests/lib/zip/{format,crypto,core,stream_editor_fs,props}.sml`) | M2, M3, M4, M5, M7, M10, M11 | done 2026-12-12 |
| M13 | External conformance & 8-engine differential harness (`bin/rune-external zipconf`: Go `archive/zip/testdata`, live Info-ZIP + Python + Go + OpenJDK + Perl + `bzip2` + `liblzma` + `zstd`, `--no-oracle` mode), 16 MiB fixed-heap `zip/@bomb-bound` (14 classes), and `-O2 --count` benchmarks (`tests/lib/zip/bench.sml`) | M12 | done 2026-12-12 |
| M14 | Wiring, 3 `RuneOnly` examples (`examples/zip/*`), `Makefile`, `AGENTS.md`, `tests/runner/{tools,exampleprojects,external-main}.sml`, `make docs && make check-docs`, and full regression verification across `compress`, `encoding`, `zip`, `xdm`, `png`, `tiff`, `opentype`, `svg`, `pdf` | M13 | done 2026-12-12 |

Parallelism in the DAG (`M1`..`M5` are completely independent!):

```mermaid
flowchart TD
  M0["M0: Roadmap & signatures"]
  M1["M1: lib/compress Crc32 + DeflateStream (+Deflate64)"]
  M2["M2: lib/compress Bzip2 (SA-IS BWT, .bz2 & Method 12)"]
  M3["M3: lib/compress Lzma (raw, .lzma & Method 14)"]
  M4["M4: lib/compress Zstd (RFC 8878 .zst & Method 93)"]
  M5["M5: lib/encoding Cp437 (+XdmSerialize arm)"]
  M6["M6: lib/zip ZipSource + ZipFormat"]
  M7["M7: lib/zip ZipCrypto (ZipCrypto + WinZip AE-1/AE-2)"]
  M8["M8: lib/zip Zip (reader, validator, 6 methods, create)"]
  M9["M9: lib/zip ZipStream (streaming read/write + copyRaw)"]
  M10["M10: lib/zip ZipEditor (surgical lossless update + append)"]
  M11["M11: lib/zip ZipFs (safe extract & deterministic pack)"]
  M12["M12: Offline suites & QuickCheck laws"]
  M13["M13: zipconf (corpora + 8 engines), 16 MiB bomb proof & bench"]
  M14["M14: Wiring, 3 RuneOnly examples, runedoc & regressions"]

  M0 --> M1
  M0 --> M2
  M0 --> M3
  M0 --> M4
  M0 --> M5
  M1 --> M6
  M5 --> M6
  M6 --> M7
  M1 --> M8
  M2 --> M8
  M3 --> M8
  M4 --> M8
  M7 --> M8
  M8 --> M9
  M9 --> M10
  M9 --> M11
  M2 --> M12
  M3 --> M12
  M4 --> M12
  M5 --> M12
  M7 --> M12
  M10 --> M12
  M11 --> M12
  M12 --> M13
  M13 --> M14
```

---

## Placement Analysis & Architectural Decisions (`D1`-`D13`)

### D1: What Goes Under `lib/compress` vs `lib/zip` (and `lib/encoding` / `lib/digest`)

Four repository boundaries were evaluated against Rune's dependency DAG,
portability tiers ([lib-refactor1.md](lib-refactor1.md) D2), and compiler build
plans:

| Component | Home | Verdict & Rationale |
|---|---|---|
| Streaming RFC 1951 DEFLATE (`DeflateStream`), Deflate64 decode (Method 9), `Bzip2` (Method 12 & `.bz2`), `Lzma` (Method 14, `.lzma`, raw LZMA1), `Zstd` (RFC 8878 Method 93 & `.zst`, internal `XXH64`), and `Crc32` extensions (`computeSlice`, `updateArraySlice`, `combine`) | **`lib/compress`** | Pure byte-stream compression and checksum transforms over `Word8Vector`/`Word8VectorSlice`. Requires **zero new dependencies** (`requires binary collections end` stays unchanged), keeps `lib/compress` in Tier B (`Ordinary`, 0 `.plan` files), preserves 100% compatibility with `png`, `tiff`, `opentype`, `svg`, and `pdf`, and is directly reusable by future `lib/tar`, `lib/http` (`Content-Encoding: zstd/deflate/gzip`), Parquet/Arrow, and standalone `.bz2`/`.lzma`/`.zst` tools. Under `annotate "demand"`, image/font/PDF callers never load `Bzip2`, `Lzma`, or `Zstd`. |
| ZIP archive format (headers, ZIP64, extra fields, timestamps, paths, streaming archive reader/writer, surgical updater, encryption, safe filesystem extract/pack) | **`lib/zip`** (dedicated library) | A ZIP file is a random-access container / virtual filesystem format, not a byte-stream codec. Putting ZIP inside `lib/compress` would force `lib/compress` (and transitively `png`, `tiff`, `opentype`, `svg`, `pdf`) to depend on `unicode`, `encoding`, `digest`, `random`, `pretty`, and `RuneOnly` `lib/calendar` -- violating Tier-B/Tier-C isolation and bloating image/font/PDF libraries. Mirrors Rune's exact layering where `lib/png`, `lib/tiff`, and `lib/pdf` sit *above* `lib/compress`. |
| IBM PC OEM Code Page 437 (`Cp437`) | **`lib/encoding`** | `lib/encoding` already owns all single-byte legacy charsets (`Iso8859_1`, `Iso8859_15`, `Windows1252`, `MacRoman`) with zero `.plan` files and zero new dependencies (`requires unicode end`). Adding `Cp437` is ~30 LOC plus one 3-line arm in `lib/xdm/xdm_serialize.sml` and makes OEM DOS text reusable across Rune. |
| SHA-1 & PBKDF2-HMAC-SHA1 & AES-CTR for WinZip AE-1/AE-2; 64-bit `XXH64` for RFC 8878 Zstd | **Internal inside `lib/zip/zip_crypto.sml` (reusing `lib/digest`'s `HmacFn` + `ConstantTime`) and internal `lib/compress/zstd_xxh64.sml`** | `lib/digest` is **Tier A compiler-shared** (in `rune.plan`, `runeffi.plan`, `rprolog.plan`, `rscheme.plan`, and `libhosts.sml`). Touching `lib/digest` would churn 4 `.plan` files and all 6 native host builds. Because `lib/digest` already exports `functor HmacFn (D : DIGEST)` and `ConstantTime.equal`, `lib/zip` applies `HmacFn` to a private internal `Sha1 : DIGEST`, and `lib/compress` keeps a ~75-LOC pure `Word64` `XXH64` helper for RFC 8878 -- zero duplication of HMAC/constant-time compare, zero `.plan` churn, and trivial to delegate to future `lib/crypto` / `lib/digest` upgrades. |

```mermaid
flowchart LR
  subgraph TierA["Tier A: 6-Host Portable (0 deps, untouched)"]
    bin["lib/binary"]
    col["lib/collections"]
    uni["lib/unicode"]
    dig["lib/digest (HmacFn, ConstantTime)"]
    rnd["lib/random"]
    prt["lib/pretty"]
  end

  subgraph TierB["Tier B: Ordinary (minimal additive extensions)"]
    enc["lib/encoding (+Cp437)"]
    cmp["lib/compress (+Crc32.combine, +DeflateStream/Deflate64, +Bzip2, +Lzma, +Zstd)"]
    media["png, tiff, opentype, svg, pdf (unchanged)"]
  end

  subgraph TierC["Tier C: RuneOnly"]
    cal["lib/calendar (unchanged)"]
    zip["lib/zip (7 sealed modules, Area: Compression)"]
    fut["future: OOXML, ODF, EPUB, JAR/APK, Wheel, Rune packages"]
  end

  bin --> cmp
  col --> cmp
  uni --> enc
  cmp --> media
  bin --> zip
  col --> zip
  uni --> zip
  enc --> zip
  dig --> zip
  rnd --> zip
  cal --> zip
  cmp --> zip
  prt --> zip
  zip -.-> fut
```

**`Area:` classification:** `lib/zip/README.md` uses `<!-- Area: Compression -->`
and is listed directly after `--library-page compress` in `Makefile`
`DOCS_OVERVIEW`, so `docs/lib/README.md` groups `compress` and `zip` cleanly
under `## Compression`.

### D2: `RuneOnly` Policy for `lib/zip` vs Tier-B `Ordinary` Preservation for `lib/compress` & `lib/encoding`

- **`lib/zip` is explicitly `RuneOnly`** (added to the `RuneOnly` policy list in
  [AGENTS.md](../../../AGENTS.md), matching `yaml`, `toml`, `markdown`, `asn1`,
  `ini`, `sgml`, and `idna`): Rune alone builds and tests `lib/zip` and
  `examples/zip/*` (`gate = RuneOnly` in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)), while
  `make test-lib-hosts`, compiler host builds, and `make check-cross` leave
  them out. [libhosts.sml](../../../tests/runner/libhosts.sml) stays untouched.
- **`lib/compress` and `lib/encoding` remain Tier B (`Ordinary`)** with zero
  new library dependencies, so all existing `Ordinary` downstream examples
  (`examples/image/*`, `examples/tiff/*`, `examples/opentype/*`,
  `examples/svg/*`, `examples/pdf/*`, `examples/xml/*`, `examples/xproc/*`)
  continue to compile across all seven Rune compiler builds in
  `make check-cross`.
- **32-bit and big-endian Rune VM portability (`make test-portability`):**
  every module in `lib/compress`, `lib/encoding`, and `lib/zip` stays pure
  7-bit ASCII Standard ML '97, zero `_prim`, deterministic, uses `IntInf.int`
  for all ZIP64 sizes/offsets/totals (never overflowing 31-bit `int`), uses
  `Word32.word` / `Word64.word` / `Word8.word` for all bitwise CRC/XXH64/
  range-coder/FSE/cipher arithmetic (never `Word` literals `>= 0wx80000000`),
  and uses `Binary.*LE` / `ByteBuf.*LE` for 100% endian-independent wire
  serialization.

### D3: Four New Compression Codecs Inside `lib/compress` (`DeflateStream`, `Bzip2`, `Lzma`, `Zstd`)

Updated `lib/compress/library.build` keeps `requires binary collections end`
and adds four demand-loaded codecs (plus internal `zstd_xxh64.sml` and
`zstd_fse.sml` helpers):

1. **`DeflateStream` (+ Deflate64 Method 9) beside strict RFC 1951 `Deflate`:**
   - Existing `tests/lib/compress/security.sml` asserts that
     `Deflate.decompress` rejects distance symbols 30 and 31 (valid in
     Deflate64, invalid in RFC 1951). Therefore `Deflate` stays 100% unchanged
     and strict RFC 1951.
   - `DeflateStream` shares `DeflateHuff` (zero Huffman duplication):
     - **Inflater:** explicit resumable finite-state machine over a 32 KiB
       (or 64 KiB when `deflate64 = true`) circular ring buffer, enforcing
       `maxOutput : IntInf.int option` on every literal, stored copy, and
       match copy. Guarantees **1-byte chunk invariance** and returns the
       **exact byte-aligned `consumed` count** on `finished = true` so
       `ZipStream` lands on byte 0 of a Data Descriptor without seeking.
     - **Deflater:** maintains a 32 KiB sliding history + hash chain across
       arbitrary input chunks, emitting completed RFC 1951 non-final blocks
       (smallest of stored/fixed/dynamic per block) and sealing with
       `bfinal = 1` on `finishDeflate`.
2. **`Bzip2` (`.bz2` & ZIP Method 12) with Worst-Case `O(N)` SA-IS BWT:**
   - Naive quicksort BWT degrades to `O(N^2)` on repetitive 900 KiB blocks.
     `Bzip2` uses **SA-IS (Induced Sorting Suffix Array)** on the doubled
     block `T ^ T` (extracting rotated indices `< N`), guaranteeing strictly
     `O(N)` worst-case runtime and bounded stack depth for block sizes `1..9`
     (`100 KB .. 900 KB`).
   - Decoder enforces `maxOutput : IntInf.int option` **inside** the RLE1
     expansion loop so a 46 KB bzip2 bomb expanding to gigabytes raises
     `Deflate.CompressError {code = "OUTPUT-LIMIT", ...}` in microseconds
     inside a 16 MiB heap.
   - Supports concatenated multi-stream `.bz2` files and legacy `randomized = 1`
     blocks on decode, and emits deterministic standard `.bz2` streams on
     encode.
3. **`Lzma` (Raw LZMA1, `.lzma` LZMA_Alone, & ZIP Method 14):**
   - One shared pure-SML LZMA1 range-coding engine (`range` / `code` over
     32-bit `Word32.word`, 11-bit probability models, 12-state finite machine,
     `rep0..rep3`, literal/matched-literal/length/posSlot/reverse-tree/align
     coders, exact 64-bit carry propagation on encode).
   - **Three wire framings:**
     - **Raw LZMA1** (`compressRaw` / `decompressRawSlice` / streaming): takes
       `{lc, lp, pb, dictSize, uncompressedSize, endMarker}` directly.
     - **Standalone `.lzma` (`LZMA_Alone`):** 13-byte header (`1-byte props`,
       `4-byte LE dictSize`, `8-byte LE uncompressedSize` or
       `0xFFFFFFFFFFFFFFFF` for EOPM) interoperable with `xz --format=lzma`
       and Python `lzma.FORMAT_ALONE`.
     - **ZIP Method 14 (PKWARE APPNOTE section 5.8):** 4-byte ZIP LZMA header
       (`[major, minor, propSizeLo, propSizeHi]` with `propSize = 5`) + 5-byte
       LZMA properties + raw LZMA1 stream. Supports BOTH General Purpose Bit
       Flag **bit 1 = 1** (EOPM `0xFFFFFFFF`-terminated, streaming-safe and
       used by Python `zipfile.ZIP_LZMA` and 7-Zip) AND **bit 1 = 0** (no EOPM,
       terminates cleanly at exact `uncompressedSize`).
   - **Bomb defenses:** validates `0 <= lc <= 8`, `0 <= lp <= 4`,
     `0 <= pb <= 4`, `lc + lp <= 4` (configurable), rejects lead range-coder
     byte `<> 0x00`, enforces `maxDictSize` (default `64 MiB`) **before**
     allocating the dictionary ring buffer (`"LZMA-DICT-LIMIT"`), and enforces
     `maxOutput` on every literal and match copy (`"OUTPUT-LIMIT"`).
4. **`Zstd` (RFC 8878 `.zst` & ZIP Method 93):**
   - Full pure-SML RFC 8878 implementation with zero external C dependencies:
     - **Frame layer:** Magic `0xFD2FB528`, skippable frames
       `0x184D2A50..0x184D2A5F`, `Frame_Header_Descriptor` (all 4
       `Frame_Content_Size` widths including the `+ 256` bias for 2-byte FCS,
       `Single_Segment_Flag`, strict `Reserved_Bit = 0` check,
       `Content_Checksum_Flag`, `Dictionary_ID_Flag`), `Window_Descriptor`
       (`10 + exponent` + mantissa), and 4-byte LE `XXH64(seed=0) & 0xFFFFFFFF`
       trailer verified via internal `Word64` `XXH64`.
     - **Block layer:** `Raw_Block` (0), `RLE_Block` (1), `Compressed_Block`
       (2), strict rejection of reserved `Block_Type = 3`. Enforces block size
       `<= min(windowSize, 131072)`.
     - **Literals section:** `Raw_Literals_Block`, `RLE_Literals_Block`,
       `Compressed_Literals_Block` (1-stream and 4-stream canonical Huffman
       with both FSE-compressed and direct 4-bit weight headers), and
       `Treeless_Literals_Block` (reusing the frame's prior Huffman table).
     - **Sequences section:** 1/2/3-byte `Number_of_Sequences`,
       `Symbol_Compression_Modes` (`Predefined_Mode` RFC 8878 Appendix A
       distributions, `RLE_Mode`, `FSE_Compressed_Mode` with `-1` less-than-1
       probabilities and zero-run encoding, `Repeat_Mode`), backward bitstream
       decoding with interleaved `(LL, OF, ML)` FSE state transitions, exact
       repeat-offset updates (`rep1=1, rep2=4, rep3=8`, including the RFC 8878
       section 3.1.1.5 `ll = 0` special case and `offset = 0` rejection).
     - **Encoder:** Emits 100% RFC 8878-compliant frames (with XXH64 checksum
       enabled by default, optional `contentSize`, chunked <= 128 KiB blocks),
       selecting the smallest of `Raw_Block`, `RLE_Block`, and
       `Compressed_Block` (hash-chain LZ77 with repeat-offset matching,
       canonical Huffman 4-stream literals when smaller than raw/RLE, and
       predefined/RLE/FSE-compressed sequence tables).
     - **Single-frame vs multi-frame:** `decompressSlice` and
       `newInflater {multiFrame = false}` stop cleanly after one Zstd frame
       (returning exact `consumed` for ZIP Method 93 Data Descriptors);
       `decompress` and `newInflater {multiFrame = true}` decode concatenated
       frames and skip skippable frames for standalone `.zst` files.
     - **Bomb defenses:** enforces `maxWindowBytes` (default `128 MiB`, per
       RFC 8878 section 3.1.1.1.2) **before** allocating the window ring buffer
       (`"ZSTD-WINDOW-LIMIT"`), rejects invalid dictionary references
       (`"ZSTD-DICT"`), and enforces `maxOutput` on every block/RLE/match
       expansion (`"OUTPUT-LIMIT"`).
     - **ZIP Method 93 note:** PKWARE APPNOTE 6.3.7 standardized **Method 93**
       as Zstandard (and `Zip` also recognizes deprecated WinZip Method 20 on
       read as an optional alias while always writing canonical Method 93!).

### D4: Seven Sealed Demand-Loaded Modules Inside `lib/zip`

```sml
(* Pure Standard ML ZIP archive library (docs/plans/lib/zip.md):
   PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1:2015, Store / Deflate /
   Deflate64 / BZip2 / LZMA / Zstd, Info-ZIP & NTFS extra fields, Traditional
   ZipCrypto & WinZip AE-1/AE-2 encryption, constant-memory streaming, surgical
   lossless updating, and Zip-Slip / overlap-bomb defenses over lib/compress,
   lib/encoding, and lib/calendar. *)
requires binary collections unicode encoding digest random calendar compress pretty end
exports (signature ZIP_SOURCE, structure ZipSource,
         signature ZIP_FORMAT, structure ZipFormat,
         signature ZIP_CRYPTO, structure ZipCrypto,
         signature ZIP, structure Zip,
         signature ZIP_STREAM, structure ZipStream,
         signature ZIP_EDITOR, structure ZipEditor,
         signature ZIP_FS, structure ZipFs)
annotate "demand" in
  zip_source_sig.sml
  zip_source.sml
  zip_format_sig.sml
  zip_format.sml
  zip_crypto_sig.sml
  zip_crypto.sml
  zip_sig.sml
  zip.sml
  zip_stream_sig.sml
  zip_stream.sml
  zip_editor_sig.sml
  zip_editor.sml
  zip_fs_sig.sml
  zip_fs.sml
end
```

Under `annotate "demand"`, an application that only reads unencrypted in-memory
archives never loads `ZipEditor`, `ZipFs`, or AES S-box tables; a pipeline that
only streams ZIPs to disk never loads `ZipEditor`.

### D5: Cross-Platform 64-Bit Random-Access I/O via `BinPrimIO` (`ZipSource`)

- `lib/zip` MUST NOT slurp an entire multi-hundred-megabyte `.zip` file into a
  `Word8Vector.vector` just to list entries or extract one member.
- `ZipSource.fromFile` opens files via standard Basis `BinIO.openIn` and
  extracts the underlying `BinPrimIO.RD` via `BinIO.StreamIO.getReader` (which
  Rune's `RuneFile` backs with `setPos`/`getPos`/`endPos`/`readVec` on **both
  POSIX and Windows**!), reading only the tail (`<= 65,557` bytes for EOCD +
  ZIP64 Locator), the Central Directory, and the requested entry ranges.
- `ZipSource.fromBytes` wraps any `Word8Vector.vector` with zero copies via
  slices; `ZipSource.fromReader` supports arbitrary virtual backends (nested
  stored ZIP entries, HTTP Range streams, fault-injecting tests).
- Writing uses `ZipSource.sink` (`toBytes`, `toFile`, `toOutstream`,
  `toWriter`) with explicit
  `seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option`
  so `ZipStream` automatically knows whether it can backpatch Local File
  Headers or must emit Data Descriptors (General Purpose Bit Flag bit 3).

### D6: Complete PKWARE APPNOTE.TXT 6.3.10 + ZIP64 + Extra Fields + Timestamps

1. **ZIP64 (`0x0001`, EOCD64 `0x06064b50`, Locator64 `0x07064b50`):**
   - Strictly implements the PKWARE section 4.5.3 conditional field order
     `(uncompressedSize, compressedSize, localHeaderOffset, diskStart)` keyed
     to `0xFFFFFFFF` / `0xFFFF` sentinels, including the Local Header rule
     (both sizes emitted whenever either overflows) AND lenient handling of
     real-world over-specified `0x0001` blocks (such as Go's `zip64-2.zip`).
   - Automatic ZIP64 promotion on write whenever entry count `>= 65535`, any
     entry compressed/uncompressed size `>= 0xFFFFFFFF`, any local header
     offset `>= 0xFFFFFFFF`, CD size/offset `>= 0xFFFFFFFF`, or
     `forceZip64 = true`.
2. **EOCD Backward Scan & Prepended SFX Stubs (`baseOffset`):**
   - Scans backward from `fileSize - 22` up to `65557` bytes (or further when
     `allowTrailingBytes = true`), validating
     `eocdOffset + 22 + commentLen = fileSize` and cross-checking that the
     implied Central Directory starts with `PK\001\002` (or `entryCount = 0`)
     and any ZIP64 EOCD Locator at `eocdOffset - 20` is consistent -- defeating
     fake `PK\005\006` bytes embedded inside archive comments.
   - Computes `baseOffset = actualCdOffset - declaredCdOffset` (`>= 0`) to
     support SFX / prepended-stub archives (Go `test-prefix.zip`), exposing
     `prefixLength` / `prefixBytes` and rejecting `baseOffset > 0` when
     `allowPrefixBytes = false` (`strictLimits` / `iso21320Limits`).
3. **Structured Extra Fields & Lossless Unknown Preservation:**
   - Parses and encodes: `0x0001` (ZIP64), `0x000A` (NTFS 100-ns FILETIME
     since `1601-01-01T00:00:00Z`), `0x5455` (Info-ZIP `UT` Extended Timestamp,
     respecting the Local vs Central Directory layout difference where CD
     carries only `mtime` even if `atime`/`ctime` flag bits are set!), `0x7875`
     (Info-ZIP `ux` variable-length UID/GID), `0x7075` (Info-ZIP `up` Unicode
     Path, applied ONLY when `Crc32.compute rawNameBytes = nameCrc32` and
     `Utf8.isValid unicodeName`), `0x6375` (Info-ZIP `uc` Unicode Comment with
     CRC-32 verification), `0x9901` (WinZip AES AE-1/AE-2), `0xCAFE` (JAR
     executable marker), and `ExtraUnknown of {id : int, data : Word8Vector.vector}`
     so vendor/custom extra fields round-trip losslessly.
4. **Timestamps via `lib/calendar`:**
   - Every entry exposes BOTH `dosTime : DateTime.plain` (exact 2-second MS-DOS
     wall-clock timestamp `1980..2107`) AND `utcTime : DateTime.instant option`
     (resolved in precedence order: NTFS `0x000A` -> Extended Timestamp
     `0x5455` -> `NONE` if only unzoned DOS time is present, with helper
     `effectiveUtcTime : entry -> DateTime.instant` falling back to
     `DateTime.instantFromUtcPlain dosTime`).
   - On write, setting `mtime : DateTime.instant` populates BOTH the MS-DOS
     header fields (clamped to `1980..2107`) AND `0x5455` UTC Extended
     Timestamp (plus optional `0x000A` NTFS for sub-second precision), unless
     `reproducible = true` or `emitExtendedTimestamp = false`.
5. **Filenames & Encodings:**
   - Bit 11 (`utf8`) set -> decode strictly via `Utf8` (or `Replace` in
     lenient mode).
   - Bit 11 clear -> check CRC-verified `0x7075` Unicode Path; otherwise decode
     with `legacyEncoding` (default `Encoding.Cp437` per APPNOTE section 6.3.2,
     overridable to `Windows1252`, `Iso8859_1`, `MacRoman`, or `Utf8`).
   - Always preserves `rawName : Word8Vector.vector` alongside decoded
     `name : string` for forensic inspection and lossless updates.

### D7: Security-First Defaults Against All Modern ZIP & Codec Attack Classes

`lib/zip` and `lib/compress` treat untrusted inputs as hostile by default:

| Attack Class | Reference / CVE | Defense in `lib/compress` & `lib/zip` |
|---|---|---|
| Overlapping non-recursive zip bombs (`overlap.zip`, `zbsm.zip`, `zblg.zip`, `zbxl.zip`, 46 MB -> 4.5 PB) | David Fifield (WOOT '19) | `allowOverlappingEntries = false` (default): `O(N log N)` interval-sweep check over all `[localHeaderOffset, dataEnd)` extents in the Central Directory (including Local Header + compressed payload + Data Descriptor) **before** decompressing a single byte. |
| High-ratio / recursive decompression bombs (`42.zip`, zero-run DEFLATE, BZip2, LZMA, & Zstd RLE/sequence bombs) | Classic & modern codec bombs | Per-entry (`maxEntryUncompressed = 256 MiB`), archive-total (`maxTotalUncompressed = 1 GiB`), entry-count (`maxEntries = 65536`), and compression-ratio (`maxCompressionRatio = 1000` above `1 MiB`) caps enforced inside `DeflateStream`, `Bzip2`, `Lzma`, `Zstd`, `Zip`, `ZipStream`, and `ZipFs`. |
| Crafted LZMA 4 GiB dictionary & Zstd 2 GiB window header OOM bombs | Codec allocation DoS (RFC 8878 section 3.1.1.1.2) | `Lzma` enforces `maxDictSize` (default `64 MiB`) and `Zstd` enforces `maxWindowBytes` (default `128 MiB`) **before** allocating any dictionary or sliding-window array (`"LZMA-DICT-LIMIT"` / `"ZSTD-WINDOW-LIMIT"`). |
| ZipDiff / Janus / Android Master Key parser-differential attacks | You et al. (USENIX Security '25), CVE-2013-4787, CVE-2017-13156 | `checkLocalCentralConsistency = true` (default) verifies Local File Header vs Central Directory `name`, `method`, `flags`, `crc32`, `compressedSize`, `uncompressedSize` (accounting for bit-3 Data Descriptors and AE-2 zeroed CRC); `strictLimits` and `iso21320Limits` additionally forbid duplicate names, prefix stubs, and trailing bytes. |
| Zip-Slip path traversal (`../../etc/cron.d/pwn`, `a\..\b`, `C:\evil`, `/abs`) | Snyk Zip Slip (2018) | `ZipFormat.validateSafePath` rejects absolute paths, drive letters, `..` traversal (after `\` -> `/` normalization), NUL bytes, and control anomalies; `ZipFs.extractToDir` additionally verifies canonical destination containment before any write. |
| Two-entry symlink-jail escape (`link -> /etc`, then `link/passwd`) | Tar/Zip symlink attacks | `ZipFs` defaults to `symlinks = SymlinkReject`; even under `SymlinkExtractSafe`, targets are verified to stay within root and every output path component is checked with `OS.FileSys.isLink` so extraction NEVER traverses through an existing symlink. |
| Fake `PK\005\006` signature in archive comment / EOCD scan DoS | APPNOTE ambiguity | Backward scan bounded to `65557` bytes by default and cross-validates `eocdOffset + 22 + commentLen = fileSize`, Central Directory signature, and ZIP64 Locator consistency. |
| Timing side channels on WinZip AES authentication | WinZip AE-1/AE-2 | Password verifier (2 bytes) and HMAC-SHA1-80 tag (10 bytes) compared via `ConstantTime.equal` (`lib/digest`); whole-buffer `readEntry` verifies HMAC-SHA1-80 **before** returning decrypted plaintext. |

Four built-in limit profiles cover every use case cleanly:
- `Zip.defaultLimits`: safe general-purpose defaults (forbids overlaps &
  local/central mismatches, allows SFX prefix, caps entries/sizes/ratio/dict/window).
- `Zip.strictLimits`: strict PKWARE (also forbids duplicates, prefix bytes,
  trailing bytes, invalid UTF-8).
- `Zip.iso21320Limits`: **ISO/IEC 21320-1:2015** Document Container File
  validator (Store/Deflate only, zero encryption, zero prefix/trailing bytes,
  zero duplicates, clean headers -- validates OOXML/ODF/EPUB containers).
- `Zip.lenientLimits`: forensic/legacy recovery (permits duplicates, trailing
  junk, `Replace` UTF-8 fallback; retains memory caps unless overridden).

### D8: Encryption Scope (`ZipCrypto` -- Traditional PKWARE + WinZip AE-1/AE-2)

- **Traditional PKWARE ZipCrypto (APPNOTE section 6.1):** full read and write
  support (documented as legacy weak obfuscation, provided for interoperability
  with Info-ZIP `zip -P` / Python `zipfile`), including the exact bit-3
  check-byte switch (`(crc32 >> 24)` when bit 3 is clear vs
  `(dosTime >> 8) & 0xFF` when bit 3 Data Descriptor is set).
- **WinZip AE-1 & AE-2 (`0x9901`, Method 99):** full read and write support for
  **AES-128** (8-byte salt), **AES-192** (12-byte salt), and **AES-256**
  (16-byte salt):
  - FIPS 197 AES-128/192/256 in **WinZip 1-based little-endian 128-bit CTR
    mode** (counter block `[1,0,...,0]`, `[2,0,...,0]`, ...).
  - Private internal `Sha1 : DIGEST` + `lib/digest`'s `HmacFn (Sha1)` +
    PBKDF2-HMAC-SHA1 (`1000` iterations) deriving `(encKey, macKey, pwdVerify)`.
  - 10-byte truncated **HMAC-SHA1-80** verified with `ConstantTime.equal`.
  - Respects AE-2 zeroed header CRC-32 (and AE-1 `< 20`-byte zeroed CRC-32
    rule), and composes cleanly with ANY inner compression method (`Store`,
    `Deflate`, `Bzip2`, `Lzma`, `Zstd`).
  - Accepts optional `Random.gen` seed for 100% deterministic reproducible
    encrypted tests.

### D9: Surgical Lossless Updating (`ZipEditor`)

- `ZipEditor` opens an existing archive (from bytes, file, or `ZipSource.source`),
  builds an indexed edit session, and supports declarative edits:
  `addBytes`, `addFile`, `addDirectory`, `addSymlink`, `replaceBytes`,
  `replaceFile`, `remove`, `removeByIndex`, `removeMatching`, `rename`,
  `setMetadata`, `setArchiveComment`, `setPrefix`, plus non-mutating
  `plan : editor -> edit_plan` inspection.
- **Zero-recompression raw copy:** Untouched entries, renamed entries, and
  entries whose timestamps/permissions/comments/extra fields change (without
  changing compression method, level, or encryption) have their compressed
  payload bytes **streamed raw directly from the source archive** without
  decompression or recompression -- preserving exact compressed bytes, CRC-32,
  unknown extra fields, unknown compression methods, and any SFX prefix bytes!
- **Two commit paths:**
  1. **`commitAtomic` (default for disk files) / `commitToFile` / `commitToBytes`:**
     writes the updated archive to a sibling temp file in the target's
     directory (`target ^ ".zip.tmp.<pid>"`), flushes/closes, and atomically
     replaces the target via `OS.FileSys.rename` (crash-safe, zero dead holes).
  2. **`appendToFile` (fast `O(delta + CD)` append for large disk archives):**
     when only appending new entries and/or updating the archive comment on an
     existing file, seeks directly to the old Central Directory offset, streams
     only the new entries + rebuilt Central Directory + EOCD, and flushes
     without touching existing entry payloads.

### D10: Pluggable Codec Registry (`Zip.codec`)

Even though all six major ZIP methods (`Store` 0, `Deflate` 8, `Deflate64` 9,
`Bzip2` 12, `Lzma` 14, `Zstd` 93) are built in out of the box, `Zip` still
accepts pure, per-call `codecs : (int * Zip.codec) list` overrides (modeled on
Go's `RegisterCompressor`/`RegisterDecompressor`, without global mutable state)
so callers can experiment with custom methods or custom compression parameters
uniformly across random-access `Zip` and streaming `ZipStream`.

### D11: Reproducible Deterministic Builds Mode

Matching `Gzip.defaultHeader` (`mtime = 0`, `os = 255`) and `Pdf`
`deterministicId`, `Zip` provides `reproducible : bool` in `write_options`:
- Sorts entries in deterministic lexicographic UTF-8 byte order (or preserves
  caller order when `sortEntries = false`),
- Pins timestamps to DOS epoch `1980-01-01T00:00:00Z` (or caller-specified
  `fixedTime : DateTime.instant option`),
- Sets `hostOs = Unix`, canonical permissions (`0644` files / `0755` dirs /
  `0777` symlinks), omits host UID/GID (`0x7875`), and guarantees deterministic
  codec output across `Store`, `Deflate`, `Bzip2`, `Lzma`, and `Zstd`.

### D12: Explicit Non-Goals (Scope Discipline)

1. **No `.xz` (LZMA2 + BCJ filters + CRC-64) container format in `Lzma`:**
   `Lzma` implements raw LZMA1, standalone `.lzma` (`LZMA_Alone`), and ZIP
   Method 14. Full `.xz` multi-block / LZMA2 / BCJ executable-filter streams
   can be layered cleanly onto `lib/compress` later without changing `Lzma`.
2. **No Zstd trained external-dictionary *training* (`ZSTD_trainFromBuffer`):**
   `Zstd` implements full RFC 8878 compression and decompression (and raw/
   formatted dictionary decompression support if supplied), leaving dictionary
   corpus training out of scope.
3. **No multi-disk / spanned / split ZIP archives (`diskNumber > 0`):**
   Detected cleanly and rejected with `MultiDiskUnsupported` (matching Go
   `archive/zip` and ISO/IEC 21320-1).
4. **No obsolete 1989-era compression methods (Shrink 1, Reduce 2-5, Implode 6,
   Tokenize 7, DCL Implode 10, WavPack 97, PPMd 98):** Reported cleanly via
   `UnsupportedMethod` and preserved raw by `ZipEditor`.
5. **No PKWARE Strong Encryption (SES, bit 6) or Central Directory Encryption
   (bit 13):** Reported cleanly as `UnsupportedEncryption`.
6. **No TAR, CPIO, 7z, or RAR container formats:** Separate future archive
   libraries (`lib/tar`, etc.) sitting beside `lib/zip` above `lib/compress`.
7. **No higher-level container schemas (OOXML, ODF, EPUB, JAR signing, APK
   Signature Scheme v2/v3):** Built cleanly *above* `lib/zip`.
8. **No replacement of `tests/runner/archivecheck.sml`:** `ArchiveCheck`
   remains an independent zero-library check of Rune's own release artifacts.

### D13: Verification & Quality Bar

Every milestone must pass before the next dependent milestone closes:
- Zero compiler warnings (`RUNE_LINT=2`), pure 7-bit ASCII across all `.sml`,
  `.build`, and `.md` files, zero `_prim`, no top-level `open`.
- `make docs && make check-docs` passes with every signature member documented
  and every `Example:` verified.
- Full `tests/lib/compress/*`, `tests/lib/encoding/*`, `tests/lib/zip/*`, plus
  downstream `lib/{png,tiff,opentype,svg,pdf,xdm}/*` regression suites pass.
- `bin/rune-external zipconf` passes 100% in both full multi-engine mode (all
  8 live engines + Go `testdata` + optional `libzip`/`yauzl`/`zip-rs`/
  `minizip-ng`/Zstd/`zip-slip` corpora) and `--no-oracle` offline mode.
- `zip/@bomb-bound` rejects all 14 adversarial bomb and ZipDiff classes inside
  a hard 16 MiB VM heap (`--heap-size 16777216`).
- `tests/lib/zip/bench.sml` records deterministic `-O2 --count` baselines
  (`instructions`, `bytes`, `objects`).

---

## Public Signatures (Pure SML '97)

### Part A: Extensions to `lib/compress` (Tier B `Ordinary`, `requires binary collections end`)

#### A.0 Updated `lib/compress/library.build`

```sml
(* Pure Standard ML compression library:
   IEEE 802.3 CRC-32, RFC 1950 Adler-32 and ZLIB, RFC 1951 DEFLATE (whole-
   buffer, streaming, and Deflate64 decode), RFC 1952 GZIP, BZip2, LZMA1 /
   .lzma / ZIP Method 14, RFC 8878 Zstandard, TIFF/PDF PackBits, MSB-first
   LZW, CCITT T.4/T.6 bilevel facsimile, and TIFF/PNG row predictors. *)
requires binary collections end
exports (structure Crc32, signature CRC32,
         structure Adler32, signature ADLER32,
         structure Deflate, signature DEFLATE,
         structure DeflateStream, signature DEFLATE_STREAM,
         structure Zlib, signature ZLIB,
         structure Gzip, signature GZIP,
         structure Bzip2, signature BZIP2,
         structure Lzma, signature LZMA,
         structure Zstd, signature ZSTD,
         structure PackBits, signature PACK_BITS,
         structure Lzw, signature LZW,
         structure Ccitt, signature CCITT,
         structure Predictor, signature PREDICTOR)
annotate "demand" in
  crc32_sig.sml
  crc32.sml
  adler32_sig.sml
  adler32.sml
  deflate_huff.sml
  deflate_sig.sml
  deflate.sml
  deflate_stream_sig.sml
  deflate_stream.sml
  zlib_sig.sml
  zlib.sml
  gzip_sig.sml
  gzip.sml
  bzip2_sig.sml
  bzip2.sml
  lzma_sig.sml
  lzma.sml
  zstd_xxh64.sml
  zstd_fse.sml
  zstd_sig.sml
  zstd.sml
  packbits_sig.sml
  packbits.sml
  lzw_sig.sml
  lzw.sml
  ccitt_tables.sml
  ccitt_sig.sml
  ccitt.sml
  predictor_sig.sml
  predictor.sml
end
```

#### A.1 `lib/compress/crc32_sig.sml` (Additive Extensions to `CRC32`)

Existing members (`init`, `updateByte`, `updateSlice`, `update`, `finish`,
`compute`, `computeString`) stay 100% unchanged. Add:

```sml
  (* `updateArraySlice (crc, sl)` advances running CRC-32 state `crc` over mutable slice `sl`. *)
  val updateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word

  (* `computeSlice sl` is the IEEE 802.3 CRC-32 checksum of slice `sl` without copying.

     Example: `computeSlice (Word8VectorSlice.full (Byte.stringToBytes "123456789")) = 0wxCBF43926` *)
  val computeSlice : Word8VectorSlice.slice -> Word32.word

  (* `combine (crc1, crc2, len2)` is the CRC-32 of `v1 ^ v2` given `crc1 = compute v1`, `crc2 = compute v2`, and `len2 = length v2`.

     Runs in O(log len2) using GF(2) operator matrix squaring over arbitrary
     non-negative `IntInf.int` lengths (supporting ZIP64 streams > 4 GiB).

     Raises: `Domain` if `len2 < 0`.

     Example: `combine (computeString "1234", computeString "56789", IntInf.fromInt 5) = computeString "123456789"` *)
  val combine : Word32.word * Word32.word * IntInf.int -> Word32.word
```

#### A.2 `lib/compress/deflate_stream_sig.sml` (`DEFLATE_STREAM`)

```sml
(* Constant-memory streaming RFC 1951 DEFLATE compression and decompression,
   with opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decompression.

   Maintains a fixed 32 KiB (or 64 KiB for Deflate64) circular sliding window
   with 1-byte chunk invariance and exact consumed-byte reporting at stream end
   so framed formats such as ZIP Data Descriptors can locate trailing metadata
   without seeking.

   Area: Compression *)
signature DEFLATE_STREAM =
sig
  (* Mutable streaming inflate state with a 32 KiB (or 64 KiB for Deflate64) window. *)
  type inflater

  (* Mutable streaming deflate state with a 32 KiB sliding history and hash chain. *)
  type deflater

  (* Byte counters and completion status of a streaming codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for creating a streaming inflater.

     `maxOutput` bounds total decompressed output bytes (`SOME n` or `NONE` for
     unbounded). `deflate64` enables PKWARE Enhanced Deflate (64 KiB window,
     distance codes 30-31, and 16-bit extra length on symbol 285) when `true`,
     or enforces strict RFC 1951 when `false`. *)
  type inflate_options = {
    maxOutput : IntInf.int option,
    deflate64 : bool
  }

  (* Default inflate options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)` and `deflate64 = false`. *)
  val defaultInflateOptions : inflate_options

  (* `newInflater opts` allocates a fresh streaming inflater configured by `opts`.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `maxOutput` is negative. *)
  val newInflater : inflate_options -> inflater

  (* `inflateChunk (inf, sl)` feeds slice `sl` into `inf`, returning emitted output, exact bytes consumed from `sl`, and whether the final block completed.

     When `finished` is `true`, `consumed` stops at the exact byte boundary
     immediately following the final end-of-block symbol, leaving any trailing
     framed bytes (such as a ZIP Data Descriptor or GZIP trailer) unconsumed.

     Raises: `Deflate.CompressError` on malformed bitstreams or `"OUTPUT-LIMIT"`. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` inflates `sl` while streaming output slices directly to `emit`.

     Raises: `Deflate.CompressError` on malformed bitstreams or `"OUTPUT-LIMIT"`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` reached the end of its final block.

     Raises: `Deflate.CompressError` with `"TRUNCATED"` if `inf` is not finished. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns total input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `decompressDeflate64Slice maxOut sl` inflates one PKWARE Deflate64 (Method 9) stream from `sl`, returning `{data, consumed}`.

     Raises: `Deflate.CompressError` on malformed streams or `"OUTPUT-LIMIT"`. *)
  val decompressDeflate64Slice :
    IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newDeflater level` allocates a fresh streaming RFC 1951 deflater at effort `level`. *)
  val newDeflater : Deflate.level -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns any completed compressed output bytes.

     Raises: `Deflate.CompressError` with `"DEFLATE-FINISHED"` if called after `finishDeflate`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `flushDeflate def` flushes all buffered input as byte-aligned non-final RFC 1951 blocks.

     Raises: `Deflate.CompressError` with `"DEFLATE-FINISHED"` if called after `finishDeflate`. *)
  val flushDeflate : deflater -> Word8Vector.vector

  (* `finishDeflate def` emits the final RFC 1951 block (`bfinal = 1`), byte-aligns, and seals `def`.

     Raises: `Deflate.CompressError` with `"DEFLATE-FINISHED"` if already finished. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
```

#### A.3 `lib/compress/bzip2_sig.sml` (`BZIP2`)

```sml
(* BZip2 (`.bz2` and ZIP Method 12) compression and bounded decompression.

   Implements the full BZip2 bitstream format: `"BZh1"`..`"BZh9"` streams
   (100..900 KiB blocks), concatenated multi-stream decoding, worst-case O(N)
   SA-IS Burrows-Wheeler Transform on encode, Move-To-Front and bijective
   RUNA/RUNB coding, 2..6 canonical Huffman tables, legacy randomized-block
   decoding, MSB-first block and combined stream CRC-32 verification, and
   strict output caps enforced during RLE1 expansion against bzip2 bombs.

   Area: Compression *)
signature BZIP2 =
sig
  (* Mutable streaming BZip2 decoder state. *)
  type inflater

  (* Mutable streaming BZip2 encoder state. *)
  type deflater

  (* Default BZip2 block size factor (`9`, i.e., 900,000 bytes per block).

     Example: `defaultBlockSize = 9` *)
  val defaultBlockSize : int

  (* `isBzip2 data` is `true` when `data` begins with `"BZh"` followed by `'1'..'9'`.

     Example: `isBzip2 (compress defaultBlockSize (Byte.stringToBytes "hello"))` *)
  val isBzip2 : Word8Vector.vector -> bool

  (* `compress blockSize100k data` compresses `data` as a BZip2 stream with block size `1..9`.

     Raises: `Deflate.CompressError` with `"BZIP2-PARAM"` if `blockSize100k < 1` or `> 9`.

     Example: `decompress (compress 1 (Byte.stringToBytes "banana bandana banana")) = Byte.stringToBytes "banana bandana banana"` *)
  val compress : int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a single- or multi-stream BZip2 buffer using `Deflate.defaultMaxOutput`.

     Raises: `Deflate.CompressError` on invalid headers, corrupt BWT/Huffman
     data, CRC mismatch, truncated input, or `"OUTPUT-LIMIT"`. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithLimit maxOut data` decodes BZip2 `data` capped at `maxOut` output bytes.

     Raises: `Deflate.CompressError` on malformed streams or `"OUTPUT-LIMIT"`. *)
  val decompressWithLimit : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice maxOut sl` decodes one BZip2 stream from `sl`, returning `{data, consumed}`.

     Stops after the first complete BZip2 end-of-stream marker so framed
     containers (such as ZIP Method 12 with Data Descriptors) obtain the exact
     compressed byte length.

     Raises: `Deflate.CompressError` on malformed streams or `"OUTPUT-LIMIT"`. *)
  val decompressSlice :
    IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater {maxOutput, multiStream}` allocates a streaming BZip2 decoder.

     Pass `multiStream = false` for a single ZIP Method 12 member (stopping at
     the first end-of-stream marker) or `multiStream = true` for concatenated
     `.bz2` files. *)
  val newInflater : {maxOutput : IntInf.int option, multiStream : bool} -> inflater

  (* `inflateChunk (inf, sl)` decodes available blocks from `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` reached a valid BZip2 end-of-stream marker and combined CRC. *)
  val finishInflate : inflater -> unit

  (* `newDeflater blockSize100k` allocates a streaming BZip2 encoder with block size `1..9`. *)
  val newDeflater : int -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def`, emitting any completed BZip2 blocks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the final BZip2 block, writes the end-of-stream marker and combined CRC, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector
end
```

#### A.4 `lib/compress/lzma_sig.sml` (`LZMA`)

```sml
(* LZMA1 compression and bounded decompression for raw streams, standalone
   `.lzma` (`LZMA_Alone`), and PKWARE APPNOTE section 5.8 ZIP Method 14.

   Enforces both `maxDictSize` (checked prior to dictionary allocation) and
   `maxOutput` (checked during every literal and match copy) against LZMA
   decompression and allocation bombs.

   Area: Compression *)
signature LZMA =
sig
  (* Mutable streaming LZMA1 decoder state. *)
  type inflater

  (* Mutable streaming LZMA1 encoder state. *)
  type deflater

  (* LZMA1 model parameters (`0 <= lc <= 8`, `0 <= lp <= 4`, `0 <= pb <= 4`, `dictSize >= 4096`). *)
  type props = {
    lc : int,
    lp : int,
    pb : int,
    dictSize : int
  }

  (* Default LZMA1 parameters: `lc = 3`, `lp = 0`, `pb = 2`, `dictSize = 1048576` (1 MiB).

     Example: `#lc defaultProps = 3 andalso #lp defaultProps = 0 andalso #pb defaultProps = 2` *)
  val defaultProps : props

  (* Default dictionary allocation cap (`67108864` = 64 MiB) against crafted LZMA header OOM bombs.

     Example: `defaultMaxDictSize = 67108864` *)
  val defaultMaxDictSize : int

  (* Compression options for LZMA1 encoding. *)
  type encode_options = {
    props : props,
    level : Deflate.level,
    writeEndMarker : bool
  }

  (* Default encode options: `defaultProps`, `Deflate.Default`, `writeEndMarker = true`. *)
  val defaultEncodeOptions : encode_options

  (* Decompression options for LZMA1 decoding.

     `maxOutput` caps decoded output bytes; `maxDictSize` caps the allocated
     sliding dictionary (`SOME n` or `NONE`); `uncompressedSize` specifies an
     exact expected output length when the stream omits the EOPM marker (e.g.
     ZIP Method 14 with General Purpose Bit Flag bit 1 = 0). *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    uncompressedSize : IntInf.int option
  }

  (* Default decode options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)`, `maxDictSize = SOME defaultMaxDictSize`, `uncompressedSize = NONE`. *)
  val defaultDecodeOptions : decode_options

  (* `encodePropsByte {lc, lp, pb}` packs `(lc, lp, pb)` into the 1-byte LZMA property code (`0..224`).

     Raises: `Deflate.CompressError` with `"LZMA-PARAM"` if parameters are out of range.

     Example: `encodePropsByte {lc = 3, lp = 0, pb = 2} = 0wx5D` *)
  val encodePropsByte : {lc : int, lp : int, pb : int} -> Word8.word

  (* `decodePropsByte b` unpacks 1-byte LZMA property code `b` (`0..224`) into `{lc, lp, pb}`.

     Raises: `Deflate.CompressError` with `"LZMA-HEADER"` if `b >= 225`.

     Example: `decodePropsByte 0wx5D = {lc = 3, lp = 0, pb = 2}` *)
  val decodePropsByte : Word8.word -> {lc : int, lp : int, pb : int}

  (* ---- Standalone `.lzma` (LZMA_Alone, 13-byte header) ---- *)

  (* `compressAlone opts data` encodes `data` into the standalone 13-byte-header `.lzma` format.

     Example: `decompressAlone (compressAlone defaultEncodeOptions (Byte.stringToBytes "lzma test test test")) = Byte.stringToBytes "lzma test test test"` *)
  val compressAlone : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressAlone data` decodes a standalone `.lzma` buffer under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on malformed headers, `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, or corrupt streams. *)
  val decompressAlone : Word8Vector.vector -> Word8Vector.vector

  (* `decompressAloneWith opts data` decodes a standalone `.lzma` buffer under `opts`. *)
  val decompressAloneWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* ---- ZIP Method 14 (4-byte ZIP LZMA header + 5-byte props + stream) ---- *)

  (* `compressZip opts data` encodes `data` into PKWARE APPNOTE section 5.8 ZIP Method 14 format.

     Emits the 4-byte ZIP LZMA header (`major=19, minor=0, propSize=5`), 5-byte
     LZMA properties, and range-coded LZMA1 stream (with EOPM when `#writeEndMarker opts`).

     Example: `#data (decompressZipSlice defaultDecodeOptions (Word8VectorSlice.full (compressZip defaultEncodeOptions (Byte.stringToBytes "zip method 14")))) = Byte.stringToBytes "zip method 14"` *)
  val compressZip : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressZipSlice opts sl` decodes one ZIP Method 14 stream from `sl`, returning `{data, consumed}`.

     Handles both EOPM-terminated streams (bit 1 = 1) and known-size streams
     (bit 1 = 0, passing `uncompressedSize = SOME n` in `opts`).

     Raises: `Deflate.CompressError` on invalid ZIP LZMA header (`"LZMA-HEADER"`),
     `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, or corrupt streams. *)
  val decompressZipSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* ---- Raw LZMA1 & Streaming Codecs ---- *)

  (* `compressRaw opts data` encodes `data` into a raw LZMA1 stream (no header). *)
  val compressRaw : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressRawSlice (props, opts) sl` decodes a raw LZMA1 stream given explicit `props`. *)
  val decompressRawSlice :
    props * decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newZipInflater opts` allocates a streaming decoder for ZIP Method 14 streams. *)
  val newZipInflater : decode_options -> inflater

  (* `newAloneInflater opts` allocates a streaming decoder for standalone `.lzma` streams. *)
  val newAloneInflater : decode_options -> inflater

  (* `newRawInflater (props, opts)` allocates a streaming decoder for raw LZMA1 streams. *)
  val newRawInflater : props * decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes available output from `sl`, returning emitted bytes, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` reached EOPM or exact expected `uncompressedSize`. *)
  val finishInflate : inflater -> unit

  (* `newZipDeflater opts` allocates a streaming ZIP Method 14 encoder (forces `writeEndMarker = true` when streaming). *)
  val newZipDeflater : encode_options -> deflater

  (* `newAloneDeflater opts` allocates a streaming standalone `.lzma` encoder (writes unknown-size header + EOPM). *)
  val newAloneDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted compressed bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the LZMA1 range coder (with EOPM if configured) and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector
end
```

#### A.5 `lib/compress/zstd_sig.sml` (`ZSTD`)

```sml
(* RFC 8878 Zstandard (`.zst` and ZIP Method 93) compression and bounded
   decompression.

   Implements the complete RFC 8878 frame and block specification: Zstandard
   magic `0xFD2FB528`, skippable frames (`0x184D2A50..0x184D2A5F`), Raw/RLE/
   Compressed blocks, 1- and 4-stream canonical Huffman and treeless literals,
   FSE/tANS sequence tables (predefined, RLE, FSE-compressed, repeat modes),
   repeat offsets, 32-bit XXH64 content checksums, concatenated multi-frame
   decoding, and pre-allocation window & output caps against Zstd bombs.

   Area: Compression *)
signature ZSTD =
sig
  (* Mutable streaming Zstandard decoder state. *)
  type inflater

  (* Mutable streaming Zstandard encoder state. *)
  type deflater

  (* Parsed RFC 8878 Zstandard frame header metadata. *)
  type frame_header = {
    windowSize : IntInf.int,
    contentSize : IntInf.int option,
    dictId : Word32.word option,
    hasChecksum : bool,
    singleSegment : bool
  }

  (* Default window allocation cap (`134217728` = 128 MiB, per RFC 8878 section 3.1.1.1.2).

     Example: `defaultMaxWindowBytes = IntInf.fromInt 134217728` *)
  val defaultMaxWindowBytes : IntInf.int

  (* Encoding options for Zstandard compression.

     `level` selects compression effort (`Store` emits raw/RLE blocks;
     `Fast`/`Default`/`Best` run hash-chain LZ77 with repeat offsets, Huffman
     literals, and FSE sequences). `checksum` enables the 4-byte XXH64 content
     checksum trailer (default `true`). `windowLog` selects window size
     `2^windowLog` (`10..22`, default `17` = 128 KiB or `20` = 1 MiB). *)
  type encode_options = {
    level : Deflate.level,
    checksum : bool,
    windowLog : int
  }

  (* Default encode options: `level = Deflate.Default`, `checksum = true`, `windowLog = 18` (256 KiB). *)
  val defaultEncodeOptions : encode_options

  (* Decompression options for Zstandard decoding.

     `maxOutput` caps total decoded output bytes; `maxWindowBytes` caps window
     buffer allocation prior to decoding; `multiFrame` selects whether
     concatenated frames and skippable frames are consumed (`true` for `.zst`
     files, `false` to stop after one frame for ZIP Method 93 Data Descriptors). *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxWindowBytes : IntInf.int option,
    multiFrame : bool
  }

  (* Default decode options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)`, `maxWindowBytes = SOME defaultMaxWindowBytes`, `multiFrame = true`. *)
  val defaultDecodeOptions : decode_options

  (* `isZstd data` is `true` when `data` begins with Zstandard magic `0xFD2FB528` or a skippable frame magic `0x184D2A50..0x184D2A5F`.

     Example: `isZstd (compress Deflate.Default (Byte.stringToBytes "hello zstd"))` *)
  val isZstd : Word8Vector.vector -> bool

  (* `inspectHeader data` parses the leading Zstandard frame header, or `NONE` if not a valid Zstandard frame header. *)
  val inspectHeader : Word8Vector.vector -> frame_header option

  (* `compress level data` compresses `data` into a single RFC 8878 Zstandard frame with XXH64 checksum and exact content size.

     Example: `decompress (compress Deflate.Default (Byte.stringToBytes "zstd zstd zstd")) = Byte.stringToBytes "zstd zstd zstd"` *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `compressWith opts data` compresses `data` according to `opts`. *)
  val compressWith : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a single- or multi-frame Zstandard buffer under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on invalid headers, `"ZSTD-WINDOW-LIMIT"`,
     `"ZSTD-DICT"`, `"ZSTD-CHECKSUM"`, `"OUTPUT-LIMIT"`, or corrupt blocks/FSE/Huffman. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes Zstandard `data` according to `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decodes one Zstandard frame from `sl` (skipping any leading skippable frames), returning `{data, consumed}`.

     Stops cleanly at the exact end of the frame (after its optional 4-byte
     XXH64 checksum) for ZIP Method 93 Data Descriptors. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a streaming Zstandard decoder configured by `opts`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes available blocks from `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `finishInflate inf` verifies frame completion and trailing XXH64 checksum. *)
  val finishInflate : inflater -> unit

  (* `newDeflater opts` allocates a streaming Zstandard encoder emitting <= 128 KiB blocks. *)
  val newDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns completed compressed blocks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` emits the final block (`Last_Block = 1`), writes the optional XXH64 checksum, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector
end
```

### Part B: Additive Extension to `lib/encoding` (Tier B `Ordinary`)

Add `| Cp437` to `Encoding.scheme` in `lib/encoding/encoding_sig.sml` with
official Unicode Consortium `CP437.TXT` byte mapping (`0x00..0x7F` identity,
`0x80..0xFF` IBM PC OEM table), canonical `name Cp437 = "IBM437"`, and
`fromName` aliases `"ibm437"`, `"cp437"`, `"437"`, `"cspc8codepage437"`,
`"dos-437"`, plus the 3-line arm in `lib/xdm/xdm_serialize.sml`.

### Part C: New Dedicated Library `lib/zip` (`RuneOnly`, `Area: Compression`)

#### C.1 `lib/zip/zip_source_sig.sml` (`ZIP_SOURCE`)

```sml
(* Cross-platform 64-bit random-access byte sources and seekable/streaming
   byte sinks for `lib/zip`.

   Supports in-memory `Word8Vector.vector`, standard Basis `BinPrimIO` disk
   files (portable across Linux, macOS, and Windows), and caller-supplied
   custom readers and writers.

   Area: Compression *)
signature ZIP_SOURCE =
sig
  (* A random-access read-only byte source with known total byte size. *)
  type source

  (* A sequential byte sink with optional random-access backpatching support. *)
  type sink

  (* `fromBytes v` wraps `v` as a zero-copy in-memory random-access source. *)
  val fromBytes : Word8Vector.vector -> source

  (* `fromFile path` opens `path` for 64-bit random-access reading via `BinPrimIO`.

     Raises: `IO.Io` / `OS.SysErr` if `path` cannot be opened or is not seekable. *)
  val fromFile : string -> source

  (* `fromReader {size, readAt, close}` wraps a custom random-access reader.

     `readAt (offset, len)` must return up to `len` bytes starting at `offset`
     (a shorter vector indicates EOF). *)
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

  (* `toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector. *)
  val toBytes : unit -> sink * (unit -> Word8Vector.vector)

  (* `toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`. *)
  val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)

  (* `toFile path` opens or truncates `path` as a seekable binary file sink. *)
  val toFile : string -> sink

  (* `toOutstream out` wraps a sequential (non-seekable) `BinIO.outstream` as a streaming sink.

     Does not close `out` when `closeSink` is called. *)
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
end
```

#### C.2 `lib/zip/zip_format_sig.sml` (`ZIP_FORMAT`)

```sml
(* PKWARE APPNOTE.TXT 6.3.10 wire-format types, structured extra fields,
   MS-DOS / Info-ZIP / NTFS `lib/calendar` timestamp codecs, POSIX/DOS file
   attributes, and Zip-Slip path hygiene.

   Area: Compression *)
signature ZIP_FORMAT =
sig
  (* ZIP compression method identifiers (APPNOTE section 4.4.5). *)
  datatype method =
      Store              (* Method 0: stored uncompressed *)
    | Deflate            (* Method 8: RFC 1951 DEFLATE *)
    | Deflate64          (* Method 9: PKWARE Enhanced Deflate (decode) *)
    | Bzip2              (* Method 12: BZip2 *)
    | Lzma               (* Method 14: LZMA (PKWARE section 5.8) *)
    | Zstd               (* Method 93: Zstandard (RFC 8878) *)
    | WinZipAes          (* Method 99: WinZip AE-1/AE-2 wrapper *)
    | UnknownMethod of int

  (* Host operating system identifier (`versionMadeBy` upper byte). *)
  datatype host_os =
      Dos
    | Unix
    | Ntfs
    | Fat32
    | MacOsX
    | OtherOs of int

  (* Logical entry kind decoded from POSIX mode bits, DOS attributes, and trailing slash. *)
  datatype entry_kind =
      File
    | Directory
    | Symlink
    | OtherKind of Word32.word

  (* WinZip AE encryption strength (`0x9901`). *)
  datatype aes_strength = Aes128 | Aes192 | Aes256

  (* Encryption mode detected on or requested for an entry. *)
  datatype encryption =
      NoEncryption
    | TraditionalZipCrypto
    | WinZipAe1 of aes_strength
    | WinZipAe2 of aes_strength
    | StrongEncryption

  (* Parsed General Purpose Bit Flag (16-bit). *)
  type flags = {
    raw : Word32.word,
    encrypted : bool,
    lzmaEosMarker : bool,
    dataDescriptor : bool,
    strongEncryption : bool,
    utf8 : bool,
    centralDirEncrypted : bool
  }

  (* Parsed structured ZIP extra field sub-block (APPNOTE section 4.5). *)
  datatype extra_field =
      ExtraZip64 of {
        uncompressedSize : IntInf.int option,
        compressedSize : IntInf.int option,
        localHeaderOffset : IntInf.int option,
        diskStart : Word32.word option
      }
    | ExtraNtfs of {
        mtime : DateTime.instant,
        atime : DateTime.instant,
        ctime : DateTime.instant
      }
    | ExtraExtendedTimestamp of {
        mtime : DateTime.instant option,
        atime : DateTime.instant option,
        ctime : DateTime.instant option
      }
    | ExtraUnixNew of {
        uid : IntInf.int,
        gid : IntInf.int
      }
    | ExtraUnicodePath of {
        nameCrc32 : Word32.word,
        unicodeName : string
      }
    | ExtraUnicodeComment of {
        commentCrc32 : Word32.word,
        unicodeComment : string
      }
    | ExtraWinZipAes of {
        aeVersion : int,
        strength : aes_strength,
        actualMethod : method
      }
    | ExtraJarMarker
    | ExtraUnknown of {
        id : int,
        data : Word8Vector.vector
      }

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

  (* ---- Method & OS Codecs ---- *)

  val methodToCode : method -> int
  val methodFromCode : int -> method
  val methodName : method -> string
  val hostOsToCode : host_os -> int
  val hostOsFromCode : int -> host_os
  val parseFlags : int -> flags

  (* ---- MS-DOS, Info-ZIP & NTFS Timestamp Codecs ---- *)

  (* MS-DOS epoch `1980-01-01 00:00:00`. *)
  val dosEpoch : DateTime.plain

  (* `decodeDosDateTime {dosDate, dosTime}` decodes MS-DOS 16-bit date and time to a `DateTime.plain` (clamping invalid calendar fields safely). *)
  val decodeDosDateTime : {dosDate : int, dosTime : int} -> DateTime.plain

  (* `encodeDosDateTime plain` packs `plain` into `{dosDate, dosTime}`, clamping to `1980-01-01 00:00:00 .. 2107-12-31 23:59:58`. *)
  val encodeDosDateTime : DateTime.plain -> {dosDate : int, dosTime : int}

  (* `ntfsTicksToInstant ticks` converts Windows FILETIME 100-ns ticks since `1601-01-01T00:00:00Z` to `DateTime.instant`. *)
  val ntfsTicksToInstant : IntInf.int -> DateTime.instant

  (* `instantToNtfsTicks inst` converts `DateTime.instant` to Windows FILETIME 100-ns ticks. *)
  val instantToNtfsTicks : DateTime.instant -> IntInf.int

  (* ---- Extra Field Codecs ---- *)

  (* `parseExtraFields {raw, isCentral, needUncomp64, needComp64, needOffset64, needDisk64}` decodes an extra-field byte block. *)
  val parseExtraFields : {
    raw : Word8Vector.vector,
    isCentral : bool,
    needUncomp64 : bool,
    needComp64 : bool,
    needOffset64 : bool,
    needDisk64 : bool
  } -> extra_field list

  (* `encodeExtraFields {isCentral, fields}` serializes structured extra fields into wire bytes. *)
  val encodeExtraFields : {isCentral : bool, fields : extra_field list} -> Word8Vector.vector

  (* ---- Permissions & Path Safety ---- *)

  (* `decodeEntryKind {name, hostOs, externalAttrs}` classifies an entry as file, directory, or symlink. *)
  val decodeEntryKind : {name : string, hostOs : host_os, externalAttrs : Word32.word} -> entry_kind

  (* `unixMode {hostOs, externalAttrs}` extracts POSIX mode bits (`0o0000..0o177777`) when present. *)
  val unixMode : {hostOs : host_os, externalAttrs : Word32.word} -> Word32.word option

  (* `encodeUnixExternalAttrs {kind, perms}` packs POSIX file type + permissions and MS-DOS directory bit. *)
  val encodeUnixExternalAttrs : {kind : entry_kind, perms : Word32.word} -> Word32.word

  (* `validateSafePath name` normalizes `\` to `/`, strips redundant `.` segments, and rejects Zip-Slip / absolute / drive / NUL paths.

     Example: `validateSafePath "a/b/c.txt" = SafePath "a/b/c.txt" andalso validateSafePath "../etc/passwd" = UnsafePath ParentTraversal` *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies that resolving `linkTarget` relative to `entryPath` never escapes the archive root. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
```

#### C.3 `lib/zip/zip_crypto_sig.sml` (`ZIP_CRYPTO`)

```sml
(* ZIP entry encryption and decryption: Traditional PKWARE ZipCrypto
   (APPNOTE section 6.1) and WinZip AE-1 / AE-2 (AES-128/192/256-CTR +
   PBKDF2-HMAC-SHA1 + constant-time HMAC-SHA1-80 authentication).

   Area: Compression *)
signature ZIP_CRYPTO =
sig
  (* Raised on wrong password, failed HMAC authentication, or truncated cipher streams. *)
  exception CryptoError of {code : string, message : string}

  (* Mutable streaming cipher state for decrypting or encrypting a ZIP entry payload. *)
  type cipher

  (* ---- Traditional PKWARE ZipCrypto ---- *)

  (* `newTraditionalDecryptor {password, header12, checkByte}` validates the 12-byte ZipCrypto header and returns a streaming decryptor.

     `checkByte` is `(crc32 >> 24)` when bit 3 is clear or `(dosTime >> 8) & 0xFF`
     when bit 3 (Data Descriptor) is set.

     Raises: `CryptoError` with `"BAD-PASSWORD"` if the header check byte fails. *)
  val newTraditionalDecryptor :
    {password : string, header12 : Word8Vector.vector, checkByte : Word8.word} -> cipher

  (* `newTraditionalEncryptor {password, checkByte, rng}` creates a streaming ZipCrypto encryptor and its 12-byte header. *)
  val newTraditionalEncryptor :
    {password : string, checkByte : Word8.word, rng : Random.gen}
    -> {cipher : cipher, header12 : Word8Vector.vector, rng : Random.gen}

  (* ---- WinZip AE-1 / AE-2 (AES-128 / 192 / 256 CTR + HMAC-SHA1-80) ---- *)

  (* `saltLength s` is `8` for `Aes128`, `12` for `Aes192`, and `16` for `Aes256`.

     Example: `saltLength ZipFormat.Aes256 = 16` *)
  val saltLength : ZipFormat.aes_strength -> int

  (* `newAesDecryptor {password, strength, salt, pwdVerify}` derives AES + HMAC keys via PBKDF2-HMAC-SHA1 (1000 rounds) and verifies `pwdVerify` in constant time.

     Raises: `CryptoError` with `"BAD-PASSWORD"` if `pwdVerify` mismatches. *)
  val newAesDecryptor :
    {password : string, strength : ZipFormat.aes_strength, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector}
    -> cipher

  (* `newAesEncryptor {password, strength, rng}` generates a salt, derives keys, and returns the streaming encryptor + salt + 2-byte password verifier. *)
  val newAesEncryptor :
    {password : string, strength : ZipFormat.aes_strength, rng : Random.gen}
    -> {cipher : cipher, salt : Word8Vector.vector, pwdVerify : Word8Vector.vector, rng : Random.gen}

  (* `processChunk (c, sl)` encrypts or decrypts `sl`, updating running HMAC state on WinZip AES ciphers. *)
  val processChunk : cipher * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishAuthTag c` computes the 10-byte WinZip HMAC-SHA1-80 authentication code (empty vector for Traditional ZipCrypto). *)
  val finishAuthTag : cipher -> Word8Vector.vector

  (* `verifyAuthTag (c, expectedTag10)` verifies the 10-byte WinZip HMAC-SHA1-80 tag in constant time.

     Raises: `CryptoError` with `"BAD-MAC"` if authentication fails. *)
  val verifyAuthTag : cipher * Word8Vector.vector -> unit

  (* ---- Exposed Primitives for Known-Answer Tests ---- *)

  (* `pbkdf2HmacSha1 {password, salt, iterations, dkLen}` computes RFC 2898 / RFC 8018 PBKDF2-HMAC-SHA1. *)
  val pbkdf2HmacSha1 : {password : string, salt : Word8Vector.vector, iterations : int, dkLen : int} -> Word8Vector.vector
end
```

#### C.4 `lib/zip/zip_sig.sml` (`ZIP`)

```sml
(* Safe-by-default random-access ZIP archive reader, validator, inspector,
   and one-shot creator (PKWARE APPNOTE.TXT 6.3.10, ZIP64, ISO/IEC 21320-1,
   Store / Deflate / Deflate64 / BZip2 / LZMA / Zstd).

   Area: Compression *)
signature ZIP =
sig
  (* An open random-access ZIP archive backed by `ZipSource.source`. *)
  type archive

  (* Structured failure categories raised by `Zip`, `ZipStream`, `ZipEditor`, and `ZipFs`. *)
  datatype error_kind =
      NotAZip
    | Truncated
    | CorruptHeader
    | CorruptCentralDirectory
    | CorruptExtraField
    | LocalCentralMismatch
    | OverlappingEntries
    | DuplicateEntry
    | UnsafePath of ZipFormat.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | CodecLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of int
    | UnsupportedEncryption
    | MultiDiskUnsupported
    | PasswordRequired
    | WrongPassword
    | AuthenticationFailed
    | Iso21320Violation
    | IoError

  (* Raised on malformed archives, security-limit violations, or I/O errors. *)
  exception ZipError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Pluggable streaming decompression codec for custom/override ZIP methods. *)
  type stream_decoder = {
    feed : Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool},
    finish : unit -> unit
  }

  (* Pluggable streaming compression codec for custom/override ZIP methods. *)
  type stream_encoder = {
    feed : Word8VectorSlice.slice -> Word8Vector.vector,
    finish : unit -> Word8Vector.vector
  }

  (* Custom compression method registration entry. *)
  type codec = {
    name : string,
    newDecoder : IntInf.int option -> stream_decoder,
    newEncoder : (Deflate.level -> stream_encoder) option
  }

  (* Resource and security limits enforced during archive open, read, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxLzmaDictBytes : int option,
    maxZstdWindowBytes : IntInf.int option,
    maxExtraBytes : int,
    maxCommentBytes : int,
    allowOverlappingEntries : bool,
    allowDuplicateNames : bool,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    checkLocalCentralConsistency : bool,
    iso21320Only : bool
  }

  val defaultLimits : limits
  val strictLimits : limits
  val iso21320Limits : limits
  val lenientLimits : limits

  (* Options for opening and reading a ZIP archive. *)
  type read_options = {
    limits : limits,
    legacyEncoding : Encoding.scheme,
    utf8Mode : Encoding.error_mode,
    codecs : (int * codec) list
  }

  val defaultReadOptions : read_options

  (* Metadata for one entry from the Central Directory. *)
  type entry = {
    index : int,
    name : string,
    rawName : Word8Vector.vector,
    comment : string,
    rawComment : Word8Vector.vector,
    kind : ZipFormat.entry_kind,
    method : ZipFormat.method,
    encryption : ZipFormat.encryption,
    flags : ZipFormat.flags,
    versionMadeBy : int,
    versionNeeded : int,
    hostOs : ZipFormat.host_os,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    localHeaderOffset : IntInf.int,
    dosTime : DateTime.plain,
    utcTime : DateTime.instant option,
    internalAttrs : int,
    externalAttrs : Word32.word,
    unixMode : Word32.word option,
    uid : IntInf.int option,
    gid : IntInf.int option,
    extra : ZipFormat.extra_field list,
    rawExtra : Word8Vector.vector,
    isZip64 : bool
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
    iso21320Valid : bool,
    issues : validation_issue list
  }

  (* Options for creating or writing a ZIP archive. *)
  type write_options = {
    defaultMethod : ZipFormat.method,
    deflateLevel : Deflate.level,
    bzip2BlockSize : int,
    lzmaProps : Lzma.props,
    zstdOptions : Zstd.encode_options,
    comment : string,
    prefix : Word8Vector.vector,
    forceZip64 : bool,
    useDataDescriptor : bool,
    emitExtendedTimestamp : bool,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    rngSeed : Word64.word option,
    codecs : (int * codec) list
  }

  val defaultWriteOptions : write_options
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    kind : ZipFormat.entry_kind,
    method : ZipFormat.method option,
    deflateLevel : Deflate.level option,
    mtime : DateTime.instant option,
    dosTime : DateTime.plain option,
    unixMode : Word32.word option,
    externalAttrs : Word32.word option,
    comment : string,
    extra : ZipFormat.extra_field list,
    encryption : (ZipFormat.encryption * string) option
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`. *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  val openBytes : Word8Vector.vector -> archive
  val openBytesWith : read_options -> Word8Vector.vector -> archive
  val openFile : string -> archive
  val openFileWith : read_options -> string -> archive
  val openSource : read_options -> ZipSource.source -> archive
  val close : archive -> unit
  val withArchive : string -> (archive -> 'a) -> 'a
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  val comment : archive -> string
  val rawComment : archive -> Word8Vector.vector
  val prefixLength : archive -> IntInf.int
  val prefixBytes : archive -> Word8Vector.vector
  val isZip64 : archive -> bool
  val entryCount : archive -> int
  val entries : archive -> entry list
  val entryAt : archive * int -> entry
  val find : archive * string -> entry option
  val findAll : archive * string -> entry list
  val effectiveUtcTime : entry -> DateTime.instant

  val validate : archive -> validation_report
  val verifyAll : archive -> validation_issue list
  val toPretty : archive -> Pretty.doc
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  val readEntry : archive * entry -> Word8Vector.vector
  val readEntryWithPassword : archive * entry * string -> Word8Vector.vector
  val readEntryText : archive * entry -> string
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit
  val streamEntryWithPassword : archive * entry * string * (Word8VectorSlice.slice -> unit) -> unit
  val readRawCompressed : archive * entry -> Word8Vector.vector
  val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  val createBytes : write_options -> entry_spec list -> Word8Vector.vector
  val createFile : write_options -> string -> entry_spec list -> unit
end
```

#### C.5 `lib/zip/zip_stream_sig.sml` (`ZIP_STREAM`)

```sml
(* Constant-memory sequential ZIP streaming writer and pull-based reader.

   Writes arbitrarily large archives to seekable files or non-seekable pipes
   (automatically switching to Data Descriptors and ZIP64 when needed), copies
   unmodified entries raw with zero recompression, and reads sequential ZIP
   streams including signatured and signatureless 32/64-bit Data Descriptors
   across Store, Deflate, Deflate64, BZip2, LZMA (EOPM), and Zstd.

   Area: Compression *)
signature ZIP_STREAM =
sig
  (* Mutable streaming archive writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable pull-based sequential archive reader. *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Local-header metadata available immediately when `nextEntry` yields an entry. *)
  type local_entry_info = {
    name : string,
    rawName : Word8Vector.vector,
    method : ZipFormat.method,
    encryption : ZipFormat.encryption,
    flags : ZipFormat.flags,
    crc32 : Word32.word,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    dosTime : DateTime.plain,
    utcTime : DateTime.instant option,
    extra : ZipFormat.extra_field list,
    hasDataDescriptor : bool
  }

  (* Summary returned by `finishReader` after reading the Central Directory. *)
  type stream_summary = {
    entriesRead : int,
    comment : string,
    centralDirectoryVerified : bool
  }

  (* ---- Streaming Writer ---- *)

  val newWriter : Zip.write_options -> ZipSource.sink -> writer
  val writeToFile : Zip.write_options -> string -> writer
  val writeToBytes : Zip.write_options -> writer * (unit -> Word8Vector.vector)

  val addEntry : writer -> Zip.entry_header * Word8Vector.vector -> unit
  val addDirectory : writer -> string -> unit
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit
  val beginEntry : writer -> Zip.entry_header -> entry_writer
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e)` streams compressed bytes of `e` directly from `arch` into `w` with zero decompression or recompression. *)
  val copyRawEntry : writer -> Zip.archive * Zip.entry -> unit

  (* `copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating entry name, comment, timestamps, mode, or extra fields. *)
  val copyRawEntryWith :
    writer -> Zip.archive * Zip.entry * {
      name : string option,
      comment : string option,
      mtime : DateTime.instant option,
      unixMode : Word32.word option,
      extra : ZipFormat.extra_field list option
    } -> unit

  val finishWriter : writer -> unit

  (* ---- Streaming Pull Reader ---- *)

  val newReader : Zip.read_options -> (unit -> Word8Vector.vector) -> reader
  val readFromInstream : Zip.read_options -> BinIO.instream -> reader
  val readFromBytes : Zip.read_options -> Word8Vector.vector -> reader

  val nextEntry : reader -> stream_entry option
  val entryInfo : stream_entry -> local_entry_info
  val setPassword : stream_entry * string -> unit
  val readChunk : stream_entry * int -> Word8Vector.vector
  val readAll : stream_entry -> Word8Vector.vector
  val skipEntry : stream_entry -> unit
  val finishReader : reader -> stream_summary
end
```

#### C.6 `lib/zip/zip_editor_sig.sml` (`ZIP_EDITOR`)

```sml
(* Surgical lossless ZIP archive updater.

   Applies transactional additions, replacements, deletions, renames, metadata
   updates, comment edits, and prefix edits to an existing archive while
   copying all untouched, renamed, and metadata-only entries raw with zero
   decompression or recompression.

   Area: Compression *)
signature ZIP_EDITOR =
sig
  (* Mutable transactional edit session over an existing (or empty) archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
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
    prefixChanged : bool
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    mtime : DateTime.instant option,
    unixMode : Word32.word option,
    comment : string option,
    extra : ZipFormat.extra_field list option,
    method : ZipFormat.method option,
    deflateLevel : Deflate.level option,
    encryption : (ZipFormat.encryption * string) option
  }

  val emptyMetadataPatch : metadata_patch

  val openBytes : Word8Vector.vector -> editor
  val openBytesWith : Zip.read_options -> Word8Vector.vector -> editor
  val openFile : string -> editor
  val openFileWith : Zip.read_options -> string -> editor
  val openArchive : Zip.archive -> editor
  val close : editor -> unit

  val addBytes : editor -> Zip.entry_header * Word8Vector.vector -> unit
  val addFile : editor -> Zip.entry_header * string -> unit
  val addDirectory : editor -> string -> unit
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit
  val replaceBytes : editor -> string * Word8Vector.vector -> unit
  val replaceFile : editor -> string * string -> unit
  val remove : editor -> string -> bool
  val removeByIndex : editor -> int -> unit
  val removeMatching : editor -> (Zip.entry -> bool) -> int
  val rename : editor -> {from : string, to : string} -> unit
  val setMetadata : editor -> string * metadata_patch -> unit
  val setArchiveComment : editor -> string -> unit
  val setPrefix : editor -> Word8Vector.vector -> unit

  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated archive into a new byte vector. *)
  val commitToBytes : Zip.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : Zip.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` writes to a sibling temporary file in `targetPath`'s directory and atomically replaces `targetPath` via `OS.FileSys.rename`. *)
  val commitAtomic : Zip.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends new entries in O(new_bytes + CD_size) by overwriting from the old Central Directory offset without copying existing payloads. *)
  val appendToFile : Zip.write_options -> string -> Zip.entry_spec list -> unit
end
```

#### C.7 `lib/zip/zip_fs_sig.sml` (`ZIP_FS`)

```sml
(* Safe filesystem extraction and deterministic directory archiving for `lib/zip`.

   Enforces Zip-Slip path containment, symlink-jail isolation, setuid/setgid
   stripping, overwrite policies, and `Zip.limits` quotas throughout.

   Area: Compression *)
signature ZIP_FS =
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

  (* Options for extracting an archive to a directory. *)
  type extract_options = {
    readOptions : Zip.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    password : string option,
    filter : (Zip.entry -> bool) option
  }

  val defaultExtractOptions : extract_options

  (* Summary returned by `extractToDir`. *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Options for recursively packing a directory into a ZIP archive. *)
  type pack_options = {
    writeOptions : Zip.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Zip.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {zipPath, destDir}` opens `zipPath`, extracts safely to `destDir`, and closes it. *)
  val extractFileToDir : extract_options -> {zipPath : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outZipPath}` deterministically packs `sourceDir` into `outZipPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outZipPath : string} -> unit

  (* `packPaths opts {items, outZipPath}` packs explicit `(archiveName, diskPath)` pairs into `outZipPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outZipPath : string} -> unit
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan

### 1. Embedded Offline Unit & Property Suites (`M12`)

- **`tests/lib/compress/deflate_stream.sml`:** 1-byte, 3-byte, 7-byte, 1024-byte,
  and whole-buffer chunk invariance across stored, fixed, and dynamic blocks;
  multi-block sliding-window back-references spanning 32 KiB boundaries; exact
  `consumed` byte reporting with trailing garbage; `flushDeflate` sync points;
  **Deflate64 (Method 9)** 64 KiB back-references, distance codes 30-31, and
  length 285 extra bits; output-limit enforcement.
- **`tests/lib/compress/bzip2.sml`:** empty, 1-byte, 4-byte RLE1 boundary,
  255/256/259-byte runs, periodic strings (`"a"^k`, `"ab"^k`, `"abc"^k`),
  random incompressible blocks, >900 KiB multi-block streams, concatenated
  multi-stream `.bz2`, legacy randomized-block decode vector, corrupt block/
  stream CRC & magic rejection, and bzip2 zero-bomb `OUTPUT-LIMIT` rejection.
- **`tests/lib/compress/lzma.sml`:** `encodePropsByte`/`decodePropsByte` across
  `0..224` and rejection of `225..255`; empty, 1-byte, repetitive, random, and
  multi-block round-trips across raw LZMA1, standalone `.lzma` (`LZMA_Alone`),
  and ZIP Method 14 (both `writeEndMarker = true` bit-1=1 and
  `writeEndMarker = false` known-size bit-1=0); 1-byte chunk invariance on
  streaming `inflateChunk`; non-zero range-coder lead byte rejection;
  `"LZMA-DICT-LIMIT"` & `"OUTPUT-LIMIT"` bomb rejection.
- **`tests/lib/compress/zstd.sml`:** internal `XXH64` reference vectors
  (seed `0`, empty, 1..64 bytes, 1024 bytes); RFC 8878 `inspectHeader` across
  all 4 `Frame_Content_Size` widths (including 2-byte `+256` offset),
  `Single_Segment_Flag`, `Reserved_Bit <> 0` rejection; Raw, RLE, and
  Compressed blocks; 1-stream & 4-stream Huffman literals + treeless reuse;
  Predefined / RLE / FSE-compressed / Repeat sequence modes; repeat offsets
  including `ll = 0` (`rep2`, `rep3`, `rep1 - 1`, rejecting `0`); concatenated
  multi-frame & skippable frames (`0x184D2A50..5F`); 1-byte chunk invariance;
  corrupt XXH64 checksum, `"ZSTD-WINDOW-LIMIT"`, `"ZSTD-DICT"`, and
  `"OUTPUT-LIMIT"` rejection.
- **`tests/lib/encoding/{suite,props}.sml`:** all 128 `Cp437` high bytes
  against Unicode `CP437.TXT`, 256-byte round-trip, unmappable code point
  rejection, IANA alias resolution.
- **`tests/lib/zip/`:**
  - `format.sml`: DOS timestamp clamping & leap years, NTFS FILETIME <->
    `DateTime.instant`, `0x5455` local-vs-CD parsing, `0x7075`/`0x6375` CRC-32
    acceptance & mismatch rejection, `0x0001` ZIP64 conditional field-presence
    combinations, `validateSafePath` & `isSafeRelativeSymlinkTarget`.
  - `crypto.sml`: NIST FIPS 197 AES-128/192/256 encryption vectors, RFC 6070
    PBKDF2-HMAC-SHA1 vectors, WinZip AE-1/AE-2 known-answer round-trips +
    tampered-ciphertext `BAD-MAC` rejection + wrong-password `BAD-PASSWORD`,
    Traditional ZipCrypto (with and without bit-3 `dosTime` check byte), and
    WinZip AES combined with Deflate/BZip2/LZMA/Zstd.
  - `reader.sml` & `writer.sml`: empty archives, all 6 built-in methods
    (`Store`, `Deflate`, `Deflate64`, `Bzip2`, `Lzma` bit-1=0/1, `Zstd`),
    ZIP64 (`forceZip64`, synthetic >65,535 entry / >4 GiB metadata), UTF-8 bit
    11 & CP437 & `0x7075`, SFX prefix preservation, `iso21320Limits`,
    `reproducible` determinism, `Pretty.doc` listing, custom pluggable codec.
  - `stream.sml`: streaming write to non-seekable sink (Data Descriptors) and
    seekable sink (backpatched headers) across `Store`/`Deflate`/`Bzip2`/
    `Lzma`/`Zstd`, pull-reader 1-byte chunk invariance, signatured &
    signatureless 32/64-bit Data Descriptors, `copyRawEntry`.
  - `editor.sml`: add/replace/remove/rename/setMetadata/setArchiveComment/
    setPrefix; **byte-exact compressed-payload preservation** on untouched,
    renamed, and re-timed entries (including an unknown compression method
    entry!); `commitAtomic` crash-safety; `appendToFile` parity with `unzip -t`.
  - `fs.sml`: recursive `packDir` + `extractToDir` round-trip, permissions,
    timestamps, overwrite policies, Zip-Slip rejection, symlink-jail escape
    rejection.
  - `props.sml`: `lib/test/property` QuickCheck laws:
    - `DeflateStream`, `Bzip2`, `Lzma`, and `Zstd` 1-byte vs random-chunk vs
      whole-buffer round-trip equivalence,
    - `Zip` create -> read -> `ZipStream` pull-read equivalence across all
      compression methods,
    - `ZipEditor` random edit sequences (add/replace/remove/rename/retime)
      matching a pure `StringMap` reference model AND preserving exact raw
      compressed bytes of every untouched entry.

### 2. Well-Known Conformance Corpora & Live 8-Engine Differential Suite (`bin/rune-external zipconf`, `M13`)

Wired into `tests/runner/zipconf.sml` and `tests/runner/external-main.sml`
(supporting both full live-oracle mode and deterministic `--no-oracle` offline
mode):

1. **Go 1.22 `archive/zip/testdata` (33 fixtures, locally pre-installed):**
   every valid fixture (`test.zip`, `readme.zip`, `dd.zip`, `dupdir.zip`,
   `go-with-datadesc-sig.zip`, `go-no-datadesc-sig.zip.base64`, `subdir.zip`,
   `symlink.zip`, `test-prefix.zip`, `test-trailing-junk.zip`, `unix.zip`,
   `winxp.zip`, `zip64.zip`, `zip64-2.zip`, all 8 `time-*.zip`, all 5
   `utf8-*.zip`) verified byte-for-byte against Go's own decoded names,
   timestamps, modes, and contents; every invalid fixture (`readme.notzip`,
   `comment-truncated.zip`, `test-badbase.zip`, `test-baddirsz.zip`) verified
   cleanly rejected.
2. **External Public Corpora (auto-discovered via `--dir` / `/tmp/opencode/`):**
   - **NIH `libzip` `regress/*.zip`** (strict/lenient valid + corrupt + ZIP64 +
     WinZip AES + BZip2 + LZMA + Zstd + Info-ZIP Unicode/timestamp fixtures),
   - **`yauzl` `test/success/` & `test/failure/`**,
   - **`zip-rs` `tests/data/` & `minizip-ng` `test/`** (including Deflate64,
     BZip2, LZMA, Zstd Method 93, WinZip AES-128/192/256, symlinks, malformed
     headers),
   - **Facebook `zstd` golden / decodecorpus vectors** (RFC 8878 valid &
     malformed frames),
   - **Snyk `zip-slip-vulnerability`** archives (verified 100% rejected by
     `ZipFs.extractToDir` with zero files written outside `destDir`).
3. **Live Bidirectional 8-Engine Differential Oracles (all pre-installed):**
   - **Info-ZIP `zip` 3.0 / `unzip` 6.00 / `zipinfo`:** Store, Deflate, BZip2
     (`zip -Z bzip2`), Traditional ZipCrypto (`zip -P`), symlinks (`zip -y`),
     Unix permissions, `0x5455`/`0x7875`, UTF-8, comments, plus `unzip -t` on
     every Rune-created, Rune-streamed, and Rune-`ZipEditor`-updated archive.
   - **Python 3.12 `zipfile`:** `ZIP_STORED`, `ZIP_DEFLATED`, `ZIP_BZIP2`,
     **`ZIP_LZMA` (Method 14)**, `ZIP64`, Traditional encryption, Data
     Descriptors, CP437/UTF-8, bidirectional read/write/update.
   - **Go 1.22 `archive/zip`:** Store, Deflate, ZIP64, Data Descriptors, UTF-8,
     Extended & NTFS timestamps, Unix modes, bidirectional verification.
   - **OpenJDK 21 `java.util.zip` & `jar`:** `ZipFile`, strict sequential
     `ZipInputStream`, `ZipOutputStream`, JAR `0xCAFE`, bidirectional verification.
   - **Perl `Archive::Zip` 1.68:** Store, Deflate, comments, Unix/DOS attrs,
     bidirectional verification.
   - **C `bzip2` 1.0.8 / `libbz2` & `zlib`:** low-level bidirectional parity on
     `DeflateStream` and `Bzip2` across block sizes `1..9`, multi-stream, and
     boundary lengths.
   - **C `xz` 5.4.5 / `liblzma` & Python `lzma`:** low-level bidirectional
     parity on `Lzma` (`FORMAT_ALONE`, `FORMAT_RAW`, and ZIP Method 14 with
     both EOPM and known-size termination).
   - **C `zstd` 1.5.5 CLI & `libzstd`:** low-level bidirectional parity on
     `Zstd` across levels `1..19`, `--no-check`, multi-frame, skippable frames,
     and ZIP Method 93 compressed entry payloads!

### 3. 16 MiB Fixed-Heap Bomb Proof (`zip/@bomb-bound`) & Benchmarks (`M13`)

- `tests/runner/zip-bomb-bound.sml` runs under `--heap-size 16777216` (16 MiB)
  and asserts clean `ZipError` / `CompressError` rejection across **14
  adversarial classes**:
  1. Fifield non-recursive 32-bit overlapping zip bomb (`overlap.zip`/`zbsm`
     construction: 1 kernel shared by hundreds of overlapping LFH/CD entries),
  2. Fifield non-recursive ZIP64 overlapping zip bomb (`zbxl` construction),
  3. High-ratio DEFLATE zero-run bomb (compressed < 32 KiB -> 64 MiB),
  4. High-ratio BZip2 zero-run bomb (compressed < 4 KiB -> 64 MiB),
  5. High-ratio LZMA zero-run bomb & crafted 2 GiB LZMA `dictSize` OOM header
     (`"OUTPUT-LIMIT"` and `"LZMA-DICT-LIMIT"`),
  6. High-ratio Zstd RLE/FSE-sequence bomb & crafted 2 GiB Zstd window header
     (`"OUTPUT-LIMIT"` and `"ZSTD-WINDOW-LIMIT"`),
  7. 100,000-entry Central Directory metadata flood (`EntryLimitExceeded`),
  8. Fake `PK\005\006` signature embedded inside an archive comment,
  9. ZipDiff Local-vs-Central filename & CRC-32 mismatch,
  10. ZipDiff duplicate entry names under `strictLimits` / `iso21320Limits`,
  11. Zip-Slip path traversal (`../../evil`, `a\..\b`, `C:/evil`, `/abs`, NUL),
  12. Two-entry symlink-jail escape (`dir -> /tmp`, `dir/pwn`),
  13. Truncated / malformed ZIP64 extra field & out-of-bounds local offset,
  14. Oversized extra-field & comment DoS.
- `tests/lib/zip/bench.sml`: deterministic `-O2 --count` benchmark covering
  `DeflateStream`, `Bzip2` SA-IS, `Lzma`, and `Zstd` compress/decompress,
  1,000-entry ZIP creation, random-access open + single-entry lookup/extract,
  `ZipStream` streaming read/write, and `ZipEditor` 1-file surgical update on a
  100-entry archive (measuring raw-copy speedup vs full recompression).

### 4. Standalone `RuneOnly` Examples & Documentation (`M14`)

Three standalone `RuneOnly` examples under `examples/zip/` registered in
`tests/runner/exampleprojects.sml`:
1. `examples/zip/inspect_and_extract.{build,sml}`: opens a ZIP archive, prints
   its `Pretty.doc` listing, runs `Zip.validate` (including ISO/IEC 21320-1),
   and safely extracts with `ZipFs.extractToDir`.
2. `examples/zip/stream_and_reproducible.{build,sml}`: builds a deterministic
   reproducible archive via `ZipStream` (mixing Store, Deflate, BZip2, LZMA,
   Zstd, and WinZip AES-256) and verifies it via pull streaming.
3. `examples/zip/surgical_updater.{build,sml}`: opens an archive with
   `ZipEditor`, renames one file, updates metadata on another, replaces a
   config file, removes a temp entry, appends a README, inspects `plan`, and
   commits atomically while asserting untouched compressed bytes are bit-for-bit
   identical.

Wiring checklist for `M14`:
- `lib/compress/library.build` & `lib/compress/README.md` (updated exports & summary)
- `lib/encoding/{encoding_sig,encoding}.sml` & `lib/xdm/xdm_serialize.sml` (`Cp437`)
- `lib/zip/{library.build,README.md,*.sml}` (7 sealed public modules)
- `Makefile` (`REPL_LIBS`, `docs_lib`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`, `lint-docs`, `bin/rune-external`)
- `AGENTS.md` (add `lib/zip` and `examples/zip/` to the `RuneOnly` policy list)
- `tests/runner/{tools,exampleprojects,external-main,zipconf,zip-bomb-bound}.sml`
- `make docs && make check-docs` (generates `docs/lib/zip/`, updates
  `docs/lib/compress/`, `docs/lib/encoding/`, and `docs/lib/README.md`)
- Regression run on `lib/compress/*`, `lib/encoding/*`, `lib/zip/*`,
  `lib/examples/zip/*`, `examples/inventory`, and downstream `lib/{png,tiff,opentype,svg,pdf,xdm}/*`.

---

## At the close

All milestones `M0`-`M14` were implemented and verified on 2026-12-12:

- **`lib/compress` upgrades (`M1`-`M4`, Tier B `Ordinary`, `requires binary collections end` -- zero new dependencies):**
  - `Crc32`: added `updateArraySlice`, `computeSlice`, and `combine` (GF(2) matrix squaring over `IntInf.int`).
  - `DeflateStream :> DEFLATE_STREAM`: constant-memory 32/64 KiB circular sliding-window streaming RFC 1951 `inflater`/`deflater` (1-byte chunk invariance, exact `consumed` byte boundary for Data Descriptors, opt-in Deflate64 Method 9 decode).
  - `Bzip2 :> BZIP2`: standalone `.bz2` multi-stream & ZIP Method 12 encoder/decoder with worst-case `O(N)` SA-IS BWT, multi-table Huffman, MSB-first block/stream CRC-32, and RLE1 bomb caps.
  - `Lzma :> LZMA`: pure-SML LZMA1 range-coding engine for raw LZMA1, standalone `.lzma` (`LZMA_Alone`), and ZIP Method 14 (both bit-1 EOPM and known-size termination) with pre-allocation `maxDictSize` (`"LZMA-DICT-LIMIT"`) and `maxOutput` bomb guards.
  - `Zstd :> ZSTD`: full pure-SML RFC 8878 `.zst` (single/multi-frame + skippable frames) & ZIP Method 93 encoder/decoder with FSE/tANS, 1/4-stream canonical Huffman & treeless literals, repeat offsets, internal 64-bit `XXH64`, and pre-allocation `maxWindowBytes` (`"ZSTD-WINDOW-LIMIT"`) + `maxOutput` bomb guards.
- **`lib/encoding` (`M5`, Tier B `Ordinary`):**
  - Added `Encoding.Cp437` (`IBM437` official Unicode `CP437.TXT` table + IANA aliases) and the 3-line arm in `lib/xdm/xdm_serialize.sml`.
- **`lib/zip` (`M6`-`M11`, `RuneOnly`, `Area: Compression`, 7 sealed modules):**
  - Implemented `ZipSource`, `ZipFormat`, `ZipCrypto` (Traditional ZipCrypto + WinZip AE-1/AE-2 AES-128/192/256-CTR over `lib/digest`'s `HmacFn` + `ConstantTime.equal` with zero `.plan` churn), `Zip` (all 6 built-in methods + pluggable `codec`, ZIP64, SFX prefix, ISO/IEC 21320-1:2015, `O(N log N)` overlap detection, CVE-2024-24789 truncated-comment defense, Local/Central ZipDiff checks, `reproducible` builds, `Pretty.doc` listing), `ZipStream` (streaming writer/pull-reader with Data Descriptors & `copyRawEntry`), `ZipEditor` (zero-recompression surgical lossless updating preserving opaque unknown compression methods, crash-atomic `commitAtomic`, and fast `O(delta + CD)` `appendToFile`), and `ZipFs` (Zip-Slip & symlink-jail-proof extract + deterministic sorted `packDir`).
- **Verification (`M12`-`M14`):**
  - **`bin/rune-external zipconf`: `8 / 8 PASS`** (**`2 / 2 PASS`** `--no-oracle`):
    - `go-testdata`: **`32 / 32` official Go 1.22 `archive/zip/testdata` fixtures PASS** (100% parity with Go `archive/zip`, including `comment-truncated.zip` CVE-2024-24789, `test-prefix.zip`, `test-badbase.zip`, `test-baddirsz.zip`, `go-no-datadesc-sig.zip`, all 8 archiver timestamp fixtures, all 5 UTF-8 archiver fixtures incl. macOS `utf8-osx.zip`, and `zip64`/`zip64-2`).
    - `offline-rfc-and-security`: **`6 / 6` PASS**.
    - Live bidirectional differential oracles: **Info-ZIP `zip` 3.0 / `unzip` 6.00 / `zipinfo`** (`6 / 6`), **Python 3.12 `zipfile`** (`10 / 10` incl. Store, Deflate, BZip2, LZMA Method 14, ZIP64, ZipCrypto), **Go 1.22 `archive/zip`** (`4 / 4`), **OpenJDK 21 `java.util.zip`** (`4 / 4`), **Perl `Archive::Zip` 1.68** (`2 / 2`), and **C `bzip2` 1.0.8 / `xz` 5.4.5 / `zstd` 1.5.5 (`-1`/`-19` & ZIP Method 93)** (`8 / 8`).
  - **`bin/rune-test run 'lib/compress/*' 'lib/encoding/*' 'lib/zip/*' 'lib/examples/zip/*' 'examples/inventory'`: `36 / 36 PASS`** (including 16 MiB fixed-heap `zip/@bomb-bound` rejecting all **14 / 14** adversarial classes, all 3 standalone `RuneOnly` examples under `examples/zip/`, and `tests/lib/zip/bench.sml` at `44,958,881` `-O2 --count` instructions).
  - **`make docs && make check-docs`:** **`43`** generated pages in `docs/lib/zip/`, **`52`** updated pages in `docs/lib/compress/`, **`23`** updated pages in `docs/lib/encoding/`, updated `docs/lib/README.md` (`Area: Compression`), and **`12 / 12 PASS`** on `docs-consistency`.
  - Zero modifications to `lib/unicode`, `lib/digest`, `lib/calendar`, `lib/compiler`, compiler `.plan` files, host builds, or `tests/runner/libhosts.sml`.

