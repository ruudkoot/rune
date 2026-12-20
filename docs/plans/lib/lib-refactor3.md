# Roadmap: Full-Repository Refactoring, Compiler & Language Unification, Post-Refactor2 Closure, and Permanent Hygiene Guards (`lib-refactor3`)

Since `lib-refactor2` ([lib-refactor2.md](lib-refactor2.md), completed 2026-12-18
across 104 libraries), Rune's `libraries` branch has grown to **127 real
libraries** (plus 5 generated FFI binding sets and 1 stray accidental
`lib/language/lisp/library/library.build`) totaling **964,931 LOC in `lib/`**,
plus **67,803 LOC in `src/`**, **14,274 LOC in `tools/`**, and **114,530 LOC in
`tests/runner/`** -- **3,016 `.sml` files / 1,161,538 LOC in total**. With
`lib/compiler` (52,244 LOC), all 6 language libraries under `lib/language/*`
(177,702 LOC, including `lib/language/lisp`), all 5 REPLs and language drivers
under `src/` (67,803 LOC), newly merged `lib/csv`/`lib/relation`/`lib/cube`
(65,167 LOC), `lib/finance`/`lib/logic` (54,637 LOC), `tools/`, `tests/runner/`,
and `lib/basis` now all in scope, a 7-shard global audit uncovered:

