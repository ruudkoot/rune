# Roadmap: 7z Archive Library (`lib/7z`), `lib/compress` (`Lzma2`, Shared `LzmaCore`, `Bcj`/`BCJ2`, `Ppmd`), and `lib/archive` (`ArchiveAes`, `concatSources`)

**Status:** Complete (`M0`-`M12` implemented and verified, 2026-12-12; see `## At the close`).

Rune now has a pure Standard ML '97 compression and multi-format archive stack:
portable binary codecs and bounded byte buffers
([lib/binary](../../../lib/binary/README.md)), persistent maps/sets and sorts
([lib/collections](../../../lib/collections/README.md)), IEEE 802.3 CRC-32,
CRC-16, Adler-32, DEFLATE/Deflate64, ZLIB, GZIP, BZip2, LZMA1, Zstandard, ARJ
Methods 1-4 (`ArjLz`), LHA/LHarc/LArc/PMarc (`Lzh`), PackBits, LZW, CCITT, and
row predictors ([lib/compress](../../../lib/compress/README.md)), strict UTF-8
and ASCII utilities ([lib/unicode](../../../lib/unicode/README.md)), character
encodings including `Utf16LE`, `Cp437`, and `ShiftJis`
([lib/encoding](../../../lib/encoding/README.md)), SHA-256 and constant-time
comparisons ([lib/digest](../../../lib/digest/README.md)), PRNG
([lib/random](../../../lib/random/README.md)), exact calendar/UTC timestamps
([lib/calendar](../../../lib/calendar/README.md)), Wadler-Lindig pretty printing
([lib/pretty](../../../lib/pretty/README.md)), the shared archive foundation
([lib/archive](../../../lib/archive/README.md): `ArchiveIo`, `ArchivePath`,
`ArchiveTime`, `ArchiveFs`), `lib/zip` ([zip.md](zip.md)), `lib/arj`
([arj.md](arj.md)), and `lib/lha` ([lha.md](lha.md)).

However, Rune currently has **no 7z (`.7z`) archive library**, **no LZMA2
framing codec**, **no executable/signal pre-compression filters (`BCJ`, `BCJ2`,
`ARM64`, `Delta`, `Swap2`/`Swap4`)**, **no PPMd Variant H (`PPMd7`) codec**,
and **AES-128/192/256 currently lives privately inside `lib/zip/zip_crypto.sml`
without AES block decryption or CBC mode**:

