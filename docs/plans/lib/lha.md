# Roadmap: LHA / LHarc Archive Library (`lib/lha`), `lib/compress` (`Crc16`, Shared `LzhHuff` Refactor, `Lzh`), and `lib/encoding` (`ShiftJis`)

**Status:** Complete (`M0`-`M11` implemented and verified, 2026-12-12; see `## At the close`).

Rune now has a pure Standard ML '97 compression and multi-format archive stack:
portable binary codecs and bounded byte buffers
([lib/binary](../../../lib/binary/README.md)), persistent maps/sets and sorts
([lib/collections](../../../lib/collections/README.md)), IEEE 802.3 CRC-32,
Adler-32, DEFLATE/Deflate64, ZLIB, GZIP, BZip2, LZMA1, Zstandard, ARJ Methods
1-4 (`ArjLz`), PackBits, LZW, CCITT, and row predictors
([lib/compress](../../../lib/compress/README.md)), strict UTF-8 and ASCII
utilities ([lib/unicode](../../../lib/unicode/README.md)), character encodings
including `Cp437` and `Windows1252`
([lib/encoding](../../../lib/encoding/README.md)), exact calendar/UTC
timestamps ([lib/calendar](../../../lib/calendar/README.md)), Wadler-Lindig
pretty printing ([lib/pretty](../../../lib/pretty/README.md)), the shared
archive foundation ([lib/archive](../../../lib/archive/README.md): `ArchiveIo`,
`ArchivePath`, `ArchiveTime`, `ArchiveFs`), `lib/zip` ([zip.md](zip.md)), and
`lib/arj` ([arj.md](arj.md)).

However, Rune currently has **no LHA / LHarc / LArc / PMarc compression
codecs**, **no CRC-16 module in `lib/compress`**, **no Shift_JIS (`CP932`)
codec in `lib/encoding`**, and **no `lib/lha` archive library**:

- `lib/compress` has `ArjLz` (whose Methods 1-3 use the exact same 3-tree
  MSB-first canonical Huffman + LZSS family as LHA `-lh4-`..`-lh7-` and
  `-lhx-`), yet currently keeps that 3-tree Huffman + LZSS core private to
  `arj_lz.sml` and has no public `Lzh` codec (missing `-lh1-`, `-lh4-`,
  `-lh5-`, `-lh6-`, `-lh7-`, `-lhx-`, `-lk7-`, `-lzs-`, `-lz5-`, `-pm2-`) and
  no `Crc16` module (while `lib/arj/arj_protect.sml` carries a private copy of
  the CRC-16-CCITT table).