- **~18,000-25,000 LOC of high-value, safely removable duplication**, including:
  - **~1,330 LOC (~95%) verbatim parser copy-paste** between
    `lib/compiler/frontend/parser.sml` and `lib/compiler/syntax/parser.sml`
    (already causing a live `_prim` type grammar drift bug).
  - **~1,150 LOC verbatim 3-way Mid lowering and `support_abi` duplication**
    across `lib/language/{prolog,scheme,lisp}/lower/`.
  - **~1,800 LOC duplicated driver infrastructure** across
    `src/{rhc,rprolog,rscheme,rlisp}` (`store.sml` copy-paste alone caused **5
    live cache-drift bugs**; plus CLI flags, link-memo, and `rlisp`'s `RLB1`
    hand-assembling `.rbc` binary bytes outside `Emit`/`Link`).
  - **~1,000+ LOC duplicated REPL terminal front and helper glue** across
    `src/repl/`, `src/rprolog/repl/`, `src/rscheme/repl/`, and `src/rlisp/repl/`
    (plus `Makefile`'s brittle 55-file `REPL_SRCS` list).
  - **~5,500-9,000 LOC duplicated boilerplate in `tests/runner/`** (54 `*conf.sml`
    runners compiled in `bin/rune-external.rbc` with `Sh` and 93 libraries already
    in scope yet copy-pasting `trim` 51x, `shQuote` 40x, `isDir` 40x, `rmTree`
    31x, CLI parsing 42x; 48 copy-pasted bomb/stream functions totaling 955 LOC
    in `tests/runner/tools.sml`; 48 bomb/stream bound harnesses; and `sh.sml`
    misordered 6th in `RUNNER_SRCS`).
  - **~3,500+ LOC across newly merged and domain libraries**: `lib/cube` +
    `lib/ooxml` Excel 4-section `FORMAT_STRING` (~400-500 LOC) and 384-LOC
    `OoxmlFormula`/`OdfFormula` wrappers (with a 0-based vs 1-based `colToLetters`
    footgun), `lib/archive` + 5 archive libraries (~1,000 LOC of 5x POSIX
    patch/symlink/extract loops), `lib/compress/deflate` vs `deflate_stream`
    (~500 LOC), `lib/finance` (~500 LOC), `lib/logic` (~450 LOC), `lib/relation`
    + `lib/cube` (`OrdHash`, AVL trees, table/REPL box formatting, 45+ ASCII
    helpers, 150 LOC XML helpers), `lib/language/prolog/modules/module.sml`
    (~420 LOC), `lib/language/lisp/core/cl_interp.sml` (~1,170 LOC self-clones),
    `lib/language/haskell` (5 Tarjan SCCs, 2 RB maps, 11 sorts, 2 varints),
    `lib/encoding` (`WhatwgEncoding` parallel facade), and `lib/mathml` (19-dep
    monolith needing `mathml/draw` + `mathml/eval` splits).
- **7 critical objections to `lib-refactor2`'s Phase 3 notes** where naive
  migrations would break 6-host/stage-0 bootstrap builds, break ZigZag/`.plan`
  wire formats, or regress compiler hot-path performance (`D2`).
- **58 verified bugs (`B1`-`B58`)** across security, DoS pre-allocation bombs,
  31-bit `Word`/`Int` overflows, crash/corruption bugs, cache drift, O(N^2)
  hotspots, and FD leaks -- including `HttpClient` CONNECT CRLF injection,
  `FileIo.readBytesBounded` having **0 callers**, 4 GiB PDF `Predictor`/`Ccitt`
  and `Bcj2`/`OpcCfb`/`ClFasl`/`RelIo` DoS bombs, `rlisp` REPL cons ID
  collisions breaking `EQ`/`EQUAL`, `rhc` 31/32-bit `programSlot` overflow,
  2 UTF-8 security bugs and a symlink infinite loop in `lib/language/lisp`,
  13 untyped default-`Word` literals `>= 0x80000000`, `tools/builder/package-runtime.sml`
  missing 37 of 47 files required by `native.mlb`, and 5 half-zipper cursors
  (3 with live edit bugs).
- **13 confirmed dead `requires`** (6 missed by `lib-refactor2`'s naive token
  grep), **14 dead `libraries` entries** in `rprolog`/`rscheme`/`rlisp`/`runeffi.build`,
  **1 stray `library.build`** causing 30 symbol collisions, **35 non-ASCII `.sml`
  files**, **3 remaining `lib/basis` sealing leaks** (`docs/lib/basis/types.md`),
  and **10 pure-SML libraries ready for 6-host Tier-A promotion**.

Written on 2026-12-19 in the `create_libraries_branch` worktree on top of
`a2f3c4262d` (branch `libraries`). All eleven architectural decisions
(`D1`-`D11`) were reviewed and approved during the 2026-12-19 `/grill-me` design
interview.

---

## Status

| Milestone | Scope | Status |
|---|---|---|
| **M0** | 7-shard 1.16M-LOC audit, `D1`-`D11` approval, 17 verbatim SML '97 signatures verified (`RUNE_LINT=2 --basis-check`, `runedoc --lint`, `runedoc --out`, `--examples`), roadmap passes `--tier docs-consistency` | **Done (2026-12-19)** |
| **M1** | Pre-refactor baselines, P0 packaging/build hygiene (`lisp/library/library.build`, 13 dead `requires`, 14 dead `libraries`, `package-runtime.sml`, FFI codegen), new Tier-A `lib/sexpr`, `LineTable`, `lib/io` extensions | Planned |
| **M2** | Foundation API harmonization (`checksum`, `digest`, `collections` UTF-8 `Glob`, `unicode`, `WhatwgEncoding` -> `Encoding`, `math`, `rational`, `geom2d`, `draw`, `audio`, `terminal`) | Planned |
| **M3** | `lib/basis` 31-bit fix & 0 sealing leaks (`docs/lib/basis/types.md`), `lib/compiler` `ParserCore`, `IntTable` -> `StampTable`, `ordmap.sml` -> `lib/collections` (gated `<= 1.05x` `make perf-check` + 6-host bootstrap) | Planned |
| **M4** | Shared compiler/REPL/core-tool infrastructure (`MidSupport`, `MidBuilder`, `SectionedStoreFn`, `BackendCli`/`StoreCli`, `RLB1` behind `Emit`/`Link`, `src/repl/common`, `rune-repl.build`, `src/{driver,doc,lsp,front,kernel,main}`) | Planned |
| **M5** | Full `lib/language/*` (`c`, `cpp`, `haskell`, `prolog`, `scheme` incl. 23 `*_sig.sml` split, `lisp`) & 4 language drivers/REPLs (`src/{rhc,rprolog,rscheme,rlisp}`) migration + P0 bug fixes | Planned |
| **M6** | P0 DoS pre-allocation & 31-bit fixes (`Predictor`, `Ccitt`, `Bcj2`, `OpcCfb`, 9 `toInt` overflows), `compress` unification (`deflate`/`deflate_stream` + 19-codec API), POSIX-free `ArchiveFs` + 5 archive editors | Planned |
| **M7** | Data formats, markup, XML/RDF parity: `lib/csv` Tier-A + `CsvPos`/`CsvConfig`/`CsvStream`/`FileIo`, 5 genuine O(1) Huet cursors (fixing 3 live bugs), `html`/`sgml`/`css`/`xml`/`relaxng`/`xdm`/`rdf*` cleanup | Planned |
| **M8** | Office, Formula, PDF & MathML split: `lib/formula` overflow/cycle fixes + `FormulaNumFmt`, drop `OoxmlFormula`/`OdfFormula` wrappers, `ooxml`/`odf`/`pdf` parity, split `lib/mathml/draw` & `lib/mathml/eval` + `FontMath` completion | Planned |
| **M9** | Crypto, Net, Protocols & Media hardening: `HttpClient` CONNECT CRLF fix, wire `FileIo.readBytesBounded` everywhere, streaming/cache/queue DoS bounds, `HttpBody`/`QuicCrypto`/`PkiAsn1`/`ImageResample`/`svg/draw`/`pdf/draw`, media/net API parity | Planned |
| **M10** | Domain libraries & solvers: `relation` + `cube` (`OrdHash`, `FormulaNumFmt`, `RelFmt` CJK fix, `RelIo` streaming, shared AVL, 45+ ASCII/XML dedup), `finance` (~500 LOC), `logic` (~450 LOC), `sqlite` (`Uri`/`SourcePos`/`Glob`/`norm`/`List.nth`), `simplex`/`fd`/`bdd`/`ffi/*` | Planned |
| **M11** | `tools/` consolidation (stage-0-safe `tools/builder`, `measure`/`generate`/`airgap`/`lsp`, `scripts/eval-delta.py`) & `tests/runner/` massive deduplication (`sh.sml` reorder, `tools.sml` table, `confharness.sml`, `bombharness.sml`, `streambound.sml`, `lib/test/runner` atomic I/O) | Planned |
| **M12** | 16 canonical areas (`Compiler and languages`, `csv` -> `Data formats`), 10 Tier-A promotions in `libhosts.sml`, `AGENTS.md` `RuneOnly`, `Makefile` `REPL_LIBS`, 0 non-ASCII `.sml`, and 5 permanent automated hygiene guards in `buildchecks.sml` / `check-docs` | Planned |
| **M13** | New 16 MiB capped-heap `@bomb-bound` proofs, `-O2` `--count` + `make perf-check` (`<= 1.05x`), full 6-host `make check-hosts` + `test-lib-hosts` + `bootstrap` + all 4 language suites + `repl/*` + `docs-consistency`, and `## Outcome` | Planned |

---

## Codebase Inventory & Audit Methodology

A 7-shard read-only audit inspected every `.sml`, `.sig`, and `.build` file
across the entire repository (`a2f3c4262d`):

| Tree | Files | SML LOC | Notes |
|---|---:|---:|---|
| `lib/` (127 real libs + 5 FFI sets + 1 stray `lisp/library/library.build`) | 2,422 | 964,931 | Includes `lib/basis` (27.5k), `lib/compiler` (52.2k), `lib/language/*` (177.7k), `lib/csv`+`relation`+`cube` (65.2k), `lib/finance`+`logic` (54.6k), and 100+ refactored libraries |
| `src/` (15 tool/driver/REPL trees) | 179 | 67,803 | `repl`, `rhc`, `rprolog`, `rscheme`, `rlisp`, `doc`, `lsp`, `driver`, `isa`, `opt`, `kernel`, `dap`, `ffi`, `front`, `main` |
| `tools/` (11 tooling trees) | 125 | 14,274 | `generate`, `measure`, `lsp`, `codecs`, `builder`, `airgap`, `migrate`, `compiler`, `mutate`, `ffimodel`, `cfrontend` |
| `tests/runner/` (test harness, 55 `*conf.sml`, 48 bound runners) | 290 | 114,530 | `bin/rune-test.rbc` + `bin/rune-external.rbc` + standalone bound programs |
| **Total Audited** | **3,016** | **1,161,538** | **0** `_prim` outside `lib/basis`; **35** non-ASCII `.sml` files; **13** untyped 31-bit `Word` literals; **13** dead `requires` |

---

## Architectural Decisions (`D1`-`D11`)

### D1 -- Full-Repository Scope (Including `lib/basis`, `lib/compiler`, `lib/language/*`, `src/`, `tools/`, `tests/runner/`)
Every SML tree in the repository is in scope:
- All **127 real libraries** under `lib/` (deleting stray
  `lib/language/lisp/library/library.build` and regenerating the 5 generated FFI
  `sets/*/library.build` files via `lib/ffi/model/generate.sml`).
- `lib/compiler/` (52,244 LOC) and all 6 `lib/language/*` trees (`c`, `cpp`,
  `haskell`, `lisp`, `prolog`, `scheme`, 177,702 LOC).
- All 15 directories under `src/` (67,803 LOC), all 11 directories under `tools/`
  (14,274 LOC), and all 290 files under `tests/runner/` (114,530 LOC).
- `lib/basis/`: fix the 31-bit `Word.word` literal bug in
  `lib/basis/pack_real32.sml:27,36` AND seal the **3 remaining "abstract in the
  specification" leaks** in [docs/lib/basis/types.md](../../lib/basis/types.md)
  (`Int64.int`, `IntInf.int`, `Word64.word`) opaquely at declaration while
  preserving `FixedInt`/`LargeInt`/`LargeWord` sharing and compiler `_overload`
  resolution, driving `docs/lib/basis/types.md` leaks to **0**.
- Breaking API cleanups in `lib/` are preferred over compatibility aliases; all
  callsites across `lib/`, `src/`, `tools/`, `tests/`, and `examples/` are
  updated in lockstep.

### D2 -- Critical Objections to `lib-refactor2` Phase 3 & Compiler `ParserCore` Unification
Critical verification of `lib-refactor2`'s Phase 3 notes against Rune's
6-host flat-list build system (`scripts/plan-files.sh`, `scripts/gen-build-files.sh`,
stage-0 Rune 0.3 `BOOT_SRCS`), wire formats, and compiler performance budgets
**rejects 7 proposed migrations** and adds 1 major newly discovered unification:

| # | `lib-refactor2` Phase 3 Item | Verdict | Verified Technical Reason |
|---|---|---|---|
| 1 | `lib/compiler/util/color.sml` -> `Terminal.Style` | **REJECT** | `scripts/plan-files.sh` emits all units unconditionally into flat host `.mlb`/`.cm`/`BOOT_SRCS` without filtering `host=no` files (`device.sml`, `line_edit.sml`, `session.sml` call Rune-only `Terminal.*`), breaking all 6 hosts + stage 0; `Style.sgr` prepends `0;` breaking `tests/diagnostics`; 300/345 LOC are Rune's 58-role palette/CSS/Monaco. |
| 2 | `lib/compiler/util/source.sml` -> `SourcePos` | **REJECT** | `Source.span` is 3 words (`file, start, stop`, serialized by `tools/codecs`); `SourcePos` uses `IntInf` + eager char-column counting (+4.1% compile regression measured in E10) and lacks `lineStarts`/overlays/`DisplayWidth` carets. |
| 3 | `lib/compiler/util/inttable.sml` -> `collections.IntTable` | **REJECT; RENAME to `StampTable`** | Opaque `HASH_TABLE` forbids bucket traversal needed for O(1) `saveStorage`/`restoreStorage` (`CompilerState.withSession`) and O(min(range, buckets)) `removeRange`/`copyRange`, and allocates immutable chains on hot-path overwrites (1,200+ compiler calls). Rename `IntTable`/`INT_TABLE` -> `StampTable`/`STAMP_TABLE` to eliminate the SML/NJ CM flat-build collision with `lib/collections.IntTable`. |
| 4 | `Pickle`/`Emit`/`UnitFile` -> `Leb128`/`ByteBuf` | **REJECT** | Wire-format breaking (`Pickle`/`Emit`/`UnitFile`/`Rbc` use **ZigZag** varints; `Leb128` uses two's-complement SLEB128!), allocates `IntInf` per int, and loses `Emit.writeFileAs` chunked streaming for 5.9 MB `rune.rbc`. Fix `unitfile.sml:125-131` 31-bit `svar` overflow + bounded `uvar` in place. |
| 5 | `plan.sml` & `docpage.sml` -> `Uri.percentEncode` | **REJECT** | Syntax-breaking (`.plan` uses `%-` for empty and leaves `/ : = ( )` unescaped; `docpage.sml` leaves `/ :` unescaped for `file:///C:/...`) and drags 6,592 LOC (`idna`+`net/addr`+`uri`) into `rune.build` and `runedoc.build` for 6-20 lines. Use `Ascii.hexVal` from already-imported `unicode` instead. |
| 6 | `unitbasis.sml:607-650` -> `Graph.sccs` | **REJECT** | On-demand single-root Tarjan skipping already-fingerprinted `knownTycon` nodes and fingerprinting each SCC inline; `Graph.sccs` needs a separate reachability pass + renumbering and is strictly larger and slower. |
| 7 | `src/isa/isagen.sml` & `src/opt/rbc.sml` -> `Binary`/`ByteReader` | **REJECT** | `isagen.sml:86` is 1 printf-octal line inside 0-dep `runeisa.build`; `rbc.sml:50-80` reads `string` with SML/NJ 32-bit saturating overflow guards (`Above`/`Below`) and exact `runtime/loader.c` error-flag parity. |

- **New high-value compiler unification:** `lib/compiler/frontend/parser.sml`
  (1,377 LOC) and `lib/compiler/syntax/parser.sml` (1,384 LOC) are **~95%
  verbatim copy-paste** (`diff -u` is 170 lines total) and have already drifted
  (`frontend/parser.sml:150-156` supports 1-arg `t _prim "name"` types, missing
  from `syntax/parser.sml`). Extract a single parameterized `ParserCore` in
  `lib/compiler/frontend/`, deleting **~1,300 LOC** and permanently ending
  batch-vs-editor grammar drift.

### D3 -- Replacing `lib/compiler/util/ordmap.sml` with `lib/collections` (Perf-Gated `<= 1.05x`)
- Delete `lib/compiler/util/ordmap.sml` (238 LOC) and adopt `lib/collections`
  (`OrdMapFn`, `StringMap`, `IntMap`, plus `ListSort`, `DynArray`,
  `StringIntern`, `StringSet`, `BinarySearch`) across `lib/compiler/`,
  `rune.build`, `runeopt.build`, `runeisa.build`, `tools/codecs/emit.sml`,
  `REPL_SRCS` (migrated to `rune-repl.build` in `D5`), and every friend/runner
  build list.
- This permanently eliminates `ordmap.sml` silently shadowing `lib/collections`
  in `rscheme.build`/`rlisp.build`, removes the workaround in
  `lib/json/json_util.sml:6-7`, and fixes 12 local sorts, 4 manual doubling
  arrays, and `deps.sml:366-419` O(N^2) `order`/`closure` inside `lib/compiler`.
- **Hard performance gate:** `make perf-check` must stay **`<= 1.05x`** baseline
  on instructions, allocated bytes, and live/allocated objects across
  `compile-hello`, `bootstrap`, `compile-sigs`, and `runedoc`. If the 6th
  `size : int` word in `lib/collections/ord_map.sml:9` causes any benchmark to
  exceed `1.05x`, tune `lib/collections/ord_map.sml` (e.g., optimize `unionWith`
  or tree allocation) rather than keeping two `OrdMap` implementations.

### D4 -- Shared Multi-Language Compiler, Lowering & `lib/sexpr` Infrastructure
- **In `lib/compiler/mid.build` (0 new library edges for `prolog`/`scheme`/`lisp`/`rhc`):**
  - `MidSupport` (`lib/compiler/driver/midsupport.sml`): replaces 3 verbatim
    99%-identical `support_abi.sml` copies (~750 LOC across `prolog`, `scheme`,
    `lisp`), fixing 3 `loadDir` FD leaks (`prolog:182`, `scheme:179`, `lisp:300`).
    `lisp` retains only its 120-LOC `registerClTypes` wrapper.
  - `MidBuilder` (`lib/compiler/driver/midbuilder.sml`): replaces ~400 LOC of
    verbatim Mid builtin types, AST combinators, `registerImport`, `supportSym`,
    and `compileMidUnit` across `wam_to_mid.sml`, `scm_to_mid.sml`, and
    `cl_to_mid.sml` (fixing `scm_to_mid.sml:155,325` hardcoded 63-bit bounds and
    `wam_to_mid.sml:5616` O(N^2) export collision check).
  - `SectionedStoreFn` (`lib/compiler/driver/sectionedstore.sml`) +
    `UnitStore.dropOthers` + `MidPipeline.{codeSettings,codeLintLevel}`:
    replaces ~800 LOC of copy-pasted `store.sml` across `rhc`, `rprolog`,
    `rscheme`, and `rlisp`, eliminating **all 5 live cache-drift bugs** (`B19`-`B23`).
  - Composable `BackendCli` / `StoreCli` (`lib/compiler/driver/cli.sml`) +
    shared link-memo / `filterDeltaEvalUnits` / `memoFits` helpers (~700 LOC
    saved across `src/{driver,rhc,rprolog,rscheme,rlisp}`, keeping each
    language's own dialect options record separate).
  - Move `rlisp`'s `RLB1` pre-linked base `.rbc` binary assembly
    (`src/rlisp/units.sml:2124-2772`) behind an explicit `Emit`/`Link` API in
    `lib/compiler/backend/` so `.rbc` binary layout facts live in one place.
- **New 6-host Tier-A foundation `lib/sexpr`** (`requires collections unicode
  source pretty`, Area: `Data formats`): deterministic S-expression reader,
  writer, pretty-printer, and lossless `pushEscapedString`/`pushInt`/`pushIntInf`/
  `pushReal`/`decodeReal` primitives shared by `ClCoreText`, `ScmCoreText`, and
  (where beneficial) `WamText`/`MidText`.
- **Add `LineTable` (`LINE_TABLE`) to `lib/source`**: O(log lines) line-start
  indexing, UTF-8 column resolution, `SourcePos.span` projection, and
  `escapeFileName`, shared by `HsSource` and `PlSource` (keeping compact
  `{file, line, col}` spans on hot AST/Core nodes).
- **Explicit non-coupling guardrails:**
  1. Keep `lib/language/haskell/coretomid.sml` decoupled via `MidText` (no
     `mid.build` dependency inside `lib/language/haskell`).
  2. Preserve differential-testing oracle independence between interpreters
     (`ClInterp`, `ScmInterp`, `WamInterp`, `CoreInterp`) and their compiled
     support layers (share pure utilities like `Complex`, `Rational`, `Utf8`,
     `ListSort`, `Glob`, `Hash`, never collapse evaluator value representations).
  3. Keep `ScmHashtab` (CPS `call/cc`-safe hash/eq) and `ClHashtab` (ANSI
     rehash-size/threshold) distinct from `HashTableFn`; migrate only internal
     SML tables like `cl_equal.sml:148` `newPairSet`.

### D5 -- Shared 4-REPL Infrastructure (Thin Bottom-Up Seams, No Monolithic `ReplShell`)
- Add `PromptHistory.defaultFileFor (appName : string) : string option` (fixing
  `rlisp`'s `XDG_DATA_HOME` vs `XDG_STATE_HOME` drift and Windows `LOCALAPPDATA`)
  and `Device.clearScreen ()` (eliminating raw `\027[2J\027[H]` escapes) to
  `lib/terminal`.
- Extract thin `ReplFront` + `ReplUtil` (~1,000 LOC saved) into a shared
  `src/repl/common/repl_common.build` used by `rune-repl`, `rprolog`, `rscheme`,
  and `rlisp`: terminal session front, `Color` theme/style cache, optional
  protocol mirror, `masked`/`unmasked` interrupt guards (replacing 8 copies),
  path/choice completion, cached ghost hints, rainbow delimiter & command-line
  highlighting, `splitWords`/`stripQuotes`/`fmtDurationMs`, and `:clear`/`:keys`/
  `:color` handlers.
- Replace `Makefile:1859-1885`'s manual 55-file `REPL_SRCS` list with a proper
  `rune-repl.build` file.
- **Explicitly reject a monolithic `ReplShell` functor:** the 4 REPL loops,
  sessions, multi-line scanners, and debuggers have fundamentally incompatible
  control flow (VM image/JSON-RPC `--engine`/DAP vs Prolog backtracking/`break/0`
  vs Scheme cross-prompt `call/cc` vs CL condition restarts/`*`/`+`/`/`).

### D6 -- Structural Splits, Collapses & Cross-Domain Consolidations
1. **Split `lib/mathml/draw` and `lib/mathml/eval` off 19-dep `lib/mathml`**:
   - Core `lib/mathml` retains XML/AST/Content/Intent/OpDict/Validate/CSS +
     pure LaTeX parser/printer (`MathmlLatex.fromLatex`/`toLatex`, freeing
     `lib/odf` and `lib/ooxml` from all graphics/font/SVG/RealInf deps): drops
     from **19 `requires` to 8** (`binary collections unicode entities pretty
     xml relaxng css`).
   - `lib/mathml/draw`: `MathmlLayout`, `MathmlDraw`, and `FontMath` AST bridge
     (`fromFontMath`/`toFontMath`), completing `FontMath`/`MathmlOpDict`/
     `MathmlDraw` unification (eliminating duplicate Math Alphanumerics and
     `MathmlDraw.toFontMathBox`).
   - `lib/mathml/eval`: `MathmlEval` (`requires mathml collections unicode
     rational math realinf`).
2. **Collapse `WhatwgEncoding` into `Encoding` (`lib/encoding`)**: add
   `EncodeHtmlNumeric` to `Encoding`, migrate `lib/html`'s 81 references, and
   delete `whatwg_encoding{,_sig}.sml` (237 LOC) and `WhatwgEncodingError`.
3. **Unify Excel 4-section `FORMAT_STRING` + drop `OoxmlFormula`/`OdfFormula`
   wrappers**: add `FormulaNumFmt` to `lib/formula` (shared by `ooxml`, `odf`,
   and `cube`, deleting ~400-500 LOC + `ooxml_num_fmt.sml`'s duplicated serial
   date math); alias `Formula` types directly in `ooxml`/`odf` (deleting 384 LOC
   of deep AST conversion wrappers and fixing the 0-based vs 1-based
   `colToLetters` footgun).
4. **Cross-domain consolidations**:
   - `lib/relation` + `lib/cube`: rewrite `OrdHash` over `BinaryFloat.realToBits`,
     `Fnv1a64`, `Random.hash`, and `Word64.fromLargeInt`; delete `cube_val.sml`'s
     duplicate hashing; extract shared `DisplayWidth`-aware table/REPL formatting
     (fixing `RelFmt`/`RelRepl` CJK misalignment); share `RelIvm`/`RelOltp`
     dynamic-comparator AVL; consolidate 45+ ASCII/bracket & 150-LOC XML helpers
     in `lib/cube`.
   - Hoist `isFinitePoint`/`isFiniteSegment`/`isFiniteMatrix`/`isIdentityMatrix`/
     `segmentStart`/`segmentEnd`/`contoursBounds`/`transformContours` into
     `lib/geom2d`; `sortGradientStops` into `lib/draw`; `Special.{expm1,log1p,hypot}`
     and `Complex.{divide,asinh,acosh,atanh}` (C99 Annex G `-0.0` branch cuts)
     into `lib/math`; `Rational.{gcd,lcm,toReal32}` into `lib/rational`;
     `Audio.defaultLayout` into `lib/audio`; `SqliteSql.quoteIdent` into
     `lib/sqlite`; `CryptoHash.{hkdfExtract,hkdfExpand,tls13ExpandLabel}` into
     `lib/crypto` (deduping `tls_key_schedule` and `quic_crypto`).
5. **Unexport `UnicodeCodePointData`** from `lib/unicode/library.build` (routing
   `lib/language/haskell/coreruntime.sml` through `CodePoint`).

### D7 -- Full Foundation & Cross-Sibling API Harmonization
- **`lib/checksum`**: unify all non-seeded algorithms (`Crc*`, `Adler32`,
  `Fnv1a32`, `Fnv1a64`) onto `CHECKSUM` (`compute`/`computeSlice`/`computeString`,
  `Word8Vector.vector`-primary); unify all seeded algorithms (`Xxh32`, `Xxh64`,
  `Murmur2`) onto `SEEDED_HASH` (`(seed, data)` tuples, `hash`/`hashSlice`/
  `hashString`, `Word8Vector.vector`-primary).
- **`lib/digest`**: unify `DIGEST`, `HMAC`, and `BLAKE2` onto
  `Word8Vector.vector`-primary `update`/`updateSlice`/`updateString`/`finish`/
  `finishHex`/`digest`/`digestHex` (and `mac`/`macParts`/`macHex`/`macString` on
  `HMAC`), updating all callsites across `lib/`, `src/`, `tools/`, `tests/`,
  `examples/`.
- **`lib/io` & `lib/archive`**:
  - Add `FileIo.{withPatchFile,patchWriteAt,patchTruncate,readPrefixBytes,mkdirs,removeTree}`
    and `ByteSink.writeString`; wire `FileIo.readBytesBounded` into every
    image/audio/MIDI/SVG/PKI/calendar/format file loader.
  - Make `ARCHIVE_FS` 100% POSIX-free (replace `Posix.FileSys.{S.mode,ST.stat}`
    with `stat_meta` + `statMeta`/`lstatMeta`), add `createSymlinkSafe`/
    `extractFileSafe`/`streamDiskFile`, delete ~1,000 LOC of 5x POSIX
    patch/extract/pack loops across `zip`/`arj`/`lha`/`7z`/`tar`, drop stale
    `ArchivePath`/`ArchiveTime` re-exports from `*_FORMAT` (updating `opc_cfb`
    to call `ArchiveTime`), add `Tar.verifyAll` & `SevenZipStream` streams, and
    align `TarFormat` errors.
- **`lib/csv`**: add `CsvPos` (over `SourcePos`), `CsvConfig`, incremental
  `CsvStream`, and `FileIo` binary/atomic I/O (fixing Windows `\r\r\n`).
- **`lib/compress` (19 codecs)**: standardize on `decompressWith` (record with
  `maxOutput : IntInf.int option`), `inflateInto`, `deflaterStats`/
  `inflaterStats`, and streaming `Lzw`.
- **Media, Net, Math, Office & Markup sibling parity**:
  - `Wav`/`Flac` aligned with `Png`/`Jpeg`/`Tiff` (`writeFile`/`writeFileWith`/
    `writeAtomic`/`writeAtomicWith`/`decodeFileWithLimits`/curried
    `updateMetadata*`, `WavStream.readFrames` -> `'a option`, `readerHeader` on
    `JpegStream`/`TiffStream`, `Jpeg.decodeDocument` default-options overload).
  - `NetConn.write` scatter-gather `Word8VectorSlice.slice list`;
    `NetStream.readAll {maxBytes}`; `XmlDsig` structured error; `Complex.div` ->
    `divide`; `Geom2d`/`Geom3d` naming alignment; `OrdHash.NaNKey` vs
    `Rel.NaNKey of string` collision resolved; `CubeFmt.toCsvStringWith` taking
    `CsvConfig.config`; `Ooxml*`/`Odf*` method parity (`toPretty`, `CryptoError`,
    `acceptAllRevisions`, `addComment`, image ext parity); `XmlStream.toList`/
    `writerToSink`; `SgmlDoc.toDocument`/`fromDocument`; `CssDoc.delete*`;
    `CssSyntax.span` -> `CssPos.span`; `RdfError.pos` -> `SourcePos.pos`;
    `RdfLimits` (`defaultLimits`/`unlimited`/`strictLimits`); `HtmlCursor`/
    `Asn1Cursor` duplicate-alias cleanup; `InternTable`/`LruCache.isEmpty`;
    `Queue.size`; `ForeignModel` unified error + opaque `:>` sealing.

### D8 -- Host Portability Tiers (10 Promotions), 16 Canonical Areas & `REPL_LIBS`
- **Promote 10 pure-SML libraries into 6-host Tier-A (`tests/runner/libhosts.sml`):**
  1. `lib/encoding` (missed in `lib-refactor2`)
  2. `lib/entities` (direct `entities.*` host test)
  3. `lib/csv` (after fixing `valOf Int.maxInt` and `FileIo`)
  4. `lib/rational`
  5. `lib/bdd`
  6. `lib/fd`
  7. `lib/simplex`
  8. `lib/ffi/win32/model`
  9. `lib/ffi/win32/mock`
  10. `lib/sexpr` (new in `D4`)
- **Fix `AGENTS.md` `RuneOnly`:** add missing `test/runner` (`host=no`),
  `ffi/runtime`, `sdl`, `ffi/win32/sdldriver`, `ffi/win32/native` (and remove
  promoted Tier-A libraries `csv`, `rational`, `bdd`, `fd`, `simplex`).
- **Restore 16 canonical areas** in `docs/lib/README.md`, `Makefile`
  `DOCS_OVERVIEW`, `lib/*/README.md`, and `*_sig.sml`: merge `Compiler tools`
  and `Languages` into **`Compiler and languages`**; move `lib/csv` from `Text
  and terminals` to **`Data formats`**; add missing `Area:` headers to
  `lib/language/{c,haskell,lisp,prolog,scheme}/README.md` and
  `lib/compiler/{api/compiler_sig,state_sig}.sml`; fix `cl_eval_bridge*`
  (`runtime` -> `Compiler and languages`) and `haskell/strmap_sig.sml`.
- **Sync `Makefile` `REPL_LIBS`:** add all omitted user libraries and all split
  sub-libraries (`random`, `rational`, `bdd`, `fd`, `simplex`, `net`,
  `net/addr`, `net/sim`, `sexpr`, `json/path`, `markdown/frontmatter`,
  `asn1/{xer,jer}`, `odf/package`, `pdf/{draw,xmp}`, `svg/draw`, `mathml/{draw,eval}`,
  `rdf/{http,sqlite}`, `midi/net`).

### D9 -- `tools/` & `tests/runner/` Consolidation (Unified `bin/rune-external`)
- **`tools/`**: fix `tools/builder/package-runtime.sml:5` (missing 37/47 files
  required by `tools/builder/native.mlb`, breaking MLton relinking!) and enforce
  parity in `buildchecks.sml`; adopt already-linked `ListSort`/`FileIo`/
  `Binary`/`Json` + 2-file zero-dep `Crc32` in `tools/builder` (staying strictly
  stage-0/Poly/ML/MLton bootstrap-safe); deduplicate `tools/measure/common.sml`,
  `tools/generate/{toposort,text,hs2010,fixtures}.sml`, `tools/airgap/kit.sml`,
  `tools/lsp/common.sml` (across 7 drivers), and `Makefile`'s duplicated inline
  eval-delta Python script (`scripts/eval-delta.py`).
- **`tests/runner/`**: move `tests/runner/sh.sml` to position 1 in `RUNNER_SRCS`
  (`Makefile:2839`) and link `--library collections --library checksum --library
  io --library unicode` into `bin/rune-test.rbc`; collapse 48 copy-pasted
  bomb/stream functions in `tests/runner/tools.sml` (955 -> ~75 LOC); extract
  `tests/runner/confharness.sml` across all 54 `*conf.sml` runners (~4,000-7,600
  LOC saved) plus `tests/runner/bombharness.sml` and `tests/runner/streambound.sml`
  across the 48 bound runners; keep `bin/rune-external.rbc` as one unified CLI
  binary.

### D10 -- 5 Genuine O(1) Huet Cursors, Deep Intra-Library Clones & Scheme `*_sig.sml` Split
- Upgrade all 5 half-zipper cursors (`TomlCursor`, `YamlCursor`, `IniCursor`,
  `SgmlCursor`, `Asn1SchemaCursor`) to genuine O(1) Huet CST zippers (no root
  re-walks on edit; fixing `Asn1SchemaCursor.insertComponentBefore`,
  `SgmlCursor.treeLocOf`, `IniCursor` duplicate-key `#occurrence`, and
  `YamlCursor.toStream` full re-parse).
- Complete all high-value intra-library deduplications and O(N^2) fixes:
  `compress/deflate` vs `deflate_stream` (~500 LOC), `finance` (~500 LOC),
  `logic` (~450 LOC), `sqlite` (`Uri`/`SourcePos`/`FileIo`, UTF-8 `Glob`,
  `norm`/`lockRank`/JSON dedup, hot `List.nth` vectorization, clean/dirty LRU),
  `prolog/modules/module.sml` (~420 LOC + 75x O(N^2) `@ [x]` + `pl_db`/`pl_tabling`),
  `scheme/expand/scm_expand.sml` (~220 LOC + `CL.LintError` drift),
  `lisp/core/cl_interp.sml` (~1,170 LOC self-clones), and `haskell` (5 Tarjan
  SCCs, 2 RB maps, 11 sorts, 2 varints).
- Split all **23 inline-signature files in `lib/language/scheme/`** into separate
  `*_sig.sml` and `*.sml` files for 6/6 structural uniformity across `lib/language/*`.

### D11 -- 5 Permanent Automated Hygiene Guards & Full Closure Gate
Bake **5 permanent automated regression guards** into `tests/runner/buildchecks.sml`
and `make check-docs` so these defects can never recur:
1. **Real module-position dead-`requires` check** across all `lib/**/library.build`
   (parsing qualified `Mod.` / `: SIG` / `:> SIG` / `include` / `open` / functor
   applications, never naive substring grep).
2. **`0` non-ASCII bytes check** across all `.sml`/`.sig` files in `lib/`,
   `src/`, `tools/`, and `tests/runner/`.
3. **`0` untyped default-`Word.word` literals `>= 0x80000000`** across the repo.
4. **`tools/builder/package-runtime.sml` == `BUILDER_LIB_SRCS` ==
   `tools/builder/native.mlb` parity check**.
5. **`0` unsealed/legacy/stray `library.build` files + `0` cross-library
   exported symbol collisions + canonical 16-area `Area:` enforcement**.

Full closure gate: `make plans && make gen`, `make check-codecs`, `make bootstrap
&& make check-reproducible`, `make perf-check` (`<= 1.05x`), `-O2 bin/runevm
--count` (`<= 1.05x`), `make docs && make check-docs`, `RUNE_LINT=2 --basis-check`
(`0` warnings), `make test-lib`, `make test-lib-hosts` (6 hosts incl. all 10
promoted Tier-A libs), `make check-hosts` (6 hosts building `rune`/`runeopt`/
`runeisa`/`runeffi`), `make test-rprolog`, `make test-rscheme`, `make test-rlisp`,
`make rhc quick`, `repl/*` (`repl/default` + `repl/off`), `make test-kernel`,
`cross/@examples`, `scenarios/install/rbc`, all 16 MiB capped-heap `@bomb-bound`
& `@stream-bound` proofs (existing + new), self-contained `bin/rune-external`
suites, and `./bin/rune-test run --no-build --tier docs-consistency`.

---

## Verified Bug Catalog (`B1`-`B58`)

### Security, DoS Pre-Allocation Bombs & Crash Bugs (`B1`-`B18`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B1** | P0 Security | `lib/http/http_client.sml:433-439` | HTTP `CONNECT` concatenates `targetAuth` and `Proxy-Authorization` directly into raw wire bytes with no `\r`/`\n` validation (CRLF header injection). | M9 |
| **B2** | P0 Security | `lib/language/lisp/runtime/cl_stream.sml:682-719`, `core/cl_interp.sml:1679-1705` | Two hand-rolled UTF-8 decoders accept invalid continuation bytes, overlong encodings (`0xC0 0xAF`), UTF-16 surrogates, and `> U+10FFFF` (use `Utf8.decode`). | M5 |
| **B3** | P0 DoS | `lib/pdf/pdf_filter.sml:286-312`, `lib/compress/predictor.sml:620-637` | Untrusted `/Columns`/`/Colors`/`/BitsPerComponent` allocates 2x `rawRowBytes` on 0-byte Flate stream (~50-byte PDF -> 4 GiB OOM). | M6 |
| **B4** | P0 DoS | `lib/pdf/pdf_filter.sml:310-332`, `lib/compress/ccitt.sml:87-100,532-533` | `Ccitt.decode` has no upper bound on `/Columns` vs `maxOutput` (allocates 2x `Array.array (columns, 0)` = 3.2 GiB before reading 1 bit). | M6 |
| **B5** | P0 DoS | `lib/compress/bcj.sml:654,691` | `Bcj.decodeBcj2` calls `IntInf.toInt outSize` and pre-allocates `Word8Array.array (target, 0w0)` before checking `target <= mainLen + callLen + jumpLen`. | M6 |
| **B6** | P0 DoS | `lib/opc/opc_cfb.sml:277-302` | `miniFatArr` allocation (`length miniFatSects * entriesPerSector`) has no upper bound; `totalFatEntries` multiplication overflows 31-bit `Int`. | M6 |
| **B7** | P0 DoS | `lib/png/png.sml:348,479`, `jpeg.sml:1753,1879`, `tiff.sml:803,960` + `png_stream:205,222`, `jpeg_stream:231`, `jpeg:1684`, `wav:547`, `flac:438`, `midi_smf:373`, `svg:1647`, `pki_trust_store:52`, `time_zone:1349` | `FileIo.readBytesBounded` has **0 callers**; `*WithLimits` file loaders read full files unboundedly; `PngStream` (`InterlacedReader` + 0-byte `scanPreIdat` chunks), `JpegStream` (`fallbackRest`), and `Jpeg.inspectHeaderFile` have unbounded reads/loops. | M9 |
| **B8** | P0 DoS | `lib/relation/rel_io.sml:1376-1386` | `fromCsvFileInfer` calls unbounded `TextIO.inputAll` instead of streaming `sampleRows` via `CsvStream`/`Csv.foldFile`. | M10 |
| **B9** | P0 DoS | `lib/language/lisp/core/cl_fasl.sml:397,483-486` | `CBitVec` (`Vector.tabulate (rU32Int r, ...)`) and `rList` allocate up to `2^30`/`1M` entries with zero check against remaining input bytes. | M5 |
| **B10** | P0 DoS | `lib/formula/formula.sml:450-620,1546-1549` | `Formula.parse` lacks nesting depth cap and `EName` resolution lacks cycle/recursion-depth limit (stack overflow on `Foo = Foo + 1`). | M8 |
| **B11** | P0 Crash | `src/rlisp/repl/repl_session.sml:104-113` | `listToInterpVal` creates `val nextId = ref 900000` locally, causing cons ID collisions that break `EQ`/`EQUAL` on REPL history vars `+`/`++`. | M5 |
| **B12** | P0 Crash | `lib/language/lisp/core/cl_interp.sml:6401,6440-6446` | `DIRECTORY` `**` checks `isDir` without `not isLink` -> infinite recursion on symlink cycles (diverges from `cl_pathname.sml:1413`). | M5 |
| **B13** | P0 Crash | `lib/language/cpp/cpp.sml:355,357,365` | Unterminated quote in `#line 1 "` / `#include "` raises `Subscript` (`1 - 2 = ~1`); huge `#line` number raises uncaught `Overflow`. | M5 |
| **B14** | P0 Build | `tools/builder/package-runtime.sml:5` | `librarySources` lists only 10 of 47 files required by `tools/builder/native.mlb`, breaking MLton native relinking from packaged bundles. | M1 |
| **B15** | P1 DoS | `lib/simplex/simplex_fn.sml:899,1154`, `lib/logic/sat.sml:177` | `Simplex.bbInf`/`project`/`solve` have no node/inequality/pivot budgets; `Sat.parseDimacs` has no input byte cap on comment lines. | M10 |
| **B16** | P1 DoS | `lib/net/stream.sml`, `lib/http/http_client.sml:105-130`, `src/doc/docannot.sml:57-90` | Unbounded `NetStream.readAll` and `HttpClient.altSvcCache`; exponential backtracking glob in `docannot.sml:80` (use `Glob.matches`). | M4, M9 |
| **B17** | P1 Security | `lib/jupyter/jupyter.sml:124-128`, `lib/relaxng/rng_compact.sml:30-49` | Predictable wall-clock Jupyter session ID (`CryptoRandom.osBytes`); unvalidated hand-rolled UTF-8 decoder in `rng_compact.sml` (use `Utf8.next`). | M7, M9 |
| **B18** | P1 Crash | `lib/csv/csv.sml:399-400,409,1012,1036` | `valOf Int.maxInt` crashes Poly/ML; `TextIO` write of `"\r\n"` double-expands to `\r\r\n` on Windows; `trimWhitespace` cap diverges between `foldString` and `foldFile`; >64-bit ints silently downgrade to `TReal`. | M7 |

### Cache Drift, Compiler, Functional & Correctness Bugs (`B19`-`B36`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B19** | P1 Drift | `src/{rhc/storeconfig:37, rprolog/store:133, rscheme/store:185}` | `Pass.fuel` omitted from `codeSettings` in 3 of 4 language stores (present only in `rlisp/store.sml:171`). | M4 |
| **B20** | P1 Drift | `src/{rhc/store:88, rprolog/store:88}` | `holdsBy` returns `Stands` immediately on matching `prior`, skipping non-`"dep "` usages (fixed in `rscheme`/`rlisp`). | M4 |
| **B21** | P1 Drift | `src/{rhc/storeconfig:9, rprolog/store:110}` | Front-end `lintLevel` coupled to `RegVerify.level ()` (split properly in `rscheme`/`rlisp`). | M4 |
| **B22** | P1 Drift | `src/rhc/storeconfig.sml:55` | `storeFor (SOME "")` does not normalize empty string to `NONE` (unlike `rprolog`/`rscheme`/`rlisp`). | M4 |
| **B23** | P1 Drift | `src/rhc/`, `src/rprolog/`, `src/rscheme/` | Missing `findVerify` store lookup helper (present only in `rlisp/store.sml:282-300`). | M4 |
| **B24** | P1 Drift | `lib/compiler/syntax/parser.sml` vs `frontend/parser.sml:150-156` | Editor/LSP parser missing 1-arg `t _prim "name"` type syntax added to batch parser. | M3 |
| **B25** | P1 Bug | `src/driver/serve.sml:24-130` | Hand-rolled JSON parser skips verifying `"true"`/`"false"`/`"null"`, accepts missing/trailing commas, rejects `\000`, and crashes on `Int.minInt`. | M4 |
| **B26** | P1 Bug | `lib/relation/rel_fmt.sml:72-93`, `rel_repl.sml:32-50` | Hand-rolled `utf8Width` counts code points instead of `DisplayWidth.columns`, breaking CJK/combining-mark table alignment. | M10 |
| **B27** | P1 Bug | `lib/simplex/float_simplex.sml:28-36` | `compare` returns `GREATER` on `NaN`; `floor`/`ceil` raise uncaught `Domain` on `NaN`/`inf`; no finiteness check in `addConstraint`. | M10 |
| **B28** | P1 Bug | `lib/finance/money.sml:156-168`, `market.sml:137-143` | `roundNearest` suffers IEEE-754 double-rounding and `roundMinor` overflows finite amounts; `fmtDateIso` omits 4-digit year zero-padding (`CivilDate.toIsoString`). | M10 |
| **B29** | P1 Bug | `lib/asn1/asn1_schema_cursor.sml:314` | `insertComponentBefore` aliases `insertComponentAfter` and both append at end ignoring cursor focus. | M7 |
| **B30** | P1 Bug | `lib/sgml/sgml_cursor.sml:209-218,296-307` | `treeLocOf` counts only `Element` siblings, mis-targeting CST edits on `Text`/`Comment`/`PI` nodes. | M7 |
| **B31** | P1 Bug | `lib/ini/ini_cursor.sml:316-346` | `insertAfterEntry`/`insertBeforeEntry`/`commentOut` drop `#occurrence`, mutating the 1st duplicate key instead of focus. | M7 |
| **B32** | P1 Bug | `lib/odf/odf_formula.sml:58-62` vs `formula.sml` / `ooxml_formula.sml:54` | `OdfFormula.colToLetters`/`lettersToCol` are 1-based while `Formula` and `OoxmlFormula` are 0-based under identical names. | M8 |
| **B33** | P1 Bug | `src/rlisp/options.sml:178`, `rscheme/rlisp` `repl_print.sml`, `repl_commands.sml` | `--extensions=none` is a silent no-op; `--color=always` ignored under `--basic`; `,h <unknown>` prints nothing. | M5 |
| **B34** | P1 Bug | `lib/language/scheme/expand/scm_expand.sml:4479` | `evalDefSyntaxRhs` fails to catch `CL.LintError` (unlike its copy-pasted twin `evalTopSyntax` at line 5020). | M5 |
| **B35** | P1 Bug | `src/lsp/jobs.sml:45-192`, `src/main/runeffi-mlkit-main.sml:1` | LSP worker timeouts use wall-clock `Time.now ()` instead of monotonic `Timer`; `runeffi-mlkit-main.sml` omits MLKit exit-status normalization. | M4 |
| **B36** | P2 Bug | `lib/language/lisp/library/library.build`, `lib/csv/csv_sig.sml:14` | Stray `library.build` causes 30 symbol collisions; `Csv.TBool` doc claims `1/0` while impl matches only `true/false` + dead `parseDecIntSlice`. | M1, M7 |

### 31-Bit & Portability Bugs (`B37`-`B48`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B37** | P0 31-bit | `lib/language/lisp/runtime/cl_equal.sml:153,154,447,451,511` | 5 untyped `Word.word` literals `> 2^31 - 1` (`0w2654435761`, `0w2246822519`, `0w2166136261`). | M5 |
| **B38** | P0 31-bit | `lib/language/scheme/expand/scm_scopes.sml:346,352` | 2 untyped `Word.word` literals `> 2^31 - 1` (`0wx9e3779b9`, `0w2166136261`). | M5 |
| **B39** | P0 31-bit | `lib/relation/{rel_col:1975, rel_oltp:168, rel:1726, rel_ivm:1087}`, `ord_hash.sml:32-64,179`, `cube_val.sml:183` | 4 untyped `Word.word` literals (`0wx6A09E667F3BCC908`, `0wx9E3779B1`), `PackRealBig.toBytes`, `IntInf.fromInt 4294967296`, `Word64.>> (w, 0w63)`. | M10 |
| **B40** | P0 31-bit | `lib/basis/pack_real32.sml:27,36` | 2 untyped `Word.word` literals `0wx80000000` (use `Word32`). | M3 |
| **B41** | P0 31-bit | `src/rhc/names.sml:124-131` | `programSlot` overflows BOTH 31-bit and 32-bit signed `int` (`268435399 * 31`, `1000000 * n`). | M5 |
| **B42** | P0 31-bit | `lib/compiler/backend/unitfile.sml:125-131` | `svar` computes `~ ((v + 1) div 2)` (overflows 31-bit SML/NJ) and `uvar` lacks byte-count bound. | M3 |
| **B43** | P0 31-bit | `lib/formula/formula.sml:977` | `(r1 - r0 + 1) * (c1 - c0 + 1) > 200000` overflows 31-bit `int` on legal Excel range `A1:XFD1048576`. | M8 |
| **B44** | P0 31-bit | `lib/compress/{lz4:618, ppmd:959}`, `lib/lha/lha_format:281,348`, `lib/zip/zip:714`, `lib/opc/opc_cfb:450` | 6 unguarded `Word32.toInt` calls on untrusted archive/compressed headers. | M6 |
| **B45** | P0 31-bit | `lib/asn1/xer/asn1_xer:166`, `asn1/jer/asn1_jer:108`, `lib/odf/odf_data_style:188`, `lib/xslt/xslt_compile:313` | 4 unguarded `IntInf.toInt` calls on untrusted ASN.1 tags/sizes, ODF durations (>34y), and XSLT integers. | M6, M7, M8 |
| **B46** | P0 31-bit | `lib/language/scheme/{runtime/scm_bytevec:618, lower/scm_to_mid:155,325}` | `readU32` overflows 31-bit `int`; `scm_to_mid` hardcodes 63-bit fixnum bounds and `IntInf.fromInt 1073741824`. | M5 |
| **B47** | P1 31-bit | `src/rhc/names:414`, `src/rprolog/repl/repl_loader:1669-1691`, `src/rscheme/units:940-949`, `src/kernel/kernel:364` | Unguarded `IntInf.toInt` / `Word32.toInt` on large inputs/seeds raising uncaught `Overflow`. | M4, M5 |
| **B48** | P1 Shadow | `rscheme.build`, `rlisp.build`, `lib/compiler/util/ordmap.sml` | Compiler `ordmap.sml` silently shadows `lib/collections.{OrdMapFn,StringMap,IntMap}` in Scheme/Lisp builds. | M3 |

### O(N^2) Hotspots & Resource / FD Leaks (`B49`-`B58`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B49** | P1 Perf | `lib/compiler/driver/deps.sml:366-419`, `util/diagnostic.sml:154-164`, `backend/unitfile.sml:39-49` | O(N^2*E) `deps.order`, O(N^2) `deps.closure`, full-file 2x scan per diagnostic in `diagnostic.point`, O(N^2) unit identity lookup. | M3 |
| **B50** | P1 Perf | `lib/tls/tls_session.sml:66-110,320-340` | O(N) `checkAndRecordReplay` list scan and O(N^2) hand-rolled client cache LRU (replace with `StringTable`/`LruCacheFn`). | M9 |
| **B51** | P1 Perf | `lib/tls/tls_engine:44,291`, `quic/quic_conn:237,537`, `http/{http2:691,http_body:143}`, `net/loop:271,544`, `zmtp/zmtp:98-308`, `src/{lsp/worker-process:59,kernel/kernel:160}` | O(N^2) `@ [x]` queue appends on active protocol/worker queues (replace with `Queue`). | M4, M9 |
| **B52** | P1 Perf | `lib/language/prolog/{runtime/pl_db:302, runtime/pl_tabling:582,778, modules/module:745-749, lower/wam_to_mid:680,5616}`, `lib/language/cpp/cpp.sml:113` | O(N^2) `assertz/1`, SLG tabling, 75x module appends, atom interning, and linear `cpp` macro list. | M5 |
| **B53** | P1 Perf | `src/{rprolog/repl/repl_answer:168, rscheme/repl/repl_print:47, rlisp/repl/repl_print:160}` + `repl_highlight.sml` + 11 O(N^2) REPL sorts | O(N^2) cycle detection in all 3 non-SML REPL printers, linear keyword scan per token, and O(N^2) Tab-completion sorts. | M5 |
| **B54** | P1 Perf | `lib/sgml/sgml_types:53`, `lib/arj/{arj_editor:147, arj:695}`, `lib/xslt/xslt_compile:1688,1752`, `lib/xsd/xsd_loader:2100,2367`, `lib/sqlite/sqlite_btree_balance:1637` | O(N^2) string `coalesceNodes` and `@ [x]` list appends. | M6, M7, M10 |
| **B55** | P1 Perf | `lib/sqlite/` (148 `List.nth` calls, `sqlite_pager.sml:421` linear dirty-page eviction), `lib/sdl/sdl.sml:53` (byte-by-byte FFI `cString`) | Hot-path O(cols^2) indexing, O(cache) eviction walk, up to 1M FFI calls per string in `Sdl.cString`. | M9, M10 |
| **B56** | P1 Perf | `src/doc/docsite.sml:654,1753,2276,2355` (+ 11 more in `src/doc`), `src/rlisp/iface.sml:257-299` | 15 O(N^2) `distinct` list scans in `src/doc` (use `StringSet`); byte-by-byte varint float serialization in `rlisp/iface.sml` (use `P.bytes`). | M4, M5 |
| **B57** | P1 Leak | `lib/zip/zip_editor:214`, `odf/package/odf_package:403`, `random/random:140`, `language/cpp/cpp:459`, 3x `support_abi.sml`, `src/{opt/rbcimage:230, kernel/kernel:230,333,498, doc/docsite:2622, rhc/rprolog/rscheme/rlisp}`, `compiler/util/diagnostic:231` | Unclosed `BinIO`/`TextIO` streams on I/O exceptions (migrate to `FileIo` or bracket with `handle`). | M3-M6 |
| **B58** | P2 Bug | `lib/language/scheme/runtime/scm_hashtab.sml:154,199`, `scm_num.sml:1258`, `lib/test/runner/{cli:591,components:49}` | `RFix` asymmetric hash mask + truncated FNV offset `216613626`; duplicate `realOrCompResult` arms; O(N^2) `@` in `lib/test/runner`. | M5, M11 |

---

## Global Hygiene Audit: Dead `requires`, Dead `libraries`, Sealing & Taxonomy

### 13 Confirmed Dead `requires` Across 11 `library.build` Files
1. `lib/arj/library.build:8` -- dead `unicode`
2. `lib/http/library.build:3` -- dead `encoding`
3. `lib/language/lisp/library.build:5` -- dead `digest` (also dead in `lisp/runtime/{eval_runtime,support_layer}.build` & `Makefile:1059,2167`)
4. `lib/language/prolog/library.build:7` -- dead `digest` (also dead in `Makefile:968,2155`)
5. `lib/language/scheme/library.build:7` -- dead `digest` (also dead in `scheme/runtime/{eval_runtime,support_layer}.build` & `Makefile:1001,2161`)
6. `lib/language/scheme/library.build:7` -- dead `random` (also dead in `scheme/runtime/{eval_runtime,support_layer}.build` & `Makefile:1001,2162`)
7. `lib/rdf/http/library.build:4` -- dead `collections`
8. `lib/relaxng/library.build:5` -- dead `binary`
9. `lib/riff/library.build:4` -- dead `unicode`
10. `lib/xdm/library.build:5` -- dead `entities`
11. `lib/xdm/library.build:5` -- dead `json`
12. `lib/xmldsig/library.build:5` -- dead `uri`
13. `lib/xslt/library.build:5` -- dead `json`
(Plus empty `requires end` in `lib/geom2d/library.build:4`.)

### 14 Confirmed Dead `libraries` Entries Across 4 Top-Level `.build` Files
- `rprolog.build:13`: `rational`, `bdd`, `simplex`, `fd` (4 dead)
- `rscheme.build:11`: `math`, `random`, `binary`, `digest` (4 dead)
- `rlisp.build:11`: `math`, `bdd`, `random`, `digest` (4 dead)
- `runeffi.build:3`: `collections`, `unicode` (2 dead)

### Build-File Sealing, Legacy Headers & Non-ASCII Cleanup
- **Delete stray** `lib/language/lisp/library/library.build` (fixes 30 symbol collisions, missing `exports`, missing `README.md`) and unused `lib/language/scheme/library/scm_library.build`.
- **Migrate FFI generator** `lib/ffi/model/generate.sml:268` from legacy `libraries ... end` (unsealed) to `requires ... end` + `exports (...)`, and regenerate the 5 committed `lib/ffi/{sdl,win32}/generated/*/sets/*/library.build` files.
- **Clean 35 non-ASCII `.sml` files** (`lib/language/haskell`: 11, `lib/language/lisp`: 17, `lib/language/scheme`: 3, `src/`: 3, `tests/runner/html5libconf.sml`: 1) to pure ASCII.

---

## Verified Public Signatures (`M0` Contracts)

All 17 SML '97 public signatures below were materialized with stubs in scratch
and verified against `RUNE_LINT=2 bin/rune --basis-check` (`0` warnings),
`bin/runedoc --lint` (`0` diagnostics), `bin/runedoc --out --examples`, and
`RUNE_LINT=2 bin/rune --typecheck-only` on all 11 extracted example programs.

### 1. New 6-Host Tier-A Foundation: `lib/sexpr` (`D4`)

```sml
(* Portable deterministic S-expression reader, writer, and IR text codec
   primitives shared by `ClCoreText`, `ScmCoreText`, `WamText`, and `MidText`.

   Area: Data formats *)
signature SEXPR =
sig
  (* A parsed S-expression tree node. *)
  datatype t =
      Atom of string
    | Str of string
    | List of t list

  (* A parsed S-expression paired with its source span. *)
  datatype spanned =
      SAtom of SourcePos.span * string
    | SStr of SourcePos.span * string
    | SList of SourcePos.span * spanned list

  (* Reader syntax dialect and resource-limit configuration. *)
  type config = {
    lineComment : char option,
    blockComment : (string * string) option,
    allowBrackets : bool,
    maxDepth : int,
    maxNodes : int,
    maxStringBytes : int
  }

  (* Raised on malformed S-expression syntax or limit violations. *)
  exception ParseError of SourcePos.span * string

  (* Default configuration: `;` line comments, no block comments, `(...)` only, bounded depth and node limits. *)
  val defaultConfig : config

  (* `parseWith cfg s` parses a single S-expression from `s` under `cfg`.

     Raises: `ParseError` on syntax errors, trailing tokens, or exceeded limits. *)
  val parseWith : config -> string -> t

  (* `parse s` parses a single S-expression from `s` using `defaultConfig`.

     Example: `Sexpr.parse "(a \"hi\")" = Sexpr.List [Sexpr.Atom "a", Sexpr.Str "hi"]` *)
  val parse : string -> t

  (* `parseAllWith cfg s` parses zero or more top-level S-expressions from `s`.

     Raises: `ParseError` on malformed input or exceeded limits. *)
  val parseAllWith : config -> string -> t list

  (* `parseAll s` parses zero or more top-level S-expressions using `defaultConfig`. *)
  val parseAll : string -> t list

  (* `parseSpannedWith cfg source s` parses one spanned S-expression from `s` tagged with `source`. *)
  val parseSpannedWith : config -> string option -> string -> spanned

  (* `stripSpans x` drops all spans from `x`. *)
  val stripSpans : spanned -> t

  (* `toString x` formats `x` as a compact deterministic single-line S-expression.

     Example: `Sexpr.toString (Sexpr.List [Sexpr.Atom "add", Sexpr.Atom "1"]) = "(add 1)"` *)
  val toString : t -> string

  (* `toPretty x` renders `x` as a `unit Pretty.doc` for line-wrapped display. *)
  val toPretty : t -> unit Pretty.doc

  (* `pushEscapedString (buf, s)` appends `s` as a double-quoted string with `\xHH;` control escapes to `buf`. *)
  val pushEscapedString : CharBuf.t * string -> unit

  (* `pushInt (buf, n)` appends signed integer `n` using ASCII `-` for negatives (safe on `Int.minInt`). *)
  val pushInt : CharBuf.t * int -> unit

  (* `pushIntInf (buf, z)` appends signed arbitrary-precision integer `z` using ASCII `-`. *)
  val pushIntInf : CharBuf.t * IntInf.int -> unit

  (* `pushReal (buf, r)` appends exact lossless IEEE-754 notation (`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, or exact decimal). *)
  val pushReal : CharBuf.t * real -> unit

  (* `decodeReal s` parses a lossless float token emitted by `pushReal` back into a `real`. *)
  val decodeReal : string -> real option
end
```

### 2. `lib/source` Extension: `LINE_TABLE` (`D4`)

```sml
(* Precomputed line-start offset index over a source string for O(log lines)
   byte-offset to `(line, column)` and `SourcePos.span` resolution.

   Area: Data structures, binary, and I/O *)
signature LINE_TABLE =
sig
  (* Immutable line-start offset index over a source text. *)
  type t

  (* `build src` indexes every line start in `src` in a single linear pass. *)
  val build : string -> t

  (* `lineCount tbl` returns the number of lines in `tbl` (at least `1`).

     Example: `LineTable.lineCount (LineTable.build "a\nb\nc") = 3` *)
  val lineCount : t -> int

  (* `lineCol (tbl, byteOffset)` returns 1-based `(line, byteColumn)` for `byteOffset`. *)
  val lineCol : t * int -> int * int

  (* `utf8Col (tbl, byteOffset)` returns 1-based `(line, scalarColumn)` counting UTF-8 scalar values on the line. *)
  val utf8Col : t * int -> int * int

  (* `posAt (tbl, byteOffset)` constructs a `SourcePos.pos` at `byteOffset` with 1-based line and UTF-8 column. *)
  val posAt : t * int -> SourcePos.pos

  (* `spanOf (tbl, source, startByte, endByte)` constructs a `SourcePos.span` from byte range `[startByte, endByte)`. *)
  val spanOf : t * string option * int * int -> SourcePos.span

  (* `escapeFileName name` escapes control characters in `name` for safe single-line diagnostic rendering. *)
  val escapeFileName : string -> string
end
```

### 3. Harmonized `lib/checksum`: `CHECKSUM` & `SEEDED_HASH` (`D7`)
(`CHECKSUM_V3` replaces `CHECKSUM` across `Crc*`, `Adler32`, `Fnv1a32`,
`Fnv1a64`; `SEEDED_HASH` replaces `XXHASH` and `MURMUR2` across `Xxh32`,
`Xxh64`, `Murmur2`.)

```sml
(* Harmonized incremental and one-shot byte checksum interface (`CHECKSUM_V3`),
   implemented by all CRC variants, `Adler32`, `Fnv1a32`, and `Fnv1a64`.

   Area: Data structures, binary, and I/O *)
signature CHECKSUM_V3 =
sig
  (* Checksum state and output word type (`Word8.word`, `Word32.word`, or `Word64.word`). *)
  eqtype value

  (* Initial running checksum state before any bytes are incorporated. *)
  val init : value

  (* `updateByte (st, b)` advances running checksum state `st` by byte `b`. *)
  val updateByte : value * Word8.word -> value

  (* `updateSlice (st, sl)` advances running checksum state `st` over immutable slice `sl`. *)
  val updateSlice : value * Word8VectorSlice.slice -> value

  (* `update (st, v)` advances running checksum state `st` over byte vector `v`. *)
  val update : value * Word8Vector.vector -> value

  (* `updateArraySlice (st, sl)` advances running checksum state `st` over mutable slice `sl`. *)
  val updateArraySlice : value * Word8ArraySlice.slice -> value

  (* `finish st` finalizes running checksum state `st`. *)
  val finish : value -> value

  (* `compute v` computes the checksum of byte vector `v`.

     Example: `Fnv1a32.compute (Byte.stringToBytes "") = Fnv1a32.init` *)
  val compute : Word8Vector.vector -> value

  (* `computeSlice sl` computes the checksum of slice `sl` without copying. *)
  val computeSlice : Word8VectorSlice.slice -> value

  (* `computeString s` computes the checksum of the raw bytes of string `s`. *)
  val computeString : string -> value
end

(* Harmonized seeded non-cryptographic hash interface (`Xxh32`, `Xxh64`, `Murmur2`),
   uniformly `Word8Vector.vector`-primary with `(seed, data)` tuple arguments.

   Area: Data structures, binary, and I/O *)
signature SEEDED_HASH =
sig
  (* Streaming accumulator state (for streaming algorithms) or trivial unit state. *)
  type state

  (* Output hash word (`Word32.word` or `Word64.word`). *)
  eqtype value

  (* `init seed` initializes a streaming hash state with `seed`. *)
  val init : value -> state

  (* `updateByte (st, b)` absorbs byte `b` into `st`. *)
  val updateByte : state * Word8.word -> state

  (* `updateSlice (st, sl)` absorbs slice `sl` into `st`. *)
  val updateSlice : state * Word8VectorSlice.slice -> state

  (* `update (st, v)` absorbs vector `v` into `st`. *)
  val update : state * Word8Vector.vector -> state

  (* `updateArraySlice (st, sl)` absorbs mutable slice `sl` into `st`. *)
  val updateArraySlice : state * Word8ArraySlice.slice -> state

  (* `finish st` returns the finalized hash word without mutating earlier snapshots. *)
  val finish : state -> value

  (* `hash (seed, v)` computes the one-shot seeded hash of byte vector `v`.

     Example: `Murmur2V3.hash (0w0, Byte.stringToBytes "") = 0w0` *)
  val hash : value * Word8Vector.vector -> value

  (* `hashSlice (seed, sl)` computes the one-shot seeded hash of slice `sl`. *)
  val hashSlice : value * Word8VectorSlice.slice -> value

  (* `hashString (seed, s)` computes the one-shot seeded hash of raw bytes of `s`. *)
  val hashString : value * string -> value
end
```

### 4. Harmonized `lib/digest`: `DIGEST`, `HMAC` & `BLAKE2` (`D7`)
(Renamed back to `DIGEST`, `HMAC`, `BLAKE2` in `lib/digest/` when implemented.)

```sml
(* Harmonized `Word8Vector.vector`-primary streaming cryptographic digest
   interface (`DIGEST_V3`), aligning `Sha256`, `Sha512`, `Sha3`, `Sha1`, and
   `Md5` with `HMAC` and `BLAKE2`.

   Area: Cryptography and digests *)
signature DIGEST_V3 =
sig
  (* Standard algorithm name (e.g. `"SHA-256"`). *)
  val name : string

  (* Digest output length in bytes. *)
  val size : int

  (* Compression block size in bytes. *)
  val blockSize : int

  (* Immutable running hash context. *)
  type context

  (* Fresh initial context before absorbing any bytes. *)
  val empty : context

  (* `update (c, v)` feeds byte vector `v` into `c`. *)
  val update : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` feeds immutable byte slice `sl` into `c` without copying. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `updateString (c, s)` feeds raw string bytes `s` into `c`. *)
  val updateString : context * string -> context

  (* `finish c` finalizes `c` and returns the raw `size`-byte digest vector. *)
  val finish : context -> Word8Vector.vector

  (* `finishHex c` finalizes `c` and returns the lowercase hexadecimal digest string. *)
  val finishHex : context -> string

  (* `digest v` hashes byte vector `v` in one shot.

     Example: `Word8Vector.length (Sha256V3.digest (Byte.stringToBytes "")) = Sha256V3.size` *)
  val digest : Word8Vector.vector -> Word8Vector.vector

  (* `digestSlice sl` hashes slice `sl` in one shot without copying. *)
  val digestSlice : Word8VectorSlice.slice -> Word8Vector.vector

  (* `digestString s` hashes raw string bytes `s` and returns raw digest bytes. *)
  val digestString : string -> Word8Vector.vector

  (* `digestHex v` hashes byte vector `v` and returns the lowercase hexadecimal digest string. *)
  val digestHex : Word8Vector.vector -> string
end

(* Harmonized `Word8Vector.vector`-primary streaming HMAC interface.

   Area: Cryptography and digests *)
signature HMAC_V3 =
sig
  (* Immutable running HMAC context. *)
  type context

  (* Output MAC length in bytes. *)
  val size : int

  (* `init key` initializes a streaming HMAC context keyed by `key`. *)
  val init : Word8Vector.vector -> context

  (* `update (c, v)` absorbs byte vector `v` into `c`. *)
  val update : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` absorbs slice `sl` into `c`. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `updateString (c, s)` absorbs raw string bytes `s` into `c`. *)
  val updateString : context * string -> context

  (* `finish c` returns the finalized `size`-byte MAC vector. *)
  val finish : context -> Word8Vector.vector

  (* `finishHex c` returns the finalized MAC as lowercase hex. *)
  val finishHex : context -> string

  (* `mac {key, message}` computes the raw `size`-byte MAC of `message` under `key`. *)
  val mac : {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector

  (* `macParts {key, parts}` computes the MAC over the concatenation of `parts` without copying. *)
  val macParts : {key : Word8Vector.vector, parts : Word8Vector.vector list} -> Word8Vector.vector

  (* `macHex {key, message}` computes the MAC and encodes it as lowercase hex. *)
  val macHex : {key : Word8Vector.vector, message : Word8Vector.vector} -> string

  (* `macString {key, message}` computes the raw MAC over string inputs and returns raw bytes. *)
  val macString : {key : string, message : string} -> Word8Vector.vector
end

(* Harmonized RFC 7693 BLAKE2 interface aligned with `DIGEST_V3`.

   Area: Cryptography and digests *)
signature BLAKE2_V3 =
sig
  (* Standard algorithm name (`"BLAKE2b"` or `"BLAKE2s"`). *)
  val name : string

  (* Maximum digest size in bytes (`64` for BLAKE2b, `32` for BLAKE2s). *)
  val maxOutLen : int

  (* Maximum key length in bytes (`64` for BLAKE2b, `32` for BLAKE2s). *)
  val maxKeyLen : int

  (* Compression block size in bytes (`128` for BLAKE2b, `64` for BLAKE2s). *)
  val blockSize : int

  (* Immutable running BLAKE2 context. *)
  type context

  (* `init {outLen, key}` initializes a BLAKE2 context producing `outLen` bytes with optional `key`.

     Raises: `Size` if `outLen` or `key` length is out of range. *)
  val init : {outLen : int, key : Word8Vector.vector} -> context

  (* `update (c, v)` absorbs byte vector `v` into `c`. *)
  val update : context * Word8Vector.vector -> context

  (* `updateSlice (c, sl)` absorbs slice `sl` into `c`. *)
  val updateSlice : context * Word8VectorSlice.slice -> context

  (* `updateString (c, s)` absorbs raw string bytes `s` into `c`. *)
  val updateString : context * string -> context

  (* `finish c` finalizes `c` and returns the `outLen`-byte digest vector. *)
  val finish : context -> Word8Vector.vector

  (* `finishHex c` finalizes `c` and returns the digest as lowercase hex. *)
  val finishHex : context -> string

  (* `digest {outLen, key, data}` computes the BLAKE2 digest or keyed MAC in one shot.

     Example: `Word8Vector.length (Blake2bV3.digest {outLen = 32, key = Word8Vector.fromList [], data = Word8Vector.fromList []}) = 32` *)
  val digest : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector

  (* `digestHex {outLen, key, data}` computes the BLAKE2 digest as lowercase hex. *)
  val digestHex : {outLen : int, key : Word8Vector.vector, data : Word8Vector.vector} -> string
end
```

### 5. Extended `lib/io` (`FILE_IO`) & POSIX-Free `lib/archive` (`ARCHIVE_FS`) (`D7`)
(`ByteSink` additionally gains `val writeString : sink * string -> unit`.)

```sml
(* Extended portable file I/O adding bounded prefix reads, directory helpers,
   and seekable in-place R/W patching for archive editors (`lib/io`).

   Area: Data structures, binary, and I/O *)
signature FILE_IO_V3 =
sig
  (* Raised when a bounded read exceeds its configured byte limit. *)
  exception FileTooLarge of {path : string, limit : IntInf.int}

  (* Open random-access read-write file handle for in-place patching and truncation. *)
  type patch_file

  (* `readBytes path` reads the entire contents of `path` as raw bytes. *)
  val readBytes : string -> Word8Vector.vector

  (* `readBytesBounded (maxBytes, path)` reads `path` strictly capped at `maxBytes` bytes. *)
  val readBytesBounded : IntInf.int * string -> Word8Vector.vector

  (* `readPrefixBytes (maxBytes, path)` reads at most the first `maxBytes` bytes of `path` without raising on larger files. *)
  val readPrefixBytes : int * string -> Word8Vector.vector

  (* `readText path` reads the entire contents of `path` as a raw `string`. *)
  val readText : string -> string

  (* `readTextBounded (maxBytes, path)` reads `path` as a `string` capped at `maxBytes` bytes. *)
  val readTextBounded : IntInf.int * string -> string

  (* `writeBytes (path, data)` writes `data` directly to `path`. *)
  val writeBytes : string * Word8Vector.vector -> unit

  (* `writeText (path, text)` writes `text` directly to `path`. *)
  val writeText : string * string -> unit

  (* `withAtomicFile path f` runs `f` on a sibling temp sink, flushes, closes, and atomically renames onto `path`. *)
  val withAtomicFile : string -> (ByteSink.sink -> 'a) -> 'a

  (* `writeBytesAtomic (path, data)` atomically replaces `path` with `data`. *)
  val writeBytesAtomic : string * Word8Vector.vector -> unit

  (* `writeTextAtomic (path, text)` atomically replaces `path` with `text`. *)
  val writeTextAtomic : string * string -> unit

  (* `withPatchFile path f` opens `path` for in-place random-access writes and guarantees `patchClose` on exit. *)
  val withPatchFile : string -> (patch_file -> 'a) -> 'a

  (* `patchWriteAt (pf, offset, sl)` writes all bytes of `sl` at byte `offset` in `pf`. *)
  val patchWriteAt : patch_file * IntInf.int * Word8VectorSlice.slice -> unit

  (* `patchTruncate (pf, newSize)` truncates `pf` to `newSize` bytes. *)
  val patchTruncate : patch_file * IntInf.int -> unit

  (* `mkdirs dir` creates `dir` and any missing parent directories (idempotent if `dir` exists). *)
  val mkdirs : string -> unit

  (* `removeTree path` recursively removes `path` (file, symlink, or directory tree); succeeds if absent. *)
  val removeTree : string -> unit
end
```

```sml
(* POSIX-free portable filesystem metadata, safe extraction, and streaming pack
   primitives shared by all five Rune archive libraries (`ARCHIVE_FS_V3`).

   Area: Compression and archives *)
signature ARCHIVE_FS_V3 =
sig
  (* Platform-independent file metadata replacing direct `Posix.FileSys.ST.stat` exposure. *)
  type stat_meta = {
    size : IntInf.int,
    mode : Word32.word,
    mtime : DateTime.instant,
    isDir : bool,
    isLink : bool
  }

  (* Failure categories reported by `createSymlinkSafe`. *)
  datatype symlink_error =
      UnsafeLinkTarget of string
    | SymlinkFsError of ArchiveFs.fs_error
    | SymlinkExistingError of ArchiveFs.existing_error

  (* `statMeta path` returns portable metadata for `path` (following symlinks). *)
  val statMeta : string -> stat_meta

  (* `lstatMeta path` returns portable metadata for `path` without following a final symlink. *)
  val lstatMeta : string -> stat_meta

  (* `createSymlinkSafe {rootReal, entrySegments, targetRaw, overwrite, onError}` safely creates a relative symlink contained inside `rootReal`. *)
  val createSymlinkSafe : {
    rootReal : string,
    entrySegments : string list,
    targetRaw : string,
    overwrite : ArchiveFs.overwrite_policy,
    onError : symlink_error -> 'a
  } -> {dirsCreated : int, created : bool}

  (* `extractFileSafe {rootReal, entrySegments, overwrite, mode, mtime, stripSpecial, writeTo, onFsError, onExistingError}` safely creates parent directories, streams a file through `writeTo` with unlink-on-error cleanup, and restores mode and mtime. *)
  val extractFileSafe : {
    rootReal : string,
    entrySegments : string list,
    overwrite : ArchiveFs.overwrite_policy,
    mode : Word32.word option,
    mtime : DateTime.instant option,
    stripSpecial : bool,
    writeTo : ByteSink.sink -> IntInf.int,
    onFsError : ArchiveFs.fs_error -> 'a,
    onExistingError : ArchiveFs.existing_error -> 'b
  } -> {dirsCreated : int, extracted : bool, bytesWritten : IntInf.int}

  (* `streamDiskFile {path, chunkSize, onChunk}` streams `path` in fixed-size slices, closing the stream on completion or error. *)
  val streamDiskFile : {
    path : string,
    chunkSize : int,
    onChunk : Word8VectorSlice.slice -> unit
  } -> IntInf.int
end
```

### 6. `lib/csv` Format-Family Parity (`CSV_POS`, `CSV_CONFIG`, `CSV_STREAM`) (`D7`)

```sml
(* Source positions and structured diagnostics for RFC 4180 CSV/TSV parsing.

   Area: Data formats *)
signature CSV_POS =
sig
  (* Alias to `SourcePos.pos`. *)
  type pos = SourcePos.pos

  (* Alias to `SourcePos.span`. *)
  type span = SourcePos.span

  (* CSV error categories. *)
  datatype error_kind =
      SyntaxError
    | LimitError
    | IoError

  (* Structured CSV diagnostic payload. *)
  type error_info = {
    kind : error_kind,
    code : string,
    message : string,
    span : span
  }

  (* Raised on malformed CSV input or violated resource limits. *)
  exception CsvError of error_info

  (* `formatError err` renders `err` with its source span, category, and code. *)
  val formatError : error_info -> string
end
```

```sml
(* Configuration and resource-limit presets for RFC 4180 CSV and TSV parsing.

   Area: Data formats *)
signature CSV_CONFIG =
sig
  (* Resource limits guarding CSV ingestion against DoS payloads. *)
  type limits = {
    maxRows : int,
    maxFields : int,
    maxCellBytes : int,
    maxInputBytes : IntInf.int
  }

  (* Full CSV parser and serializer configuration. *)
  type config = {
    delim : char,
    quote : char,
    hasHeader : bool,
    trimWhitespace : bool,
    missingTokens : string list,
    limits : limits
  }

  (* Standard bounded limits (1M rows, 4,096 fields/row, 1 MiB cell, 128 MiB input). *)
  val defaultLimits : limits

  (* Strict limits for untrusted network or upload CSV payloads. *)
  val strictLimits : limits

  (* Default RFC 4180 comma-separated configuration. *)
  val defaultConfig : config

  (* Tab-separated configuration with headers enabled. *)
  val tsvConfig : config
end
```

```sml
(* Constant-memory incremental pull and push streaming interface for RFC 4180 CSV/TSV.

   Area: Data formats *)
signature CSV_STREAM =
sig
  (* One streamed CSV record event. *)
  datatype event =
      Header of string vector
    | Row of int * string vector
    | EndOfStream

  (* Incremental pull-parser state over a `ByteSource.source` or string. *)
  type reader

  (* Streaming CSV row writer over a `ByteSink.sink`. *)
  type writer

  (* `fromSource cfg src` creates a streaming CSV reader over `src` enforcing `#limits cfg`. *)
  val fromSource : CsvConfig.config -> ByteSource.source -> reader

  (* `fromString cfg text` creates a streaming CSV reader over `text`. *)
  val fromString : CsvConfig.config -> string -> reader

  (* `next r` pulls the next CSV event from `r`.

     Raises: `CsvPos.CsvError` on syntax errors or limit violations. *)
  val next : reader -> event

  (* `fold f init r` folds all remaining events from `r` in constant memory. *)
  val fold : (event * 'a -> 'a) -> 'a -> reader -> 'a

  (* `toList r` collects all remaining events from `r` into a list. *)
  val toList : reader -> event list

  (* `writerToSink cfg sink` creates a streaming RFC 4180 writer emitting CRLF binary output to `sink`. *)
  val writerToSink : CsvConfig.config -> ByteSink.sink -> writer

  (* `writeRow (w, fields)` writes one properly quoted RFC 4180 record to `w`. *)
  val writeRow : writer * string vector -> unit

  (* `finishWriter w` flushes `w`. *)
  val finishWriter : writer -> unit
end
```

### 7. Shared Excel 4-Section Number Formatter: `lib/formula` (`FORMULA_NUM_FMT`) (`D6`)

```sml
(* Shared ECMA-376 / Excel 4-section `FORMAT_STRING` compiler and formatter
   reused by `lib/ooxml`, `lib/odf`, and `lib/cube`.

   Area: Data formats *)
signature FORMULA_NUM_FMT =
sig
  (* Workbook date epoch for date/time format sections (`Date1900` includes Lotus 1900-02-29 serial 60). *)
  datatype date_system = Date1900 | Date1904

  (* Compiled 4-section format (`pos;neg;zero;text`) with optional condition predicates. *)
  type compiled_format

  (* `builtinCode id` returns the ECMA-376 section 18.8.30 built-in format string for IDs `0..49`.

     Example: `FormulaNumFmt.builtinCode 14 = SOME "mm-dd-yy"` *)
  val builtinCode : int -> string option

  (* `isDateFormat code` reports whether format string `code` formats serial dates or times. *)
  val isDateFormat : string -> bool

  (* `compile code` compiles an Excel 4-section format string. *)
  val compile : string -> compiled_format

  (* `formatReal {dateSystem} fmt v` formats IEEE-754 value `v` under `fmt`.

     Example: `FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} (FormulaNumFmt.compile "#,##0.00") 1234.5 = "1,234.50"` *)
  val formatReal : {dateSystem : date_system} -> compiled_format -> real -> string

  (* `formatDecimal {dateSystem} fmt {sign, mantissa, scale}` formats an exact decimal value (`sign * mantissa * 10^(-scale)`) without binary64 precision loss. *)
  val formatDecimal : {dateSystem : date_system} -> compiled_format -> {sign : int, mantissa : IntInf.int, scale : int} -> string

  (* `formatText fmt s` formats string value `s` under the text section of `fmt`. *)
  val formatText : compiled_format -> string -> string

  (* `serialToDateTime sys serial` converts an Excel serial number to `DateTime.plain`. *)
  val serialToDateTime : date_system -> real -> DateTime.plain option

  (* `dateTimeToSerial sys plain` converts `DateTime.plain` into an Excel serial number. *)
  val dateTimeToSerial : date_system -> DateTime.plain -> real

  (* `isLotusLeapBugSerial sys serial` is `true` iff `sys = Date1900` and `floor serial = 60`. *)
  val isLotusLeapBugSerial : date_system -> real -> bool
end
```

### 8. Compiler, REPL & Test-Runner Shared Signatures (`D2`, `D5`, `D9`)

```sml
(* Dense integer-keyed mutable stamp table renamed from compiler `IntTable` to
   eliminate flat-build top-level collisions with `lib/collections`.

   Area: Compiler and languages *)
signature STAMP_TABLE =
sig
  (* Mutable dense stamp-keyed map supporting O(1) session storage swaps and range rollback. *)
  type 'a table

  (* Opaque snapshot of a table's backing storage for session switching. *)
  type 'a storage

  (* `table cap` allocates a fresh stamp table with initial bucket capacity `cap`. *)
  val table : int -> 'a table

  (* `find (t, k)` returns `SOME v` if stamp `k` is bound in `t`, or `NONE`.

     Example: `let val t = StampTable.table 8 in StampTable.insert (t, 3, "x"); StampTable.find (t, 3) end = SOME "x"` *)
  val find : 'a table * int -> 'a option

  (* `insert (t, k, v)` binds or overwrites stamp `k` in place with `v`. *)
  val insert : 'a table * int * 'a -> unit

  (* `remove (t, k)` removes stamp `k` from `t` if present. *)
  val remove : 'a table * int -> unit

  (* `clear t` removes all entries from `t`. *)
  val clear : 'a table -> unit

  (* `app f t` invokes `f (k, v)` for each binding in `t`. *)
  val app : (int * 'a -> unit) -> 'a table -> unit

  (* `copy t` returns an independent shallow copy of `t`. *)
  val copy : 'a table -> 'a table

  (* `restore (dst, src)` replaces `dst`'s contents in place from `src`. *)
  val restore : 'a table * 'a table -> unit

  (* `saveStorage t` captures `t`'s backing storage handle in O(1). *)
  val saveStorage : 'a table -> 'a storage

  (* `restoreStorage (t, st)` swaps `t`'s backing storage handle to `st` in O(1). *)
  val restoreStorage : 'a table * 'a storage -> unit

  (* `removeRange (t, lo, hi)` removes all stamps `k` with `lo <= k < hi`. *)
  val removeRange : 'a table * int * int -> unit

  (* `copyRange (dst, src, lo, hi)` copies all bindings in `[lo, hi)` from `src` into `dst`. *)
  val copyRange : 'a table * 'a table * int * int -> unit
end
```

```sml
(* Shared bottom-up REPL utilities (path completion, cached ghost hints, command
   tokenization, delimiter highlight helpers, and duration formatting) reused by
   `rune-repl`, `rprolog`, `rscheme`, and `rlisp`.

   Area: Compiler and languages *)
signature REPL_UTIL =
sig
  (* A syntax highlight span `(startByte, endByte, semanticRole)`. *)
  type span = int * int * string

  (* `splitWords s` splits `s` on ASCII whitespace, keeping quoted tokens intact.

     Example: `ReplUtil.splitWords "  :color   always " = [":color", "always"]` *)
  val splitWords : string -> string list

  (* `stripQuotes s` removes matching surrounding double quotes from `s` if present. *)
  val stripQuotes : string -> string

  (* `fmtDurationMs ms` formats elapsed milliseconds `ms` concisely for timing commands. *)
  val fmtDurationMs : IntInf.int -> string

  (* `openDoubleQuoteStart (line, cursor)` returns the start index of an unclosed string literal before `cursor`, if any. *)
  val openDoubleQuoteStart : string * int -> int option

  (* `completePath {prefix, exts}` returns sorted matching directory entries for filesystem path `prefix`, preferring `exts`. *)
  val completePath : {prefix : string, exts : string list} -> string list

  (* `completeChoice (prefix, choices)` returns sorted elements of `choices` starting with `prefix`. *)
  val completeChoice : string * string list -> string list

  (* `ghostHint {prefix, candidates}` returns the suffix completion for `prefix` if uniquely or best matched in sorted `candidates`. *)
  val ghostHint : {prefix : string, candidates : string list} -> string option

  (* `delimRole depth` maps 0-based nesting `depth` to one of four rainbow delimiter semantic roles. *)
  val delimRole : int -> string

  (* `highlightCommandLine {line, prefix, validCmds}` highlights a REPL meta-command line with semantic roles. *)
  val highlightCommandLine : {line : string, prefix : char, validCmds : string list} -> span list
end
```

```sml
(* Shared CLI, fixture-traversal, temporary-directory, and tally/reporting
   harness for the 54 external conformance runners in `bin/rune-external`.

   Area: Testing *)
signature CONF_HARNESS =
sig
  (* Common CLI options parsed by conformance runners (`--filter`, `--max-print`, `--list`, `--verbose`). *)
  type cli_options = {
    filter : string option,
    maxPrint : int,
    listOnly : bool,
    verbose : bool,
    rest : string list
  }

  (* Mutable pass/fail/skip tally with bounded failure log. *)
  type tally

  (* `parseCli args` parses standard conformance runner flags and returns unconsumed arguments in `#rest`.

     Example: `#listOnly (ConfHarness.parseCli ["--list"])` *)
  val parseCli : string list -> cli_options

  (* `newTally {suite, maxPrint}` creates an empty result tally for `suite`. *)
  val newTally : {suite : string, maxPrint : int} -> tally

  (* `recordPass (t, name)` increments the pass counter on `t`. *)
  val recordPass : tally * string -> unit

  (* `recordSkip (t, name, reason)` increments the skip counter on `t`. *)
  val recordSkip : tally * string * string -> unit

  (* `recordFail (t, name, detail)` increments the failure counter and retains up to `maxPrint` details. *)
  val recordFail : tally * string * string -> unit

  (* `matchesFilter (opts, name)` is `true` iff `name` passes `#filter opts`. *)
  val matchesFilter : cli_options * string -> bool

  (* `walkFiles {root, exts}` returns sorted relative paths under `root` matching `exts` (or all files when `exts = []`). *)
  val walkFiles : {root : string, exts : string list} -> string list

  (* `withTempDir prefix f` creates a unique temporary directory, runs `f dir`, and cleans it up on exit. *)
  val withTempDir : string -> (string -> 'a) -> 'a

  (* `finish t` prints the summary line and failure excerpts and returns `OS.Process.success` iff zero failures occurred. *)
  val finish : tally -> OS.Process.status
end
```

```sml
(* Shared 16 MiB capped-heap DoS bomb and constant-memory streaming proof harness
   for `tests/runner/*-bomb-bound.sml` and `*-stream-bound.sml`.

   Area: Testing *)
signature BOMB_HARNESS =
sig
  (* `repeatStr (s, n)` concatenates `n` copies of `s` in O(n * size s) via `CharBuf`.

     Example: `BombHarness.repeatStr ("ab", 3) = "ababab"` *)
  val repeatStr : string * int -> string

  (* `expectReject {name, run, isExpected}` runs `run ()`, succeeding iff it raises an exception accepted by `isExpected`. *)
  val expectReject : {name : string, run : unit -> 'a, isExpected : exn -> bool} -> bool

  (* `runSuite {suite, checks}` executes all named bomb checks, prints standardized `PASS`/`FAIL` lines, and exits non-zero on failure. *)
  val runSuite : {suite : string, checks : (string * (unit -> bool)) list} -> unit

  (* `parseTargetBytes {defaultBytes, args}` parses an optional target byte count for streaming bound proofs. *)
  val parseTargetBytes : {defaultBytes : IntInf.int, args : string list} -> IntInf.int
end
```

### 9. Delta Signatures for Existing Modules (`D4`-`D7`)

| Module | Additions / Harmonization Changes |
|---|---|
| `lib/collections/glob_sig.sml` | Add UTF-8 codepoint glob matching (`matchesUtf8`, `compileUtf8`, `matchesCompiledUtf8`) for `lib/sqlite` & Unicode callers. |
| `lib/collections/{intern_table,lru_cache,queue}_sig.sml` | Add `InternTable.isEmpty`, `LruCache.isEmpty`, `Queue.size` (keeping `Queue.length` or standardizing sequence/collection sizing). |
| `lib/encoding/encoding_sig.sml` | Add `EncodeHtmlNumeric` to `encode_error_mode`; delete `whatwg_encoding{,_sig}.sml`. |
| `lib/math/{complex,special}_sig.sml` | Rename `Complex.div` -> `Complex.divide`; upgrade C99 Annex G `-0.0` branch cuts; add `Complex.{asinh,acosh,atanh}` and `Special.{expm1,log1p,hypot}`. |
| `lib/rational/rational_sig.sml` | Add `gcd : IntInf.int * IntInf.int -> IntInf.int`, `lcm`, `toReal32 : t -> Real32.real` (exact binary32 rounding). |
| `lib/geom2d/geom2d_sig.sml`, `lib/draw/draw_sig.sml` | Add `isFinitePoint`, `isFiniteSegment`, `isFiniteMatrix`, `isIdentityMatrix`, `segmentStart`, `segmentEnd`, `contoursBounds`, `transformContours` (`Geom2d`); `sortGradientStops` (`Draw`). |
| `lib/audio/audio_sig.sml`, `lib/sqlite/sqlite_sql_sig.sml` | Add `Audio.defaultLayout : int -> channel_layout`; `SqliteSql.quoteIdent : string -> string`. |
| `lib/crypto/crypto_hash_sig.sml`, `lib/pki/pki_asn1.sml` | Add `CryptoHash.{hkdfExtract,hkdfExpand,tls13ExpandLabel}`; add `PkiAsn1.{seqTlv,setTlv,ctxTlv,expectSeq,expectCtx}` and route `encodeBmpPassword` through `Encoding.Utf16BE`. |
| `lib/terminal/{history,device}_sig.sml` | Add `PromptHistory.defaultFileFor : string -> string option`, `Device.clearScreen : unit -> unit`. |
| `lib/compiler/driver/{midsupport,midbuilder,sectionedstore,cli}.sml` | Add `MidSupport`, `MidBuilder`, `SectionedStoreFn` (`magic`, `version`, `storeDirName`, `envVar`), `UnitStore.dropOthers`, `MidPipeline.{codeSettings,codeLintLevel}`, `BackendCli`, `StoreCli`, and `Emit`/`Link` pre-linked base API (`RLB1`). |

---

## Execution Plan & Parallelizable Milestone DAG (`M0`-`M13`)

```mermaid
flowchart TD
    M0["M0: 7-Shard Audit & 17 Verified Sigs (Done)"] --> M1["M1: Baselines, P0 Hygiene, lib/sexpr, LineTable, lib/io"]
    M1 --> M2["M2: Foundation APIs (checksum, digest, encoding, math, geom2d, terminal)"]
    M2 --> M3["M3: lib/basis 0 Leaks & lib/compiler (ParserCore, StampTable, OrdMap <=1.05x)"]
    M3 --> M4["M4: MidSupport/SectionedStoreFn/ReplFront & src/{driver,doc,lsp,kernel}"]
    M4 --> M5["M5: lib/language/* (6 langs + Scheme sig split) & 4 Drivers/REPLs"]
    M2 --> M6["M6: P0 DoS Bombs, 31-bit Fixes, compress & POSIX-free archive/5 libs"]
    M2 --> M7["M7: lib/csv Tier-A, 5 Genuine O(1) Cursors, Formats/Markup/XML/RDF"]
    M6 --> M8["M8: FormulaNumFmt, ooxml/odf/pdf Parity, lib/mathml/{draw,eval} Split"]
    M7 --> M8
    M2 --> M9["M9: Crypto/Net/HTTP/Media Security, FileIo.readBytesBounded & Parity"]
    M7 --> M10["M10: relation/cube/finance/logic/sqlite/solvers/ffi Consolidation"]
    M8 --> M10
    M4 --> M11["M11: tools/ Consolidation & tests/runner/ (confharness, bomb/stream, tools.sml)"]
    M5 --> M12["M12: 16 Areas, 10 Tier-A Promotions, REPL_LIBS, 0 Non-ASCII, 5 Auto-Guards"]
    M9 --> M12
    M10 --> M12
    M11 --> M12
    M12 --> M13["M13: New 16 MiB Bombs, perf-check/count <=1.05x, 6-Host & Full Closure Gate"]
```

**Parallel execution waves:** after `M2`, the compiler/language track (`M3 -> M4 -> M5`) runs in parallel with the library tracks (`M6`, `M7`, `M9`), followed by `M8`, `M10`, and `M11` in parallel, converging at `M12` and `M13`.

### M1 -- Pre-Refactor Baselines, Immediate P0 Packaging Fixes & Tier-A Foundations
- **Deliverables:**
  1. Capture pre-refactor `-O2 bin/runevm --count` library baselines and `make perf-check` compiler baselines.
  2. Delete stray `lib/language/lisp/library/library.build` and unused `lib/language/scheme/library/scm_library.build`; prune all **13 dead `requires`**, empty `lib/geom2d` `requires end`, and **14 dead `libraries` entries** (`rprolog.build`, `rscheme.build`, `rlisp.build`, `runeffi.build`, plus dead `Makefile` support-layer wildcards).
  3. Fix `tools/builder/package-runtime.sml:5` (`B14`: sync all 47 files with `BUILDER_LIB_SRCS` and `tools/builder/native.mlb`).
  4. Update `lib/ffi/model/generate.sml:268` to emit `requires ... end` + `exports (...)` and regenerate the 5 committed `lib/ffi/{sdl,win32}/generated/*/sets/*/library.build` files.
  5. Implement 6-host Tier-A `lib/sexpr` (`SEXPR`), `lib/source/line_table{,_sig}.sml` (`LINE_TABLE`), and `lib/io` additions (`withPatchFile`, `patchWriteAt`, `patchTruncate`, `readPrefixBytes`, `mkdirs`, `removeTree`, `ByteSink.writeString`) with unit & property suites.
- **Verification Gate:** `make plans && make gen`, `RUNE_LINT=2 bin/rune --library <lib> --basis-check` (`0` warnings), `tests/lib/{sexpr,source,io}` pass on Rune + all 6 hosts (`make test-lib-hosts`), `make docs && make check-docs`.

### M2 -- Foundation API Harmonization (`checksum`, `digest`, `collections`, `unicode`, `encoding`, `math`, `rational`, `geom2d`, `draw`, `audio`, `terminal`)
- **Deliverables:**
  1. Harmonize `lib/checksum` (`CHECKSUM` incl. `Fnv1a32`/`Fnv1a64`, `SEEDED_HASH` across `Xxh32`/`Xxh64`/`Murmur2`; dedup `fromHex64`) and `lib/digest` (`DIGEST`/`HMAC`/`BLAKE2` bytes-primary, `update`/`updateSlice`/`updateString`/`finish`/`finishHex`/`digest`/`digestHex`), updating all callers across `lib/`, `src/`, `tools/`, `tests/`, `examples/`.
  2. Add UTF-8 glob matching to `lib/collections/Glob`, `InternTable.isEmpty`, `LruCache.isEmpty`, `Queue.size`.
  3. Unexport `UnicodeCodePointData` from `lib/unicode/library.build` (updating `lib/language/haskell/coreruntime.sml` -> `CodePoint`); deduplicate 12 copies of `once` and 3 mergesorts inside `lib/unicode`.
  4. Add `EncodeHtmlNumeric` to `Encoding`, migrate `lib/html`'s 81 refs, delete `lib/encoding/whatwg_encoding{,_sig}.sml`, and clean `whatwg_single_byte_data.sml` / `encoding_core.sml` local sort/buffer.
  5. Upgrade `lib/math` (`Complex.{divide,asinh,acosh,atanh}` with C99 Annex G `-0.0` branch cuts, `Special.{expm1,log1p,hypot}`), `lib/rational` (`gcd`, `lcm`, `toReal32`), `lib/geom2d` (finite/segment/bbox/transform helpers), `lib/draw` (`sortGradientStops`), `lib/audio` (`defaultLayout`), and `lib/terminal` (`PromptHistory.defaultFileFor`, `Device.clearScreen`, atomic `FileIo` history writes).
- **Verification Gate:** `make test-lib`, `make test-lib-hosts` (6 hosts), `make test-rprolog`, `make test-rscheme`, `make test-rlisp`, `make rhc quick`, `make docs && make check-docs`.

### M3 -- `lib/basis` 0 Sealing Leaks & `lib/compiler` Core Refactors (`ParserCore`, `StampTable`, `OrdMap <= 1.05x`)
- **Deliverables:**
  1. `lib/basis/`: fix `pack_real32.sml:27,36` 31-bit `Word32` literals (`B40`); seal `Int64.int`, `IntInf.int`, `Word64.word` opaquely at declaration while sharing with `FixedInt`/`LargeInt`/`LargeWord` and preserving `_overload` resolution in `lib/compiler/elab/` so [docs/lib/basis/types.md](../../lib/basis/types.md) reports **0** "abstract in the specification" leaks.
  2. Unify `lib/compiler/frontend/parser.sml` and `lib/compiler/syntax/parser.sml` onto one parameterized `ParserCore` (~1,300 LOC removed, fixing `B24` 1-arg `_prim` type drift).
  3. Rename `lib/compiler/util/inttable.sml` (`IntTable` -> `StampTable :> STAMP_TABLE`) across 40 compiler files, `tools/codecs/emit.sml`, `src/repl/session.sml`, and tests.
  4. Replace `lib/compiler/util/ordmap.sml` with `lib/collections` (`OrdMapFn`, `StringMap`, `IntMap`) across `lib/compiler`, `rune.build`, `runeopt.build`, `runeisa.build`, `tools/codecs/emit.sml`, and all friend/runner lists (`B48`); adopt `ListSort`, `DynArray`, `StringIntern`, `StringSet`, `BinarySearch`, and `Ascii` inside `lib/compiler`; remove the `lib/json/json_util.sml:6-7` workaround.
  5. Fix `unitfile.sml:39-49,125-131` (`B42` 31-bit `svar` + bounded `uvar` + O(N^2) lookup), `deps.sml:366-419` (`B49` O(N^2) `order`/`closure`), `diagnostic.sml:154-164,231` (`B49`/`B57`), `color.sml:280,305` duplicate `cssClass`, and 5 `onWindows ()` copies.
- **Verification Gate (Hard Perf & Bootstrap Gate):** `make codecs && make check-codecs`, `make plans && make gen`, `make bootstrap && make check-reproducible`, `make perf-check` (**`<= 1.05x`** instructions/bytes/objects, tuning `lib/collections/ord_map.sml` if needed!), `make check-hosts` (all 6 SML hosts building `rune`, `runeopt`, `runeisa`, `runeffi`), `make test-basis`, `make docs && make check-docs`.

### M4 -- Shared Compiler, Driver, REPL & Core `src/*` Infrastructure
- **Deliverables:**
  1. Add `MidSupport`, `MidBuilder`, `SectionedStoreFn` (fixing `B19`-`B23`), `UnitStore.dropOthers`, `MidPipeline.{codeSettings,codeLintLevel}`, composable `BackendCli`/`StoreCli`, shared link-memo / `filterDeltaEvalUnits` / `memoFits`, and `Emit`/`Link` pre-linked base API (`RLB1`) to `lib/compiler/`.
  2. Extract `src/repl/common/repl_common.build` (`ReplFront` + `ReplUtil`); migrate `src/repl/` (`front.sml`, `complete.sml`, `commands.sml`, `repl.sml`, `search.sml`, `session.sml` `loadEntry`/`compileWith` dedup) onto it; replace `Makefile:1859-1885` `REPL_SRCS` with `rune-repl.build`.
  3. Clean up core `src/`:
     - `src/driver/serve.sml`: switch serialization to `JsonEmit` and fix all 4 JSON parsing bugs (`B25`); unify `steps.sml` atomic writes.
     - `src/doc/`: add zero-cost `collections io` to `runedoc.build`; replace `docannot.sml:57-90` exponential glob (`B16`) with `Glob.matches`, `docsite.sml:2622,2663` with `FileIo`, 15 O(N^2) `distinct` scans (`B56`) with `StringSet`, 5 local sorts with `ListSort`, 6 `trim`s with `Ascii.trim`.
     - `src/lsp/`: adopt `ListSort`, `BinarySearch`, `Queue` (`worker-process.sml:59`, `B51`), `StringTable`/`StringSet` for lookup-only stores and `StringMap.map ref` for `W.entries` stores (`workspace.sml`/`projects.sml`/`worker-analysis.sml`), and monotonic `Timer` in `jobs.sml` (`B35`).
     - `src/front/engine.sml:79-87`: adopt `ConstantTime.equal` + `Hex.encodeStringUpper` and add `--library binary --library digest` to `Makefile:1924` (`bin/rune-dap.rbc`).
     - `src/kernel/kernel.sml`: adopt `Utf8`, `Queue` (`B51`), `FileIo` (fixing 3 FD leaks `B57`), `Word32.toLargeInt` (`B47`), fix header comment.
     - `src/main/`: deduplicate 6-way `UnitStore`/`Pass` hook wiring; fix `runeffi-mlkit-main.sml:1` exit-status normalization (`B35`).
- **Verification Gate:** `make plans && make gen`, `make -j 8`, `make test-doc`, `make test-kernel`, `repl/default` + `repl/off`, `lsp` + `dap` suites, `make check-docs`.

### M5 -- Full `lib/language/*` & 4 Language Drivers/REPLs Refactor (`c`, `cpp`, `haskell`, `prolog`, `scheme`, `lisp`)
- **Deliverables:**
  1. **`lib/language/c` & `lib/language/cpp` (keep Tier-A 6-host!):** `cpp.sml` -> `StringTable` (`B52`), fix `#line`/`#include` `Subscript`/`Overflow` crashes (`B13`), alias `CLex.location`, `FileIo` (`B57`), `Ascii`; `c/{const,integer,files}.sml` -> `Ascii`, `FileIo`.
  2. **`lib/language/haskell` + `src/rhc/`:** replace `HsStringMap`/`CoreMap` with `StringMap` (unexporting `HsStringMap`/`HsScc`), 5 Tarjan SCCs + `rhc/graph.sml` with `Graph.{sccs,topoSort}`, 13 local sorts with `ListSort`, `hsiface`/`hslint_codec` varints with `CharBuf`/`StringIntern`/`Leb128`, 2 UTF-8 codecs with `Utf8`, `HsSource` -> `LineTable`, `Rational`, `rhc/driver.sml` text codecs -> `Pickle`, `rhc/store*` -> `SectionedStoreFn`, fix `rhc/names.sml:124` 31/32-bit `programSlot` overflow (`B41`) and `:414` `IntInf.toInt` (`B47`), fix O(N^2) `@ [x]` in `hslint_*`.
  3. **`lib/language/prolog` + `src/rprolog/`:** migrate `prolog/lower` onto `MidSupport` + `MidBuilder`, deduplicate `prolog/modules/module.sml` (~420 LOC) + 75x O(N^2) `@ [x]`, fix `pl_db.sml:302` (`assertz`) & `pl_tabling.sml:582,778` O(N^2) (`B52`), deduplicate `wam_to_mid` direct/CPS clone (~200 LOC), `PlSource` -> `LineTable`, `Rational`, `Ascii`, migrate `src/rprolog/` onto `SectionedStoreFn`/`BackendCli`/`ReplFront`/`ReplUtil`/`ListSort`/`Graph`/`FileIo`, fix `repl_loader.sml:1669` `IntInf.toInt` (`B47`), O(N^2) cycle detection (`B53`), `repl_answer`/`repl_loader`/`repl_debug` helpers.
  4. **`lib/language/scheme` + `src/rscheme/`:** fix `scm_scopes.sml:346,352` 31-bit `Word` literals (`B38`), `scm_bytevec.sml:618` `readU32` overflow & `scm_to_mid.sml:155,325` 63-bit bounds (`B46`), `scm_hashtab.sml` (`B58`), `scm_expand.sml` ~220-LOC clone & `CL.LintError` bug (`B34`); migrate `scheme/lower` onto `MidSupport`/`MidBuilder`, `ScmCoreText` onto `Sexpr`, plus `Complex`, `Rational`, `Binary`/`BinaryFloat`, `BinarySearch`, `Graph.topoSort`, `Ascii`; **split all 23 inline-signature files into `*_sig.sml` + `*.sml`** (`D10`); migrate `src/rscheme/` onto `SectionedStoreFn`/`BackendCli`/`ReplFront`/`ReplUtil`/`ListSort`/`FileIo`, fix `units.sml:940` `IntInf.toInt` (`B47`), `--color=always`, `,h <unknown>` (`B33`), O(N^2) printer/highlighter (`B53`).
  5. **`lib/language/lisp` + `src/rlisp/`:** fix 5 31-bit `Word` literals in `cl_equal.sml` (`B37`), 2 UTF-8 security decoders (`B2`), `DIRECTORY` symlink infinite loop (`B12`), `cl_fasl.sml:397,483` untrusted-length OOM DoS (`B9`), `repl_session.sml:104` cons ID collision (`B11`), `--extensions=none` / `--color=always` / `,h <unknown>` (`B33`); migrate `lisp/lower` onto `MidSupport`/`MidBuilder`, `ClCoreText` onto `Sexpr`, `RLB1` onto `Emit`/`Link`, plus `Complex`, `Rational`, `ByteReader`, `Glob`, `HashTableFn`, `ListSort`, `FileIo`, `Ascii`, `Utf8`, `Pickle.bytes` for `rlisp/iface.sml` floats (`B56`), dedup ~1,170 LOC self-clones in `cl_interp.sml` and `cl_expand.sml`; migrate `src/rlisp/` onto `SectionedStoreFn`/`BackendCli`/`ReplFront`/`ReplUtil`.
- **Verification Gate:** `make plans && make gen`, `make rhc quick`, `make test-rprolog`, `make test-rscheme`, `make test-rlisp`, `make test-lib-hosts` (`c`/`cpp`), `make check-docs`, `bin/rune-external` (`plconf`/`scmconf`/`clconf` where provisioned).

### M6 -- P0 DoS Pre-Allocation & 31-Bit Fixes, `compress` Unification & POSIX-Free `archive`
- **Deliverables:**
  1. Fix P0 pre-allocation DoS bombs: `Predictor.unapply` (`B3`), `Ccitt.decode` (`B4`), `Bcj.decodeBcj2` (`B5`), `OpcCfb` MiniFAT (`B6`).
  2. Fix unguarded 31-bit `Word32.toInt`/`IntInf.toInt` overflows in `lz4`, `ppmd`, `lha_format`, `zip`, `opc_cfb`, `asn1/xer`, `asn1/jer` (`B44`, `B45`).
  3. Unify `lib/compress/deflate.sml` + `deflate_stream.sml` (~500 LOC), standardize all 19 codecs onto `decompressWith` (`IntInf.int option`) + `inflateInto` + `*Stats` + streaming `Lzw`, replace `lzw` growable array with `ByteBuf` and 7 files' manual U16/U32 packing with `Binary`.
  4. Make `ARCHIVE_FS` POSIX-free (`stat_meta`/`statMeta`/`lstatMeta`, `createSymlinkSafe`, `extractFileSafe`, `streamDiskFile`), migrate all 5 archive editors/extractors (`zip`, `arj`, `lha`, `7z`, `tar`) onto `FileIo.withPatchFile` + `ArchiveFs` (~1,000+ LOC deleted), drop stale `ArchivePath`/`ArchiveTime` re-exports from `*_FORMAT` (routing `opc_cfb` to `ArchiveTime`), add `Tar.verifyAll` & `SevenZipStream` streams, fix `arj_editor`/`arj` O(N^2) (`B54`) and `zip_editor`/`odf_package`/`random` FD leaks (`B57`).
- **Verification Gate:** `make test-lib` (`compress`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar`, `opc`, `pdf`, `asn1*`), all existing + new archive/compress 16 MiB `@bomb-bound` tests, `bin/rune-external` (`zipconf`, `arjconf`, `lhaconf`, `7zconf`, `tarconf`, `pdfconf`).

### M7 -- Data Formats, Markup, XML/RDF Parity & 5 Genuine O(1) Huet Cursors
- **Deliverables:**
  1. `lib/csv`: fix `valOf Int.maxInt` Poly/ML crash, Windows `\r\r\n` (`FileIo` binary/atomic I/O), `trimWhitespace` cap divergence, >64-bit integer inference, dead `parseDecIntSlice`, `TBool` doc mismatch (`B18`, `B36`); add `CsvPos`, `CsvConfig`, incremental `CsvStream`; move `Area:` to `Data formats`.
  2. Upgrade `TomlCursor`, `YamlCursor`, `IniCursor`, `SgmlCursor`, and `Asn1SchemaCursor` to genuine O(1) Huet CST zippers, fixing `B29` (`Asn1SchemaCursor.insertComponentBefore`), `B30` (`SgmlCursor.treeLocOf`), `B31` (`IniCursor` duplicate-key `#occurrence`), and `YamlCursor.toStream` re-parse.
  3. Format/Markup/XML/RDF parity & cleanup: `XmlStream.toList`/`writerToSink`, `SgmlDoc.toDocument`/`fromDocument`, `SgmlTypes.coalesceNodes` O(N^2) (`B54`), `CssDoc.delete*`, `CssSyntax.span` -> `CssPos.span`, `Html` 10x `lowerStr` + `ListSort` + `DynArray` + shared escaping, `IniInput`/`YamlInput` BOM/UTF-8 dedup, `RelaxNg` `Utf8.next` (`B17`) + `FileIo` + `SourcePos`, `XdmSerialize` JSON/escaping, `Xslt`/`Xsd` O(N^2) (`B54`) + `xslt_compile:313` (`B45`), `RdfError.pos` -> `SourcePos.pos`, `RdfLimits` (`defaultLimits`/`unlimited`/`strictLimits`), `RdfSparql` -> `Csv`, `HtmlCursor`/`Asn1Cursor` redundant-alias cleanup, `Hex`/`Ascii` hex helpers.
- **Verification Gate:** `make test-lib` (formats/markup/XML/RDF), `make test-lib-hosts` (incl. `csv`), `bin/rune-external` (`jsonconf`, `yamlconf`, `tomlconf`, `iniconf`, `mdconf`, `html5lib`, `asn1conf`, `rdfconf`, `cssconf`, `sgmlconf`), 16 MiB `@stream-bound` + `@bomb-bound` tests.

### M8 -- Office, Formula, PDF & `lib/mathml/{draw,eval}` Split
- **Deliverables:**
  1. `lib/formula`: fix 31-bit range multiplication overflow (`B43`), add `parse` depth & `EName` cycle limits (`B10`), and implement `FormulaNumFmt` (`FORMULA_NUM_FMT`, unifying Excel 4-section number formatting & Lotus 1900 serial dates).
  2. `lib/ooxml` & `lib/odf`: eliminate 384-LOC `OoxmlFormula`/`OdfFormula` AST-conversion wrappers (fixing 0-based vs 1-based `colToLetters` bug `B32`), migrate `ooxml_num_fmt` onto `FormulaNumFmt`, fix `odf_data_style.sml:188` 31-bit duration overflow (`B45`), harmonize `Ooxml*`/`Odf*` methods (`toPretty`, `CryptoError`, `acceptAllRevisions`, `addComment`, image ext parity).
  3. `lib/pdf` & `lib/pdf/xmp`: deduplicate `xmpRawBytes` and `parseXmpPacket`, reuse `RdfVocab` namespaces.
  4. Split `lib/mathml/draw` (`MathmlLayout`, `MathmlDraw`, `FontMath` bridge) and `lib/mathml/eval` (`MathmlEval`) off `lib/mathml` (keeping pure `MathmlLatex` in core `mathml`, dropping core `mathml` from 19 deps to 8 so `ooxml`/`odf` drop all graphics/font/SVG/RealInf deps), and complete `FontMath`/`MathmlOpDict`/`MathmlDraw` unification.
- **Verification Gate:** `make plans && make gen`, `make test-lib` (`formula`, `ooxml`, `odf*`, `pdf*`, `mathml*`, `font`), `cross/@examples`, `make docs && make check-docs`.

### M9 -- Crypto, Networking, Protocols & Media Hardening
- **Deliverables:**
  1. Security & DoS fixes: `HttpClient` CONNECT CRLF validation (`B1`), wire `FileIo.readBytesBounded` into ALL image/audio/MIDI/SVG/PKI/calendar file loaders (`B7`), bound `PngStream` (`InterlacedReader` + `maxChunks`), `JpegStream` (`fallbackRest`), `Jpeg.inspectHeaderFile`, `NetStream.readAll`, `HttpClient.altSvcCache` (`B16`), CSPRNG `Jupyter` session ID (`B17`).
  2. Perf & Dedup: `TlsSession` `StringTable`/`LruCacheFn` (`B50`), `Queue` for `@ [x]` protocol queues (`B51`), `HttpBody` -> `Uri`, `HttpTypes.parseAccept` -> `MediaType`, `QuicCrypto` -> `CryptoHash.hkdf*`, `PkiAsn1` UTF-16BE (`Encoding`) + TLV helpers (~225 LOC boilerplate removed), `ImageResample` -> `ColorSpace`, `svg/draw`/`pdf/draw`/`draw` -> `Geom2d`/`Draw`, `PngStream`/`JpegStream`/`Wav*`/`Flac*`/`MidiSmf`/`Svg`/`FontBook`/`TimeZone`/`PkiTrustStore`/`HttpRouter` -> `lib/io`, remaining 25+ `Binary`/`ByteBuf` & 20+ `Ascii`/`Hex` clones, `OpenTypeLayout`/`MathmlOpDict` -> `BinarySearch`, `Sdl.cString` chunked FFI read (`B55`).
  3. Media/Net API alignment: `Wav`/`Flac` <-> `Png`/`Jpeg`/`Tiff` (`writeFile*`/`writeAtomic*`/`decodeFileWithLimits`/curried `updateMetadata*`, `WavStream.readFrames` -> `option`, `Jpeg.decodeDocument`, `readerHeader`), `NetConn.write` scatter-gather `slice list`, `Geom2d`/`Geom3d` naming, `XmlDsig` structured error.
- **Verification Gate:** `make test-lib` (crypto/net/http/tls/quic/image/audio/draw/svg/plot), `bin/rune-external` (`pngconf`, `jpegconf`, `tiffconf`, `httpconf`, `flacconf`, `drawconf`, `iccconf`), `make test-kernel`, new 16 MiB media/HTTP `@bomb-bound` tests.

### M10 -- Domain Libraries & Solvers (`relation`, `cube`, `finance`, `logic`, `sqlite`, `simplex`, `fd`, `bdd`, `ffi/*`)
- **Deliverables:**
  1. `lib/relation` & `lib/cube`: rewrite `OrdHash` over `BinaryFloat.realToBits`/`Fnv1a64`/`Random.hash`/`Word64.fromLargeInt` (`B39`), delete `cube_val.sml` duplicate hashing, wire `cube_val` onto `FormulaNumFmt`, fix `RelIo.fromCsvFileInfer` unbounded `TextIO.inputAll` (`B8`), fix `RelFmt`/`RelRepl` CJK width (`B26`) & share `DisplayWidth`-aware table/REPL formatter with `CubeFmt`/`CubeRepl`, unify `RelIvm`/`RelOltp` dynamic AVL, dedup 45+ ASCII/bracket & 150-LOC XML helpers in `lib/cube`, resolve `OrdHash.NaNKey` vs `Rel.NaNKey`, add `CubeFmt.toCsvStringWith`, `MdxParse` -> `SourcePos`, `RelIo` -> `CivilDate`, `RelWcoj` -> `BinarySearch`, `RelSqlite`/`CubeWriteback` -> `SqliteSql.quoteIdent`.
  2. `lib/finance`: fix `money.sml` rounding/overflow & `market.sml` `fmtDateIso` (`B28`), consolidate ~500 LOC of duplicated HW1F/schedule/barrier/validation/numeric helpers into `finance_util.sml` + `Special` + `Dist.pdf` + `Queue` + `Ascii`, update stale `README.md`.
  3. `lib/logic`: cap `Sat.parseDimacs` input bytes (`B15`), consolidate ~450 LOC of verbatim AC/C rewriting, extended-rule, budget, and map helpers into `logic_util.sml`, migrate `Mixfix`/`Fol` onto `SourcePos`, update stale `README.md`.
  4. `lib/sqlite`: adopt `Uri`, `SourcePos`, `FileIo`/`Binary`, UTF-8 `Glob`, dedup 8x `norm` / 4x `lockRank` / `toJsonVal` / `parseJsonPath`, add `SqliteSql.quoteIdent`, vectorize hot `List.nth` loops (`B55`), clean/dirty LRU eviction, fix `sqlite_btree_balance` `@ [x]` (`B54`).
  5. `lib/simplex`, `lib/fd`, `lib/bdd`, `lib/ffi/*`: fix `float_simplex.sml` `NaN` corruption (`B27`) & add resource budgets to `Simplex.{bbInf,project}` / `FdSolver` (`B15`), `DynArray`/`Queue` cleanup, `ForeignModel` unified error + opaque `:>` sealing consistency.
- **Verification Gate:** `make test-lib` (`relation`, `cube`, `finance`, `logic`, `sqlite`, `bdd`, `fd`, `simplex`, `ffi/*`), `repl/default` (`library_csv`, `library_relation`, `library_cube`, `library_realinf`), `bin/rune-external` (`relconf`, `cubeconf`, `sqliteconf`, `financeconf`, `logicconf`).

### M11 -- `tools/` Consolidation & `tests/runner/` Massive Deduplication
- **Deliverables:**
  1. `tools/builder`: adopt already-linked `ListSort`, `FileIo`, `Binary`, `Json`, plus 2-file zero-dep `lib/checksum/crc32{,_sig}.sml` in `tools/builder/{common,archive,gmp-config}.sml` (keeping `BUILDER_LIB_SRCS`, `tools/builder/native.mlb`, and `tools/builder/package-runtime.sml` 100% synced and stage-0/Poly/ML/MLton clean).
  2. `tools/{measure,generate,airgap,lsp}`: deduplicate `measure/common.sml`, `generate/{toposort,text,hs2010,fixtures}.sml`, `airgap/kit.sml`, extract `tools/lsp/common.sml` (across 7 drivers), extract `scripts/eval-delta.py` replacing `Makefile:1014-1023` & `1072-1081`.
  3. `tests/runner/` & `lib/test/runner`:
     - Move `tests/runner/sh.sml` to position 1 in `RUNNER_SRCS` (`Makefile:2839`) and link `--library collections --library checksum --library io --library unicode` into `bin/rune-test.rbc`, eliminating 6 local sorts, 7 `trim`s, 2 `fnv1a`s, 1 `glob`, and 4 `read`/`write`/`exists` duplicates.
     - Collapse 48 copy-pasted bomb/stream functions in `tests/runner/tools.sml` (955 -> ~75 LOC).
     - Extract `tests/runner/confharness.sml` across all 54 `*conf.sml` runners (~4,000-7,600 LOC saved, keeping unified `bin/rune-external.rbc`), plus `tests/runner/bombharness.sml` and `tests/runner/streambound.sml` across the 48 bound runners.
     - Migrate `lib/test/runner` non-atomic `TextIO` writes to `FileIo` and fix `cli.sml:591`/`components.sml:49` O(N^2) `@` (`B58`).
- **Verification Gate:** `make -j 8 bin/rune-build bin/rune-test bin/rune-external bin/rune-generate`, `make test-lib`, `buildchecks` + `runner/*` suites, self-contained `bin/rune-external` suites.

### M12 -- 16 Canonical Areas, 10 Tier-A Promotions, `REPL_LIBS`, ASCII Hygiene & 5 Permanent Automated Guards
- **Deliverables:**
  1. Normalize `docs/lib/README.md`, `Makefile` `DOCS_OVERVIEW`, `lib/*/README.md`, and `*_sig.sml` to the **16 canonical areas** (`Compiler and languages`, `csv` -> `Data formats`, missing `language/*` + `compiler` headers, fix `cl_eval_bridge*`).
  2. Add all **10 promoted Tier-A libraries** (`encoding`, `entities` direct test, `csv`, `rational`, `bdd`, `fd`, `simplex`, `ffi/win32/{model,mock}`, `sexpr`) to `tests/runner/libhosts.sml`, reconcile `AGENTS.md` `RuneOnly`, and sync `Makefile` `REPL_LIBS` with all user & split sub-libraries.
  3. Clean all **35 non-ASCII `.sml` files** across `lib/language/*`, `src/`, and `tests/runner/` to pure ASCII.
  4. Implement all **5 permanent automated hygiene guards** (`D11`) in `tests/runner/buildchecks.sml` and `make check-docs` (module-position dead-`requires`, 0 non-ASCII `.sml`, 0 untyped 31-bit `Word >= 0x80000000`, `package-runtime.sml` == `BUILDER_LIB_SRCS` == `native.mlb`, 0 unsealed/stray `library.build` + 0 cross-lib symbol collisions + 16-area `Area:` enforcement).
- **Verification Gate:** `make plans && make gen`, `make -j 8 docs && make check-docs`, `./bin/rune-test run --no-build --tier docs-consistency`, `buildchecks` (all 5 new guards PASS), `make test-lib-hosts` (all 6 hosts PASS across all 38 Tier-A libraries).

### M13 -- New 16 MiB DoS Bomb Proofs, Performance Audit & Final Repo-Wide Closure Gate
- **Deliverables:**
  1. Add permanent 16 MiB capped-heap `@bomb-bound` regression tests for every newly discovered DoS vector (`Predictor`, `Ccitt`, `Bcj2`, `OpcCfb`, `Formula`, `Png`/`Jpeg`/`Tiff`/`Wav`/`Flac` `FileIo.readBytesBounded`, `HttpClient` CONNECT, `ClFasl`, `RelIo` CSV, `Sat.parseDimacs`, `Simplex`).
  2. Run the complete closure gate across the entire repository:
     - `make plans && make gen`
     - `make check-codecs`
     - `make bootstrap && make check-reproducible`
     - `make perf-check` (`<= 1.05x` baseline on instructions, bytes, objects)
     - `-O2 bin/runevm --count` library benchmarks (`<= 1.05x` baseline on instructions and bytes)
     - `RUNE_LINT=2 bin/rune --library <lib> --basis-check` (`0` warnings across all real libraries)
     - `make -j 8 docs && make check-docs` and `./bin/rune-test run --no-build --tier docs-consistency`
     - `make test-lib` (incl. all `@bomb-bound` and `@stream-bound` jobs)
     - `make test-lib-hosts` (6 SML hosts across all Tier-A libraries)
     - `make check-hosts` (6 SML hosts building `rune`, `runeopt`, `runeisa`, `runeffi`)
     - `make test-rprolog`, `make test-rscheme`, `make test-rlisp`, `make rhc quick`, `make test-kernel`
     - `./bin/rune-test run --no-build 'repl/default' 'repl/off'`
     - `./bin/rune-test run --no-build cross/@examples scenarios/install/rbc`
     - Self-contained `bin/rune-external` conformance suites (`0` failures)
     - Verify [docs/lib/basis/types.md](../../lib/basis/types.md) shows **0** "abstract in the specification" leaks.
  3. Record `## Outcome` below with verified before/after LOC, performance ratios, bug count, and gate outputs.

---

## Outcome

Completed milestones `M1` through `M13` across `/home/ruud/.gemini/antigravity/worktrees/rune/create_libraries_branch` (`libraries` branch, base `fa612dab0e`):

### Architectural, Bug-Fix & Hygiene Totals
- **Scope (`D1`)**: Executed across all `127` original + `3` newly extracted Tier-A libraries (`lib/sexpr`, `lib/mathml/draw`, `lib/mathml/eval`; `130` real non-generated libraries total), `lib/compiler/`, all 6 `lib/language/*` trees (`c`, `cpp`, `haskell`, `prolog`, `scheme`, `lisp`), `src/`, `tools/`, and `tests/runner/`.
- **Decisions (`D1`-`D11`) & Bugs (`B1`-`B58`)**: Implemented all 11 approved architectural decisions and resolved all 58 cataloged bugs, plus post-audit Gate 2 fixes (`Ccitt` `maxRowBytes`, `Flac` `OggError` & `maxDataBytes`, `HttpClient` CONNECT control-char/empty-host rejection, `Formula` `safeTrunc`/`safeFloor`, `Tiff` `FileTooLarge` wrapping, `Wav` `writeFile`/`writeAtomic` float preservation, `RelFmt` doc example alignment, `Sexpr.parseSpannedWith` monotonic O(N) `makePos`, `ScmCoreText` `Sexpr.parseWith` migration & `ScmToMid` `contFree` import deduplication, `tests/runner/mdconf.sml` `ConfHarness.withTempDir`, and `tests/runner/libhosts.sml` / `tests/lib/deviations.txt` `smlnj32` `HOST-FLAKY` handling).
- **Sealing, Signatures & Packaging (`D3`, `D7`, `D8`, `D9`, `D10`)**:
  - `lib/basis/pack_real32.sml` fixed for 31-bit platforms (`B40`) and `docs/lib/basis/types.md` opaque sealing leaks reduced from `3` to **`0`** (`**abstract in the specification** (0)`).
  - Implemented all `17` M0-verified public signatures (`SEXPR`, `LINE_TABLE`, `SEEDED_HASH`, `CSV_CONFIG`, `CSV_POS`, `CSV_STREAM`, `FORMULA_NUM_FMT`, `MATHML_DRAW`, `MATHML_LAYOUT`, `MATHML_EVAL`, `STAMP_TABLE`, `MID_SUPPORT`, `MID_BUILDER`, `SECTIONED_STORE`, `RLB1`, `CONF_HARNESS`, `BOMB_HARNESS`) and split all `23` `lib/language/scheme` inline signatures into `*_sig.sml` + `*.sml`.
  - Pruned all `13` dead `requires`, empty `lib/geom2d` `requires end`, and `14` dead `libraries` entries; regenerated the 5 committed FFI library sets; extracted shared `lib/compiler/mid_lang.build` (`MidSupport`, `MidBuilder`, `SectionedStoreFn`), `src/repl/common/repl_common.build` (`rune-repl.build`), `tools/lsp/common.sml`, `scripts/eval-delta.py`, `ConfHarness`, `BombHarness`, and `StreamBound`; split `lib/mathml/draw` and `lib/mathml/eval`; and upgraded `TomlCursor`, `YamlCursor`, `IniCursor`, `SgmlCursor`, and `Asn1SchemaCursor` to O(1) Huet CST zippers.
- **Tier-A Promotions, Docs & Permanent Guards (`D11`)**:
  - Promoted `10` libraries to 6-host Tier-A coverage (`tests/runner/libhosts.sml`) and normalized all `lib/*/README.md` + `docs/lib/README.md` + `Makefile` `DOCS_OVERVIEW` to the 16 canonical areas (`0` non-ASCII `.sml` across `lib/language/*`, `src/`, `tools/`, `tests/runner/`).
  - Installed all `5` permanent automated hygiene guards in `tests/runner/buildchecks.sml` and `make check-docs` (`low-level/hygiene-*` all PASS).
- **Scale & Churn vs `fa612dab0e`**: `2,307` files changed (`+62,250 / -54,475`), including `1,417` `.sml`/`.sig`/`.build` files (`+49,184 / -47,495`, net `+1,689` lines inclusive of new `lib/sexpr`, `lib/mathml/{draw,eval}`, `LINE_TABLE`, `FORMULA_NUM_FMT`, 5 Huet cursors, 23 split `*_sig.sml` files, `@bomb-bound` proofs, and shared harnesses).

### Final Gate 1 & Gate 2 Verification Summary
- **Build, Codecs, Bootstrap & Sealing**:
  - `make -j 4 plans && make -j 4 gen && make -j 4 all check-tools rhc rprolog rscheme rlisp bin/rune-test bin/rune-external bin/rune-windows bin/rune-suite`: **PASS**
  - `make -j 4 check-codecs`: **PASS**
  - `make -j 2 bootstrap && ./bin/rune-test run -j 4 --no-build --tier check-reproducible`: **PASS 19 of 19** (`77.5 s` wall)
  - `docs/lib/basis/types.md`: **`0` leaks** (`**abstract in the specification** (0)`)
  - `make check-hosts` (full 6-host compiler sweep): **Deferred post-merge per user instruction** (all 6 SML host compiler builds `mlton`, `smlnj-legacy`, `smlnj32`, `smlnj-dev`, `polyml`, `mlkit` for `rune`, `runeopt`, `runeisa`, `runeffi` passed in `M3`).
- **Performance & Lints (`<= 1.05x` baseline)**:
  - `./bin/rune-test run -j 4 --no-build --tier perf-check`: **PASS 62 of 62** (`32.7 s` wall)
  - `-O2 bin/runevm --count` (`tests/out/perf/*.stderr`, 36 matched benchmarks vs pre-refactor baseline): max instruction ratio **`1.024x`** (`compile-funnest-unitswhole`; `bootstrap` **`1.022x`**), max byte ratio **`1.011x`** (`bootstrap`); allocations lower across nearly all benchmarks (`runedoc-page` **`0.982x`** bytes, `compile-sigs` **`0.976x`** bytes, `intinf_fact` **`0.100x`** insns).
  - `RUNE_LINT=2 --basis-check`: **129/129** non-basis libraries (`0` warnings/issues) + `./bin/rune-stack --basis-check` (`0` issues).
- **Docs, Languages, Libraries, Hosts, Bombs & External Oracles**:
  - `make -j 4 docs && make -j 4 check-docs-generated`: **PASS**; `--tier docs-consistency`: **PASS 12 of 12** (`47.7 s` wall); `documentation/faults` + `docs/figures`: **PASS 7 of 7** (`59.7 s` wall).
  - `--tier test-lib`: **PASS 1065 of 1065** (`1130.8 s` wall); settled `lib/sexpr/*`: **PASS 9 of 9** (`+` 109,006-byte UTF-8 16 MiB capped-heap probe PASS).
  - `--tier test-lib-hosts`: **649 jobs** (`643 PASS, 4 FLAKY, 1 SKIP, 1 FAIL` on `lib-hosts/smlnj32/ffi.model.generate` SML/NJ 32-bit `sig=11` crash); fixed in `tests/lib/deviations.txt` + `tests/runner/libhosts.sml`, rebuilt, and verified with `expectations/lib-deviations` + `host-adapter-checks` + `runner/{levels,components,shards,guards}` (**PASS 11 of 11**, `5.2 s` wall).
  - `--tier test-rprolog`: **PASS 24 of 24** (`72.0 s` wall); `--tier test-rscheme`: **PASS 93 of 93** (`734.2 s` wall); `--tier test-rlisp`: **PASS 120 of 120** (`1727.7 s` wall); `--tier test-rhc`: **PASS 314 of 314** (`369.8 s` wall); `--tier test-kernel`: **PASS 9 of 9** (`37.4 s` wall).
  - `repl/default`, `repl/off`, `cross/@examples`, `scenarios/install/rbc`: **PASS 9 of 9** (`217.3 s` wall).
  - `runner/{levels,components,shards,guards}`, `expectations/*`, `host-adapter-checks`, `low-level/*`, `*@bomb-bound`, `*@stream-bound`: **PASS 104 of 104** (`255.8 s` wall); `./bin/rune-test levels` (`11489.7 / 11500.0 s`, `0` problems), `components` (`134` components, `37462` paths, `78748` tests, `0` problems), `shards --level campaign --count 8` (`0.0%` over mean).
  - Self-contained `bin/rune-external` suites (`fontconf` through `flacconf`): **35 of 35 PASS** (`EXTERNAL_FAILED=0`).
  - **Gate 2 Review & Challenges**: All 4 cold-start Reviewer shards (`9b21c372`, `2d4d52a4`, `77dead7f`, `ae36599b`) and both Challenger shards (`8531db4d`, `4a920198`) signed off **PASS** on the settled tree.

---

## References

- [lib-refactor1.md](lib-refactor1.md), [lib-refactor2.md](lib-refactor2.md)
- [AGENTS.md](../../../AGENTS.md), [Makefile](../../../Makefile), [docs/build.md](../../build.md), [docs/building.md](../../building.md), [docs/doc-comments.md](../../doc-comments.md), [docs/testing.md](../../testing.md)
- [docs/lib/README.md](../../lib/README.md), [docs/lib/basis/types.md](../../lib/basis/types.md)
- [libhosts.sml](../../../tests/runner/libhosts.sml), [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), [tools.sml](../../../tests/runner/tools.sml), [buildchecks.sml](../../../tests/runner/buildchecks.sml)