- `lib/compress` already ships `Lzma` (LZMA1), `DeflateStream` (Deflate +
  Deflate64), `Bzip2`, `Zstd`, and `Crc32`, which cover five of 7z's methods,
  but lacks **LZMA2** (7z's default method since 7-Zip 9.20, and the exact
  framing layer needed for `.xz` / `.tar.xz`), **BCJ / BCJ2 / Delta / Swap**
  reversible pre-compression filters (used automatically by 7-Zip on x86,
  ARM64, ARM, PPC, SPARC, IA64, RISC-V, and structured binary payloads), and
  **PPMd Variant H (`PPMd7`)** (7-Zip's signature text compressor).
- `lib/compress/lzma.sml` currently keeps its LZMA1 range coder, probability
  arrays, match finder, and sliding dictionary private inside `Lzma`, whereas
  **LZMA2** wraps LZMA1 chunks with dictionary-preserving state/property resets
  (`0x80..0xFF`) and uncompressed chunks (`0x01`/`0x02`). Refactoring the
  shared LZMA1 engine into internal `lib/compress/lzma_core.sml` eliminates all
  duplication between `Lzma` and `Lzma2` (mirroring the `lzh_huff.sml` refactor
  shared by `ArjLz` and `Lzh`).
- `lib/zip/zip_crypto.sml` currently contains a private 170-line FIPS 197
  AES-128/192/256 encryption implementation (for WinZip AE-1/AE-2 LE-CTR).
  Because 7z encryption (`06 F1 07 01` `7zAES`) requires **AES-256-CBC
  encryption AND decryption**, extracting FIPS 197 AES-128/192/256 (encrypt +
  decrypt + CBC + LE-CTR) into `lib/archive` (`ArchiveAes`) and refactoring
  `lib/zip/zip_crypto.sml` onto `ArchiveAes` eliminates duplicated crypto code
  with **zero** changes to Tier-A `lib/digest` (zero `.plan` / `lib-hosts`
  churn!).
- `lib/archive`'s `ArchiveIo` already handles 64-bit random-access I/O and
  crash-atomic commits, and `ArchiveTime` already implements Windows NTFS
  100-ns FILETIME ticks (`ntfsTicksToInstant` / `instantToNtfsTicks` -- the
  exact timestamp format used by 7z `CTime`/`ATime`/`MTime`!). Adding a single
  40-line `ArchiveIo.concatSources` primitive transparently powers 7z
  multi-volume split archives (`.7z.001`, `.7z.002`, ...) as well as future
  split ZIP archives.
- `lib/encoding` already ships `Encoding.Utf16LE` (the exact encoding for 7z
  `kName` filenames and 7zAES UTF-16LE passwords!), so **zero** changes are
  needed in `lib/encoding`.

This roadmap specifies:

1. **Refactoring and extensions inside `lib/compress`** (Tier B `Ordinary`,
   `requires binary collections end`, zero `.plan` / `lib-hosts` churn):
   - Internal shared **`LzmaCore`** (`lib/compress/lzma_core.sml`) extracted
     from `lib/compress/lzma.sml`, plus additive 7z 5-byte property helpers
     (`encodeProps5`, `decodeProps5`, `newRawDeflater`) on `Lzma :> LZMA`;
   - **`Lzma2 :> LZMA2`** (`lib/compress/lzma2{_sig,}.sml`): full LZMA2 chunk
     framing (props `0..40`, all 5 chunk control types, dictionary-preserving
     resets, constant-memory streaming `inflater`/`deflater`, `maxDictSize`
     pre-allocation cap, `maxOutput` cap);
   - **`Bcj :> BCJ`** (`lib/compress/bcj{_sig,}.sml`): all 11 reversible
     pre-compression filters (`X86`, `Arm`, `ArmThumb`, `Arm64`, `PowerPc`,
     `Sparc`, `Ia64`, `RiscV`, `Delta of int`, `Swap2`, `Swap4`) with
     streaming `startOffset`, plus 4-stream **`BCJ2`** (`encodeBcj2` /
     `decodeBcj2`);
   - **`Ppmd :> PPMD`** (`lib/compress/ppmd{_sig,}.sml`): pure-SML Dmitry
     Shkarin **PPMd Variant H (`PPMd7`)** encoder and bounded decoder
     (`order 2..64`, `memSize` capped before allocation via `maxMemBytes`,
     exact 5-byte 7z property `[order: u8][memSize: u32LE]`).
2. **Refactoring and additions inside `lib/archive`** (`RuneOnly`,
   `requires binary collections unicode calendar end`):
   - **`ArchiveAes :> ARCHIVE_AES`** (`lib/archive/archive_aes{_sig,}.sml`):
     FIPS 197 AES-128/192/256 block encrypt & decrypt, CBC (zero-pad & PKCS#7),
     and little-endian 1-based CTR, refactoring `lib/zip/zip_crypto.sml` to
     eliminate its private AES duplicate;
   - **`ArchiveIo.concatSources`** (`lib/archive/archive_io{_sig,}.sml`):
     virtual 64-bit random-access concatenation over ordered volume sources for
     `.7z.001`..`.7z.NNN` multi-volume archives.
3. **A complete, security-first `lib/7z` library** (`RuneOnly`,
   `Area: Compression`, six sealed modules over `lib/archive`, `lib/compress`,
   `lib/encoding`, `lib/digest`, `lib/random`, `lib/calendar`, `lib/pretty`):
   - `SevenZipFormat :> SEVEN_ZIP_FORMAT` (SignatureHeader, `REAL_UINT64`,
     all 20+ official 7z method IDs, general Folder Coder DAG with multi-stream
     `BCJ2` support, `StreamsInfo`, `FilesInfo` including UTF-16LE `kName`,
     NTFS timestamps, `kWinAttributes` + POSIX `st_mode` `0x8000` extension +
     `S_IFLNK` symlinks, `kAnti` items, `kEncodedHeader`, lossless unknown
     properties),
   - `SevenZipCrypto :> SEVEN_ZIP_CRYPTO` (`06 F1 07 01` `7zAES`: variable-length
     salt/IV/cycles header, UTF-16LE password `2^N`-round SHA-256 KDF with
     `maxKdfCyclesPower` DoS guard, zero-padded AES-256-CBC over `ArchiveAes`),
   - `SevenZip :> SEVEN_ZIP` (random-access reader, multi-volume `.7z.001`,
     SFX stub scanner, single-pass solid-block-aware extraction, encrypted
     payloads & encrypted headers, validation, `Pretty.doc` `7z l` listing,
     one-shot creation with `NonSolid`/`Solid`/`SolidByExtension`/`SolidLimit`,
     filter pipelines, header compression & encryption, reproducible builds),
   - `SevenZipStream :> SEVEN_ZIP_STREAM` (constant-memory solid & non-solid
     streaming writer with `SignatureHeader` backpatching, raw folder copying,
     multi-volume splitting `writeVolumes`, and single-pass solid-block
     sequential pull reader),
   - `SevenZipEditor :> SEVEN_ZIP_EDITOR` (transactional surgical updater that
     copies ALL untouched non-solid AND untouched solid folders raw with zero
     decompression/recompression, repacks only modified solid folders, supports
     metadata-only / header-encryption-only edits without touching any packed
     stream, crash-atomic `commitAtomic`, and $O(\Delta + \text{Header})$
     `appendToFile`),
   - `SevenZipFs :> SEVEN_ZIP_FS` (single-pass solid-block-aware safe
     extraction and deterministic sorted directory packing over `ArchiveFs`,
     enforcing Zip-Slip containment, POSIX `S_IFLNK` symlink-jail isolation,
     anti-item policies, and setuid/setgid stripping).
4. **Exhaustive conformance & live multi-engine differential testing** against
   well-known public 7z test suites (`libarchive`'s ~35 official 7z fixtures,
   `Apache Commons Compress` 7z resources, optional `bodgit/sevenzip` & `py7zr`
   corpora) and **five live independent implementations** (`7-Zip 23.01`,
   `bsdtar`/`libarchive 3.7.2`, `unar`/`lsar 1.10+`, `py7zr`, and `xz 5.4+`),
   plus a 16 MiB fixed-heap 15-vector bomb proof (`7z/@bomb-bound`),
   QuickCheck property suites, `-O2 --count` benchmarks, and three standalone
   `RuneOnly` examples under `examples/7z/`.

---

## Executive Summary & Milestones

| Milestone | Scope | Key Deliverable | Verification Gate |
|---|---|---|---|
| **M0** | Roadmap & architecture | Commit `docs/plans/lib/7zip.md` (`lib/compress` + `lib/archive` + `lib/7z`) | Pure ASCII, zero contradictions |
| **M1** | Shared `ArchiveAes` + `ArchiveIo.concatSources` & `lib/zip` refactor | `lib/archive/archive_aes{_sig,}.sml`, `ArchiveIo.concatSources`, refactor `lib/zip/zip_crypto.sml` | FIPS 197 AES-128/192/256 CBC/CTR KATs; `lib/archive/*`, `lib/zip/*`, `zipconf` 100% green |
| **M2** | `lib/compress`: `LzmaCore` refactor + `Lzma2` | Internal `lzma_core.sml`, `Lzma` additive 7z helpers, `Lzma2 :> LZMA2` (props `0..40`, all 5 chunk types, streaming, dict/output caps) | `tests/lib/compress/lzma2.sml` + `lzma.sml` + `lib/zip/*` 0 regressions |
| **M3** | `lib/compress`: `Bcj` (11 filters + 4-stream `BCJ2`) | `lib/compress/bcj{_sig,}.sml` (`X86`, `Arm`, `ArmThumb`, `Arm64`, `PowerPc`, `Sparc`, `Ia64`, `RiscV`, `Delta`, `Swap2`, `Swap4`, `BCJ2`) | `tests/lib/compress/bcj.sml`: round-trips, streaming `startOffset`, real ELF/PE instruction streams, `BCJ2` 4-stream parity |
| **M4** | `lib/compress`: `Ppmd` (`PPMd7` Variant H) | `lib/compress/ppmd{_sig,}.sml` (encoder + bounded decoder, `order 2..64`, `maxMemBytes` pre-alloc cap, 5-byte 7z props) | `tests/lib/compress/ppmd.sml`: text/binary/multi-order round-trips, `maxMemBytes` OOM guard, cross-verified against `7z -m0=PPMd` |
| **M5** | `lib/7z`: `SevenZipFormat` | `lib/7z/{library.build,README.md,seven_zip_format{_sig,}.sml}` (SignatureHeader, `REAL_UINT64`, Coder DAG, `StreamsInfo`, `FilesInfo`, UTF-16LE, POSIX `st_mode`, `kEncodedHeader`) | `tests/lib/7z/format.sml` + `RUNE_LINT=2 --basis-check --library 7z` |
| **M6** | `lib/7z`: `SevenZipCrypto` | `lib/7z/seven_zip_crypto{_sig,}.sml` (`06 F1 07 01` 7zAES, UTF-16LE SHA-256 `2^N` KDF, `maxKdfCyclesPower` guard, AES-256-CBC) | `tests/lib/7z/crypto.sml`: KATs, salt/IV combinations, `numCyclesPower=63` fast mode, `maxKdfCyclesPower` DoS rejection |
| **M7** | `lib/7z`: `SevenZip` (core reader, DAG executor, solid extractor, validator, creator) | `lib/7z/seven_zip{_sig,}.sml` (SFX scan, `.7z.001` multi-volume, single-pass solid extraction, all codecs + filters + encryption, `Pretty.doc`, reproducible builds) | `tests/lib/7z/core.sml` + `tests/lib/7z/codecs_and_solid.sml` |
| **M8** | `lib/7z`: `SevenZipStream` | `lib/7z/seven_zip_stream{_sig,}.sml` (seek-backpatched writer, `writeVolumes`, `copyRawFolder`, single-pass solid sequential pull reader) | `tests/lib/7z/stream_editor_fs.sml` (streaming section) |
| **M9** | `lib/7z`: `SevenZipEditor` | `lib/7z/seven_zip_editor{_sig,}.sml` (raw untouched-folder copy for both solid & non-solid, header-only metadata/encryption edits, `commitAtomic`, $O(\Delta + \text{Header})$ `appendToFile`) | `tests/lib/7z/stream_editor_fs.sml` (editor + zero-recompression raw-folder proof) |
| **M10** | `lib/7z`: `SevenZipFs` | `lib/7z/seven_zip_fs{_sig,}.sml` (single-pass solid extraction, Zip-Slip + POSIX `S_IFLNK` symlink-jail + `AntiItemPolicy`, deterministic `packDir`/`packPaths`) | `tests/lib/7z/stream_editor_fs.sml` (filesystem & security section) |
| **M11** | Property suites, 16 MiB bomb proof, benchmarks & live 5-engine `sevenzipconf` | `tests/lib/7z/{props,bench}.sml`, `tests/runner/{7z-bomb-bound,sevenzipconf}.sml` (`--no-oracle` embedded `libarchive` + Commons Compress fixtures + live `7z`/`bsdtar`/`unar`/`py7zr`/`xz`) | `7z/@bomb-bound` 15/15 in 16 MiB heap; `bin/rune-external sevenzipconf` 100% pass; `-O2 --count` baseline recorded |
| **M12** | 3 `RuneOnly` examples, wiring, docs & full regression | `examples/7z/*`, `Makefile`, `AGENTS.md`, `tests/runner/{tools,exampleprojects,external-main}.sml`, `make docs && make check-docs` | All `compress`/`archive`/`zip`/`arj`/`lha`/`7z`/downstream tests & docs 100% green |

---

## Architecture & Key Design Decisions

### D1: Clean Boundary Between `lib/compress`, `lib/archive`, and `lib/7z`

Every reusable compression algorithm, filter, and shared archive primitive goes
into the lowest appropriate library with zero upward coupling and zero Tier-A
compiler churn:

```
  lib/binary   lib/collections   lib/unicode   lib/digest   lib/random   lib/calendar   lib/pretty   lib/encoding (Utf16LE)
      |               |               |            |            |             |             |               |
      +-------+-------+               |            |            |             |             |               |
              |                       |            |            |             |             |               |
              v                       |            |            |             |             |               |
      lib/compress (Tier B Ordinary)  |            |            |             |             |               |
      - Crc32, Crc16, Adler32         |            |            |             |             |               |
      - Deflate, DeflateStream (+64)  |            |            |             |             |               |
      - Bzip2, Zstd, ArjLz, Lzh       |            |            |             |             |               |
      - [internal] LzmaCore           |            |            |             |             |               |
      - Lzma (refactored + 7z props)  |            |            |             |             |               |
      - Lzma2 (NEW: LZMA2 framing)    |            |            |             |             |               |
      - Bcj (NEW: 11 filters + BCJ2)  |            |            |             |             |               |
      - Ppmd (NEW: PPMd7 Variant H)   |            |            |             |             |               |
              |                       |            |            |             |             |               |
              |   +-------------------+------------+------------+-------------+             |               |
              |   |                                                                         |               |
              |   v                                                                         |               |
              |  lib/archive (RuneOnly shared archive foundation)                           |               |
              |  - ArchiveIo (+ NEW concatSources for .7z.001/.z01 split volumes)           |               |
              |  - ArchivePath, ArchiveTime (NTFS FILETIME ticks!), ArchiveFs               |               |
              |  - ArchiveAes (NEW: FIPS 197 AES-128/192/256 + CBC + LE-CTR;                |               |
              |                deduplicated out of lib/zip/zip_crypto.sml!)                 |               |
              |     |                    |                 |                 |              |               |
              +--+--+--------+-----------+-----------------+-----------------+--------------+---------------+
                 |           |                             |                 |
                 v           v                             v                 v
             lib/zip      lib/arj                       lib/lha          lib/7z (NEW, RuneOnly)
          (refactored    (unchanged)                  (unchanged)        - SevenZipFormat
          onto ArchiveAes)                                               - SevenZipCrypto
                                                                         - SevenZip
                                                                         - SevenZipStream
                                                                         - SevenZipEditor
                                                                         - SevenZipFs
```

- **Why `Lzma2`, `Bcj`, and `Ppmd` belong in `lib/compress`:**
  1. `Lzma2` and `Bcj` (`X86`, `Arm`, `ArmThumb`, `Arm64`, `PowerPc`, `Sparc`,
     `Ia64`, `RiscV`, `Delta`) are 100% container-independent and are the EXACT
     codecs specified by the **XZ file format** (`.xz` / `.tar.xz`), so placing
     them in `lib/compress` makes a future `lib/xz` / `lib/tar` trivial.
  2. `Ppmd` (Dmitry Shkarin's PPMd Variant H / `PPMd7`) is a standalone
     general-purpose entropy/context-modeling compressor independent of the 7z
     container.
  3. `lib/compress` stays `requires binary collections end` (Tier B `Ordinary`)
     with all new files under `annotate "demand"`, so existing clients (`png`,
     `tiff`, `svg`, `pdf`, `zip`, `arj`, `lha`) pay zero compile-time or
     runtime overhead.
- **Why `ArchiveAes` and `ArchiveIo.concatSources` belong in `lib/archive` (and NOT `lib/digest`):**
  1. `lib/digest` is a Tier-A compiler library listed directly in `rune.build`
     and all compiler `.plan` files. Keeping `ArchiveAes` in `lib/archive`
     (which `lib/zip` ALREADY requires!) deduplicates AES across `lib/zip` and
     `lib/7z` (and future `lib/rar`) with **zero** compiler `.plan` or
     `lib-hosts` churn, and `annotate "demand"` ensures `lib/arj` and `lib/lha`
     never load AES.
  2. `ArchiveIo.concatSources` implements 64-bit random-access reading across
     contiguous split volume files (`.7z.001`, `.7z.002`, ...) using binary
     search over cumulative volume offsets -- reusable for both `lib/7z` and
     future split ZIP support.
- **Why `lib/7z` is named `lib/7z` with `SevenZip*` SML modules:**
  1. Rune's `BuildFile.pathChar` (`Char.isAlphaNum c orelse ...`), `Makefile`
     (`$(filter 7z,$(1))`), `runedoc`, and `rune-test` all natively support
     library directory name `7z` (`--library 7z`, `lib/7z/`, `docs/lib/7z/`,
     `examples/7z/`).
  2. Standard ML '97 identifiers must begin with an ASCII letter, so the six
     exported structures and signatures are named `SevenZipFormat` /
     `SEVEN_ZIP_FORMAT`, `SevenZipCrypto` / `SEVEN_ZIP_CRYPTO`, `SevenZip` /
     `SEVEN_ZIP`, `SevenZipStream` / `SEVEN_ZIP_STREAM`, `SevenZipEditor` /
     `SEVEN_ZIP_EDITOR`, and `SevenZipFs` / `SEVEN_ZIP_FS`.

### D2: `RuneOnly` Policy for `lib/7z` and `examples/7z/`

- `lib/compress` remains Tier B `Ordinary` (100% Basis-only, no `Int` width
  assumptions, pure 7-bit ASCII, zero `_prim`).
- `lib/archive`, `lib/7z`, and the three standalone example projects under
  `examples/7z/` follow the `RuneOnly` policy (matching `lib/archive`,
  `lib/zip`, `lib/arj`, `lib/lha` in `AGENTS.md`). `lib/7z` is wired into
  `Makefile` (`REPL_LIBS`, `docs_lib`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`,
  `bin/rune-external`) and `tests/runner/{tools,exampleprojects,external-main}.sml`
  with zero `.plan` or `tests/runner/libhosts.sml` edits.

### D3: Shared `LzmaCore` Refactoring & Full `Lzma2` Codec (`lib/compress`)

1. **Internal `lib/compress/lzma_core.sml`:**
   - Extracts the LZMA1 range coder, probability tables (`isMatch`, `isRep`,
     `isRepG0..G2`, `isRep0Long`, `posSlot`, `posSpecial`, `align`, literal
     coders, len/repLen coders), rep distances `rep0..rep3`, state machine
     (`0..11`), match finder, and circular sliding dictionary from
     `lib/compress/lzma.sml`.
   - Exposes internal mutable operations required by **both** `Lzma` and
     `Lzma2`:
     - `resetState` (resets probs + state `0` + `rep0..3 = 0` while **preserving
       the sliding dictionary** -- critical for LZMA2 chunk control `0xA0..0xDF`!),
     - `resetDict` (clears dictionary for LZMA2 `0x01` / `0xE0..0xFF`),
     - `setProps` (updates `(lc, lp, pb)` and reallocates literal probs while
       preserving dictionary for LZMA2 `0xC0..0xDF`),
     - `feedUncompressed` (appends raw uncompressed LZMA2 `0x01`/`0x02` chunk
       bytes directly into the LZMA1 sliding dictionary so subsequent LZMA
       chunks can match back into them!),
     - Bounded chunked range decode/encode with exact `uncompressedSize`
       termination (no EOPM needed in LZMA2 chunks or 7z known-size LZMA1!).
   - `Lzma :> LZMA` keeps 100% API compatibility and adds three 7z-convenience
     functions: `encodeProps5`, `decodeProps5`, and `newRawDeflater`.
2. **Public `Lzma2 :> LZMA2`:**
   - **Dictionary size property byte (`0..40`):**
     - `p < 40`: `dictSize = (2 + (p mod 2)) * 2^(p div 2 + 11)` (4 KiB .. 3 GiB);
     - `p = 40`: `dictSize = 0xFFFFFFFF` (4 GiB - 1);
     - `p > 40`: rejected with `Deflate.CompressError {code = "LZMA2-HEADER", ...}`.
   - **Chunk framing (exact XZ / 7-Zip spec):**
     - `0x00`: End-of-payload marker (`finished = true`).
     - `0x01`: Uncompressed chunk + dictionary reset (`u16BE(uncompSize - 1)` +
       raw bytes, `1..65536` B).
     - `0x02`: Uncompressed chunk keeping dictionary (`u16BE(uncompSize - 1)` +
       raw bytes, `1..65536` B).
     - `0x80..0xFF`: LZMA1 chunk:
       - `uncompSize = (((ctrl & 0x1F) << 16) | u16BE) + 1` (`1..2,097,152` B),
       - `packSize = u16BE + 1` (`1..65,536` B),
       - Action bits `(ctrl >> 5) & 3`:
         - `0` (`0x80..0x9F`): keep dict, keep state & props;
         - `1` (`0xA0..0xBF`): keep dict, reset state;
         - `2` (`0xC0..0xDF`): keep dict, reset state + read 1-byte new props;
         - `3` (`0xE0..0xFF`): reset dict + reset state + read 1-byte new props.
       - Rejects `ctrl in 0x03..0x7F`, rejects missing initial dictionary reset
         on first chunk (`0x02` / `0x80..0xDF` before first reset), and rejects
         exact `packSize` consumption mismatch!
   - **Encoder fallback:** When an LZMA1 chunk does not shrink a block (e.g.
     random/incompressible input), automatically emits an uncompressed `0x01`
     or `0x02` chunk (<= 64 KiB each) just like official `7z` / `xz`!

### D4: Reversible Executable & Signal Filters (`Bcj` + 4-Stream `BCJ2`) in `lib/compress`

All 11 single-stream filters + 4-stream `BCJ2`, verified byte-for-byte against
7-Zip's `C/Bra.c`, `C/Bra86.c`, `C/BraIA64.c`, `C/Delta.c`, and `C/Bcj2.c`:

1. **Single-stream filters (`Bcj.filter`):**
   - `X86` (`03 03 01 03`): x86 `0xE8` CALL / `0xE9` JMP relative <-> absolute
     32-bit address conversion with exact 5-byte sliding mask (`prevMask`,
     `prevPos`) handling MSB `0x00`/`0xFF` sign-extension filter and optional
     32-bit `startOffset`.
   - `Arm` (`03 03 05 01`): 4-byte aligned ARM little-endian `0xEB` BL branch.
   - `ArmThumb` (`03 03 07 01`): 2-byte aligned ARM Thumb-2 32-bit BL pair
     (`0xF000`/`0xF800`).
   - `Arm64` (`0A`): 7-Zip 23.00+ / XZ 5.4+ 4-byte aligned AArch64 `BL`
     (`0x94000000`) and `ADRP` (`0x90000000`) filter!
   - `PowerPc` (`03 03 02 05`): 4-byte aligned big-endian PPC `0x48..0x4B`
     branch (`AA=0, LK=1`).
   - `Sparc` (`03 03 08 05`): 4-byte aligned big-endian SPARC `0x40000000` /
     `0x7FFFFFFF` CALL filter.
   - `Ia64` (`03 03 04 01`): 16-byte aligned Itanium bundle branch-slot filter.
   - `RiscV` (`0B`): 7-Zip 24.05+ / XZ 5.6+ 2-byte aligned RISC-V `JAL` /
     `AUIPC` filter.
   - `Delta of int` (`03`, distance `1..256` encoded as 1-byte `dist - 1`):
     byte-wise delta encoding/decoding with 256-byte rolling state.
   - `Swap2` (`02 03 02`) & `Swap4` (`02 03 04`): 16-bit and 32-bit byte-order
     reversal (preserving any trailing 1..3 bytes verbatim).
   - Streaming state (`newEncoder`, `newDecoder`, `processChunk`, `finish`)
     handles chunk boundaries cleanly across unaligned instruction lengths
     (holding at most 15 lookahead bytes across chunks).
2. **4-stream `BCJ2` (`03 03 01 1B`):**
   - Splits an x86 stream into four independent streams (`main`: instructions +
     non-branch bytes; `call`: big-endian 32-bit absolute `0xE8` targets;
     `jump`: big-endian 32-bit absolute `0xE9`/`0x0F 0x80..0x8F` targets;
     `range`: binary range-coded decision stream using 258 adaptive
     11-bit probabilities!).
   - Both `decodeBcj2` (enforcing `outSize` and `maxOutput`, guarding against
     premature end of any of the 4 input streams) and `encodeBcj2`!

### D5: Pure Standard ML `Ppmd` (`PPMd7` Variant H) in `lib/compress`

- Implements Dmitry Shkarin's **PPMd Variant H (`PPMd7`)** matching 7-Zip's
  `C/Ppmd7.c`, `C/Ppmd7Dec.c`, and `C/Ppmd7Enc.c` (7z Method ID `03 04 01`):
  - Exact 5-byte 7z property codec: `[order: u8 (2..64)][memSize: u32LE]`
    (default `order = 6`, `memSize = 4 MiB` on encode; supports `2..64` and
    `2 KiB .. maxMemBytes` on decode).
  - Pre-allocation bomb guard: enforces `memSize <= maxMemBytes` (default
    `64 MiB`) **before** allocating the PPMd7 arena!
  - Safe index-based SML sub-allocator (12-byte unit arena modeled over flat
    arrays -- zero raw pointers, 100% bounds-checked, deterministic across
    32-bit and 64-bit VMs), complete SEE2 secondary escape estimation,
    carryless range coder, and exact `uncompressedSize` + `maxOutput`
    termination.
  - Supports both `compress7z` / `decompress7z` (whole-buffer) and bounded
    streaming decode/encode (`new7zInflater` / `new7zDeflater`).

### D6: Complete 7z Container Format & Coder DAG (`SevenZipFormat`)

Verified byte-for-byte against official `DOC/7zFormat.txt`, `7-Zip 23.01`,
`libarchive`, and `Apache Commons Compress`:

1. **Signature Header & SFX Stubs:**
   - 32-byte `SignatureHeader` (`37 7A BC AF 27 1C`, version `0.4`,
     `startHeaderCRC`, `nextHeaderOffset`, `nextHeaderSize`, `nextHeaderCRC`).
   - Empty archive (`nextHeaderOffset = 0, nextHeaderSize = 0, nextHeaderCRC = 0`)
     accepted cleanly.
   - SFX stub scanner scans forward up to `maxScanBytes` (default `4 MiB`, `0`
     in `strictLimits`), verifying magic + `major = 0` + `startHeaderCRC` +
     in-bounds `NextHeader` + `nextHeaderCRC`, preserving `prefixLength` /
     `prefixBytes`.
2. **Full Property Tree (`0x00`..`0x19`) & `REAL_UINT64`:**
   - Exact `REAL_UINT64` bit-prefix LE decoder/encoder (`0 .. 2^64 - 1` via
     `IntInf.int`).
   - Parses and emits `kHeader` (`0x01`), `kArchiveProperties` (`0x02`),
     `kAdditionalStreamsInfo` (`0x03`), `kMainStreamsInfo` (`0x04`),
     `kFilesInfo` (`0x05`), `kPackInfo` (`0x06`), `kUnpackInfo` (`0x07`),
     `kSubStreamsInfo` (`0x08`), `kSize` (`0x09`), `kCRC` (`0x0A`),
     `kFolder` (`0x0B`), `kCodersUnpackSize` (`0x0C`), `kNumUnpackStream`
     (`0x0D`), `kEmptyStream` (`0x0E`), `kEmptyFile` (`0x0F`), `kAnti`
     (`0x10`), `kName` (`0x11`), `kCTime` (`0x12`), `kATime` (`0x13`),
     `kMTime` (`0x14`), `kWinAttributes` (`0x15`), `kComment` (`0x16`),
     `kEncodedHeader` (`0x17`), `kStartPos` (`0x18`), `kDummy` (`0x19`), plus
     lossless preservation of any unknown archive or file properties!
   - Handles `external = 1` references into `kAdditionalStreamsInfo` safely.
   - Handles nested `kEncodedHeader` (compressed and/or AES-256 encrypted
     metadata headers!) up to `maxHeaderChainDepth = 4`.
3. **General Multi-Stream Folder Coder DAG:**
   - Models arbitrary coder pipelines and DAGs:
     - Single coders (`Copy`, `LZMA`, `LZMA2`, `PPMd`, `BZip2`, `Deflate`,
       `Deflate64`, `Zstd`),
     - Chained filters + compressors + encryption (`[BCJ -> LZMA2 -> 7zAES]`,
       `[Delta -> LZMA2]`, `[ARM64 -> LZMA2]`, `[Swap2 -> LZMA]`, etc.),
     - Multi-input **`BCJ2`** 4-stream DAGs (`[LZMA2, LZMA2, LZMA2, Copy] ->
       BCJ2`, with optional `7zAES` per packed stream!).
   - Validates every folder DAG (bounds, no cycles, single unbound output,
     `coders <= maxCodersPerFolder`, `unpackSize <= maxFolderUncompressed`)
     BEFORE executing any coder.
   - Preserves unknown/custom method IDs losslessly via `CustomMethod of
     Word8Vector.vector` (allowing inspection and raw folder copying via
     `SevenZipEditor`!).
4. **POSIX Mode & Symlink Extension (`kWinAttributes`):**
   - Decodes Windows attributes (`low 16 bits`: ReadOnly `0x01`, Hidden `0x02`,
     System `0x04`, Directory `0x10`, Archive `0x20`).
   - Recognizes 7-Zip/p7zip's standard POSIX extension bit (`0x8000`): when
     `(winAttrs & 0x8000) <> 0`, extracts POSIX `st_mode = (winAttrs >> 16) &
     0xFFFF`!
   - When `st_mode & 0xF000 = 0xA000` (`S_IFLNK`), treats the entry's UTF-8
     payload bytes as the symlink target (`EntrySymlink`), matching `7zz`,
     `p7zip`, `libarchive`, and `py7zr`!
   - Encodes POSIX mode + `0x8000` flag and symlink target payloads identically
     on write!

### D7: Encryption (`SevenZipCrypto`, `06 F1 07 01` `7zAES`)

- Full bidirectional compatibility with `7z a -pPASS` and `7z a -mhe=on -pPASS`:
  - Parses and encodes the variable-length 1..34-byte `7zAES` property block
    (`numCyclesPower`, `saltSize`, `ivSize`, `salt`, `iv` zero-padded to 16 B).
  - UTF-16LE password encoding via `Encoding.encodeString (Encoding.Utf16LE,
    password)`.
  - Exact `2^numCyclesPower`-round SHA-256 KDF (plus `numCyclesPower = 63`
    raw-key fast path), with a tight low-allocation inner loop and default
    `maxKdfCyclesPower = 24` DoS cap on read (and default `kdfCyclesPower = 19`
    matching `7-Zip` on write, configurable for fast unit tests).
  - Zero-padded AES-256-CBC via `ArchiveAes`, trimming decrypted output cleanly
    to the folder's declared `unpackSize`.
  - Clean structured errors: `PasswordRequired` when opening an
    encrypted-header archive or reading an encrypted entry without a password,
    and `WrongPassword` when decryption fails header/CRC verification.

### D8: Solid Blocks, Streaming (`SevenZipStream`), Surgical Updating (`SevenZipEditor`), and Multi-Volume `.7z.001`

1. **Single-Pass Solid-Block Architecture (Zero $O(N^2)$ Blowup):**
   - `SevenZip.extractEntries`, `SevenZip.streamAll`, `SevenZipStream.newReader`,
     and `SevenZipFs.extractToDir` group entries by `folderIndex` and decode
     each needed solid block **exactly once** in a single streaming pass,
     slicing each member's byte span and verifying per-file CRC-32 on the fly
     in $O(1)$ per-file memory!
   - Creation supports four explicit `solid_mode` strategies: `NonSolid`,
     `Solid`, `SolidByExtension`, and `SolidLimit of {maxFiles : int, maxBytes
     : IntInf.int}` (default `SolidLimit {maxFiles = 256, maxBytes = 16 MiB}`
     -- high compression ratio while keeping random access and surgical updates
     fast!).
2. **Surgical Lossless Updating (`SevenZipEditor`):**
   - **Untouched folders (both non-solid AND solid blocks with no deletions or
     replacements inside):** raw packed stream bytes are copied verbatim via
     `ArchiveIo.copyRange` with **zero decompression or recompression**!
   - **Metadata-only edits (`rename`, `stripPaths`, `setMetadata`, toggling
     `compressHeaders`/`encryptHeaders`):** rewrite ONLY the footer `Header` /
     `EncodedHeader` while copying 100% of packed streams raw!
   - **Partially edited solid blocks:** unpack and repack ONLY the affected
     solid folder(s); all unaffected solid folders remain byte-for-byte
     untouched!
   - **`appendToFile` ($O(\Delta + \text{Header})$):** seeks directly to the
     existing footer `nextHeaderOffset`, writes only the new folder(s)' packed
     streams and the updated footer header, and atomically backpatches the
     32-byte `SignatureHeader` at offset 0 (falling back to `commitAtomic` if
     an SFX prefix or non-standard layout is present).
   - **`commitAtomic`:** always writes via `ArchiveIo.withAtomicFile` (sibling
     temp + atomic `OS.FileSys.rename`).
3. **Multi-Volume Split Archives (`.7z.001`, `.7z.002`, ...):**
   - Read: `SevenZip.openVolumes` / `SevenZip.openFile` (auto-discovering
     `.7z.001`..`.7z.NNN` when given a `.001` path!) builds a seamless 64-bit
     virtual source via `ArchiveIo.concatSources`.
   - Write: `SevenZip.createVolumes` and `SevenZipStream.writeVolumes` split
     the output byte stream cleanly across `base.7z.001`, `base.7z.002`, ...
     at `volumeSize` bytes (interoperable with `7z x` and `7z a -v`).

### D9: Security-First Defaults Against All 7z, Codec & Crypto Attack Classes

| Attack Class | Reference / Vector | Defense in `lib/compress`, `lib/archive` & `lib/7z` |
|---|---|---|
| High-ratio `LZMA2`/`LZMA1`/`PPMd7`/`Deflate`/`BZip2` decompression bombs | < 1 KiB -> gigabytes | Per-entry (`maxEntryUncompressed = 256 MiB`), per-folder (`maxFolderUncompressed = 256 MiB`), archive-total (`maxTotalUncompressed = 1 GiB`), entry-count (`maxEntries = 65536`), and compression-ratio (`maxCompressionRatio = 1000` above `1 MiB`) caps enforced before and during decoding. |
| Crafted `LZMA1`/`LZMA2` 4 GiB dictionary OOM bomb (`dictProp = 40`) | CVE-class header OOM | `maxDictSize` (default `64 MiB`) checked BEFORE allocating the dictionary array (`"LZMA-DICT-LIMIT"` / `HeaderLimitExceeded`). |
| Crafted `PPMd7` 2 GiB memory OOM bomb (`memSize = 0x7FFFFFFF`) | PPMd sub-allocator OOM | `maxPpmdMemBytes` (default `64 MiB`) checked BEFORE allocating the PPMd arena (`"PPMD-MEM-LIMIT"` / `HeaderLimitExceeded`). |
| Crafted `7zAES` `numCyclesPower = 62` CPU-exhaustion DoS | $2^{62}$ SHA-256 rounds | `maxKdfCyclesPower` (default `24`, i.e., `16,777,216` rounds max) checked BEFORE KDF (`KdfLimitExceeded`). |
| Crafted `EncodedHeader` OOM / recursive nesting bomb | `unpackSize = 2 GiB` or depth > 4 | `maxHeaderBytes` (default `16 MiB`) and `maxHeaderChainDepth` (default `4`) enforced BEFORE decoding any `EncodedHeader` (`HeaderLimitExceeded`). |
| Crafted Folder Coder DAG cycle / explosion | Cyclic `BindPairs` or 10,000 coders | `maxCodersPerFolder` (default `16`), `totalInStreams <= 32`, `totalOutStreams <= 32`, strict topological DAG verification (`CorruptHeader`). |
| `BCJ2` 4-stream mismatch / buffer amplification | Truncated call/jump/range streams | Exact `outSize` and `maxOutput` caps enforced on every emitted byte (`"OUTPUT-LIMIT"` / `"TRUNCATED"`). |
| Entry-count metadata flood (`numFiles = 10_000_000`) | Header OOM before reading names | `maxEntries` checked immediately upon decoding `numFiles` (`EntryLimitExceeded`). |
| Fake `37 7A BC AF 27 1C` SFX scan DoS | Decoy magic bytes in large binary | `maxScanBytes` (default `4 MiB`, `0` in `strictLimits`) + full `startHeaderCRC` + `nextHeaderCRC` verification. |
| Zip-Slip traversal (`../../evil`, `C:\evil`, NUL in UTF-16LE `kName`) | Snyk Zip Slip | Decodes UTF-16LE strictly, then enforces `ArchivePath.validateSafePath` and `ArchiveFs.mkdirsSafe` canonical containment (`UnsafePath`). |
| Two-entry POSIX `S_IFLNK` symlink-jail escape (`lnk -> ../../tmp` + `lnk/pwn`) | Unix 7z symlink attack | `SevenZipFs` defaults to `symlinks = SymlinkReject`; under `SymlinkExtractSafe`, targets verified via `ArchivePath.isSafeRelativeSymlinkTarget` and `mkdirsSafe` refuses symlink traversal. |
| Malicious `kAnti` deletion marker wiping host files | 7z incremental anti-items | `SevenZipFs` defaults to `antiItems = AntiIgnore` (never deletes host files unless caller explicitly opts into `AntiDeleteSafe` confined strictly inside `destDir`!). |

### D10: Reproducible Deterministic Builds Mode

`SevenZip.reproducibleWriteOptions`:
- Sorts entries in deterministic lexicographic UTF-8 byte order,
- Uses `LZMA2` (`dictSize = 1 MiB`) with `Solid` (or explicit `solidMode`) and
  compressed headers (`compressHeaders = true`),
- Pins `MTime` to `1980-01-01T00:00:00Z` (or `fixedTime`), omits `CTime` /
  `ATime`, emits canonical POSIX permissions (`0644` file / `0755` dir /
  `0777` symlink), and (when encrypted with an explicit deterministic
  salt/IV override for testing) produces bit-for-bit identical `.7z` bytes
  across runs.

### D11: Explicit Non-Goals (Scope Discipline)

1. **No Windows NTFS Alternate Data Streams (`kAltStreams`) or Windows ACL
   security descriptors (`kNtSecurity`):** Unknown property IDs are preserved
   losslessly in `unknownProperties` without making Windows-specific OS calls.
2. **No proprietary/rare external 7z-zstd plugin codecs (`LZ4`, `LZ5`,
   `Lizard`, `Brotli`, `FLZMA2`):** Note standard **Zstandard (`04 F7 11 01`)**
   IS supported out of the box via `lib/compress`'s existing `Zstd`! Any other
   unknown method ID is preserved as `CustomMethod` and copied raw by
   `SevenZipEditor`.
3. **No executable SFX stub generation:** `lib/7z` reads, validates, preserves,
   replaces, and strips SFX stubs (`prefixBytes` / `setPrefix`) without
   bundling ELF/PE binaries.
4. **No `.xz` / `.tar` containers in this roadmap:** `Lzma2` and `Bcj` live in
   `lib/compress` specifically so a future `lib/xz` + `lib/tar` can build
   directly on top of them cleanly.

### D12: Verification, Oracle Availability & Quality Bar

Every milestone must pass before dependent milestones close:
- Pure 7-bit ASCII across all `.sml`, `.build`, and `.md` files; zero `_prim`;
  no top-level `open`; zero compiler warnings (`RUNE_LINT=2`).
- `make docs && make check-docs` passes across `lib/compress`, `lib/archive`,
  `lib/zip`, and `lib/7z`.
- **Dual-mode conformance (`bin/rune-external sevenzipconf`):**
  - `--no-oracle` runs 100% deterministically offline using embedded official
    `libarchive` & `Apache Commons Compress` golden fixtures (Copy, LZMA1,
    LZMA2, BZip2, Deflate, PPMd, Delta+LZMA2, BCJ+LZMA2, BCJ2+LZMA2,
    ARM/ARM64/PPC/SPARC/IA64, empty archive, symlinks, encrypted payloads,
    encrypted headers).
  - Default mode auto-detects installed host oracles (`7zz`/`7z` 23.01,
    `bsdtar`/`libarchive` 3.7.2, `unar`/`lsar` 1.10+, `python3` with `py7zr`,
    optional `xz`) and external corpora (`--libarchive-dir`, `--commons-dir`,
    `--corpus-dir`), running live bidirectional differential tests for each
    detected engine and reporting `SKIP` with install commands (`sudo apt-get
    install 7zip libarchive-tools unar python3-py7zr xz-utils`) for absent
    ones.
  - `--require-oracles` fails if `7z`/`7zz`, `bsdtar`, `unar`, or `py7zr` is
    missing.
- 16 MiB fixed-heap `7z/@bomb-bound` (`--heap-size 16777216`) rejects all 15
  adversarial attack classes cleanly.
- `tests/lib/7z/bench.sml` records deterministic `-O2 --count` baselines.
- Full regression green across `lib/compress/*`, `lib/archive/*`, `lib/zip/*`,
  `lib/arj/*`, `lib/lha/*`, `lib/7z/*`, `lib/examples/{zip,arj,lha,7z}/*`,
  `examples/inventory`, `zipconf`, `arjconf`, `lhaconf`, `sevenzipconf`, and
  downstream `lib/{png,tiff,svg,pdf}/*`.

---

## Public Signatures (Pure SML '97)

### Part A: Extensions & Refactoring in `lib/archive` (`RuneOnly`, `requires binary collections unicode calendar end`)

#### A.1 Additive Multi-Volume Concatenation in `lib/archive/archive_io_sig.sml` (`ARCHIVE_IO`)

```sml
  (* `concatSources srcs` creates a virtual 64-bit random-access source spanning `srcs` in order (e.g. `.7z.001`..`.7z.NNN`).

     Closing the concatenated source closes every underlying volume source. *)
  val concatSources : source list -> source
```

#### A.2 New `lib/archive/archive_aes_sig.sml` (`ARCHIVE_AES`)

```sml
(* Pure Standard ML FIPS 197 AES-128 / AES-192 / AES-256 block cipher,
   CBC mode (used by 7z `7zAES`), and little-endian 1-based CTR mode (used by
   ZIP WinZip AE-1 / AE-2).

   Area: Compression *)
signature ARCHIVE_AES =
sig
  (* Expanded FIPS 197 AES round-key schedule (10, 12, or 14 rounds). *)
  type key

  (* Mutable streaming AES-CBC encryption or decryption state. *)
  type cbc_state

  (* Raised on invalid AES key length (must be 16, 24, or 32 bytes), invalid IV length (must be 16 bytes), or non-block-aligned CBC input. *)
  exception AesError of {code : string, message : string}

  (* `expandKey rawKey` expands a 16-, 24-, or 32-byte key into an AES key schedule.

     Raises: `AesError` with `"AES-KEY-LEN"` if `Word8Vector.length rawKey` is not 16, 24, or 32. *)
  val expandKey : Word8Vector.vector -> key

  (* `encryptBlock (k, plain16)` encrypts one 16-byte block under `k` (FIPS 197 Cipher). *)
  val encryptBlock : key * Word8Vector.vector -> Word8Vector.vector

  (* `decryptBlock (k, cipher16)` decrypts one 16-byte block under `k` (FIPS 197 InvCipher).

     Example: `let val k = expandKey (Word8Vector.tabulate (16, Word8.fromInt)) val p = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 17)) in decryptBlock (k, encryptBlock (k, p)) = p end` *)
  val decryptBlock : key * Word8Vector.vector -> Word8Vector.vector

  (* `encryptBlockInto (k, src, dst)` encrypts 16 bytes from `src` into `dst` with zero allocation. *)
  val encryptBlockInto : key * Word8Array.array * Word8Array.array -> unit

  (* `decryptBlockInto (k, src, dst)` decrypts 16 bytes from `src` into `dst` with zero allocation. *)
  val decryptBlockInto : key * Word8Array.array * Word8Array.array -> unit

  (* `cbcEncryptZeroPad {key, iv, data}` encrypts `data` under AES-CBC, zero-padding the final partial block to 16 bytes (7z `7zAES` framing). *)
  val cbcEncryptZeroPad : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `cbcDecrypt {key, iv, data}` decrypts 16-byte-aligned ciphertext `data` under AES-CBC.

     Raises: `AesError` with `"AES-BLOCK-LEN"` if `Word8Vector.length data mod 16 <> 0`. *)
  val cbcDecrypt : {key : key, iv : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `newCbcState {key, iv}` allocates streaming AES-CBC state initialized with 16-byte `iv`. *)
  val newCbcState : {key : key, iv : Word8Vector.vector} -> cbc_state

  (* `cbcEncryptBlocks (st, sl)` encrypts 16-byte-aligned slice `sl` in streaming CBC mode, advancing `st`. *)
  val cbcEncryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `cbcDecryptBlocks (st, sl)` decrypts 16-byte-aligned slice `sl` in streaming CBC mode, advancing `st`. *)
  val cbcDecryptBlocks : cbc_state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `ctrCryptLE {key, initialCounter, data}` applies little-endian 128-bit counter-mode AES keystream (WinZip AE-1/AE-2 starts at `1`). *)
  val ctrCryptLE : {key : key, initialCounter : IntInf.int, data : Word8Vector.vector} -> Word8Vector.vector
end
```

---

### Part B: Extensions & Refactoring in `lib/compress` (Tier B `Ordinary`, `requires binary collections end`)

#### B.0 Updated `lib/compress/library.build`

Add `structure Lzma2, signature LZMA2`, `structure Bcj, signature BCJ`, and
`structure Ppmd, signature PPMD` to `exports`, and add internal `lzma_core.sml`
(before `lzma_sig.sml`), `lzma2_sig.sml`, `lzma2.sml`, `bcj_sig.sml`,
`bcj.sml`, `ppmd_sig.sml`, and `ppmd.sml` under `annotate "demand"`.

#### B.1 Additive 7z Helpers on `lib/compress/lzma_sig.sml` (`LZMA`)

```sml
  (* `encodeProps5 props` encodes `{lc, lp, pb, dictSize}` into the 5-byte 7z / `.lzma` property header. *)
  val encodeProps5 : props -> Word8Vector.vector

  (* `decodeProps5 v` decodes a 5-byte 7z / `.lzma` property header into `props`.

     Raises: `Deflate.CompressError` with `"LZMA-HEADER"` if length <> 5 or property byte >= 225. *)
  val decodeProps5 : Word8Vector.vector -> props

  (* `newRawDeflater opts` allocates a streaming raw LZMA1 encoder (no container header, suitable for 7z Method `03 01 01`). *)
  val newRawDeflater : encode_options -> deflater
```

#### B.2 New `lib/compress/lzma2_sig.sml` (`LZMA2`)

```sml
(* Pure Standard ML LZMA2 framing codec (7z Method `21` and XZ LZMA2 filter).

   Shares the underlying LZMA1 engine with `Lzma` via internal `LzmaCore`,
   supporting all five LZMA2 chunk control types (end-of-payload `0x00`,
   uncompressed chunks `0x01`/`0x02`, and LZMA1 chunks `0x80..0xFF` with
   dictionary-preserving state and property resets), bounded dictionary
   allocation (`maxDictSize`), and bounded output (`maxOutput`).

   Area: Compression *)
signature LZMA2 =
sig
  (* Mutable streaming LZMA2 decoder state. *)
  type inflater

  (* Mutable streaming LZMA2 encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming LZMA2 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for LZMA2 compression. *)
  type encode_options = {
    props : Lzma.props,
    level : Deflate.level
  }

  (* Default LZMA2 encode options: `Lzma.defaultProps` (`lc=3, lp=0, pb=2, dictSize=1 MiB`), `Deflate.Default`. *)
  val defaultEncodeOptions : encode_options

  (* Options for bounded LZMA2 decompression. *)
  type decode_options = {
    dictProp : Word8.word,
    maxOutput : IntInf.int option,
    maxDictSize : int option
  }

  (* `encodeDictSizeProp dictSize` encodes `dictSize` into the 1-byte LZMA2 dictionary size property (`0..40`).

     Example: `decodeDictSizeProp (encodeDictSizeProp 1048576) = IntInf.fromInt 1048576` *)
  val encodeDictSizeProp : int -> Word8.word

  (* `decodeDictSizeProp propByte` decodes 1-byte LZMA2 property `0..40` into exact dictionary byte size (`4096 .. 4294967295`).

     Raises: `Deflate.CompressError` with `"LZMA2-HEADER"` if `propByte > 0wx28`.

     Example: `decodeDictSizeProp 0w0 = IntInf.fromInt 4096 andalso decodeDictSizeProp 0w40 = IntInf.fromString "4294967295"` *)
  val decodeDictSizeProp : Word8.word -> IntInf.int

  (* `defaultDecodeOptions dictProp` builds safe default decode options for 1-byte `dictProp`. *)
  val defaultDecodeOptions : Word8.word -> decode_options

  (* `compress opts data` compresses `data` into a complete LZMA2 stream terminated by `0x00`, returning `{data, dictProp}`.

     Example: `let val {data, dictProp} = compress defaultEncodeOptions (Byte.stringToBytes "lzma2 test lzma2 test") in decompress dictProp data = Byte.stringToBytes "lzma2 test lzma2 test" end` *)
  val compress : encode_options -> Word8Vector.vector -> {data : Word8Vector.vector, dictProp : Word8.word}

  (* `decompress dictProp data` decompresses an LZMA2 stream under `defaultDecodeOptions dictProp`. *)
  val decompress : Word8.word -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses an LZMA2 stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decompresses one LZMA2 stream from `sl`, returning `{data, consumed}`. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a constant-memory streaming LZMA2 decoder, checking `maxDictSize` BEFORE allocation. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` reached the `0x00` end-of-payload marker cleanly. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion flag of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a constant-memory streaming LZMA2 encoder and returns `(def, dictProp)`. *)
  val newDeflater : encode_options -> deflater * Word8.word

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns completed LZMA2 chunks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes buffered bytes, emits the `0x00` terminator, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion flag of `def`. *)
  val deflaterStats : deflater -> stats
end
```

#### B.3 New `lib/compress/bcj_sig.sml` (`BCJ`)

```sml
(* Pure Standard ML reversible pre-compression executable and signal filters
   (7z and XZ BCJ x86/ARM/ARMThumb/ARM64/PPC/SPARC/IA64/RISC-V, Delta,
   Swap2/Swap4, and 4-stream BCJ2).

   Area: Compression *)
signature BCJ =
sig
  (* Single-stream reversible pre-compression filter identifier. *)
  datatype filter =
      X86          (* 7z 03 03 01 03: x86 E8/E9 CALL/JMP filter *)
    | Arm          (* 7z 03 03 05 01: ARM 32-bit LE BL filter *)
    | ArmThumb     (* 7z 03 03 07 01: ARM Thumb-2 BL filter *)
    | Arm64        (* 7z 0A: AArch64 BL/ADRP filter *)
    | PowerPc      (* 7z 03 03 02 05: PowerPC BE branch filter *)
    | Sparc        (* 7z 03 03 08 05: SPARC BE CALL filter *)
    | Ia64         (* 7z 03 03 04 01: Itanium 16-byte bundle branch filter *)
    | RiscV        (* 7z 0B: RISC-V JAL/AUIPC filter *)
    | Delta of int (* 7z 03: byte delta filter, distance 1..256 *)
    | Swap2        (* 7z 02 03 02: 16-bit byte-order swap *)
    | Swap4        (* 7z 02 03 04: 32-bit byte-order swap *)

  (* Mutable streaming state for single-stream filters. *)
  type state

  (* `encode (f, startOffset) data` applies forward filter `f` starting at virtual offset `startOffset`.

     Example: `decode (Delta 4, 0w0) (encode (Delta 4, 0w0) (Byte.stringToBytes "0123456789abcdef")) = Byte.stringToBytes "0123456789abcdef"` *)
  val encode : filter * Word32.word -> Word8Vector.vector -> Word8Vector.vector

  (* `decode (f, startOffset) data` applies inverse filter `f` starting at virtual offset `startOffset`.

     Example: `decode (Swap4, 0w0) (encode (Swap4, 0w0) (Byte.stringToBytes "ABCDEFGH12")) = Byte.stringToBytes "ABCDEFGH12"` *)
  val decode : filter * Word32.word -> Word8Vector.vector -> Word8Vector.vector

  (* `newEncoder (f, startOffset)` allocates a streaming forward filter state. *)
  val newEncoder : filter * Word32.word -> state

  (* `newDecoder (f, startOffset)` allocates a streaming inverse filter state. *)
  val newDecoder : filter * Word32.word -> state

  (* `processChunk (st, sl)` filters slice `sl`, holding any incomplete trailing instruction bytes in `st`. *)
  val processChunk : state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finish st` flushes any trailing unaligned bytes buffered in `st`. *)
  val finish : state -> Word8Vector.vector

  (* ---- 4-Stream BCJ2 (7z Method `03 03 01 1B`) ---- *)

  (* Four constituent streams of a BCJ2-encoded x86 binary. *)
  type bcj2_streams = {
    main : Word8Vector.vector,
    call : Word8Vector.vector,
    jump : Word8Vector.vector,
    range : Word8Vector.vector
  }

  (* `encodeBcj2 data` splits x86 binary `data` into 4 BCJ2 streams (`main`, `call`, `jump`, `range`).

     Example: `let val raw = Byte.stringToBytes "\232\016\000\000\000\144\233\032\000\000\000\195" in decodeBcj2 {streams = encodeBcj2 raw, outSize = IntInf.fromInt (Word8Vector.length raw), maxOutput = SOME (IntInf.fromInt 1024)} = raw end` *)
  val encodeBcj2 : Word8Vector.vector -> bcj2_streams

  (* `decodeBcj2 {streams, outSize, maxOutput}` reassembles a 4-stream BCJ2 payload to exact `outSize` bytes.

     Raises: `Deflate.CompressError` on `"OUTPUT-LIMIT"`, `"TRUNCATED"`, or malformed BCJ2 streams. *)
  val decodeBcj2 : {
    streams : bcj2_streams,
    outSize : IntInf.int,
    maxOutput : IntInf.int option
  } -> Word8Vector.vector
end
```

#### B.4 New `lib/compress/ppmd_sig.sml` (`PPMD`)

```sml
(* Pure Standard ML Dmitry Shkarin PPMd Variant H (`PPMd7`, 7z Method `03 04 01`)
   context-modeling compression and bounded decompression.

   Enforces both `maxMemBytes` (checked prior to allocating the PPMd7 arena)
   and `maxOutput` (checked on every emitted symbol).

   Area: Compression *)
signature PPMD =
sig
  (* Mutable streaming PPMd7 decoder state. *)
  type inflater

  (* Mutable streaming PPMd7 encoder state. *)
  type deflater

  (* PPMd7 parameters (`2 <= order <= 64`, `2048 <= memSize <= 2147483647`). *)
  type params = {
    order : int,
    memSize : int
  }

  (* Default PPMd7 parameters: `order = 6`, `memSize = 4194304` (4 MiB). *)
  val defaultParams : params

  (* Default PPMd7 memory allocation cap (`67108864` = 64 MiB) against crafted OOM headers. *)
  val defaultMaxMemBytes : int

  (* Options for bounded PPMd7 decompression. *)
  type decode_options = {
    params : params,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    maxMemBytes : int option
  }

  (* `encodeProps5 p` encodes `{order, memSize}` into the 5-byte 7z PPMd property block `[order: u8][memSize: u32LE]`.

     Example: `decodeProps5 (encodeProps5 defaultParams) = defaultParams` *)
  val encodeProps5 : params -> Word8Vector.vector

  (* `decodeProps5 v` decodes a 5-byte 7z PPMd property block into `params`.

     Raises: `Deflate.CompressError` with `"PPMD-HEADER"` on invalid length, order, or memSize. *)
  val decodeProps5 : Word8Vector.vector -> params

  (* `defaultDecodeOptions (p, expectedSize)` builds safe default PPMd7 decode options. *)
  val defaultDecodeOptions : params * IntInf.int -> decode_options

  (* `compress7z p data` compresses `data` with PPMd Variant H (`PPMd7`) under parameters `p`.

     Example: `decompress7z (defaultParams, IntInf.fromInt 25) (compress7z defaultParams (Byte.stringToBytes "ppmd text ppmd text ppmd!")) = Byte.stringToBytes "ppmd text ppmd text ppmd!"` *)
  val compress7z : params -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress7z (p, expectedSize) data` decompresses a PPMd7 stream under `defaultDecodeOptions (p, expectedSize)`. *)
  val decompress7z : params * IntInf.int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress7zWith opts data` decompresses a PPMd7 stream under explicit `opts`. *)
  val decompress7zWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `new7zInflater opts` allocates a bounded streaming PPMd7 decoder, checking `maxMemBytes` BEFORE allocation. *)
  val new7zInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` feeds compressed slice `sl` into `inf`. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` emitted exactly `expectedSize` bytes. *)
  val finishInflate : inflater -> unit

  (* `new7zDeflater p` allocates a streaming PPMd7 encoder under parameters `p`. *)
  val new7zDeflater : params -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the PPMd7 range coder and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector
end
```

---

### Part C: New `lib/7z` Archive Library (`RuneOnly`, `Area: Compression`)

#### C.0 `lib/7z/library.build`

```sml
requires binary collections unicode encoding digest random calendar compress pretty archive end
exports (signature SEVEN_ZIP_FORMAT, structure SevenZipFormat,
         signature SEVEN_ZIP_CRYPTO, structure SevenZipCrypto,
         signature SEVEN_ZIP, structure SevenZip,
         signature SEVEN_ZIP_STREAM, structure SevenZipStream,
         signature SEVEN_ZIP_EDITOR, structure SevenZipEditor,
         signature SEVEN_ZIP_FS, structure SevenZipFs)
annotate "demand" in
  seven_zip_format_sig.sml
  seven_zip_format.sml
  seven_zip_crypto_sig.sml
  seven_zip_crypto.sml
  seven_zip_sig.sml
  seven_zip.sml
  seven_zip_stream_sig.sml
  seven_zip_stream.sml
  seven_zip_editor_sig.sml
  seven_zip_editor.sml
  seven_zip_fs_sig.sml
  seven_zip_fs.sml
end
```

#### C.1 `lib/7z/seven_zip_format_sig.sml` (`SEVEN_ZIP_FORMAT`)

```sml
(* 7z wire-format types, SignatureHeader (32 B), REAL_UINT64 codec, all 20+
   official 7z method IDs, general Folder Coder DAG (incl. 4-stream BCJ2),
   StreamsInfo / FilesInfo property trees, UTF-16LE names, POSIX mode /
   symlink attributes, and `ArchivePath` / `ArchiveTime` bridges.

   Area: Compression *)
signature SEVEN_ZIP_FORMAT =
sig
  (* Path-safety types shared with `ArchivePath`. *)
  datatype path_issue = datatype ArchivePath.path_issue

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check = datatype ArchivePath.path_check

  (* 6-byte 7z archive signature (`37 7A BC AF 27 1C`). *)
  val signatureMagic : Word8Vector.vector

  (* 32-byte 7z SignatureHeader. *)
  type signature_header = {
    majorVersion : int,
    minorVersion : int,
    startHeaderCrc : Word32.word,
    nextHeaderOffset : IntInf.int,
    nextHeaderSize : IntInf.int,
    nextHeaderCrc : Word32.word
  }

  (* Official 7z coder and filter method identifiers. *)
  datatype method_id =
      Copy         (* 00 *)
    | Delta        (* 03 *)
    | Lzma         (* 03 01 01 *)
    | Lzma2        (* 21 *)
    | Ppmd         (* 03 04 01 *)
    | BcjX86       (* 03 03 01 03 *)
    | Bcj2         (* 03 03 01 1B *)
    | BcjPpc       (* 03 03 02 05 *)
    | BcjIa64      (* 03 03 04 01 *)
    | BcjArm       (* 03 03 05 01 *)
    | BcjArmThumb  (* 03 03 07 01 *)
    | BcjSparc     (* 03 03 08 05 *)
    | BcjArm64     (* 0A *)
    | BcjRiscV     (* 0B *)
    | Swap2        (* 02 03 02 *)
    | Swap4        (* 02 03 04 *)
    | Deflate      (* 04 01 08 *)
    | Deflate64    (* 04 01 09 *)
    | Bzip2        (* 04 02 02 *)
    | Zstd         (* 04 F7 11 01 *)
    | Aes256Sha256 (* 06 F1 07 01 *)
    | CustomMethod of Word8Vector.vector

  (* One coder node inside a 7z Folder DAG. *)
  type coder = {
    method : method_id,
    numInStreams : int,
    numOutStreams : int,
    properties : Word8Vector.vector
  }

  (* One directed edge connecting `outIndex` of a coder to `inIndex` of another. *)
  type bind_pair = {
    inIndex : int,
    outIndex : int
  }

  (* One 7z Folder (solid block) specifying its Coder DAG and unpacked sizes. *)
  type folder = {
    coders : coder list,
    bindPairs : bind_pair list,
    packedStreamIndices : int list,
    unpackSizes : IntInf.int list,
    unpackCrc : Word32.word option
  }

  (* Logical entry kind decoded from `kEmptyStream`, `kEmptyFile`, `kAnti`, and POSIX `S_IFLNK`. *)
  datatype entry_kind =
      File
    | Directory
    | Symlink
    | AntiItem

  (* Parsed raw 7z `FilesInfo` record for one archive member. *)
  type raw_file_info = {
    name : string,
    kind : entry_kind,
    hasStream : bool,
    size : IntInf.int,
    crc32 : Word32.word option,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option,
    startPos : IntInf.int option
  }

  (* Opaque archive or file property preserved across edits. *)
  type raw_property = {
    id : Word8.word,
    data : Word8Vector.vector
  }

  (* Parsed `StreamsInfo` section (`PackInfo`, `UnpackInfo`, `SubStreamsInfo`). *)
  type streams_info = {
    packPos : IntInf.int,
    packSizes : IntInf.int list,
    packCrcs : Word32.word option list,
    folders : folder list,
    numUnpackStreamsPerFolder : int list,
    subStreamSizes : IntInf.int list,
    subStreamCrcs : Word32.word option list
  }

  (* Top-level decoded NextHeader: either plaintext `Header` (`0x01`) or `EncodedHeader` (`0x17`). *)
  datatype next_header =
      PlainHeader of {
        archiveProperties : raw_property list,
        additionalStreams : streams_info option,
        mainStreams : streams_info option,
        files : raw_file_info list,
        unknownFileProperties : raw_property list
      }
    | EncodedHeader of streams_info

  (* ---- Method ID, SignatureHeader & REAL_UINT64 Codecs ---- *)

  (* `methodToBytes m` returns the canonical raw 7z method ID bytes (1..15 bytes).

     Example: `methodToBytes Lzma2 = Word8Vector.fromList [0wx21]` *)
  val methodToBytes : method_id -> Word8Vector.vector

  (* `methodFromBytes v` decodes raw 7z method ID bytes into `method_id`.

     Example: `methodFromBytes (Word8Vector.fromList [0wx03, 0wx01, 0wx01]) = Lzma` *)
  val methodFromBytes : Word8Vector.vector -> method_id

  (* `methodName m` returns a human-readable method label matching `7z l -slt`. *)
  val methodName : method_id -> string

  (* `encodeRealU64 n` encodes unsigned 64-bit integer `n` in 7z variable-length `REAL_UINT64` format.

     Example: `decodeRealU64 (encodeRealU64 (IntInf.fromInt 1000000), 0) = (IntInf.fromInt 1000000, 3)` *)
  val encodeRealU64 : IntInf.int -> Word8Vector.vector

  (* `decodeRealU64 (v, off)` decodes one `REAL_UINT64` starting at `off`, returning `(value, nextOffset)`. *)
  val decodeRealU64 : Word8Vector.vector * int -> IntInf.int * int

  (* `encodeSignatureHeader hdr` serializes a 32-byte 7z SignatureHeader, computing `startHeaderCrc`. *)
  val encodeSignatureHeader : {
    nextHeaderOffset : IntInf.int,
    nextHeaderSize : IntInf.int,
    nextHeaderCrc : Word32.word
  } -> Word8Vector.vector

  (* `decodeSignatureHeader v` parses and CRC-verifies a 32-byte 7z SignatureHeader. *)
  val decodeSignatureHeader : Word8Vector.vector -> signature_header

  (* `validateFolderDag {folder, maxCoders}` validates a Folder's Coder DAG (acyclic, valid indices, single final output).

     Returns the final output stream index and topological coder execution order. *)
  val validateFolderDag : {folder : folder, maxCoders : int} -> {finalOutIndex : int, order : int list}

  (* `folderFinalUnpackSize f` returns the final unpacked byte size of `f` (the unbound output stream's size). *)
  val folderFinalUnpackSize : folder -> IntInf.int

  (* `extractPosixMode winAttrs` extracts POSIX `st_mode` when the 7-Zip `0x8000` Unix flag bit is set. *)
  val extractPosixMode : Word32.word -> Word32.word option

  (* `packWinAndPosixAttrs {winAttrs, posixMode}` combines Windows attributes with optional POSIX `st_mode` (`0x8000` bit). *)
  val packWinAndPosixAttrs : {winAttrs : Word32.word, posixMode : Word32.word option} -> Word32.word

  (* `decodeNextHeader {rawBytes, maxEntries, maxCodersPerFolder}` parses a `kHeader` (`0x01`) or `kEncodedHeader` (`0x17`) byte buffer. *)
  val decodeNextHeader : {
    rawBytes : Word8Vector.vector,
    maxEntries : int option,
    maxCodersPerFolder : int
  } -> next_header

  (* `encodeNextHeader nh` serializes a `PlainHeader` or `EncodedHeader` into wire bytes. *)
  val encodeNextHeader : next_header -> Word8Vector.vector

  (* `validateSafePath name` validates and normalizes a 7z member path via `ArchivePath.validateSafePath`. *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies symlink containment via `ArchivePath`. *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
end
```

#### C.2 `lib/7z/seven_zip_crypto_sig.sml` (`SEVEN_ZIP_CRYPTO`)

```sml
(* 7z `7zAES` (Method `06 F1 07 01`) encryption and decryption: variable-length
   salt/IV/cycles property codec, UTF-16LE password `2^N`-round SHA-256 KDF
   with DoS cap, and zero-padded AES-256-CBC over `ArchiveAes`.

   Area: Compression *)
signature SEVEN_ZIP_CRYPTO =
sig
  (* Decoded `06 F1 07 01` `7zAES` coder properties. *)
  type aes_props = {
    numCyclesPower : int,
    salt : Word8Vector.vector,
    iv : Word8Vector.vector
  }

  (* Raised on malformed `7zAES` property bytes, KDF cycle limit exceeded, or block alignment errors. *)
  exception CryptoError of {code : string, message : string}

  (* Default `numCyclesPower` (`19` = `524,288` SHA-256 iterations, matching official 7-Zip). *)
  val defaultCyclesPower : int

  (* Default maximum `numCyclesPower` accepted on read (`24` = `16,777,216` iterations) against KDF DoS bombs. *)
  val defaultMaxCyclesPower : int

  (* `decodeProps v` parses the 1..34-byte `06 F1 07 01` property block. *)
  val decodeProps : Word8Vector.vector -> aes_props

  (* `encodeProps p` serializes `aes_props` into minimal canonical 7z wire bytes.

     Example: `decodeProps (encodeProps {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, Word8.fromInt)}) = {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, Word8.fromInt)}` *)
  val encodeProps : aes_props -> Word8Vector.vector

  (* `deriveKey {password, props, maxCyclesPower}` derives the 32-byte AES-256 key via UTF-16LE + `2^numCyclesPower` SHA-256 rounds.

     Raises: `CryptoError` with `"KDF-LIMIT"` if `numCyclesPower <> 63` and `numCyclesPower > maxCyclesPower`. *)
  val deriveKey : {password : string, props : aes_props, maxCyclesPower : int} -> Word8Vector.vector

  (* `encrypt {password, props, data}` encrypts `data` under 7zAES zero-padded AES-256-CBC. *)
  val encrypt : {password : string, props : aes_props, data : Word8Vector.vector} -> Word8Vector.vector

  (* `decrypt {password, props, maxCyclesPower, unpackSize, data}` decrypts 7zAES ciphertext and trims to `unpackSize`. *)
  val decrypt : {
    password : string,
    props : aes_props,
    maxCyclesPower : int,
    unpackSize : IntInf.int,
    data : Word8Vector.vector
  } -> Word8Vector.vector

  (* `makeRandomProps {cyclesPower, saltLen, ivLen, seed}` generates `aes_props` with fresh salt and IV (16-byte padded). *)
  val makeRandomProps : {cyclesPower : int, saltLen : int, ivLen : int, seed : Word64.word option} -> aes_props
end
```

#### C.3 `lib/7z/seven_zip_sig.sml` (`SEVEN_ZIP`)

```sml
(* Safe-by-default random-access 7z archive reader, multi-volume opener,
   validator, inspector, single-pass solid-block extractor, and one-shot
   creator (LZMA2, LZMA1, PPMd, BZip2, Deflate, Deflate64, Zstd, Copy,
   11 BCJ/Delta/Swap filters + 4-stream BCJ2, 7zAES encrypted payloads &
   headers, POSIX symlinks, SFX stubs, reproducible builds).

   Area: Compression *)
signature SEVEN_ZIP =
sig
  (* An open random-access 7z archive backed by `ArchiveIo.source`. *)
  type archive

  (* Structured failure categories raised by `SevenZip`, `SevenZipStream`, `SevenZipEditor`, and `SevenZipFs`. *)
  datatype error_kind =
      NotA7z
    | Truncated
    | CorruptHeader
    | CorruptFolder
    | DuplicateEntry
    | UnsafePath of SevenZipFormat.path_issue
    | OutputLimitExceeded
    | RatioLimitExceeded
    | EntryLimitExceeded
    | HeaderLimitExceeded
    | DictLimitExceeded
    | KdfLimitExceeded
    | ChecksumMismatch
    | SizeMismatch
    | PasswordRequired
    | WrongPassword
    | UnsupportedMethod of string
    | IoError

  (* Raised on malformed archives, security-limit violations, bad passwords, or I/O errors. *)
  exception SevenZipError of {
    kind : error_kind,
    entry : string option,
    offset : IntInf.int option,
    message : string
  }

  (* Resource and security limits enforced during open, decode, stream, and extraction. *)
  type limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxFolderUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    maxHeaderBytes : int,
    maxHeaderChainDepth : int,
    maxCodersPerFolder : int,
    maxDictSize : int,
    maxPpmdMemBytes : int,
    maxKdfCyclesPower : int,
    maxScanBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  (* Safe general-purpose default limits (allows SFX scan <= 4 MiB, caps dict/PPMd/KDF/header/folder/ratio). *)
  val defaultLimits : limits

  (* Strict limits (forbids SFX prefix, trailing bytes, and duplicate names). *)
  val strictLimits : limits

  (* Lenient recovery limits (larger SFX scan and caps while preserving OOM & KDF guards). *)
  val lenientLimits : limits

  (* Options for opening and reading a 7z archive. *)
  type read_options = {
    limits : limits,
    password : string option
  }

  (* Default read options: `defaultLimits`, `password = NONE`. *)
  val defaultReadOptions : read_options

  (* Metadata for one solid or non-solid Folder inside an open 7z archive. *)
  type folder_info = {
    index : int,
    packOffset : IntInf.int,
    packSizes : IntInf.int list,
    totalPackSize : IntInf.int,
    unpackSize : IntInf.int,
    methods : SevenZipFormat.method_id list,
    encrypted : bool,
    numEntries : int,
    folder : SevenZipFormat.folder
  }

  (* Metadata for one member entry indexed in a 7z archive. *)
  type entry = {
    index : int,
    name : string,
    kind : SevenZipFormat.entry_kind,
    size : IntInf.int,
    crc32 : Word32.word option,
    folderIndex : int option,
    offsetInFolder : IntInf.int,
    methods : SevenZipFormat.method_id list,
    encrypted : bool,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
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

  (* Solid block grouping strategy when creating or updating a 7z archive. *)
  datatype solid_mode =
      NonSolid
    | Solid
    | SolidByExtension
    | SolidLimit of {maxFiles : int, maxBytes : IntInf.int}

  (* High-level compression method configuration for archive creation. *)
  datatype write_method =
      WriteCopy
    | WriteLzma2 of Lzma.props * Deflate.level
    | WriteLzma of Lzma.props * Deflate.level
    | WritePpmd of Ppmd.params
    | WriteBzip2 of int
    | WriteDeflate of Deflate.level
    | WriteZstd of Zstd.encode_options

  (* Optional pre-compression filter pipeline prepended before the compressor. *)
  datatype write_filter =
      NoFilter
    | FilterSingle of Bcj.filter
    | FilterBcj2

  (* Options for creating or writing a 7z archive. *)
  type write_options = {
    method : write_method,
    filter : write_filter,
    solid : solid_mode,
    compressHeaders : bool,
    password : string option,
    encryptHeaders : bool,
    kdfCyclesPower : int,
    prefix : Word8Vector.vector,
    reproducible : bool,
    fixedTime : DateTime.instant option,
    sortEntries : bool,
    deterministicCryptoSeed : Word64.word option
  }

  (* Default write options: `WriteLzma2` (1 MiB dict), `NoFilter`, `SolidLimit {256, 16 MiB}`, `compressHeaders = true`. *)
  val defaultWriteOptions : write_options

  (* Deterministic reproducible write options: sorted entries, `LZMA2`, `Solid`, pinned 1980-01-01 epoch, canonical POSIX perms. *)
  val reproducibleWriteOptions : write_options

  (* Per-entry metadata for creation, streaming, and editing. *)
  type entry_header = {
    name : string,
    kind : SevenZipFormat.entry_kind,
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  (* `makeEntryHeader name` builds a default regular-file `entry_header` for `name`.

     Example: `#name (makeEntryHeader "src/main.sml") = "src/main.sml"` *)
  val makeEntryHeader : string -> entry_header

  (* One entry specification for one-shot `createBytes` / `createFile` / `createVolumes`. *)
  type entry_spec = {
    header : entry_header,
    data : Word8Vector.vector
  }

  (* ---- Opening, Inspection & Validation ---- *)

  (* `openBytes data` opens an in-memory 7z archive under `defaultReadOptions`.

     Example: `entryCount (openBytes (createBytes defaultWriteOptions [])) = 0` *)
  val openBytes : Word8Vector.vector -> archive

  (* `openBytesWith opts data` opens an in-memory 7z archive under `opts`. *)
  val openBytesWith : read_options -> Word8Vector.vector -> archive

  (* `openFile path` opens an on-disk 7z archive (or auto-discovers `.7z.001`..`.7z.NNN` volumes) under `defaultReadOptions`. *)
  val openFile : string -> archive

  (* `openFileWith opts path` opens an on-disk 7z archive under `opts`. *)
  val openFileWith : read_options -> string -> archive

  (* `openVolumes opts paths` opens an explicit ordered list of multi-volume `.7z.001`..`.7z.NNN` paths. *)
  val openVolumes : read_options -> string list -> archive

  (* `openSource opts src` opens a 7z archive backed by `src` under `opts`. *)
  val openSource : read_options -> ArchiveIo.source -> archive

  (* `close arch` closes the underlying `ArchiveIo.source` (idempotent). *)
  val close : archive -> unit

  (* `withArchive path f` opens `path`, applies `f`, and closes it even if `f` raises. *)
  val withArchive : string -> (archive -> 'a) -> 'a

  (* `withArchiveWith opts path f` opens `path` under `opts`, applies `f`, and closes cleanly. *)
  val withArchiveWith : read_options -> string -> (archive -> 'a) -> 'a

  (* `headerEncrypted arch` is `true` iff the archive's `NextHeader` was encrypted via `7zAES`. *)
  val headerEncrypted : archive -> bool

  (* `prefixLength arch` returns the byte length of any prepended SFX stub before `37 7A BC AF 27 1C`. *)
  val prefixLength : archive -> IntInf.int

  (* `prefixBytes arch` returns any prepended SFX stub bytes. *)
  val prefixBytes : archive -> Word8Vector.vector

  (* `folderCount arch` returns the number of solid/non-solid folders in `arch`. *)
  val folderCount : archive -> int

  (* `folders arch` returns metadata for all folders in `arch`. *)
  val folders : archive -> folder_info list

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

  (* `verifyAll arch` decodes each folder once in a single pass and verifies all folder and per-file CRC-32 checksums. *)
  val verifyAll : archive -> validation_issue list

  (* `toPretty arch` renders a `7z l`-style inspection listing as a `unit Pretty.doc`. *)
  val toPretty : archive -> unit Pretty.doc

  (* `formatListing arch` renders `toPretty arch` to an 80-column string. *)
  val formatListing : archive -> string

  (* ---- Reading & Single-Pass Solid Streaming ---- *)

  (* `readEntry (arch, e)` decompresses, verifies CRC-32 and size, and returns the payload bytes of `e`.

     Example: `let val a = openBytes (createBytes defaultWriteOptions [{header = makeEntryHeader "a.txt", data = Byte.stringToBytes "hi 7z"}]) in Byte.bytesToString (readEntry (a, entryAt (a, 0))) end = "hi 7z"` *)
  val readEntry : archive * entry -> Word8Vector.vector

  (* `readEntryText (arch, e)` reads `e` and decodes it as strict UTF-8 text. *)
  val readEntryText : archive * entry -> string

  (* `readSymlinkTarget (arch, e)` reads the UTF-8 link target of a POSIX `Symlink` entry. *)
  val readSymlinkTarget : archive * entry -> string

  (* `streamEntry (arch, e, emit)` streams decompressed chunks of `e` to `emit` in constant memory, verifying CRC-32. *)
  val streamEntry : archive * entry * (Word8VectorSlice.slice -> unit) -> unit

  (* `streamAll (arch, pred, onEntry)` decodes each needed solid folder ONCE and streams every entry matching `pred`.

     `onEntry e` receives a chunk-emitter callback `(Word8VectorSlice.slice -> unit) -> unit` or returns a sink callback `Word8VectorSlice.slice -> unit` called sequentially per chunk. *)
  val streamAll : archive * (entry -> bool) * (entry -> Word8VectorSlice.slice -> unit) -> unit

  (* `streamRawFolder (arch, folderIdx, emit)` streams the raw concatenated packed stream bytes of folder `folderIdx` without decompressing. *)
  val streamRawFolder : archive * int * (Word8VectorSlice.slice -> unit) -> unit

  (* ---- One-Shot Archive Creation ---- *)

  (* `createBytes opts specs` builds a complete 7z archive in memory. *)
  val createBytes : write_options -> entry_spec list -> Word8Vector.vector

  (* `createFile opts path specs` writes a complete 7z archive to `path`. *)
  val createFile : write_options -> string -> entry_spec list -> unit

  (* `createVolumes opts {basePath, volumeSize} specs` splits a 7z archive across `basePath.001`, `basePath.002`, ..., returning created volume paths. *)
  val createVolumes : write_options -> {basePath : string, volumeSize : IntInf.int} -> entry_spec list -> string list
end
```

#### C.4 `lib/7z/seven_zip_stream_sig.sml` (`SEVEN_ZIP_STREAM`)

```sml
(* Constant-memory 7z streaming writer (with seek-backpatched SignatureHeader,
   solid & non-solid folder streaming, zero-recompression raw folder copying,
   and multi-volume splitting) and single-pass solid-block pull reader.

   Area: Compression *)
signature SEVEN_ZIP_STREAM =
sig
  (* Mutable streaming 7z archive writer. *)
  type writer

  (* Mutable streaming handle for writing one entry's chunks. *)
  type entry_writer

  (* Mutable single-pass sequential 7z reader (decodes each solid block once). *)
  type reader

  (* Handle for reading one streamed entry's chunks sequentially. *)
  type stream_entry

  (* Summary returned by `finishReader`. *)
  type stream_summary = {
    entriesRead : int,
    foldersDecoded : int
  }

  (* ---- Streaming Writer ---- *)

  (* `newWriter opts sink` creates a streaming 7z writer targeting `sink`.

     Writes a placeholder 32-byte `SignatureHeader` on seekable sinks and
     backpatches it with the final footer header offset/size/CRCs in
     `finishWriter`. *)
  val newWriter : SevenZip.write_options -> ArchiveIo.sink -> writer

  (* `writeToFile opts path` opens `path` and returns a streaming 7z writer. *)
  val writeToFile : SevenZip.write_options -> string -> writer

  (* `writeToBytes opts` creates an in-memory streaming writer and a finalizer returning the 7z bytes.

     Example: `let val (w, done) = writeToBytes SevenZip.defaultWriteOptions in addEntry w (SevenZip.makeEntryHeader "x.txt", Byte.stringToBytes "ok"); finishWriter w; SevenZip.entryCount (SevenZip.openBytes (done ())) end = 1` *)
  val writeToBytes : SevenZip.write_options -> writer * (unit -> Word8Vector.vector)

  (* `addEntry w (hdr, data)` writes one whole entry to `w` (grouping into solid folders per `#solid opts`). *)
  val addEntry : writer -> SevenZip.entry_header * Word8Vector.vector -> unit

  (* `addDirectory w name` writes a directory entry. *)
  val addDirectory : writer -> string -> unit

  (* `addSymlink w {name, target, mtime}` writes a POSIX `S_IFLNK` symlink entry. *)
  val addSymlink : writer -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addAntiItem w name` writes a 7z `kAnti` deletion marker entry. *)
  val addAntiItem : writer -> string -> unit

  (* `beginEntry w hdr` begins streaming uncompressed chunks of a new entry into `w`. *)
  val beginEntry : writer -> SevenZip.entry_header -> entry_writer

  (* `writeChunk (ew, sl)` compresses uncompressed slice `sl` into `ew`. *)
  val writeChunk : entry_writer * Word8VectorSlice.slice -> unit

  (* `endEntry ew` finalizes the entry's stream and records its CRC-32 and size. *)
  val endEntry : entry_writer -> unit

  (* `flushSolidFolder w` closes any currently open solid folder so subsequent entries start a fresh folder. *)
  val flushSolidFolder : writer -> unit

  (* `copyRawFolder w {archive, folderIndex, entries}` copies an entire folder's raw packed bytes from `archive` with zero decompression or recompression, attaching updated `entry_header` metadata for each member of that folder. *)
  val copyRawFolder :
    writer -> {
      archive : SevenZip.archive,
      folderIndex : int,
      entries : (SevenZip.entry * SevenZip.entry_header) list
    } -> unit

  (* `finishWriter w` closes any open folder, writes the footer `Header`/`EncodedHeader`, backpatches the 32-byte `SignatureHeader`, flushes, and closes the sink. *)
  val finishWriter : writer -> unit

  (* ---- Single-Pass Solid Sequential Pull Reader ---- *)

  (* `newReader arch` creates a sequential pull reader over `arch` that decodes each solid block at most once. *)
  val newReader : SevenZip.archive -> reader

  (* `readFromBytes opts data` opens `data` and wraps it as a sequential pull reader. *)
  val readFromBytes : SevenZip.read_options -> Word8Vector.vector -> reader

  (* `nextEntry r` advances to the next entry in folder-sequential order, returning `NONE` at EOF. *)
  val nextEntry : reader -> stream_entry option

  (* `entryInfo se` returns the `SevenZip.entry` metadata of `se`. *)
  val entryInfo : stream_entry -> SevenZip.entry

  (* `readChunk (se, maxBytes)` reads up to `maxBytes` decompressed bytes from `se` (verifying CRC-32 at EOF). *)
  val readChunk : stream_entry * int -> Word8Vector.vector

  (* `readAll se` drains and verifies all remaining bytes of `se`. *)
  val readAll : stream_entry -> Word8Vector.vector

  (* `skipEntry se` skips any unread bytes of `se` (advancing cleanly inside a solid block). *)
  val skipEntry : stream_entry -> unit

  (* `finishReader r` finishes and returns `stream_summary`. *)
  val finishReader : reader -> stream_summary
end
```

#### C.5 `lib/7z/seven_zip_editor_sig.sml` (`SEVEN_ZIP_EDITOR`)

```sml
(* Surgical lossless 7z archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata patches, password / header-
   encryption changes, and SFX prefix edits while copying EVERY untouched
   folder (both non-solid AND untouched solid blocks) raw with zero
   decompression or recompression, repacking only modified solid folders.

   Area: Compression *)
signature SEVEN_ZIP_EDITOR =
sig
  (* Mutable transactional edit session over an existing 7z archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | RepackSolidMember of string
    | Replace of string
    | Add of string
    | Remove of string

  (* Summary of queued edits before committing. *)
  type edit_plan = {
    actions : edit_action list,
    rawCopiedFolders : int,
    repackedFolders : int,
    addedEntries : int,
    removedEntries : int,
    headerOnlyEdit : bool,
    prefixChanged : bool
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory 7z archive for surgical editing under `SevenZip.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory 7z archive for editing under `opts`. *)
  val openBytesWith : SevenZip.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk 7z archive for surgical editing under `SevenZip.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk 7z archive for editing under `opts`. *)
  val openFileWith : SevenZip.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `SevenZip.archive` (does not close `arch`). *)
  val openArchive : SevenZip.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> SevenZip.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a POSIX symlink entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addAntiItem ed name` queues adding an incremental `kAnti` deletion marker. *)
  val addAntiItem : editor -> string -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC-32 (mirroring `7z u`). *)
  val updateBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries. *)
  val freshenBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (SevenZip.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (zero-recompression header-only update!). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries (zero-recompression header-only update!). *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating timestamps/attributes on `name` (zero-recompression header-only update!). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX stub bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `plan ed` returns a non-mutating summary of raw-copied vs repacked folders and queued actions. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated 7z archive into a new byte vector.

     Example: `let val a0 = SevenZip.createBytes SevenZip.defaultWriteOptions [{header = SevenZip.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (SevenZip.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes SevenZip.defaultWriteOptions ed in SevenZip.entryCount (SevenZip.openBytes a1) end = 2` *)
  val commitToBytes : SevenZip.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : SevenZip.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `ArchiveIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : SevenZip.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(delta + header) by overwriting the footer header and backpatching the 32-byte `SignatureHeader`.

     Falls back cleanly to `commitAtomic` if an SFX stub, trailing data, or non-standard header offset is present. *)
  val appendToFile : SevenZip.write_options -> string -> SevenZip.entry_spec list -> unit
end
```

#### C.6 `lib/7z/seven_zip_fs_sig.sml` (`SEVEN_ZIP_FS`)

```sml
(* Single-pass solid-block-aware safe filesystem extraction and deterministic
   directory packing for `lib/7z` built over `ArchiveFs`.

   Enforces Zip-Slip containment, POSIX `S_IFLNK` symlink-jail isolation,
   `AntiItemPolicy` (`AntiIgnore` by default), setuid/setgid stripping,
   overwrite policies, and `SevenZip.limits` quotas.

   Area: Compression *)
signature SEVEN_ZIP_FS =
sig
  (* Policy when an extraction target path already exists on disk (shared with `ArchiveFs`). *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy

  (* Policy for symbolic links encountered during extraction (shared with `ArchiveFs`). *)
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy

  (* Policy for symbolic links encountered during directory packing (shared with `ArchiveFs`). *)
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  (* Policy for 7z incremental `kAnti` deletion marker entries during extraction. *)
  datatype anti_item_policy =
      AntiIgnore     (* default: ignore anti-items without modifying host files *)
    | AntiReject     (* fail with `UnsafePath` if an anti-item is encountered *)
    | AntiDeleteSafe (* safely delete target confined strictly inside `destDir` *)

  (* Summary returned by directory extraction routines (shared with `ArchiveFs`). *)
  type extract_report = ArchiveFs.extract_report

  (* Options for extracting a 7z archive to a directory. *)
  type extract_options = {
    readOptions : SevenZip.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    antiItems : anti_item_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (SevenZip.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, `AntiIgnore`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into a 7z archive. *)
  type pack_options = {
    writeOptions : SevenZip.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `SevenZip.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir` in a single pass per solid folder. *)
  val extractToDir : extract_options -> {archive : SevenZip.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {path, destDir}` opens `path` (or `.7z.001`), extracts safely to `destDir`, and closes cleanly. *)
  val extractFileToDir : extract_options -> {path : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outPath}` deterministically packs `sourceDir` into `outPath`. *)
  val packDir : pack_options -> {sourceDir : string, outPath : string} -> unit

  (* `packPaths opts {items, outPath}` packs explicit `(archiveName, diskPath)` pairs into `outPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outPath : string} -> unit
end
```

---

## Verification, Conformance & Multi-Engine Differential Testing Plan

### 1. Embedded Offline Unit & Property Suites (`M1`-`M11`)

- **`tests/lib/archive/aes.sml`:** FIPS 197 Appendix B & Appendix C official
  AES-128, AES-192, and AES-256 test vectors (both `encryptBlock` and
  `decryptBlock`), NIST SP 800-38A CBC vectors, LE-CTR vectors, zero-pad CBC
  round-trips, streaming `cbcEncryptBlocks`/`cbcDecryptBlocks` chunk
  invariance, `ArchiveIo.concatSources` multi-volume boundary reads, plus full
  `tests/lib/zip/*` & `zipconf` regression proving zero `ZipCrypto` regressions.
- **`tests/lib/compress/lzma2.sml`:**
  - `decodeDictSizeProp` / `encodeDictSizeProp` across all `0..40` + `> 40`
    rejection;
  - All 5 LZMA2 chunk control classes (`0x00`, `0x01`, `0x02`, `0x80..0x9F`,
    `0xA0..0xBF`, `0xC0..0xDF`, `0xE0..0xFF`), including LZMA matching back into
    a prior `0x01`/`0x02` uncompressed chunk and state-reset-keeping-dict!
  - 1-byte, 7-byte, and 251-byte streaming chunk invariance;
  - `maxDictSize` OOM cap checked BEFORE allocation (`propByte = 40` = 4 GiB
    rejected in < 1 ms!) and `maxOutput` decompression bomb cap.
- **`tests/lib/compress/bcj.sml`:**
  - Exact invertibility (`decode (encode x) = x`) and streaming chunk
    invariance (1-byte, 3-byte, 17-byte chunks) across all 11 single-stream
    filters (`X86`, `Arm`, `ArmThumb`, `Arm64`, `PowerPc`, `Sparc`, `Ia64`,
    `RiscV`, `Delta 1..256`, `Swap2`, `Swap4`) on realistic machine-code byte
    patterns with non-zero `startOffset`s!
  - `BCJ2` 4-stream `encodeBcj2` / `decodeBcj2` round-trip on synthetic x86
    `E8`/`E9`/`0F 8x` binaries + truncation and `maxOutput` guards.
- **`tests/lib/compress/ppmd.sml`:**
  - Orders `2`, `4`, `6`, `12`, `16`, `32` across empty, 1-byte, text, source
    code, repetitive, and random payloads;
  - 5-byte property round-trips (`encodeProps5`/`decodeProps5`);
  - `maxMemBytes` OOM guard rejecting 2 GiB header before allocation and
    `maxOutput` bomb cap.
- **`tests/lib/7z/`:**
  - `format.sml`: `SignatureHeader` CRC verification, `REAL_UINT64` across
    1..9-byte boundaries (`0`, `127`, `128`, `16383`, `16384`, `2^32`, `2^56`,
    `2^63-1`), all 21 method IDs, Folder Coder DAG validation (chains, 4-stream
    `BCJ2`, cycle rejection), `FilesInfo` (UTF-16LE Unicode + emoji/CJK names,
    `kEmptyStream`/`kEmptyFile`/`kAnti`, NTFS timestamps, `kWinAttributes` +
    POSIX `S_IFLNK`, `kDummy`, `kEncodedHeader`, unknown properties).
  - `crypto.sml`: `7zAES` property encoding/decoding (no salt/IV, salt only, IV
    only, both salt & IV, `numCyclesPower = 0`, `6`, `12`, `19`, and `63` raw
    mode), UTF-16LE non-ASCII password KDF, wrong-password rejection,
    `maxKdfCyclesPower` DoS rejection.
  - `core.sml`: empty archive (both 32-byte minimal and empty `kHeader`), SFX
    stub scanning with decoy `37 7A BC AF 27 1C` signatures, `.7z.001`..`.7z.003`
    multi-volume creation & transparent `openFile` / `openVolumes`,
    `defaultLimits`/`strictLimits`/`lenientLimits`, `validate`/`verifyAll`,
    `Pretty.doc` `7z l` listing, reproducible determinism.
  - `codecs_and_solid.sml`: every codec (`Copy`, `LZMA2`, `LZMA1`, `PPMd`,
    `BZip2`, `Deflate`, `Deflate64`, `Zstd`), every filter pipeline (`BCJ+LZMA2`,
    `BCJ2+LZMA2`, `ARM64+LZMA2`, `Delta+LZMA2`, `Swap4+LZMA2`), solid vs
    non-solid vs `SolidByExtension` vs `SolidLimit`, encrypted payloads (`-p`)
    and encrypted headers (`-mhe=on`), single-pass `streamAll` verifying each
    solid folder is decoded exactly once!
  - `stream_editor_fs.sml`: seek-backpatched `SevenZipStream` writer,
    `flushSolidFolder`, `copyRawFolder`, single-pass sequential pull reader;
    `SevenZipEditor` add/replace/update/freshen/remove/rename/stripPaths/
    setMetadata/SFX edits proving **byte-for-byte identical raw packed folder
    bytes** on untouched non-solid AND untouched solid folders (and header-only
    renames/metadata patches), partial solid-folder repacking, `commitAtomic`,
    and $O(\Delta + \text{Header})$ `appendToFile`; `SevenZipFs` recursive
    pack/extract, Zip-Slip rejection, POSIX `S_IFLNK` symlink-jail rejection,
    and `AntiIgnore`/`AntiReject`/`AntiDeleteSafe` policies!
  - `props.sml`: deterministic seeded randomized property tests:
    - `Lzma2`, `Bcj` (all 11 filters + `BCJ2`), and `Ppmd` round-trips,
    - `SevenZip` <-> `SevenZipStream` equivalence across `NonSolid` / `Solid` /
      `SolidLimit` and compressed/encrypted headers,
    - `SevenZipEditor` random edits matching a pure reference model AND
      preserving raw packed bytes of every untouched folder.

### 2. Well-Known Conformance Corpora & Live 5-Engine Differential Suite (`bin/rune-external sevenzipconf`, `M11`)

Wired into `tests/runner/sevenzipconf.sml` and `tests/runner/external-main.sml`
supporting `--no-oracle`, `--require-oracles`, `--7z-bin`, `--bsdtar-bin`,
`--unar-bin`, `--unar-ld`, `--python-bin`, `--xz-bin`, `--libarchive-dir`,
`--commons-dir`, `--corpus-dir`, `--only GROUP`, and `--list`:

1. **`offline-libarchive-and-commons-golden` (`--no-oracle` deterministic):**
   - Embedded official `libarchive` 7z reference fixtures (`copy`, `lzma1`,
     `lzma2`, `bzip2`, `deflate`, `ppmd`, `delta_lzma2`, `bcj_lzma2`,
     `bcj2_lzma2`, `arm`/`arm64`/`ppc`/`sparc`/`ia64`, `empty_archive`,
     `empty_file`, `symname`, `encrypted`, `encrypted_file_names`) + `Apache
     Commons Compress` (`bla.7z`, `bla-encrypted.7z`), verified through BOTH
     `SevenZip` and `SevenZipStream`!
2. **`external-corpora` (auto-discovered via `--libarchive-dir` / `--commons-dir` / `--corpus-dir`):**
   - Runs `SevenZip` + `SevenZipStream` + `SevenZip.validate` across the full
     `libarchive/libarchive/test/test_read_format_7zip*` (~35 files) and
     `Apache Commons Compress` (`*.7z`) suites!
3. **`oracle-7zip` (Live Bidirectional `7-Zip 23.01` Cross-Verification):**
   - **Reference -> Rune:** `7z a` generating Copy, LZMA1, LZMA2, PPMd, BZip2,
     Deflate, BCJ+LZMA2, BCJ2+LZMA2, ARM64+LZMA2, Delta+LZMA2, Solid,
     Non-Solid, Multi-Volume `-v`, Encrypted Payloads `-p`, Encrypted Headers
     `-mhe=on`, and POSIX Symlinks `-snl` -> decoded & verified by Rune
     `SevenZip` + `SevenZipStream`!
   - **Rune -> Reference:** `7z t` / `7z x` / `7z l -slt` verifying Rune-created
     archives across all methods, filters (incl. `BCJ2`!), solid modes,
     encryption (`-p` & `-mhe=on`), multi-volume `.7z.001`, SFX stubs,
     `SevenZipEditor` surgical updates, and `appendToFile`!
4. **`oracle-libarchive` (Live Bidirectional `bsdtar` 3.7.2 Cross-Verification):**
   - `bsdtar --format 7zip -cf` -> Rune, AND `bsdtar -tvf` / `bsdtar -xf`
     verifying Rune-created LZMA2, LZMA1, BZip2, Deflate, PPMd, BCJ, BCJ2,
     Delta, and POSIX symlinks!
5. **`oracle-unar` (Live `unar`/`lsar` 1.10+ Cross-Verification):**
   - `lsar` / `unar` extracting Rune-created LZMA2, LZMA1, PPMd, BZip2,
     Deflate, BCJ, Delta, and AES-256 encrypted archives!
6. **`oracle-py7zr` (Live Bidirectional `py7zr` Cross-Verification):**
   - `py7zr` creating & extracting LZMA2/LZMA/BZip2/Deflate/Zstd/BCJ/Delta/
     AES-256 solid & encrypted-header archives bidirectionally with Rune!
7. **`oracle-xz` (Optional Live `xz` 5.4+ LZMA2/BCJ/ARM64/Delta Codec Check).**

### 3. 16 MiB Fixed-Heap Bomb Proof (`7z/@bomb-bound`) & Benchmarks (`M11`)

- `tests/runner/7z-bomb-bound.sml` runs under `--heap-size 16777216` (16 MiB)
  and asserts clean `SevenZipError` / `CompressError` / `CryptoError` rejection
  across all **15 adversarial attack classes** (high-ratio LZMA2/LZMA1/PPMd7
  bombs, 4 GiB LZMA2 dict OOM, 2 GiB PPMd7 mem OOM, `numCyclesPower=62` KDF
  CPU DoS, nested `EncodedHeader` depth bomb, 1 GiB `EncodedHeader` unpack OOM,
  Folder DAG cycle & >16 coders, `BCJ2` 4-stream overflow, 10M-entry metadata
  flood, solid-block amplification bomb, fake SFX scan DoS + CRC corruption,
  Zip-Slip traversal, two-entry POSIX `S_IFLNK` symlink-jail escape +
  `AntiReject`).
- `tests/lib/7z/bench.sml`: deterministic `-O2 --count` benchmark covering
  `Lzma2`, `Ppmd`, `Bcj` (`X86`, `Arm64`, `BCJ2`), 100-entry solid & non-solid
  7z creation, single-pass solid extraction, and `SevenZipEditor` surgical
  update + metadata-only rename on a multi-folder 100-entry archive.

### 4. Standalone `RuneOnly` Examples, Wiring & Documentation (`M12`)

Three standalone `RuneOnly` examples under `examples/7z/` registered in
`tests/runner/exampleprojects.sml`:

1. **`examples/7z/inspect_and_extract.{build,sml}`:** opens an encrypted-header
   solid 7z archive containing UTF-16LE Unicode filenames and POSIX symlinks,
   prints its `Pretty.doc` `7z l` listing, runs `SevenZip.validate`, and safely
   extracts in a single pass via `SevenZipFs.extractToDir`.
2. **`examples/7z/codecs_filters_and_solid.{build,sml}`:** builds deterministic
   reproducible 7z archives comparing `LZMA2`, `LZMA1`, `PPMd`, `BZip2`,
   `Deflate`, `Zstd`, `BCJ+LZMA2`, `BCJ2+LZMA2`, and `Delta+LZMA2` across
   `Solid`, `NonSolid`, and multi-volume `.7z.001` splits, verifying every
   entry through `SevenZipStream`.
3. **`examples/7z/surgical_update_and_repack.{build,sml}`:** surgically edits a
   multi-folder solid 7z archive with `SevenZipEditor` (renames, replaces a
   file in one solid block, adds a new file, removes another, asserts every
   untouched solid folder's raw packed bytes are bit-for-bit identical, commits
   atomically, and runs $O(\Delta + \text{Header})$ `appendToFile`), then
   repacks entries cleanly across `lib/7z`, `lib/zip`, `lib/arj`, and `lib/lha`
   over shared `lib/archive`!

Wiring checklist for `M12`:
- `lib/archive/{library.build,README.md,archive_io_sig.sml,archive_io.sml,archive_aes_sig.sml,archive_aes.sml}`
- `lib/zip/zip_crypto.sml` (delegate AES-128/192/256 + LE-CTR to `ArchiveAes`)
- `lib/compress/{library.build,README.md,lzma_core.sml,lzma_sig.sml,lzma.sml,lzma2_sig.sml,lzma2.sml,bcj_sig.sml,bcj.sml,ppmd_sig.sml,ppmd.sml}`
- `lib/7z/{library.build,README.md,seven_zip_*_sig.sml,seven_zip_*.sml}`
- `Makefile` (`REPL_LIBS`, `docs_lib`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`, `bin/rune-external`)
- `AGENTS.md` (add `lib/7z` and `examples/7z/` to the `RuneOnly` policy list)
- `tests/runner/{tools,exampleprojects,external-main,sevenzipconf,7z-bomb-bound}.sml`
- `make docs && make check-docs` (generates `docs/lib/7z/`, updates
  `docs/lib/compress/`, `docs/lib/archive/`, and `docs/lib/README.md`)
- Full regression across `lib/compress/*`, `lib/archive/*`, `lib/zip/*`,
  `lib/arj/*`, `lib/lha/*`, `lib/7z/*`, `lib/examples/{zip,arj,lha,7z}/*`,
  `examples/inventory`, `zipconf`, `arjconf`, `lhaconf`, `sevenzipconf`, and
  downstream `lib/{png,tiff,svg,pdf}/*`.

---

## Risk Register & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Subtle LZMA2 dictionary-preserving state-reset (`0xA0..0xDF`) or uncompressed-chunk (`0x01`/`0x02`) dictionary sync divergence from `7-Zip` / `xz` | Medium | High | Extract clean `LzmaCore` with explicit `resetState`, `resetDict`, `setProps`, and `feedUncompressed`; test multi-chunk LZMA2 (mixing `0x01`, `0x02`, `0x80`, `0xA0`, `0xC0`, `0xE0`) bidirectionally against `7z` and `xz`. |
| `PPMd7` (Variant H) sub-allocator unit-merging or SEE2 overflow bug on long/pathological streams | Medium | High | Follow 7-Zip's exact `Ppmd7.c` arithmetic over explicit bounded arrays, enforce `maxMemBytes` pre-allocation cap, and cross-verify bidirectionally against `7z a -m0=PPMd` and `libarchive`'s official `test_read_format_7zip_ppmd.7z` fixture. |
| `BCJ2` 4-stream range-coder probability update or multi-input Folder `BindPairs` / `packedStreamIndices` ordering mismatch | Medium | High | Verify `BCJ2` directly against `libarchive`'s `test_read_format_7zip_bcj2_lzma{1,2}.7z` and live `7z a -m0=BCJ2` / `7z t`. |
| `2^19` SHA-256 KDF iterations in `7zAES` being slow in pure SML | Medium | Medium | Implement zero-allocation inner SHA-256 KDF loop (single reusable 64-byte block buffer + direct round compression), benchmark under `runevm` JIT, keep `defaultCyclesPower = 19` for `7z` interop while allowing smaller powers in fast unit/property tests. |
| Naive $O(N^2)$ solid-block extraction or accidental recompression of untouched solid folders in `SevenZipEditor` | Low | High | Group by `folderIndex` in `streamAll`/`extractToDir`/`SevenZipStream.newReader` (asserting `foldersDecoded = folderCount` in tests!), and assert exact raw packed folder byte equality for untouched solid & non-solid folders in `SevenZipEditor` tests. |
| `lib/zip` regression when refactoring `ZipCrypto` onto `ArchiveAes` | Low | High | Gate `M1` on 100% green `tests/lib/archive/aes.sml` (FIPS 197 KATs), `tests/lib/zip/*`, and `bin/rune-external zipconf`. |

---

## At the close

All milestones `M0`-`M12` landed cleanly in pure 7-bit ASCII Standard ML '97 with zero `_prim`, zero `RUNE_LINT=2` warnings, and zero changes to Tier-A compiler libraries (`lib/digest`, `.plan` files, `tests/runner/libhosts.sml`):

- **`lib/archive` & `lib/zip` refactor (`M1`):**
  - Added `ArchiveAes :> ARCHIVE_AES` (FIPS 197 AES-128/192/256 encrypt & decrypt, CBC zero-pad & streaming CBC, little-endian 128-bit CTR) and `ArchiveIo.concatSources` (64-bit random-access multi-volume concatenation for `.7z.001`..`.7z.NNN`).
  - Refactored `lib/zip/zip_crypto.sml` onto `ArchiveAes`, deleting ~170 lines of duplicated AES code with zero regressions (`tests/lib/zip/*` + `zipconf` 2/2 PASS).
- **`lib/compress` (`M2`-`M4`):**
  - Extracted shared internal `lib/compress/lzma_core.sml` from `lib/compress/lzma.sml`, added 7z 5-byte property helpers (`encodeProps5`, `decodeProps5`, `newRawDeflater`) to `Lzma`, and implemented `Lzma2 :> LZMA2` (props `0..40`, all 5 chunk control types, dictionary-preserving resets, constant-memory streaming, `maxDictSize` pre-allocation cap).
  - Implemented `Bcj :> BCJ` covering all 11 reversible pre-compression filters (`X86`, `Arm`, `ArmThumb`, `Arm64`, `PowerPc`, `Sparc`, `Ia64`, `RiscV`, `Delta 1..256`, `Swap2`, `Swap4`) with streaming `startOffset`, plus 4-stream `BCJ2` (`encodeBcj2`/`decodeBcj2`).
  - Implemented `Ppmd :> PPMD` (pure-SML Dmitry Shkarin PPMd Variant H / `PPMd7`, `order 2..64`, 5-byte 7z property header, `maxMemBytes` pre-allocation cap).
- **`lib/7z` (`M5`-`M10`):**
  - Six sealed modules (`SevenZipFormat`, `SevenZipCrypto`, `SevenZip`, `SevenZipStream`, `SevenZipEditor`, `SevenZipFs`) over `lib/archive`, `lib/compress`, `lib/encoding` (`Utf16LE`), `lib/digest` (`Sha256`), `lib/random`, `lib/calendar`, and `lib/pretty`.
  - Emits canonical 7-Zip decode-order Folder Coder chains (`[7zAES, Compressor, Filter]` and `[Compressor, BCJ2]`) and `AllAreDefined = 1` `kWinAttributes` for 100% interop with `7-Zip`, `bsdtar`/`libarchive`, `unar`, and `py7zr`.
- **Verification & Conformance (`M11`-`M12`):**
  - `bin/rune-test run 'lib/compress/*' 'lib/archive/*' 'lib/zip/*' 'lib/arj/*' 'lib/lha/*' 'lib/7z/*' 'lib/examples/zip/*' 'lib/examples/arj/*' 'lib/examples/lha/*' 'lib/examples/7z/*' 'examples/inventory'`: **81/81 PASS** (including 16 MiB fixed-heap `7z/@bomb-bound` rejecting all 15 adversarial attack classes and 3 `RuneOnly` examples under `examples/7z/`).
  - `bin/rune-test run 'lib/png/*' 'lib/tiff/*' 'lib/svg/*' 'lib/pdf/*'`: **61/61 PASS**.
  - `bin/rune-external sevenzipconf --require-oracles`: **6/6 PASS (0 fail, 0 skip)** against live `7-Zip 23.01` (17 bidirectional checks incl. `BCJ2`, `PPMd7`, `7zAES` encrypted headers, and `.7z.001` multi-volume), `bsdtar`/`libarchive 3.7.2` (9 bidirectional checks), `unar 1.10.1` (5 checks), `py7zr 0.11.3` (bidirectional encrypted headers + LZMA2), **84 valid + 19 negative/OOM official `libarchive` + `Apache Commons Compress` 7z fixtures**, and **19 embedded offline golden fixtures** (`--no-oracle`).
  - `zipconf` (**2/2 PASS**), `arjconf` (**2/2 PASS**), `lhaconf` (`--no-oracle` PASS).
  - `tests/lib/7z/bench.sml` deterministic `-O2 --count` baseline: `25,699,083 instructions, 15,156,928 bytes, 89,489 objects`.
  - `make docs && make check-docs`: **12/12 PASS** (`docs/lib/7z/` 41 files, `docs/lib/compress/` 66 files, `docs/lib/archive/` 36 files, `docs/lib/README.md` updated).