- `lib/encoding` covers Western legacy encodings (`Iso8859_1`, `Iso8859_15`,
  `Windows1252`, `MacRoman`, `Cp437`), but lacks **Shift_JIS (`CP932`)**, the
  historically dominant encoding of Japanese `.lzh`/`.lha` archives (where
  kanji trail bytes `0x5C` collide with MS-DOS `\` path separators unless
  decoded as Shift_JIS *before* separator normalization).
- Programs handling `.lzh`, `.lha`, `.pma`, Amiga/PC-98/MS-DOS/Unix/Windows
  LHA distributions, self-extracting LHA archives, or historical Japanese
  archives cannot read, validate, stream, create, extract, or surgically update
  LHA files in pure Standard ML.

This roadmap specifies **exactly what goes under `lib/compress` (including
clean refactoring of `ArjLz` and `ArjProtect`), what goes under `lib/encoding`,
how `lib/archive` is reused with zero duplication, and what goes under
`lib/lha`**, with zero compiler `.plan` churn and full verification against
well-known LHA test suites (`lhasa`, `libarchive`) and live reference
implementations (`lhasa`, `jlha`, `bsdtar`/`libarchive`, `7-Zip`, `unar`,
`lha`):

- **Four-Part Architectural Split & Refactoring (`D1`-`D4`):**
  1. **Inside `lib/compress` (Tier B `Ordinary`, `requires binary collections end`
     -- zero new dependencies, 100% backward compatible):**
     - **`Crc16 :> CRC16`** (`crc16_sig.sml`, `crc16.sml`): table-driven
       incremental, slice, mutable-array-slice, and whole-buffer codecs for
       **CRC-16-IBM / ARC** (`0xA001` reflected, init `0x0000`, Check =
       `0xBB3D` -- used by LHA/LHarc/LArc/PMarc file payloads and Level 1/2/3
       `0x00` common header CRCs) AND **CRC-16-CCITT** (`0x1021` MSB-first --
       allowing `lib/arj/arj_protect.sml` to delegate its duplicate CRC-16
       table directly to `Crc16`!).
     - **Internal Shared Core `LzhHuff` (`lzh_huff.sml`, refactoring `ArjLz`):**
       factors the ~600 LOC MSB-first 3-tree canonical Huffman + LZSS streaming
       engine out of `lib/compress/arj_lz.sml` into a clean parameterized
       internal helper (exact analog of `deflate_huff.sml` shared by `Deflate`
       and `DeflateStream`), parameterized by `(windowSize, ringSize,
       offsetBits, np, initialFill, zeroBlockIs65536, strictDistances,
       lharkMode)` -- shared with zero duplication by both `ArjLz` (Methods
       1-3) and `Lzh` (`-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`, `-lhx-`, `-lk7-`).
     - **`Lzh :> LZH`** (`lzh_classic.sml`, `lzh_sig.sml`, `lzh.sml`): pure
       byte-stream whole-buffer and constant-memory streaming (`inflater` /
       `deflater`, 1-byte chunk invariance, output bomb caps) codecs covering:
       - **Full encode + decode:** `-lh4-` (4 KiB), `-lh5-` (8 KiB, universal
         LHA default), `-lh6-` (32 KiB), `-lh7-` (64 KiB), `-lhx-` (UNLHA32
         512 KiB), `-lh1-` (classic 1989 LHarc 1.x 4 KiB LZSS + 314-symbol
         dynamic/adaptive Huffman), `-lzs-` (LArc 2 KiB LZSS), and `-lz5-`
         (LArc 3.x 4 KiB LZSS with iconic LArc history pre-fill).
       - **Full bounded decode:** `-pm2-` (MSX PMarc2 8 KiB LZSS + dynamic
         history linked list + periodic tree rebuilds, including the
         GHSA-j2m3-h278-rrg9 `num_codes <= 29` fix) and `-lk7-` (DOS LHARK
         variant of `-lh7-`).
  2. **Inside `lib/encoding` (Tier B `Ordinary`, `requires unicode end`):**
     - Add **`Encoding.ShiftJis`** (WHATWG Encoding Standard Shift_JIS / CP932
       with exact JIS X 0208 + half-width katakana `0xA1..0xDF` via demand-
       loaded `shift_jis_data.sml`, streaming & whole-buffer `Strict`/`Replace`
       decoding, strict encoding, and IANA aliases `"shift_jis"`, `"sjis"`,
       `"cp932"`, `"windows-31j"`, `"ms_kanji"`), plus the 3-line arm in
       `lib/xdm/xdm_serialize.sml`. Eliminates the notorious Shift_JIS trail-
       byte `0x5C` (`\`) corruption bug in Japanese `.lzh` archives!
  3. **Direct Zero-Duplication Reuse of `lib/archive` (+ `ArjProtect` CRC-16 Cleanup):**
     - `lib/lha` directly reuses ALL four modules of `lib/archive`
       (`ArchiveIo`, `ArchivePath`, `ArchiveTime` -- MS-DOS 32-bit for Level
       0/1, Unix 32-bit for Level 2/3 & `0x54`, Windows FILETIME 64-bit for
       `0x41` -- and `ArchiveFs`), with zero duplicated I/O, timestamp,
       Zip-Slip, symlink-jail, or atomic-commit code!
     - `lib/arj/arj_protect.sml` replaces its private 256-entry `crc16Tab`
       with `Crc16.ccittUpdateArraySlice` from `lib/compress`.
  4. **Dedicated `lib/lha` (`RuneOnly`, `Area: Compression`,
     `requires binary collections unicode encoding calendar compress pretty archive end`):**
     five crisp, sealed, demand-loaded modules covering reading, validation,
     streaming, creation, surgical lossless updating, and safe filesystem I/O:
     - **`LhaFormat :> LHA_FORMAT`**: complete Level 0, Level 1 (incl.
       skip-size arithmetic!), Level 2 (incl. OS-9/68k off-by-2 quirk), and
       Level 3 (32-bit header & extended-header lengths) header codecs; all 16
       method IDs (`-lh0-`..`-lh7-`, `-lhx-`, `-lk7-`, `-lhd-`, `-lzs-`,
       `-lz4-`, `-lz5-`, `-pm0-`, `-pm2-`, `UnknownMethod`); all OS IDs (`'M'`,
       `'U'`, `'w'`, `'W'`, `'a'`, `'2'`, `'9'`, `'K'`, `'H'`, `'m'`, `'C'`,
       etc.); structured extended headers (`0x00` common CRC-16, `0x01`
       filename, `0x02` `0xFF`-delimited path, `0x39` multi-disc, `0x3F`
       comment, `0x40` DOS attrs, `0x41` Windows FILETIME `ctime`/`mtime`/
       `atime`, `0x42` 64-bit file sizes, `0x46` codepage, `0x50` Unix perms,
       `0x51` Unix GID/UID, `0x52` group, `0x53` user, `0x54` Unix mtime,
       `0xCC` OS-9 perms, lossless `ExtUnknown`); Level-0 Unix (12 B) & OS-9
       (22 B) extended areas; Unix `-lhd-` `S_IFLNK` `link|target` symlinks;
       and Shift_JIS-safe path decoding + `ArchivePath` hygiene.
     - **`Lha :> LHA`**: safe-by-default O(entries) header-skipping random-
       access reader, SFX stub scan (verifying method tag + level + checksum /
       common CRC-16 + payload bounds), trailing zero/junk handling,
       `defaultLimits`/`strictLimits`/`lenientLimits`, `validate`/`verifyAll`,
       `Pretty.doc` `lha lv` listing, payload reading/streaming with CRC-16-IBM
       verification, and one-shot creation (`createBytes`, `createFile`,
       configurable `Level0`..`Level3`, auto-`0x42` 64-bit promotion,
       `fallbackToStore`, and `reproducibleWriteOptions`).
     - **`LhaStream :> LHA_STREAM`**: constant-memory streaming writer
       (seek-backpatch on seekable sinks, bounded single-entry buffer on pipes,
       `copyRawEntry`/`copyRawEntryWith`) and 1-byte-chunk-invariant pull
       reader (`nextEntry`, `readChunk`, `readAll`, `skipEntry`,
       `finishReader`).
     - **`LhaEditor :> LHA_EDITOR`**: declarative transactional surgical
       lossless updater (`add*`, `replace*`, `updateBytes`, `freshenBytes`,
       `remove*`, `rename`, `stripPaths`, `setMetadata`, `convertHeaderLevel`
       upgrading/downgrading Level 0/1/2/3 **with zero payload recompression**,
       `setPrefix`, `plan`), crash-atomic `commitAtomic` (via
       `ArchiveIo.withAtomicFile`), and fast $O(\Delta)$ `appendToFile`
       directly over the trailing `0x00` EOA terminator.
     - **`LhaFs :> LHA_FS`**: Zip-Slip-proof and symlink-jail-proof directory
       extraction (`extractToDir`, `extractFileToDir`, handling `-lhd-`
       directories and `S_IFLNK` symlinks safely) and deterministic sorted
       packing (`packDir`, `packPaths`) over `ArchiveFs`.
  5. **Zero churn to compiler or host plans:** zero changes to Tier-A
     libraries (`binary`, `collections`, `unicode`, `digest`, `random`,
     `pretty`), `lib/calendar`, `lib/compiler`, any `.plan` file, or
     [libhosts.sml](../../../tests/runner/libhosts.sml).
- **Four-Layer Conformance, Multi-Engine Differential & Security Verification
  Bar (`M10`-`M12`):**
  1. **Embedded Offline Suites & QuickCheck Laws (`tests/lib/{compress,encoding,lha}/`):**
     unit and property tests covering `Crc16`, refactored `LzhHuff` + `ArjLz`
     regression, all 10 `Lzh` codecs (1-byte chunk invariance, `0x20` space
     pre-fill, LArc `-lz5-` pre-fill, `-lh1-` tree reconstruction past 32 KiB,
     `-pm2-` tree rebuilds & GHSA-j2m3-h278-rrg9 guard), `Encoding.ShiftJis`
     (incl. `0x5C` kanji trail bytes & WHATWG JIS X 0208 vectors), all 4 LHA
     header levels, extended headers, symlinks, surgical updates, and
     QuickCheck model-equivalence laws.
  2. **Well-Known Conformance Corpora & Live 5-Engine Differential Harness
     (`bin/rune-external lhaconf`):**
     - **Embedded `libarchive` & `lhasa` Golden Wire Corpus (`--no-oracle`):**
       official `libarchive` Level 0/1/2/3, `-lh0-`/`-lh5-`/`-lh6-`/`-lh7-`,
       symlink, UID/GID `1001:1001`, 26-leading-space pre-fill, and trailing-
       junk fixtures; authentic classic `-lh1-`, `-lzs-`, `-lz5-`, `-pm2-`,
       Level-0 Unix extended area, Shift_JIS `0x5C` filename, and SFX decoy
       vectors.
     - **External Public Corpora (auto-discovered via CLI/env):** Simon
       Howard's **`fragglet/lhasa` `test/archives/`** (50+ real-world DOS,
       Amiga, OS/2, Mac, Atari, OS-9, Windows, Unix, and MSX archives) and
       **`libarchive` `libarchive/test/test_read_format_lha*.uu`**!
     - **Live Multi-Engine Differential Oracles (auto-detected, optional
       `--require-oracles`):**
       - **`lhasa` `0.4.0`** (independent ISC C reference decoder),
       - **`jlha-utils` `0.1.6`** (`jlha` bidirectional Java encoder/decoder),
       - **`libarchive` `bsdtar` `3.7.2`** (independent C `libarchive` reader),
       - **`7-Zip` `23.01` (`7zz`/`7z`)** (independent C++ decoder),
       - **`The Unarchiver / XADMaster` (`unar`/`lsar` `1.10+`)** (independent
         Objective-C decoder incl. Shift_JIS),
       - Optional Unix **`lha` 1.14i** (bidirectional when installed).
  3. **16 MiB Fixed-Heap Bomb Proof (`lha/@bomb-bound`) & `-O2 --count`
     Benchmarks (`tests/lib/lha/bench.sml`):**
     rejects 14 adversarial LHA and `Lzh` attack classes inside a hard 16 MiB
     VM heap, plus deterministic instruction/allocation baselines.
  4. **Three Standalone `RuneOnly` Examples, `runedoc` & Full Regression:**
     including a cross-library `lib/lha` <-> `lib/zip` / `lib/arj` repacker
     over shared `lib/archive`, full `make docs && make check-docs`, and zero
     regressions across `compress`, `encoding`, `archive`, `zip`, `arj`, `lha`,
     and downstream `compress`/`encoding` consumers (`xdm`, `png`, `tiff`,
     `svg`, `pdf`).

Written on 2026-12-12 against `adc8ae9106`.

What it rests on:

- **Codebase audit:** `lib/compress/*` (incl. `arj_lz.sml` and `deflate_huff.sml`),
  `lib/encoding/{library.build,encoding_sig.sml,encoding.sml}`,
  `lib/xdm/xdm_serialize.sml`, `lib/archive/*`, `lib/zip/*`, `lib/arj/*` (incl.
  `arj_protect.sml`'s `crc16Tab`), `docs/plans/lib/{zip,arj,lib-refactor1}.md`,
  `Makefile`, `AGENTS.md`, `docs/lib/README.md`, and
  `tests/runner/{tools,exampleprojects,external-main,arjconf}.sml`.
- **Authoritative LHA / LHarc specifications & reference sources:** Haruyasu
  Yoshizaki's `lhx.doc` & Masaru Oki / Koji Arai's `jca02266/lha`
  `header.doc.md`, Simon Howard's `fragglet/lhasa` (`lha_file_header.c`,
  `ext_header.c`, `crc16.c`, `lh_new_decoder.c`, `lhx_decoder.c`,
  `lh1_decoder.c`, `lzs_decoder.c`, `lz5_decoder.c`, `pm2_decoder.c`,
  `lha_basic_reader.c`, `test/Makefile.am`), `libarchive`
  (`test_read_format_lha.c`), and the WHATWG Encoding Standard (Shift_JIS /
  `index-jis0208.txt`).
- **Host package availability check:** Verified Ubuntu `noble/universe`
  candidates `lhasa` `0.4.0-1build1`, `jlha-utils` `0.1.6-5`,
  `libarchive-tools` `3.7.2-2ubuntu0.9`, `7zip` `23.01+dfsg-11`, and `unar`
  `1.10.7+ds1+really1.10.1-3build1` (see `D11` for oracle auto-detection and
  `--no-oracle` / `--require-oracles` policy).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`lha.md`: `lib/compress` vs `lib/encoding` vs `lib/archive` vs `lib/lha` placement & `ArjLz`/`ArjProtect` refactor analysis, `D1`-`D11`, explicit non-goals, complete SML '97 signatures, verification plan) | `adc8ae9106` | planned |
| M1 | `lib/compress` `Crc16 :> CRC16` (CRC-16-IBM/ARC `0xA001` & CRC-16-CCITT `0x1021`) + refactor `lib/arj/arj_protect.sml` to delegate its duplicate CRC-16 table to `Crc16` | M0 | planned |
| M2 | Refactor `lib/compress` `ArjLz` 3-tree MSB-first canonical Huffman + LZSS core into shared internal `LzhHuff` (`lzh_huff.sml`) + implement `Lzh :> LZH` (`-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`, `-lhx-`, `-lk7-`, `-lh1-`, `-lzs-`, `-lz5-`, `-pm2-`, streaming & whole-buffer with bomb guards); verify 100% green on `ArjLz` & `lib/arj/*` | M0 | planned |
| M3 | `lib/encoding` `ShiftJis` addition (WHATWG Shift_JIS / CP932 with demand-loaded `shift_jis_data.sml`, streaming & whole-buffer `Strict`/`Replace`, IANA aliases, 3-line arm in `lib/xdm/xdm_serialize.sml`, `tests/lib/encoding` coverage) | M0 | planned |
| M4 | `lib/lha` wire format (`LhaFormat :> LHA_FORMAT`): Levels 0, 1 (skip-size), 2 (incl. OS-9/68k quirk), and 3 (32-bit lengths); all 16 method IDs & OS IDs; 15 structured extended headers (`0x00`..`0xCC` + `ExtUnknown`); Level-0 Unix & OS-9 extended areas; `-lhd-` `S_IFLNK` `link|target` symlinks; Shift_JIS-safe decoding + `ArchivePath` & `ArchiveTime` bridges | M1, M3 | planned |
| M5 | `lib/lha` core reader, validator & one-shot builder (`Lha :> LHA`): O(entries) header-skipping index, SFX stub scan, trailing zero/junk handling, `defaultLimits`/`strictLimits`/`lenientLimits`, `validate`/`verifyAll`, `Pretty.doc` `lha lv` listing, all 10 compression codecs + CRC-16-IBM checks, `createBytes`/`createFile` (`Level0`..`Level3`, auto-`0x42` 64-bit, `fallbackToStore`, `reproducible`) | M1, M2, M4 | planned |
| M6 | `lib/lha` constant-memory streaming (`LhaStream :> LHA_STREAM`): streaming writer (seek-backpatch on seekable sinks, bounded single-entry pipe buffer, `copyRawEntry`/`copyRawEntryWith`) & 1-byte-chunk-invariant pull reader (`nextEntry`/`readChunk`/`readAll`/`skipEntry`/`finishReader`) | M5 | planned |
| M7 | `lib/lha` surgical lossless updater (`LhaEditor :> LHA_EDITOR`): declarative transactional edits (`add*`, `replace*`, `updateBytes`, `freshenBytes`, `remove*`, `rename`, `stripPaths`, `setMetadata`, zero-recompression `convertHeaderLevel`, `setPrefix`, `plan`), crash-atomic `commitAtomic` (`ArchiveIo.withAtomicFile`), and O(delta) `appendToFile` over trailing `0x00` EOA | M6 | planned |
| M8 | `lib/lha` safe filesystem bridge (`LhaFs :> LHA_FS`): Zip-Slip & symlink-jail-proof `extractToDir`/`extractFileToDir` (handling `-lhd-` dirs & `S_IFLNK` symlinks safely) and deterministic sorted `packDir`/`packPaths` over `ArchiveFs` | M6 | planned |
| M9 | Embedded offline unit & QuickCheck suites (`tests/lib/compress/{crc16,lzh}.sml`, `tests/lib/encoding/{suite,props}.sml`, `tests/lib/lha/{format,core,stream_editor_fs,classic_codecs,props}.sml`) | M1, M2, M3, M7, M8 | planned |
| M10 | External conformance & live 5-engine differential harness (`bin/rune-external lhaconf`: embedded `libarchive` & `lhasa` golden corpus, optional `--lhasa-dir`/`--libarchive-dir`, live `lhasa` 0.4.0 + `jlha` + `bsdtar`/`libarchive` + `7-Zip` + `unar`/`lsar` + optional `lha`, `--no-oracle` & `--require-oracles`), 16 MiB fixed-heap `lha/@bomb-bound` (14 classes), and `-O2 --count` benchmarks (`tests/lib/lha/bench.sml`) | M9 | planned |
| M11 | Wiring, 3 `RuneOnly` examples (`examples/lha/*` incl. `lib/lha` <-> `lib/zip` / `lib/arj` repacker over `lib/archive`), `Makefile`, `AGENTS.md`, `tests/runner/{tools,exampleprojects,external-main}.sml`, `make docs && make check-docs`, and full regression across `compress`, `encoding`, `archive`, `zip`, `arj`, `lha`, and downstream consumers (`xdm`, `png`, `tiff`, `svg`, `pdf`) | M10 | planned |

Parallelism in the DAG (`M1`, `M2`, and `M3` are completely independent; after `M6`, `M7` and `M8` run in parallel):

```mermaid
flowchart TD
  M0["M0: Roadmap & signatures"]
  M1["M1: lib/compress Crc16 (+ArjProtect dedup)"]
  M2["M2: lib/compress LzhHuff refactor + Lzh (10 codecs)"]
  M3["M3: lib/encoding ShiftJis (+XdmSerialize arm)"]
  M4["M4: lib/lha LhaFormat (Levels 0-3, 15 ext hdrs, symlinks)"]
  M5["M5: lib/lha Lha (reader, SFX, validator, create)"]
  M6["M6: lib/lha LhaStream (streaming read/write + copyRaw)"]
  M7["M7: lib/lha LhaEditor (surgical lossless update + level convert)"]
  M8["M8: lib/lha LhaFs (safe extract & deterministic pack)"]
  M9["M9: Offline suites & QuickCheck laws"]
  M10["M10: lhaconf (lhasa/libarchive corpora + 5 engines), 16 MiB bomb proof & bench"]
  M11["M11: Wiring, 3 RuneOnly examples, runedoc & regressions"]

  M0 --> M1
  M0 --> M2
  M0 --> M3
  M1 --> M4
  M3 --> M4
  M1 --> M5
  M2 --> M5
  M4 --> M5
  M5 --> M6
  M6 --> M7
  M6 --> M8
  M1 --> M9
  M2 --> M9
  M3 --> M9
  M7 --> M9
  M8 --> M9
  M9 --> M10
  M10 --> M11
```

---

## Placement Analysis, Refactoring & Architectural Decisions (`D1`-`D11`)

### D1: What Goes Under `lib/compress` vs `lib/encoding` vs `lib/archive` vs `lib/lha`

Five repository boundaries were evaluated against Rune's dependency DAG,
portability tiers ([lib-refactor1.md](lib-refactor1.md) D2), and zero-duplication
policy ([lib-refactor1.md](lib-refactor1.md) D3):

| Component | Home | Verdict & Rationale |
|---|---|---|
| `Crc16` (CRC-16-IBM/ARC `0xA001` & CRC-16-CCITT `0x1021`), shared internal `LzhHuff` (refactored out of `ArjLz`), and `Lzh :> LZH` (`-lh1-`, `-lh4-`..`-lh7-`, `-lhx-`, `-lk7-`, `-lzs-`, `-lz5-`, `-pm2-`) | **`lib/compress`** | Pure byte-stream checksum and compression transforms over `Word8Vector` / `Word8VectorSlice`. Adds **zero new dependencies** (`requires binary collections end` stays unchanged), keeps `lib/compress` in Tier B (`Ordinary`, 0 `.plan` files), deduplicates ~600 LOC between `ArjLz` and `Lzh` AND removes the duplicate CRC-16 table from `lib/arj/arj_protect.sml`, and makes `Crc16` / `Lzh` reusable by future ARC/ZOO/BIOS/UEFI/serial tools. Under `annotate "demand"`, non-LHA callers never load `Lzh` or `Crc16`. |
| Shift_JIS (`CP932` / WHATWG JIS X 0208) character encoding | **`lib/encoding`** (`Encoding.ShiftJis` + demand-loaded `shift_jis_data.sml`) | `lib/encoding` owns all legacy charsets (`Iso8859_1`, `Iso8859_15`, `Windows1252`, `MacRoman`, `Cp437`) in Tier B (`Ordinary`, `requires unicode end`, 0 `.plan` files). Adding `ShiftJis` fixes the classic Japanese LHA `0x5C` trail-byte path-corruption bug cleanly and benefits `zip`, `arj`, `xml`, `sgml`, `ini`, and `xdm` (+1 small 3-line arm in `lib/xdm/xdm_serialize.sml`). |
| 64-bit random-access `source`/seekable `sink`/`withAtomicFile`, Zip-Slip/symlink-jail hygiene, DOS/Unix32/NTFS FILETIME timestamps, safe `mkdirsSafe`/POSIX modes/`walkDirSorted` | **Existing `lib/archive`** (zero edits needed!) | Already extracted in [arj.md](arj.md) M2! Every single LHA timestamp format (Level 0/1 DOS 32-bit, Level 2/3 & `0x54` Unix 32-bit, `0x41` Windows FILETIME 64-bit), I/O primitive, path check, and safe filesystem operation already exists in `lib/archive`. |
| LHA / LHarc container format (Levels 0-3, 15 extended header types, Level-0 Unix/OS-9 areas, `-lhd-` `S_IFLNK` symlinks, SFX scan, streaming, surgical lossless updating & header-level conversion, safe extraction/packing) | **`lib/lha`** (dedicated library, 5 sealed modules) | An LHA file is a multi-file container with OS metadata, encodings, timestamps, and filesystem semantics -- not a byte-stream codec. Keeping `lib/lha` beside `lib/zip` and `lib/arj` above `lib/compress` + `lib/archive` + `lib/encoding` keeps Tier-B `lib/compress` lean and gives Rune a uniform archive family. |

```mermaid
flowchart LR
  subgraph TierA["Tier A: 6-Host Portable (0 deps, untouched)"]
    bin["lib/binary"]
    col["lib/collections"]
    uni["lib/unicode"]
    prt["lib/pretty"]
  end

  subgraph TierB["Tier B: Ordinary (minimal additive extensions)"]
    enc["lib/encoding (+ShiftJis, demand-loaded)"]
    cmp["lib/compress (+Crc16, LzhHuff refactor, +Lzh)"]
    media["png, tiff, opentype, svg, pdf, xdm (+3-line arm)"]
  end

  subgraph TierC["Tier C: RuneOnly (Area: Compression)"]
    cal["lib/calendar (untouched)"]
    arc["lib/archive (reused untouched: ArchiveIo/Path/Time/Fs)"]
    zip["lib/zip (unchanged)"]
    arj["lib/arj (ArjProtect -> Crc16)"]
    lha["lib/lha (NEW: 5 sealed modules)"]
    fut["future: lib/tar, lib/cab, lib/7z, lib/cpio"]
  end

  bin --> cmp
  col --> cmp
  uni --> enc
  cmp --> media
  enc --> media
  bin --> arc
  col --> arc
  uni --> arc
  cal --> arc
  arc --> zip
  arc --> arj
  arc --> lha
  cmp --> zip
  cmp --> arj
  cmp --> lha
  enc --> zip
  enc --> arj
  enc --> lha
  prt --> lha
  arc -.-> fut
  cmp -.-> fut
```

**`Area:` classification:** `lib/lha/README.md` uses `<!-- Area: Compression -->`
and is listed directly after `--library-page arj` in `Makefile` `DOCS_OVERVIEW`,
grouping `compress`, `archive`, `zip`, `arj`, and `lha` cleanly under
`## Compression` in `docs/lib/README.md`.

### D2: `RuneOnly` Policy for `lib/lha` vs Tier-B `Ordinary` Preservation for `lib/compress` & `lib/encoding`

- **`lib/lha` is explicitly `RuneOnly`** (added to the `RuneOnly` policy list in
  [AGENTS.md](../../../AGENTS.md), matching `archive`, `zip`, `arj`, `calendar`,
  `yaml`, `toml`, `markdown`, `asn1`, `ini`, `sgml`, and `idna`): Rune alone
  builds and tests `lib/lha` and `examples/lha/*` (`gate = RuneOnly` in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)), while
  `make test-lib-hosts`, compiler host builds, and `make check-cross` leave
  them out. [libhosts.sml](../../../tests/runner/libhosts.sml) stays untouched.
- **`lib/compress` and `lib/encoding` remain Tier B (`Ordinary`)** with zero
  new library dependencies, preserving `make check-cross` across all seven Rune
  compiler builds.
- **32-bit and big-endian Rune VM portability (`make test-portability`):**
  every module stays pure 7-bit ASCII Standard ML '97, zero `_prim`,
  deterministic, uses `IntInf.int` for all offsets, sizes (including 64-bit
  `0x42` file sizes > 4 GiB!), and totals, uses `Word32.word`/`Word8.word` for
  all bitwise CRC-16, Huffman, and LZSS arithmetic, and uses `Binary.*LE` /
  `ByteBuf.*LE` for endian-independent wire codecs.

### D3: Refactoring `lib/compress` (`LzhHuff` + `Crc16`) and `lib/arj` (`ArjProtect`)

1. **`LzhHuff` (`lib/compress/lzh_huff.sml`, internal helper):**
   - Extracts the MSB-first bit reader/writer, canonical 16-bit Huffman
     `makeHuffTable` / `makeHuffCode` (`make_len` Kraft-sum limiting), and
     block-adaptive 3-tree LZSS streaming `inflater` / `deflater` out of
     `lib/compress/arj_lz.sml` into a single parameterized module shared by
     both `ArjLz` and `Lzh`!
   - Key behavioral parameters cleanly distinguished:
     - **ARJ Methods 1-3:** `windowSize = 26624 / 32750 / 65536`, `offsetBits =
       5`, `np = 17`, `initialFill = 0w0`, `zeroBlockIs65536 = true`,
       `strictDistances = true` (default).
     - **LHA `-lh4-`:** `windowSize = 4096`, `ringSize = 8192`, `offsetBits = 4`,
       `np = 14`, `initialFill = 0wx20` (ASCII space!), `zeroBlockIs65536 =
       false`, `strictDistances = false`.
     - **LHA `-lh5-`:** `windowSize = 8192`, `ringSize = 16384`, `offsetBits =
       4`, `np = 14`, `initialFill = 0wx20`.
     - **LHA `-lh6-`:** `windowSize = 32768`, `ringSize = 65536`, `offsetBits =
       5`, `np = 16`, `initialFill = 0wx20`.
     - **LHA `-lh7-`:** `windowSize = 65536`, `ringSize = 131072`, `offsetBits =
       5`, `np = 17`, `initialFill = 0wx20`.
     - **LHA `-lhx-` (UNLHA32):** `windowSize = 524288`, `ringSize = 1048576`,
       `offsetBits = 5`, `np = 20`, `initialFill = 0wx20`.
     - **LHARK `-lk7-` (decode):** `windowSize = 65536`, `nc = 289`, `np = 32`,
       `lharkMode = true` (variable-length copy counts up to 514 and LHARK
       extra-bit offset coding matching `lhasa/lib/lh_new_decoder.c`!).
   - **Critical space pre-fill invariant:** Unlike ARJ, LHA `-lh4-`..`-lh7-`
     and `-lh1-`/`-lzs-`/`-pm2-` initialize the sliding dictionary with `0x20`
     (ASCII space) bytes, and real-world archives (including `libarchive`'s
     `test_read_format_lha_*.lzh` with 26 leading spaces!) emit back-references
     at stream offset 0 into those pre-filled spaces! `Lzh` honors this
     faithfully on decode while emitting strictly in-stream matches on encode
     for maximum portability.
2. **`Crc16` (`lib/compress/crc16{_sig,}.sml`) & `ArjProtect` cleanup:**
   - Adds `Crc16 :> CRC16` to `lib/compress` providing both CRC-16-IBM/ARC
     (`0xA001` reflected, LHA/LHarc standard) and CRC-16-CCITT (`0x1021`
     MSB-first).
   - Refactors `lib/arj/arj_protect.sml` to call `Crc16.ccittUpdateArraySlice`
     and remove its private duplicate `crc16Tab` (verified against
     `tests/lib/arj/protect.sml` and `arjconf`).

### D4: Complete Classic & Modern LHA Codec Suite Inside `lib/compress` (`Lzh`)

Beside the `LzhHuff`-backed `-lh4-`/`-lh5-`/`-lh6-`/`-lh7-`/`-lhx-`/`-lk7-`
family, `lib/compress/lzh_classic.sml` (internal helper for `Lzh`) provides
compact, constant-memory streaming implementations of the four classic legacy
algorithms (verified line-for-line against `fragglet/lhasa`):

1. **`-lh1-` (Classic LHarc 1.x -- Encode & Decode):**
   - 4 KiB sliding window (`0x20`-filled), `NC = 314` (`0..255` literals +
     `256..313` match lengths `3..60`), adaptive/dynamic Huffman tree
     (`627` nodes maintained by frequency groups, halving & reconstructing when
     root frequency reaches `32,768`), and fixed 64-entry prefix table for the
     top 6 bits of 12-bit distances (`offset_fdist = [1, 3, 8, 12, 24, 16]` for
     lengths `3..8` bits) followed by 6 raw low bits!
2. **`-lzs-` (LArc 1.x/2.x -- Encode & Decode):**
   - 2 KiB ring buffer (`0x20`-filled, starting at `ringPos = 2048 - 17`),
     MSB-first bitstream: bit `1` + 8-bit literal, or bit `0` + 11-bit ring
     position + 4-bit length (`2..17`).
3. **`-lz5-` (LArc 3.x -- Encode & Decode):**
   - 4 KiB ring buffer starting at `ringPos = 4096 - 18`, pre-filled with the
     exact 4096-byte LArc dictionary (`13` copies of each byte `0..255`, then
     `0..255` ascending, `255..0` descending, `128` zeros, `110` spaces, `18`
     zeros). Byte-framed runs of 8 commands: 1 LSB-first bitmap byte (`1` =
     literal byte, `0` = 2-byte match `(posLo, ((posHi & 0xF) << 4) | (len - 3))`
     for lengths `3..18`).
4. **`-pm2-` (MSX PMarc2 -- Bounded Decode):**
   - 8 KiB ring buffer (`0x20`-filled), 256-entry move-to-front history linked
     list, variable-length history/copy tables, periodic tree rebuilds at
     0 / 1 KiB / 2 KiB / 4 KiB / every 4 KiB, and strict enforcement of
     `num_codes <= 29` (fixing GHSA-j2m3-h278-rrg9!).

### D5: `Encoding.ShiftJis` Addition to `lib/encoding`

- Implements the **WHATWG Encoding Standard Shift_JIS / CP932** byte codec
  inside `lib/encoding` (`encoding_sig.sml`, `encoding.sml`, plus demand-loaded
  `shift_jis_data.sml`):
  - Single-byte ASCII `0x00..0x7F` (strictly keeping `0x5C` as U+005C `\` and
    `0x7E` as U+007E `~` per WHATWG/CP932 for lossless filesystem path
    handling!).
  - Single-byte half-width Katakana `0xA1..0xDF` -> `U+FF61..U+FF9F`.
  - Lead bytes `0x81..0x9F` & `0xE0..0xFC` + trail bytes `0x40..0x7E` &
    `0x80..0xFC` mapped via the compact 8,836-entry WHATWG `index-jis0208`
    table (packed as a compact ASCII hex/base-91 table in `shift_jis_data.sml`,
    loaded only on demand!), plus CP932 IBM/NEC extension rows (`0xFA..0xFC`)
    and reverse Unicode -> Shift_JIS lookup for `encodeString`.
  - Streaming 1-byte chunk invariance (incomplete lead byte buffered cleanly in
    `Encoding.decoder` across chunks, identical to `Utf8`/`Utf16`).
  - `Strict` mode raises `EncodingError` on invalid lead/trail bytes (`0x80`,
    `0xA0`, `0xFD..0xFF`, truncated trail byte, unmapped pointer); `Replace`
    mode emits U+FFFD with WHATWG ASCII-byte prepend semantics!
  - IANA aliases: `"shift_jis"`, `"shift-jis"`, `"sjis"`, `"x-sjis"`,
    `"csshiftjis"`, `"ms_kanji"`, `"ms932"`, `"cp932"`, `"windows-31j"`.
  - Updates `lib/xdm/xdm_serialize.sml` with a 3-line `Encoding.ShiftJis` arm.

### D6: Complete LHA / LHarc Wire Format Coverage (`LhaFormat`)

Verified byte-for-byte against `header.doc.md`, `fragglet/lhasa`, and
`libarchive`:

1. **All Four Header Levels (0, 1, 2, 3):**
   - **Level 0 (`header[20] = 0x00`):** `headerLen` (`>= 22`, 1 B), `headerSum`
     (sum of `header[2 .. headerLen+1]` mod 256), 5-byte `methodId`, 4-byte
     `compressedSize`, 4-byte `uncompressedSize`, 4-byte MS-DOS `mtime`, 1-byte
     MS-DOS `attributes`, 1-byte `level = 0`, 1-byte `pathLen`, `pathLen` bytes
     of path (optionally carrying a NUL-separated comment inside the path
     field!), 2-byte `fileCrc16`, plus optional trailing extended area:
     - Unix Level-0 extended area (`>= 12` bytes starting with `'U'` `0x00`, or
       OS-9/68k `'K'` `0x00`): 4-byte Unix `mtime`, 2-byte `unixPerms`, 2-byte
       `uid`, 2-byte `gid`!
     - OS-9 Level-0 extended area (`>= 22` bytes starting with `'9'` and marker
       `0xCC` at offset 9): OS-9 permissions translated cleanly to POSIX mode!
   - **Level 1 (`header[20] = 0x01`):** `headerLen` (`>= 25`), `headerSum`,
     5-byte `methodId`, 4-byte **`skipSize` (= `compressedSize +
     totalExtHeaderBytes`!)**, 4-byte `uncompressedSize`, 4-byte MS-DOS
     `mtime`, 1-byte `0x20`, `level = 1`, `nameLen`, `name`, 2-byte
     `fileCrc16`, 1-byte `osId`, 2-byte `firstExtLen`, followed by chained
     extended headers (`[type: u8][data: extLen-3][nextExtLen: u16LE]`)
     subtracting each `extLen` from `skipSize` (guarding strictly against
     underflow `extLen > remainingSkip`!).
   - **Level 2 (`header[20] = 0x02`):** 2-byte LE `totalHeaderSize` (`>= 26`),
     5-byte `methodId`, 4-byte `compressedSize`, 4-byte `uncompressedSize`,
     4-byte **unsigned Unix `mtime`**, 1-byte reserved, `level = 2`, 2-byte
     `fileCrc16`, 1-byte `osId`, 2-byte `firstExtLen`, followed by chained
     extended headers inside `totalHeaderSize` (compensating for OS-9/68k's
     2-byte-short `totalHeaderSize` quirk, and optional 1-byte Level-2 padding
     when `totalHeaderSize` has a trailing zero byte!).
   - **Level 3 (`header[20] = 0x03`):** 2-byte LE `wordSize` (must be `4`),
     5-byte `methodId`, 4-byte `compressedSize`, 4-byte `uncompressedSize`,
     4-byte unsigned Unix `mtime`, 1-byte reserved, `level = 3`, 2-byte
     `fileCrc16`, 1-byte `osId`, 4-byte LE `totalHeaderSize` (strictly capped
     by `maxHeaderBytes` BEFORE reading!), 4-byte LE `firstExtLen`, followed by
     chained **32-bit-length** extended headers
     (`[type: u8][data: extLen-5][nextExtLen: u32LE]`).
2. **Common Header (`0x00`) Full-Header CRC-16 Verification:**
   - Whenever extended header `0x00` is present, its 2-byte CRC-16 field is
     verified against `Crc16.ibmCompute` of the entire raw header bytes with
     those 2 CRC bytes zeroed (exact `lhasa` / `lha` specification!).
   - On write, `encodeHeader` automatically computes and patches `0x00` common
     CRC-16 on Level 1/2/3 headers!
3. **Structured Extended Headers & 64-Bit Size Promotion (`0x42`):**
   - Decodes & encodes: `0x00` Common CRC-16, `0x01` Filename, `0x02` Path
     (`0xFF`-separated, handling Amiga LHA 1.22's missing trailing `0xFF`),
     `0x39` Multi-disc, `0x3F` Comment, `0x40` DOS attributes, `0x41` Windows
     FILETIME (`ctime`, `mtime`, `atime` -- exact wire order from `lhasa`!),
     `0x42` 64-bit `(compressedSize, uncompressedSize)` (auto-emitted on write
     whenever either size `>= 0xFFFFFFFF`), `0x46` Codepage, `0x50` Unix perms,
     `0x51` Unix `(gid, uid)` (note GID-before-UID wire order!), `0x52` Unix
     group name, `0x53` Unix user name, `0x54` Unix mtime, `0xCC` OS-9 perms,
     and lossless `ExtUnknown of {id : Word8.word, data : Word8Vector.vector}`!
4. **Shift_JIS-Safe Filename & Path Assembly:**
   - Encoding selection precedence: explicit `encodingOverride` -> extended
     header `0x46` codepage (`65001` -> `Utf8`, `932` -> `ShiftJis`, `437` ->
     `Cp437`, `1252` -> `Windows1252`) -> `defaultEncoding` (default
     `Encoding.ShiftJis` or `Utf8` auto-sniff: valid UTF-8 with non-ASCII ->
     `Utf8`, else `defaultEncoding` = `ShiftJis` or `Cp437`!).
   - Level 1/2/3 `0x02` directory path splits on raw `0xFF` bytes BEFORE
     decoding each segment, then joins with `/`.
   - Level 0 path decodes using the selected encoding FIRST (preserving
     Shift_JIS trail-byte `0x5C` characters like U+8868 `0x95 0x5C`!), and ONLY then converts
     U+005C `\` -> `/`!
5. **Unix Symlinks (`-lhd-` + `S_IFLNK` + `link|target`):**
   - Recognizes `-lhd-` with `unixPerms & 0o170000 = 0o120000` and splits the
     combined path/name on `|` into `{name, symlinkTarget}` (matching `lhasa`'s
     `parse_symlink` and `libarchive`'s `test_read_format_lha.c`!), and encodes
     symlinks back identically on write!
6. **SFX Stub Scanning:**
   - Scans forward up to `maxScanBytes` (default `1 MiB`, `0` in `strictLimits`)
     looking for a valid 5-byte `-??-` method tag at `pos + 2`, validating
     level (`0..3`), header checksum / `0x00` common CRC-16, and payload
     bounds, preserving `prefixLength` / `prefixBytes`!

### D7: Security-First Defaults Against All LHA & Codec Attack Classes

| Attack Class | Reference / Vector | Defense in `lib/compress`, `lib/archive` & `lib/lha` |
|---|---|---|
| High-ratio `-lh5-`/`-lh7-`/`-lh1-`/`-lz5-` decompression bombs | Kilobyte stream -> gigabytes | Per-entry (`maxEntryUncompressed = 256 MiB`), archive-total (`maxTotalUncompressed = 1 GiB`), entry-count (`maxEntries = 65536`), and compression-ratio (`maxCompressionRatio = 1000` above `1 MiB`) caps enforced inside `Lzh`, `Lha`, `LhaStream`, and `LhaFs`. |
| Crafted `-pm2-` `num_codes > 29` buffer overflow | GHSA-j2m3-h278-rrg9 (`lhasa` CVE) | Strictly rejects `num_codes > 29` (`"LZH-BAD-TABLE"`) and clamps copy counts `<= 256`. |
| Crafted `LzhHuff` oversubscribed/incomplete trees & `c_len` run overflow | Malformed Huffman tables | Full Kraft-sum validation + alphabet-bounds checks (`"LZH-BAD-TABLE"`). |
| Crafted Level 3 `header_len = 2 GiB` OOM header bomb | 32-bit Level 3 header size DoS | Enforces `headerLen <= maxHeaderBytes` (default `64 KiB`, configurable up to `1 MiB`) BEFORE reading extended headers (`HeaderLimitExceeded`). |
| Level 1 `ext_header_len > skip_size` integer underflow | Classic LHA Level 1 parser bug | Checked strictly on every extended header chunk (`CorruptHeader`). |
| Extended-header chain floods & infinite loops | Hundreds of tiny extended headers | Caps `maxExtendedHeaders = 64` and `maxHeaderBytes = 65536` (`HeaderLimitExceeded`). |
| Fake `-lh5-` SFX stub scan DoS | Decoy signatures inside large binaries | `maxScanBytes` bound + full checksum/CRC-16/bounds validation. |
| Zip-Slip traversal (`../../evil`, `0xFF`-separated `..`, Shift_JIS `0x5C`, drive/absolute/NUL) | Snyk Zip Slip / LHA path traversal | Decodes encoding first, splits `0xFF`, then enforces `ArchivePath.validateSafePath` and `ArchiveFs.mkdirsSafe` canonical containment; never silently strips `..` without raising `UnsafePath` on extraction! |
| Two-entry `-lhd-` `S_IFLNK` symlink-jail escape (`link|../../etc` + `link/pwn`) | Unix LHA symlink attack | `LhaFs` defaults to `symlinks = SymlinkReject`; even under `SymlinkExtractSafe`, targets are verified via `ArchivePath.isSafeRelativeSymlinkTarget` and `mkdirsSafe` refuses to traverse any symlink component. |

### D8: Streaming (`LhaStream`) & Surgical Lossless Updating (`LhaEditor`)

1. **Streaming (`LhaStream`):**
   - Because LHA stores `compressedSize`, `uncompressedSize`, `fileCrc16`, and
     header checksum/CRC *before* the compressed payload, `LhaStream.beginEntry`
     writes a fixed-length placeholder header on seekable sinks and backpatches
     it via `ArchiveIo.patchAt` in `endEntry` (O(1) memory!), while on
     non-seekable sinks (`BinIO.outstream`) it buffers one entry up to
     `maxStreamBufferBytes` before emitting header + payload.
   - `copyRawEntry` / `copyRawEntryWith` copies compressed payloads directly
     with zero decompression or recompression (even preserving unknown methods
     and opaque extended headers!).
   - Pull reader (`newReader`, `nextEntry`, `readChunk`, `readAll`,
     `skipEntry`, `finishReader`) guarantees 1-byte chunk invariance across all
     4 header levels and all 10 compression methods.
2. **Surgical Lossless Updating (`LhaEditor`):**
   - Untouched entries, renamed entries, path-stripped entries, metadata-only
     updates, AND **`convertHeaderLevel`** (e.g., upgrading a legacy Level 0/1
     archive to Level 2 or downgrading Level 2 -> Level 1) stream compressed
     payload bytes **raw with zero decompression or recompression**!
   - `commitAtomic` uses `ArchiveIo.withAtomicFile` (sibling temp +
     `OS.FileSys.rename`).
   - `appendToFile` seeks directly to the trailing `0x00` EOA terminator on
     disk (verifying clean EOA with no trailing junk) and writes ONLY the new
     entries + new `0x00` terminator in **$O(\Delta)$** time!

### D9: Reproducible Deterministic Builds Mode

`Lha.reproducibleWriteOptions`:
- Sorts entries in deterministic lexicographic UTF-8 byte order,
- Uses Level 2 header with `hostOs = Unix`, `defaultMethod = Lh5`,
- Pins timestamps to `1980-01-01T00:00:00Z` (or `fixedTime`),
- Emits canonical permissions (`0644` file / `0755` dir / `0777` symlink), omits
  UID/GID/username/group extended headers, and guarantees bit-for-bit identical
  `.lzh` output across runs.

### D10: Explicit Non-Goals (Scope Discipline)

1. **No rare 1990 transitional `-lh2-` / `-lh3-` *encoders* (or `-lh2-`/`-lh3-`
   experimental formats if unused in real archives):** Note `-lh2-` and `-lh3-`
   were experimental pre-release LHA 2.00 methods never released in stable LHA
   (`lhasa` itself does NOT implement `-lh2-` or `-lh3-`!). Reported cleanly as
   `UnsupportedMethod` and preserved raw by `LhaEditor`.
2. **No MS-DOS / Amiga / Atari executable SFX stub *generation*:** `lib/lha`
   reads, validates, preserves, replaces, and strips SFX stubs (`prefixBytes` /
   `setPrefix`) without bundling binary executables.
3. **No MacBinary / Mac HFS resource fork OS syscalls:** Mac-specific unknown
   extended headers (`0x7D`..`0x7F`) are preserved losslessly as `ExtUnknown`.
4. **No TAR, CAB, 7z, or RAR containers in this roadmap:** Separate future
   libraries sitting beside `lib/zip`, `lib/arj`, and `lib/lha` over
   `lib/archive` and `lib/compress`.

### D11: Verification, Oracle Availability & Quality Bar

Every milestone must pass before dependent milestones close:
- Pure 7-bit ASCII across all `.sml`, `.build`, and `.md` files; zero `_prim`;
  no top-level `open`; zero compiler warnings (`RUNE_LINT=2`).
- `make docs && make check-docs` passes across `lib/compress`, `lib/encoding`,
  `lib/archive`, `lib/zip`, `lib/arj`, and `lib/lha`.
- **Oracle availability & dual-mode conformance (`bin/rune-external lhaconf`):**
  - `--no-oracle` runs 100% deterministically offline using embedded
    `libarchive` & `lhasa` reference fixtures (Levels 0-3, `-lh0-`, `-lh1-`,
    `-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`, `-lhx-`, `-lzs-`, `-lz5-`, `-pm2-`,
    symlinks, Shift_JIS `0x5C`, trailing junk, SFX decoys).
  - Default mode auto-detects installed host oracles (`lhasa` 0.4.0, `jlha`,
    `bsdtar`/`libarchive`, `7zz`/`7z`, `unar`/`lsar`, optional `lha` 1.14i) and
    external corpora (`--lhasa-dir`, `--libarchive-dir`, `--corpus-dir`),
    running live differential verification for each detected engine and
    reporting `SKIP` with install instructions (`sudo apt-get install lhasa
    jlha-utils libarchive-tools 7zip unar`) for absent ones.
  - `--require-oracles` fails if `lhasa`, `bsdtar`, `7zz`/`7z`, or `unar` is
    missing.
- 16 MiB fixed-heap `lha/@bomb-bound` (`--heap-size 16777216`) rejects all 14
  adversarial attack classes cleanly.
- `tests/lib/lha/bench.sml` records deterministic `-O2 --count` baselines.
- Full regression green across `lib/compress/*`, `lib/encoding/*`,
  `lib/archive/*`, `lib/zip/*`, `lib/arj/*`, `lib/lha/*`,
  `lib/examples/{zip,arj,lha}/*`, `examples/inventory`, `zipconf`, `arjconf`,
  `lhaconf`, and downstream `lib/{xdm,png,tiff,svg,pdf}/*`.

---

## Public Signatures (Pure SML '97)

### Part A: Extensions & Refactoring in `lib/compress` (Tier B `Ordinary`, `requires binary collections end`)

#### A.0 Updated `lib/compress/library.build`

Add `structure Crc16, signature CRC16` and `structure Lzh, signature LZH` to
`exports`, and add `crc16_sig.sml`, `crc16.sml`, `lzh_huff.sml` (internal
shared core before `arj_lz_sig.sml`), `lzh_classic.sml` (internal),
`lzh_sig.sml`, and `lzh.sml` to `annotate "demand"` (zero changes to
`requires binary collections end`).

#### A.1 `lib/compress/crc16_sig.sml` (`CRC16`)

```sml
(* 16-bit cyclic redundancy checks: CRC-16-IBM / ARC (reflected polynomial
   0xA001, init 0x0000, used by LHA / LHarc / LArc / PMarc) and CRC-16-CCITT
   (MSB-first polynomial 0x1021, used by ARJ-PROTECT and XMODEM).

   Area: Compression *)
signature CRC16 =
sig
  (* ---- CRC-16-IBM / ARC (poly 0xA001 reflected, init 0x0000, Check = 0xBB3D) ---- *)

  (* Initial running CRC-16-IBM state (`0wx0000`). *)
  val ibmInit : Word32.word

  (* `ibmUpdateByte (crc, b)` advances running CRC-16-IBM state `crc` by byte `b`. *)
  val ibmUpdateByte : Word32.word * Word8.word -> Word32.word

  (* `ibmUpdateSlice (crc, sl)` advances running CRC-16-IBM state `crc` over `sl`. *)
  val ibmUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `ibmUpdate (crc, v)` advances running CRC-16-IBM state `crc` over `v`. *)
  val ibmUpdate : Word32.word * Word8Vector.vector -> Word32.word

  (* `ibmUpdateArraySlice (crc, sl)` advances running CRC-16-IBM state `crc` over mutable slice `sl`. *)
  val ibmUpdateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word

  (* `ibmCompute v` computes the 16-bit CRC-16-IBM checksum of `v` (`0x0000..0xFFFF`).

     Example: `ibmCompute (Byte.stringToBytes "123456789") = 0wxBB3D` *)
  val ibmCompute : Word8Vector.vector -> Word32.word

  (* `ibmComputeSlice sl` computes the 16-bit CRC-16-IBM checksum of slice `sl`. *)
  val ibmComputeSlice : Word8VectorSlice.slice -> Word32.word

  (* `ibmComputeString s` computes the 16-bit CRC-16-IBM checksum of raw bytes of `s`.

     Example: `ibmComputeString "123456789" = 0wxBB3D` *)
  val ibmComputeString : string -> Word32.word

  (* ---- CRC-16-CCITT (poly 0x1021 MSB-first, XMODEM Check = 0x31C3) ---- *)

  (* Initial running CRC-16-CCITT/XMODEM state (`0wx0000`). *)
  val ccittInit : Word32.word

  (* `ccittUpdateByte (crc, b)` advances running CRC-16-CCITT state `crc` by byte `b`. *)
  val ccittUpdateByte : Word32.word * Word8.word -> Word32.word

  (* `ccittUpdateSlice (crc, sl)` advances running CRC-16-CCITT state `crc` over `sl`. *)
  val ccittUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `ccittUpdateArraySlice (crc, sl)` advances running CRC-16-CCITT state `crc` over mutable slice `sl`. *)
  val ccittUpdateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word

  (* `ccittCompute v` computes the 16-bit CRC-16-CCITT/XMODEM checksum of `v`.

     Example: `ccittCompute (Byte.stringToBytes "123456789") = 0wx31C3` *)
  val ccittCompute : Word8Vector.vector -> Word32.word
end
```

#### A.2 `lib/compress/lzh_sig.sml` (`LZH`)

```sml
(* Pure Standard ML LHA / LHarc / LArc / PMarc byte-stream compression and
   bounded decompression codecs.

   Supports encoding and bounded streaming decompression for `-lh4-` (4 KiB),
   `-lh5-` (8 KiB), `-lh6-` (32 KiB), `-lh7-` (64 KiB), `-lhx-` (512 KiB),
   `-lh1-` (classic LHarc 4 KiB adaptive Huffman), `-lzs-` (LArc 2 KiB), and
   `-lz5-` (LArc 4 KiB), plus bounded streaming decompression for `-pm2-`
   (PMarc2 8 KiB) and `-lk7-` (LHARK 64 KiB).

   Area: Compression *)
signature LZH =
sig
  (* Mutable streaming LZH decoder state. *)
  type inflater

  (* Mutable streaming LZH encoder state. *)
  type deflater

  (* LHA / LHarc / LArc / PMarc byte-stream compression algorithm. *)
  datatype method =
      Lh1    (* -lh1-: 4 KiB LZSS + 314-symbol dynamic/adaptive Huffman *)
    | Lh4    (* -lh4-: 4 KiB LZSS + 3-tree block canonical Huffman *)
    | Lh5    (* -lh5-: 8 KiB LZSS + 3-tree block canonical Huffman (standard default) *)
    | Lh6    (* -lh6-: 32 KiB LZSS + 3-tree block canonical Huffman *)
    | Lh7    (* -lh7-: 64 KiB LZSS + 3-tree block canonical Huffman *)
    | Lhx    (* -lhx-: 512 KiB UNLHA32 LZSS + 3-tree block canonical Huffman *)
    | Lk7    (* -lk7-: 64 KiB LHARK variant (decode) *)
    | Lzs    (* -lzs-: 2 KiB LArc LZSS *)
    | Lz5    (* -lz5-: 4 KiB LArc 3.x LZSS *)
    | Pm2    (* -pm2-: 8 KiB MSX PMarc2 (decode) *)

  (* Byte counters and completion status of a streaming LZH codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for bounded LZH decompression.

     `method` selects the codec algorithm.
     `expectedSize` is the exact uncompressed byte count from the LHA header
     (LZH streams carry no EOF symbol).
     `maxOutput` bounds decoded output bytes (`SOME n` or `NONE`). *)
  type decode_options = {
    method : method,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option
  }

  (* `defaultDecodeOptions (m, expectedSize)` builds safe default decode options for `m` and `expectedSize`.

     Example: `#method (defaultDecodeOptions (Lh5, IntInf.fromInt 64)) = Lh5` *)
  val defaultDecodeOptions : method * IntInf.int -> decode_options

  (* `canEncode m` is `true` iff `Lzh` supports encoding for method `m`.

     Example: `canEncode Lh5 andalso canEncode Lh1 andalso not (canEncode Pm2)` *)
  val canEncode : method -> bool

  (* `compress m data` compresses `data` using LZH method `m`.

     Raises: `Deflate.CompressError` with `"LZH-UNSUPPORTED"` if `not (canEncode m)`.

     Example: `decompress (Lh5, IntInf.fromInt 19) (compress Lh5 (Byte.stringToBytes "hello lha hello lha")) = Byte.stringToBytes "hello lha hello lha"` *)
  val compress : method -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress (m, expectedSize) data` decompresses one LZH stream under `defaultDecodeOptions (m, expectedSize)`.

     Raises: `Deflate.CompressError` on malformed trees/bitstreams, `"LZH-BAD-TABLE"`,
     `"LZH-BAD-STREAM"`, `"TRUNCATED"`, or `"OUTPUT-LIMIT"`. *)
  val decompress : method * IntInf.int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses `data` under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decompresses one LZH stream from `sl`, returning `{data, consumed}`. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a constant-memory streaming LZH decoder configured by `opts`.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `expectedSize < 0` or `maxOutput` is negative. *)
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

  (* `newDeflater m` allocates a constant-memory streaming LZH encoder for method `m`.

     Raises: `Deflate.CompressError` with `"LZH-UNSUPPORTED"` if `not (canEncode m)`. *)
  val newDeflater : method -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed compressed bytes.

     Raises: `Deflate.CompressError` with `"LZH-FINISHED"` if called after `finishDeflate`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any buffered tokens, byte-aligns, and seals `def`.

     Example: `let val d = newDeflater Lz5 val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "larc lz5 larc lz5")) val b = finishDeflate d in decompress (Lz5, IntInf.fromInt 17) (Word8Vector.concat [a, b]) = Byte.stringToBytes "larc lz5 larc lz5" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
```

---

### Part B: Additive Extension to `lib/encoding` (Tier B `Ordinary`, `requires unicode end`)

#### B.0 Updated `lib/encoding/library.build` & `lib/encoding/encoding_sig.sml`

Add internal demand-loaded `shift_jis_data.sml` before `encoding.sml` in
`lib/encoding/library.build`, and add one constructor `| ShiftJis` to
`Encoding.scheme`:

```sml
  datatype scheme =
      Utf8
    | Utf16
    | Utf16BE
    | Utf16LE
    | Utf32
    | Utf32BE
    | Utf32LE
    | Ascii
    | Iso8859_1
    | Iso8859_15
    | Windows1252
    | MacRoman
    | Cp437
    | ShiftJis
```

`Encoding.name ShiftJis = "Shift_JIS"`, and `Encoding.fromName` recognizes
`"shift_jis"`, `"shift-jis"`, `"sjis"`, `"x-sjis"`, `"csshiftjis"`,
`"ms_kanji"`, `"ms932"`, `"cp932"`, and `"windows-31j"`. Also adds the 3-line
`Encoding.ShiftJis` arm in `lib/xdm/xdm_serialize.sml`.

---

### Part C: Dedicated LHA / LHarc Archive Library `lib/lha` (`RuneOnly`, `Area: Compression`)

#### C.0 `lib/lha/library.build`

```sml
(* Pure Standard ML LHA / LHarc / LArc / PMarc archive library
   (docs/plans/lib/lha.md): Header Levels 0-3, -lh0-..-lh7-/-lhx-/-lk7-/
   -lh1-/-lzs-/-lz4-/-lz5-/-pm0-/-pm2-/-lhd-, 15 structured extended headers,
   Shift_JIS & CP437/UTF-8 path decoding, Unix symlinks, SFX stubs, constant-
   memory streaming, surgical lossless updating & header-level conversion, and
   Zip-Slip / symlink-jail defenses over lib/compress, lib/encoding,
   lib/calendar, and lib/archive. *)
requires binary collections unicode encoding calendar compress pretty archive end
exports (signature LHA_FORMAT, structure LhaFormat,
         signature LHA, structure Lha,
         signature LHA_STREAM, structure LhaStream,
         signature LHA_EDITOR, structure LhaEditor,
         signature LHA_FS, structure LhaFs)
annotate "demand" in
  lha_format_sig.sml
  lha_format.sml
  lha_sig.sml
  lha.sml
  lha_stream_sig.sml
  lha_stream.sml
  lha_editor_sig.sml
  lha_editor.sml
  lha_fs_sig.sml
  lha_fs.sml
end
```

#### C.1 `lib/lha/lha_format_sig.sml` (`LHA_FORMAT`)

```sml
(* LHA / LHarc / LArc / PMarc wire-format types, Header Levels 0-3 codecs,
   extended header sub-blocks (0x00..0xCC + ExtUnknown), Shift_JIS-safe path
   decoding, Unix symlinks, and `ArchiveTime` / `ArchivePath` bridges.

   Area: Compression *)
signature LHA_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue
  datatype path_check = datatype ArchivePath.path_check

  (* LHA header format level (`header[20]`). *)
  datatype header_level =
      Level0   (* Traditional LHarc / LArc, DOS time, 8-bit sum *)
    | Level1   (* LHa 2.x default transitional, skip-size + 16-bit ext headers *)
    | Level2   (* Modern standard, 16-bit total size, Unix time, 16-bit ext headers *)
    | Level3   (* Extended 32-bit header & extended-header lengths *)

  (* LHA / LHarc / LArc / PMarc 5-byte compression method identifier. *)
  datatype method =
      Lh0      (* -lh0-: stored uncompressed *)
    | Lh1      (* -lh1-: 4 KiB LZSS + adaptive Huffman *)
    | Lh2      (* -lh2-: experimental LHA 2.00 *)
    | Lh3      (* -lh3-: experimental LHA 2.00 *)
    | Lh4      (* -lh4-: 4 KiB LZSS + 3-tree Huffman *)
    | Lh5      (* -lh5-: 8 KiB LZSS + 3-tree Huffman *)
    | Lh6      (* -lh6-: 32 KiB LZSS + 3-tree Huffman *)
    | Lh7      (* -lh7-: 64 KiB LZSS + 3-tree Huffman *)
    | Lhx      (* -lhx-: 512 KiB UNLHA32 LZSS + 3-tree Huffman *)
    | Lk7      (* -lk7-: 64 KiB LHARK variant *)
    | Lhd      (* -lhd-: directory or Unix symlink *)
    | Lzs      (* -lzs-: 2 KiB LArc LZSS *)
    | Lz4      (* -lz4-: LArc stored uncompressed *)
    | Lz5      (* -lz5-: 4 KiB LArc 3.x LZSS *)
    | Pm0      (* -pm0-: PMarc stored uncompressed *)
    | Pm2      (* -pm2-: 8 KiB MSX PMarc2 *)
    | UnknownMethod of string

  (* LHA operating system identifier byte. *)
  datatype host_os =
      Generic      (* 0x00 or unknown *)
    | MsDos        (* 'M' *)
    | Os2          (* '2' *)
    | Os9          (* '9' *)
    | Os68k        (* 'K' *)
    | Os386        (* '3' *)
    | Human68k     (* 'H' *)
    | Unix         (* 'U' *)
    | Cpm          (* 'C' *)
    | Flex         (* 'F' *)
    | MacOs        (* 'm' *)
    | Runser       (* 'R' *)
    | Java         (* 'J' *)
    | Windows95    (* 'w' *)
    | WindowsNt    (* 'W' *)
    | Amiga        (* 'a' *)
    | Atari        (* 'A' *)
    | Lhark        (* ' ' (0x20, LHARK DOS) *)
    | OtherOs of Word8.word

  (* Logical entry kind decoded from method ID and POSIX mode bits. *)
  datatype entry_kind =
      File
    | Directory
    | Symlink of string

  (* Decoded LHA extended header sub-block (Levels 1, 2, and 3). *)
  datatype ext_header =
      ExtCommonCrc of {crc16 : Word32.word, extra : Word8Vector.vector}
    | ExtFilename of Word8Vector.vector
    | ExtDirectory of Word8Vector.vector
    | ExtMultiDisc of Word8Vector.vector
    | ExtComment of Word8Vector.vector
    | ExtDosAttrs of Word32.word
    | ExtWindowsTimestamps of {
        ctime : DateTime.instant,
        mtime : DateTime.instant,
        atime : DateTime.instant
      }
    | ExtFileSizes64 of {
        compressedSize : IntInf.int,
        uncompressedSize : IntInf.int
      }
    | ExtCodepage of int
    | ExtUnixPerms of Word32.word
    | ExtUnixUidGid of {uid : int, gid : int}
    | ExtUnixGroup of string
    | ExtUnixUser of string
    | ExtUnixMtime of DateTime.instant
    | ExtOs9Perms of Word32.word
    | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}

  (* Parsed raw LHA member header across Levels 0-3. *)
  type header = {
    level : header_level,
    method : method,
    hostOs : host_os,
    kind : entry_kind,
    name : string,
    rawFilename : Word8Vector.vector,
    rawDirectory : Word8Vector.vector,
    comment : string,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc16 : Word32.word,
    commonCrc16 : Word32.word option,
    dosAttrs : Word8.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    unixMode : Word32.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    codepage : int option,
    extendedHeaders : ext_header list
  }

  (* ---- Method, OS & Level Codecs ---- *)

  (* `methodToTag m` returns the 5-byte LHA method string (e.g. `"-lh5-"`).

     Example: `methodToTag Lh5 = "-lh5-" andalso methodToTag Lhd = "-lhd-"` *)
  val methodToTag : method -> string

  (* `methodFromTag s` parses a 5-byte LHA method string into `method`.

     Example: `methodFromTag "-lh7-" = Lh7 andalso methodFromTag "-lz5-" = Lz5` *)
  val methodFromTag : string -> method

  (* `isKnownMethodTag s` is `true` iff `s` is a valid 5-byte `-???-` LHA method tag. *)
  val isKnownMethodTag : string -> bool

  (* `levelToInt lvl` maps `header_level` to `0..3`.

     Example: `levelToInt Level2 = 2` *)
  val levelToInt : header_level -> int

  (* `levelFromInt n` maps `0..3` to `SOME header_level` or `NONE`. *)
  val levelFromInt : int -> header_level option

  (* `hostOsToByte os` returns the 1-byte LHA OS identifier. *)
  val hostOsToByte : host_os -> Word8.word

  (* `hostOsFromByte b` decodes a 1-byte LHA OS identifier. *)
  val hostOsFromByte : Word8.word -> host_os

  (* `hostOsName os` returns a human-readable OS label matching `lha lv`. *)
  val hostOsName : host_os -> string

  (* `codepageToEncoding cp` maps a Windows/UNLHA32 `0x46` codepage integer to `Encoding.scheme option`.

     Example: `codepageToEncoding 932 = SOME Encoding.ShiftJis andalso codepageToEncoding 65001 = SOME Encoding.Utf8` *)
  val codepageToEncoding : int -> Encoding.scheme option

  (* `encodeHeader {header, encoding}` serializes a complete Level 0/1/2/3 LHA header (including 8-bit sum or `0x00` common CRC-16 and all extended headers). *)
  val encodeHeader : {header : header, encoding : Encoding.scheme} -> Word8Vector.vector

  (* `endOfArchiveByte` is the 1-byte LHA End-Of-Archive terminator (`0wx00`). *)
  val endOfArchiveByte : Word8Vector.vector

  (* `validateSafePath name` validates and normalizes an LHA member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
```

#### C.2 `lib/lha/lha_sig.sml` (`LHA`)

```sml
(* Safe-by-default random-access LHA / LHarc / LArc / PMarc archive reader,
   validator, inspector, and one-shot creator (Levels 0-3, all standard and
   classic codecs, Shift_JIS-safe filenames, SFX stubs, 64-bit sizes).

   Area: Compression *)
signature LHA =
sig
  (* An open random-access LHA archive backed by `ArchiveIo.source`. *)
  type archive

  (* Structured failure categories raised by `Lha`, `LhaStream`, `LhaEditor`, and `LhaFs`. *)
  datatype error_kind =
      NotAnLha
    | Truncated
    | CorruptHeader
    | CorruptExtendedHeader
    | DuplicateEntry
    | UnsafePath of LhaFormat.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | UnsupportedMethod of string
    | IoError

  (* Raised on malformed archives, security-limit violations, or I/O errors. *)
  exception LhaError of {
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
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  (* Safe general-purpose default limits (allows SFX scan <= 1 MiB, caps sizes/ratio/headers). *)
  val defaultLimits : limits

  (* Strict limits (forbids SFX prefix, trailing bytes, and duplicate names). *)
  val strictLimits : limits

  (* Lenient forensic/legacy recovery limits (larger SFX scan, allows trailing junk while keeping memory caps). *)
  val lenientLimits : limits

  (* Options for opening and reading an LHA archive. *)
  type read_options = {
    limits : limits,
    defaultEncoding : Encoding.scheme,
    encodingOverride : Encoding.scheme option,
    textErrorMode : Encoding.error_mode,
    normalizeDosCase : bool
  }

  (* Default read options: `defaultLimits`, `Encoding.ShiftJis` fallback (UTF-8 sniffed first), `Encoding.Strict`, case preserved. *)
  val defaultReadOptions : read_options

  (* Metadata for one entry indexed in an LHA archive. *)
  type entry = {
    index : int,
    headerOffset : IntInf.int,
    dataOffset : IntInf.int,
    header : LhaFormat.header,
    name : string,
    kind : LhaFormat.entry_kind,
    method : LhaFormat.method,
    level : LhaFormat.header_level,
    hostOs : LhaFormat.host_os,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc16 : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    unixMode : Word32.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    comment : string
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
    issues : validation_issue list
  }

  (* Options for creating or writing an LHA archive. *)
  type write_options = {
    headerLevel : LhaFormat.header_level,
    defaultMethod : LhaFormat.method,
    fallbackToStore : bool,
    hostOs : LhaFormat.host_os,
    encoding : Encoding.scheme,
    emitCodepage : bool,
    emitWindowsTimestamps : bool,
    emit64BitSizes : bool,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    maxStreamBufferBytes : int
  }

  (* Default write options: `Level2`, `Lh5`, `fallbackToStore = true`, `Unix`, `Utf8`. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, `Level2`, `Lh5`, pinned 1980-01-01 epoch, canonical Unix permissions. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    kind : LhaFormat.entry_kind,
    method : LhaFormat.method option,
    level : LhaFormat.header_level option,
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    dosTime : DateTime.plain option,
    unixMode : Word32.word option,
    dosAttrs : Word8.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    comment : string,
    extraHeaders : LhaFormat.ext_header list
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "docs/readme.txt") = "docs/readme.txt"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory LHA archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory LHA archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens an on-disk LHA archive under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens an on-disk LHA archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openSource opts src` opens an LHA archive backed by `src` under `opts`. *)
  val openSource : read_options -> ArchiveIo.source -> archive

  (* `close arch` closes the underlying `ArchiveIo.source` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before the first LHA header. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `entryCount arch` returns the number of entries in `arch` in O(1). *)
  val entryCount : archive -> int

  (* `entries arch` returns all entries of `arch` in archive order. *)
  val entries : archive -> entry list

  (* `entryAt (arch, i)` returns the `i`-th entry (0-based).

     Raises: `Subscript` if `i < 0` or `i >= entryCount arch`. *)
  val entryAt : archive * int -> entry

  (* `find (arch, name)` returns the last entry named `name`, or `NONE`. *)
  val find : archive * string -> entry option

  (* `findAll (arch, name)` returns all entries named `name` in order. *)
  val findAll : archive * string -> entry list

  (* `effectiveUtcTime e` returns `#mtimeUtc e` if present, otherwise interprets `#mtimeDos e` as UTC (falling back to DOS epoch). *)
  val effectiveUtcTime : entry -> DateTime.instant

  (* `validate arch` performs a non-throwing structural and security audit of `arch`. *)
  val validate : archive -> validation_report

  (* `verifyAll arch` streams and verifies CRC-16-IBM and sizes for every entry in `arch`. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders an `lha lv`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Streaming Entry Payloads ---- *)

  (* `readEntry (arch, e)` decompresses, verifies CRC-16-IBM and size, and returns the payload of `e`.

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and decodes it as UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-16-IBM at completion. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `readRawCompressed (arch, e)` returns the raw compressed payload bytes of `e` without decompressing. *)
  val readRawCompressed : archive * entry -> Word8Vector.vector

  (* `streamRawCompressed (arch, e, emit)` streams the raw compressed payload bytes of `e` in constant memory. *)
  val streamRawCompressed : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete LHA archive in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete LHA archive directly to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit
end
```

#### C.3 `lib/lha/lha_stream_sig.sml` (`LHA_STREAM`)

```sml
(* Constant-memory sequential LHA streaming writer (with seek-backpatching,
   bounded pipe buffering, and zero-recompression raw entry copying) and
   1-byte-chunk-invariant pull-based reader.

   Area: Compression *)
signature LHA_STREAM =
sig
  (* Mutable streaming LHA archive writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable pull-based sequential LHA archive reader. *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader` after reaching the End-Of-Archive byte. *)
  type stream_summary = {
    entriesRead : int,
    trailingBytes : IntInf.int
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming LHA writer targeting `sink`.

     Backpatches headers on seekable sinks, or buffers one entry up to
     `maxStreamBufferBytes` on non-seekable pipes. *)
  val newWriter : Lha.write_options -> ArchiveIo.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming LHA writer. *)
  val writeToFile : Lha.write_options -> string -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the LHA bytes.

     Example: `let val (w, done) = writeToBytes Lha.defaultWriteOptions in addEntry w (Lha.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; Lha.entryCount (Lha.openBytes (done ())) end = 1` *)
  val writeToBytes : Lha.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w`. *)
  val addEntry : writer -> Lha.entry_header * Word8Vector.vector -> unit

  (* `addDirectory w name` writes an `-lhd-` directory entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a Unix `-lhd-` `S_IFLNK` `name|target` symlink entry. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `beginEntry w hdr` begins streaming a new entry into `w`. *)
  val beginEntry : writer -> Lha.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's stream, writes/backpatches its header and CRC-16-IBM, and closes `ew`. *)
  val endEntry : entry_writer -> unit

  (* `copyRawEntry w (arch, e)` copies compressed bytes of `e` directly from `arch` into `w` with zero decompression or recompression. *)
  val copyRawEntry : writer -> Lha.archive * Lha.entry -> unit

  (* `copyRawEntryWith w (arch, e, override)` copies compressed bytes raw while updating name, header level, comment, timestamps, mode, or extended headers. *)
  val copyRawEntryWith :
    writer -> Lha.archive * Lha.entry * {
      name : string option,
      level : LhaFormat.header_level option,
      comment : string option,
      mtime : DateTime.instant option,
      unixMode : Word32.word option,
      extraHeaders : LhaFormat.ext_header list option
    } -> unit

  (* `finishWriter w` writes the trailing `0x00` EOA byte, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Streaming Pull Reader ---- *)

  (* `newReader opts pullChunk` creates a sequential pull-based LHA reader over `pullChunk`. *)
  val newReader : Lha.read_options -> (unit -> Word8Vector.vector) -> reader

  (* `readFromInstream opts ins` creates a sequential pull-based LHA reader over `BinIO.instream`. *)
  val readFromInstream : Lha.read_options -> BinIO.instream -> reader

  (* `readFromBytes opts data` creates a sequential pull-based LHA reader over `data`. *)
  val readFromBytes : Lha.read_options -> Word8Vector.vector -> reader

  (* `nextEntry r` advances to the next member header in `r`, returning `NONE` at the `0x00` EOA byte. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the parsed `LhaFormat.header` of `se`. *)
  val entryInfo : stream_entry -> LhaFormat.header

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (empty vector at EOF, verifying CRC-16-IBM and size). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread compressed bytes of `se`. *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` finishes reading to EOA and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
```

#### C.4 `lib/lha/lha_editor_sig.sml` (`LHA_EDITOR`)

```sml
(* Surgical lossless LHA archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata patches, header-level
   conversion (Levels 0-3), and SFX prefix edits while copying all untouched,
   renamed, metadata-only, and level-converted entries raw with zero
   decompression or recompression.

   Area: Compression *)
signature LHA_EDITOR =
sig
  (* Mutable transactional edit session over an existing LHA archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | ConvertLevelRaw of {name : string, toLevel : LhaFormat.header_level}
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
    prefixChanged : bool
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    unixMode : Word32.word option,
    comment : string option,
    level : LhaFormat.header_level option,
    extraHeaders : LhaFormat.ext_header list option,
    method : LhaFormat.method option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory LHA archive for surgical editing under `Lha.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory LHA archive for editing under `opts`. *)
  val openBytesWith : Lha.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk LHA archive for surgical editing under `Lha.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk LHA archive for editing under `opts`. *)
  val openFileWith : Lha.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Lha.archive` (does not close `arch`). *)
  val openArchive : Lha.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Lha.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Lha.entry_header * string -> unit

  (* `addDirectory ed name` queues adding an `-lhd-` directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a Unix `-lhd-` symlink entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC-16 (mirroring `lha u`). *)
  val updateBytes : editor -> Lha.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries (mirroring `lha f`). *)
  val freshenBytes : editor -> Lha.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (Lha.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (zero-recompression raw copy). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries (zero-recompression raw copy). *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating metadata on `name` (raw copy when compression method is unchanged). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `convertHeaderLevel ed level` converts all kept entries to header `level` (`Level0`..`Level3`) without decompressing or recompressing payloads. *)
  val convertHeaderLevel : editor -> LhaFormat.header_level -> unit

  (* `setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX stub bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `plan ed` returns a non-mutating summary of all queued actions before committing. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated LHA archive into a new byte vector.

     Example: `let val a0 = Lha.createBytes Lha.defaultWriteOptions [{header = Lha.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Lha.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Lha.defaultWriteOptions ed in Lha.entryCount (Lha.openBytes a1) end = 2` *)
  val commitToBytes : Lha.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : Lha.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `ArchiveIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Lha.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(new_bytes) directly over the trailing `0x00` EOA byte (falling back to `commitAtomic` if trailing junk exists). *)
  val appendToFile : Lha.write_options -> string -> Lha.entry_spec list -> unit
end
```

#### C.5 `lib/lha/lha_fs_sig.sml` (`LHA_FS`)

```sml
(* Safe filesystem extraction and deterministic directory packing for `lib/lha`
   built over `ArchiveFs`.

   Enforces Zip-Slip containment (after Shift_JIS decoding and `0xFF` path
   splitting), symlink-jail isolation on `-lhd-` `S_IFLNK` symlinks,
   setuid/setgid stripping, overwrite policies, and `Lha.limits` quotas.

   Area: Compression *)
signature LHA_FS =
sig
  (* Shared filesystem policies and extraction summary from `ArchiveFs`. *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
  type extract_report = ArchiveFs.extract_report

  (* Options for extracting an LHA archive to a directory. *)
  type extract_options = {
    readOptions : Lha.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (Lha.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into an LHA archive. *)
  type pack_options = {
    writeOptions : Lha.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Lha.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Lha.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {lhaPath, destDir}` opens `lhaPath`, extracts safely to `destDir`, and closes it. *)
  val extractFileToDir : extract_options -> {lhaPath : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outLhaPath}` deterministically packs `sourceDir` into `outLhaPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outLhaPath : string} -> unit

  (* `packPaths opts {items, outLhaPath}` packs explicit `(archiveName, diskPath)` pairs into `outLhaPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outLhaPath : string} -> unit
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan

### 1. Embedded Offline Unit & Property Suites (`M9`)

- **`tests/lib/compress/crc16.sml`:** Check(`"123456789"`) = `0xBB3D` (IBM/ARC)
  and `0x31C3` (CCITT/XMODEM), empty/single-byte/slice/mutable-array-slice
  equivalence, streaming chunk invariance.
- **`tests/lib/compress/lzh.sml`:**
  - Empty, 1-byte, short incompressible, long repetitive, periodic, random, and
    >80 KiB multi-block round-trips across all 8 encodable methods (`Lh1`,
    `Lh4`, `Lh5`, `Lh6`, `Lh7`, `Lhx`, `Lzs`, `Lz5`);
  - 1-byte, 3-byte, 7-byte, 251-byte streaming chunk invariance;
  - Space pre-fill (`0x20`) decoding at offset 0 (matching `libarchive`'s
    26-leading-space test!), LArc `-lz5-` dictionary pre-fill verification,
    `-lh1-` >32 KiB adaptive tree reconstruction & halving, `-pm2-` reference
    vector decode + GHSA-j2m3-h278-rrg9 `num_codes > 29` rejection, `-lk7-`
    reference vector decode;
  - Malformed tree / `"LZH-BAD-TABLE"` / `"TRUNCATED"` / `"OUTPUT-LIMIT"`
    bomb guards;
  - Regression run on `tests/lib/compress/arj_lz.sml` and `tests/lib/arj/*`
    proving the `LzhHuff` & `Crc16` refactors preserve 100% parity!
- **`tests/lib/encoding/{suite,props}.sml`:**
  - `ShiftJis` ASCII, half-width katakana (`0xA1..0xDF`), JIS X 0208 kanji
    including **trail-byte `0x5C` characters** (U+8868 `0x95 0x5C`, U+7533
    `0x90 0x5C`, U+80FD `0x94 0x5C`, U+5341 `0x8F 0x5C`), streaming 1-byte split
    across lead/trail bytes, `Strict` invalid-sequence rejection, `Replace`
    U+FFFD recovery, IANA alias resolution.
- **`tests/lib/lha/`:**
  - `format.sml`: Levels 0, 1 (skip-size!), 2 (incl. OS-9/68k off-by-2 quirk),
    and 3 (32-bit lengths) round-trips; all 15 extended header types (`0x00`
    common CRC-16, `0x01`, `0x02` `0xFF` path + Amiga 1.22 missing trailing
    `0xFF`, `0x39`, `0x3F`, `0x40`, `0x41` FILETIME `ctime`/`mtime`/`atime`,
    `0x42` 64-bit sizes, `0x46` codepage, `0x50`, `0x51` GID-then-UID, `0x52`,
    `0x53`, `0x54`, `0xCC` OS-9, `ExtUnknown`); Level-0 Unix (12 B) & OS-9
    (22 B) extended areas; Unix `-lhd-` `S_IFLNK` `link|target` (including
    split `path|target`); Shift_JIS `0x5C` filename preservation without
    backslash corruption!
  - `core.sml`: empty archive, all 4 header levels, all 8 encodable codecs +
    `Store` (`-lh0-`/`-lz4-`/`-pm0-`), `fallbackToStore`, SFX stub scanning
    with decoy `-lh5-` bytes & bad checksums, trailing junk handling,
    `defaultLimits`/`strictLimits`/`lenientLimits`, `validate`/`verifyAll`,
    `Pretty.doc` `lha lv` listing, `reproducible` determinism.
  - `classic_codecs.sml`: authentic `-lh1-`, `-lzs-`, `-lz5-`, `-pm2-`,
    `-lhx-`, and `-lk7-` real-world reference fixtures decoded and verified
    byte-for-byte.
  - `stream_editor_fs.sml`: seekable backpatched streaming vs non-seekable pipe
    streaming, 1-byte pull reader, `copyRawEntry`; `LhaEditor` add/replace/
    update/freshen/remove/rename/stripPaths/setMetadata/**`convertHeaderLevel`
    Level 0 <-> 1 <-> 2 <-> 3 with byte-exact compressed-payload preservation**
    (including an unknown `-xxx-` method!), `commitAtomic`, $O(\Delta)$
    `appendToFile`; `LhaFs` recursive pack/extract, Zip-Slip (incl. `0xFF`
    traversal & Shift_JIS `0x5C` safe names), and `-lhd-` symlink-jail
    rejection.
  - `props.sml`: randomized QuickCheck laws:
    - `Lzh` all 8 encodable methods 1-byte vs whole-buffer round-trips,
    - `Lha` <-> `LhaStream` pull-reader equivalence across Levels 0-3 and
      methods,
    - `LhaEditor` random edits & header-level conversions matching a pure
      `StringMap` reference model AND preserving exact raw compressed bytes of
      every untouched entry.

### 2. Well-Known Conformance Corpora & Live 5-Engine Differential Suite (`bin/rune-external lhaconf`, `M10`)

Wired into `tests/runner/lhaconf.sml` and `tests/runner/external-main.sml`
supporting `--no-oracle`, `--require-oracles`, `--lhasa-bin`, `--jlha-bin`,
`--bsdtar-bin`, `--7z-bin`, `--unar-bin`, `--unar-ld`, `--lha-bin`,
`--lhasa-dir`, `--libarchive-dir`, `--corpus-dir`, `--only GROUP`, and
`--list`:

1. **`offline-libarchive-and-lhasa-golden` (`--no-oracle` deterministic):**
   - Embedded official `libarchive` reference fixtures (Level 0, Level 1,
     Level 2, Level 3, `-lh0-`, `-lh5-`, `-lh6-`, `-lh7-`, trailing junk, Unix
     symlinks, UID/GID `1001:1001`, 26-leading-space pre-fill);
   - Embedded authentic `lhasa` classic fixtures (`-lh1-`, `-lzs-`, `-lz5-`,
     `-pm2-`, `-lhx-`, Level-0 Unix extended area, Shift_JIS `0x5C` filename,
     and SFX stub with decoy header).
2. **`external-corpora` (auto-discovered via `--lhasa-dir` / `--libarchive-dir` / `--corpus-dir`):**
   - Runs `Lha` + `LhaStream` + `Lha.validate` across Simon Howard's complete
     `fragglet/lhasa/test/archives/` corpus (50+ DOS/Amiga/OS2/Mac/Atari/OS-9/
     Unix/Windows/MSX archives) and `libarchive`'s `test_read_format_lha*.uu`!
3. **`oracle-lhasa` (Live `lhasa` 0.4.0 Cross-Verification):**
   - `lha t` / `lha l` / `lha x` verify and extract Rune-created Level 0/1/2/3
     archives across `-lh0-`, `-lh1-`, `-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`,
     `-lhx-`, `-lzs-`, `-lz4-`, `-lz5-`, `-pm0-`, `-lhd-` dirs & symlinks,
     `0x41`/`0x42`/`0x50`-`0x54`, `LhaEditor` (incl. `convertHeaderLevel` &
     `appendToFile`), and SFX stubs!
4. **`oracle-jlha` (Live Bidirectional `jlha-utils` 0.1.6):**
   - **Reference -> Rune:** `jlha a` creating `-lh0-`/`-lh1-`/`-lh5-` archives
     decoded by Rune `Lha` & `LhaStream`.
   - **Rune -> Reference:** `jlha t` / `jlha x` verifying Rune-created `.lzh`
     archives.
5. **`oracle-libarchive` (Live `bsdtar` 3.7.2 Cross-Verification):**
   - `bsdtar -tvf` and `bsdtar -xf` verify Rune-created Level 0/1/2/3,
     `-lh0-`/`-lh5-`/`-lh6-`/`-lh7-`, Unix permissions, symlinks, UID/GID, and
     timestamps!
6. **`oracle-7zip` (Live `7-Zip` 23.01 Cross-Verification):**
   - `7z t` verifies Rune-created Level 0/1/2/3 and `-lh0-`/`-lh5-`/`-lh6-`/
     `-lh7-` archives!
7. **`oracle-unar` (Live `unar`/`lsar` 1.10+ Cross-Verification):**
   - `lsar` / `unar` verify Rune-created archives across `-lh1-`/`-lh5-`/
     `-lh7-`/`-lzs-`/`-lz5-`, Shift_JIS Japanese filenames, and comments!
8. **`oracle-unix-lha` (Optional `lha` 1.14i bidirectional when installed).**

### 3. 16 MiB Fixed-Heap Bomb Proof (`lha/@bomb-bound`) & Benchmarks (`M10`)

- `tests/runner/lha-bomb-bound.sml` runs under `--heap-size 16777216` (16 MiB)
  and asserts clean `LhaError` / `CompressError` rejection across **14
  adversarial classes**:
  1. High-ratio `-lh5-` zero-run decompression bomb (< 2 KiB -> 64 MiB),
  2. High-ratio `-lh7-` zero-run decompression bomb (< 2 KiB -> 64 MiB),
  3. High-ratio `-lh1-` adaptive-Huffman decompression bomb,
  4. High-ratio `-lz5-` LZSS decompression bomb,
  5. Crafted oversubscribed & incomplete `LzhHuff` Huffman tables (`"LZH-BAD-TABLE"`),
  6. Crafted `-pm2-` `num_codes > 29` overflow (GHSA-j2m3-h278-rrg9),
  7. Crafted Level 3 `total_header_size = 2 GiB` OOM header bomb (`HeaderLimitExceeded`),
  8. Crafted Level 1 `ext_header_len > skip_size` integer-underflow bomb,
  9. Extended-header chain flood (> 64 extended headers),
  10. Entry-count metadata flood (> `maxEntries`),
  11. Fake `-lh5-` SFX scan DoS exceeding `maxScanBytes`,
  12. Truncated header / bad Level 0 checksum / bad Level 2 common CRC-16 / bad payload CRC-16,
  13. Zip-Slip traversal (`../../evil`, `0xFF`-separated `..`, drive prefix, NUL byte),
  14. Two-entry `-lhd-` `S_IFLNK` symlink-jail escape (`dir|../../tmp` + `dir/pwn`).
- `tests/lib/lha/bench.sml`: deterministic `-O2 --count` benchmark covering
  `Lzh` `-lh5-`/`-lh7-`/`-lh1-`/`-lz5-`, 100-entry Level-2 LHA creation,
  random-access open + single-entry extract, `LhaStream` streaming, and
  `LhaEditor` 1-file surgical update + Level 2 -> Level 1 zero-recompression
  conversion on a 100-entry archive.

### 4. Standalone `RuneOnly` Examples, Wiring & Documentation (`M11`)

Three standalone `RuneOnly` examples under `examples/lha/` registered in
`tests/runner/exampleprojects.sml`:

1. **`examples/lha/inspect_and_extract.{build,sml}`:** opens an LHA archive
   (with Shift_JIS Japanese filenames and Unix symlinks), prints its `Pretty.doc`
   `lha lv` listing, runs `Lha.validate`, and safely extracts via
   `LhaFs.extractToDir`.
2. **`examples/lha/stream_and_classic_methods.{build,sml}`:** builds a
   deterministic reproducible Level-2 archive via `LhaStream` mixing `-lh0-`,
   `-lh1-`, `-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`, `-lzs-`, and `-lz5-`, and
   verifies every entry through the 1-byte-chunk pull reader.
3. **`examples/lha/surgical_upgrade_and_repack.{build,sml}`:** surgically edits
   a legacy Level-0 LHA archive with `LhaEditor` (renames, replaces, removes,
   upgrades all kept entries from Level 0 -> Level 2 via `convertHeaderLevel`
   asserting untouched compressed bytes are bit-for-bit identical, commits
   atomically) AND repacks entries cleanly between `lib/lha`, `lib/zip`, and
   `lib/arj` over shared `lib/archive`!

Wiring checklist for `M11`:
- `lib/compress/{library.build,README.md,crc16_sig.sml,crc16.sml,lzh_huff.sml,arj_lz.sml,lzh_classic.sml,lzh_sig.sml,lzh.sml}`
- `lib/arj/arj_protect.sml` (delegate CRC-16-CCITT to `Crc16`)
- `lib/encoding/{library.build,README.md,encoding_sig.sml,shift_jis_data.sml,encoding.sml}` & `lib/xdm/xdm_serialize.sml`
- `lib/lha/{library.build,README.md,lha_*_sig.sml,lha_*.sml}`
- `Makefile` (`REPL_LIBS`, `docs_lib`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`, `bin/rune-external`)
- `AGENTS.md` (add `lib/lha` and `examples/lha/` to the `RuneOnly` policy list)
- `tests/runner/{tools,exampleprojects,external-main,lhaconf,lha-bomb-bound}.sml`
- `make docs && make check-docs` (generates `docs/lib/lha/`, updates
  `docs/lib/compress/`, `docs/lib/encoding/`, and `docs/lib/README.md`)
- Full regression across `lib/compress/*`, `lib/encoding/*`, `lib/archive/*`,
  `lib/zip/*`, `lib/arj/*`, `lib/lha/*`, `lib/examples/{zip,arj,lha}/*`,
  `examples/inventory`, `zipconf`, `arjconf`, `lhaconf`, and downstream
  `lib/{xdm,png,tiff,svg,pdf}/*`.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Subtle `0x20` space pre-fill or `ringPos` starting offset (`2048-17` for `-lzs-`, `4096-18` for `-lz5-`) divergence from `lhasa`/`lha` | Medium | High (interop failure) | Match `lhasa`'s exact initial dictionary fill & starting positions and cross-verify against `libarchive`'s 26-leading-space fixture + live `lhasa`/`bsdtar`/`7-Zip`/`unar`. |
| `-lh1-` dynamic Huffman group-leader swap or 32 KiB tree-halving off-by-one | Medium | High | Test `-lh1-` past 64 KiB (forcing >= 2 tree reconstructions) and cross-verify bidirectionally against `lhasa` and `jlha`. |
| Level 1 `skip_size` vs `compressed_size` or Level 2 `0x00` common CRC-16 zero-field calculation | Medium | High | Verify `0x00` CRC-16 on exact raw header bytes with CRC bytes zeroed and test Levels 0/1/2/3 against `lhasa`, `bsdtar`, `7-Zip`, and `unar`. |
| Shift_JIS trail byte `0x5C` mangled by MS-DOS backslash normalization | Medium | High (corrupt Japanese filenames) | Always decode Shift_JIS BEFORE `\` -> `/` normalization on Level 0 paths, and split Level 1/2/3 `0x02` paths on raw `0xFF` bytes before decoding each segment; cover U+8868 / U+7533 / U+80FD / U+5341 in unit & `lhaconf` suites. |
| `LzhHuff` refactor subtly affecting `ArjLz` (`blocksize = 0` = `65536` vs LHA, `strictDistances`) | Low | High | Keep explicit `zeroBlockIs65536` and `strictDistances` flags in `LzhHuff.params` and gate `M2` on 100% green `tests/lib/compress/arj_lz.sml`, `tests/lib/arj/*`, and `bin/rune-external arjconf`. |

---

## At the close

All milestones `M0`-`M11` landed cleanly in pure 7-bit ASCII Standard ML '97 with zero `_prim` and zero `RUNE_LINT=2` warnings:

- **`lib/compress` (`M1`-`M2`):**
  - Added `Crc16 :> CRC16` (`crc16_sig.sml`, `crc16.sml`: CRC-16-IBM/ARC `0xA001` Check `0xBB3D` and CRC-16-CCITT `0x1021` Check `0x31C3`). Note: `lib/arj/arj_protect.sml` deliberately retained its private `recovery.c` byte-shift CRC-16 because open-source `arj 3.10.22`'s `recovery.c` formula differs from standard CCITT V.41.
  - Extracted the shared parameterized 3-tree MSB-first canonical Huffman + LZSS streaming core into internal `lib/compress/lzh_huff.sml`, shared by both `ArjLz` (Methods 1-3, zero regression) and `Lzh :> LZH` (`-lh4-`, `-lh5-`, `-lh6-`, `-lh7-`, `-lhx-`, `-lk7-`).
  - Added internal `lib/compress/lzh_classic.sml` implementing `-lh1-`, `-lzs-`, and `-lz5-` encode/decode plus bounded `-pm2-` decode (with GHSA-j2m3-h278-rrg9 `num_codes <= 29` rejection).
- **`lib/encoding` (`M3`):**
  - Added demand-loaded WHATWG `ShiftJis` (`CP932`, `shift_jis_data.sml`, 11,104-entry `index-jis0208` table + reverse map, 1-byte streaming invariance, `Strict`/`Replace` error modes, IANA aliases, and 3-line arm in `lib/xdm/xdm_serialize.sml`), preserving `0x5C` trail-byte kanji (`U+8868`/`U+7533`/`U+80FD`/`U+5341`).
- **`lib/lha` (`M4`-`M8`):**
  - Five sealed modules (`LhaFormat`, `Lha`, `LhaStream`, `LhaEditor`, `LhaFs`) over `lib/archive` (`ArchiveIo`, `ArchivePath`, `ArchiveTime`, `ArchiveFs`), covering Header Levels 0-3 (including Level-1 `skip_size`, Level-2 `0x00` common CRC-16 & 256-byte padding & OS-9/68k off-by-2 quirk, Amiga 1.22 missing trailing `0xFF`, PMarc2 Level-0 comments, and Level-3 32-bit header lengths), 15 structured extended headers + `ExtUnknown`, Unix `-lhd-` `S_IFLNK` symlinks, SFX stub scanning, seek-backpatching + pipe-buffered streaming, zero-recompression surgical updating & `convertHeaderLevel`, $O(\Delta)$ `appendToFile`, reproducible builds, and safe Zip-Slip / symlink-jail filesystem extraction.
- **Verification & Conformance (`M9`-`M11`):**
  - `bin/rune-test run 'lib/compress/*' 'lib/encoding/*' 'lib/archive/*' 'lib/zip/*' 'lib/arj/*' 'lib/lha/*' 'lib/examples/zip/*' 'lib/examples/arj/*' 'lib/examples/lha/*' 'examples/inventory'`: **68/68 PASS** (including 16 MiB fixed-heap `lha/@bomb-bound` rejecting all 14 adversarial attack classes).
  - `bin/rune-test run 'lib/xdm/*' 'lib/png/*' 'lib/tiff/*' 'lib/svg/*' 'lib/pdf/*'`: **69/69 PASS**.
  - `bin/rune-external lhaconf --require-oracles`: **7/7 PASS (0 fail, 0 skip)** against live `lhasa 0.4.0` (14 checks), bidirectional `jlha 0.1.6`, `bsdtar`/`libarchive 3.7.2` (6 checks), `7-Zip 23.01` (7 checks, Levels 0-2), `unar 1.10.1` (5 checks), **235 real-world archives** from `fragglet/lhasa/test/archives` + official `libarchive` LHA fixtures, and **12 embedded offline golden fixtures** (`--no-oracle`).
  - `bin/rune-external zipconf --no-oracle` (**2/2 PASS**) and `bin/rune-external arjconf --no-oracle` (**2/2 PASS**).
  - `tests/lib/lha/bench.sml` deterministic `-O2 --count` baseline: `86,458,595 instructions, 120,703,496 bytes, 436,015 objects`.
  - `make docs && make check-docs`: **12/12 PASS** (generated 40 pages in `docs/lib/lha/`, updated `docs/lib/compress/` (58 files), `docs/lib/encoding/` (23 files), and `docs/lib/README.md`).
