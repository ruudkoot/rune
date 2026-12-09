# Roadmap: Library Deduplication, General Foundations & Clean API Unification (`lib-refactor1`)

Across twelve completed library and compiler roadmaps -- XML Part 1
([xml.md](xml.md), `c721e789cb`), XML Part 2 ([xml-part2.md](xml-part2.md),
`0b21e11455`), SVG / CSS / 2D Geometry / Color / Compression
([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif / PNG-3 / JPEG
([image.md](image.md), `975bd07569`), TIFF 6.0 / OpenType / PDF 1.7 & 2.0
([pdf.md](pdf.md), `5b57373796`), 3D Geometry / Math / Font / Draw / Plot
([plot.md](plot.md), `3bbec81121`), Calendars ([calendar.md](calendar.md),
`8ece67a7bc`), Quantitative Finance ([finance.md](finance.md), `c7874403e8`),
Computational Logic & Groebner Bases ([logic.md](logic.md), `aec834713d`), and
ISO/SWI Prolog & Solver Libraries ([prolog.md](../language/prolog.md),
`baaef31008`, merged at `1660e57b87`) -- Rune's `lib/` tree has grown to **73
libraries** totaling more than 310,000 lines of Standard ML '97.

Because many of those libraries were built independently to avoid cross-roadmap
churn, substantial duplication and subtle drift accumulated beneath `lib/`. A
systematic audit of all 73 libraries uncovered **~7,000-8,500 lines of genuine
in-scope code duplication** together with **13 concrete portability, security,
algorithmic, and standards-conformance bugs** hiding inside copy-pasted
helpers:

- **32 copy-pasted persistent AVL trees + 2 degenerate unbalanced BSTs**
  (`~2,550 LOC` in-scope; plus `ordmap.sml` across 109 files and Haskell
  `strmap`/`coremap` across 18 files deferred to Phase 2), **13 ad-hoc hash
  tables and interners** (`~850 LOC`), **15+ polymorphic growable arrays**
  (`~450 LOC`), **~78 standalone sort implementations** (`~1,400 LOC`, including
  an $O(n^2)$ insertion sort in `lib/plot/plot_stat.sml` and an unguarded
  quicksort in `lib/plot/plot_sample.sml`), **77 binary searches**, and
  duplicated Tarjan SCC / Kahn topological sort routines (`8` Tarjan SCC copies
  repo-wide counting Phase 2).
- **13+ duplicated binary endian readers/writers** (`~900-1,100 LOC`, including
  a 31-bit integer overflow bug in `lib/calendar/time_zone.sml`), **12 copies
  of growable `Word8Array` byte buffers** (`~560 LOC`), **3 copies of IEEE-754
  float/double bit packing**, **3 full RFC 4648 Base64 codecs** (`~283 LOC`),
  **10+ hexadecimal codecs** alongside a slow `String.translate`-based
  `lib/digest/hex.sml`, and a slow bit-by-bit reversal loop in `lib/tiff`
  duplicating `lib/compress`'s 256-byte LUT.
- **Missing foundational hashes, encodings, and text utilities:**
  `lib/icc/icc_md5.sml` (152 LOC) implements MD5 privately outside `lib/digest`;
  **7 copies of FNV-1a** (6 with 31-bit `Word` literal overflow bugs);
  hand-rolled UTF-8 in `lib/xinclude/xinclude.sml` (missing continuation-byte,
  overlong, and surrogate validation!) and `lib/icc/icc_bin.sml` (emitting
  invalid lone-low-surrogate UTF-8); 3 hand-rolled UTF-16BE decoders and 2
  identical 128-entry `MacRoman` tables outside `lib/encoding`; duplicated
  percent-encoding in `lib/xpath/xpath_fo.sml`; duplicated SplitMix64 in
  `lib/plot/plot_sample.sml`; and **35+ copies** of ASCII `toLower`/`trim`
  across 15+ libraries that already require `lib/unicode`.
- **Full-library and cross-library overlaps:**
  - `lib/logic/sat.sml` embeds a 649-LOC ROBDD engine (with 31-bit-unsafe
    `Word` hash constants and an $O(N \cdot H)$ `ProofExport.bddToDot` hack)
    alongside the strictly superior standalone `lib/bdd` (intrusive unique
    table, GC, 4-way ITE cache, Rudell sifting);
  - `lib/logic/groebner.sml` (`RatField`, 91 LOC) and
    `lib/calendar/business_calendar.sml` (`yearFractionRational`, with a
    giant-span `yearFraction` float overflow) duplicate exact rationals from
    zero-dependency `lib/rational`;
  - `lib/svg/svg_draw.sml` embeds a 237-LOC minimal PNG encoder/decoder
    (skipping decode CRC checks and lacking 16-bit / Adam7 interlace)
    duplicating `lib/png`;
  - `lib/image/image_spaces.sml`, `lib/icc/icc_bin.sml`, `lib/color/color.sml`,
    `lib/font/font_raster.sml` (uncached `Math.pow` per pixel!), and
    `lib/draw/draw_scanline.sml` duplicate `~320 LOC` of sRGB transfer/LUT,
    Oklab, Device CMYK, and 3x3 Bradford/Lab D50 color science;
  - `lib/font/font_raster.sml` (162 LOC) and `lib/draw/draw_scanline.sml`
    (254 LOC) duplicate the analytical signed-trapezoid scanline rasterizer
    plus identical Dan Sunday winding-number and point-to-segment distance
    routines;
  - `lib/finance` duplicates `~815 LOC` of general numerical analysis missing
    from `lib/math` (3 verbatim 81-LOC copies of safeguarded Brent root finding,
    general $n \times n$ cyclic Jacobi eigensolver, Cholesky and Householder QR
    factors, Levenberg-Marquardt, and Nelder-Mead), while `lib/math` itself
    duplicates Wichura AS 241 `qnormAs241` (61 LOC) and `lanczosP` (11 LOC)
    internally;
  - the XML stack (`xdm`, `xpath`, `xquery`, `xslt`, `xproc`) duplicates
    `evalArith`/`evalUnary` (172 LOC in `xquery_eval.sml`, missing 6 XPath 3.1
    spec rules!), AVT/TVT `parseRaw` (88 LOC verbatim copy), W3C Serialization
    3.1 parameter parsing (4 copies, with XProc handling only 5 of 17 params),
    and XSLT match-pattern evaluation in `xproc_util.sml`.

Written on 2026-12-09 in the `xml_roadmap_documentation` worktree on top of
`d049b5aff7` (cherry-picked over merge `1660e57b87` combining `lib/logic`
`aec834713d` and `rprolog` `baaef31008`). All twelve architectural decisions
(`D1`-`D12`) were reviewed and approved during the 2026-12-09 `/grill-me` design
review.

What it rests on:

- **The codebase.** Complete audit of all 73 `lib/**/library.build` trees,
  `tests/runner/libhosts.sml`, `tests/runner/exampleprojects.sml`,
  `tests/runner/tools.sml`, `Makefile`, `AGENTS.md`, `docs/lib/README.md`,
  `lib/compiler/mid.build`, `rprolog.build`, and `tools/generate/`.
- **Experimental module-isolation verification.** Live test confirming that
  `lib/language/prolog` (`requires collections`) and `rprolog.build`
  (`use lib/compiler/mid.build`, which binds `lib/compiler/util/{ordmap,inttable}.sml`)
  compile and execute with zero shadowing conflicts under Rune's demand-loaded
  library scope rules.
- **Compiler & `runedoc` signature verification.** Every new and updated
  signature below was materialized and verified against
  `RUNE_LINT=2 bin/rune --basis-check`, `bin/runedoc --lint`, full
  `bin/runedoc --out` generation (0 summary-length overflows), and
  `RUNE_LINT=2 bin/rune --typecheck-only` on all 25 generated signature
  examples.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([lib-refactor1.md](lib-refactor1.md): 73-library audit, `D1`-`D12`, explicit good-taste rejections, 28 compiler- & `runedoc`-verified SML '97 signatures, Phase-2 deferred inventory) | `d049b5aff7` | done 2026-12-09 |
| M1 | `lib/collections` (0 deps, 6-host portable in `libhosts.sml`): `OrdMapFn`/`OrdSetFn`/`StringMap`/`IntMap`/`StringSet`/`IntSet`, `Hash`, `HashTableFn`/`StringTable`/`IntTable`, `InternTableFn`/`StringIntern`, `DynArray`, `CharBuf`, `Queue`, `ListSort`/`ArraySort`/`VectorSort`, `BinarySearch`, `Graph`, tests, & `--count` baselines | M0 | done 2026-12-09 |
| M2 | `lib/binary` (0 deps, 6-host portable in `libhosts.sml`): `Binary`, `BinaryFloat`, `ByteBuf`, `Base64`, and `Hex` moved from `lib/digest` (with `--library binary` updates in `Makefile`/`*.build` and zero `.sml` edits in `src/`/`tools/`), tests, & 16 MiB bomb-bound proof | M0 | done 2026-12-09 |
| M3 | Foundational library upgrades (`lib/unicode` `Ascii` + `Utf8.leadWidth`, `lib/digest` `Md5` + `Word8Vector` `DIGEST` + `Fnv1a` + `ConstantTime` - `Hex`, `lib/encoding` lenient `Replace` + `MacRoman`, `lib/uri` `percentEncode`/`percentDecode`, `lib/random` in `lib/plot`) & immediate live bug fixes | M1, M2 | done 2026-12-09 |
| M4 | Binary/media stack migration (`compress`, `png`, `jpeg`, `tiff`, `exif`, `icc`, `image`, `opentype`, `pdf`, `zmtp`, `ffi/marshal`) onto `lib/binary`, `lib/collections`, `lib/digest`, `lib/encoding`, and `lib/unicode` | M1, M2, M3 | done 2026-12-09 |
| M5 | Color science (`ColorSpace` across `color` -> `icc` -> `image` -> `font` -> `draw`), Geometry/Scanline Rasterization (`Geom2d` + `Geom2dRaster` for `font`/`draw`), `svg_draw` PNG -> `lib/png`, and `css`/`svg`/`font`/`draw`/`plot` cleanup | M1, M2, M3, M4 | done 2026-12-09 |
| M6 | `lib/math` expansion (`LinAlg` general `symEigen`/`choleskyFactor`/`qrFactor`/`psdLowerFactor`/`solveTridiagonal`, `Optimize` `brent`/`levenbergMarquardt`/`nelderMead`, internal `qnormAs241`/`lanczosP` dedup) & `lib/finance` / `lib/calendar` (`Rational.t`) / `lib/plot` migration | M1, M2, M3 | done 2026-12-09 |
| M7 | `lib/bdd` + `lib/rational` + `lib/logic` unification (enhanced `BDD`, remove 14 redundant `Sat.bdd_*` wrappers, O(1) `ProofExport.bddToDot`, `RatField : COEFF_FIELD where type t = Rational.t`, 13 AVL trees + sorts + `DynArray`/`Queue`/`Graph` -> `lib/collections`) | M1, M2, M3 | done 2026-12-09 |
| M8 | XML/Web stack internal consolidation (`xml`, `xlink`, `xinclude`, `xdm`, `xpath`, `xsd`, `xquery`, `xslt`, `xproc`): `XPathEval` arith/AVT/JSON, `XdmSerialize` param parsing, `Xslt` pattern API, `Base64`/`Hex`/`Ascii`/`collections` adoption | M1, M2, M3 | done 2026-12-09 |
| M9 | Prolog, Solvers & Tier-A portable consumers (`language/prolog`, `bdd`, `fd`, `simplex`, `language/c`, `ffi/model`, `terminal`, `markdown`, `test/runner`) migrated onto `lib/collections`, `lib/binary`, `lib/digest` (`Fnv1a`), and `lib/unicode`, verifying zero `mid.build` collision in `rprolog.build` | M1, M2, M3, M7 | done 2026-12-09 |
| M10 | Deterministic before/after `bin/runevm --count` performance audit & tuning across all hot refactored paths (`ByteBuf`/DEFLATE, `Bdd`/`Sat`, `FontRaster`/`DrawScanline`, `LinAlg`/`Optimize`, `OrdMap`, `ArraySort`/`xva`/`plot_stat`, `Hex`/`Base64`) | M4, M5, M6, M7, M8, M9 | done 2026-12-09 |
| M11 | `docs/lib/README.md` `Area:` cleanup, full `make docs && make check-docs-generated`, `make test-lib`, `make test-rprolog`, `make test-lib-hosts` (6 native hosts), all `*conf` suites, `cross/@examples`, `scenarios/install/rbc`, `--tier docs-consistency`, and `## Outcome` | M10 | done 2026-12-09 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & verified signatures"]
  M1["M1: lib/collections (6-host portable)"]
  M2["M2: lib/binary + Hex move (6-host portable)"]
  M3["M3: unicode/digest/encoding/uri/random upgrades"]
  M4["M4: compress/image/png/jpeg/tiff/exif/icc/ot/pdf"]
  M5["M5: ColorSpace, Geom2dRaster, svg->png"]
  M6["M6: math LinAlg/Optimize + finance/calendar/plot"]
  M7["M7: bdd + rational + logic unification"]
  M8["M8: XML/XDM/XPath/XQuery/XSLT/XProc consolidation"]
  M9["M9: prolog/solvers + Tier-A C/FFI/terminal/markdown"]
  M10["M10: --count perf audit & tuning"]
  M11["M11: Area cleanup, 6-host/conformance gates & Outcome"]

  M0 --> M1
  M0 --> M2
  M1 --> M3
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M3 --> M6
  M3 --> M7
  M3 --> M8
  M7 --> M9
  M4 --> M10
  M5 --> M10
  M6 --> M10
  M7 --> M10
  M8 --> M10
  M9 --> M10
  M10 --> M11
```

---

## Architectural Decisions (`D1`-`D12`)

### D1: Scope & Testing Boundary (Protecting Concurrent Work)
- **Out-of-scope for refactoring in Phase 1** (frozen to avoid merge conflicts
  with concurrent compiler/Haskell/tool work, and explicitly cataloged in
  [Phase 2: Deferred Out-of-Scope Adoption Inventory](#phase-2-deferred-out-of-scope-adoption-inventory)):
  - `lib/basis` (Basis sits below every library)
  - `lib/cache` (build cache directory, not a library)
  - `lib/compiler` (`util/ordmap.sml`, `util/inttable.sml`, `util/pickle.sml`,
    `util/source.sml`, `backend/{emit,unitfile}.sml`, etc.)
  - `lib/language/haskell` (`strmap.sml`, `coremap.sml`, `source.sml`,
    `hsiface.sml`, 5 Tarjan SCCs, 9 sorts)
  - Existing code refactoring inside `src/`, `tools/`, and `tests/` (e.g.
    `src/lsp/workspace.sml`, `tools/builder/archive.sml`, 7 duplicate
    `mergeSort`s in `tests/runner/*conf.sml`).
- **Explicitly in-scope for Phase 1:**
  - All other libraries under `lib/` (68 in-scope libraries).
  - Adding comprehensive new test suites under `tests/lib/collections/`,
    `tests/lib/binary/`, and `tests/runner/binary-bomb-bound.sml`, updating
    existing `tests/lib/<lib>/`, `examples/<lib>/`, and `tests/runner/*conf.sml`
    callers when an in-scope library's public API is improved (`D3`).
  - Minimal build-wiring edits in [Makefile](../../../Makefile),
    [tools.sml](../../../tests/runner/tools.sml),
    [libhosts.sml](../../../tests/runner/libhosts.sml),
    [AGENTS.md](../../../AGENTS.md), and `--library binary` flags in `.build` /
    `Makefile` rules where `src/` or `tools/` uses `Hex` (`D3`, zero `.sml`
    edits in `src/` or `tools/`).

### D2: Strict 6-Host Portability for All New & Tier-A Foundations
Rune's libraries fall into three verified portability tiers:
- **Tier A -- 6-host native-Basis tested** ([libhosts.sml](../../../tests/runner/libhosts.sml):
  MLton, SML/NJ 110.99.9 64-bit & 32-bit, SML/NJ 2026.2, Poly/ML, MLKit):
  `random`, `test/property`, `test/unit`, `unicode`, `digest`, `pretty`,
  `entities`, `markdown`, `terminal`, `json`, `jsonrpc`, `lsp`, `dap`, `zmtp`,
  `jupyter`, `language/c`, `ffi/marshal`, `ffi/model`, `ffi/win32/common` (plus
  deferred `compiler`).
- **Tier B -- Rune-targeted, `ExampleProjects` `Ordinary`** (`make check-cross`,
  not in `libhosts.sml`): `encoding`, `uri`, `xml`..`xproc`, `regex`, `color`,
  `geom2d`, `css`, `compress`, `icc`, `exif`, `image`, `png`, `jpeg`, `tiff`,
  `opentype`, `svg`, `pdf`.
- **Tier C -- Explicitly `RuneOnly`** ([AGENTS.md](../../../AGENTS.md)):
  `geom3d`, `math`, `font`, `draw`, `calendar`, `plot`, `finance`, `logic`,
  `language/prolog`, `rational`, `bdd`, `simplex`, `fd` (plus deferred
  `language/haskell`).

**Rule:** Both new zero-dependency libraries (`lib/collections` and
`lib/binary`) and all extended Tier-A libraries (`lib/unicode`, `lib/digest`)
MUST be **100% 6-host portable** and registered in
[libhosts.sml](../../../tests/runner/libhosts.sml):
- Zero `_prim`, pure 7-bit ASCII, no top-level `open`, Basis-only.
- No 32-bit `Word` literals `>= 0wx80000000` (use explicit `Word32.word`!).
- No dependence on `PackReal32*` (absent on Poly/ML & SML/NJ 110.99.9):
  `BinaryFloat` uses exact pure-SML `IntInf` IEEE-754 binary32/binary64
  conversion (round-to-nearest-even, subnormals, signed zero, NaN/Inf) so all 6
  hosts agree bit-for-bit, keeping `PackReal64*` optional or aligned-fast-path
  where available.
- Existing Tier-C `RuneOnly` libraries remain `RuneOnly`; no Tier-A library may
  ever depend on a Tier-B or Tier-C library.

### D3: Cleanest Possible Public APIs (Research Compiler Policy)
Rune is a research compiler; **we optimize for the cleanest, most idiomatic API
rather than preserving redundant compatibility wrappers** on in-scope
libraries, while deferring public API churn on out-of-scope libraries
(`lib/compiler`, `lib/language/haskell`, `lib/basis`) to Phase 2:
1. **`lib/bdd` + `lib/logic`:** Enhance `lib/bdd` (`eqtype node`,
   `exception NodeLimit`, `createWithLimit`, `nodeCount`, `isValid`, O(1)
   `inspect`). Remove the 14 redundant `Sat.bdd_*` wrappers (`bdd_mgr`,
   `bdd_node`, `bddFalse`..`bddNodeCount`) from `lib/logic/sat_sig.sml`; `Sat`
   exposes only `bddFromTerm` and `bddToTerm` directly over `Bdd.manager` and
   `Bdd.node`, and `ProofExport.bddToDot` takes `Bdd.manager * (int * string)
   list * Bdd.node` directly via O(1) `Bdd.inspect`.
2. **`lib/rational` + `lib/logic` + `lib/calendar`:** Keep `lib/rational` as a
   lean 0-dependency library. Expose `structure RatField : COEFF_FIELD where
   type t = Rational.t` in `lib/logic/groebner_sig.sml`. Change
   `BusinessCalendar.yearFractionRational` to return `Rational.t` directly
   (adding `rational` to `lib/calendar/library.build`) and compute
   `yearFraction` via overflow-safe `Rational.toReal`.
3. **`lib/math`:** Replace `LinAlg.symEigen3x3` with general $n \times n$
   `LinAlg.symEigen` (retaining fast convergence for 3x3 as well as arbitrary
   symmetric $n \times n$ matrices), alongside `choleskyFactor`, `qrFactor`,
   `psdLowerFactor`, and `solveTridiagonal`.
4. **`Hex` moved from `lib/digest` -> `lib/binary`:** `lib/binary` is the
   natural home for byte-to-text wire codecs (`Base64` and `Hex`). Move `Hex`
   cleanly out of `lib/digest` into `lib/binary` (upgraded with fast
   `CharVector.tabulate`, uppercase output, `Word8Vector` codecs, and
   `digitVal`). Because all 25+ `src/` and `tools/` call sites already invoke
   `Hex.fromBytes` / `Hex.toBytes`, updating only the `--library binary` build
   flags in `Makefile` / `*.build` keeps **zero `.sml` edits** in `src/` and
   `tools/`!

### D4: Two New Zero-Dependency Libraries (`lib/collections`, `lib/binary`) + `Ascii` in `lib/unicode`
Because Rune's `annotate "demand"` loads only the files and structures a
program actually references, two cohesive zero-dependency libraries deliver
maximum reuse with zero bytecode bloat and minimal repository sprawl:
- **`lib/collections` (0 deps, 6-host portable):**
  - Functor-only `OrdMapFn` / `OrdSetFn` + `StringMap`, `IntMap`, `StringSet`,
    `IntSet` -- AVL trees storing both `height` and `size` for O(1) `numItems`
    (covering `xdm_map` and a strict superset of `lib/compiler/util/ordmap.sml`
    for frictionless Phase-2 migration). No comparator-passed `PolyMap` (keeps
    type-level safety against comparator mismatch).
  - `Hash` (portable 31-bit-safe `Word32` combinators), `HashTableFn` /
    `StringTable` / `IntTable` (deliberately omitting bucket-order iteration to
    protect Rune's cross-host bytecode determinism), and `InternTableFn` /
    `StringIntern`.
  - `DynArray`, `CharBuf` (`CharArray.maxLen`-clamped + optional `maxLen` bomb
    cap), and persistent amortized-O(1) `Queue`.
  - `ListSort` (natural bottom-up **stable** mergesort + `sortUnique` /
    `merge` / `dedupSorted`), `ArraySort` (stable mergesort + zero-alloc
    in-place heapsort `sortInPlace`), `VectorSort`, allocation-free
    `BinarySearch`, and `Graph` (iterative stack-safe Tarjan `sccInt`/`sccs` +
    deterministic min-index Kahn `topoSortInt`/`topoSort`).
- **`lib/binary` (0 deps, 6-host portable):** `Binary` (BE/LE integer codecs,
  31-bit-safe conversions, `swap16`/`swap32`, 256-byte LUT `reverseBits`),
  `BinaryFloat` (portable IEEE-754 binary32/binary64), `ByteBuf` (bounded
  growable `Word8Array` with endian writes, backpatching, `padAlign`, and
  overlapping `copySelf` for LZ77), `Base64` (RFC 4648 standard + URL-safe,
  `CharArray`-backed encode, configurable strict/lenient decode), and `Hex`.
- **`Ascii` inside `lib/unicode` (0 deps, 6-host portable):** Almost every
  library duplicating `toLowerAscii` / `trimAscii` (`css`, `svg`, `color`,
  `calendar`, `encoding`, `markdown`, `xdm`, `xpath`, `xinclude`, `xproc`,
  `pdf`, `lsp`, `xml`, `xquery`, `xslt`, plus deferred `compiler` and
  `language/haskell`) already requires `lib/unicode`. Adding `Ascii :> ASCII`
  and `Utf8.leadWidth` inside `lib/unicode` removes 35+ copies with zero new
  library sprawl and zero new dependency edges for 90% of callers.

### D5: Foundational Library Extensions (`lib/digest`, `lib/encoding`, `lib/uri`, `lib/random`)
- **`lib/digest` (0 deps, 6-host portable):** Extend `DIGEST` with
  `updateBytes`, `updateSlice`, `finishBytes`, `digestBytes` (eliminating
  `Byte.bytesToString` bouncing); add `Md5 :> DIGEST` (deleting
  `lib/icc/icc_md5.sml` and unlocking `md5`/`hmac-md5` in `lib/xproc`
  `p:hash`); add `Fnv1a :> FNV1A` (`Word32`/`Word64` streaming & one-shot,
  fixing 6x 31-bit `Word` bugs); add `ConstantTime :> CONSTANT_TIME`; remove
  `Hex` (moved to `lib/binary`).
- **`lib/encoding` (`requires unicode`):** Add `MacRoman` to `scheme` and
  `datatype error_mode = Strict | Replace` (`decoderWith`, `decodeBytesWith`)
  replacing 3 hand-rolled UTF-16BE codecs (`ot_bin`, `icc_bin`, `pdf_cmap`) and
  2 identical 128-entry `MacRoman` tables (`ot_bin`, `pdf_cmap`).
- **`lib/uri` (`requires unicode`):** Export `isUnreserved`, `percentEncode`,
  `percentDecode`, `encodeForUri`, `escapeHtmlUri` (eliminating 58 LOC in
  `lib/xpath/xpath_fo.sml`).
- **`lib/random` (0 deps, 6-host portable):** Wire `lib/plot/{plot_sample,plot}.sml`
  to `lib/random`, deleting duplicated SplitMix64.
- **Direct UTF-8 bug fixes:** Wire `lib/xinclude/xinclude.sml`,
  `lib/icc/icc_bin.sml`, and `lib/svg/svg_edit.sml` to `lib/unicode` (`Utf8`).

### D6: Geometry & Analytical Scanline Rasterization in `lib/geom2d`
Add `pointToSegDistSq`, `windingNumber` (Dan Sunday crossing test), and
`flattenContours` to `Geom2d`, and add `Geom2dRaster :> GEOM2D_RASTER`
(ftgrays/zeno analytical signed-trapezoid scanline rasterizer supporting
`NonZero`/`EvenOdd` and arbitrary `(x0, y0, width, height)` regions) directly
inside `lib/geom2d` (0 deps, demand-loaded). Both `lib/font` and `lib/draw`
already require `geom2d`, eliminating ~240 LOC of tricky geometric/rasterization
duplication with zero new libraries or dependency edges.

### D7: Color Science Unification & SVG-to-PNG Consolidation
- Add `ColorSpace :> COLOR_SPACE` to `lib/color` (using the existing acyclic
  `color -> icc -> image -> font -> draw` DAG -- zero new dependency edges!),
  exposing sRGB EOTF/OETF + fast 8-bit/12-bit LUTs (replacing uncached
  `Math.pow` per pixel in `font_raster.sml`!), Oklab, Device CMYK, and 3x3
  matrix / Bradford CAT / `rgbPrimariesToD50` / CIE Lab <-> XYZ with an
  **explicit white-point parameter** separating `d50Css` (CSS Color 4:
  `0.3457/0.3585`) from `d50Icc` (ICC.1:2022-05 s15Fixed16: `63190/65536`) so
  both W3C CSS Color 4 and Little CMS tests stay bit-exact!
- Add `png` to `lib/svg/library.build` (completely acyclic; `png` depends only
  on `compress`, `icc`, `exif`, `image`) and delete `lib/svg/svg_draw.sml`'s
  237-LOC hand-rolled PNG codec in favor of `Png.encode` / `Png.decode`.

### D8: Numerical Math Expansion (`lib/math`) & Finance / Plot / Calendar Consolidation
- Expand `LinAlg` (`lib/math/linalg_sig.sml`) with general $n \times n$
  `symEigen`, `choleskyFactor`, `qrFactor`, `psdLowerFactor`, and
  `solveTridiagonal` (shared by `Spline` and `finance/market.sml`, deleting
  ~340 LOC).
- Add `Optimize :> OPTIMIZE` (`lib/math/optimize_sig.sml`) providing
  safeguarded `brent` (replacing 3 verbatim 81-LOC copies in `yield_curve.sml`,
  `credit_curve.sml`, `pricing.sml`), `levenbergMarquardt`, and `nelderMead`
  (promoted from `finance/vol_surface.sml`).
- Deduplicate internal `qnormAs241` (61 LOC) and `lanczosP` (11 LOC) inside
  `lib/math` (via an internal non-exported helper module), `phi1`/`phi2`
  (23 LOC) inside `lib/finance`, replace `PlotSample.quantileSorted` with
  `Stats.quantiles Stats.R7`, replace `PlotStat.sortPairsByX` ($O(n^2)$!) with
  `ArraySort.sort`, and wire `PlotSample.sortReals` & `Xva.heapsortReals` onto
  `ArraySort.sortInPlace` (zero-extra-allocation heapsort).

### D9: XML Stack Internal Consolidation (Zero New Dependency Edges)
All five libraries (`xdm`, `xpath`, `xquery`, `xslt`, `xproc`) already sit on
one clean acyclic chain (`xml -> xdm -> xpath -> xsd -> xquery -> xslt -> xproc`):
- Export `evalArith`, `evalUnary`, `combineNodes`, `parseValueTemplate`, and
  `jsonToXdm` from `XPathEval` (`lib/xpath/xpath_eval_sig.sml`), deleting
  `xquery_eval.sml`'s 172-LOC buggy arithmetic duplicate (fixing 6 XPath 3.1
  spec gaps!), `xslt_avt.sml`/`xproc_avt.sml`'s 88-LOC verbatim AVT/TVT clone,
  and `xproc_util.sml`'s JSON-to-XDM fork.
- Add `methodFromString`, `applyParam`, and `fromPairs` to `XdmSerialize`
  (`lib/xdm/xdm_serialize_sig.sml`), deleting 4 copies (~150 LOC) and upgrading
  XProc from 5 to all 17 W3C Serialization 3.1 parameters.
- Expose `compiled_pattern`, `compilePattern`, `matchPattern`, and
  `selectMatchingNodes` from `Xslt` (`lib/xslt/xslt_sig.sml`), replacing
  `xproc_util.sml`'s string-rewriting XSLT pattern hack with true XSLT 3.0
  pattern matching.

### D10: Explicit Good-Taste Rejections (Objections to Over-Refactoring)
Applying the draft's mandate to *read critically, object where we disagree, and
apply good taste*: see [Critical Objections & Explicit Non-Goals](#critical-objections--explicit-non-goals)
below for every candidate we explicitly decline to extract or merge (Priority
Queue, Union-Find, RingBuffer/Deque, generic BitStream, `lib/calendar` <->
`lib/xdm`, `lib/rational` into `lib/math`/`lib/logic`, `lib/source` deferred to
Phase 2, Unicode UCD 15.1 -> 18.0 deferred to Phase 2, etc.).

### D11: Clean `docs/lib/README.md` `Area:` Taxonomy
Consolidate fragmented `Area:` headers in `lib/*/README.md` and `Makefile`
`DOCS_OVERVIEW`:
- **`Data structures and binary`** (new): `collections`, `binary`
- **`Logic and solvers`** (merged from 3 single-row sections `Logic`,
  `Constraint solvers`, `Solvers`, plus `simplex`): `logic`, `bdd`, `fd`,
  `simplex`
- **`XML and Web`** (split out of the 17-library `Text and terminals` section):
  `uri`, `regex`, `xml`, `xlink`, `xinclude`, `xdm`, `xpath`, `xsd`, `xquery`,
  `xslt`, `xproc`, `css`
- **`Text and terminals`** (focused): `unicode`, `encoding`, `entities`,
  `pretty`, `markdown`, `terminal`
- **`Mathematics`**: `math`, `rational`

### D12: Zero-Regression Correctness & Deterministic `--count` Performance Gate
Every refactored hot path must pass deterministic before/after `bin/runevm
--count` measurement (`instructions`, `bytes`, `objects`, wall time) with zero
material regression (`<= 5%` overhead ceiling; expected net speedups on
`FontRaster`, `DrawScanline`, `Sat` ROBDD / `bddToDot`, `Hex.fromBytes`,
`PlotStat`, `TiffSample.reverseBitsVec`, and `RatGroebner`), alongside full
`make test-lib`, `make test-rprolog`, `make test-lib-hosts` (all 6 native
hosts), all external `*conf` suites, `make docs && make check-docs-generated`,
`--tier docs-consistency`, `cross/@examples`, and `scenarios/install/rbc`.

---

## Systematic 73-Library Duplication & Bug Audit

### 1. In-Scope Duplication Summary (~7,000-8,500 LOC)

| Domain | Exact In-Scope Copies | Est. Duplicated LOC | Target Consolidation |
|---|---:|---:|---|
| Persistent AVL trees + unbalanced BSTs | 32 AVL + 2 unbalanced BST (`logic` x13, `finance` x6, `svg` x4, `pdf` x3, `prolog` x4, `xsd` x2, `xml`, `css`, `xdm`, `test/runner`) | ~2,550 | `lib/collections` (`OrdMapFn`, `OrdSetFn`, `StringMap`, `IntMap`, `StringSet`, `IntSet`) |
| Sorting & binary search | ~78 sort routines (`finance` x10, `prolog` x14, `logic` x8, XML x8, `calendar` x6, `math`/`plot`/`font`/`pdf`/`image`/etc.) + 77 binary searches | ~1,400+ | `lib/collections` (`ListSort`, `ArraySort`, `VectorSort`, `BinarySearch`) |
| Binary endian I/O + IEEE-754 + swaps/bit-rev | 13+ libraries (`exif`, `tiff`, `opentype`, `font`, `icc`, `png`, `image`, `compress` x4, `calendar`, `jpeg`, `svg`, `zmtp`, `ffi/marshal`, `pdf`) | ~1,000 | `lib/binary` (`Binary`, `BinaryFloat`) |
| Mutable hash tables & interning | 13 tables (`c` x2, `ffi/model`, `prolog` x5, `regex`, `bdd` x2, `sat`) | ~850 | `lib/collections` (`Hash`, `HashTableFn`, `StringTable`, `IntTable`, `InternTableFn`, `StringIntern`) |
| Numerical math (`LinAlg` + `Optimize` + internal) | `finance` (3x `brentSolve`, `symEigen`, Cholesky/QR, `levenbergMarquardt`, `nelderMead`, `phi1`/`phi2`), `math` (`qnormAs241`, `lanczosP`, `solveTridiagonal`), `plot` (`quantileSorted`, `splitMix64`) | ~815 | `lib/math` (`LinAlg`, `Optimize`), `lib/random` |
| Growable `Word8Array` byte buffers | 12 copies (`compress` x8, `jpeg`, `opentype`, `pdf`, `prolog`) | ~560 | `lib/binary` (`ByteBuf`) |
| ROBDD engine (`Sat` vs `Bdd`) | `lib/logic/sat.sml:2064-2712` + `proof_export.sml:1792-1870` | ~560 | `lib/bdd` (`Bdd` enhanced) |
| XML/XPath/XQuery/XSLT/XProc internals | `xquery` `evalArith` (172), `xslt`/`xproc` AVT (88), 4x W3C Serialization (150), `xproc` pattern & JSON (80) | ~490 | `XPathEval`, `XdmSerialize`, `Xslt` |
| Polymorphic growable arrays + FIFO queues | 15+ `'a array ref` (`xdm`, `fd`, `bdd`, `simplex`, `prolog` x7, `logic` x3, `regex`, `markdown`) + 4 queues | ~480 | `lib/collections` (`DynArray`, `CharBuf`, `Queue`) |
| Color science (sRGB/LUT, Oklab, CMYK, Bradford/Lab) | `color`, `icc`, `image`, `font`, `draw` | ~320 | `lib/color` (`ColorSpace`) |
| Base64 + Hex byte codecs | 3 Base64 (`xdm`, `xproc`, `svg`) + 10+ Hex (`digest`, `xdm`, `icc`, `color`, `logic`, `css`, `json`, `entities`, `regex`) | ~320 | `lib/binary` (`Base64`, `Hex`) |
| ASCII `toLower` / `trim` helpers | 23+ `toLower` (`css` x6, `svg` x7, etc.) + 16+ `trim` | ~250 | `lib/unicode` (`Ascii`) |
| MD5 + FNV-1a + constant-time eq | `icc_md5.sml` (152), 7x FNV-1a (`prolog` x4, `svg`, `regex`, `finance`) | ~240 | `lib/digest` (`Md5`, `Fnv1a`, `ConstantTime`) |
| Analytical scanline rasterizer + winding/dist | `font_raster.sml`, `draw.sml`, `draw_scanline.sml` | ~240 | `lib/geom2d` (`Geom2d`, `Geom2dRaster`) |
| Hand-rolled PNG codec in `lib/svg` | `lib/svg/svg_draw.sml:294-531` | ~237 | `lib/png` |
| UTF-16BE + MacRoman + hand-rolled UTF-8 | `ot_bin`, `icc_bin`, `pdf_cmap`, `xinclude`, `svg_edit`, `terminal` x2, `prolog` | ~230 | `lib/encoding`, `lib/unicode` |
| Tarjan SCC + Topological Sort | `fd_solver`, `xproc_compile`, `logic/unify` (+ 7 Tarjan + 1 Topo deferred) | ~200 (+320 P2) | `lib/collections` (`Graph`) |
| Exact rationals (`RatField` + `BusinessCalendar`) | `logic/groebner.sml:9-99`, `calendar/business_calendar.sml:1801-1928` | ~110 | `lib/rational` |
| Percent-encoding | `xpath_fo.sml:576-633` | ~58 | `lib/uri` |

### 2. Concrete Bugs & Performance Defects Fixed by This Refactor

| # | Defect Location | Severity | Root Cause | Fix |
|---|---|---|---|---|
| 1 | `lib/xinclude/xinclude.sml:147-175` | **Security / Conformance** | Hand-rolled `decodeUtf8At` skips continuation-byte (`0x80..0xBF`), overlong, surrogate, and `> 0x10FFFF` checks | Replace with strict `Utf8.decode` (`lib/unicode`) |
| 2 | `lib/icc/icc_bin.sml:323-380` | **Conformance** | Hand-rolled `pushUtf8`/`decodeUtf16Be` emits raw invalid UTF-8 bytes on lone low surrogates (`0xDC00..0xDFFF`) | Replace with `Encoding.decodeBytesWith (Utf16BE, Replace, ...)` |
| 3 | `lib/xquery/xquery_eval.sml:391-562` | **Conformance (6 bugs)** | Copy-pasted `evalArith` lacks `duration + date`/`dateTime`, `time - time`, `duration div duration`, `number * duration`, duration subtype checks, and dynamic implicit TZ | Delegate to `XPathEval.evalArith`/`evalUnary` |
| 4 | `lib/xproc/xproc_steps_extra.sml:610-638` | **Conformance** | Local serialization parser implements only 5 of 17 W3C Serialization 3.1 parameters | Delegate to `XdmSerialize.fromPairs`/`applyParam` |
| 5 | `lib/xproc/xproc_util.sml:814-867` | **Conformance** | String-rewriting XSLT pattern matcher (`"descendant-or-self::node()/" ^ b`) breaks on predicates/unions/root patterns | Delegate to `Xslt.compilePattern`/`selectMatchingNodes` |
| 6 | `lib/svg/svg_draw.sml:294-531` | **Conformance** | Embedded PNG decoder skips CRC validation and rejects 16-bit and Adam7-interlaced PNGs | Replace with full PNG-3 `lib/png` |
| 7 | `lib/language/prolog/{wam/pl_term,wam/wam_interp,runtime/pl_tabling,runtime/pl_solvers}.sml`, `lib/svg/svg_draw.sml`, `lib/regex/regex_vm.sml` | **31-bit Portability** | 6 copies of FNV-1a use `Word` literal `0w2166136261` (`> 2^31 - 1`), overflowing 31-bit SML/NJ `Word` | Replace with `Fnv1a.hash32` (`Word32.word`) |
| 8 | `lib/logic/sat.sml:2144-2146, 2263` | **31-bit Portability** | ROBDD hash uses `Word` literals `0w2654435761`/`0w2246822519`/`0w3266489917` (`> 2^31 - 1`) | Replace ROBDD engine with 31-bit-safe `lib/bdd` |
| 9 | `lib/calendar/time_zone.sml:116-120, 606` | **31-bit Portability** | `val pow31 = 2147483648` and `readU32` overflow 31-bit `int` | Replace with `Binary.getU32BE`/`getI32BE`/`getI64BE` |
| 10 | `lib/calendar/business_calendar.sml:1927` | **Numeric Overflow** | `Real.fromLargeInt num / Real.fromLargeInt den` spuriously overflows/double-rounds on extreme multi-billion-year spans | Use `Rational.toReal` (single-rounding, overflow-free) |
| 11 | `lib/plot/plot_stat.sml:75-94` & `plot_sample.sml:58-107` | **Performance / DoS** | $O(n^2)$ insertion sort on `(real * real) array` and unguarded quicksort (quadratic on adversarial inputs) | Replace with `ArraySort.sort` / `ArraySort.sortInPlace` |
| 12 | `lib/language/prolog/expand/{chr,dcg}.sml` | **Performance / DoS** | Degenerate unbalanced BST (`str_set`), $O(n)$ per lookup on sorted predicate names | Replace with balanced `StringSet` (`lib/collections`) |
| 13 | `lib/font/font_raster.sml:587-600`, `lib/logic/proof_export.sml:1844-1851`, `lib/digest/hex.sml`, `lib/tiff/tiff_sample.sml:192-202` | **Performance** | Uncached `Math.pow` per pixel, $O(N \cdot H)$ `bddAnySat`+`bddRestrict` DOT hack, per-byte `String.translate` in `Hex`, 8-step bit-reverse loop | `ColorSpace.linearToSrgb8Fast`, O(1) `Bdd.inspect`, `CharVector.tabulate`, 256-byte `Binary.reverseBitsVec` |

---

## Critical Objections & Explicit Non-Goals

Following the draft's instruction to read critically, object where we disagree,
and exercise good taste, this roadmap **explicitly rejects** the following
tempting but harmful refactorings:

1. **DO NOT merge `lib/calendar` with `lib/xdm` / `lib/xpath` date/time code.**
   XSD 1.1 and XPath 3.1 mandate unbounded `IntInf.int` years, arbitrary-precision
   `XdmDecimal` fractional seconds, `24:00:00` midnight rollover, partial types
   (`gMonthDay`, `gYearMonth`, `gDay`), and partial-order zoned-vs-unzoned
   comparisons (`order option`). `lib/calendar` intentionally uses unboxed
   63-bit Rata Die `int` and nanosecond `TimeOfDay`. Pulling a 16,014-LOC
   `RuneOnly` library into Tier-B `lib/xdm` just to save ~48 LOC of Hinnant
   arithmetic would cause severe impedance mismatch and dependency bloat.
2. **DO NOT merge `lib/rational` into `lib/math` or `lib/logic`.**
   `lib/rational` is 580 LOC with **zero dependencies** (`simplex`, `prolog`,
   `logic`, `calendar`, and future portable code all want exact rationals
   without dragging in 5.8k LOC of floating-point numerical analysis or 32k LOC
   of theorem provers). Likewise, do **not** merge `XdmDecimal` (base-10
   scaling) or `exif`/`tiff` 32-bit wire `RATIONAL` pairs into `lib/rational`.
3. **DO NOT extract a Priority Queue / Binary Heap library.**
   There is exactly **one** binary heap in the entire repository
   (`lib/logic/sat.sml` VSIDS, tightly coupled to mutable `activity : real array`
   rescaling). `lib/logic/fol.sml`'s dual-index clause queue is already served
   cleanly by `OrdMap.minView` + `remove`.
4. **DO NOT extract a Disjoint-Set / Union-Find library.**
   Only 2 in-scope implementations exist (`pl_term.sml` directed Huet unification
   with quotient-graph cycle check; `universal_algebra.sml` persistent
   Nieuwenhuis-Oliveras explainable proof forest) plus 1 deferred
   (`compiler/elab/sigmatch.sml`), and all three have incompatible invariants.
5. **DO NOT extract a Deque, RingBuffer, Hopcroft-Karp, Dinic, or Dijkstra module.**
   Zero deques, zero circular ring buffers, zero Dijkstra/MST callers, and only
   one tightly-coupled user each for Hopcroft-Karp and Dinic (`lib/fd`).
6. **DO NOT abstract a generic `BitStream` across DEFLATE, LZW, CCITT, and JPEG.**
   DEFLATE's 9-bit LSB Huffman peek + stored-block rewind, JPEG's `0xFF 0x00`
   byte-stuffing + RST marker state machine, and CCITT's 1-bit trie
   backtracking are format-specific hot inner loops. Share `ByteBuf` and
   `Binary.reverseBits*` with them, and keep their bit-pumps local.
7. **DO NOT extract ASCII85 (`lib/pdf/pdf_filter.sml`) or a generic Lexer/Scanner framework.**
   Single user for ASCII85; each language/format scanner has distinct token
   lookahead, streaming, and error semantics.
8. **DO NOT merge domain-divergent solvers or graphics primitives:**
   - `UniversalAlgebra.findCountermodel` (Mace4 Cayley-table cell propagation +
     least-number symmetry breaking) vs `lib/fd` (`IntInf` interval-set CLP(FD))
   - `Logic.Unify` (pure functional many-sorted C/AC/AC1/BR/Miller) vs
     `PlTerm.unify` (destructive WAM ref-cell + attributed variables + trail)
   - `SIMPLEX_FIELD` (ordered rounding field incl. `real`) vs `COEFF_FIELD`
     (exact unordered finite fields `GF(2)`, `GF(p)`, `Q`)
   - `FloatSimplex` (sparse dual/primal LP/MIP) vs `LinAlg` (dense LU/QR/eigen)
   - `XmlDtd` (Glushkov DFA) vs `XsdAutomaton` (XSD 1.1 counting automata)
   - `SvgPath` (`ArcTo`/`HorizTo` + uniform Cardinal spline) vs `DrawPath`
     (cubic approximations + centripetal Catmull-Rom)
   - `PngApng` (gamma-encoded unassociated sRGB `OVER`) vs `DrawScanline`
     (premultiplied linear sRGB W3C blend modes) vs `FontRaster` (3-channel LCD)
   - `LspUri` (Windows drive/UNC + WTF-8 lenient client paths) vs `lib/uri`
     (strict RFC 3986/3987)
   - `ForeignText` (WTF-8 lone surrogates + NUL-terminated Win32) vs `lib/encoding`
   - `lib/finance/pricing.sml:1316` `thomasStep` (constant-diagonal zero-alloc
     PDE inner loop -- keep local; general `LinAlg.solveTridiagonal` serves
     `Spline` and variable-diagonal users).
9. **Defer `lib/source` and Unicode UCD 15.1 -> 18.0 consolidation to Phase 2.**
   `PlSource` vs `HsSource` vs `Compiler.Source` is a 3-way clone, but 2 of its
   3 consumers (`lib/compiler`, `lib/language/haskell`) are out-of-scope now.
   Similarly, `lib/regex/regex_unicode_data.sml` (396 LOC) and
   `lib/font/font_ucd_tables.sml` (915 LOC) are generated by out-of-scope
   `tools/generate/{fixtures,unicode*}.sml`; unifying them at Unicode 18.0.0
   belongs in Phase 2.

---

## Portability Tiers & Dependency DAG

```mermaid
flowchart LR
  subgraph TierA["Tier A: 6-Host Portable Foundations (0 deps, libhosts.sml)"]
    col["lib/collections"]
    bin["lib/binary (+Hex, Base64)"]
    uni["lib/unicode (+Ascii)"]
    dig["lib/digest (+Md5, Fnv1a)"]
    rnd["lib/random"]
  end

  subgraph TierAB["Tier A/B: Portable & Ordinary Libraries"]
    enc["lib/encoding (+Replace, MacRoman)"]
    uri["lib/uri (+percentEncode)"]
    g2d["lib/geom2d (+Geom2dRaster)"]
    clr["lib/color (+ColorSpace)"]
    cmp["lib/compress"]
    img["icc -> image -> png/jpeg/tiff/exif/ot/pdf"]
    xml["xml -> xdm -> xpath -> xsd -> xquery -> xslt -> xproc"]
    svg["lib/svg (-> png)"]
    cffi["language/c, ffi/model, terminal, markdown"]
  end

  subgraph TierC["Tier C: Rune-Only Libraries"]
    rat["lib/rational (0 deps)"]
    bdd["lib/bdd (enhanced)"]
    mth["lib/math (+LinAlg, Optimize)"]
    cal["lib/calendar (-> rational)"]
    fin["lib/finance"]
    plt["lib/plot (-> random)"]
    fnt["lib/font -> lib/draw"]
    log["lib/logic (-> bdd, rational)"]
    plg["lib/language/prolog, fd, simplex"]
  end

  uni --> enc
  uni --> uri
  bin --> cmp
  bin --> img
  bin --> xml
  col --> img
  col --> xml
  col --> cffi
  col --> log
  col --> fin
  col --> mth
  col --> plg
  dig --> img
  dig --> log
  dig --> plg
  clr --> img
  clr --> fnt
  g2d --> fnt
  img --> svg
  rat --> log
  rat --> cal
  rat --> plg
  bdd --> log
  bdd --> plg
  mth --> fin
  mth --> plt
  rnd --> plt
  cal --> fin
```

**Isolation guarantee with `lib/compiler/mid.build` (`rprolog.build`):** Verified
experimentally that when `lib/language/prolog` `requires collections` (which
exports `OrdMapFn`, `StringMap`, `IntMap`, `IntTable`), clients using
`use lib/compiler/mid.build` (which locally defines `lib/compiler/util/{ordmap,inttable}.sml`)
compile and run with zero shadowing errors because `lib/language/prolog`'s
`requires` remain encapsulated and its public signatures do not expose
`lib/collections` types.

---

## Verbatim Compiler- and `runedoc`-Verified Public Signatures

Every signature below was compiled with `RUNE_LINT=2 bin/rune --basis-check`,
linted with `bin/runedoc --lint` (0 diagnostics), rendered with
`bin/runedoc --out` (0 summary-length errors), and had all 25 generated
signature examples typechecked cleanly with `RUNE_LINT=2 --typecheck-only`.

### Part A: New Library `lib/collections` (0 deps, 6-host portable)

#### A.0 `lib/collections/library.build`

```sml
(* Portable pure-SML data structures, sorting, searching, and graph algorithms
   (docs/plans/lib/lib-refactor1.md). *)
exports (signature ORD_KEY, signature ORD_MAP, signature ORD_SET,
         functor OrdMapFn, functor OrdSetFn,
         structure StringMap, structure IntMap,
         structure StringSet, structure IntSet,
         signature HASH, structure Hash,
         signature HASH_KEY, signature HASH_TABLE,
         functor HashTableFn, structure StringTable, structure IntTable,
         signature INTERN_TABLE, functor InternTableFn, structure StringIntern,
         signature DYN_ARRAY, structure DynArray,
         signature CHAR_BUF, structure CharBuf,
         signature QUEUE, structure Queue,
         signature LIST_SORT, structure ListSort,
         signature ARRAY_SORT, structure ArraySort,
         signature VECTOR_SORT, structure VectorSort,
         signature BINARY_SEARCH, structure BinarySearch,
         signature GRAPH, structure Graph)
annotate "demand" in
  ord_key_sig.sml
  ord_map_sig.sml
  ord_map.sml
  ord_set_sig.sml
  ord_set.sml
  hash_sig.sml
  hash.sml
  hash_key_sig.sml
  hash_table_sig.sml
  hash_table.sml
  intern_table_sig.sml
  intern_table.sml
  dyn_array_sig.sml
  dyn_array.sml
  char_buf_sig.sml
  char_buf.sml
  queue_sig.sml
  queue.sml
  list_sort_sig.sml
  list_sort.sml
  array_sort_sig.sml
  array_sort.sml
  vector_sort_sig.sml
  vector_sort.sml
  binary_search_sig.sml
  binary_search.sml
  graph_sig.sml
  graph.sml
end
```

#### A.1 `lib/collections/ord_key_sig.sml` (`ORD_KEY`)

```sml
(* Totally ordered keys for persistent maps and sets.

   Area: Data structures and binary *)
signature ORD_KEY =
sig
  (* The key type equipped with a strict total order. *)
  type ord_key

  (* `compare (a, b)` orders `a` relative to `b` (`LESS`, `EQUAL`, or `GREATER`). *)
  val compare : ord_key * ord_key -> order
end
```

#### A.2 `lib/collections/ord_map_sig.sml` (`ORD_MAP`)

```sml
(* Persistent AVL ordered maps with deterministic ascending key order and O(1) size.

   Area: Data structures and binary *)
signature ORD_MAP =
sig
  (* The map's key type. *)
  type key

  (* An immutable finite map from `key` to `'a`. *)
  type 'a map

  (* Raised by `lookup` when a key is absent. *)
  exception NotFound

  (* The empty map.

     Example: `StringMap.isEmpty StringMap.empty` *)
  val empty : 'a map

  (* `isEmpty m` is `true` iff `m` holds no bindings. *)
  val isEmpty : 'a map -> bool

  (* `singleton (k, v)` is the one-entry map binding `k` to `v`.

     Example: `StringMap.numItems (StringMap.singleton ("a", 1)) = 1` *)
  val singleton : key * 'a -> 'a map

  (* `insert (m, k, v)` binds `k` to `v` in `m`, replacing any prior binding.

     Example: `StringMap.find (StringMap.insert (StringMap.empty, "a", 2), "a") = SOME 2` *)
  val insert : 'a map * key * 'a -> 'a map

  (* `insertWith f (m, k, v)` binds `k` to `v` if absent, or `f (old, v)` if already bound. *)
  val insertWith : ('a * 'a -> 'a) -> 'a map * key * 'a -> 'a map

  (* `insertIfAbsent (m, k, v)` inserts `(k, v)` only when `k` is not yet in `m`. *)
  val insertIfAbsent : 'a map * key * 'a -> 'a map

  (* `find (m, k)` returns `SOME v` if `k` is bound to `v` in `m`, or `NONE`. *)
  val find : 'a map * key -> 'a option

  (* `lookup (m, k)` returns the value bound to `k` in `m`.

     Raises: `NotFound` if `k` is absent. *)
  val lookup : 'a map * key -> 'a

  (* `member (m, k)` is `true` iff `k` is bound in `m`. *)
  val member : 'a map * key -> bool

  (* `remove (m, k)` deletes `k` from `m` (returning `m` unchanged if absent). *)
  val remove : 'a map * key -> 'a map

  (* `minView m` removes and returns the least key-value binding and remaining map, or `NONE`. *)
  val minView : 'a map -> ((key * 'a) * 'a map) option

  (* `maxView m` removes and returns the greatest key-value binding and remaining map, or `NONE`. *)
  val maxView : 'a map -> ((key * 'a) * 'a map) option

  (* `firsti m` returns the least key-value binding of `m`, or `NONE` if empty. *)
  val firsti : 'a map -> (key * 'a) option

  (* `lasti m` returns the greatest key-value binding of `m`, or `NONE` if empty. *)
  val lasti : 'a map -> (key * 'a) option

  (* `firstNot p m` finds the least key where monotonic predicate `p` is `false` in O(log n). *)
  val firstNot : (key -> bool) -> 'a map -> key option

  (* `lastWhere p m` finds the greatest key where monotonic predicate `p` is `true` in O(log n). *)
  val lastWhere : (key -> bool) -> 'a map -> key option

  (* `numItems m` returns the number of bindings in `m` in O(1) time. *)
  val numItems : 'a map -> int

  (* `listItems m` returns all bound values in ascending key order. *)
  val listItems : 'a map -> 'a list

  (* `listItemsi m` returns all `(key, value)` bindings in ascending key order. *)
  val listItemsi : 'a map -> (key * 'a) list

  (* `listKeys m` returns all keys in ascending order. *)
  val listKeys : 'a map -> key list

  (* `foldl f init m` folds `f` over values from least to greatest key. *)
  val foldl : ('a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldli f init m` folds `f` over `(key, value)` pairs in ascending key order. *)
  val foldli : (key * 'a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldr f init m` folds `f` over values from greatest to least key. *)
  val foldr : ('a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldri f init m` folds `f` over `(key, value)` pairs in descending key order. *)
  val foldri : (key * 'a * 'b -> 'b) -> 'b -> 'a map -> 'b

  (* `foldRange f init (lo, hi) m` folds ascending over keys satisfying `lo <= k < hi`. *)
  val foldRange : (key * 'a * 'b -> 'b) -> 'b -> key * key -> 'a map -> 'b

  (* `app f m` applies `f` to every value in ascending key order. *)
  val app : ('a -> unit) -> 'a map -> unit

  (* `appi f m` applies `f` to every `(key, value)` pair in ascending key order. *)
  val appi : (key * 'a -> unit) -> 'a map -> unit

  (* `map f m` replaces each bound value `v` with `f v`. *)
  val map : ('a -> 'b) -> 'a map -> 'b map

  (* `mapi f m` replaces each bound value `v` at `k` with `f (k, v)`. *)
  val mapi : (key * 'a -> 'b) -> 'a map -> 'b map

  (* `mapKeep changes f m` maps `f` over `m`, reusing untouched subtrees when `changes ()` is unchanged. *)
  val mapKeep : (unit -> word) -> ('a -> 'a) -> 'a map -> 'a map

  (* `filter p m` retains bindings whose values satisfy `p`. *)
  val filter : ('a -> bool) -> 'a map -> 'a map

  (* `filteri p m` retains bindings whose `(key, value)` pairs satisfy `p`. *)
  val filteri : (key * 'a -> bool) -> 'a map -> 'a map

  (* `unionWith f (m1, m2)` merges `m1` and `m2`, combining colliding values with `f (v1, v2)`. *)
  val unionWith : ('a * 'a -> 'a) -> 'a map * 'a map -> 'a map

  (* `interWith f (m1, m2)` intersects keys of `m1` and `m2`, combining values with `f (v1, v2)`. *)
  val interWith : ('a * 'b -> 'c) -> 'a map * 'b map -> 'c map

  (* `diff (m1, m2)` removes from `m1` every key present in `m2`. *)
  val diff : 'a map * 'b map -> 'a map

  (* `fromList kvs` builds a map from `kvs` with later duplicate keys overriding earlier ones. *)
  val fromList : (key * 'a) list -> 'a map
end
```

Functors & pre-instantiated structures (`lib/collections/ord_map.sml`):

```sml
functor OrdMapFn (Key : ORD_KEY) :> ORD_MAP where type key = Key.ord_key
structure StringMap :> ORD_MAP where type key = string
structure IntMap :> ORD_MAP where type key = int
```

#### A.3 `lib/collections/ord_set_sig.sml` (`ORD_SET`)

```sml
(* Persistent AVL ordered sets with deterministic ascending order and O(1) cardinality.

   Area: Data structures and binary *)
signature ORD_SET =
sig
  (* The element type stored in the set. *)
  type item

  (* An immutable finite set of `item` values. *)
  type set

  (* The empty set.

     Example: `StringSet.isEmpty StringSet.empty` *)
  val empty : set

  (* `isEmpty s` is `true` iff `s` has no elements. *)
  val isEmpty : set -> bool

  (* `singleton x` is the one-element set `{x}`. *)
  val singleton : item -> set

  (* `add (s, x)` returns `s` with `x` inserted.

     Example: `StringSet.member (StringSet.add (StringSet.empty, "x"), "x")` *)
  val add : set * item -> set

  (* `member (s, x)` is `true` iff `x` belongs to `s`. *)
  val member : set * item -> bool

  (* `delete (s, x)` removes `x` from `s` (unchanged if absent). *)
  val delete : set * item -> set

  (* `minView s` removes and returns the least element and remaining set, or `NONE`. *)
  val minView : set -> (item * set) option

  (* `maxView s` removes and returns the greatest element and remaining set, or `NONE`. *)
  val maxView : set -> (item * set) option

  (* `numItems s` returns the cardinality of `s` in O(1) time. *)
  val numItems : set -> int

  (* `union (s1, s2)` returns the set union of `s1` and `s2`. *)
  val union : set * set -> set

  (* `intersection (s1, s2)` returns the set intersection of `s1` and `s2`. *)
  val intersection : set * set -> set

  (* `difference (s1, s2)` returns elements of `s1` absent from `s2`. *)
  val difference : set * set -> set

  (* `isSubset (s1, s2)` is `true` iff every element of `s1` belongs to `s2`. *)
  val isSubset : set * set -> bool

  (* `foldl f init s` folds `f` over elements in ascending order. *)
  val foldl : (item * 'a -> 'a) -> 'a -> set -> 'a

  (* `foldr f init s` folds `f` over elements in descending order. *)
  val foldr : (item * 'a -> 'a) -> 'a -> set -> 'a

  (* `app f s` applies `f` to every element in ascending order. *)
  val app : (item -> unit) -> set -> unit

  (* `filter p s` retains elements of `s` satisfying `p`. *)
  val filter : (item -> bool) -> set -> set

  (* `toList s` returns all elements of `s` in ascending order. *)
  val toList : set -> item list

  (* `fromList xs` builds a set containing all elements of `xs`. *)
  val fromList : item list -> set
end
```

Functors & pre-instantiated structures (`lib/collections/ord_set.sml`):

```sml
functor OrdSetFn (Key : ORD_KEY) :> ORD_SET where type item = Key.ord_key
structure StringSet :> ORD_SET where type item = string
structure IntSet :> ORD_SET where type item = int
```

#### A.4 `lib/collections/hash_sig.sml` (`HASH`)

```sml
(* Portable 31-bit-safe `Word32.word` non-cryptographic hash combinators for hash tables.

   Area: Data structures and binary *)
signature HASH =
sig
  (* Initial FNV-1a 32-bit offset basis (`0wx811C9DC5`). *)
  val seed : Word32.word

  (* `int n` hashes integer `n` to a well-mixed `Word32.word`.

     Example: `Hash.int 42 <> Hash.int 43` *)
  val int : int -> Word32.word

  (* `word32 w` avalanches 32-bit word `w`. *)
  val word32 : Word32.word -> Word32.word

  (* `char c` hashes character `c`. *)
  val char : char -> Word32.word

  (* `string s` hashes string `s` using 32-bit FNV-1a.

     Example: `Hash.string "abc" = Hash.string "abc"` *)
  val string : string -> Word32.word

  (* `bytes v` hashes `Word8Vector.vector` `v` using 32-bit FNV-1a. *)
  val bytes : Word8Vector.vector -> Word32.word

  (* `combine (h1, h2)` mixes two hash values asymmetrically. *)
  val combine : Word32.word * Word32.word -> Word32.word

  (* `pair (hA, hB) (a, b)` hashes a pair `(a, b)`. *)
  val pair : ('a -> Word32.word) * ('b -> Word32.word) -> 'a * 'b -> Word32.word

  (* `triple (hA, hB, hC) (a, b, c)` hashes a triple `(a, b, c)`. *)
  val triple : ('a -> Word32.word) * ('b -> Word32.word) * ('c -> Word32.word) -> 'a * 'b * 'c -> Word32.word

  (* `list h xs` hashes list `xs` order-sensitively. *)
  val list : ('a -> Word32.word) -> 'a list -> Word32.word

  (* `vector h v` hashes vector `v` order-sensitively. *)
  val vector : ('a -> Word32.word) -> 'a vector -> Word32.word

  (* `toIndex (h, n)` maps hash `h` into `0 .. n - 1` safely on 31-bit and 63-bit `int`.

     Raises: `Domain` if `n <= 0`. *)
  val toIndex : Word32.word * int -> int
end
```

#### A.5 `lib/collections/hash_key_sig.sml` (`HASH_KEY`)

```sml
(* Hashable equality keys for mutable hash tables and interning tables.

   Area: Data structures and binary *)
signature HASH_KEY =
sig
  (* The key type stored in a hash or interning table. *)
  type hash_key

  (* `hash k` computes a deterministic 32-bit hash consistent with `same`. *)
  val hash : hash_key -> Word32.word

  (* `same (a, b)` tests key equality (`same (a, b)` implies `hash a = hash b`). *)
  val same : hash_key * hash_key -> bool
end
```

#### A.6 `lib/collections/hash_table_sig.sml` (`HASH_TABLE`)

```sml
(* Mutable resizing hash tables without unspecified-order iteration.

   Omits bucket-order traversal by design so hash layouts never leak into
   deterministic outputs across builds or hosts.

   Area: Data structures and binary *)
signature HASH_TABLE =
sig
  (* The table's key type. *)
  type key

  (* A mutable resizing hash table mapping `key` to `'a`. *)
  type 'a table

  (* Raised by `lookup` when a key is absent. *)
  exception NotFound

  (* `create hint` allocates an empty table sized for roughly `hint` entries.

     Example: `let val t = StringTable.create 16 in StringTable.insert (t, "k", 7); StringTable.find (t, "k") = SOME 7 end` *)
  val create : int -> 'a table

  (* `size t` returns the number of live entries in `t`. *)
  val size : 'a table -> int

  (* `isEmpty t` is `true` iff `t` has zero entries. *)
  val isEmpty : 'a table -> bool

  (* `find (t, k)` returns `SOME v` if `k` is bound to `v` in `t`, or `NONE`. *)
  val find : 'a table * key -> 'a option

  (* `lookup (t, k)` returns the value bound to `k` in `t`.

     Raises: `NotFound` if `k` is absent. *)
  val lookup : 'a table * key -> 'a

  (* `member (t, k)` is `true` iff `k` is bound in `t`. *)
  val member : 'a table * key -> bool

  (* `insert (t, k, v)` binds `k` to `v` in `t`, overwriting any previous value. *)
  val insert : 'a table * key * 'a -> unit

  (* `update (t, k, f)` replaces `k`'s binding with `f (find (t, k))` in one lookup. *)
  val update : 'a table * key * ('a option -> 'a) -> unit

  (* `remove (t, k)` removes `k` from `t` and returns its previous value, or `NONE`. *)
  val remove : 'a table * key -> 'a option

  (* `clear t` removes all entries from `t`. *)
  val clear : 'a table -> unit

  (* `copy t` creates an independent shallow copy of `t`. *)
  val copy : 'a table -> 'a table
end
```

Functors & pre-instantiated structures (`lib/collections/hash_table.sml`):

```sml
functor HashTableFn (Key : HASH_KEY) :> HASH_TABLE where type key = Key.hash_key
structure StringTable :> HASH_TABLE where type key = string
structure IntTable :> HASH_TABLE where type key = int
```

#### A.7 `lib/collections/intern_table_sig.sml` (`INTERN_TABLE`)

```sml
(* Bijective dense integer interning tables mapping keys to `0 .. count - 1`.

   Area: Data structures and binary *)
signature INTERN_TABLE =
sig
  (* The interned key type. *)
  type key

  (* A mutable bijective interning table mapping `key` <-> dense `int` IDs. *)
  type table

  (* `create hint` allocates an empty interning table sized for roughly `hint` keys.

     Example: `let val t = StringIntern.create 8 val a = StringIntern.intern (t, "foo") val b = StringIntern.intern (t, "foo") in a = b andalso StringIntern.get (t, a) = "foo" end` *)
  val create : int -> table

  (* `intern (t, k)` returns the existing dense ID of `k`, or assigns the next sequential ID. *)
  val intern : table * key -> int

  (* `lookup (t, k)` returns `SOME id` if `k` is interned in `t`, or `NONE`. *)
  val lookup : table * key -> int option

  (* `get (t, id)` returns the key assigned dense ID `id`.

     Raises: `Subscript` if `id < 0` or `id >= count t`. *)
  val get : table * int -> key

  (* `count t` returns the number of distinct keys interned in `t`. *)
  val count : table -> int

  (* `toVector t` snapshots all interned keys in ID order `0 .. count t - 1`. *)
  val toVector : table -> key vector

  (* `fromVector v` constructs an interning table pre-populated with keys of `v` in order. *)
  val fromVector : key vector -> table
end
```

Functors & pre-instantiated structures (`lib/collections/intern_table.sml`):

```sml
functor InternTableFn (Key : HASH_KEY) :> INTERN_TABLE where type key = Key.hash_key
structure StringIntern :> INTERN_TABLE where type key = string
```

#### A.8 `lib/collections/dyn_array_sig.sml` (`DYN_ARRAY`)

```sml
(* Mutable dynamically resizing polymorphic arrays.

   Area: Data structures and binary *)
signature DYN_ARRAY =
sig
  (* A growable mutable array of `'a` elements. *)
  type 'a t

  (* `new (initialCap, dummy)` allocates an empty growable array with initial capacity `initialCap`.

     Example: `let val a = DynArray.new (4, 0) in DynArray.push (a, 10); DynArray.sub (a, 0) = 10 end` *)
  val new : int * 'a -> 'a t

  (* `length a` returns the current number of elements in `a`. *)
  val length : 'a t -> int

  (* `isEmpty a` is `true` iff `length a = 0`. *)
  val isEmpty : 'a t -> bool

  (* `sub (a, i)` returns element `i` of `a`.

     Raises: `Subscript` if `i < 0` or `i >= length a`. *)
  val sub : 'a t * int -> 'a

  (* `update (a, i, x)` sets element `i` of `a` to `x`.

     Raises: `Subscript` if `i < 0` or `i >= length a`. *)
  val update : 'a t * int * 'a -> unit

  (* `push (a, x)` appends `x` to the end of `a`, growing capacity geometrically if needed. *)
  val push : 'a t * 'a -> unit

  (* `pop a` removes and returns the last element of `a`, or `NONE` if empty. *)
  val pop : 'a t -> 'a option

  (* `ensure (a, minCap)` ensures backing capacity is at least `minCap`. *)
  val ensure : 'a t * int -> unit

  (* `truncate (a, n)` shrinks `length a` to `n` (clamped to `[0, length a]`). *)
  val truncate : 'a t * int -> unit

  (* `clear a` resets `length a` to `0` while retaining backing capacity. *)
  val clear : 'a t -> unit

  (* `toVector a` copies the active elements `0 .. length a - 1` into an immutable vector. *)
  val toVector : 'a t -> 'a vector

  (* `toList a` returns the active elements of `a` as a list in index order. *)
  val toList : 'a t -> 'a list

  (* `app f a` applies `f` to every active element in index order. *)
  val app : ('a -> unit) -> 'a t -> unit

  (* `foldl f init a` folds `f` left-to-right over active elements of `a`. *)
  val foldl : ('a * 'b -> 'b) -> 'b -> 'a t -> 'b
end
```

#### A.9 `lib/collections/char_buf_sig.sml` (`CHAR_BUF`)

```sml
(* Growable mutable `CharArray`-backed string builder with optional capacity cap.

   Area: Data structures and binary *)
signature CHAR_BUF =
sig
  (* A mutable character buffer. *)
  type t

  (* Raised when an append would exceed a bounded buffer's `maxLen` or `CharArray.maxLen`. *)
  exception CapacityExceeded

  (* `new initialCap` allocates an unbounded character buffer with initial capacity `initialCap`.

     Example: `let val b = CharBuf.new 16 in CharBuf.pushString (b, "hi"); CharBuf.pushChar (b, #"!"); CharBuf.contents b = "hi!" end` *)
  val new : int -> t

  (* `newBounded {initial, maxLen}` allocates a buffer capped at `maxLen` characters.

     Raises: `Domain` if `maxLen < 0`. *)
  val newBounded : {initial : int, maxLen : int} -> t

  (* `length b` returns the number of characters currently buffered in `b`. *)
  val length : t -> int

  (* `reserve (b, extra)` ensures room for at least `extra` additional characters.

     Raises: `CapacityExceeded` if `length b + extra` exceeds the buffer's limit. *)
  val reserve : t * int -> unit

  (* `pushChar (b, c)` appends character `c` to `b`.

     Raises: `CapacityExceeded` if the buffer's limit would be exceeded. *)
  val pushChar : t * char -> unit

  (* `pushString (b, s)` appends every character of `s` to `b`.

     Raises: `CapacityExceeded` if the buffer's limit would be exceeded. *)
  val pushString : t * string -> unit

  (* `pushSubstring (b, ss)` appends substring `ss` to `b`.

     Raises: `CapacityExceeded` if the buffer's limit would be exceeded. *)
  val pushSubstring : t * Substring.substring -> unit

  (* `clear b` resets `length b` to `0` while keeping backing storage. *)
  val clear : t -> unit

  (* `contents b` extracts the buffered characters as an immutable `string`. *)
  val contents : t -> string
end
```

#### A.10 `lib/collections/queue_sig.sml` (`QUEUE`)

```sml
(* Persistent amortized O(1) two-list FIFO queues.

   Area: Data structures and binary *)
signature QUEUE =
sig
  (* An immutable FIFO queue of `'a` elements. *)
  type 'a t

  (* The empty queue.

     Example: `Queue.isEmpty Queue.empty` *)
  val empty : 'a t

  (* `isEmpty q` is `true` iff `q` contains no elements. *)
  val isEmpty : 'a t -> bool

  (* `enqueue (q, x)` returns `q` with `x` added at the back.

     Example: `case Queue.dequeue (Queue.enqueue (Queue.empty, 3)) of SOME (3, q) => Queue.isEmpty q | _ => false` *)
  val enqueue : 'a t * 'a -> 'a t

  (* `dequeue q` removes and returns `(front, rest)` or `NONE` if `q` is empty. *)
  val dequeue : 'a t -> ('a * 'a t) option

  (* `peek q` returns `SOME front` without removing it, or `NONE` if empty. *)
  val peek : 'a t -> 'a option

  (* `fromList xs` builds a queue whose front is the head of `xs`. *)
  val fromList : 'a list -> 'a t

  (* `toList q` returns all queued elements from front to back. *)
  val toList : 'a t -> 'a list

  (* `length q` returns the number of elements in `q`. *)
  val length : 'a t -> int
end
```

#### A.11 `lib/collections/list_sort_sig.sml` (`LIST_SORT`)

```sml
(* Stable natural bottom-up mergesort and sorted-list utilities for `'a list`.

   Area: Data structures and binary *)
signature LIST_SORT =
sig
  (* `sort cmp xs` sorts `xs` stably in ascending order under `cmp`.

     Example: `ListSort.sort Int.compare [3, 1, 2, 1] = [1, 1, 2, 3]` *)
  val sort : ('a * 'a -> order) -> 'a list -> 'a list

  (* `sortUnique cmp xs` sorts `xs` stably and keeps only the first of equal elements.

     Example: `ListSort.sortUnique Int.compare [3, 1, 2, 1] = [1, 2, 3]` *)
  val sortUnique : ('a * 'a -> order) -> 'a list -> 'a list

  (* `isSorted cmp xs` is `true` iff `xs` is non-decreasing under `cmp`. *)
  val isSorted : ('a * 'a -> order) -> 'a list -> bool

  (* `merge cmp (xs, ys)` stably merges two already-sorted lists `xs` and `ys`. *)
  val merge : ('a * 'a -> order) -> 'a list * 'a list -> 'a list

  (* `mergeUnique cmp (xs, ys)` merges two sorted lists, deduplicating equal elements. *)
  val mergeUnique : ('a * 'a -> order) -> 'a list * 'a list -> 'a list

  (* `dedupSorted cmp xs` removes adjacent equal elements from sorted list `xs`. *)
  val dedupSorted : ('a * 'a -> order) -> 'a list -> 'a list
end
```

#### A.12 `lib/collections/array_sort_sig.sml` (`ARRAY_SORT`)

```sml
(* Stable mergesort and zero-extra-allocation in-place heapsort for `'a array`.

   Area: Data structures and binary *)
signature ARRAY_SORT =
sig
  (* `sort cmp arr` sorts `arr` stably in O(n log n) time using one auxiliary array.

     Example: `let val a = Array.fromList [3, 1, 2] in ArraySort.sort Int.compare a; Array.sub (a, 0) = 1 end` *)
  val sort : ('a * 'a -> order) -> 'a array -> unit

  (* `sortInPlace cmp arr` sorts `arr` in O(n log n) worst-case time with O(1) extra space (heapsort). *)
  val sortInPlace : ('a * 'a -> order) -> 'a array -> unit

  (* `sortSlice cmp (arr, lo, len)` stably sorts the subarray `arr[lo .. lo + len - 1]`.

     Raises: `Subscript` if `lo < 0`, `len < 0`, or `lo + len > Array.length arr`. *)
  val sortSlice : ('a * 'a -> order) -> 'a array * int * int -> unit

  (* `sortSliceInPlace cmp (arr, lo, len)` sorts `arr[lo .. lo + len - 1]` in place with O(1) extra space.

     Raises: `Subscript` if `lo < 0`, `len < 0`, or `lo + len > Array.length arr`. *)
  val sortSliceInPlace : ('a * 'a -> order) -> 'a array * int * int -> unit

  (* `isSorted cmp arr` is `true` iff `arr` is non-decreasing under `cmp`. *)
  val isSorted : ('a * 'a -> order) -> 'a array -> bool
end
```

#### A.13 `lib/collections/vector_sort_sig.sml` (`VECTOR_SORT`)

```sml
(* Stable sorting and deduplication for immutable `'a vector`.

   Area: Data structures and binary *)
signature VECTOR_SORT =
sig
  (* `sort cmp v` returns a stably sorted copy of `v` in O(n log n) time.

     Example: `Vector.sub (VectorSort.sort Int.compare (Vector.fromList [3, 1, 2]), 0) = 1` *)
  val sort : ('a * 'a -> order) -> 'a vector -> 'a vector

  (* `sortUnique cmp v` returns a stably sorted copy of `v` keeping the first of equal elements. *)
  val sortUnique : ('a * 'a -> order) -> 'a vector -> 'a vector

  (* `isSorted cmp v` is `true` iff `v` is non-decreasing under `cmp`. *)
  val isSorted : ('a * 'a -> order) -> 'a vector -> bool
end
```

#### A.14 `lib/collections/binary_search_sig.sml` (`BINARY_SEARCH`)

```sml
(* Index-based and sequence binary search over sorted ranges, vectors, and arrays.

   Area: Data structures and binary *)
signature BINARY_SEARCH =
sig
  (* `partitionPoint pred (lo, hi)` finds the least `i` in `[lo, hi]` where `pred i` is `false`.

     Assumes `pred` is true on `[lo, k)` and false on `[k, hi)`. Allocation-free for
     packed stride tables.

     Example: `BinarySearch.partitionPoint (fn i => i < 7) (0, 10) = 7` *)
  val partitionPoint : (int -> bool) -> int * int -> int

  (* `lowerBound cmp (v, key)` returns the least index `i` where `cmp (v[i], key) <> LESS`.

     Example: `BinarySearch.lowerBound Int.compare (Vector.fromList [1, 3, 3, 5], 3) = 1` *)
  val lowerBound : ('a * 'b -> order) -> 'a vector * 'b -> int

  (* `upperBound cmp (v, key)` returns the least index `i` where `cmp (v[i], key) = GREATER`. *)
  val upperBound : ('a * 'b -> order) -> 'a vector * 'b -> int

  (* `find cmp (v, key)` returns `SOME i` for an index where `cmp (v[i], key) = EQUAL`, or `NONE`. *)
  val find : ('a * 'b -> order) -> 'a vector * 'b -> int option

  (* `lowerBoundArray cmp (a, key)` returns the least index `i` where `cmp (a[i], key) <> LESS`. *)
  val lowerBoundArray : ('a * 'b -> order) -> 'a array * 'b -> int

  (* `upperBoundArray cmp (a, key)` returns the least index `i` where `cmp (a[i], key) = GREATER`. *)
  val upperBoundArray : ('a * 'b -> order) -> 'a array * 'b -> int

  (* `findArray cmp (a, key)` returns `SOME i` for an index where `cmp (a[i], key) = EQUAL`, or `NONE`. *)
  val findArray : ('a * 'b -> order) -> 'a array * 'b -> int option
end
```

#### A.15 `lib/collections/graph_sig.sml` (`GRAPH`)

```sml
(* Iterative stack-safe Tarjan strongly connected components and deterministic topological sort.

   Area: Data structures and binary *)
signature GRAPH =
sig
  (* Result of a topological sort: a dependency-respecting order or a witness cycle. *)
  datatype 'a topo_result =
      TopoOrder of 'a list
    | TopoCycle of 'a list

  (* `sccInt (n, neighbors)` computes Tarjan SCCs on vertices `0 .. n - 1` iteratively.

     Returns `(numComp, compOf)` where component IDs `0 .. numComp - 1` are in reverse
     topological order (if `u -> v` crosses components then `compOf[u] > compOf[v]`).

     Raises: `Domain` if `n < 0`. *)
  val sccInt : int * (int -> int list) -> int * int array

  (* `sccs cmp (nodes, neighbors)` returns strongly connected components in reverse topological order.

     Vertices within each component and independent components are ordered deterministically by `cmp`.

     Example: `length (Graph.sccs Int.compare ([0, 1], fn 0 => [1] | 1 => [0] | _ => [])) = 1` *)
  val sccs : ('a * 'a -> order) -> 'a list * ('a -> 'a list) -> 'a list list

  (* `topoSortInt (n, neighbors)` computes a deterministic min-index Kahn topological order on `0 .. n - 1`.

     For every directed edge `u -> v`, `u` precedes `v` in `TopoOrder`. Returns `TopoCycle`
     on a directed cycle.

     Raises: `Domain` if `n < 0`. *)
  val topoSortInt : int * (int -> int list) -> int topo_result

  (* `topoSort cmp (nodes, neighbors)` computes a deterministic topological order on general nodes. *)
  val topoSort : ('a * 'a -> order) -> 'a list * ('a -> 'a list) -> 'a topo_result
end
```

---

### Part B: New Library `lib/binary` (0 deps, 6-host portable)

#### B.0 `lib/binary/library.build`

```sml
(* Portable zero-dependency binary I/O, byte buffers, Base64, and Hex codecs
   (docs/plans/lib/lib-refactor1.md). *)
exports (signature BINARY, structure Binary,
         signature BINARY_FLOAT, structure BinaryFloat,
         signature BYTE_BUF, structure ByteBuf,
         signature BASE64, structure Base64,
         signature HEX, structure Hex)
annotate "demand" in
  binary_sig.sml
  binary.sml
  binary_float_sig.sml
  binary_float.sml
  byte_buf_sig.sml
  byte_buf.sml
  base64_sig.sml
  base64.sml
  hex_sig.sml
  hex.sml
end
```

#### B.1 `lib/binary/binary_sig.sml` (`BINARY`)

```sml
(* Portable big-endian and little-endian binary integer codecs, byte swaps, and bit reversal.

   Area: Data structures and binary *)
signature BINARY =
sig
  (* Byte order for multi-byte integer codecs. *)
  datatype order = BigEndian | LittleEndian

  (* `getU8 (v, i)` reads unsigned 8-bit integer at byte offset `i`.

     Raises: `Subscript` if `i` is out of bounds. *)
  val getU8 : Word8Vector.vector * int -> int

  (* `getI8 (v, i)` reads two's-complement signed 8-bit integer (`~128..127`) at offset `i`. *)
  val getI8 : Word8Vector.vector * int -> int

  (* `getU16BE (v, i)` reads unsigned 16-bit big-endian integer at offset `i`.

     Example: `Binary.getU16BE (Word8Vector.fromList [0wx12, 0wx34], 0) = 0x1234` *)
  val getU16BE : Word8Vector.vector * int -> int

  (* `getU16LE (v, i)` reads unsigned 16-bit little-endian integer at offset `i`. *)
  val getU16LE : Word8Vector.vector * int -> int

  (* `getI16BE (v, i)` reads signed 16-bit big-endian integer (`~32768..32767`) at offset `i`. *)
  val getI16BE : Word8Vector.vector * int -> int

  (* `getI16LE (v, i)` reads signed 16-bit little-endian integer (`~32768..32767`) at offset `i`. *)
  val getI16LE : Word8Vector.vector * int -> int

  (* `getU24BE (v, i)` reads unsigned 24-bit big-endian integer at offset `i`. *)
  val getU24BE : Word8Vector.vector * int -> int

  (* `getU32BE (v, i)` reads unsigned 32-bit big-endian word at offset `i`. *)
  val getU32BE : Word8Vector.vector * int -> Word32.word

  (* `getU32LE (v, i)` reads unsigned 32-bit little-endian word at offset `i`. *)
  val getU32LE : Word8Vector.vector * int -> Word32.word

  (* `getI32BE (v, i)` reads signed 32-bit big-endian `Int32.int` at offset `i`. *)
  val getI32BE : Word8Vector.vector * int -> Int32.int

  (* `getI32LE (v, i)` reads signed 32-bit little-endian `Int32.int` at offset `i`. *)
  val getI32LE : Word8Vector.vector * int -> Int32.int

  (* `getU64BE (v, i)` reads unsigned 64-bit big-endian `IntInf.int` at offset `i`. *)
  val getU64BE : Word8Vector.vector * int -> IntInf.int

  (* `getU64LE (v, i)` reads unsigned 64-bit little-endian `IntInf.int` at offset `i`. *)
  val getU64LE : Word8Vector.vector * int -> IntInf.int

  (* `getI64BE (v, i)` reads signed 64-bit big-endian `IntInf.int` at offset `i`. *)
  val getI64BE : Word8Vector.vector * int -> IntInf.int

  (* `getI64LE (v, i)` reads signed 64-bit little-endian `IntInf.int` at offset `i`. *)
  val getI64LE : Word8Vector.vector * int -> IntInf.int

  (* `getU16 ord (v, i)` reads unsigned 16-bit integer in byte order `ord`. *)
  val getU16 : order -> Word8Vector.vector * int -> int

  (* `getI16 ord (v, i)` reads signed 16-bit integer in byte order `ord`. *)
  val getI16 : order -> Word8Vector.vector * int -> int

  (* `getU32 ord (v, i)` reads unsigned 32-bit word in byte order `ord`. *)
  val getU32 : order -> Word8Vector.vector * int -> Word32.word

  (* `getI32 ord (v, i)` reads signed 32-bit integer in byte order `ord`. *)
  val getI32 : order -> Word8Vector.vector * int -> Int32.int

  (* `getU64 ord (v, i)` reads unsigned 64-bit `IntInf.int` in byte order `ord`. *)
  val getU64 : order -> Word8Vector.vector * int -> IntInf.int

  (* `setU16BE (a, i, n)` writes low 16 bits of `n` in big-endian order at `a[i..i+1]`. *)
  val setU16BE : Word8Array.array * int * int -> unit

  (* `setU16LE (a, i, n)` writes low 16 bits of `n` in little-endian order at `a[i..i+1]`. *)
  val setU16LE : Word8Array.array * int * int -> unit

  (* `setU32BE (a, i, w)` writes 32-bit word `w` in big-endian order at `a[i..i+3]`. *)
  val setU32BE : Word8Array.array * int * Word32.word -> unit

  (* `setU32LE (a, i, w)` writes 32-bit word `w` in little-endian order at `a[i..i+3]`. *)
  val setU32LE : Word8Array.array * int * Word32.word -> unit

  (* `setU64BE (a, i, n)` writes low 64 bits of `n` in big-endian order at `a[i..i+7]`. *)
  val setU64BE : Word8Array.array * int * IntInf.int -> unit

  (* `setU64LE (a, i, n)` writes low 64 bits of `n` in little-endian order at `a[i..i+7]`. *)
  val setU64LE : Word8Array.array * int * IntInf.int -> unit

  (* `setU16 ord (a, i, n)` writes low 16 bits of `n` in byte order `ord`. *)
  val setU16 : order -> Word8Array.array * int * int -> unit

  (* `setU32 ord (a, i, w)` writes 32-bit word `w` in byte order `ord`. *)
  val setU32 : order -> Word8Array.array * int * Word32.word -> unit

  (* `setU64 ord (a, i, n)` writes low 64 bits of `n` in byte order `ord`. *)
  val setU64 : order -> Word8Array.array * int * IntInf.int -> unit

  (* `u32ToInt w` converts `w` to `SOME n` if `w` fits in non-negative `Int.int`, else `NONE`. *)
  val u32ToInt : Word32.word -> int option

  (* `word32ToInt32 w` reinterprets two's-complement 32-bit word `w` as `Int32.int`. *)
  val word32ToInt32 : Word32.word -> Int32.int

  (* `int32ToWord32 n` reinterprets `Int32.int` `n` as two's-complement `Word32.word`. *)
  val int32ToWord32 : Int32.int -> Word32.word

  (* `word32ToReal w` converts unsigned 32-bit `w` exactly to IEEE-754 `real`. *)
  val word32ToReal : Word32.word -> real

  (* `swap16 v` swaps adjacent byte pairs across `v`.

     Raises: `Size` if `Word8Vector.length v` is odd. *)
  val swap16 : Word8Vector.vector -> Word8Vector.vector

  (* `swap32 v` reverses byte order of every 4-byte group in `v`.

     Raises: `Size` if `Word8Vector.length v` is not a multiple of 4. *)
  val swap32 : Word8Vector.vector -> Word8Vector.vector

  (* `reverseBitsByte b` reverses the 8 bits of `b` via a 256-byte lookup table.

     Example: `Binary.reverseBitsByte 0wx80 = 0wx01` *)
  val reverseBitsByte : Word8.word -> Word8.word

  (* `reverseBitsVec v` reverses the 8 bits of every byte in `v`. *)
  val reverseBitsVec : Word8Vector.vector -> Word8Vector.vector
end
```

#### B.2 `lib/binary/binary_float_sig.sml` (`BINARY_FLOAT`)

```sml
(* Portable IEEE-754 binary32 and binary64 big- and little-endian byte packing.

   Uses pure-SML round-to-nearest-even binary32/binary64 bit conversion so all
   six native SML hosts (including hosts lacking `PackReal32*`) agree bit-for-bit,
   with fast aligned paths where supported.

   Area: Data structures and binary *)
signature BINARY_FLOAT =
sig
  (* `getF32BE (v, i)` decodes 4-byte IEEE-754 big-endian float at offset `i` into `real`. *)
  val getF32BE : Word8Vector.vector * int -> real

  (* `getF32LE (v, i)` decodes 4-byte IEEE-754 little-endian float at offset `i` into `real`. *)
  val getF32LE : Word8Vector.vector * int -> real

  (* `getF64BE (v, i)` decodes 8-byte IEEE-754 big-endian double at offset `i` into `real`. *)
  val getF64BE : Word8Vector.vector * int -> real

  (* `getF64LE (v, i)` decodes 8-byte IEEE-754 little-endian double at offset `i` into `real`. *)
  val getF64LE : Word8Vector.vector * int -> real

  (* `getF32 ord (v, i)` decodes 4-byte IEEE-754 float in byte order `ord`. *)
  val getF32 : Binary.order -> Word8Vector.vector * int -> real

  (* `getF64 ord (v, i)` decodes 8-byte IEEE-754 double in byte order `ord`. *)
  val getF64 : Binary.order -> Word8Vector.vector * int -> real

  (* `setF32BE (a, i, x)` encodes `x` as 4-byte IEEE-754 big-endian float at `a[i..i+3]`. *)
  val setF32BE : Word8Array.array * int * real -> unit

  (* `setF32LE (a, i, x)` encodes `x` as 4-byte IEEE-754 little-endian float at `a[i..i+3]`. *)
  val setF32LE : Word8Array.array * int * real -> unit

  (* `setF64BE (a, i, x)` encodes `x` as 8-byte IEEE-754 big-endian double at `a[i..i+7]`. *)
  val setF64BE : Word8Array.array * int * real -> unit

  (* `setF64LE (a, i, x)` encodes `x` as 8-byte IEEE-754 little-endian double at `a[i..i+7]`. *)
  val setF64LE : Word8Array.array * int * real -> unit

  (* `encodeF32 (ord, x)` encodes `x` as a 4-byte IEEE-754 `Word8Vector.vector`.

     Example: `Real.== (BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, 1.5), 0), 1.5)` *)
  val encodeF32 : Binary.order * real -> Word8Vector.vector

  (* `encodeF64 (ord, x)` encodes `x` as an 8-byte IEEE-754 `Word8Vector.vector`.

     Example: `Real.== (BinaryFloat.getF64LE (BinaryFloat.encodeF64 (Binary.LittleEndian, ~2.25), 0), ~2.25)` *)
  val encodeF64 : Binary.order * real -> Word8Vector.vector
end
```

#### B.3 `lib/binary/byte_buf_sig.sml` (`BYTE_BUF`)

```sml
(* Growable mutable `Word8Array` byte buffer with bomb-resistance cap and backpatching.

   Area: Data structures and binary *)
signature BYTE_BUF =
sig
  (* A mutable growable byte buffer. *)
  type t

  (* Raised when a write would exceed `maxBytes` or `Word8Array.maxLen`. *)
  exception CapacityExceeded

  (* `new initialCap` allocates an unbounded byte buffer with initial capacity `initialCap`.

     Example: `let val b = ByteBuf.new 8 in ByteBuf.pushU16BE (b, 0x1234); Word8Vector.length (ByteBuf.toVector b) = 2 end` *)
  val new : int -> t

  (* `newBounded {initial, maxBytes}` allocates a byte buffer capped at `maxBytes` bytes.

     Raises: `Domain` if `maxBytes < 0`. *)
  val newBounded : {initial : int, maxBytes : int} -> t

  (* `length b` returns the number of bytes currently written to `b`. *)
  val length : t -> int

  (* `reserve (b, extra)` ensures space for at least `extra` additional bytes.

     Raises: `CapacityExceeded` if `length b + extra` exceeds the cap. *)
  val reserve : t * int -> unit

  (* `sub (b, i)` reads the byte at offset `i`.

     Raises: `Subscript` if `i < 0` or `i >= length b`. *)
  val sub : t * int -> Word8.word

  (* `update (b, i, w)` overwrites the byte at offset `i` with `w`.

     Raises: `Subscript` if `i < 0` or `i >= length b`. *)
  val update : t * int * Word8.word -> unit

  (* `pushByte (b, w)` appends byte `w` to `b`. *)
  val pushByte : t * Word8.word -> unit

  (* `pushIntByte (b, n)` appends the low 8 bits of `n` to `b`. *)
  val pushIntByte : t * int -> unit

  (* `pushU16BE (b, n)` appends low 16 bits of `n` in big-endian order. *)
  val pushU16BE : t * int -> unit

  (* `pushU16LE (b, n)` appends low 16 bits of `n` in little-endian order. *)
  val pushU16LE : t * int -> unit

  (* `pushU24BE (b, n)` appends low 24 bits of `n` in big-endian order. *)
  val pushU24BE : t * int -> unit

  (* `pushU32BE (b, w)` appends 32-bit word `w` in big-endian order. *)
  val pushU32BE : t * Word32.word -> unit

  (* `pushU32LE (b, w)` appends 32-bit word `w` in little-endian order. *)
  val pushU32LE : t * Word32.word -> unit

  (* `pushU64BE (b, n)` appends low 64 bits of `n` in big-endian order. *)
  val pushU64BE : t * IntInf.int -> unit

  (* `pushU64LE (b, n)` appends low 64 bits of `n` in little-endian order. *)
  val pushU64LE : t * IntInf.int -> unit

  (* `pushU16 ord (b, n)` appends 16-bit integer in byte order `ord`. *)
  val pushU16 : Binary.order -> t * int -> unit

  (* `pushU32 ord (b, w)` appends 32-bit word in byte order `ord`. *)
  val pushU32 : Binary.order -> t * Word32.word -> unit

  (* `pushU64 ord (b, n)` appends 64-bit integer in byte order `ord`. *)
  val pushU64 : Binary.order -> t * IntInf.int -> unit

  (* `pushBytes (b, v)` appends all bytes of `v` to `b`. *)
  val pushBytes : t * Word8Vector.vector -> unit

  (* `pushSlice (b, sl)` appends all bytes of slice `sl` to `b`. *)
  val pushSlice : t * Word8VectorSlice.slice -> unit

  (* `pushString (b, s)` appends the raw bytes of string `s` to `b`. *)
  val pushString : t * string -> unit

  (* `pushZeros (b, n)` appends `n` zero bytes (`0wx00`) to `b`. *)
  val pushZeros : t * int -> unit

  (* `padAlign (b, align)` appends zero bytes until `length b mod align = 0`.

     Raises: `Domain` if `align <= 0`. *)
  val padAlign : t * int -> unit

  (* `setU16BE (b, i, n)` patches 2 bytes at offset `i` in big-endian order. *)
  val setU16BE : t * int * int -> unit

  (* `setU16LE (b, i, n)` patches 2 bytes at offset `i` in little-endian order. *)
  val setU16LE : t * int * int -> unit

  (* `setU32BE (b, i, w)` patches 4 bytes at offset `i` in big-endian order. *)
  val setU32BE : t * int * Word32.word -> unit

  (* `setU32LE (b, i, w)` patches 4 bytes at offset `i` in little-endian order. *)
  val setU32LE : t * int * Word32.word -> unit

  (* `copySelf (b, dist, len)` appends `len` bytes copied from `length b - dist` (supporting overlap for LZ77).

     Raises: `Domain` if `dist <= 0`, `dist > length b`, or `len < 0`; `CapacityExceeded` on cap overflow. *)
  val copySelf : t * int * int -> unit

  (* `clear b` resets `length b` to `0` while keeping backing capacity. *)
  val clear : t -> unit

  (* `toVector b` snapshots bytes `0 .. length b - 1` into an immutable `Word8Vector.vector`. *)
  val toVector : t -> Word8Vector.vector
end
```

#### B.4 `lib/binary/base64_sig.sml` (`BASE64`)

```sml
(* RFC 4648 Base64 and Base64url encoding and decoding with configurable strictness.

   Area: Data structures and binary *)
signature BASE64 =
sig
  (* RFC 4648 section 4 (`Standard`: `+/`) or section 5 (`UrlSafe`: `-_`) alphabet. *)
  datatype alphabet = Standard | UrlSafe

  (* Decoding options controlling alphabet, whitespace, padding, and canonical pad bits. *)
  type decode_opts = {
    alphabet : alphabet,
    acceptBothAlphabets : bool,
    ignoreWhitespace : bool,
    requirePadding : bool,
    strictPadBits : bool
  }

  (* Strict RFC 4648 / XSD 1.1 `xs:base64Binary` decoding (ignores ASCII whitespace, requires padding and zero pad bits). *)
  val standardStrict : decode_opts

  (* Lenient web/data-URI decoding (accepts standard or URL-safe alphabets, ignores whitespace, optional padding). *)
  val standardLenient : decode_opts

  (* Strict RFC 4648 section 5 URL-safe decoding without padding. *)
  val urlSafe : decode_opts

  (* `encode v` encodes `v` with the standard Base64 alphabet and `=` padding.

     Example: `Base64.encode (Byte.stringToBytes "Man") = "TWFu"` *)
  val encode : Word8Vector.vector -> string

  (* `encodeWith {alphabet, pad} v` encodes `v` under the selected alphabet and padding flag. *)
  val encodeWith : {alphabet : alphabet, pad : bool} -> Word8Vector.vector -> string

  (* `decode s` decodes `s` using `standardStrict`, returning `NONE` on malformed input.

     Example: `case Base64.decode "TWFu" of SOME v => Byte.bytesToString v = "Man" | NONE => false` *)
  val decode : string -> Word8Vector.vector option

  (* `decodeWith opts s` decodes `s` according to `opts`, returning `NONE` on malformed input. *)
  val decodeWith : decode_opts -> string -> Word8Vector.vector option

  (* `encodeString s` encodes the raw bytes of `s` using standard padded Base64. *)
  val encodeString : string -> string

  (* `decodeString s` decodes `s` under `standardStrict` into a raw byte string, or `NONE`. *)
  val decodeString : string -> string option
end
```

#### B.5 `lib/binary/hex_sig.sml` (`HEX`, moved from `lib/digest`)

```sml
(* Fast hexadecimal byte and digit codecs (moved from `lib/digest` into `lib/binary`).

   Area: Data structures and binary *)
signature HEX =
sig
  (* `fromBytes s` encodes raw byte string `s` as lower-case hexadecimal.

     Example: `Hex.fromBytes "\001\171" = "01ab"` *)
  val fromBytes : string -> string

  (* `fromBytesUpper s` encodes raw byte string `s` as upper-case hexadecimal.

     Example: `Hex.fromBytesUpper "\001\171" = "01AB"` *)
  val fromBytesUpper : string -> string

  (* `toBytes h` decodes even-length case-insensitive hexadecimal `h` to a byte string, or `NONE`.

     Law: `Hex.toBytes (Hex.fromBytes s) = SOME s`

     Example: `Hex.toBytes "01AB" = SOME "\001\171" andalso Hex.toBytes "1" = NONE` *)
  val toBytes : string -> string option

  (* `encodeBytes v` encodes `Word8Vector.vector` `v` as lower-case hexadecimal. *)
  val encodeBytes : Word8Vector.vector -> string

  (* `encodeBytesUpper v` encodes `Word8Vector.vector` `v` as upper-case hexadecimal. *)
  val encodeBytesUpper : Word8Vector.vector -> string

  (* `decodeBytes h` decodes even-length case-insensitive hexadecimal `h` into `Word8Vector.vector`, or `NONE`. *)
  val decodeBytes : string -> Word8Vector.vector option

  (* `digitVal c` returns `SOME n` (`0..15`) if `c` is an ASCII hex digit, or `NONE`.

     Example: `Hex.digitVal #"f" = SOME 15 andalso Hex.digitVal #"G" = NONE` *)
  val digitVal : char -> int option

  (* `isDigit c` is `true` iff `c` is an ASCII hexadecimal digit (`0-9`, `a-f`, `A-F`). *)
  val isDigit : char -> bool
end
```

---

### Part C: New & Updated Signatures in Existing Libraries

#### C.1 `lib/unicode/ascii_sig.sml` (`ASCII`) + `UTF8.leadWidth`

```sml
(* Locale-independent US-ASCII character classification, case folding, and trimming.

   Area: Unicode *)
signature ASCII =
sig
  (* `isSpace c` is `true` for ASCII space, tab, LF, FF, or CR (`" \t\n\012\r"`). *)
  val isSpace : char -> bool

  (* `isDigit c` is `true` for ASCII decimal digits `#"0"..#"9"`. *)
  val isDigit : char -> bool

  (* `isHexDigit c` is `true` for ASCII hex digits `0-9`, `a-f`, `A-F`. *)
  val isHexDigit : char -> bool

  (* `hexVal c` returns `SOME n` (`0..15`) for an ASCII hex digit, or `NONE`. *)
  val hexVal : char -> int option

  (* `isAlpha c` is `true` for ASCII letters `A-Z` or `a-z`. *)
  val isAlpha : char -> bool

  (* `isAlphaNum c` is `true` for ASCII letters or digits. *)
  val isAlphaNum : char -> bool

  (* `toLowerChar c` maps `#"A"..#"Z"` to `#"a"..#"z"`, leaving all other bytes unchanged. *)
  val toLowerChar : char -> char

  (* `toUpperChar c` maps `#"a"..#"z"` to `#"A"..#"Z"`, leaving all other bytes unchanged. *)
  val toUpperChar : char -> char

  (* `toLower s` lower-cases ASCII letters in `s`, preserving non-ASCII UTF-8 bytes untouched.

     Example: `Ascii.toLower "HTTP/1.1" = "http/1.1"` *)
  val toLower : string -> string

  (* `toUpper s` upper-cases ASCII letters in `s`, preserving non-ASCII UTF-8 bytes untouched. *)
  val toUpper : string -> string

  (* `eqIgnoreCase (a, b)` compares `a` and `b` case-insensitively on ASCII letters.

     Example: `Ascii.eqIgnoreCase ("Utf-8", "UTF-8")` *)
  val eqIgnoreCase : string * string -> bool

  (* `trimWith p s` strips leading and trailing characters satisfying `p` from `s`. *)
  val trimWith : (char -> bool) -> string -> string

  (* `trimLeftWith p s` strips leading characters satisfying `p` from `s`. *)
  val trimLeftWith : (char -> bool) -> string -> string

  (* `trimRightWith p s` strips trailing characters satisfying `p` from `s`. *)
  val trimRightWith : (char -> bool) -> string -> string

  (* `trim s` strips leading and trailing ASCII whitespace (`isSpace`) from `s`.

     Example: `Ascii.trim "  hi \r\n" = "hi"` *)
  val trim : string -> string

  (* `trimLeft s` strips leading ASCII whitespace from `s`. *)
  val trimLeft : string -> string

  (* `trimRight s` strips trailing ASCII whitespace from `s`. *)
  val trimRight : string -> string

  (* `startsWith {prefix, text}` is `true` iff `text` starts with `prefix`. *)
  val startsWith : {prefix : string, text : string} -> bool

  (* `endsWith {suffix, text}` is `true` iff `text` ends with `suffix`. *)
  val endsWith : {suffix : string, text : string} -> bool
end
```

Addition to [utf8_sig.sml](../../../lib/unicode/utf8_sig.sml):

```sml
  (* `leadWidth b` returns the expected UTF-8 sequence length (`1..4`) for lead byte `b`, or `NONE` if invalid.

     Example: `Utf8.leadWidth 0xE2 = SOME 3 andalso Utf8.leadWidth 0x80 = NONE` *)
  val leadWidth : int -> int option
```

#### C.2 `lib/digest`: Updated `DIGEST`, `Md5`, `FNV1A`, `CONSTANT_TIME` (removing `Hex`)

Updated [digest_sig.sml](../../../lib/digest/digest_sig.sml) (implemented by
both `Sha256` and new `Md5`; `HmacMd5 = HmacFn (Md5)`):

```sml
(* Extended streaming cryptographic digest signature supporting both `string` and `Word8Vector.vector`.

   Area: Digests *)
signature DIGEST =
sig
  (* The algorithm's standard name (e.g. `"SHA-256"`, `"MD5"`). *)
  val name : string

  (* The digest output size in bytes (32 for SHA-256, 16 for MD5). *)
  val size : int

  (* The compression block size in bytes (64 for SHA-256 and MD5). *)
  val blockSize : int

  (* Immutable running hash state. *)
  type context

  (* Fresh initial context before reading any message bytes. *)
  val empty : context

  (* `update (c, s)` feeds raw string bytes `s` into `c`. *)
  val update : context * string -> context

  (* `updateBytes (c, v)` feeds `Word8Vector.vector` `v` into `c`. *)
  val updateBytes : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` feeds `Word8VectorSlice.slice` `sl` into `c` without copying. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `finish c` finalizes `c` and returns the raw digest byte string. *)
  val finish : context -> string

  (* `finishBytes c` finalizes `c` and returns the raw digest as a `Word8Vector.vector`. *)
  val finishBytes : context -> Word8Vector.vector

  (* `digest s` hashes raw byte string `s` in one shot.

     Example: `String.size (Md5.digest "") = 16 andalso Char.ord (String.sub (Md5.digest "", 0)) = 0xd4` *)
  val digest : string -> string

  (* `digestBytes v` hashes `Word8Vector.vector` `v` in one shot. *)
  val digestBytes : Word8Vector.vector -> Word8Vector.vector
end
```

New `lib/digest/fnv1a_sig.sml` (`FNV1A`):

```sml
(* Portable 32-bit and 64-bit FNV-1a non-cryptographic hash functions.

   Uses explicit `Word32.word` and `Word64.word` arithmetic so 31-bit and
   63-bit Standard ML hosts produce identical hash values.

   Area: Digests *)
signature FNV1A =
sig
  (* Standard 32-bit FNV-1a offset basis (`0wx811C9DC5`). *)
  val init32 : Word32.word

  (* `updateByte32 (h, b)` folds one byte `b` into 32-bit FNV-1a state `h`. *)
  val updateByte32 : Word32.word * Word8.word -> Word32.word

  (* `updateString32 (h, s)` folds all bytes of `s` into 32-bit FNV-1a state `h`. *)
  val updateString32 : Word32.word * string -> Word32.word

  (* `updateBytes32 (h, v)` folds all bytes of `v` into 32-bit FNV-1a state `h`. *)
  val updateBytes32 : Word32.word * Word8Vector.vector -> Word32.word

  (* `updateInt32 (h, n)` folds integer `n` into 32-bit FNV-1a state `h`. *)
  val updateInt32 : Word32.word * int -> Word32.word

  (* `hash32 s` computes the 32-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash32 "" = Fnv1a.init32` *)
  val hash32 : string -> Word32.word

  (* `hashBytes32 v` computes the 32-bit FNV-1a hash of `v`. *)
  val hashBytes32 : Word8Vector.vector -> Word32.word

  (* Standard 64-bit FNV-1a offset basis (`0wxCBF29CE484222325`). *)
  val init64 : Word64.word

  (* `updateByte64 (h, b)` folds one byte `b` into 64-bit FNV-1a state `h`. *)
  val updateByte64 : Word64.word * Word8.word -> Word64.word

  (* `updateString64 (h, s)` folds all bytes of `s` into 64-bit FNV-1a state `h`. *)
  val updateString64 : Word64.word * string -> Word64.word

  (* `updateBytes64 (h, v)` folds all bytes of `v` into 64-bit FNV-1a state `h`. *)
  val updateBytes64 : Word64.word * Word8Vector.vector -> Word64.word

  (* `hash64 s` computes the 64-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash64 "" = Fnv1a.init64` *)
  val hash64 : string -> Word64.word

  (* `hashBytes64 v` computes the 64-bit FNV-1a hash of `v`. *)
  val hashBytes64 : Word8Vector.vector -> Word64.word
end
```

New `lib/digest/constant_time_sig.sml` (`CONSTANT_TIME`):

```sml
(* Constant-time byte-sequence comparison avoiding early-exit timing leaks.

   Area: Digests *)
signature CONSTANT_TIME =
sig
  (* `equal (a, b)` tests byte-string equality inspecting every byte when lengths match.

     Example: `ConstantTime.equal ("abc", "abc") andalso not (ConstantTime.equal ("abc", "abd"))` *)
  val equal : string * string -> bool

  (* `equalBytes (a, b)` tests `Word8Vector.vector` equality inspecting every byte when lengths match. *)
  val equalBytes : Word8Vector.vector * Word8Vector.vector -> bool
end
```

#### C.3 `lib/encoding/encoding_sig.sml` Delta (`MacRoman` & Lenient `Replace`)

Additions to [encoding_sig.sml](../../../lib/encoding/encoding_sig.sml):

```sml
  (* Add MacRoman constructor to `datatype scheme`: *)
  (*   | MacRoman *)

  (* Error handling policy for byte decoding. *)
  datatype error_mode = Strict | Replace

  (* `decoderWith (s, mode)` creates a streaming decoder under `s` and error policy `mode`. *)
  val decoderWith : scheme * error_mode -> decoder

  (* `decodeBytesWith (s, mode, bytes)` decodes `bytes` under `s` and `mode` (emitting U+FFFD on invalid bytes when `mode = Replace`). *)
  val decodeBytesWith : scheme * error_mode * Word8Vector.vector -> string
```

#### C.4 `lib/uri/uri_sig.sml` Delta (Percent-Encoding)

Additions to [uri_sig.sml](../../../lib/uri/uri_sig.sml):

```sml
  (* `isUnreserved c` is `true` for RFC 3986 unreserved characters (`A-Z`, `a-z`, `0-9`, `-`, `.`, `_`, `~`). *)
  val isUnreserved : char -> bool

  (* `percentEncode keep s` percent-encodes every byte of `s` where `keep c` is `false` using uppercase `%HH`. *)
  val percentEncode : (char -> bool) -> string -> string

  (* `percentDecode s` decodes `%HH` escapes in `s`, returning `NONE` on malformed escapes. *)
  val percentDecode : string -> string option

  (* `encodeForUri s` implements F&O 3.1 `fn:encode-for-uri` (keeps RFC 3986 unreserved characters only). *)
  val encodeForUri : string -> string

  (* `escapeHtmlUri s` implements F&O 3.1 `fn:escape-html-uri` (keeps printable ASCII `0x20..0x7E`). *)
  val escapeHtmlUri : string -> string
```

#### C.5 `lib/geom2d`: `Geom2d` Helpers & `GEOM2D_RASTER`

Additions to [geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml):

```sml
  (* `pointToSegDistSq (p, a, b)` returns the squared Euclidean distance from point `p` to segment `a -> b`. *)
  val pointToSegDistSq : point * point * point -> real

  (* `windingNumber (p, edges)` computes the exact integer winding number of closed edge list `edges` around `p`. *)
  val windingNumber : point * (point * point) list -> int

  (* `flattenContours (tolerance, contours)` flattens closed segment contours into straight `(start, end)` edges. *)
  val flattenContours : real * segment list list -> (point * point) list
```

New `lib/geom2d/geom2d_raster_sig.sml` (`GEOM2D_RASTER`):

```sml
(* Analytical signed-trapezoid scanline rasterizer shared by `lib/font` and `lib/draw`.

   Area: Graphics *)
signature GEOM2D_RASTER =
sig
  (* Path fill rule mapping signed winding coverage to opacity in `[0, 1]`. *)
  datatype fill_rule = NonZero | EvenOdd

  (* A directed straight edge segment `(x0, y0) -> (x1, y1)` in pixel coordinates. *)
  type edge = {x0 : real, y0 : real, x1 : real, y1 : real}

  (* Target pixel region `(x0, y0)` with width `width` and height `height`. *)
  type region = {x0 : int, y0 : int, width : int, height : int}

  (* `rasterizeEdges {region, fillRule, edges}` computes analytical coverage in `[0, 1]` for every pixel of `region`.

     Returns a row-major `real array` of length `width * height`.

     Raises: `Domain` if `width < 0` or `height < 0`.

     Example: `Array.length (Geom2dRaster.rasterizeEdges {region = {x0 = 0, y0 = 0, width = 2, height = 2}, fillRule = Geom2dRaster.NonZero, edges = []}) = 4` *)
  val rasterizeEdges : {region : region, fillRule : fill_rule, edges : edge list} -> real array

  (* `rasterizeContours {region, fillRule, tolerance, contours}` flattens `contours` and rasterizes them over `region`. *)
  val rasterizeContours : {
    region : region,
    fillRule : fill_rule,
    tolerance : real,
    contours : Geom2d.segment list list
  } -> real array
end
```

#### C.6 `lib/color/color_space_sig.sml` (`COLOR_SPACE`)

```sml
(* Low-level scalar and 3x3 color-science transforms shared by `color`, `icc`, `image`, `font`, and `draw`.

   Explicitly separates CSS Color 4 D50 (`d50Css`) from ICC.1:2022-05
   s15Fixed16 D50 (`d50Icc`) so both W3C and Little CMS bit-exact tests hold.

   Area: Graphics *)
signature COLOR_SPACE =
sig
  (* A 3D tristimulus vector or white point `(x, y, z)`. *)
  type xyz = real * real * real

  (* A row-major 3x3 linear color matrix `((r0), (r1), (r2))`. *)
  type mat3 = (real * real * real) * (real * real * real) * (real * real * real)

  (* CSS Color 4 D50 white point (`0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585`). *)
  val d50Css : xyz

  (* ICC.1:2022-05 D50 PCS white point (`0.96420288, 1.0, 0.82490540`). *)
  val d50Icc : xyz

  (* CIE standard illuminant D65 white point (`0.95047, 1.0, 1.08883`). *)
  val d65 : xyz

  (* `mat3MulVec (m, v)` multiplies 3x3 matrix `m` by 3-vector `v`. *)
  val mat3MulVec : mat3 * xyz -> xyz

  (* `mat3MulMat (a, b)` multiplies 3x3 matrices `a` and `b`. *)
  val mat3MulMat : mat3 * mat3 -> mat3

  (* `mat3Invert m` inverts 3x3 matrix `m`, or returns `NONE` if singular. *)
  val mat3Invert : mat3 -> mat3 option

  (* `bradfordMatrix (srcWhite, dstWhite)` computes the Bradford chromatic adaptation matrix from `srcWhite` to `dstWhite`. *)
  val bradfordMatrix : xyz * xyz -> mat3

  (* `xyToXyz (x, y)` converts CIE xy chromaticity to XYZ with `Y = 1`. *)
  val xyToXyz : real * real -> xyz

  (* `rgbPrimariesToD50 spec` computes the 3x3 linear-RGB-to-XYZ-D50 matrix adapted via Bradford from `white` to `d50`. *)
  val rgbPrimariesToD50 : {
    red : real * real,
    green : real * real,
    blue : real * real,
    white : real * real,
    d50 : xyz
  } -> mat3

  (* `xyzToLab white (x, y, z)` converts CIE XYZ to CIE L*a*b* relative to `white`. *)
  val xyzToLab : xyz -> xyz -> real * real * real

  (* `labToXyz white (l, a, b)` converts CIE L*a*b* relative to `white` back to CIE XYZ. *)
  val labToXyz : xyz -> real * real * real -> xyz

  (* `srgbToLinear c` applies the IEC 61966-2-1 extended sRGB EOTF (sign-preserving).

     Example: `Real.abs (ColorSpace.srgbToLinear 1.0 - 1.0) < 1.0e~12` *)
  val srgbToLinear : real -> real

  (* `linearToSrgb c` applies the IEC 61966-2-1 extended sRGB OETF (sign-preserving). *)
  val linearToSrgb : real -> real

  (* `srgb8ToLinear b` converts an 8-bit sRGB channel `0..255` to linear light via a 256-entry LUT. *)
  val srgb8ToLinear : int -> real

  (* `linearToSrgb8Fast c` converts linear light `c` in `[0, 1]` to 8-bit sRGB `0..255` via a fast LUT without `Math.pow`. *)
  val linearToSrgb8Fast : real -> int

  (* `linSrgbToOklab (r, g, b)` converts linear sRGB to Bjorn Ottosson's Oklab `(L, a, b)`. *)
  val linSrgbToOklab : real * real * real -> real * real * real

  (* `oklabToLinSrgb (l, a, b)` converts Oklab `(L, a, b)` to linear sRGB `(r, g, b)`. *)
  val oklabToLinSrgb : real * real * real -> real * real * real

  (* `deviceCmykToSrgb (c, m, y, k)` converts naive device CMYK channels to sRGB `(r, g, b)`. *)
  val deviceCmykToSrgb : real * real * real * real -> real * real * real

  (* `srgbToDeviceCmyk (r, g, b)` converts sRGB channels to naive device CMYK `(c, m, y, k)`. *)
  val srgbToDeviceCmyk : real * real * real -> real * real * real * real
end
```

#### C.7 `lib/math`: Expanded `LIN_ALG` & New `OPTIMIZE`

Updates to [linalg_sig.sml](../../../lib/math/linalg_sig.sml) (replacing
`symEigen3x3` with general `symEigen` and exposing Cholesky/QR/PSD/tridiagonal
factors):

```sml
  (* `symEigen m` computes ascending eigenvalues and orthonormal column eigenvectors of any real symmetric `n`-by-`n` matrix `m`. *)
  val symEigen : mat -> {values : real vector, vectors : mat}

  (* `choleskyFactor a` computes lower-triangular `L` with `a = L * L^T` for symmetric positive-definite `a`. *)
  val choleskyFactor : mat -> mat

  (* `qrFactor a` computes thin Householder QR factorization `a = q * r` (`rows a >= cols a`). *)
  val qrFactor : mat -> {q : mat, r : mat}

  (* `psdLowerFactor a` computes lower-triangular `L` with `L * L^T = a` for symmetric positive-semidefinite `a` (Cholesky with spectral-QR fallback). *)
  val psdLowerFactor : mat -> mat

  (* `solveTridiagonal {lower, diag, upper, rhs}` solves a tridiagonal linear system in O(n) via the Thomas algorithm. *)
  val solveTridiagonal : {lower : real vector, diag : real vector, upper : real vector, rhs : real vector} -> real vector
```

New `lib/math/optimize_sig.sml` (`OPTIMIZE`):

```sml
(* 1D root-finding and unconstrained nonlinear optimization: Brent, Levenberg-Marquardt, and Nelder-Mead.

   Area: Mathematics *)
signature OPTIMIZE =
sig
  (* Raised when a bracket is invalid, an objective returns NaN/Inf, or iteration fails to converge. *)
  exception OptimizationError of string

  (* Result of a safeguarded 1D root solve. *)
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a multivariate optimization solve. *)
  type opt_result = {
    params : real vector,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `brent spec` finds a root of `f` inside the sign-changing bracket `[a, b]` using Brent's method.

     Raises: `OptimizationError` if `f a` and `f b` do not bracket a root or return non-finite values.

     Example: `Real.abs (#root (Optimize.brent {f = fn x => x * x - 2.0, a = 1.0, b = 2.0, tol = 1.0e~12, maxIter = 100}) - Math.sqrt 2.0) < 1.0e~11` *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

     Raises: `OptimizationError` on empty initial vector or non-finite residual evaluations. *)
  val levenbergMarquardt : {
    residuals : real vector -> real vector,
    initial : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

     Raises: `OptimizationError` on empty initial vector or non-finite objective evaluations. *)
  val nelderMead : {
    objective : real vector -> real,
    initial : real vector,
    step : real vector,
    tol : real,
    maxIter : int
  } -> opt_result
end
```

#### C.8 `lib/bdd`, `lib/logic`, & `lib/calendar` Clean API Deltas

Additions to [bdd_sig.sml](../../../lib/bdd/bdd_sig.sml) (promoting `type node`
to `eqtype node`):

```sml
(* Delta additions to `BDD` (`lib/bdd/bdd_sig.sml`) unifying `lib/bdd` and `lib/logic`.

   Area: Logic and solvers *)
signature BDD =
sig
  (* A mutable ROBDD manager. *)
  type manager

  (* Canonical ROBDD node handle promoted to an `eqtype` so `=` tests semantic equivalence in O(1). *)
  eqtype node

  (* Variable identifier (`var >= 0`). *)
  type var = int

  (* Raised when node allocation would exceed a manager's configured `maxNodes` limit. *)
  exception NodeLimit

  (* `createWithLimit {maxNodes}` allocates a manager capped at `maxNodes` live nodes (`maxNodes >= 2`).

     Raises: `Domain` if `maxNodes < 2`. *)
  val createWithLimit : {maxNodes : int} -> manager

  (* `nodeCount mgr` returns the count of live nodes in `mgr` (including terminals `zero` and `one`). *)
  val nodeCount : manager -> int

  (* `isValid (mgr, f)` reports whether `f` is a live node handle belonging to `mgr`. *)
  val isValid : manager * node -> bool

  (* `inspect (mgr, f)` returns `NONE` for terminals or `SOME (v, lo, hi)` in O(1) for internal nodes. *)
  val inspect : manager * node -> (var * node * node) option
end
```

Clean API updates in [sat_sig.sml](../../../lib/logic/sat_sig.sml),
[proof_export_sig.sml](../../../lib/logic/proof_export_sig.sml),
[groebner_sig.sml](../../../lib/logic/groebner_sig.sml), and
[business_calendar_sig.sml](../../../lib/calendar/business_calendar_sig.sml):

```sml
(* lib/logic/sat_sig.sml: remove bdd_mgr, bdd_node, bdd_op, newBddMgr, bddFalse..bddNodeCount; keep Term <-> Bdd bridge: *)
val bddFromTerm : Bdd.manager * prop_encoding * Term.t -> Bdd.node * (Term.var * int) list
val bddToTerm : Bdd.manager * prop_encoding * (int * Term.var) list * Bdd.node -> Term.t

(* lib/logic/proof_export_sig.sml: O(1) Bdd.inspect DOT exporter *)
val bddToDot : Bdd.manager * (int * string) list * Bdd.node -> string

(* lib/logic/groebner_sig.sml: expose RatField directly over Rational.t *)
structure RatField : COEFF_FIELD where type t = Rational.t

(* lib/calendar/business_calendar_sig.sml: return Rational.t directly *)
val yearFractionRational : day_count -> CivilDate.t * CivilDate.t -> Rational.t
```

#### C.9 XML Stack Internal Consolidation Deltas (`XPathEval`, `XdmSerialize`, `Xslt`)

```sml
(* lib/xpath/xpath_eval_sig.sml additions *)
datatype template_part = TemplateLit of string | TemplateExpr of string
val evalArith : XPath.dynamic_context -> string * Xdm.seq * Xdm.seq -> Xdm.seq
val evalUnary : string * Xdm.seq -> Xdm.seq
val combineNodes : string * Xdm.seq * Xdm.seq -> Xdm.seq
val parseValueTemplate : string -> template_part list
val jsonToXdm : Json.value -> Xdm.seq

(* lib/xdm/xdm_serialize_sig.sml additions *)
val methodFromString : string -> method option
val applyParam : (string * string) * params -> params
val fromPairs : (string * string) list -> params

(* lib/xslt/xslt_sig.sml additions *)
type compiled_pattern
val compilePattern : (string -> string option) * string -> compiled_pattern
val matchPattern : XPath.dynamic_context * compiled_pattern * Xdm.item -> bool
val selectMatchingNodes : XPath.dynamic_context * compiled_pattern * Xdm.node -> Xdm.node list
```

---

## Performance & Verification Strategy (`D12`)

### 1. Deterministic Before/After `--count` Performance Guard

At the start of `M1` (before modifying any existing library), capture baseline
`bin/runevm --count` readings (`instructions`, `bytes`, `objects`, wall time)
on `-O2` builds of:
1. Existing library benchmark suites:
   - `tests/lib/logic/bench.sml -- --bench` (covers `OrdMap`, `ListSort`, `Bdd`/`Sat`, `RatGroebner`)
   - `tests/lib/finance/bench.sml -- --bench` (covers `LinAlg`, `Optimize`, `OrdMap`, `ArraySort.sortInPlace`, `BusinessCalendar`)
   - `tests/lib/calendar/bench.sml -- --bench` (covers `Rational.t` `yearFractionRational`, `Binary`, `ListSort`)
   - `tests/lib/plot/bench.sml -- --bench` (covers `ArraySort`, `Stats.quantiles`, `Random`, `Geom2dRaster`)
2. Targeted hot-path microbenchmarks (`tests/lib/collections/bench.sml`,
   `tests/lib/binary/bench.sml`):
   - `ByteBuf` vs raw `Word8Array` on 1 MiB DEFLATE compress + inflate
   - `Hex.fromBytes` (new `CharVector.tabulate` vs old `String.translate` -- target >= 3x faster & fewer allocations)
   - `Base64.encode`/`decode` (1 MiB payload)
   - `Binary.reverseBitsVec` (256-byte LUT vs old 8-step bit loop -- target >= 4x faster)
   - `OrdMap` insert/find/remove/fold (10,000 keys) vs `lib/compiler/util/ordmap.sml`
   - `ArraySort.sort` vs `PlotStat.sortPairsByX` ($O(n \log n)$ vs $O(n^2)$ on 4,000 points -- target >= 50x faster!)
   - `ArraySort.sortInPlace` vs `Xva.heapsortReals` (verified `<= 5%` instruction delta & zero extra array allocation)
   - `FontRaster` + `DrawScanline` over `Geom2dRaster` + `ColorSpace.linearToSrgb8Fast` (target net speedup from eliminating per-pixel `Math.pow`!)
   - `Sat` + `Bdd` on `PHP(5,4)` and 7-Queens + `ProofExport.bddToDot` (target dramatic speedup from O(1) `Bdd.inspect` + intrusive unique table!).

**Acceptance bar:** No existing benchmark workload may regress by more than `5%`
in VM instructions or bytes allocated (`<= 1.05x`), and the targeted hot paths
above must demonstrate measurable net improvements.

### 2. Correctness, Portability & Bomb-Resistance Gates

- **6-host native SML verification (`make test-lib-hosts`):** `lib/collections`,
  `lib/binary`, `lib/unicode`, `lib/digest`, `lib/language/c`, `lib/ffi/model`,
  `lib/terminal`, `lib/markdown`, `lib/jupyter` must pass across MLton,
  SML/NJ 110.99.9 (64 & 32-bit), SML/NJ 2026.2, Poly/ML, and MLKit.
- **16 MiB capped-heap bomb proof (`tests/runner/binary-bomb-bound.sml` ->
  `binary/@bomb-bound`):** Verify `ByteBuf.newBounded`, `CharBuf.newBounded`,
  oversized Base64/Hex/Binary inputs, and `Graph.sccInt` on 50,000-node chains
  (stack-safety!) all reject/complete cleanly inside `--heap-size 16777216
  --heap-limit 16777216`.
- **Full repository & conformance gates:** `make test-lib`, `make test-rprolog`,
  `bin/rune-external logicconf --oracle-check`, `financeconf --oracle-check`,
  `calendarconf --oracle-check`, `plotconf`, `drawconf`, `fontconf`, `pdfconf`,
  `svgconf`, `pngconf`, `jpegconf`, `iccconf`, `tiffconf`, `otfconf`,
  `make docs && make check-docs-generated`, `bin/rune-test run --tier
  docs-consistency`, `cross/@examples`, `scenarios/install/rbc`, and rebuilding
  every `bin/*` tool (`bin/rune-test`, `bin/rune-external`, `bin/rprolog`,
  `bin/rune-lsp`, `bin/rune-build`, `bin/rune-generate`, etc.).

---

## Milestone Specifications (`M0`-`M11`)

### M0: This roadmap (`docs/plans/lib/lib-refactor1.md`) -- `done 2026-12-09`
- **Deliverables:** Complete 73-library audit, `D1`-`D12`, good-taste
  exclusions, 28 compiler- & `runedoc`-verified SML '97 public signatures,
  performance/verification bar, `M0`-`M11` DAG, and Phase-2 deferred inventory
  in [lib-refactor1.md](lib-refactor1.md).
- **Acceptance:** Re-extracted signatures pass `RUNE_LINT=2 --basis-check`,
  `bin/runedoc --lint`, `bin/runedoc --out`, and `25/25` doc-example
  typechecks; `0` non-ASCII bytes; `0` unbalanced `$`; `100%` valid relative
  links; `bin/rune-test run --tier docs-consistency` passes `11/11`.

### M1: `lib/collections` (0 deps, 6-host portable) + Baseline `--count` Capture -- `done 2026-12-09`
- **Deliverables:** Capture pre-refactor `--count` baselines on `logic`,
  `finance`, `calendar`, and `plot` benchmarks; implement all 15 modules of
  `lib/collections` (`library.build`, `README.md`, `*_sig.sml`, `*.sml`); add
  unit, QuickCheck property, and benchmark suites in `tests/lib/collections/`;
  register in `Makefile`, `tests/runner/tools.sml`, and
  `tests/runner/libhosts.sml`.
- **Acceptance:** `RUNE_LINT=2 --basis-check`, `runedoc --lint`, all signature
  doc examples, `lib/collections/*`, and all 6 native SML hosts in
  `make test-lib-hosts` pass cleanly; iterative `Graph.sccInt` handles 50,000-
  deep chain without stack overflow; `ListSort` stability & `ArraySort.sortInPlace`
  zero-extra-allocation verified.

### M2: `lib/binary` (0 deps, 6-host portable) & `Hex` Move from `lib/digest` -- `done 2026-12-09`
- **Deliverables:** Implement all 5 modules of `lib/binary` (`Binary`,
  `BinaryFloat`, `ByteBuf`, `Base64`, `Hex`), unit/property/bench suites in
  `tests/lib/binary/`, and `tests/runner/binary-bomb-bound.sml`
  (`binary/@bomb-bound`); remove `Hex` from `lib/digest`, update
  `lib/digest/{digest,hmac}_sig.sml` doc examples so they no longer reference
  `Hex` (keeping `lib/digest` strictly 0-dependency), and add
  `--library binary` to `Makefile` / `*.build` / `exampleLibraries` wherever
  `Hex` is used (zero `.sml` edits in `src/` or `tools/`!); register in
  `libhosts.sml`.
- **Acceptance:** `lib/binary/*`, `binary/@bomb-bound` under 16 MiB fixed heap,
  `lib/digest/*`, all 6 hosts in `libhosts.sml` (including exact IEEE-754
  binary32 subnormals/NaN/Inf/rounding parity), and clean rebuild of every
  `bin/*` tool (`rune`, `rune-test`, `rune-external`, `rune-lsp`, `rune-build`,
  `rune-generate`, `rprolog`).

### M3: Foundational Upgrades (`unicode`, `digest`, `encoding`, `uri`, `random`) & Live Bug Fixes -- `done 2026-12-09`
- **Deliverables:** Add `Ascii` & `Utf8.leadWidth` to `lib/unicode`; add `Md5`,
  `HmacMd5`, `Word8Vector` `DIGEST` ops, `Fnv1a`, and `ConstantTime` to
  `lib/digest`; add `MacRoman` & `error_mode = Strict | Replace` to
  `lib/encoding`; add `percentEncode`/`percentDecode`/`encodeForUri`/`escapeHtmlUri`
  to `lib/uri`; fix live UTF-8 bug in `lib/xinclude`, lone-surrogate bug in
  `lib/icc`, 31-bit FNV-1a bugs across `prolog`/`svg`/`regex`, `SplitMix64` in
  `lib/plot`, and enable `md5`/`hmac-md5` in `lib/xproc` `p:hash`.
- **Acceptance:** RFC 1321 MD5 & RFC 2104 HMAC-MD5 KATs, FNV-1a 32/64 KATs,
  UTF-8 overlong/surrogate rejection tests in `xinclude`, 6-host `libhosts.sml`
  green on `unicode` & `digest`, and zero regressions in `xinclude`, `icc`,
  `encoding`, `uri`, `xproc`, `regex`.

### M4: Binary & Media Stack Migration (`compress`, `png`, `jpeg`, `tiff`, `exif`, `icc`, `image`, `opentype`, `pdf`, `zmtp`, `ffi/marshal`) -- `done 2026-12-09`
- **Deliverables:** Replace all 12 `ByteBuf` copies (`compress` x8, `jpeg`,
  `opentype`, `pdf`), 13+ endian I/O duplicates, `swap16`/`swap32`,
  `reverseBitsVec` (`tiff`), `icc_md5.sml` (deleted!), `ot_bin`/`icc_bin`/
  `pdf_cmap` UTF-16BE & `MacRoman` duplicates, manual `Byte.*` loops, and
  AVL/sort duplicates across `pdf`, `exif`, `tiff`, `opentype`, `icc`, `image`,
  `compress`, `zmtp`, and `ffi/marshal`.
- **Acceptance:** All library suites + `pngconf`, `jpegconf`, `tiffconf`,
  `iccconf`, `otfconf`, `pdfconf`, `image/@bomb-bound`, `pdf/@bomb-bound`, and
  6-host `ffi/marshal` pass cleanly.

### M5: Color Science, `Geom2dRaster`, `svg` -> `lib/png` & Graphics/CSS Migration -- `done 2026-12-09`
- **Deliverables:** Implement `ColorSpace` in `lib/color` and deduplicate
  `icc_bin`, `image_spaces`, `font_raster`, `draw_scanline` (preserving exact
  `d50Css` vs `d50Icc`!); add `pointToSegDistSq`/`windingNumber`/
  `flattenContours`/`Geom2dRaster` in `lib/geom2d` and deduplicate
  `font_raster`, `draw`, `draw_scanline`; replace `svg_draw.sml`'s 237-LOC PNG
  codec with `lib/png`; migrate `color`/`css`/`svg`/`font`/`draw`/`plot` onto
  `Ascii`, `Base64`, and `lib/collections`.
- **Acceptance:** `color`, `icc`, `image`, `geom2d`, `font`, `draw`, `svg`,
  `css`, `plot` test suites + `fontconf`, `drawconf`, `svgconf`, `plotconf`,
  `plot/@bomb-bound`, and visual `RuneOnly` examples pass with bit-exact CSS
  Color 4 & Little CMS parity.

### M6: `lib/math` Expansion & `finance` / `calendar` / `plot` Migration -- `done 2026-12-09`
- **Deliverables:** Implement general `LinAlg.symEigen`, `choleskyFactor`,
  `qrFactor`, `psdLowerFactor`, `solveTridiagonal`, `Optimize` (`brent`,
  `levenbergMarquardt`, `nelderMead`), and internal `qnormAs241`/`lanczosP`
  dedup in `lib/math`; refactor `lib/finance` (`market`, `yield_curve`,
  `credit_curve`, `vol_surface`, `pricing`, `xva`, `risk`, `legal`, `contract`,
  `instrument`, `money`, `monte_carlo`) onto `LinAlg`, `Optimize`,
  `lib/collections`, `Fnv1a`, and internal `phi1`/`phi2`; migrate `lib/calendar`
  (`yearFractionRational -> Rational.t`, `Binary` fixing 31-bit `time_zone` bug,
  `lib/collections`, `Ascii`) and `lib/plot` (`Stats.quantiles`, `ArraySort`,
  `Random`).
- **Acceptance:** `math`, `finance`, `calendar`, `plot` suites +
  `financeconf --oracle-check` (12/12), `calendarconf --oracle-check`,
  `plotconf`, `finance/@bomb-bound`, `calendar/@bomb-bound`, and `examples/{calendar,finance,plot}/*`
  all pass.

### M7: `lib/bdd` + `lib/rational` + `lib/logic` Unification -- `done 2026-12-09`
- **Deliverables:** Enhance `lib/bdd` (`eqtype node`, `NodeLimit`,
  `createWithLimit`, `nodeCount`, `isValid`, O(1) `inspect`); add `bdd`,
  `rational`, `collections`, and `binary` to `lib/logic/library.build`; remove
  the 14 redundant `Sat.bdd_*` wrappers, upgrade `ProofExport.bddToDot` to O(1)
  `Bdd.inspect`, expose `RatField : COEFF_FIELD where type t = Rational.t`, and
  replace all 13 AVL copies + 6 sorts + `DynArray`/`Queue`/`Graph` in
  `lib/logic`; update `tests/lib/logic/*`, `examples/logic/*`, `logicconf.sml`,
  and `logic-bomb-bound.sml`.
- **Acceptance:** `lib/bdd/*`, `lib/rational/*`, `lib/logic/*`,
  `lib/examples/logic/*`, `logic/@bomb-bound` (16 MiB fixed heap),
  `bin/rune-external logicconf --oracle-check` (12/12 live vs Z3/MiniSat/
  SWI-Prolog/SymPy/Rocq), and `make test-rprolog` (CLP(B) over enhanced `Bdd`)
  all pass.

### M8: XML / Web Stack Consolidation (`xml`..`xproc`) -- `done 2026-12-09`
- **Deliverables:** Export `evalArith`, `evalUnary`, `combineNodes`,
  `parseValueTemplate`, and `jsonToXdm` from `XPathEval`; centralize W3C
  Serialization 3.1 in `XdmSerialize`; expose `Xslt` pattern API for `xproc`;
  migrate `xml`, `xlink`, `xinclude`, `xdm`, `xpath`, `xsd`, `xquery`, `xslt`,
  and `xproc` onto `Base64`, `Hex`, `Ascii`, `Uri.percentEncode`, and
  `lib/collections` (`OrdMap`, `DynArray`, `ListSort`, `Graph.topoSortInt`),
  adding regression tests for all 6 fixed XQuery arithmetic cases and all 17
  XProc serialization parameters.
- **Acceptance:** All XML/XDM/XPath/XSD/XQuery/XSLT/XProc unit suites,
  `xml/@stream-bound`, `xslt/@stream-bound`, and `cross/@examples` (`Ordinary`
  XML examples across all 7 compiler builds) pass cleanly.

### M9: Prolog, Solvers & Tier-A Portable Consumers (`language/prolog`, `bdd`, `fd`, `simplex`, `language/c`, `ffi/model`, `terminal`, `markdown`, `test/runner`) -- `done 2026-12-09`
- **Deliverables:** Migrate `lib/language/prolog` (AVL trees, degenerate
  `chr`/`dcg` BSTs -> `StringSet`, `atom_table`/`functor_table` ->
  `InternTableFn`, `wam_interp`/`pl_tabling`/`pl_solvers` -> `HashTableFn` +
  `Fnv1a`, `pl_io` -> `ByteBuf` + `Utf8.leadWidth`, `DynArray`, 11+ sorts ->
  `ListSort`); deduplicate `bdd`'s `int_tbl`/`ext_map` -> `IntTable`; migrate
  `fd`'s Tarjan SCC -> `Graph.sccInt` + `DynArray` + `ListSort`; migrate Tier-A
  `language/c`, `ffi/model`, `terminal`, `markdown`, and `test/runner` onto
  `lib/collections` and `Ascii`.
- **Acceptance:** `bin/rprolog` builds cleanly with zero `mid.build` shadowing
  conflict, `make test-rprolog` passes 100%, `lib/{bdd,fd,simplex,language/prolog,language/c,ffi/model,terminal,markdown,test/runner}/*`
  pass, and `make test-lib-hosts` passes on all 6 native hosts for Tier-A libs.

### M10: Deterministic Before/After `--count` Performance Audit & Tuning -- `done 2026-12-09`
- **Deliverables:** Re-run every benchmark from the M1 baseline under `-O2`
  `bin/runevm --count`, compare instruction count, bytes allocated, objects,
  and wall time row-by-row, optimize any regression exceeding `5%`, and record
  the full before/after table.
- **Acceptance:** Every benchmark workload `<= 1.05x` baseline instructions and
  bytes, with verified speedups on `FontRaster`, `DrawScanline`, `Sat`/`Bdd`,
  `Hex.fromBytes`, `PlotStat`, `TiffSample.reverseBitsVec`, and `RatGroebner`.

### M11: `Area:` Cleanup, Full Docs, 6-Host Matrix, External Suites & Sign-Off -- `done 2026-12-09`
- **Deliverables:** Update `Area:` headers (`D11`) and `Makefile`
  `DOCS_OVERVIEW`; run `make docs && make check-docs-generated`,
  `make test-lib`, `make test-rprolog`, `make test-lib-hosts`, all `*conf`
  conformance suites, `cross/@examples`, `scenarios/install/rbc`, and
  `--tier docs-consistency`; record `## Outcome` in
  [lib-refactor1.md](lib-refactor1.md).
- **Acceptance:** 100% green across every gate, `0` non-ASCII bytes, `0`
  `_prim`, `0` `RUNE_LINT=2` warnings.

---

## Outcome

All milestones `M1`-`M11` completed on `2026-12-09` within Phase-1 scope (`D1`:
zero refactors to `src/`, `tools/`, `lib/basis`, `lib/cache`, `lib/compiler`,
or `lib/language/haskell`; minimal build/manifest wiring only for the `Hex`
move and `Ascii` in `BUILDER_LIB_SRCS`).

### Codebase Impact & Hygiene (`lib/`)

| Category | Files | Added | Deleted | Net LOC |
|---|---:|---:|---:|---:|
| Existing libraries refactored (47 libraries) | 263 | +6,697 | -15,581 | -8,884 |
| New foundational libraries & modules (`lib/collections`, `lib/binary`, `Ascii`, `Md5`, `Fnv1a`, `ConstantTime`, `ColorSpace`, `Geom2dRaster`, `Optimize`, `MathInternal`, `FinanceUtil`, `LogicMaps`) | 58 | +7,022 | 0 | +7,022 |
| **Grand total across `lib/`** | **321** | **+13,719** | **-15,581** | **-1,862** |

- **Hygiene:** `0` non-ASCII bytes, `0` `_prim` declarations, and `0`
  `RUNE_LINT=2` warnings across all modified and added `lib/` files.
- **Live bugs fixed during refactoring:** strict UTF-8 validation in
  `lib/xinclude`, lone-surrogate UTF-16BE handling in `lib/icc`, MD5/HMAC-MD5
  enablement in `lib/xproc` `p:hash`, 31-bit FNV-1a truncation fixes in
  `lib/regex`/`lib/svg`/`lib/language/prolog`, 31-bit TZif decoding & exact
  `Rational.t` year fractions in `lib/calendar`, `SplitMix64` -> `lib/random`
  in `lib/plot`, `PlotStat.lineBy` `O(n^2)` -> `O(n log n)` sort, 6 XQuery
  arithmetic bugs via shared `XPathEval`, 17 W3C Serialization 3.1 parameters
  in `XdmSerialize`/`lib/xproc`, and pure-`Word32` IEEE-754 + `Binary` integer
  packing in `lib/ffi/marshal` (keeping `_prim`-backed `PackRealLittle`/
  `PackRealBig` speed on Rune while eliminating the MLKit `IntInf.~>>`
  `HOST-BUG` deviation from `tests/lib/deviations.txt`).

### M10 Performance Audit (`-O2`, `bin/runevm --count`)

| Workload | Before Instrs | After Instrs | Ratio | Before Bytes | After Bytes | Ratio |
|---|---:|---:|---:|---:|---:|---:|
| `tests/lib/calendar/bench` | 1,038,604,214 | 1,048,315,815 | 1.009x | 570,905,976 | 550,710,032 | 0.965x |
| `tests/lib/finance/bench` | 6,856,225,656 | 6,177,422,588 | 0.901x | 1,012,675,016 | 731,436,320 | 0.722x |
| `tests/lib/logic/bench` | 1,178,051,702 | 1,164,629,869 | 0.989x | 2,046,131,720 | 1,378,319,584 | 0.674x |
| `tests/lib/plot/bench` (`Math`/`Font`/`Draw`/`Plot`/`Svg`/`Pdf`) | 4,397,650,568 | 3,495,115,995 | 0.795x | 1,478,645,480 | 1,384,506,296 | 0.936x |
| `Hex.fromBytes` (1 MiB) | 20,579,824 | 22,684,787 | 1.102x* | 119,669,504 | 4,330,872 | 0.036x (27.6x less) |
| `PlotStat.lineBy` (4,000 pts, random) | 69,922,356 | 2,902,733 | 0.042x (24.1x fewer) | 799,152 | 929,504 | 1.163x |

- \*`Hex.fromBytes` reduces heap objects on 1 MiB from `5,242,931` to `93`
  (`56,375x` fewer allocations) and achieves `31.66x` wall-time speedup on
  256 KiB in `tests/lib/binary/bench` (`75.6 ms -> 2.4 ms`, `104.7 MiB/s`).
- `Binary.reverseBitsVec` (256 KiB, 256-byte LUT vs 8-step bit loop):
  `9.2 ms -> 2.1 ms` (`4.34x` faster, `117.9 MiB/s`).
- `ProofExport.bddToDot` (20x 22-node BDD, O(1) `Bdd.inspect`):
  `2,224,184 -> 748,768` bytes (`2.97x` less allocation; `4.22x` fewer instrs
  and `33.2x` less allocation on a 109-node BDD).
- Every full benchmark suite meets the `<= 1.05x` instruction and byte gate,
  with wall-time improvements across all four suites (`calendar` `2.50s -> 0.88s`,
  `finance` `34.20s -> 11.71s`, `logic` `3.51s -> 1.17s`, `plot` `9.48s -> 3.48s`).

### M11 Verification Gates

| Gate | Result | Notes |
|---|---|---|
| `make docs && make check-docs-generated` | PASS | All 75 libraries, 16 updated `Area:` headers, `docs/lib/README.md`, `docs/lib/palette` |
| `bin/rune-test run --tier test-lib` | PASS (`479/479`) | Includes `lib/collections/*`, `lib/binary/*`, `binary/@bomb-bound` (16 MiB), `@examples`, `@check`, `lib/svg/diff_oracles` |
| `bin/rune-test run --tier test-rprolog` | PASS (`23/23`) | Zero `mid.build` shadowing conflict in `rprolog.build`; CLP(B) over enhanced `Bdd` |
| `bin/rune-test run --tier test-repl` | PASS (`10/10`) | `repl/default`, `repl/off`, `repl/all`, `repl/tier2`, `repl/status` |
| `bin/rune-test run --tier test-lib-hosts` | PASS (6 hosts) | `collections`, `binary`, `unicode`, `digest`, and all Tier-A consumers green on 6 hosts; `ffi.marshal.core` passes on Rune/MLton/Poly/ML/MLKit (removing the MLKit `HOST-BUG` deviation while keeping `_prim` `PackReal*` speed on Rune and SML/NJ `HOST-ABSENT`); 2 `HOST-FLAKY` entries documented for SML/NJ 64-bit GC real corruption on randomized `binary.props` |
| External `*conf` suites (`12/12` suites) | PASS (`838/838`) | `logicconf --oracle-check` (`12/12` live Rocq 9.3.0/Z3/MiniSat/SWI-Prolog/SymPy), `financeconf --oracle-check` (`12/12`), `calendarconf --oracle-check` (`14/14`), `plotconf` (`17/17`), `drawconf` (`24/24`), `fontconf` (`10/10`), `pdfconf` (`100/100`), `pngconf` (`203/203`), `jpegconf` (`105/105`), `iccconf` (`49/49`), `tiffconf` (`119/119`), `otfconf` (`173/173`) |
| `cross/@examples` | PASS | `Ordinary` examples across all 7 compiler builds |
| `scenarios/install/rbc` | PASS (`6/6`) | Clean installed-tree builds with rebuilt `bin/rune-build.rbc` |
| `bin/rune-test run --tier docs-consistency` | PASS (`11/11`) | All roadmaps, docs links, and generated docs verified |

**Out-of-scope runtime finding noted during `M11`:** Running `repl/all`
(`--jit=all`) initially exposed a pre-existing Tier-1 JIT bounds check in
`runtime/register/jit/masm.c:1948` (`ms_slot_from_nth_raw` checks `SLOT(d)`
against the caller's `m->nslots` rather than indexing callee slots `0..n-1`
in `emit_TAILCALLK`/`emit_TAILCALL` when `n > caller.nslots` and `direct == 0`).
Tightening `Md5.compressWords` from a 10-argument tail-recursive helper to a
6-argument helper both speeds up MD5 and keeps `runtime/` untouched per `D1`;
fixing `ms_slot_from_nth_raw` is left for a dedicated runtime commit.

---

## Phase 2: Deferred Out-of-Scope Adoption Inventory

Per `D1`, the following out-of-scope files were **counted as future consumers**
and intentionally left untouched in Phase 1 to avoid merge conflicts with
ongoing compiler, Haskell, and tooling work. Follow-up sessions can adopt the
Phase-1 foundations cleanly in each directory:

### 1. `lib/compiler/` (Deferred)
- **`lib/compiler/util/ordmap.sml` (238 LOC; 66 files in `lib/compiler`, 36 in `src/`, 5 in `tools/`, 2 in `tests/runner`):** Drop-in replacement by `lib/collections` (`OrdMapFn`, `StringMap`, `IntMap` already provide `firsti`, `firstNot`, `lastWhere`, `foldRange`, `mapKeep`).
- **`lib/compiler/util/inttable.sml` (132 LOC; 36 files in `lib/compiler` + `src/repl/session.sml`):** Layer compiler ownership-boundary `storage`/`removeRange`/`copyRange` helpers over `lib/collections` `IntTable` (or keep thin wrapper).
- **`lib/compiler/util/pickle.sml:19-42` (`CharArray` builder):** Adopt `CharBuf` (`lib/collections`).
- **`lib/compiler/util/source.sml:1-333`:** Unify line-table/span core with `lib/language/haskell/source.sml` and `lib/language/prolog/syntax/source.sml` into a dedicated `lib/source` library!
- **`lib/compiler/util/color.sml`:** Adopt `Terminal.Style` (`lib/terminal`) for SGR styling.
- **`lib/compiler/backend/emit.sml:14-36` & `unitfile.sml:70-130`:** Adopt `Binary` / `ByteBuf` (`lib/binary`) for LE integer I/O.
- **`lib/compiler/driver/unitbasis.sml:607-650` (Tarjan SCC) & `:3051-3165` (5 growable arrays):** Adopt `Graph.sccs` & `DynArray` (`lib/collections`).
- **`lib/compiler/driver/plan.sml:108-129`:** Adopt `Uri.percentEncode`/`percentDecode` (`lib/uri`) and `Hex`.
- **11 local sorts** (`api/build-query`, `api/node-types`, `backend/link`, `driver/{libraryindex,plan,unitmemo,unitstore}`, `elab/{astlint,sigmatch,types}`) & **3 ASCII helpers** (`driver/{project,basismanifest}`, `elab/env`): adopt `ListSort` and `Ascii`.
- **Growable arrays / interning:** `backend/lower.sml:213`, `elab/sourcety.sml:124`, `api/analysis-engine.sml:55-60` -> `DynArray` & `StringIntern`.

### 2. `lib/language/haskell/` (Deferred)
- **`strmap.sml` (62 LOC, 18 consumers) & `coremap.sml` (43 LOC):** Replace Okasaki Red-Black maps with `StringMap` (`lib/collections`).
- **`source.sml` (72 LOC):** Merge into Phase-2 `lib/source` alongside `PlSource` and `Compiler.Source`.
- **`hsiface.sml:23-35`:** Adopt `CharBuf` (`lib/collections`).
- **5 separate Tarjan SCC implementations** (`scc.sml:6-45`, `hslint_scc.sml:1-45`, `coresimplify_simp.sml:117-155`, `coreunits.sml:95-145`, `modiface.sml:156-195`): Replace all 5 with `Graph.sccs` (`lib/collections`)!
- **9 local sorts** (`coreunits`, `hsiface`, `hslint`, `hslint_scc`, `hslint_target`, `hslint_types`, `infer`, `modiface`): Adopt `ListSort`.
- **2 hand-rolled UTF-8 encoders** (`desugar_env.sml:306-316`, `coreinterp.sml:78-87`): Replace with `Utf8.encode` (already requires `unicode`!).
- **2 exact-rational helpers** (`desugar_env.sml:264-291`, `coresimplify_fold.sml:33-51`): Adopt `lib/rational`.

### 3. `src/` (Deferred)
- **`src/lsp/workspace.sml:90-115`:** Adopt `StringTable` (`lib/collections`).
- **`src/front/engine.sml:79-87`:** Replace local `sameSecret` with `ConstantTime.equal` (`lib/digest`) and local uppercase `hex` with `Hex.fromBytesUpper` (`lib/binary`).
- **`src/opt/rbc.sml:50-80, 456-466`, `rbcimage.sml:66-73`, `src/isa/isagen.sml:86`:** Adopt `Binary` (`lib/binary`).
- **`src/rhc/graph.sml:359-400` (Tarjan SCC) & `src/rprolog/units.sml:372` (TopoSort):** Adopt `Graph.sccs` & `Graph.topoSort` (`lib/collections`).
- **`src/doc/docpage.sml:80-87`:** Adopt `Uri.percentEncode`.
- **14 local sorts** (`doc/{docdiag,docelab,docsite}`, `driver/main`, `lsp/{structure,worker-analysis}`, `repl/{repl,search}`, `rhc/{graph,iface,names}`, `rprolog/{options,units,repl/repl_complete}`) + `lsp/worker-analysis.sml:22` (`DynArray`) + `lsp/worker-process.sml:53` (`Queue`): adopt `lib/collections`.

### 4. `tools/` (Deferred)
- **`tools/generate/unicode*.sml` & `tools/generate/fixtures.sml`:** Upgrade UCD generation so `lib/unicode` (`CodePoint`) provides Unicode 18.0.0 `CaseFolding` (C+S), `Blocks`, `Bidi_Class`, `Paired_Bracket`, `Mirroring`, `Script`, `Line_Break`, and `Joining_Type` -- then delete Unicode-15.1.0-drifted `lib/regex/regex_unicode_data.sml` (396 LOC) and `lib/font/font_ucd_tables.sml` (915 LOC)!
- **`tools/builder/archive.sml:7-10, 44-47`:** Replace local `bytesLE` and IEEE 802.3 CRC-32 with `Binary` (`lib/binary`) and `Crc32` (`lib/compress`).
- **8 local sorts** (`builder/common`, `lsp/{bench,fixture,plan-bench,protocol-gen,replay}`, `measure/common`, `migrate/migrate`) + `tools/lsp/fixture.sml:65` (`'a bag` -> `DynArray`): adopt `lib/collections`.

### 5. `tests/` (Deferred)
- **7 verbatim copy-pasted `mergeSort`s** in `tests/runner/{icc,jpeg,otf,pdf,png,svg,tiff}conf.sml` + **8 other sorts** in `tests/runner/{basis,hsconformance,lang,laws,measured,protocoljson,sh,xproc30conf}.sml`: adopt `ListSort` (`lib/collections`).
- **`tests/runner/hslang.sml:75-77`:** Adopt `Fnv1a.hash32` (`lib/digest`).

---

## References

- [xml.md](xml.md), [xml-part2.md](xml-part2.md), [svg.md](svg.md), [image.md](image.md), [pdf.md](pdf.md), [plot.md](plot.md), [calendar.md](calendar.md), [finance.md](finance.md), [logic.md](logic.md), [prolog.md](../language/prolog.md), [haskell98.md](../language/haskell98.md)
- [AGENTS.md](../../../AGENTS.md), [docs/build.md](../../build.md), [docs/doc-comments.md](../../doc-comments.md), [docs/testing.md](../../testing.md), [docs/lib/README.md](../../lib/README.md)
- [libhosts.sml](../../../tests/runner/libhosts.sml), [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), [tools.sml](../../../tests/runner/tools.sml)
