# Roadmap: Mathematics & Scientific Computing Library Refactor, Dependency Hygiene, API Unification & Repo-Wide Closure (`lib-refactor4`)

Since `lib-refactor3` ([lib-refactor3.md](lib-refactor3.md), completed 2026-12-19
across 130 libraries and 1.16M LOC), Rune's library tree has nearly doubled to
**204 real libraries** (plus 5 generated FFI binding sets) totaling **1,998,288
LOC across 3,575 `.sml` files in `lib/`**, plus **69,428 LOC in `src/`**,
**14,570 LOC in `tools/`**, and **154,911 LOC in `tests/runner/`** --
**4,207 `.sml` files / 2,237,197 LOC in total** (alongside 1,026 library test
files in `tests/lib/` and 261 example `.build` projects in `examples/`).

Most of that growth comes from **83 mathematics and scientific computing
libraries totaling 1,105,030 LOC** (more than half of `lib/`): the 13-library
`lib/math/*` algebraic/number-theory/arithmetic-geometry stack and
`lib/compat/pari*` ([pari.md](../math/pari.md)), `lib/tensor*`, `lib/sparse*`,
`lib/autograd`, `lib/fft*`, `lib/stats*`, `lib/units*`, `lib/nn*`, `lib/ml*`,
`lib/nlp*`, `lib/graph*`, `lib/graphviz`, `lib/dot*`, `lib/mesh*`, `lib/astro*`,
`lib/bio*`, `lib/chem*`, and `lib/gis*`. Because many of these stacks were
built in rapid parallel campaigns, a 6-shard global audit of commit
`28895405d5` (branch `scientific_math_library_refactor`) uncovered major
structural inversions, cross-domain duplications, API fragmentation, and live
hygiene regressions:

- **Severe dependency inversions & monolith coupling:**
  - `lib/math/float` requires `lib/tensor` solely for thin `LinAlg` wrappers,
    4 `Optimize.*Tensor` shims (used only by `ml` and `stats`), and 1
    Golub-Welsch `Lapack.eigh` call -- transitively dragging 27k LOC of
    `tensor` (`binary`, `rational`, `random`, `pretty`, `io`) into all **26**
    reverse dependents, including `audio` (2 `Special` calls), `formula`
    (`ooxml`/`odf`), `language/scheme`, `language/lisp`, `gis`, `mathml/eval`,
    `plot`, and `cube`.
  - `lib/graph` requires `tensor`, `sparse`, `simplex`, and `fd` (**11**
    transitive deps) for `GraphExact`, `GraphSparse`, and 2 spectral community
    functions that have **0 library callers** across all of `lib/`, dragging
    those stacks into `dot`, `logic`, `chem`, `bio/graph`, `gis/network`,
    `graphio`, and `mesh`.
  - `lib/tensor/io` bundles 0-caller `TensorBridge` alongside `TensorNpz` and
    `TensorSafetensors`, forcing `image`, `audio`, `relation` (and transitive
    `sqlite`), and `math/realinf` onto `ml/io`, `stats/io`, `nn/llm`,
    `nlp/speech`, and `sparse/io` (where `tensor/io` is completely dead!).
  - `lib/math/algebra` requires `io` solely for `MathData` (leaking `io` into
    all **13** pure-math libraries), and `lib/math/curve` requires `compress`
    solely for `.gz` `elldata` files with 5 hardcoded personal filesystem paths.
  - `lib/plot` bundles 0-caller `PlotCalendar`, dragging `lib/calendar` into
    all 8 plotting companions; `lib/graphio/viz` misplaces `toTikz`; `lib/dot`
    couples DOT syntax to `lib/graph` via 1 file (`DotGraph`); `lib/gis/network`
    pulls all 12 deps of `gis/io` solely for OSM/GPX adapters.
  - Four massive domain monoliths bundle I/O, static data, and specialized
    engines into their computational cores: `lib/astro` (**86.9k LOC**, 13
    deps: 42.8k static ephemeris tables + 12.9k I/O + 1-file `fft` pull-in),
    `lib/bio` (**51.7k LOC**, 13 deps: 29.5k I/O across 14 formats), `lib/chem`
    (**43.7k LOC**, 17 deps: 16.7k I/O), and `lib/nlp` (**38.9k LOC**, 56
    files: 8.9k tokenizers + 11.8k morphology/spellcheck).
- **~20,000-28,000 LOC of high-value removable duplication:**
  - **Duplicate statistics tiers & FFT:** `lib/math/stats` (`Dist`, `Stats`)
    vs `lib/stats` (`StatsDist`, making **0 calls** to `math/stats.Stats` while
    reimplementing quantiles 7x, Box-Muller 3x, GLM links 3x, B-splines 2x,
    `translateBoundary` 22x, and a private 361-LOC `stats_fft.sml` duplicating
    `lib/fft`).
  - **Duplicate exact linear algebra, Groebner & pure-math primitives:**
    0-caller `ExactLinAlg` in `lib/tensor` (1,419 LOC, reversed SNF order vs
    `IntMat.snf`), `GroebnerFn` + redundant `COEFF_FIELD` wrappers in
    `lib/logic` disconnected from `lib/math/poly.MPoly`, `lib/fft/Ntt`
    duplicating 340 LOC of `math/nt`, 4 copies of Miller-Rabin/BPSW + 3 copies
    of Pollard-rho inside `lib/math/algebra` alone, 5 copies of Tonelli-Shanks,
    5 copies of LLL (+ 0-caller `BallLinAlg.{lllReduce,pslq}`), and overlapping
    `BallCalc`/`BallAnalysis` inside `math/realinf`.
  - **Duplicate ML/NN/NLP/Speech stacks:** `NnTokenizer` (2,096 LOC)
    duplicating `lib/nlp` tokenizers (4 BPE merge loops, 3 Unigram Viterbi
    passes, 2 charmap decoders total) with live NFKC & HF pre-tokenizer bugs;
    `SpeechFeature` reimplementing ~1,100 LOC of FFT/STFT/ISTFT/Griffin-Lim/
    Mel/DCT/spectral flatness instead of `lib/fft`; `SpeechWhisper`
    reimplementing ~1,200 LOC of GGUF/GGML dequant (missing K-quants!) and
    Whisper Transformer instead of `nn`/`nn/llm`; `OnnxRuntime`/`LlmRuntime`/
    `SpeechWhisper` all bypassing `lib/nn` layers because `lib/nn` lacks pure
    tensor forward kernels (`NnOps`); `MlPersist`/`StatsPersist` copy-pasting
    ~400 LOC of 24-byte JSON+Safetensors container framing.
  - **Cross-cutting duplicated infrastructure:** **3** independent Protobuf
    wire codecs (~1,171 LOC across `nn/onnx`, `gis/io`, `nlp/sentence_piece`),
    **2** full SA-IS + Kasai LCP suffix arrays (`bio/bio_fm_index`,
    `nlp/nlp_trie`), **5** 3D KD-trees (`geom3d_spatial` private, `mesh_spatial`,
    3 in `astro`), **12** copy-pasted `Pretty.doc -> Compiler.pretty` REPL
    converters (4 with UTF-8 width bugs), **13+** copy-pasted `layoutText`
    helpers, **3** `legend_pos` enums, hand-rolled `Draw->Svg` emitters in
    `nlp/viz` and `bio/viz` duplicating `SvgDraw`, duplicate 2D label annealing
    (`GraphLabel`/`GeoLabel`), duplicate Matrix Market `.mtx` (`GraphStreamIo`/
    `SparseMtx`), and `astro`/`bio`/`chem`/`gis`/`fft`/`autograd`/`ml`
    reimplementing `Integrate.quad`, `Integrate.gaussLegendre`,
    `Integrate.gaussHermite`, `Optimize.brent`, `Special.{trigamma,besselIe}`,
    `CalAstro.deltaTSeconds`, `GraphPath.{dijkstra,astar}`,
    `MeshImplicit.marchingCubes`, and CODATA 2022 `PhysConst` (with live
    CODATA 2018 vs 2022 `bohrToAng` drift).
- **46 verified bugs, footguns & live CI/guard regressions (`B1`-`B46`):**
  - **3 `lib-refactor3` guard regressions resolved on `master` in PR #132 (`ffe97c5847`)**: `B1` (20 dead `requires` in `sparse*`/`stats*`/`ml/io`), `B2` (4 non-ASCII files), and `B3` (16 `Word31` violations in `lib/sparse/`) were fixed during the fast-forward from `28895405d5` to `ffe97c5847` (`268874d73b`, `9e63de5fd8`, `7e8477598c`, `624424c883`); `B4`-`B46` remain active and tracked below.
  - **Broken runner/Makefile wiring**: `ExternalMain.main` omits `chemconf`
    (`bin/rune-external chemconf` fails); `Makefile` `test-bio` and `test-nlp`
    pass `'examples/bio/*'` instead of `'lib/examples/bio/*'` (matching 0
    tests); `binfmtconf.sml` & `binfmt-bomb-bound.sml` completely bypass
    `ConfHarness`/`BombHarness`; 35-48 of 71 `*conf.sml` runners duplicate
    `--max-print`, `whichTool`, `runShellCapture`, and `approxAbs`/`approxRel`;
    16 hardcoded `/home/ruud/...` and `/tmp/opencode/...` paths exist in `lib/`,
    `tests/runner/`, and `tools/`.
  - **Live library correctness & safety bugs**: `TensorDtype.isExact` flags
    approximate `RealBall.t` as exact; `UnitAutograd` omits `hyperConst`/
    `hyperScale`/`hyperNeg`; `UnitTensor` flips arg order vs `Tensor`;
    `ChemQuantum.marchingCubes` multiplies `nx * ny * nz` in unchecked `int`;
    `GisLimits` caps `maxInputBytes` in 31-bit `int` and misreports negative
    values; `Ell`/`EllDb` check decompressed `.gz` size only *after*
    `Gzip.decompress`; `Protobuf` wire codecs overflow 31-bit `int` on legal
    field numbers `>= 2^27`; `NnTokenizer` hand-rolls a 40-entry NFKC subset
    and hardcodes `PreLlama3` for all HF `ByteLevel` tokenizers; `NlpSpan`
    silently discards its `string option` argument; `NlpStats` breaks on NUL
    bytes in bigrams; `SparseBackend` uses awkward double-option callbacks.
  - **Inconsistent API conventions, sub-library suffixes & Areas**: 15+
    incompatible `*Error` / `*Limits` / `*Pretty` / `*Repl` / `*Theme` /
    `toImage` shapes; `bio/rel` & `nlp/rel` vs `*/relation`; `chem/draw`
    orphaned in `Area: Graphics` away from `chem`; `lib/random` in `Area:
    Testing`; 32-library overloaded `Mathematics, time, and finance` area;
    `Machine learning, NLP, and vision` with no vision library; `libhosts.sml`
    testing 44 libraries when only **17** are required by the compiler/tools
    under the 2026-12-20 policy.

Written on 2026-12-24 in the `scientific_math_library_refactor` worktree on top
of commit `28895405d5` and fast-forwarded to `ffe97c5847` (`master` PR #132,
`ir-and-optimization-followup`, which resolved `B1`/`B2`/`B3` and updated
`lib/compiler` and `AGENTS.md`). All fifteen architectural decisions (`D1`-`D15`) were
reviewed and approved by the owner during the 2026-12-24 `/grill-me` design
interview. Backwards compatibility is no concern: every breaking move, split,
rename, or signature cleanup is applied cleanly with all callsites across
`lib/`, `src/`, `tools/`, `tests/`, and `examples/` updated in lockstep. All
**21** verbatim SML '97 signatures across **18** new/redesigned signature files
were verified before writing this document against the worktree compiler
(`RUNE_LINT=2 bin/rune --typecheck-only`: `0` errors, `0` warnings, `0`
non-ASCII bytes, `0` `_prim`) and `bin/runedoc --lint` (`0` diagnostics).

---

## Status & Milestone DAG (`M0`-`M12`)

| Milestone | Scope | Depends on | Status |
|---|---|---|---|
| **M0** | 6-shard 2.24M-LOC audit, `D1`-`D15` approval, 46-bug catalog (`B1`-`B46`), target acyclic library graph, 21 verbatim compiler- & `runedoc`-verified SML '97 signatures (`RUNE_LINT=2 --typecheck-only`, `runedoc --lint`), roadmap passes `docs-consistency` | `lib-refactor3` | **Done (2026-12-24)** |
| **M1** | Rebuild `bin/` at `ffe97c5847`, capture pre-refactor baselines (`make perf-check`, `-O2 --count`), and fix remaining immediate CI/build regressions (`chemconf` dispatch `B4`, `Makefile` `test-bio`/`test-nlp`/quotes `B5`, `components.tsv` `library_realinf` `B9`, `Geom2d` opaque `:>` & stale `nlp/viz` comment `B11`; verify `B1`-`B3` resolved in `ffe97c5847` stay green) | M0 | **Done (2026-12-25)** |
| **M2** | Five zero-`.plan`-churn cross-cutting foundations: `lib/protobuf` (`ProtoWire`), `lib/suffix` (`SuffixArray`), `lib/pretty/repl` (`PrettyRepl`), `Geom3dSpatial` (`KdTree`/`Octree`), and lean `lib/tensor/io` (`TensorNpy` moved from `lib/tensor`, `TensorNpz`, `TensorSafetensors`, `TensorBundle`, split 0-caller `TensorBridge`) | M1 | **Done (2026-12-25)** |
| **M3** | Core numerical/math decoupling: extract `lib/math/data` (remove `io` from `math/algebra`, `compress` from `math/curve`, 5 hardcoded `/home/ruud` paths, post-decomp `.gz` bomb); make `lib/math/float` zero-`tensor` (`Optimize.brentMin`, `Special.clgamma`, `Spline` B-spline/natural-cubic bases, pure tridiagonal Golub-Welsch, unified `MathError.Error`, retire `LinAlg`, move `det3x3`/`svd3x3` to `Geom3d`/`Lapack` and `TensorOptimize` to `lib/tensor`); delete 0-caller `ExactLinAlg` from `lib/tensor` & fix `TensorDtype.isExact` | M2 | **Done (2026-12-25)** |
| **M4** | Pure math (`lib/math/*`), `Groebner`, `Ntt` & `lib/logic` unification: move `GroebnerFn` -> `lib/math/poly` (unified with `MPoly`, drop `COEFF_FIELD` shims); move `fft/Ntt` -> `lib/math/poly` (deduping 340 LOC of NT); relocate `QuadForm` ball-LA -> `BallLinAlg`, `PolyCtx.fft` -> `math/realinf`, `PolyFactor.{contFrac*,bestAppr*}` -> `math/nt`/`math/realinf`, split `perm_sig.sml`; reconcile `BallCalc`/`BallAnalysis` & unify `math/realinf` onto `MathError.Error`; standardize leading curried `prec : int`; dedup 4x primality/3x rho in `math/algebra`, 5x Tonelli-Shanks, 5x LLL/PSLQ; update `lib/compat/pari*` | M3 | **Done (2026-12-25)** |
| **M5** | Statistics, FFT, Autograd & Sparse unification: replace `lib/math/stats` with zero-`tensor` `lib/stats/core` (`StatsError`, `StatsLimits`, `Dist`, `Stats` with `RealVector.vector vector` `covMatrix`); wire `lib/stats` onto `lib/fft` (delete 361-LOC `stats_fft.sml`) & dedup internal `lib/stats` (22x `translateBoundary`, 7x quantiles, 3x Box-Muller, 3x GLM links, 2x B-splines); clean `lib/fft` (`gaussLegendre`, `besselIe`, `chi2Quantile`, `Lapack.solve`, sorts, 5x `normalizeAxis`), `lib/autograd/dual.sml` (`trigamma`/`expit`/`log1pexp`), and `lib/sparse` (3x SplitMix64 -> `Random`, 6x sorts -> `ArraySort`, `SparseBackend` single-option) | M3, M4 | **Done (2026-12-25)** |
| **M6** | Graph, DOT, Mesh & Units decoupling: split `lib/graph/exact` (`simplex`, `fd`) & `lib/graph/sparse` (`tensor`, `sparse`, spectral) cutting core `lib/graph` to 2 deps (`collections`, `random`) + direct `GraphCsr` centrality; split `lib/dot/graph` off `lib/dot`; split `lib/mesh/csg` (`rational`) & `lib/mesh/geom` (`tensor`, `sparse`, `graph`) off `lib/mesh` + rebase `MeshSpatial` onto `Geom3dSpatial` + dedup `mesh/io` `sandboxDirResolver` + split `MeshLimits`; fix `UnitAutograd` (`hyperConst`/`gradTensor`), `UnitTensor` arg order & drop `math/float`, align `GradLapack` options with `Lapack` | M2, M3, M5 | **Done (2026-12-25)** |
| **M7** | Visualization & Plotting unification: add `VizText` (`layoutText`/`drawText`, `legend_pos`, `image_options`) & `VizLabel` (unifying `GraphLabel`+`GeoLabel`) to `lib/viz`; move `PlotCalendar` -> `lib/calendar/plot`; move `toTikz` from `graphio/viz` -> `lib/graphviz`; rename `bio/viz` -> `bio/plot` & `nlp/viz` -> `nlp/draw` deleting hand-rolled SVG emitters; replace `astro/plot` `renderColorbar` with `VizLegend.buildColorbar`; drop redundant `FftPlot.{toDraw,toImage}`; unify all 17 `*Theme` types (`type t`, `base`/`plotTheme`, `withBase`), `toPanel`, and `toImage` | M5, M6 | **Done (2026-12-25)** |
| **M8** | ML, NN, NLP & Speech consolidation: extract `lib/nlp/tokenizers` (+ `TokenizerStream`, deduping 4x BPE / 3x Unigram / 2x charmap) & rebase `NnTokenizer` (fixing NFKC & HF `PreLlama3` bugs); extract `lib/nlp/morph`; wire `lib/nlp/speech` onto `lib/fft` (+ `Povey` window, deleting ~1,100 LOC DSP); split `SpeechWhisper` -> `lib/nn/whisper` over `nn` + `nn/llm` (gaining K-quants + `LlmKvCache`); factor pure tensor `NnOps` out of `lib/nn` shared by `NnLayer`, `OnnxRuntime`, `LlmRuntime`, `SpeechWhisper`; migrate `MlPersist`/`StatsPersist`/`NnCheckpoint` -> `TensorBundle`, `Onnx`/`SentencePiece` -> `ProtoWire`, `NlpTrie.SuffixArray` -> `SuffixArray`, `MlGp` -> `Integrate.gaussHermite`, `MlPreproc` -> `Spline.bsplineBasisAndDerivs`, `nlp/rel` -> `nlp/relation`; fix `NlpSpan` & `NlpStats` bugs | M2, M5, M7 | **Done (2026-12-26)** |
| **M9** | Domain Sciences splitting & consolidation: split `astro/{io,ephem,healpix}`, `bio/io` (+ `bio/relation`), `chem/io`, `gis/network/io`; wire `astro` & `chem` onto `lib/units` `PhysConst` (CODATA 2022) & align WGS84/GRS80; replace `AstroConst` vec3/mat3 with `Geom3d`, 3x `astro` KD-trees with `Geom3dSpatial`, `AstroCosmo.adaptiveQuad` with `Integrate.quad`, `AstroOrbit.brentRoot` with `Optimize.brent`, `BioPhyloInfer.brentMinimize` with `Optimize.brentMin`, `AstroTime.deltaTSeconds` with `Calendar`/`CalAstro`, `BioFmIndex` SA-IS with `SuffixArray`, `GeoRoute` unrestricted Dijkstra/A* with `GraphPath`, `GisProtoWire` with `ProtoWire`, `ChemQuantum.marchingCubes` with triclinic-aware `MeshImplicit` (fixing `nx*ny*nz` overflow), `ChemReaction` RREF with `RatMat`; fix `GisLimits` & `ChemLimits.validate` | M2, M4, M5, M6, M7 | **Done (2026-12-26)** |
| **M10** | Cross-library API uniformity (`<Lib>Error`, `<Lib>Limits`, `<Lib>Backend`, `<Lib>Pretty`/`<Lib>Repl`): add `FinanceError`/`FinanceLimits`, `AstroLimits`, unify all refactored `*Error`/`*Limits`/`*Backend` signatures; migrate all 14 existing `*Repl` modules onto `PrettyRepl` (fixing 4 UTF-8 width bugs & 3 private `utf8Cols`); add REPL printers for `Rational`, core `lib/math/*`, `PariGen`, `Astro`, `Bio`, `Gis`, `Finance`, `Graph`; convert `External equivalents:` -> checked `Equivalents:` and ensure all new/refactored signatures document `Equivalents:` | M4, M5, M6, M7, M8, M9 | **Done (2026-12-26)** |
| **M11** | Repo-wide hygiene, `ConfHarness` v4, Area taxonomy & Tier-A alignment: upgrade `ConfHarness` & migrate `binfmtconf`, `binfmt-bomb-bound`, `mdconf`, `jsonconf`, and all 71 `*conf` runners; remove all hardcoded `/home/ruud` & `/tmp/opencode` paths; dedup `src/`/`tools/` `isDir`/`trim`/`mkdirs`/`rmTree`; reorganize `docs/lib/README.md`, `Makefile` `DOCS_OVERVIEW`, `lib/*/README.md`, `*_sig.sml` to canonical Areas + parent-area colocation (moving `chem/draw` -> `Science and engineering`, fixing 7 raw-path H1 titles & `# CSV`, refreshing stale READMEs); prune `tests/runner/libhosts.sml` to the 17 mandatory compiler-portable libraries & sync `AGENTS.md`, `Makefile` `REPL_LIBS`, `tools.sml` `replLibs` | M7, M8, M9, M10 | **Done (2026-12-26)** |
| **M12** | Permanent guards, 16 MiB `@bomb-bound` proofs & final repo-wide closure gate: tighten Guard 3 (`wideToks`) and install 5 new automated guards in `buildchecks.sml`; add 16 MiB `@bomb-bound` tests for `MathData` gzip, `ProtoWire`, `TensorBundle`, `ChemQuantum`, `GisLimits`; verify `<= 1.05x` perf, bootstrap/reproducibility, MLton + Poly/ML compiler builds & 17-lib `test-lib-hosts`, full `test-lib`, `docs-consistency`, `bin/rune-external`, and record `## Outcome` | M11 | **Done (2026-12-27)** |

---

## Codebase Inventory & 6-Shard Audit Methodology

Six read-only audit shards inspected every `.sml`, `.sig`, `.build`, and
`README.md` file across the entire repository at commit `28895405d5`:

| Tree | Libraries | `.sml` Files | SML LOC | Notes |
|---|---:|---:|---:|---|
| `lib/` -- Math & scientific focus (`math/*`, `compat/pari*`, `rational`, `random`, `tensor*`, `sparse*`, `autograd`, `fft*`, `stats*`, `ml*`, `nn*`, `nlp*`, `units*`, `graph*`, `graphviz`, `dot*`, `geom2d`, `geom3d`, `mesh*`, `plot`, `viz`, `astro*`, `bio*`, `chem*`, `gis*`, `logic`, `bdd`, `fd`, `simplex`, `finance`, `mathml*`) | 83 | 1,241 | 1,105,030 | Primary focus of `lib-refactor4`; over half of all `lib/` LOC |
| `lib/` -- All other real libraries (`basis`, foundations, formats, XML/Web, net/crypto, archives, audio, graphics, databases, `compiler`, `language/*`, `ffi/*`, `test/*`) | 121 | 2,334 | 893,258 | Audited for drift, non-scientific math coupling, and hygiene |
| `src/` (15 tool/driver/REPL trees) | -- | 169 | 69,428 | Clean on guards; minor `isDir`/`trim`/`mkdirs`/`rmTree` drift |
| `tools/` (11 tooling trees) | -- | 127 | 14,570 | 1 hardcoded `/home/ruud` path in `tools/measure/gc-eval.sml` |
| `tests/runner/` (test runner, 71 `*conf.sml`, 73 bound runners) | -- | 336 | 154,911 | Broken `chemconf` dispatch, `binfmtconf` bypass, 35-48x boilerplate |
| **Total Audited** | **204 real (+5 gen FFI)** | **4,207** | **2,237,197** | Plus **1,026** `tests/lib/*.sml` files and **261** `examples/**/*.build` |

---

## Architectural Decisions (`D1`-`D15`)

### D1 -- Full-Repository Scope & `lib-refactor3`-Grade Rigor
Every SML tree in the repository is in scope, with primary architectural focus
on the 83 mathematics and scientific computing libraries, while also repairing
all post-`lib-refactor3` drift across non-scientific `lib/*`, `src/`, `tools/`,
`Makefile`, and `tests/runner/`. Backwards compatibility is explicitly not a
goal: deprecated facades, legacy wrappers, and broken signatures are deleted or
rewritten cleanly and all callsites across `lib/`, `src/`, `tools/`, `tests/`,
and `examples/` are updated in lockstep. Every new or redesigned public
signature is compiler-verified (`RUNE_LINT=2 bin/rune --typecheck-only`) and
`runedoc --lint`-verified before execution.

### D2 -- Tiered Domain Namespaces, `compat/pari*` Isolation & 17-Library Tier-A Closure
- **Tiered namespace taxonomy:**
  - Keep `lib/math/*` strictly for pure and computational mathematics
    (`algebra`, `float`, `realinf`, `nt`, `poly`, `padic`, `linalg`, `nf`,
    `csa`, `curve`, `modform`, `lfun`, and new `data`).
  - Keep broad numerical, statistical, ML/NLP, geometry/graph, and domain
    science stacks at top level (`tensor*`, `sparse*`, `autograd`, `fft*`,
    `stats*`, `units*`, `ml*`, `nn*`, `nlp*`, `graph*`, `graphviz`, `dot*`,
    `graphio*`, `geom2d`, `geom3d`, `mesh*`, `viz`, `plot`, `astro*`, `bio*`,
    `chem*`, `gis*`, `rational`, `random`, `logic`, `bdd`, `fd`, `simplex`,
    `finance`).
  - Eliminate duplicate namespaces (`lib/math/stats` -> `lib/stats/core`).
- **Keep `lib/compat/pari` and `lib/compat/pari/plot` intact** as isolated
  shallow completeness facades (0 reverse deps enforced by
  `docs-compat-isolation`), updated in lockstep with `lib/math/*` changes.
- **Strict 17-library mandatory Tier-A compiler closure (2026-12-20 rule):**
  Computing the full transitive `requires` closure of `rune.build`,
  `runeisa.build`, `runeffi.build`, and `tools/builder/native.mlb` yields
  exactly **17 libraries** that must stay portable across Rune, MLton, and
  Poly/ML:
  `aarch64`, `binary`, `binfmt`, `checksum`, `collections`, `compiler`,
  `digest`, `ffi/model`, `io`, `json`, `language/c`, `link`, `native`,
  `pretty`, `source`, `unicode`, `x64`.
  Prune `tests/runner/libhosts.sml` down to this exact 17-library mandatory
  closure (saving substantial host-CI time while keeping all non-compiler
  libraries free to use Rune features cleanly without host workarounds), and
  update stale `AGENTS.md:318-320` to list all 17 accurately.

### D3 -- Decouple `lib/math/float` from `lib/tensor` & Retire `LinAlg`
- Remove `tensor` from `lib/math/float/library.build`: `lib/math/float`
  requires only `collections math/algebra` (using `annotate "demand"` so
  callers of `Complex`/`Special` only load `MathError`/`MathBudget` from
  `math/algebra` and zero `tensor`/`io`/`pretty`/`binary`).
- **Retire `LinAlg` (`lib/math/float/linalg{,_sig}.sml`)**: `LinAlg` is a thin
  duplicate facade over `Tensor`/`Blas`/`Lapack` (`toTensor`/`fromTensor` have
  0 callers in `lib/`). Move `det3x3` into `Geom3d` and `svd3x3` into `Lapack`
  (or `Geom3d`), and migrate the 9 active dense-matrix callers (`astro`, `bio`,
  `chem`, `finance`, `graphviz`, `mesh`, `units/tensor`, plus dead handlers in
  `stats`/`stats/plot`) to `Tensor`/`Blas`/`Lapack` directly. (With `Stats`
  `covMatrix` returning `RealVector.vector vector` in `D5`, `cube` drops
  `math/float` completely.)
- **Move `Optimize.*Tensor` (`lbfgsTensor`, `lbfgsBTensor`, `owlqnTensor`,
  `conjugateGradientTensor`) out of `lib/math/float` into `lib/tensor`
  (`TensorOptimize`)**: now 100% acyclic because `math/float` no longer depends
  on `tensor` (`tensor` may depend on zero-`tensor` `math/float`).
- **Replace `Integrate.gauss*` (`integrate.sml:560-564`) dense `Lapack.eigh`
  call** with a ~40-line pure-SML symmetric tridiagonal QL/QR eigensolver
  (Golub-Welsch Jacobi matrices are tridiagonal!).
- **Extend `lib/math/float` cleanly**: add `Optimize.brentMin` (Brent 1973
  Ch. 5 bounded 1D minimizer, replacing `BioPhyloInfer.brentMinimize`),
  `Special.clgamma` (complex Lanczos log-gamma, replacing `lib/fft/harmonic.sml:1353`),
  and B-spline / natural cubic regression basis evaluators in `Spline`
  (`clampedKnotVector`, `bsplineBasis`, `bsplineBasisAndDerivs`,
  `naturalCubicBasis`, unifying `MlPreproc`, `StatsFormula`, and `Gam`).
- Unify all `lib/math/float` exceptions (`Optimize.OptimizationError`,
  `Spline.SplineError`, ad-hoc `Domain`) onto `MathError.Error`.

### D4 -- Pure Math, Exact Linear Algebra, Groebner, NTT & `lib/math/data` Consolidation
- **Delete 0-caller `ExactLinAlg` (`lib/tensor/exact_linalg{,_sig}.sml`, 1,419
  LOC):** canonical exact dense linear algebra lives solely in
  `lib/math/linalg` (`IntMat`, `RatMat`, `MatCtx`, `MatFn`), eliminating
  duplicate Bareiss/HNF/SNF/RREF/Berkowitz code and the reversed SNF
  divisibility clash (`d_1 | ... | d_r` vs `d_{i+1} | d_i`). Fix
  `TensorDtype.isExact` (`tensor_dtype.sml:348`) by adding an explicit
  `exact : bool` field to boxed dtypes so approximate `RealBall.t`/`ComplexBall.t`
  are never treated as exact fields.
- **Move `GroebnerFn` from `lib/logic` into `lib/math/poly`:** retire the
  redundant `COEFF_FIELD`/`RatField`/`Gf2Field`/`PrimeFieldFn` wrappers in
  `lib/logic`, unify `GroebnerFn` directly over `MPoly.mono`, `MPoly.mpoly`,
  `MathAlg.FIELD`, `RingCtx.field_ctx`, `MathError.Error`, and `MathBudget.t`.
  (`lib/logic` drops `math/algebra` and `rational` from its `requires`.)
- **Extract `lib/math/data` (`MathData` + all PARI external table loaders):**
  move `math_data{,_sig}.sml` out of `lib/math/algebra` and consolidate all
  `.gz`/plain-text loaders for `elldata`, `seadata`, `galdata`, `galpol`,
  `nflistdata`, `nftables` into `lib/math/data` (`requires binary io compress
  unicode rational math/algebra`). Core `lib/math/{poly,nf,curve}` accept pure
  parsed table values / lookup hooks, removing `io` from `math/algebra` (13
  rdeps!) and `compress` from `math/curve`, deleting all **5** hardcoded
  `"/home/ruud/math/pari/pari-2.19.1/data"` paths, and replacing `Ell`/`EllDb`'s
  post-decompression size check with pre-allocation `Gzip.decompressWith
  {maxOutput = SOME ...}` bounds.
- **Move `Ntt` out of `lib/fft` into `lib/math/poly`** (0 callers outside
  `fft`): rewire `Ntt` onto `Prime.isPrime`, `FactorInt.factor`, and
  `ZnStar.primRoot` from `lib/math/nt`, deleting ~340 LOC of duplicated number
  theory and keeping `lib/fft` purely floating-point harmonic/spectral analysis.
- **Relocate misplaced `lib/math/*` modules and deduplicate internals:**
  - Move `QuadForm.{cholesky, jacobi, matQr, matHouseholder, matEigen, normL2,
    normLp}` (`lib/math/linalg/quad_form.sml`) into `BallLinAlg`
    (`lib/math/realinf`).
  - Move `PolyCtx.{fft, fftInv}` (`lib/math/poly/poly.sml:1278`) into
    `lib/math/realinf` (complex-ball FFT).
  - Move `PolyFactor.{contFracRat, contFracBall, contFracPnqn, bestAppr,
    bestApprPade}` (`lib/math/poly/poly_factor.sml:2095+`) into
    `lib/math/realinf` / `lib/math/nt`.
  - Split `signature PERM` out of `lib/math/algebra/abelian_group_sig.sml:96`
    into `lib/math/algebra/perm_sig.sml`.
  - Reconcile `BallCalc` vs `BallAnalysis` inside `lib/math/realinf`
    (deduplicating quadrature/Euler-Maclaurin/root-finding and unifying
    `BigFloat.BudgetError`, `BallLinAlg.LinAlgError`, `RealInf.PrecisionLimit`
    onto `MathError.Error`).
  - Deduplicate the **4** copies of `smallPrimes` + Miller-Rabin/BPSW and **3**
    copies of `pollardRho` inside `lib/math/algebra` (`math_alg`, `zn`,
    `finite_field`, `abelian_group`) into one shared internal helper; expose
    one canonical Tonelli-Shanks `sqrtMod` in `math/nt` (replacing 4 private
    copies in `prime`, `factor_int`, `qfb`, `quad_form`); retire 0-caller
    `BallLinAlg.{lllReduce, pslq}` and share one LLL core across `lattice`,
    `zn_star`, `poly_factor`, `special_poly` (keeping Simon's indefinite LLL in
    `quad_form`); share root isolation/polishing between `PolyFactor` and
    `BallCalc`.

### D5 -- Statistics Unification (`lib/stats/core` + `lib/stats` over `lib/fft`)
- Replace `lib/math/stats` with lightweight **`lib/stats/core`** (`requires
  collections random math/float` -- zero `tensor`, zero `sparse`, zero
  `autograd`), exporting `StatsError`, `StatsLimits`, `Dist`, and descriptive
  `Stats` (with `covMatrix` / `corMatrix` returning `RealVector.vector vector`
  instead of `LinAlg.mat`, freeing `cube`, `formula`, `ooxml`, `odf`,
  `finance`, `plot`, and `bio` from `tensor`).
- Layer full inferential/Bayesian **`lib/stats`** cleanly over `lib/stats/core`
  (single `StatsError.Error` across `Dist`, `Stats`, `StatsDist`, `Regression`,
  `Mcmc`, etc.) and add `lib/fft` to `lib/stats/library.build`:
  - Delete `lib/stats/stats_fft.sml` (361 LOC) and duplicate `periodogram`/
    `welchPsd`/window kernels in `time_series.sml`, delegating to `lib/fft`
    (`Fft`, `Spectral`, `SpectralWindow`).
  - Consolidate internal `lib/stats` boilerplate into `stats_internal.sml`:
    `translateBoundary` (22 copies), quantile/median/MAD helpers (7 copies, or
    delegate to `Stats.quantile`), Box-Muller `randnPair`/`randnVec` (3 copies),
    GLM `resolveLink`/`linkDeriv` (3 copies), QR least squares, and B-spline
    basis builders (2 copies -> `Spline.bsplineBasis` / `naturalCubicBasis`).
- Prune all 8 dead `requires` across `stats`, `stats/io`, `stats/plot`, and
  `stats/relation`, plus the 36 dead `LinAlg` exception handlers.

### D6 -- Five Cross-Cutting Zero-`.plan`-Churn Foundations
All five foundations are Rune-only (zero modifications to the 17-library
compiler closure or `rune.plan`/`runeisa.plan`/`runeffi.plan`):
1. **`lib/protobuf` (`ProtoWire`):** requires `binary io`; unifies
   `NnProtoWire` (648 LOC), `GisProtoWire` (363 LOC), and `SentencePiece`
   inline protobuf decoder (~160 LOC) with slice + `ByteSource` O(1)-memory
   streaming cursors, ZigZag `sint64`, packed readers, optional group skipping,
   and 31-bit-safe `IntInf.int` field tags/lengths (fixing `B18`).
2. **`lib/suffix` (`SuffixArray`):** requires `collections unicode`; unifies
   O(n) SA-IS + Kasai LCP + BWT/LF-invert shared by `BioFmIndex` and
   `NlpTrie.SuffixArray`.
3. **`lib/pretty/repl` (`PrettyRepl`):** requires `unicode pretty`; centralizes
   `Pretty.doc -> Compiler.pretty` conversion using `DisplayWidth.columns`,
   eliminating all 12 copy-pasted converters, 4 UTF-8 byte-width bugs, and 3
   private `utf8Cols` code-point counters without adding `Compiler` to Tier-A
   `lib/pretty`.
4. **`Geom3dSpatial` (`lib/geom3d`):** promote and export balanced 3D `kdtree`
   and adaptive 3D `octree` alongside `cell_grid`/`periodic_grid`, deduping
   `geom3d_spatial.sml`'s private KD-tree, `MeshSpatial` (13/14 functions are
   pure `Geom3d`), and `astro`'s 3 duplicate KD-trees (`AstroVo`, `AstroSolve`).
5. **Lean `lib/tensor/io` + `TensorBundle` + split `TensorBridge`:** move
   `TensorNpy` out of core `lib/tensor` into `lib/tensor/io` (so core
   `lib/tensor` drops `io`), add bomb-bounded `TensorBundle` (24-byte header +
   JCS JSON + `.safetensors`, deduping ~400 LOC of `MlPersist`/`StatsPersist`
   and unifying `NnCheckpoint`), keep `lib/tensor/io` strictly at `requires
   binary io zip json tensor`, and split 0-caller `TensorBridge` out into
   opt-in per-domain bridges (`tensor/image`, `tensor/audio`, `tensor/relation`,
   `tensor/realinf`) so `ml/io`, `stats/io`, `nn/llm`, and `nlp/speech` no
   longer transitively pull `image`, `audio`, `relation`/`sqlite`, or
   `math/realinf`.

### D7 -- Graph, DOT, Mesh & Plot Decoupling
- **Split `lib/graph`:** extract `lib/graph/exact` (`GraphExact`: `requires
  collections graph simplex fd`) and `lib/graph/sparse` (`GraphSparse` +
  spectral community/centrality: `requires collections random graph tensor
  sparse`, replacing `graph_community.sml:1487`'s inline `buildLaplacian` with
  `GraphSparse.laplacian`). Rewrite `GraphCentrality.{hits,
  eigenvectorCentrality}` directly over `GraphCsr.view` (no `SparseMat`
  round-trip). Core `lib/graph` drops from **6 direct / 11 transitive deps to
  2 (`collections`, `random`)**, enabling clean layering below `fd`, `simplex`,
  `sparse`, `dot`, `chem`, `bio/graph`, `gis/network`, and `mesh`.
- **Split `lib/dot/graph` (`DotGraph`)** off `lib/dot` so `lib/dot` has zero
  `graph` dependency (freeing `lib/logic` from `graph`).
- **Split `lib/mesh`:** extract `lib/mesh/csg` (`MeshCsg`: `requires
  collections rational geom2d geom3d mesh`) and `lib/mesh/geom` (`MeshRemesh`,
  `MeshDiffGeom`, `MeshParam`, `MeshPointCloud`: `requires collections random
  geom2d geom3d math/float tensor sparse graph mesh`). Core `lib/mesh` drops
  `rational`, `tensor`, `sparse`, `graph`, `source` (moving `MeshError.failAt`
  or `SourcePos` codec checks into `mesh/io` alongside `MeshLimits`'s buffer/
  Draco caps), `binary` (2 hashing lines in `mesh_opt.sml`), and `pretty`/
  `unicode` (moving `MeshRepl` to `pretty/repl`), shrinking to `collections`,
  `random`, `geom2d`, `geom3d`, `math/float`. Deduplicate `sandboxDirResolver`
  in `lib/mesh/io`.
- **Move `PlotCalendar` out of `lib/plot` into `lib/calendar/plot`** (dropping
  `calendar` from `lib/plot` and all 8 reverse dependents).
- **Move `toTikz` / `toTikzFromLayout` out of `lib/graphio/viz` into
  `lib/graphviz`** (`GraphVizTikz`).

### D8 -- ML, Neural Networks, NLP & Speech Consolidation
- **Extract `lib/nlp/tokenizers`** (`BpeTokenizer`, `Tokenizer`,
  `SentencePiece`, `Tiktoken`, plus new `TokenizerStream` for incremental
  UTF-8-safe streaming decode): consolidate the 4 BPE priority-queue loops, 3
  Unigram Viterbi passes, and 2 SentencePiece double-array charmap decoders;
  migrate `SentencePiece` onto `lib/protobuf` (`ProtoWire`). Rebase `lib/nn/llm`
  `NnTokenizer` onto `lib/nlp/tokenizers`, shrinking it from 2,096 LOC to a
  ~300-LOC GGUF-metadata + chat-template adapter and fixing both live bugs
  (`B20` hand-rolled 40-entry NFKC and `B21` hardcoded `PreLlama3`).
- **Extract `lib/nlp/morph`** (`Stemmer`, `Lemmatizer`, `Hunspell`,
  `Spellcheck` -- 11.8k LOC) off core `lib/nlp`.
- **Wire `lib/nlp/speech` onto `lib/fft`:** add `Povey` window to
  `SpectralWindow`; delegate `SpeechFeature`'s FFT/IFFT/RFFT/IRFFT/STFT/ISTFT/
  Griffin-Lim/Mel/DCT/deltas and `SpeechVad`'s spectral flatness to `lib/fft`
  (removing ~1,100 LOC duplicate DSP, fixing `griffinLim` per-iteration plan
  rebuild, and removing generic `SpeechFeature.{fft,ifft,rfft,irfft}`).
- **Split `SpeechWhisper` into `lib/nn/whisper`** (`requires collections binary
  io json audio tensor tensor/io nlp/tokenizers nlp/speech nn nn/llm`): reuse
  `Gguf` + `GgufQuant` (gaining full K-quant `Q4_K`/`Q5_K`/`Q6_K` support!) and
  `LlmKvCache` (keeping legacy `.bin` GGML reader alongside `Gguf`).
- **Factor pure tensor forward kernels `NnOps` (`lib/nn/nn_ops{,_sig}.sml`):**
  decouple forward kernels (`linear`, `conv1d`, `conv2d`, `layerNorm`,
  `rmsNorm`, `groupNorm`, `relu`, `gelu`, `silu`, `sigmoid`, `softmax`,
  `embedding`, `rotaryEmbedding`, `sinusoidalPosEmb`,
  `scaledDotProductAttention`) from `'a Autograd.var` and dispatch through
  `NnBackend`, so `NnLayer`/`Autograd`, `OnnxRuntime`, `LlmRuntime`, and
  `lib/nn/whisper` share one canonical kernel & accelerator layer.
- **Additional ML/NLP cleanups:** swap `MlGp.getGh15` to
  `Integrate.gaussHermite`, `MlPreproc` B-splines to `Spline`, `MlPersist`/
  `StatsPersist`/`NnCheckpoint` to `TensorBundle`, `Onnx` to `ProtoWire`,
  `NlpTrie.SuffixArray` to `SuffixArray`, `NlpStats.csr_matrix` to
  `SparseMat.f64` (or provide zero-copy conversion in a bridge if keeping
  `nlp` free of `sparse`), fix `NlpSpan.byteToSourcePos` discarding `string
  option` (`B24`), and fix `NlpStats.extractCollocations` NUL-byte splitting
  (`B25`).

### D9 -- Domain Science Monolith Splits & Algorithm Deduplication
Mirror the clean `gis`/`mesh` split pattern across `astro`, `bio`, and `chem`:
- **`lib/astro` split:**
  - `lib/astro` (core: `AstroError`, `AstroLimits`, `AstroConst`, `AstroTime`,
    `AstroFrame`, `AstroOrbit`, `Wcs`, `AstroMoc`, `AstroCosmo`, `AstroSpec`,
    `AstroPhot`, `AstroSolve` -- drops `io`, `compress`, `json`, `xml`,
    `pretty`, `fft`).
  - `lib/astro/io` (`FitsArray`, `FitsTable`, `Fits`, `FitsStream`, `AstroVo`,
    SPK/DE/IERS/TLE/OMM codecs).
  - `lib/astro/ephem` (`AstroEphem` + 42.8k LOC VSOP87/ELP2000/IAU2000A tables).
  - `lib/astro/healpix` (`Healpix` -- isolates `fft`).
  - Deduplications: replace `AstroConst` `vec3`/`mat3` with `Geom3d`,
    `AstroCosmo.adaptiveQuad` with `Integrate.quad`, `AstroOrbit.brentRoot`
    with `Optimize.brent`, `AstroTime.deltaTSeconds` with exposed
    `CalAstro.deltaTSeconds` from `lib/calendar`, 3 KD-trees (`AstroVo`,
    `AstroSolve`) with `Geom3dSpatial`, `AstroSolve.solve3x3` with `Geom3d`/
    `Lapack`, and `AstroPhot`/`FitsArray` descriptive stats with `lib/stats/core`.
- **`lib/bio` split:**
  - `lib/bio` (core: `BioError`, `BioLimits`, `BioCoord`, `BioSeq`,
    `BioInterval`, `BioMsa`, `BioAlign`, `BioFmIndex`, `BioHmm`, `BioPileup`,
    `BioPopGen`, `BioPhylo`, `BioPhyloInfer` -- drops `io`, `compress`,
    `checksum`, `digest`, `xml`, `json`, `pretty`).
  - `lib/bio/io` (14 formats + `BioBgzf`, `BioIndex`, `BioPhyloXml`,
    `BioPretty`, CRAM entropy codecs).
  - Deduplications: replace `BioFmIndex` SA-IS/LCP/BWT with `lib/suffix`,
    replace `BioPhyloInfer.brentMinimize` with `Optimize.brentMin`, and replace
    `BioPhyloInfer.det4x4` with `Lapack.det`.
- **`lib/chem` split:**
  - `lib/chem` (core: `ChemError`, `ChemLimits`, `ChemElement`, `ChemMol`,
    `ChemPerceive`, `ChemSmarts`, `ChemReaction`, `ChemStandardize`,
    `ChemFingerprint`, `ChemDescriptor`, `ChemCoord2d`, `ChemGeom3d`,
    `ChemForceField`, `ChemCrystal`, `ChemQuantum` core -- drops `io`,
    `compress`, `json`, `xml`, `binary`, `pretty`).
  - `lib/chem/io` (`ChemSmiles`, `ChemInchi`, `ChemMolFile`, `ChemCif`,
    `ChemBio`, `ChemQuantumIo` parsers, `ChemFormat`).
  - Deduplications: extend core `MeshImplicit.marchingCubes` with affine/
    triclinic voxel grid support so `ChemQuantum.marchingCubes` delegates to
    MC33 (fixing unchecked `nx * ny * nz` `int` overflow `B17` without pulling
    `tensor`/`sparse`/`rational` since core `lib/mesh` is now lean!); delegate
    `ChemReaction` exact rational stoichiometry RREF to `RatMat` (using
    `annotate "demand"` on `lib/math/linalg`).
- **`lib/gis` decoupling:**
  - Split `Osm`/`Gpx` adapters out of `lib/gis/network` into
    **`lib/gis/network/io`** so core `lib/gis/network` drops `gis/io` (12
    deps!); delegate unrestricted `GeoRoute` Dijkstra/A* to `GraphPath`;
    migrate `GisProtoWire` (`Osm`/`Mvt`) onto `lib/protobuf` (`ProtoWire`);
    fix `GisLimits` negative-cap check & 31-bit `maxInputBytes` (`B16`).

### D10 -- Physical Constants Single Source of Truth (`lib/units` `PhysConst`)
Make `lib/units` (`PhysConst`, NIST CODATA 2022 + IAU 2012/2015) the single
canonical source of physical constants across `lib/astro`, `lib/chem`, and
`lib/units`:
- Have `lib/astro` and `lib/chem` depend on lightweight core `lib/units` (zero
  `tensor`/graphics deps; both already share most of `units`'s `requires`),
  deriving all CODATA/IAU constants in `AstroConst`, `AstroCosmo`,
  `ChemQuantum`, and `ChemForceField` directly from `PhysConst` -- permanently
  eliminating the live CODATA 2018 vs 2022 `bohrToAng` drift (`B22`) and
  truncated `kBoltzmann` in `ChemForceField`.
- Include canonical WGS84 / GRS80 reference Earth ellipsoid constants in
  `PhysConst` (or align `AstroConst` and `Geodesy` via a single verified
  source) so `astro` and `gis` never drift without coupling `gis` to `astro`.

### D11 -- Standardized Sub-Library Suffixes & Visualization Unification
- **Uniform sub-library suffixes:**
  - Relational bridges: always **`*/relation`** (rename `bio/rel` ->
    `bio/relation`, `nlp/rel` -> `nlp/relation`; alongside `astro/relation`,
    `ml/relation`, `stats/relation`, `units/relation`).
  - Visual companions by semantic contract:
    - **`*/plot`** for chart/statistical `Plot.figure` / `VizFigure` bridges:
      `astro/plot`, `bio/plot` (renamed from `bio/viz`), `calendar/plot` (new),
      `fft/plot`, `ml/plot`, `sparse/plot`, `stats/plot`, `units/plot`,
      `compat/pari/plot`.
    - **`*/draw`** for vector/3D `Draw.scene` renderers: `chem/draw`,
      `mesh/draw`, `nlp/draw` (renamed from `nlp/viz`), `svg/draw`, `pdf/draw`,
      `mathml/draw`.
    - **`*/viz`** strictly for cartography & graph-layout diagram engines:
      `gis/viz`, `dot/viz`, `graphio/viz`.
- **Full `lib/viz` unification:**
  - Add **`VizText`** (`layoutText`, `drawText`, `haloNode`, canonical
    `legend_pos`, canonical `image_options`) and **`VizLabel`** (shared 2D
    greedy + simulated-annealing R-tree label placement unifying `GraphLabel`
    and `GeoLabel`) to `lib/viz`.
  - Replace all **13+** copy-pasted `layoutText` helpers, **3** `legend_pos`
    copies, and `astro/plot`'s `renderColorbar` (`VizLegend.buildColorbar`).
  - Delete hand-rolled `Draw->Svg` (`nlp/viz/nlp_viz_parse.sml:701-923`) and
    dual `SvgBuild` emitters (`bio/viz/bio_viz_{phylo,track}.sml`); `bio/plot`
    and `nlp/draw` stop at `Draw.scene`/`VizFigure.panel` like the other 13 viz
    libraries (dropping `svg` from their `requires` and delegating SVG export
    to `lib/svg/draw`).
  - Drop redundant 1-line `FftPlot.{toDraw,toImage}` wrappers.
  - Standardize every `*Theme` module on `type t`, `{base : VizTheme.t, ...}`
    (or `{plotTheme : PlotTheme.t, ...}` for `*/plot`) + `withBase`/
    `withPlotTheme` (fixing `BioVizTheme.theme`, `NlpVizTheme.theme`,
    `MeshDrawTheme.#viz`, and embedding `VizTheme.t` in `ChemDrawTheme`),
    add `toPanel` to `ChemDepict`/`ChemDraw3d`/`DotViz`, and standardize
    `toImage` onto `VizText.image_options`.

### D12 -- Canonical Rune Scientific Library API Convention
Enforce one uniform API contract across all refactored scientific libraries:
- **Errors (`<Lib>Error`):** dedicated `<Lib>Error` structure exporting
  `datatype error_code`, `type info = {code : error_code, message : string}`
  (plus optional `span`/`context` where parsing applies), `exception Error of
  info`, `codeToString`, `format`, and uncurried `fail : error_code * string ->
  'a`. Unify **all** `lib/math/*` libraries (including `math/float` and
  `math/realinf`) onto `MathError.Error`, replace `Money.FinanceError of string`
  with `FinanceError`, and normalize `SparseError` (`codeName` -> `codeToString`,
  curried `fail` -> tupled `fail`) and `AstroError` (add `fail`).
- **Limits (`<Lib>Limits`):** dedicated `<Lib>Limits` structure (or
  `MathBudget` for `lib/math/*`) exporting `type t`, `default`, `strict`,
  `unlimited`, and `validate : t -> unit`, using `IntInf.int` for all byte
  caps (`maxBytes`/`maxInputBytes`). Split `AstroLimits`, `StatsLimits`,
  `TensorLimits`, `SparseLimits`, `FftLimits`, `MlLimits`, `FinanceLimits`,
  `SpeechLimits`; add missing `validate` to `ChemLimits` and `MeshLimits`; fix
  `GisLimits` negative-value handling and 31-bit byte cap.
- **Backends (`<Lib>Backend`):** uniform `pureBackend`, `currentBackend`,
  `registerBackend`, `withBackend` with single-option `(... -> 'r option)`
  callbacks (removing `SparseBackend`'s double-option `(... -> 'r option)
  option` and folding `SpeechWhisper`/`SpeechTts` ad-hoc list-ref backends into
  the standard hook protocol).
- **Pretty & REPL (`<Lib>Pretty` + `<Lib>Repl`):** uniform `print_options` +
  `defaultOptions` in `<Lib>Pretty`, and `replOptions`, `setPrintOptions`,
  `getPrintOptions`, `installPrinters` in `<Lib>Repl` backed by
  `lib/pretty/repl` (`PrettyRepl`, fixing all 4 UTF-8 display-width bugs and 3
  private `utf8Cols` helpers). Add REPL pretty-printers for `Rational`, core
  `lib/math/*` opaque types (`IntPoly`, `RatPoly`, `IntMat`, `RatMat`, `Zn`,
  `FiniteField`, `Padic`), `PariGen`, `Astro`, `Bio`, `Gis`, `Finance`, and
  `Graph`.
- **Signature bug fixes:** add missing `hyperConst`/`hyperScale`/`hyperNeg` and
  hide `Autograd.tape` in `UnitAutograd`; align `UnitTensor.{reshape, slice,
  norm}` argument order with `Tensor` and drop `math/float` from `units/tensor`;
  align `GradLapack.{solveTriangular, svd, cholesky}` options with `Lapack`
  algebraic datatypes (`uplo`, `Blas.trans`, `svd_mode`).

### D13 -- `lib/math/*` Calling Conventions & `Equivalents:` Coverage
- Standardize working precision `prec : int` as the **leading curried
  argument** (`int -> ...`) uniformly across `RealBall`, `ComplexBall`,
  `BallSeries`, `BallLinAlg`, `SpecialBall`, `BallCalc`, `BallAnalysis`,
  `LSeries`, `Lattice`, and `QuadForm` (fixing the mixed curried vs record
  `{prec}` split inside `Lattice` and `BallCalc`, while keeping `BigFloat`'s
  explicit `(prec, rounding)` pair).
- Document and maintain the clean two-family context convention: **curried
  `ctx -> ...`** for first-class runtime algebraic dictionaries (`RingCtx`,
  `PolyCtx`, `MPoly`, `RatFunc`, `PowerSeries`, `MatCtx`, `Pari`, `PariPlot`),
  and **tupled `(domain, x, y)`** for concrete parent-handle structures (`Zn`,
  `FiniteField`, `Padic`, `AbelianGroup`, `AssocAlg`, `CsAlg`, `Nf`, `Ideal`,
  `Bnf`, `Ell`). Fill missing `MatCtx.subMat` for parity with `IntMat`/`RatMat`.
- Convert all non-standard `External equivalents:` comments (`lib/tensor/*`,
  `lib/math/float/linalg_sig.sml`, `lib/nn/*`) to `runedoc`'s checked
  `Equivalents:` reserved paragraph, and require `Equivalents:` on every new or
  refactored signature in `lib-refactor4`.

### D14 -- Canonical `docs/lib/README.md` Area Taxonomy & Parent-Area Colocation
Split the overloaded 32-library `Mathematics, time, and finance` area, fix
misclassifications, and enforce a mechanical **parent-area colocation rule**
(every `lib/<parent>/<sublib>` companion lives in its parent's Area):
1. **`Mathematics`** -- `rational`, `random` (moved from `Testing`), all 13
   `math/*` libraries (`algebra`, `data`, `float`, `realinf`, `nt`, `poly`,
   `padic`, `linalg`, `nf`, `csa`, `curve`, `modform`, `lfun`), `compat/pari`,
   `compat/pari/plot`, `graph`, `graph/exact`, `graph/sparse`.
2. **`Numerical computing and statistics`** -- `tensor`, `tensor/io` (+
   per-domain bridges), `sparse`, `sparse/io`, `sparse/plot`, `autograd`,
   `fft`, `fft/autograd`, `fft/plot`, `stats/core`, `stats`, `stats/io`,
   `stats/plot`, `stats/relation`.
3. **`Time and finance`** -- `calendar`, `calendar/plot`, `finance`.
4. **`Machine learning and NLP`** (renamed from `Machine learning, NLP, and
   vision`) -- `ml`, `ml/io`, `ml/plot`, `ml/relation`, `nn`, `nn/onnx`,
   `nn/llm`, `nn/whisper`, `nlp`, `nlp/tokenizers`, `nlp/morph`, `nlp/speech`,
   `nlp/draw`, `nlp/relation`.
5. **`Science and engineering`** -- `astro`, `astro/io`, `astro/ephem`,
   `astro/healpix`, `astro/plot`, `astro/relation`, `bio`, `bio/io`,
   `bio/graph`, `bio/plot`, `bio/relation`, `chem`, `chem/io`, **`chem/draw`**
   (moved from `Graphics`!), `units`, `units/tensor`, `units/realinf`,
   `units/relation`, `units/plot`.
6. **`Geospatial and GIS`** -- `gis`, `gis/io`, `gis/sqlite`, `gis/raster`,
   `gis/viz`, `gis/geoip`, `gis/network`, `gis/network/io`.
7. **`Data formats`** -- gains `protobuf` (and `dot/graph` stays beside `dot`
   in `Data formats`).
8. **`Data structures, binary, and I/O`** -- gains `suffix` (`SuffixArray`).
9. **`Text and terminals`** -- gains `pretty/repl`.
10. **`Graphics`** -- retains `color`, `geom2d`, `geom3d`, `svg*`, `icc`,
    `exif`, `image`, `png`, `jpeg`, `tiff`, `opentype`, `font`, `draw`, `pdf*`,
    `viz`, `plot`, `graphviz`, `dot/viz`, `graphio/viz`, `mesh`, `mesh/csg`,
    `mesh/geom`, `mesh/io`, `mesh/draw`.
- Fix all **7** raw-path H1 titles (`lib/binfmt/obj`, `lib/json/path`,
  `lib/markdown/frontmatter`, `lib/odf/package`, `lib/pdf/draw`, `lib/pdf/xmp`,
  `lib/svg/draw`) and `lib/csv/README.md` (`# Csv` -> `# CSV`), and refresh the
  6 stale READMEs (`nn*`, `ml`, `nlp*`, `math/algebra`, `math/realinf`).

### D15 -- Repo-Wide Hygiene, `ConfHarness` v4, Tier-A Pruning & 5 New Permanent Guards
- **Fix all live regressions immediately (`M1`):** add missing `chemconf` arm
  to `ExternalMain.main` (`tests/runner/external-main.sml:99-175`); fix
  `Makefile:3669,3673` (`lib/examples/{bio,nlp}/*`) and `Makefile:3679` stray
  quotes; prune all 20 dead `requires`, fix 4 non-ASCII files, and fix all 16
  `Word31` violations in `lib/sparse/`; add `library_realinf*` lines to
  `tests/runner/components.tsv`; seal `Geom2d` with `:>`; fix stale `nlp/viz`
  comments.
- **Upgrade `ConfHarness` & eliminate runner duplication (`M11`):** add
  `parseCliWith {defaultMaxPrint}`, `withWorkDir`, `whichTool`,
  `runShellCapture`, `parseReal`, `approxAbs`, `approxRel` to `ConfHarness`;
  migrate `binfmtconf.sml` (427 LOC), `binfmt-bomb-bound.sml` (82 LOC),
  `mdconf.sml`, `jsonconf.sml`, and the 35-48 copy-pasted boilerplate blocks
  across all 71 `*conf.sml` runners; delete all 16 hardcoded `/home/ruud/...`
  and `/tmp/opencode/...` paths; dedup `src/`/`tools/` `isDir`/`trim`/`mkdirs`/
  `rmTree` onto `FileIo`/`Ascii`.
- **Tighten existing Guard 3 & add 5 new permanent guards (`M12`):**
  - Tighten Guard 3 (`hygiene-word31`, `buildchecks.sml:1082`): narrow
    `wideToks` (removing overly broad `"status"`, `"value"`, `"position"`,
    `"context"`) using explicit `Word32`/`Word64` type context so regressions
    cannot hide.
  - **Guard 6 (`hygiene-no-host-paths`):** `0` hardcoded personal or temporary
    host paths (`/home/`, `/Users/`, `/tmp/opencode/`) anywhere in `lib/`,
    `src/`, `tools/`, or `tests/runner/`.
  - **Guard 7 (`hygiene-external-dispatch`):** exact 1:1 parity between
    `Makefile` `EXTERNAL_SRCS` `*conf.sml` modules, `ExternalMain.main`
    dispatch arms, and `Makefile` `*conf` targets (prevents another `chemconf`
    omission).
  - **Guard 8 (`hygiene-area-colocation`):** every `lib/<parent>/<sublib>`
    matches its parent's `Area:` (except an explicit documented allowlist for
    cross-area protocol/viz adapters like `midi/net`, `rdf/sqlite`, `dot/viz`,
    `graphio/viz`).
  - **Guard 9 (`hygiene-lib-registries`):** exact parity across on-disk
    `lib/**/library.build`, `Makefile` `DOCS_OVERVIEW`, `Makefile` `REPL_LIBS`,
    `tests/runner/tools.sml` `replLibs`, and `tests/runner/components.tsv`.
  - **Guard 10 (`hygiene-equivalents-tag`):** `0` occurrences of non-standard
    `External equivalents:` in `lib/**` doc comments (must use checked
    `Equivalents:`). *(Note: `lib/compat/*` reverse-dep isolation is already
    mechanically enforced by `docs-compat-isolation` in
    `tests/runner/docchecks.sml:488`.)*

### Explicit Good-Taste Non-Goals
1. **Do NOT couple `lib/crypto` to `lib/math/*`:** `lib/crypto/bigint_crypto.sml`
   keeps a minimal TCB (`requires binary digest`) for `tls`/`quic`/`http`/`pki`/
   `zip`; keep its modular arithmetic and fixed curves isolated from `math/nt`
   and `math/curve`.
2. **Do NOT force `lib/jpeg` (8x8 FDCT/IDCT) or `lib/flac` (40-line LPC) onto
   `lib/fft`:** those tiny format-specific inner loops keep `jpeg` and `flac`
   free of `tensor`/`fft`.
3. **Do NOT move `lib/units/dim_analysis.sml`'s 80-line rational RREF onto
   `lib/math/linalg`:** dimension matrices are tiny (`<= 7 x 64`), and keeping
   it local keeps `lib/units` lightweight enough for `astro` and `chem` to
   depend on cleanly.
4. **Do NOT replace `ChemForceField.velocityVerlet` with `Ode.solveIvp`:**
   molecular dynamics requires symplectic energy-conserving integration;
   `Ode.solveIvp` is adaptive non-symplectic RK45/Rosenbrock23.
5. **Do NOT modify `lib/collections`, `lib/binary`, or `lib/pretty` for
   Rune-only scientific utilities:** placing `ProtoWire`, `SuffixArray`, and
   `PrettyRepl` in dedicated Rune-only libraries (`lib/protobuf`, `lib/suffix`,
   `lib/pretty/repl`) keeps `rune.plan`, `runeisa.plan`, `runeffi.plan`, and
   the 17-library compiler closure completely untouched.
6. **Do NOT collapse `lib/ml` and `lib/stats` linear/logistic models:**
   `lib/ml` targets regularized sparse/dense prediction and `MlPipe`;
   `lib/stats` targets inferential covariance (`HC0`-`HC4`/HAC/Cluster),
   deviance, and Wald/LM tests. Share `Lapack`, `Blas`, `TensorOptimize`,
   `Spline`, `Integrate`, and `TensorBundle`, not estimator types.
7. **Do NOT fold `collections.DigraphOrder` into `lib/graph`:** 19 compiler
   and solver modules need zero-dep Tier-A Tarjan SCC / toposort in
   `lib/collections`.

---

## Target Library Topology & Acyclic Dependency Graph

### Summary of Structural Library Changes

| Action | Old Library | New Library(ies) | Dependency / Structural Win |
|---|---|---|---|
| **New** | *(3 inline copies)* | `lib/protobuf` (`ProtoWire`) | Unifies `NnProtoWire`, `GisProtoWire`, `SentencePiece` (~500+ LOC saved, streaming + 31-bit safe) |
| **New** | *(2 inline copies)* | `lib/suffix` (`SuffixArray`) | Unifies SA-IS + Kasai LCP + BWT across `bio` and `nlp` (~260+ LOC saved) |
| **New** | *(12 inline copies)* | `lib/pretty/repl` (`PrettyRepl`) | Unifies `Pretty.doc -> Compiler.pretty` + fixes 4 UTF-8 width bugs |
| **Extract** | `lib/math/algebra` + `curve`/`nf`/`poly` | `lib/math/data` (`MathData` + loaders) | Drops `io` from all 13 `lib/math/*` libs, `compress` from `math/curve`, 5 `/home/ruud` paths |
| **Decouple** | `lib/math/float` (`requires tensor`) | `lib/math/float` (`collections math/algebra`) | Drops `tensor` from 26 reverse dependents; retires `LinAlg`; moves `TensorOptimize` -> `lib/tensor` |
| **Replace** | `lib/math/stats` | `lib/stats/core` | Single `lib/stats/*` roof; zero `tensor`/`sparse`/`autograd`; `covMatrix` drops `LinAlg` |
| **Slim** | `lib/tensor` + `lib/tensor/io` | `lib/tensor` (no `io`, no `ExactLinAlg`), lean `lib/tensor/io` (+ `TensorNpy`, `TensorBundle`), optional `tensor/{image,audio,relation,realinf}` | Drops `ExactLinAlg` (1,419 LOC, 0 callers); drops `image`/`audio`/`relation`/`math/realinf` from `ml/io`, `stats/io`, `nn/llm`, `nlp/speech` |
| **Split** | `lib/graph` (6 direct / 11 trans deps) | `lib/graph` (`collections random`), `lib/graph/exact` (`simplex fd`), `lib/graph/sparse` (`tensor sparse`) | Cuts core `lib/graph` from 11 -> 2 transitive deps across 9 reverse dependents |
| **Split** | `lib/dot` | `lib/dot` (zero `graph`), `lib/dot/graph` | Frees `lib/logic` from `graph` |
| **Split** | `lib/mesh` (13 direct deps) | `lib/mesh` (5 deps), `lib/mesh/csg` (`rational`), `lib/mesh/geom` (`tensor sparse graph`) | Cuts core `lib/mesh` from 13 -> 5 deps; enables `chem` -> `MeshImplicit.marchingCubes` cleanly |
| **Extract** | `lib/plot` (`PlotCalendar`) | `lib/plot` (zero `calendar`), `lib/calendar/plot` | Drops `calendar` from `lib/plot` and all 8 plotting companions |
| **Move** | `lib/graphio/viz` (`toTikz`) | `lib/graphviz` (`GraphVizTikz`) | Removes unnecessary `graphio` (`xml`/`json`/`csv`) pull-in for TikZ export |
| **Split** | `lib/nlp` (38.9k LOC) | `lib/nlp`, `lib/nlp/tokenizers` (+ `TokenizerStream`), `lib/nlp/morph` | Lets `nn/llm` rebase `NnTokenizer` (~1,700 LOC removed + 2 bugs fixed) without pulling 39k LOC |
| **Split** | `lib/nlp/speech` (`SpeechWhisper`) | `lib/nlp/speech` (wired onto `lib/fft`), `lib/nn/whisper` (over `nn` + `nn/llm`) | Removes ~1,100 LOC duplicate DSP & ~1,200 LOC duplicate GGUF/Transformer; gains K-quants |
| **Split** | `lib/astro` (86.9k LOC, 13 deps) | `lib/astro` (core), `lib/astro/io`, `lib/astro/ephem`, `lib/astro/healpix` | Isolates 42.8k ephemeris tables, 12.9k FITS/VO I/O, and 1-file `fft` pull-in |
| **Split** | `lib/bio` (51.7k LOC, 13 deps) | `lib/bio` (core), `lib/bio/io` | Isolates 29.5k LOC across 14 bio file formats + CRAM codecs from core algorithms |
| **Split** | `lib/chem` (43.7k LOC, 17 deps) | `lib/chem` (core), `lib/chem/io` | Drops `io`/`compress`/`json`/`xml`/`binary`/`pretty` from core `lib/chem` |
| **Split** | `lib/gis/network` | `lib/gis/network` (zero `gis/io`), `lib/gis/network/io` | Drops 12 transitive `gis/io` deps from pure routing/isochrone/map-matching core |
| **Rename** | `bio/rel`, `nlp/rel`, `bio/viz`, `nlp/viz` | `bio/relation`, `nlp/relation`, `bio/plot`, `nlp/draw` | 100% uniform `*/relation` and semantic `*/plot` / `*/draw` / `*/viz` suffixes |

### Layered Acyclic DAG Invariant

```mermaid
flowchart TD
  L0["Tier 0 Foundations: basis, collections, binary, unicode, io, random, rational, pretty, source"]
  L1["Tier 1 Shared Utilities: pretty/repl, protobuf, suffix, geom2d, geom3d, units, calendar, graph (2 deps)"]
  L2["Tier 2 Core Math: math/algebra -> math/float (no tensor), math/realinf -> math/nt -> math/poly (Groebner, Ntt) -> math/padic, math/linalg -> math/nf -> math/csa, math/curve -> math/modform -> math/lfun; math/data (optional I/O)"]
  L3["Tier 3 Numerical & Stats: tensor (no io, no ExactLinAlg, +TensorOptimize) -> tensor/io (+Npy, Bundle), sparse, autograd, fft, stats/core (no tensor) -> stats (+fft), graph/{exact,sparse}, mesh -> mesh/{csg,geom}"]
  L4["Tier 4 ML, NN, NLP & Viz: nlp/tokenizers, nlp/morph, nlp, nlp/speech (+fft), ml, nn (+NnOps) -> nn/{onnx,llm,whisper}, viz (+VizText, VizLabel) -> plot (no calendar), graphviz (+Tikz)"]
  L5["Tier 5 Domain Sciences & Bridges: astro/{core,io,ephem,healpix,plot,relation}, bio/{core,io,graph,plot,relation}, chem/{core,io,draw}, gis/{core,io,sqlite,raster,viz,geoip,network,network/io}, calendar/plot, compat/pari{,/plot}"]

  L0 --> L1
  L1 --> L2
  L1 --> L3
  L2 --> L3
  L3 --> L4
  L2 --> L4
  L3 --> L5
  L4 --> L5
```

Every edge flows strictly downward (`L0 -> L1 -> L2 -> L3 -> L4 -> L5`) with
zero cycles, zero reverse dependencies into `lib/compat/*`, and zero changes to
the 17-library Tier-A compiler closure.

---

## Verified Duplication & Overlap Ledger (~20,000-28,000 Removable LOC)

| Domain | Exact Locations | Est. Redundant LOC | Canonical Consolidation (`Milestone`) |
|---|---|---:|---|
| `NnTokenizer` vs `lib/nlp` tokenizers (4x BPE, 3x Unigram, 2x charmap) | `lib/nn/llm/nn_tokenizer.sml` (2,096), `lib/nlp/{bpe_tokenizer,tokenizer,sentence_piece,tiktoken}.sml` | ~2,500 | `lib/nlp/tokenizers` + `TokenizerStream` (`M8`) |
| `SpeechWhisper` GGUF/GGML + Whisper Transformer vs `nn`/`nn/llm` | `lib/nlp/speech/speech_whisper.sml:132,286-324,611-1260,1405-1900` | ~1,200 | `lib/nn/whisper` over `Gguf`/`GgufQuant`/`LlmKvCache`/`NnOps` (`M8`) |
| `SpeechFeature` & `SpeechVad` DSP vs `lib/fft` | `lib/nlp/speech/speech_feature.sml:24-1450`, `speech_vad.sml:150-185` | ~1,100 | Wire `nlp/speech` onto `lib/fft` + `Povey` window (`M8`) |
| `ExactLinAlg` in `lib/tensor` vs `lib/math/linalg` | `lib/tensor/exact_linalg{,_sig}.sml` (0 library callers) | ~1,419 | Delete from `lib/tensor`; canonical = `lib/math/linalg` (`M3`) |
| `OnnxRuntime`/`LlmRuntime`/`SpeechWhisper` forward kernels vs `lib/nn` | `lib/nn/onnx/onnx_runtime.sml:1843-2864`, `lib/nn/llm/llm_runtime.sml:359-610` | ~1,200 | Shared tensor-level `NnOps` dispatched via `NnBackend` (`M8`) |
| `lib/math/float/LinAlg` facade vs `Tensor`/`Blas`/`Lapack` | `lib/math/float/linalg{,_sig}.sml` (607) | ~600 | Retire `LinAlg`; move `det3x3`/`svd3x3` to `Geom3d`/`Lapack` (`M3`) |
| 3 Protobuf v2/v3 wire codecs | `lib/nn/onnx/nn_proto_wire.sml` (648), `lib/gis/io/gis_proto_wire.sml` (363), `lib/nlp/sentence_piece.sml:88-247` (160) | ~600 | `lib/protobuf` (`ProtoWire`) (`M2`, `M8`, `M9`) |
| `lib/math/algebra` 4x Miller-Rabin/BPSW + 3x Pollard-rho | `lib/math/algebra/{math_alg:339, zn:329, finite_field:139, abelian_group:138}.sml` | ~700 | One shared internal primality/factor helper in `math/algebra` (`M4`) |
| `lib/math/*` 5x LLL, 5x Tonelli-Shanks, `BallCalc`/`BallAnalysis` overlap | `ball_linalg:3189`, `lattice:228`, `zn_star:992`, `poly_factor:156`, `special_poly:595`; `prime:158`, `factor_int:337`, `qfb:328`, `quad_form:974`; `ball_calc` vs `ball_analysis` | ~1,500 | Unified `Lattice` LLL, `math/nt` `sqrtMod`, reconciled `BallAnalysis` (`M4`) |
| `lib/stats` private FFT + internal boilerplate | `stats_fft.sml` (361), 22x `translateBoundary`, 7x quantile/median, 3x Box-Muller, 3x GLM links, 2x B-splines | ~1,200 | Wire `lib/stats` onto `lib/fft`; `stats_internal.sml` + `Spline` (`M5`) |
| `lib/fft/ntt.sml` NT helpers + `fft` local math | `ntt.sml:34-375` (340), `harmonic.sml:1353` (`clgamma`), `nufft.sml:32` (`gaussLegendre`), `spectral_window:116`, `spectral:511`, `stft:3143`, 5x `normalizeAxis` | ~750 | Move `Ntt` -> `lib/math/poly` (using `math/nt`); reuse `math/float`/`Lapack` (`M4`, `M5`) |
| `MlPersist` vs `StatsPersist` 24-byte JSON+Safetensors container | `lib/ml/io/ml_persist.sml:2008-2233` vs `lib/stats/io/stats_persist.sml:1878-2110` | ~400 | `TensorBundle` in lean `lib/tensor/io` (`M2`, `M8`) |
| 2 full SA-IS + Kasai LCP suffix arrays | `lib/bio/bio_fm_index.sml:86-345` vs `lib/nlp/nlp_trie.sml:645-934` | ~270 | `lib/suffix` (`SuffixArray`) (`M2`, `M8`, `M9`) |
| 5 3D KD-trees + Octree | `geom3d_spatial.sml:168`, `mesh_spatial.sml:77-350`, `astro_vo.sml:2897`, `astro_solve.sml:125,233-550` | ~900 | Export `KdTree`/`Octree` from `Geom3dSpatial` (`M2`, `M6`, `M9`) |
| Hand-rolled SVG emitters in `nlp/viz` & `bio/viz` | `nlp_viz_parse.sml:701-923`, `bio_viz_{phylo,track}.sml` (60 `SvgBuild` calls) | ~650 | Stop at `Draw.scene`/`VizFigure.panel` (`SvgDraw` external) (`M7`) |
| 13x `layoutText`, 3x `legend_pos`, `GraphLabel`/`GeoLabel`, `astro/plot` colorbar | 13 files across 10 viz libs; `plot`/`graphviz`/`geo_map`; `graph_label` vs `geo_label`; `astro_plot.sml:1414` | ~700 | `VizText` + `VizLabel` + `VizLegend.buildColorbar` (`M7`) |
| 12 copy-pasted `Pretty -> Compiler.pretty` REPL converters | `autograd`, `chem`, `fft`, `mesh`, `ml`, `nlp`, `nn`, `sparse`, `stats`, `tensor`, `units`, `rel`/`cube` | ~450 | `lib/pretty/repl` (`PrettyRepl`) (`M2`, `M10`) |
| Domain science reimplemented math/constants/time/routing/MC | `astro_const` vec3/mat3 + CODATA, `astro_cosmo:73` QUADPACK, `astro_orbit:3013` Brent, `astro_time:422` `deltaT`, `bio_phylo_infer:87` `brentMin`, `chem_quantum:717` MC, `chem_reaction:2677` RREF, `geo_route:455,881` Dijkstra/A*, `dual.sml:24` `trigamma`/`sigmoid`, `ml_gp:1239` `gaussHermite`, `finance/pricing:505` `gl32Half` | ~1,600 | `Geom3d`, `Integrate`, `Optimize`, `Special`, `CalAstro`, `GraphPath`, `MeshImplicit`, `RatMat`, `PhysConst` (`M3`, `M5`, `M8`, `M9`) |
| `lib/sparse` 3x SplitMix64 + 6x sorts; `GraphStreamIo` vs `SparseMtx` | `sparse_{storage,exact,order}.sml`, `sparse_{mat,lu,qr,order,tensor,precond}.sml`; `graph_stream_io` vs `sparse_mtx` | ~500 | `Random`, `ArraySort`; shared `.mtx` notes (`M5`, `M6`) |
| `tests/runner/` 71 `*conf.sml` & `binfmtconf` / `binfmt-bomb-bound` | `binfmtconf.sml` (427), `binfmt-bomb-bound.sml` (82), 35-48/71 runners duplicating `--max-print`/`whichTool`/`runShellCapture`/`withWorkDir`/`approx*` | ~2,000-4,000 | `ConfHarness` v4 + `BombHarness` (`M11`) |

---

## Verified Bug, Footgun & Hygiene Regression Catalog (`B1`-`B46`)

### Live CI / Guard Regressions & Build/Runner Bugs (`B1`-`B11`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B1** | P0 Guard | 8 `library.build` files (`ml/io`, `sparse`, `sparse/io`, `sparse/plot`, `stats`, `stats/io`, `stats/plot`, `stats/relation`) | **20 dead `requires`** (resolved on `master` in PR #132 `268874d73b`, `9e63de5fd8`; verify green in M1). | Done (`ffe97c5847`) |
| **B2** | P0 Guard | `lib/sparse/sparse_order{,_sig}.sml`, `tests/runner/{sparseconf,statsconf}.sml` | **4 non-ASCII files (10 lines)** (resolved on `master` in PR #132 `7e8477598c`, `9e63de5fd8`; verify green in M1). | Done (`ffe97c5847`) |
| **B3** | P0 31-bit | `lib/sparse/sparse_build.sml:295-296` + 14 sites in `lib/sparse/{linear_op,sparse_eigen,sparse_func,sparse_krylov,sparse_lu,sparse_precond}.sml` | **16 `Word31` violations** (resolved on `master` in PR #132 `624424c883`; verify green in M1). | Done (`ffe97c5847`) |
| **B4** | P0 Broken | `tests/runner/external-main.sml:99-175` | `ExternalMain.main` omits `\| main ("chemconf" :: args) = ChemConf.run args` even though `chemconf.sml` is compiled in `EXTERNAL_SRCS` and invoked by `Makefile:3691` (`test-chemconf` always fails!). | M1 |
| **B5** | P1 Broken | `Makefile:3669,3673,3679` | `test-bio` and `test-nlp` pass `'examples/bio/*'` / `'examples/nlp/*'` instead of `'lib/examples/{bio,nlp}/*'` (matching 0 tests); `Makefile:3679` has stray single quotes around `'math/algebra'`. | M1 |
| **B6** | P1 Path | `lib/math/nf/{galois.sml:368, nf_tables.sml:71}`, `lib/math/curve/{ell.sml:2460,8469, ell_db.sml:427}` | **5 hardcoded personal filesystem paths** (`SOME "/home/ruud/math/pari/pari-2.19.1/data"`) baked into library sources. | M3 |
| **B7** | P1 Path | `tests/runner/{asn1conf,idnaconf,iniconf,jsonconf,pkiconf,sgmlconf,yamlconf}.sml`, `external-main.sml:95`, `logicconf:134,137`, `pariconf:193,203-206`, `tools/measure/gc-eval.sml:141` | **11 hardcoded host/temp paths** (`/tmp/opencode/...` and `/home/ruud/...`) in runners and tools. | M11 |
| **B8** | P1 Guard | `tests/runner/buildchecks.sml:1082-1083` | Guard 3 `wideToks` includes generic identifiers `"status"`, `"value"`, `"position"`, `"context"`, masking real 31-bit `Word` regressions in any binding mentioning those names. | M12 |
| **B9** | P2 Drift | `tests/runner/components.tsv:213`, `AGENTS.md:318-320,525-527`, `Makefile:366` vs `tests/runner/tools.sml:2599` | `tests/repl/library_realinf*` lacks dedicated component entries; `AGENTS.md` omits 12 of 17 compiler-portable libraries; `Makefile` `REPL_LIBS` (183) and `tools.sml` `replLibs` (193) diverge. | M1, M11 |
| **B10** | P2 Bypass | `tests/runner/binfmtconf.sml` (427 LOC), `binfmt-bomb-bound.sml` (82 LOC), `mdconf.sml`, `jsonconf.sml` | Only runners bypassing `ConfHarness` and `BombHarness` after `lib-refactor3`. | M11 |
| **B11** | P2 Seal | `lib/geom2d/geom2d.sml`, `lib/simplex/{rational,float}_simplex.sml`, `lib/logic/groebner.sml:2171,2176`, `lib/nlp/viz/library.build:2` | Transparent `:` instead of opaque `:>` sealing on `Geom2d`/`*Simplex` (and unsealed `RatGroebner`/`Gf2Groebner`); stale `nlp/viz` comment & README claiming `lib/plot` dep. | M1, M4 |

### Security, DoS, Pre-Allocation & 31-Bit Overflow Bugs (`B12`-`B19`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B12** | P0 DoS | `lib/math/curve/ell.sml:8496`, `ell_db.sml:451` | `.gz` `elldata` loader calls unbounded `Gzip.decompress` and checks `Word8Vector.length decomp > maxB` only *after* full decompression (gzip bomb OOM). | M3 |
| **B13** | P0 31-bit | `lib/nn/onnx/nn_proto_wire.sml:138,609`, `lib/gis/io/gis_proto_wire.sml:151,334` | `IntInf.toInt tagVal` and `fieldNum * 8 + wireType` overflow 31-bit `int` on legal Protobuf field numbers `>= 2^27`. | M2 |
| **B14** | P1 Validation | `lib/gis/io/gis_proto_wire.sml:135-150` | `readTag` fails to reject invalid wire types 6/7 upfront (only caught later in `skipField`) and lacks `ByteSource` O(1)-memory streaming. | M2 |
| **B15** | P1 DoS | `lib/chem/chem_limits_sig.sml`, `lib/mesh/mesh_limits_sig.sml` | Missing `validate` functions allow zero/negative caps without upfront rejection; `MeshLimits` mixes `mesh/io` codec caps into core `lib/mesh`. | M6, M9 |
| **B16** | P1 Bug/31-bit | `lib/gis/gis_limits.sml:11,42-64` | `maxInputBytes : int` caps `unlimited` at 500 MB for 31-bit safety (should be `IntInf.int`); `checkCap` misreports `n < 0` as `LimitExceeded` (`"-5 > 4194304"`); `validate` raises `LimitExceeded` instead of invalid-config. | M9 |
| **B17** | P1 Overflow | `lib/chem/chem_quantum.sml:726` | `marchingCubes` computes `nx * ny * nz` in unchecked platform `int` (risking uncaught `Overflow` instead of structured error on caller-built `cube_grid`). | M9 |
| **B18** | P1 Perf/DoS | `lib/nlp/speech/speech_feature.sml:1089-1091` | `griffinLim` rebuilds FFT/RFFT plans on every iteration inside `istftRaw`/`stftRaw`. | M8 |
| **B19** | P1 DoS | `lib/finance/monte_carlo.sml:12-16` | Hardcoded internal resource limits (`maxScenarioCells`, `maxGridDates`, `maxLsmDegree`) cannot be configured or validated by callers (`FinanceLimits`). | M10 |

### Functional, Correctness & Numerical Drift Bugs (`B20`-`B33`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B20** | P1 Bug | `lib/nn/llm/nn_tokenizer.sml:191-235` | Hand-rolled ~40-entry `nfkcCompatCp` misses most Unicode NFKC decompositions instead of calling `Normalize.nfkc` (`lib/unicode`). | M8 |
| **B21** | P1 Bug | `lib/nn/llm/nn_tokenizer.sml:1722,1748` | `parseHfPre` hardcodes `PreLlama3` for every HuggingFace `ByteLevel` tokenizer and ignores `Split` regex pre-tokenizers (breaks GPT-2/Qwen2 `tokenizer.json`). | M8 |
| **B22** | P1 Drift | `lib/chem/chem_quantum.sml:12-14`, `chem_forcefield.sml:18-19` | Hardcodes **CODATA 2018** `bohrToAng = 0.529177210903` (drifts in last 3 digits from `lib/units` CODATA 2022 `5.29177210544e~11 m`) and truncated `kBoltzmann = 0.0019872041`. | M9 |
| **B23** | P1 Bug | `lib/nlp/speech/speech_whisper.sml:613-620` | Only dequantizes `F32`/`F16`/`Q4_0`/`Q4_1`/`Q8_0`, rejecting modern K-quant (`Q4_K`/`Q5_K`/`Q6_K`) Whisper GGUF models that `GgufQuant` already supports. | M8 |
| **B24** | P1 Bug | `lib/nlp/nlp_span.sml:229`, `nlp_span_sig.sml:98` | `byteToSourcePos (om, _ : string option, byteOff)` silently discards its `string option` argument. | M8 |
| **B25** | P1 Bug | `lib/nlp/nlp_stats.sml:613,623` | `extractCollocations` joins bigram keys with `"\000"` and splits with `String.fields`, silently dropping bigrams containing NUL bytes. | M8 |
| **B26** | P1 Footgun | `lib/tensor/tensor_dtype.sml:348-351` | `TensorDtype.isExact` returns `true` for every `Boxed _` dtype, letting approximate `RealBall.t`/`ComplexBall.t` tensors enter unpivoted exact elimination. | M3 |
| **B27** | P1 Missing | `lib/units/tensor/unit_autograd_sig.sml:82-104` | Exports `hyperDiff2` and `hyperAdd`..`hyperPow` with **no `hyperConst`, `hyperScale`, or `hyperNeg`**, making expressions with constants unexpressible in `hyperDiff2`. | M6 |
| **B28** | P1 Bug | `lib/tensor/tensor_repl.sml:24`, `sparse_repl.sml:24`, `autograd_repl.sml`, `nn_repl.sml` (+ `fft_repl`, `ml_repl`, `stats_repl`) | 4 `*Repl` modules pass UTF-8 glyphs via raw `Compiler.PrettyString` (byte width instead of `PrettyStringWithWidth`); 3 others count code points instead of `DisplayWidth.columns`. | M2, M10 |
| **B29** | P1 Bug | `lib/nlp/viz/nlp_viz_parse.sml:738` | Hand-rolled `Draw -> Svg` converter silently degrades `Draw.ImagePattern` to black (fixed by deleting hand-rolled converter and using `SvgDraw`). | M7 |
| **B30** | P1 Clash | `lib/tensor/exact_linalg_sig.sml:112` vs `lib/math/linalg/int_mat_sig.sml:196` | `ExactLinAlg.snf` returns invariant factors ascending (`d_1 \| ... \| d_r`) while `IntMat.snf` returns descending (`d_{i+1} \| d_i`). | M3 |
| **B31** | P1 Drift | `lib/units/tensor/unit_tensor_sig.sml:72-79,137` | Flips argument order (`reshape (shape, t)`, `slice (items, t)`) vs `Tensor`/`Autograd`/`TensorDual` (`reshape (t, shape)`, `slice (t, items)`). | M6 |
| **B32** | P1 Drift | `lib/autograd/grad_lapack_sig.sml:33,38,50` | Uses raw booleans (`{upper, trans, unitDiag}`, `{fullMatrices}`) and drops `cholesky` `{uplo}` instead of matching `Lapack`'s algebraic datatypes (`uplo`, `Blas.trans`, `svd_mode`). | M6 |
| **B33** | P2 Omission | `lib/math/linalg/mat_sig.sml`, `lib/math/algebra/abelian_group_sig.sml:96` | `MatCtx` omits `subMat` (present in `IntMat`/`RatMat`/`MatFn`); `signature PERM` is buried inside `abelian_group_sig.sml` with no `perm_sig.sml`. | M4 |

### API, Convention & Taxonomy Defects (`B34`-`B46`)

| ID | Severity | Location | Verified Defect | Target |
|---|---|---|---|---|
| **B34** | P1 API | `lib/math/realinf/{big_float,ball_linalg,real_inf}_sig.sml` vs `ball_analysis_sig.sml` | `lib/math/realinf` mixes 4 incompatible error styles (`BigFloat.BudgetError`, `BallLinAlg.LinAlgError`, `RealInf.PrecisionLimit`, Basis `Domain`) alongside `MathError.Error`. | M4 |
| **B35** | P1 API | `lib/math/float/{linalg,optimize,spline,integrate}_sig.sml` | `lib/math/float` scatters 4 ad-hoc exceptions (`SingularMatrix`, `DimensionMismatch`, `OptimizationError`, `SplineError`) + `Domain` instead of `MathError.Error`. | M3 |
| **B36** | P1 API | `lib/finance/money_sig.sml` | Unstructured `Money.FinanceError of string` with zero error codes or formatting helpers. | M10 |
| **B37** | P1 API | `lib/sparse/sparse_backend_sig.sml:26`, `lib/nlp/speech/{speech_tts,speech_whisper}.sml` | `SparseBackend` uses awkward double-option `(... -> 'r option) option`; `SpeechTts`/`SpeechWhisper` invent ad-hoc `list ref` stacks disconnected from `NnBackend`. | M5, M8, M10 |
| **B38** | P1 API | `lib/sparse/sparse_error_sig.sml`, `lib/astro/astro_error_sig.sml`, `lib/nlp/speech/speech_error_sig.sml` | `SparseError` uses `codeName` + curried `fail`; `AstroError` omits `fail` and embeds limits; `SpeechError` embeds limits inconsistently with parent `lib/nlp` (`NlpLimits`). | M10 |
| **B39** | P1 API | `lib/math/linalg/lattice_sig.sml:60,65,81`, `lib/math/realinf/ball_calc_sig.sml` | Mixed precision placement (curried `prec : int` vs record `{prec, ...}`) even within the same signature (`LATTICE`). | M4 |
| **B40** | P1 API | `lib/units/tensor/unit_autograd_sig.sml:131` | `gradTensor` leaks internal `Autograd.tape` into user callback `(Autograd.tape -> var_qty -> var_qty)` unlike `Autograd.grad`. | M6 |
| **B41** | P1 API | `lib/bio/viz/bio_viz_theme_sig.sml`, `lib/nlp/viz/nlp_viz_theme_sig.sml`, `lib/mesh/draw/mesh_draw_theme_sig.sml`, `lib/chem/draw/chem_draw_theme_sig.sml` | 6 incompatible `*Theme` shapes (`type theme` vs `type t`, `#viz` vs `#base`, missing `VizTheme.t` in `ChemDrawTheme` forcing a fake theme in `chem_depict.sml:938`) and 5 incompatible `toImage` signatures. | M7 |
| **B42** | P2 Suffix | `lib/bio/rel`, `lib/nlp/rel`, `lib/bio/viz`, `lib/nlp/viz` | Inconsistent `*/rel` vs `*/relation` and mixed `*/viz` vs `*/plot`/`*/draw`. | M7, M8, M9 |
| **B43** | P2 Area | `lib/chem/draw/README.md`, `lib/random/random_sig.sml`, `docs/lib/README.md` | `chem/draw` orphaned in `Graphics` away from `chem`; `random` in `Testing`; 32-lib overloaded `Mathematics, time, and finance`; `Machine learning, NLP, and vision` has no vision lib; 7 raw-path H1 titles + `# Csv`. | M11 |
| **B44** | P2 Docs | `lib/tensor/*_sig.sml`, `lib/math/float/linalg_sig.sml`, `lib/nn/*_sig.sml` | Non-standard `External equivalents:` prose instead of `runedoc`'s checked `Equivalents:` reserved paragraph. | M10 |
| **B45** | P2 Docs | `lib/{nn,nn/onnx,nn/llm,ml,nlp,nlp/speech,math/algebra,math/realinf}/README.md` | 8 stale READMEs listing only early-milestone modules or outdated `requires` / `--library` commands. | M11 |
| **B46** | P2 REPL | `lib/rational`, `lib/math/*` (12/13 libs), `lib/compat/pari`, `lib/{astro,bio,gis,finance,graph}` | Missing `Compiler.addPrettyPrinter` REPL hooks and 4 incompatible `*Repl` styles across the 14 existing `*Repl` modules. | M10 |

---

## Canonical `docs/lib/README.md` Area Taxonomy (`D14`)

Consolidate and rebalance the 19 current areas into **21 crisp, balanced
canonical areas** enforcing **parent-area colocation** (every
`lib/<parent>/<sublib>` sits beside its parent, with an explicit documented
allowlist only for cross-area protocol/viz bridges `midi/net`, `rdf/sqlite`,
`dot/viz`, `graphio/viz`):

| # | Canonical Area | Key Libraries (Changes Highlighted) |
|---:|---|---|
| 1 | `The Basis Library` | `basis` |
| 2 | `Data structures, binary, and I/O` | `collections`, `binary`, `checksum`, `source`, `io`, **`suffix`** *(new)* |
| 3 | `Testing` | `test/property`, `test/property/basis`, `test/unit`, `test/runner` *(`random` moved to `Mathematics`)* |
| 4 | `Text and terminals` | `unicode`, `encoding`, `entities`, `pretty`, **`pretty/repl`** *(new)*, `markdown`, `markdown/frontmatter`, `terminal` |
| 5 | `Data formats` | `json`, `json/path`, `yaml`, `toml`, `ini`, `sexpr`, `csv` *(`# CSV`)*, **`protobuf`** *(new)*, `asn1*`, `formula`, `opc`, `ooxml`, `odf*`, `dot`, **`dot/graph`** *(new)*, `graphio` |
| 6 | `XML and Web` | `idna`, `uri`, `regex`, `sgml`, `xml`, `xlink`, `xinclude`, `xdm`, `xpath`, `xsd`, `relaxng`, `xquery`, `xslt`, `xproc`, `css`, `html`, `mathml*`, `xmldsig`, `rdf`, `rdf/http` |
| 7 | `Networking and protocols` | `net*`, `tls`, `quic`, `http`, `zmtp`, `jsonrpc`, `lsp`, `dap`, `jupyter`, `midi/net` |
| 8 | `Cryptography and digests` | `digest`, `crypto`, `pki` |
| 9 | `Compression and archives` | `compress`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar` |
| 10 | `Audio and MIDI` | `riff`, `ogg`, `audio`, `wav`, `flac`, `midi` |
| 11 | `Graphics` | `color`, `geom2d`, `geom3d`, `svg*`, `icc`, `exif`, `image`, `png`, `jpeg`, `tiff`, `opentype`, `font`, `draw`, `pdf*`, `viz`, `plot`, `graphviz`, `dot/viz`, `graphio/viz`, `mesh`, **`mesh/csg`**, **`mesh/geom`**, `mesh/io`, `mesh/draw` *(`chem/draw` moved to `Science and engineering`)* |
| 12 | `Geospatial and GIS` | `gis`, `gis/io`, `gis/sqlite`, `gis/raster`, `gis/viz`, `gis/geoip`, `gis/network`, **`gis/network/io`** *(new)* |
| 13 | `Databases` | `sqlite`, `rdf/sqlite`, `relation`, `cube` |
| 14 | `Mathematics` *(split from old 32-lib area)* | `rational`, **`random`** *(moved from `Testing`)*, `math/algebra`, **`math/data`** *(new)*, `math/float`, `math/realinf`, `math/nt`, `math/poly`, `math/padic`, `math/linalg`, `math/nf`, `math/csa`, `math/curve`, `math/modform`, `math/lfun`, `compat/pari`, `compat/pari/plot`, `graph`, **`graph/exact`**, **`graph/sparse`** |
| 15 | `Numerical computing and statistics` *(new split)* | `tensor`, `tensor/io` *(+ optional domain bridges)*, `sparse`, `sparse/io`, `sparse/plot`, `autograd`, `fft`, `fft/autograd`, `fft/plot`, **`stats/core`** *(replaces `math/stats`)*, `stats`, `stats/io`, `stats/plot`, `stats/relation` |
| 16 | `Time and finance` *(new split)* | `calendar`, **`calendar/plot`** *(new)*, `finance` |
| 17 | `Logic and solvers` | `logic`, `bdd`, `fd`, `simplex` |
| 18 | `Machine learning and NLP` *(renamed)* | `ml`, `ml/io`, `ml/plot`, `ml/relation`, `nn`, `nn/onnx`, `nn/llm`, **`nn/whisper`** *(new)*, `nlp`, **`nlp/tokenizers`** *(new)*, **`nlp/morph`** *(new)*, `nlp/speech`, **`nlp/draw`** *(renamed from `nlp/viz`)*, **`nlp/relation`** *(renamed from `nlp/rel`)* |
| 19 | `Science and engineering` | `astro`, **`astro/io`**, **`astro/ephem`**, **`astro/healpix`**, `astro/plot`, `astro/relation`, `bio`, **`bio/io`**, `bio/graph`, **`bio/plot`** *(renamed from `bio/viz`)*, **`bio/relation`** *(renamed from `bio/rel`)*, `chem`, **`chem/io`**, **`chem/draw`** *(moved from `Graphics`)*, `units`, `units/tensor`, `units/realinf`, `units/relation`, `units/plot` |
| 20 | `Compiler and languages` | `compiler`, `binfmt`, `binfmt/obj`, `x64`, `aarch64`, `native`, `link`, `language/{c,cpp,haskell,prolog,scheme,lisp}` |
| 21 | `Foreign interfaces` | `ffi/model`, `ffi/marshal`, `ffi/runtime`, `ffi/win32/{common,model,mock,sdldriver,native}`, `sdl` |

---

## Verified Public Signatures (`M0` Contracts)

All **21** public SML '97 signatures across **18** signature files below were
verified verbatim against commit `28895405d5`'s worktree compiler and doc
linter before finalizing this roadmap:
- `RUNE_LINT=2 bin/rune --typecheck-only` with each signature's exact
  `--library` dependency list: **18/18 PASS (`0` errors, `0` warnings)**.
- `bin/runedoc --lint`: **18/18 PASS (`0` diagnostics)**.
- Hygiene check: **`0` non-ASCII bytes**, **`0` `_prim`**.
*(Note: where a redesigned signature replaces an existing signature of the same
name in the current tree, the scratch verification wrapper uses a `_V4` suffix
so `bin/rune --typecheck-only` loads existing sibling libraries without name
shadowing; during implementation milestones `M3`-`M11`, the `_V4` suffix is
dropped as the live signature is replaced in place.)*

### 1. New Shared Protobuf Wire Codec: `lib/protobuf` (`PROTO_WIRE`, `D6`)

```sml
(* Bounded pure-SML Protobuf v2/v3 wire-format codec supporting in-memory
   slices, O(1)-memory `ByteSource` streaming, ZigZag signed integers, packed
   repeated fields, 31-bit-safe `IntInf.int` tags/lengths, and wire encoding.

   Area: Data formats

   Equivalents: Google `protobuf` wire format (`CodedInputStream`/`CodedOutputStream`);
   Rust `prost::encoding`; Go `google.golang.org/protobuf/encoding/protowire`. *)
signature PROTO_WIRE =
sig
  (* ---- Wire types, errors, and limits ---- *)

  (* Protobuf wire-type discriminant (`0`..`5`). *)
  datatype wire_type =
      Varint
    | Fixed64
    | Bytes
    | StartGroup
    | EndGroup
    | Fixed32

  (* Structured diagnostic classification for Protobuf wire decoding and limits. *)
  datatype error_code =
      InvalidVarint
    | InvalidTag
    | InvalidWireType
    | TruncatedInput
    | TrailingBytes
    | IntRangeOverflow
    | UnsupportedGroup
    | LimitExceeded

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on malformed Protobuf wire data or exceeded limits. *)
  exception Error of info

  (* Resource ceilings protecting decoders against nesting and pre-allocation bombs. *)
  type limits = {
    maxBytes : IntInf.int,
    maxDepth : int,
    maxFieldBytes : IntInf.int,
    maxRepeated : int,
    allowGroups : bool
  }

  (* Default workstation resource limits (`allowGroups = false`). *)
  val defaultLimits : limits

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strictLimits : limits

  (* `validateLimits lim` raises `Error` if any cap in `lim` is non-positive.

     Raises: `Error` with `LimitExceeded` if any numeric cap is `<= 0`. *)
  val validateLimits : limits -> unit

  (* `codeToString c` returns the canonical ASCII name of error code `c`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a

  (* ---- ZigZag and signed integer conversions ---- *)

  (* `zigzagEncode n` encodes signed integer `n` using Protobuf ZigZag mapping. *)
  val zigzagEncode : IntInf.int -> IntInf.int

  (* `zigzagDecode u` decodes unsigned ZigZag integer `u` to a signed integer. *)
  val zigzagDecode : IntInf.int -> IntInf.int

  (* ---- In-memory slice cursor ---- *)

  (* Immutable cursor over a bounded byte slice. *)
  type cursor

  (* `fromVector lim v` constructs a bounded cursor over `v` enforcing `lim`.

     Raises: `Error` with `LimitExceeded` if `Word8Vector.length v > #maxBytes lim`. *)
  val fromVector : limits -> Word8Vector.vector -> cursor

  (* `fromSlice lim sl` constructs a bounded cursor over `sl` enforcing `lim`.

     Raises: `Error` with `LimitExceeded` if `Word8VectorSlice.length sl > #maxBytes lim`. *)
  val fromSlice : limits -> Word8VectorSlice.slice -> cursor

  (* `remaining c` returns the number of unread bytes in `c`. *)
  val remaining : cursor -> int

  (* `isEmpty c` returns `true` iff `remaining c = 0`. *)
  val isEmpty : cursor -> bool

  (* `readTag lim c` reads the next `(fieldNumber, wireType)` tag using 31-bit-safe `IntInf.int` field numbers, or `NONE` at end-of-cursor.

     Raises: `Error` on malformed tag, unsupported group, or invalid wire type. *)
  val readTag : limits -> cursor -> (IntInf.int * wire_type * cursor) option

  (* `readVarint c` reads an unsigned 64-bit base-128 varint (at most 10 bytes).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readVarint : cursor -> IntInf.int * cursor

  (* `readSigned64 c` reads a two's-complement 64-bit varint (`int64`).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readSigned64 : cursor -> IntInf.int * cursor

  (* `readSint64 c` reads a ZigZag-encoded signed 64-bit varint (`sint64`).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readSint64 : cursor -> IntInf.int * cursor

  (* `readSigned32 c` reads a 32-bit signed varint validated to `[-2^31, 2^31 - 1]`.

     Raises: `Error` with `IntRangeOverflow` or `InvalidVarint`. *)
  val readSigned32 : cursor -> Int32.int * cursor

  (* `readBool c` reads a boolean varint (`0` = `false`, non-zero = `true`).

     Raises: `Error` with `InvalidVarint` or `TruncatedInput`. *)
  val readBool : cursor -> bool * cursor

  (* `readFixed32 c` reads a little-endian 32-bit unsigned word.

     Raises: `Error` with `TruncatedInput`. *)
  val readFixed32 : cursor -> Word32.word * cursor

  (* `readFixed64 c` reads a little-endian 64-bit unsigned word.

     Raises: `Error` with `TruncatedInput`. *)
  val readFixed64 : cursor -> Word64.word * cursor

  (* `readFloat32 c` reads a little-endian IEEE-754 binary32 float promoted to `real`.

     Raises: `Error` with `TruncatedInput`. *)
  val readFloat32 : cursor -> real * cursor

  (* `readFloat64 c` reads a little-endian IEEE-754 binary64 float.

     Raises: `Error` with `TruncatedInput`. *)
  val readFloat64 : cursor -> real * cursor

  (* `readBytesSlice lim c` reads a length-delimited payload slice bounded by `#maxFieldBytes lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readBytesSlice : limits -> cursor -> Word8VectorSlice.slice * cursor

  (* `readString lim c` reads a length-delimited string bounded by `#maxFieldBytes lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readString : limits -> cursor -> string * cursor

  (* `readPackedVarints lim c` reads a packed repeated varint field bounded by `#maxRepeated lim`.

     Raises: `Error` with `LimitExceeded`, `InvalidVarint`, or `TruncatedInput`. *)
  val readPackedVarints : limits -> cursor -> IntInf.int vector * cursor

  (* `readPackedFloat32 lim c` reads a packed repeated IEEE-754 binary32 vector bounded by `#maxRepeated lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readPackedFloat32 : limits -> cursor -> real vector * cursor

  (* `readPackedFloat64 lim c` reads a packed repeated IEEE-754 binary64 vector bounded by `#maxRepeated lim`.

     Raises: `Error` with `LimitExceeded` or `TruncatedInput`. *)
  val readPackedFloat64 : limits -> cursor -> real vector * cursor

  (* `skipField (lim, depth, wt, c)` skips one field of wire type `wt` respecting `#maxDepth lim`.

     Raises: `Error` on depth overflow, malformed payload, or disallowed group. *)
  val skipField : limits * int * wire_type * cursor -> cursor

  (* ---- O(1)-memory streaming cursor over `ByteSource` ---- *)

  (* Bounded streaming Protobuf reader over a `ByteSource.source`. *)
  type stream_cursor

  (* `openStream (lim, src)` opens a streaming cursor over `src` bounded by `lim`.

     Raises: `Error` with `LimitExceeded` if `lim` is invalid. *)
  val openStream : limits * ByteSource.source -> stream_cursor

  (* `streamAtEnd sc` returns `true` iff `sc` has reached end-of-stream. *)
  val streamAtEnd : stream_cursor -> bool

  (* `streamReadTag sc` reads the next `(fieldNumber, wireType)` tag from `sc`, or `NONE` at EOF.

     Raises: `Error` on malformed tag or exceeded limits. *)
  val streamReadTag : stream_cursor -> (IntInf.int * wire_type) option

  (* `streamReadVarint sc` reads an unsigned 64-bit varint from `sc`.

     Raises: `Error` on malformed or truncated varint. *)
  val streamReadVarint : stream_cursor -> IntInf.int

  (* `streamReadBytes sc` reads a length-delimited byte vector bounded by `#maxFieldBytes`.

     Raises: `Error` on oversized or truncated payload. *)
  val streamReadBytes : stream_cursor -> Word8Vector.vector

  (* `streamSkipField (sc, depth, wt)` skips one field of wire type `wt` without buffering its payload.

     Raises: `Error` on depth overflow, malformed payload, or disallowed group. *)
  val streamSkipField : stream_cursor * int * wire_type -> unit

  (* ---- Wire encoding into `ByteBuf` ---- *)

  (* `pushTag (buf, fieldNum, wt)` appends an encoded Protobuf `(fieldNum, wt)` tag to `buf`.

     Raises: `Error` with `InvalidTag` if `fieldNum <= 0` or `fieldNum >= 2^29`. *)
  val pushTag : ByteBuf.t * IntInf.int * wire_type -> unit

  (* `pushVarint (buf, u)` appends unsigned 64-bit varint `u` to `buf`.

     Raises: `Error` with `IntRangeOverflow` if `u < 0` or `u >= 2^64`. *)
  val pushVarint : ByteBuf.t * IntInf.int -> unit

  (* `pushFieldVarint (buf, fieldNum, u)` appends a varint field `(fieldNum, u)` to `buf`. *)
  val pushFieldVarint : ByteBuf.t * IntInf.int * IntInf.int -> unit

  (* `pushFieldSint64 (buf, fieldNum, n)` appends a ZigZag-encoded `sint64` field to `buf`. *)
  val pushFieldSint64 : ByteBuf.t * IntInf.int * IntInf.int -> unit

  (* `pushFieldBool (buf, fieldNum, b)` appends a boolean field to `buf`. *)
  val pushFieldBool : ByteBuf.t * IntInf.int * bool -> unit

  (* `pushFieldFixed32 (buf, fieldNum, w)` appends a 32-bit fixed field to `buf`. *)
  val pushFieldFixed32 : ByteBuf.t * IntInf.int * Word32.word -> unit

  (* `pushFieldFixed64 (buf, fieldNum, w)` appends a 64-bit fixed field to `buf`. *)
  val pushFieldFixed64 : ByteBuf.t * IntInf.int * Word64.word -> unit

  (* `pushFieldFloat32 (buf, fieldNum, x)` appends an IEEE-754 binary32 field to `buf`. *)
  val pushFieldFloat32 : ByteBuf.t * IntInf.int * real -> unit

  (* `pushFieldFloat64 (buf, fieldNum, x)` appends an IEEE-754 binary64 field to `buf`. *)
  val pushFieldFloat64 : ByteBuf.t * IntInf.int * real -> unit

  (* `pushFieldBytes (buf, fieldNum, bytes)` appends a length-delimited byte vector field to `buf`. *)
  val pushFieldBytes : ByteBuf.t * IntInf.int * Word8Vector.vector -> unit

  (* `pushFieldString (buf, fieldNum, s)` appends a length-delimited string field to `buf`. *)
  val pushFieldString : ByteBuf.t * IntInf.int * string -> unit
end
```

### 2. New Shared Suffix Array Foundation: `lib/suffix` (`SUFFIX_ARRAY`, `D6`)

```sml
(* Linear-time O(n) SA-IS suffix array construction, Kasai O(n) LCP array,
   and Burrows-Wheeler Transform shared by `lib/bio` (`BioFmIndex`) and
   `lib/nlp` (`NlpTrie`).

   Area: Data structures, binary, and I/O

   Equivalents: Nong-Zhang-Chan SA-IS (`libdivsufsort`), Kasai et al. LCP,
   Rust `suffix` / `bio::data_structures::suffix_array`. *)
signature SUFFIX_ARRAY =
sig
  (* Immutable suffix array and Kasai LCP index over an indexed sequence. *)
  type t

  (* `buildInt syms` computes the 0-based suffix array and Kasai LCP array of `syms` in O(n) time via SA-IS with coordinate compression.

     Complexity: O(n) time and space for bounded alphabets; O(n log n) when coordinate compression sorts an arbitrary integer alphabet. *)
  val buildInt : int vector -> t

  (* `buildBytes bytes` builds a byte-level suffix array and LCP index over `bytes` in O(n) time. *)
  val buildBytes : Word8Vector.vector -> t

  (* `buildString s` builds a byte-level suffix array and LCP index over `s` in O(n) time. *)
  val buildString : string -> t

  (* `buildUtf8 s` builds a Unicode-scalar suffix array and LCP index over `s`. *)
  val buildUtf8 : string -> t

  (* `length idx` returns the number of symbols in the indexed sequence. *)
  val length : t -> int

  (* `sa idx` returns the 0-based suffix array `SA` of length `length idx`. *)
  val sa : t -> int vector

  (* `lcp idx` returns Kasai's LCP array where `lcp[0] = 0` and `lcp[i] = lcp(SA[i-1], SA[i])`. *)
  val lcp : t -> int vector

  (* `rank idx` returns the inverse suffix array `ISA` satisfying `rank[SA[i]] = i`. *)
  val rank : t -> int vector

  (* `suffixArrayBytes bytes` computes only the 0-based suffix array of `bytes` in O(n) time without allocating an LCP array. *)
  val suffixArrayBytes : Word8Vector.vector -> int vector

  (* `lcpArrayBytes (bytes, sa)` computes Kasai's LCP array for `(bytes, sa)` in O(n) time.

     Raises: `Size` if `Word8Vector.length bytes <> Vector.length sa`. *)
  val lcpArrayBytes : Word8Vector.vector * int vector -> int vector

  (* `bwt bytes` computes the Burrows-Wheeler Transform and primary index of `bytes` in O(n) time. *)
  val bwt : Word8Vector.vector -> {bwt : Word8Vector.vector, primaryIndex : int}

  (* `invertBwt {bwt, primaryIndex}` reconstructs the original byte vector in O(n) time via LF-mapping.

     Raises: `Domain` if `primaryIndex` is out of bounds for non-empty `bwt`. *)
  val invertBwt : {bwt : Word8Vector.vector, primaryIndex : int} -> Word8Vector.vector
end
```

### 3. New Shared REPL Pretty Bridge: `lib/pretty/repl` (`PRETTY_REPL`, `D6`, `D12`)

```sml
(* Shared bridge converting `Pretty.doc` layouts into Rune `Compiler.pretty`
   trees with exact Unicode `DisplayWidth.columns` measurement, shared by all
   library `*Repl` modules (`TensorRepl`, `SparseRepl`, `StatsRepl`, `MlRepl`,
   `NnRepl`, `FftRepl`, `AutogradRepl`, `RelRepl`, `CubeRepl`, `ChemRepl`,
   `MeshRepl`, `NlpRepl`, `UnitsRepl`, and `MathRepl`).

   Area: Text and terminals

   Equivalents: Poly/ML `PolyML.PrettyBlock` / `PolyML.addPrettyPrinter`;
   OCaml `Format` printers in `utop`. *)
signature PRETTY_REPL =
sig
  (* `textNode s` builds a `Compiler.pretty` text leaf annotated with `DisplayWidth.columns s` whenever display width differs from byte length. *)
  val textNode : string -> Compiler.pretty

  (* `docToPrettyWith {width, roleName} doc` lays out `doc` at `width` columns and converts every text piece and annotation via `roleName` into a `Compiler.pretty` tree. *)
  val docToPrettyWith : {width : int, roleName : 'role -> string} -> 'role Pretty.doc -> Compiler.pretty

  (* `unitDocToPrettyWith width doc` lays out an unstyled `unit Pretty.doc` at `width` columns into a `Compiler.pretty` tree with accurate Unicode column widths. *)
  val unitDocToPrettyWith : int -> unit Pretty.doc -> Compiler.pretty

  (* `unitDocToPretty doc` renders `doc` at default REPL width (`80` columns) into a `Compiler.pretty` tree. *)
  val unitDocToPretty : unit Pretty.doc -> Compiler.pretty

  (* `defaultWidth` is the default REPL layout column width (`80`). *)
  val defaultWidth : int
end
```

### 4. Lean `lib/tensor/io` Container Codec: `TENSOR_BUNDLE` (`D6`, `D8`)

```sml
(* Bomb-bounded single-file JSON + `.safetensors` model container codec with a
   fixed 24-byte header (`4-byte magic | u32 version | u64 jsonLen | u64 safetensorsLen`),
   RFC 8785 JCS canonical JSON metadata, and streaming header inspection.

   Shared by `MlPersist` (`"RML1"`), `StatsPersist` (`"RST1"`), and `NnCheckpoint`
   (`"RNN1"`).

   Area: Numerical computing and statistics

   Equivalents: HuggingFace `safetensors` + JSON config bundles; ONNX external
   model containers; PyTorch checkpoint archives. *)
signature TENSOR_BUNDLE =
sig
  (* Container magic and version descriptor identifying a domain persistence format. *)
  type format_spec = {
    magic : string,     (* Exact 4-byte ASCII magic tag, e.g. `"RML1"`, `"RST1"`, `"RNN1"`. *)
    version : int,      (* Unsigned 32-bit container format version (`>= 1`). *)
    formatName : string (* Human-readable format name used in diagnostic messages. *)
  }

  (* Decoded container header metadata inspected in O(header) memory. *)
  type header = {
    magic : string,
    version : int,
    jsonBytes : IntInf.int,
    safetensorsBytes : IntInf.int
  }

  (* Decoded JSON document and named tensor payload from a bundle. *)
  type payload = {
    meta : Json.value,
    tensors : (string * DynTensor.t) list
  }

  (* `encode spec payload` encodes `payload` with JCS canonical JSON and `.safetensors` under `spec`.

     Raises: `TensorError.TensorError` with `InvalidFormat` if `#magic spec` is not 4 ASCII bytes or `#version spec <= 0`. *)
  val encode : format_spec -> payload -> Word8Vector.vector

  (* `decode spec lim bytes` validates the 24-byte header, enforces `lim`, and decodes `meta` and `tensors`.

     Raises: `TensorError.TensorError` with `InvalidFormat` or `LimitExceeded`. *)
  val decode : format_spec -> TensorError.limits -> Word8Vector.vector -> payload

  (* `inspectSource spec lim src` validates the 24-byte header from `src` in O(1) memory without reading payloads.

     Raises: `TensorError.TensorError` with `InvalidFormat` or `LimitExceeded`. *)
  val inspectSource : format_spec -> TensorError.limits -> ByteSource.source -> header

  (* `readFile spec lim path` reads and decodes bundle file `path` under `lim` using bounded I/O.

     Raises: `TensorError.TensorError` or `IO.Io`. *)
  val readFile : format_spec -> TensorError.limits -> string -> payload

  (* `writeAtomic spec (path, payload)` atomically encodes and writes `payload` to `path` via `FileIo`.

     Raises: `TensorError.TensorError` or `IO.Io`. *)
  val writeAtomic : format_spec -> string * payload -> unit
end
```

### 5. Relocated Tensor Optimization: `lib/tensor` (`TENSOR_OPTIMIZE`, `D3`)

```sml
(* Continuous nonlinear optimization over `Tensor.f64` parameter tensors:
   L-BFGS, box-constrained L-BFGS-B, orthant-wise L1-regularized OWL-QN, and
   Polak-Ribiere+ conjugate gradients, built over `lib/math/float` `Optimize`.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.optimize.minimize` (`L-BFGS-B`, `CG`);
   PyTorch `torch.optim.LBFGS`; Julia `Optim.jl`. *)
signature TENSOR_OPTIMIZE =
sig
  (* Outcome of a `Tensor.f64` optimization solve. *)
  type opt_result = {
    params : Tensor.f64,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `lbfgs spec` minimizes `objective` over `Tensor.f64` parameters via limited-memory BFGS with strong Wolfe line search.

     Raises: `TensorError.TensorError` on shape/finiteness mismatch or `MathError.Error` on invalid solver parameters. *)
  val lbfgs : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` over `Tensor.f64` subject to elementwise box bounds `lower <= x <= upper`.

     Raises: `TensorError.TensorError` or `MathError.Error` on invalid bounds, shape mismatch, or non-finite values. *)
  val lbfgsB : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    lower : real option vector,
    upper : real option vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` over `Tensor.f64` via Orthant-Wise L-BFGS.

     Raises: `TensorError.TensorError` or `MathError.Error` on invalid weights, shape mismatch, or non-finite values. *)
  val owlqn : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    l1Weights : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` over `Tensor.f64` via Polak-Ribiere+ conjugate gradients with Powell restarts.

     Raises: `TensorError.TensorError` or `MathError.Error` on invalid parameters or non-finite values. *)
  val conjugateGradient : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    gradTol : real,
    maxIter : int
  } -> opt_result
end
```

### 6. Zero-Tensor `lib/math/float` Optimization: `OPTIMIZE` (`D3`, `D9`, `D12`)

```sml
(* Zero-tensor 1D root-finding, bounded 1D scalar minimization, and multivariate
   nonlinear optimization over `real` and `real vector`, unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: SciPy `scipy.optimize` (`brentq`, `minimize_scalar`, `least_squares`,
   `minimize`); GSL `gsl_root` / `gsl_min` / `gsl_multimin`; R `uniroot`, `optimize`, `optim`. *)
signature OPTIMIZE_V4 =
sig
  (* Result of a safeguarded 1D root solve. *)
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a safeguarded 1D bounded scalar minimization. *)
  type min1d_result = {
    argMin : real,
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

  (* `brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` using Brent's method.

     Raises: `MathError.Error` with `Domain` if `f a` and `f b` do not bracket a root or return non-finite values.

     Equivalents: SciPy `scipy.optimize.brentq`; R `uniroot`. *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `brentMin spec` minimizes scalar `f` on closed interval `[a, b]` using Brent's golden-section / parabolic interpolation method (Brent 1973, Ch. 5).

     Raises: `MathError.Error` with `Domain` if `a >= b`, `tol <= 0.0`, `maxIter <= 0`, or `f` returns non-finite values.

     Equivalents: SciPy `scipy.optimize.minimize_scalar(method="bounded")`; R `optimize`. *)
  val brentMin : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> min1d_result

  (* `levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

     Raises: `MathError.Error` on empty initial vector or non-finite residual evaluations.

     Equivalents: SciPy `scipy.optimize.least_squares(method="lm")`; MINPACK `lmdif`. *)
  val levenbergMarquardt : {
    residuals : real vector -> real vector,
    initial : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

     Raises: `MathError.Error` on empty initial vector or non-finite objective evaluations.

     Equivalents: SciPy `scipy.optimize.minimize(method="Nelder-Mead")`; R `optim(method="Nelder-Mead")`. *)
  val nelderMead : {
    objective : real vector -> real,
    initial : real vector,
    step : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgs spec` minimizes `objective` via limited-memory BFGS with analytic gradients and strong Wolfe line search.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, or non-finite values.

     Equivalents: SciPy `scipy.optimize.minimize(method="L-BFGS-B")`; Nocedal-Wright `L-BFGS`. *)
  val lbfgs : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` via Polak-Ribiere+ conjugate gradients and strong Wolfe line search.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, or non-finite values.

     Equivalents: SciPy `scipy.optimize.minimize(method="CG")`. *)
  val conjugateGradient : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    gradTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` subject to box bounds `lower[i] <= x[i] <= upper[i]`.

     Raises: `MathError.Error` on invalid bounds, empty initial vector, or non-finite values.

     Equivalents: SciPy `scipy.optimize.minimize(method="L-BFGS-B")`. *)
  val lbfgsB : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    lower : real option vector,
    upper : real option vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` via Orthant-Wise L-BFGS.

     Raises: `MathError.Error` on invalid weights, empty initial vector, or non-finite values.

     Equivalents: Andrew-Gao (2007) OWL-QN; `liblbfgs` orthant-wise mode. *)
  val owlqn : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    l1Weights : real vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result
end
```

### 7. Unified `lib/math/float` Splines & Regression Bases: `SPLINE` (`D3`, `D5`, `D8`)

```sml
(* Piecewise cubic interpolants (natural, clamped, not-a-knot, Fritsch-Carlson
   monotone PCHIP, Akima) and Cox-de Boor B-spline / natural cubic regression
   basis evaluators shared by `lib/stats` (`StatsFormula`, `Gam`) and `lib/ml`
   (`MlPreproc`), unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: SciPy `scipy.interpolate` (`CubicSpline`, `PchipInterpolator`,
   `Akima1DInterpolator`, `BSpline.design_matrix`); R `splines::bs`, `splines::ns`. *)
signature SPLINE_V4 =
sig
  (* ---- Interpolating splines ---- *)

  (* A fitted one-dimensional piecewise cubic spline interpolant. *)
  type t

  (* Spline boundary condition and slope-estimation strategy. *)
  datatype kind =
      NaturalCubic                 (* Zero second derivatives at both endpoints. *)
    | ClampedCubic of real * real  (* Prescribed endpoint slopes `(dy0, dyn)`. *)
    | NotAKnotCubic                (* Continuous third derivatives at first and last interior knots. *)
    | MonotonePchip                (* Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant. *)
    | Akima                        (* Akima local-slope piecewise cubic interpolant resistant to outliers. *)

  (* `fit kind (xs, ys)` fits a piecewise cubic spline through strictly increasing knots `xs` and values `ys`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid knots. *)
  val fit : kind -> real vector * real vector -> t

  (* `domain s` returns the endpoint knot interval `(xMin, xMax)` of `s`. *)
  val domain : t -> real * real

  (* `eval (s, x)` evaluates `s` at `x` (extrapolating smoothly via the boundary cubic outside `domain s`). *)
  val eval : t * real -> real

  (* `deriv (s, x)` evaluates the exact first derivative `s'(x)` at `x`. *)
  val deriv : t * real -> real

  (* `secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` at `x`. *)
  val secondDeriv : t * real -> real

  (* `sample (s, n)` evaluates `s` at `n` evenly spaced points across `domain s`.

     Raises: `MathError.Error` with `Domain` if `n < 1`. *)
  val sample : t * int -> (real * real) vector

  (* ---- B-spline and natural cubic regression bases ---- *)

  (* Extrapolation policy outside boundary knots `[t_k, t_{m-k-1}]`. *)
  datatype extrap_mode =
      ExtrapZero       (* Evaluate basis functions to `0.0` outside boundary knots. *)
    | ExtrapClamp      (* Clamp `x` to boundary knot interval before evaluation. *)
    | ExtrapLinear     (* Linear Taylor extrapolation using boundary values and first derivatives. *)
    | ExtrapPeriodic   (* Wrap `x` periodically modulo boundary knot span. *)

  (* `clampedKnotVector {interiorKnots, degree, lo, hi}` builds a `(degree + 1)`-clamped non-decreasing B-spline knot vector.

     Raises: `MathError.Error` with `Domain` on negative degree, `lo >= hi`, or unsorted knots. *)
  val clampedKnotVector : {
    interiorKnots : real vector,
    degree : int,
    lo : real,
    hi : real
  } -> real vector

  (* `bsplineBasis {knots, degree, extrap} x` evaluates all `nBasis = length knots - degree - 1` B-spline basis functions at `x` via Cox-de Boor recursion.

     Raises: `MathError.Error` with `Domain` on invalid knots, degree, or non-finite `x`.

     Equivalents: R `splines::bs`; SciPy `BSpline.design_matrix`; scikit-learn `SplineTransformer`. *)
  val bsplineBasis : {
    knots : real vector,
    degree : int,
    extrap : extrap_mode
  } -> real -> real vector

  (* `bsplineBasisAndDerivs {knots, degree, maxDeriv, extrap} x` evaluates B-spline basis values and derivatives up to order `maxDeriv` at `x`.

     Returns a vector of length `maxDeriv + 1` where entry `d` holds the `d`-th derivative vector across all basis functions.

     Raises: `MathError.Error` with `Domain` on invalid knots, degree, `maxDeriv < 0`, or non-finite `x`. *)
  val bsplineBasisAndDerivs : {
    knots : real vector,
    degree : int,
    maxDeriv : int,
    extrap : extrap_mode
  } -> real -> real vector vector

  (* `naturalCubicBasis {knots, includeIntercept} x` evaluates the R `splines::ns` natural cubic regression spline basis at `x` with linear boundary extrapolation.

     Raises: `MathError.Error` with `Domain` if `knots` has fewer than 2 strictly increasing entries or `x` is non-finite.

     Equivalents: R `splines::ns`; Patsy `cr`. *)
  val naturalCubicBasis : {
    knots : real vector,
    includeIntercept : bool
  } -> real -> real vector
end
```

### 8. Extracted External Math Dataset Loader: `lib/math/data` (`MATH_DATA`, `D4`)

```sml
(* Bounded pure-SML loader for optional external mathematical data packages
   (`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`),
   supporting plain-text and bounded `.gz` files with zero hardcoded host paths.

   Moved out of `lib/math/algebra` into `lib/math/data` so all core `lib/math/*`
   libraries remain free of `lib/io` and `lib/compress` dependencies.

   Area: Mathematics

   Equivalents: PARI/GP `datadir`, `read`, `readvec`, `elldata`, `seadata`,
   `galdata`, `galpol`, `nflistdata`, `nftables`. *)
signature MATH_DATA_V4 =
sig
  (* ---- Parsed GP data literals ---- *)

  (* Minimal AST for plain-text GP literal expressions used across external math tables. *)
  datatype datum =
      DInt of IntInf.int
    | DRat of Rational.t
    | DStr of string
    | DVec of datum vector
    | DVecSmall of int vector
    | DVar of string
    | DAdd of datum * datum
    | DSub of datum * datum
    | DMul of datum * datum
    | DPow of datum * int
    | DNeg of datum

  (* Named optional external mathematical dataset packages. *)
  datatype package =
      EllData
    | SeaData
    | GalData
    | GalPol
    | NfListData
    | NfTables

  (* Data-directory configuration passed explicitly to database-backed queries. *)
  type config = {
    dataDir : string option,    (* Explicit root containing `elldata/`, `seadata/`, etc. *)
    budget : MathBudget.t       (* Pre-allocation byte and parse-depth bounds. *)
  }

  (* Default configuration consulting `RUNE_MATH_DATA`, then `PARI_DATADIR`, with zero hardcoded local paths. *)
  val defaultConfig : config

  (* `resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable. *)
  val resolveDataDir : config -> string option

  (* `packageName pkg` returns the package subdirectory name (`"elldata"`, `"seadata"`, etc.). *)
  val packageName : package -> string

  (* `hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable. *)
  val hasPackage : config * package -> bool

  (* `parseDatum (bdg, text)` parses a single GP literal expression under `bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` on syntax or size violation. *)
  val parseDatum : MathBudget.t * string -> datum

  (* `readPackageText (cfg, pkg, relPath)` reads raw UTF-8/ASCII text from `<dataDir>/<pkg>/<relPath>` (transparently decompressing `.gz` under `#maxDataBytes (#budget cfg)` before allocation).

     Raises: `MathError.Error` with `DataMissing` if absent or `Budget` if compressed or uncompressed size exceeds budget. *)
  val readPackageText : config * package * string -> string

  (* `loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) under `cfg`.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageFile : config * package * string -> datum

  (* `loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) as data literals.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageLines : config * package * string -> datum list
end
```

### 9. Relocated & Unified Groebner Bases: `lib/math/poly` (`GROEBNER`, `D4`)

```sml
(* Multivariate polynomial Groebner bases (Buchberger with Gebauer-Moller
   criteria, Sugar selection, reduced bases, cofactor certificates, and ideal
   operations) relocated from `lib/logic` into `lib/math/poly` and unified over
   `MathAlg.FIELD`, `RingCtx.field_ctx`, `MPoly.mono`, `MathError.Error`, and
   `MathBudget.t`.

   Area: Mathematics

   Equivalents: Singular `std`/`groebner`; SageMath `Ideal.groebner_basis`;
   SymPy `sympy.polys.polytools.groebner`; Magma `GroebnerBasis`. *)
signature GROEBNER_V4 =
sig
  (* Coefficient field element type. *)
  type coeff

  (* Monomial exponent tuple shared directly with `MPoly.mono`. *)
  type mono = MPoly.mono

  (* Monomial ordering over `n` indeterminates. *)
  datatype mono_order =
      Lex                                    (* Pure lexicographic order (`x_0 > x_1 > ...`). *)
    | GrLex                                  (* Graded lexicographic order. *)
    | GrevLex                                (* Graded reverse lexicographic order. *)
    | Block of int * mono_order * mono_order (* Elimination block order over first `k` variables. *)
    | Weighted of int vector * mono_order    (* Positive weight vector with tie-breaking order. *)

  (* Sparse canonical multivariate polynomial sorted descending by `mono_order`. *)
  type poly

  (* Polynomial ring descriptor pairing `MPoly.ring_spec` variables with a monomial order. *)
  type ring = {spec : MPoly.ring_spec, order : mono_order}

  (* Explicit Buchberger resource ceilings derived from or paired with `MathBudget.t`. *)
  type budget = {
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Checkable ideal-membership certificate `dividend = sum_i q_i * g_i + remainder`. *)
  type cofactor_cert = {
    dividend : poly,
    divisors : poly list,
    quotients : poly list,
    remainder : poly
  }

  (* Outcome of Buchberger's algorithm. *)
  datatype basis_result =
      ReducedBasis of {
        basis : poly list,
        sPolysReduced : int,
        pairsSkipped : int
      }
    | BudgetExhausted of {
        partialBasis : poly list,
        sPolysReduced : int,
        reason : string
      }

  (* Default workstation Buchberger budget. *)
  val defaultBudget : budget

  (* `fromMPoly (r, p)` converts an `MPoly.mpoly` into `poly` ordered under `r`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs disagree. *)
  val fromMPoly : ring * coeff MPoly.mpoly -> poly

  (* `toMPoly (ctx, p)` converts `p` back to an `MPoly.mpoly` over `ctx`. *)
  val toMPoly : coeff RingCtx.ring_ctx * poly -> coeff MPoly.mpoly

  (* `fromTerms (r, terms)` builds a canonical sorted polynomial in `r`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on invalid monomials. *)
  val fromTerms : ring * (coeff * mono) list -> poly

  (* `toTerms p` extracts descending `(coeff, mono)` pairs. *)
  val toTerms : poly -> (coeff * mono) list

  (* `zero r` returns the zero polynomial in `r`. *)
  val zero : ring -> poly

  (* `one r` returns the multiplicative identity polynomial in `r`. *)
  val one : ring -> poly

  (* `isZero p` returns `true` iff `p` has no non-zero terms. *)
  val isZero : poly -> bool

  (* `add (a, b)` returns `a + b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val add : poly * poly -> poly

  (* `sub (a, b)` returns `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val sub : poly * poly -> poly

  (* `mul (a, b)` returns `a * b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val mul : poly * poly -> poly

  (* `divMod (f, gs)` performs multivariate division with remainder, returning a checkable `cofactor_cert`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val divMod : poly * poly list -> cofactor_cert

  (* `verifyCofactor cert` independently checks `dividend = sum_i q_i * g_i + remainder`. *)
  val verifyCofactor : cofactor_cert -> bool

  (* `groebnerWith bdg (r, gens)` computes the reduced Groebner basis of `<gens>` in `r` under `bdg`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain`. *)
  val groebnerWith : budget -> ring * poly list -> basis_result

  (* `groebner (r, gens)` computes the reduced Groebner basis using `defaultBudget`. *)
  val groebner : ring * poly list -> basis_result

  (* `isMember (gb, f)` tests whether `f` lies in `<gb>` given reduced Groebner basis `gb`. *)
  val isMember : poly list * poly -> bool

  (* `eliminateWith bdg (r, gens, elimCount)` computes the elimination ideal `<gens> intersect K[x_elimCount, ..., x_{n-1}]`. *)
  val eliminateWith : budget -> ring * poly list * int -> basis_result

  (* `toString p` formats `p` in canonical ASCII notation. *)
  val toString : poly -> string
end
```

### 10. Unified Statistics Core Errors & Limits: `lib/stats/core` (`STATS_ERROR`, `STATS_LIMITS`, `D5`, `D12`)

```sml
(* Structured diagnostic error codes and exception shared across `lib/stats/core`,
   `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.stats` exceptions; R `stop()` condition classes. *)
signature STATS_ERROR_V4 =
sig
  (* Diagnostic error classification for distributions, descriptive statistics, statistical modeling, and codecs. *)
  datatype error_code =
      InvalidConfig        (* Configuration, hyperparameter, or option record is invalid. *)
    | InvalidInput         (* Input vector, scalar argument, or parameter value is invalid. *)
    | ShapeMismatch        (* Sample count, feature count, group count, or tensor shape mismatch. *)
    | NonFiniteInput       (* Input contains `NaN` or `Inf` where finite values are required. *)
    | EmptyData            (* Input dataset, sample vector, or design matrix is empty. *)
    | InsufficientData     (* Too few observations or degrees of freedom for the requested procedure. *)
    | RankDeficient        (* Design matrix is rank-deficient or collinear where full rank is required. *)
    | SingularMatrix       (* Matrix is singular, numerically non-invertible, or not positive definite. *)
    | ConvergenceFailure   (* Iterative optimizer, IRLS, EM, or solver failed to converge. *)
    | NonStationary        (* Time-series or ARMA/GARCH parameters violate stationarity or invertibility. *)
    | InvalidFormula       (* Malformed or unsupported Wilkinson/R statistical formula string. *)
    | InvalidDistribution  (* Distribution or copula parameters or support values are out of domain. *)
    | LimitExceeded        (* Pre-allocation size, depth, term, lag, iteration, or byte limit exceeded. *)
    | InvalidFormat        (* Corrupted or unsupported serialized model, CSV, or JSON payload. *)
    | UnsupportedOperation (* Requested operation is not supported for this model or mode. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised across `lib/stats/core` and `lib/stats*`. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end

(* Pre-allocation resource bounds for statistical modeling, MCMC, formulas, and
   codecs in `lib/stats*`, following Rune's canonical `<Lib>Limits` convention.

   Area: Numerical computing and statistics *)
signature STATS_LIMITS =
sig
  (* Resource ceilings protecting statistical procedures and codecs against adversarial inputs. *)
  type t = {
    maxSamples : int,
    maxFeatures : int,
    maxGroups : int,
    maxChains : int,
    maxDraws : int,
    maxTreeDepth : int,
    maxFormulaDepth : int,
    maxFormulaTerms : int,
    maxLag : int,
    maxOrder : int,
    maxIter : int,
    maxExactStates : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int
  }

  (* Default workstation resource limits. *)
  val default : t

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous limits for trusted large-scale statistical runs. *)
  val unlimited : t

  (* `validate lim` checks that every cap in `lim` is strictly positive.

     Raises: `StatsError.Error` with `InvalidConfig` if any cap is `<= 0`. *)
  val validate : t -> unit
end
```

### 11. Zero-Tensor Descriptive Statistics: `lib/stats/core` (`STATS_DESC`, `D5`, `D3`)

```sml
(* Zero-tensor, zero-`LinAlg` descriptive statistics in `lib/stats/core`:
   Hyndman-Fan R1..R9 quantiles, Tukey notched boxplots, histograms, 1D/2D KDE,
   ECDF with DKW bands, Q-Q plots, correlation/covariance matrices over
   `RealVector.vector vector`, simple OLS/polynomial fits, and Cleveland LOESS.

   Area: Numerical computing and statistics

   Equivalents: R `stats` (`quantile`, `density`, `ecdf`, `cov`, `cor`, `loess`);
   NumPy `percentile`/`histogram`/`cov`; SciPy `scipy.stats`. *)
signature STATS_DESC =
sig
  (* Hyndman and Fan (1996) sample quantile estimator definitions (`R1`..`R9`). *)
  datatype quantile_type = R1 | R2 | R3 | R4 | R5 | R6 | R7 | R8 | R9

  (* Histogram bin-width or edge-selection strategy. *)
  datatype bin_rule =
      FreedmanDiaconis
    | Scott
    | Sturges
    | Doane
    | FixedBins of int
    | ExplicitEdges of real vector

  (* Kernel function for one-dimensional kernel density estimation. *)
  datatype kernel =
      GaussianKernel
    | EpanechnikovKernel
    | TriangularKernel
    | CosineKernel

  (* Bandwidth selection strategy for one-dimensional kernel density estimation. *)
  datatype bw_rule =
      Silverman
    | SheatherJones
    | ScottBw
    | FixedBw of real

  (* Comprehensive univariate descriptive summary statistics. *)
  type summary = {
    n : int,
    mean : real,
    variance : real,
    sd : real,
    skewness : real,
    kurtosis : real,
    min : real,
    q25 : real,
    median : real,
    q75 : real,
    max : real,
    iqr : real,
    mad : real
  }

  (* Tukey five-number summary, 1.5*IQR retracted whiskers, 95% median notches, and sorted outliers. *)
  type boxplot_stats = {
    n : int,
    loWhisker : real,
    q25 : real,
    median : real,
    q75 : real,
    hiWhisker : real,
    notchLo : real,
    notchHi : real,
    outliers : real vector
  }

  (* Simple 1D ordinary least-squares regression fit with 95% CI/PI predictor. *)
  type ols_fit = {
    intercept : real,
    slope : real,
    rSquared : real,
    adjRSquared : real,
    residualSe : real,
    df : int,
    slopeSe : real,
    slopeTStat : real,
    slopePValue : real,
    predict : real -> {
      mean : real,
      ci95Lo : real,
      ci95Hi : real,
      pi95Lo : real,
      pi95Hi : real
    }
  }

  (* Cleveland (1979) locally weighted scatterplot smoothing fit. *)
  type loess_fit = {
    span : real,
    degree : int,
    robustIters : int,
    eval : real -> {mean : real, se : real}
  }

  (* `summarize xs` computes Welford-centered moments, quartiles, IQR, and MAD of `xs`.

     Raises: `StatsError.Error` with `EmptyData` or `NonFiniteInput`. *)
  val summarize : real vector -> summary

  (* `quantile kind (xs, p)` computes the Hyndman-Fan `kind` sample quantile at `p in [0, 1]`.

     Raises: `StatsError.Error` with `EmptyData`, `NonFiniteInput`, or `InvalidInput`. *)
  val quantile : quantile_type -> real vector * real -> real

  (* `quantiles kind (xs, ps)` computes sample quantiles for all probabilities in `ps` in a single sort pass.

     Raises: `StatsError.Error` on invalid sample or probabilities. *)
  val quantiles : quantile_type -> real vector * real vector -> real vector

  (* `boxplot xs` computes Tukey boxplot whiskers, 95% notches, and outliers of `xs`.

     Raises: `StatsError.Error` with `EmptyData` or `NonFiniteInput`. *)
  val boxplot : real vector -> boxplot_stats

  (* `histogram rule xs` bins `xs` according to `rule` into edges, counts, and densities.

     Raises: `StatsError.Error` on invalid rule or sample data. *)
  val histogram : bin_rule -> real vector -> {
    edges : real vector,
    counts : int vector,
    densities : real vector
  }

  (* `corPearson (xs, ys)` computes the sample Pearson correlation coefficient of `(xs, ys)`.

     Raises: `StatsError.Error` on shape mismatch, insufficient data, or zero variance. *)
  val corPearson : real vector * real vector -> real

  (* `corSpearman (xs, ys)` computes the sample Spearman rank correlation coefficient of `(xs, ys)`.

     Raises: `StatsError.Error` on shape mismatch, insufficient data, or zero variance. *)
  val corSpearman : real vector * real vector -> real

  (* `covMatrix cols` computes the sample covariance matrix across equal-length variable vectors without requiring `Tensor` or `LinAlg`.

     Raises: `StatsError.Error` on empty columns, mismatched lengths, or non-finite values. *)
  val covMatrix : real vector vector -> RealVector.vector vector

  (* `corMatrix cols` computes the sample Pearson correlation matrix across variable vectors.

     Raises: `StatsError.Error` on empty columns, mismatched lengths, or zero-variance columns. *)
  val corMatrix : real vector vector -> RealVector.vector vector

  (* `ols (xs, ys)` fits a simple 1D ordinary least-squares line `y = intercept + slope * x`.

     Raises: `StatsError.Error` on shape mismatch, insufficient data, or degenerate `xs`. *)
  val ols : real vector * real vector -> ols_fit

  (* `loess {span, degree, robustIters} (xs, ys)` fits a 1D Cleveland LOESS smoother.

     Raises: `StatsError.Error` on invalid parameters or degenerate inputs. *)
  val loess : {span : real, degree : int, robustIters : int} -> real vector * real vector -> loess_fit
end
```

### 12. Extended 3D Spatial Acceleration: `lib/geom3d` (`GEOM3D_SPATIAL`, `D6`, `D7`, `D9`)

```sml
(* 3D spatial acceleration structures: uniform spatial hash grid, periodic
   triclinic neighbor grid, exact median-split 3D KD-tree, and adaptive 3D
   point/bounding-box Octree shared by `lib/geom3d`, `lib/mesh`, `lib/astro`,
   and `lib/chem`.

   Area: Graphics

   Equivalents: SciPy `scipy.spatial.cKDTree`; CGAL `Kd_tree` / `Octree`;
   nanoflann; `lib/geom2d` `Geom2dSpatial`. *)
signature GEOM3D_SPATIAL_V4 =
sig
  (* ---- Types ---- *)

  (* Uniform voxel hash grid over 3D `(id, point3)` items. *)
  type cell_grid

  (* Periodic triclinic neighbor grid over 3D `(id, point3)` items. *)
  type periodic_grid

  (* Balanced 3D KD-tree over `(id, point3)` items supporting exact k-NN and radius queries. *)
  type kdtree

  (* Adaptive 3D Octree over `(id, box3)` items supporting ray, box, and nearest-point queries. *)
  type octree

  (* Possibly triclinic unit cell spanned by basis vectors `a`, `b`, `c`. *)
  type cell_box = {
    a : Geom3d.vec3,
    b : Geom3d.vec3,
    c : Geom3d.vec3,
    periodic : bool * bool * bool
  }

  (* ---- Uniform cell grid and periodic grid ---- *)

  (* `buildCellGrid cellSize pts` constructs a uniform 3D spatial hash grid.

     Raises: `Domain` if `cellSize <= 0.0` or any coordinate is non-finite. *)
  val buildCellGrid : real -> (int * Geom3d.point3) vector -> cell_grid

  (* `queryRadius (grid, center, radius)` returns `(id, dist)` for all points within `radius` of `center`.

     Raises: `Domain` if `radius < 0.0` or coordinates are non-finite. *)
  val queryRadius : cell_grid * Geom3d.point3 * real -> (int * real) list

  (* `queryBox (grid, box)` returns caller IDs of points inside or on the boundary of `box`. *)
  val queryBox : cell_grid * Geom3d.box3 -> int list

  (* `queryPairsWithin (grid, cutoff)` returns `(idA, idB, dist)` for all distinct pairs within `cutoff`. *)
  val queryPairsWithin : cell_grid * real -> (int * int * real) list

  (* `nearestK (grid, center, k)` returns up to `k` nearest `(id, dist)` pairs sorted by distance. *)
  val nearestK : cell_grid * Geom3d.point3 * int -> (int * real) list

  (* `buildPeriodicGrid (box, cellSize) pts` builds a periodic neighbor grid in triclinic cell `box`. *)
  val buildPeriodicGrid : cell_box * real -> (int * Geom3d.point3) vector -> periodic_grid

  (* `queryPeriodicPairs (grid, cutoff)` returns canonical periodic half-pairs within `cutoff`. *)
  val queryPeriodicPairs : periodic_grid * real -> {
    i : int, j : int, shift : int * int * int, dist : real
  } list

  (* ---- Balanced 3D KD-tree ---- *)

  (* `buildKdTree pts` builds a balanced median-split 3D KD-tree over `(id, point3)` items.

     Raises: `Domain` if any point contains non-finite coordinates.

     Equivalents: SciPy `scipy.spatial.cKDTree`; nanoflann `KDTreeSingleIndexAdaptor`. *)
  val buildKdTree : (int * Geom3d.point3) vector -> kdtree

  (* `kdSize tree` returns the number of indexed points in `tree`. *)
  val kdSize : kdtree -> int

  (* `kdNearest (tree, query)` returns `SOME (id, dist)` for the closest point to `query`, or `NONE` if `tree` is empty. *)
  val kdNearest : kdtree * Geom3d.point3 -> (int * real) option

  (* `kdNearestK (tree, query, k)` returns up to `k` nearest `(id, dist)` pairs sorted ascending by distance.

     Raises: `Domain` if `k < 0` or `query` is non-finite. *)
  val kdNearestK : kdtree * Geom3d.point3 * int -> (int * real) list

  (* `kdQueryRadius (tree, center, radius)` returns all `(id, dist)` pairs with Euclidean distance `<= radius` sorted ascending.

     Raises: `Domain` if `radius < 0.0` or coordinates are non-finite. *)
  val kdQueryRadius : kdtree * Geom3d.point3 * real -> (int * real) list

  (* `kdQueryBox (tree, box)` returns caller IDs of all points contained in `box`. *)
  val kdQueryBox : kdtree * Geom3d.box3 -> int list

  (* ---- Adaptive 3D Octree ---- *)

  (* `buildOctree {maxDepth, maxLeafItems} items` builds an adaptive 3D Octree over `(id, box3)` items.

     Raises: `Domain` if `maxDepth <= 0`, `maxLeafItems <= 0`, or any box contains non-finite coordinates. *)
  val buildOctree : {maxDepth : int, maxLeafItems : int} -> (int * Geom3d.box3) vector -> octree

  (* `octreeBounds tree` returns the root bounding box of `tree`, or `NONE` if empty. *)
  val octreeBounds : octree -> Geom3d.box3 option

  (* `octreeQueryBox (tree, box)` returns sorted deduplicated caller IDs whose bounds intersect `box`. *)
  val octreeQueryBox : octree * Geom3d.box3 -> int list

  (* `octreeQuerySphere (tree, center, radius)` returns sorted deduplicated caller IDs whose bounds intersect the sphere `(center, radius)`.

     Raises: `Domain` if `radius < 0.0` or coordinates are non-finite. *)
  val octreeQuerySphere : octree * Geom3d.point3 * real -> int list

  (* `octreeQueryRay (tree, origin, dir, tMax)` returns candidate caller IDs whose boxes are hit by ray `origin + t * dir` for `0 <= t <= tMax`. *)
  val octreeQueryRay : octree * Geom3d.point3 * Geom3d.vec3 * real -> int list
end
```

### 13. Shared Visualization Text, Legends & 2D Labeling: `lib/viz` (`VIZ_TEXT`, `VIZ_LABEL`, `D11`)

```sml
(* Shared text layout, legend placement enums, and 2D collision-free greedy +
   simulated-annealing label placement unified across `lib/viz`, `lib/plot`,
   `lib/graphviz`, `lib/gis/viz`, and all domain visualization companions.

   Area: Graphics

   Equivalents: D3 `d3-force` label placement; Mapbox/MapLibre collision index;
   Matplotlib `adjustText`; ggplot2 `ggrepel`. *)
signature VIZ_TEXT =
sig
  (* Canonical legend placement position shared by `Plot`, `GraphViz`, and `GeoMap`. *)
  datatype legend_pos =
      LegendNone
    | LegendTopRight
    | LegendTopLeft
    | LegendBottomRight
    | LegendBottomLeft
    | LegendOutsideRight
    | LegendOutsideBottom

  (* Standard raster export configuration shared across all visualization libraries. *)
  type image_options = {
    dpi : real,
    supersample : int
  }

  (* Default raster export options (`dpi = 144.0`, `supersample = 1`). *)
  val defaultImageOptions : image_options

  (* `layoutText cfg text` shapes single-line or wrapped `text` using `FontLayout.layoutParagraph` under `theme`. *)
  val layoutText : {
    book : FontBook.t,
    theme : VizTheme.t,
    sizePt : real,
    maxWidthPt : real option,
    align : FontLayout.align,
    tabularNums : bool
  } -> string -> FontLayout.paragraph

  (* `drawText cfg text` shapes and builds a positioned `Draw.Paragraph` node with optional horizontal/vertical anchor alignment (`0.0` = left/top, `0.5` = center, `1.0` = right/bottom). *)
  val drawText : {
    book : FontBook.t,
    theme : VizTheme.t,
    sizePt : real,
    color : Color.t,
    origin : Geom2d.point,
    anchorX : real,
    anchorY : real,
    maxWidthPt : real option,
    align : FontLayout.align,
    tabularNums : bool
  } -> string -> Draw.node

  (* `haloNode {haloColor, haloWidthPt, node}` wraps text `node` with a soft legible outline halo. *)
  val haloNode : {haloColor : Color.t, haloWidthPt : real, node : Draw.node} -> Draw.node
end

(* Shared 2D collision-free label placement solver using `Geom2dSpatial` R-tree
   overlap queries and deterministic greedy + simulated-annealing refinement,
   shared by `GraphLabel` (`lib/graphviz`) and `GeoLabel` (`lib/gis/viz`).

   Area: Graphics *)
signature VIZ_LABEL =
sig
  (* Candidate placement slot relative to an anchor point. *)
  type candidate = {
    origin : Geom2d.point,
    bbox : Geom2d.box,
    penalty : real
  }

  (* Input label placement request with pre-measured dimensions and ordered candidate slots. *)
  type item = {
    id : int,
    priority : real,
    candidates : candidate vector
  }

  (* Resolved placement selecting a winning candidate slot (or suppressing the label on unresolvable conflict). *)
  type placement = {
    id : int,
    candidateIndex : int,
    origin : Geom2d.point,
    bbox : Geom2d.box
  }

  (* Placement algorithm configuration. *)
  type options = {
    obstacles : Geom2d.box vector, (* Fixed obstacle boxes labels should avoid overlapping. *)
    bounds : Geom2d.box option,    (* Optional viewport clipping box. *)
    paddingPt : real,              (* Extra spacing inflated around each label box. *)
    annealIterations : int,        (* Simulated annealing refinement iterations (`0` = greedy only). *)
    seed : Word64.word,            (* Deterministic SplitMix64 seed for annealing. *)
    allowDrop : bool               (* When `true`, suppress lower-priority labels that cannot fit cleanly. *)
  }

  (* Default deterministic placement options (`paddingPt = 2.0`, `annealIterations = 200`, `allowDrop = true`). *)
  val defaultOptions : options

  (* `place opts items` solves 2D collision-free label placement over `items` respecting `opts`.

     Returns placed labels sorted by `#id`. *)
  val place : options -> item vector -> placement list
end
```

### 14. Pure Tensor Forward Kernels: `lib/nn` (`NN_OPS`, `D8`)

```sml
(* Pure tensor-level neural network forward kernels dispatched through
   `NnBackend`, decoupled from `Autograd.var` so `NnLayer`/`Autograd`,
   `OnnxRuntime`, `LlmRuntime`, and `lib/nn/whisper` (`SpeechWhisper`) share
   one canonical set of kernels and accelerator hooks.

   Area: Machine learning and NLP

   Equivalents: PyTorch `torch.nn.functional`; Flax/JAX `jax.nn`;
   ONNX Runtime operator kernels; ggml forward ops. *)
signature NN_OPS =
sig
  (* ---- Activations ---- *)

  (* `relu x` computes elementwise `max(0, x)` over floating-point tensor `x`. *)
  val relu : 'a Tensor.t -> 'a Tensor.t

  (* `gelu {approximate} x` computes exact (`erf`) or tanh-approximate GELU activation. *)
  val gelu : {approximate : bool} -> 'a Tensor.t -> 'a Tensor.t

  (* `silu x` computes SiLU / Swish activation `x * sigmoid(x)`. *)
  val silu : 'a Tensor.t -> 'a Tensor.t

  (* `sigmoid x` computes elementwise logistic sigmoid `1 / (1 + exp(-x))`. *)
  val sigmoid : 'a Tensor.t -> 'a Tensor.t

  (* `softmax {axis} x` computes numerically stable log-sum-exp softmax along `axis`.

     Raises: `NnError.Error` with `InvalidArgument` if `axis` is out of range. *)
  val softmax : {axis : int} -> 'a Tensor.t -> 'a Tensor.t

  (* ---- Linear, embedding, and convolution kernels ---- *)

  (* `linear {weight, bias} x` computes affine projection `x W^T + bias` via `Blas.gemm`.

     Raises: `NnError.Error` with `ShapeMismatch` on incompatible trailing dimensions. *)
  val linear : {weight : 'a Tensor.t, bias : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t

  (* `embedding {paddingIdx} (weight, indices)` gathers rows of `weight` at `indices`.

     Raises: `NnError.Error` with `ShapeMismatch` or `InvalidArgument` on out-of-range indices. *)
  val embedding : {paddingIdx : int option} -> 'a Tensor.t * Tensor.i64 -> 'a Tensor.t

  (* `conv1d cfg (input, weight, bias)` computes 1-D convolution `(N, C_in, L) -> (N, C_out, L_out)`.

     Raises: `NnError.Error` with `ShapeMismatch` or `InvalidArgument`. *)
  val conv1d : {
    stride : int,
    padding : int,
    dilation : int,
    groups : int
  } -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -> 'a Tensor.t

  (* `conv2d cfg (input, weight, bias)` computes 2-D convolution dispatching through `NnBackend.currentBackend ()`.

     Raises: `NnError.Error` with `ShapeMismatch` or `InvalidArgument`. *)
  val conv2d : {
    stride : int * int,
    padding : int * int,
    dilation : int * int,
    groups : int
  } -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -> 'a Tensor.t

  (* ---- Normalization ---- *)

  (* `layerNorm {eps, weight, bias} x` normalizes over the trailing axes matching `weight` (or last axis when `NONE`).

     Raises: `NnError.Error` with `ShapeMismatch` or `InvalidArgument`. *)
  val layerNorm : {
    eps : real,
    weight : 'a Tensor.t option,
    bias : 'a Tensor.t option
  } -> 'a Tensor.t -> 'a Tensor.t

  (* `rmsNorm {eps, weight} x` applies Root-Mean-Square normalization along the last axis.

     Raises: `NnError.Error` with `ShapeMismatch` or `InvalidArgument`. *)
  val rmsNorm : {eps : real, weight : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t

  (* `groupNorm {numGroups, eps, weight, bias} x` applies Group Normalization over channel axis 1.

     Raises: `NnError.Error` with `ShapeMismatch` or `InvalidArgument`. *)
  val groupNorm : {
    numGroups : int,
    eps : real,
    weight : 'a Tensor.t option,
    bias : 'a Tensor.t option
  } -> 'a Tensor.t -> 'a Tensor.t

  (* ---- Positional encodings and attention ---- *)

  (* `rotaryEmbedding {theta, positionOffset, interleaved} x` applies RoPE rotations to `(..., seqLen, headDim)` tensor `x`.

     Raises: `NnError.Error` with `ShapeMismatch` if `headDim` is odd. *)
  val rotaryEmbedding : {
    theta : real,
    positionOffset : int,
    interleaved : bool
  } -> 'a Tensor.t -> 'a Tensor.t

  (* `sinusoidalPosEmb {maxLen, dim, dtype}` generates Transformer/Whisper sinusoidal positional embeddings of shape `[maxLen, dim]`.

     Raises: `NnError.Error` with `InvalidArgument` if `maxLen <= 0` or `dim` is odd. *)
  val sinusoidalPosEmb : {
    maxLen : int,
    dim : int,
    dtype : 'a TensorDtype.dtype
  } -> 'a Tensor.t

  (* `scaledDotProductAttention {scale, mask, causal} (q, k, v)` computes multi-head scaled dot-product attention dispatching through `NnBackend.currentBackend ()`.

     Raises: `NnError.Error` with `ShapeMismatch` on incompatible `(q, k, v)` shapes. *)
  val scaledDotProductAttention : {
    scale : real option,
    mask : 'a Tensor.t option,
    causal : bool
  } -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
```

### 15. Incremental Streaming Tokenizer Decoder: `lib/nlp/tokenizers` (`TOKENIZER_STREAM`, `D8`)

```sml
(* Incremental UTF-8-safe streaming token decoder for `lib/nlp/tokenizers`,
   reused by `lib/nn/llm` (`NnTokenizer`) and `lib/nn/whisper` (`SpeechWhisper`)
   so multi-byte UTF-8 byte-level BPE sequences never emit torn replacement
   characters mid-stream.

   Area: Machine learning and NLP

   Equivalents: HuggingFace `tokenizers::DecodeStream`; `llama.cpp` piece
   streaming decoder; Python `transformers.TextIteratorStreamer`. *)
signature TOKENIZER_STREAM =
sig
  (* Mutable or persistent incremental UTF-8-safe token decode state. *)
  type stream

  (* `newStream {skipSpecialTokens} tok` initializes an empty incremental decode stream for `tok`. *)
  val newStream : {skipSpecialTokens : bool} -> Tokenizer.t -> stream

  (* `feedToken (st, tokenId)` advances `st` by `tokenId`, returning any newly completed valid UTF-8 text prefix and the updated stream state.

     Incomplete trailing UTF-8 byte sequences are buffered until subsequent tokens complete them or `flushStream` is called. *)
  val feedToken : stream * int -> string * stream

  (* `feedTokens (st, tokenIds)` feeds a list of token IDs sequentially, returning all newly emitted valid UTF-8 text and the updated state. *)
  val feedTokens : stream * int list -> string * stream

  (* `flushStream st` flushes any remaining buffered bytes (replacing truncated trailing UTF-8 sequences with U+FFFD) and resets the buffer. *)
  val flushStream : stream -> string * stream
end
```

### 16. Fixed Unit-Aware Autodiff: `lib/units/tensor` (`UNIT_AUTOGRAD`, `D12`)

```sml
(* Unit-aware forward-mode (`Dual`), second-order hyper-dual (`hyper_qty`), and
   reverse-mode (`Autograd`) automatic differentiation with exact derivative
   units, fixing missing `hyperConst`/`hyperScale`/`hyperNeg` constructors and
   hiding `Autograd.tape` from user callbacks.

   Area: Science and engineering

   Equivalents: Pint + JAX/PyTorch autograd; Julia `Unitful.jl` + `ForwardDiff.jl`. *)
signature UNIT_AUTOGRAD_V4 =
sig
  (* First-order forward-mode dual physical quantity tracking primal and tangent units. *)
  type dual_qty

  (* Second-order hyper-dual physical quantity tracking primal, first, and mixed second derivative units. *)
  type hyper_qty

  (* Reverse-mode traced unit tensor variable. *)
  type var_qty

  (* ---- Forward-Mode Scalar Dual Quantities ---- *)

  (* `dualVar q` seeds an independent differentiable scalar `q`. *)
  val dualVar : Quantity.t -> dual_qty

  (* `dualConst q` lifts constant quantity `q` with zero derivative. *)
  val dualConst : Quantity.t -> dual_qty

  (* `dualPrimal d` extracts the primal `Quantity.t` of `d`. *)
  val dualPrimal : dual_qty -> Quantity.t

  (* `dualDeriv d` extracts the first derivative `Quantity.t`. *)
  val dualDeriv : dual_qty -> Quantity.t

  (* `dualAdd (a, b)` adds compatible dual quantities. *)
  val dualAdd : dual_qty * dual_qty -> dual_qty

  (* `dualSub (a, b)` subtracts `b` from `a`. *)
  val dualSub : dual_qty * dual_qty -> dual_qty

  (* `dualMul (a, b)` multiplies dual quantities via the product rule. *)
  val dualMul : dual_qty * dual_qty -> dual_qty

  (* `dualDiv (a, b)` divides `a` by `b` via the quotient rule. *)
  val dualDiv : dual_qty * dual_qty -> dual_qty

  (* `dualScale (k, d)` scales `d` by dimensionless constant `k`. *)
  val dualScale : real * dual_qty -> dual_qty

  (* `dualNeg d` negates `d`. *)
  val dualNeg : dual_qty -> dual_qty

  (* `dualPow (d, n)` raises `d` to integer power `n`. *)
  val dualPow : dual_qty * int -> dual_qty

  (* `dualSqrt d` computes `sqrt(d)` halving primal unit exponents. *)
  val dualSqrt : dual_qty -> dual_qty

  (* `dualSin d` computes `sin(d)` for an angular or dimensionless quantity. *)
  val dualSin : dual_qty -> dual_qty

  (* `dualCos d` computes `cos(d)` for an angular or dimensionless quantity. *)
  val dualCos : dual_qty -> dual_qty

  (* `dualExp d` computes `exp(d)` for a plain dimensionless quantity. *)
  val dualExp : dual_qty -> dual_qty

  (* `dualLn d` computes `ln(d)` for a plain dimensionless quantity. *)
  val dualLn : dual_qty -> dual_qty

  (* `diffScalar f x` computes `{value, deriv}` at `x` with `unit(deriv) = unit(value) / unit(x)`. *)
  val diffScalar : (dual_qty -> dual_qty) -> Quantity.t -> {value : Quantity.t, deriv : Quantity.t}

  (* ---- Second-Order Hyper-Dual Quantities ---- *)

  (* `hyperConst q` lifts a constant physical quantity `q` with zero first and second derivatives. *)
  val hyperConst : Quantity.t -> hyper_qty

  (* `hyperScale (k, h)` scales `h` by dimensionless constant `k`. *)
  val hyperScale : real * hyper_qty -> hyper_qty

  (* `hyperNeg h` negates `h`. *)
  val hyperNeg : hyper_qty -> hyper_qty

  (* `hyperAdd (a, b)` adds two hyper-dual quantities. *)
  val hyperAdd : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperSub (a, b)` subtracts two hyper-dual quantities. *)
  val hyperSub : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperMul (a, b)` multiplies two hyper-dual quantities. *)
  val hyperMul : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperDiv (a, b)` divides two hyper-dual quantities. *)
  val hyperDiv : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperPow (h, n)` raises hyper-dual quantity `h` to integer power `n`. *)
  val hyperPow : hyper_qty * int -> hyper_qty

  (* `hyperSqrt h` computes `sqrt(h)` halving primal unit exponents. *)
  val hyperSqrt : hyper_qty -> hyper_qty

  (* `hyperSin h` computes `sin(h)` for an angular or dimensionless hyper-dual quantity. *)
  val hyperSin : hyper_qty -> hyper_qty

  (* `hyperCos h` computes `cos(h)` for an angular or dimensionless hyper-dual quantity. *)
  val hyperCos : hyper_qty -> hyper_qty

  (* `hyperExp h` computes `exp(h)` for a plain dimensionless hyper-dual quantity. *)
  val hyperExp : hyper_qty -> hyper_qty

  (* `hyperLn h` computes `ln(h)` for a plain dimensionless hyper-dual quantity. *)
  val hyperLn : hyper_qty -> hyper_qty

  (* `hyperDiff2 f (x, y)` evaluates mixed second partial `d^2 f / (dx dy)` with exact unit `unit(f) / (unit(x) * unit(y))`. *)
  val hyperDiff2 : (hyper_qty * hyper_qty -> hyper_qty) -> Quantity.t * Quantity.t -> {
    value : Quantity.t,
    dfDx : Quantity.t,
    dfDy : Quantity.t,
    d2fDxDy : Quantity.t
  }

  (* ---- Reverse-Mode Traced Unit Tensors ---- *)

  (* `varConst ut` wraps `ut` as an untracked constant variable. *)
  val varConst : UnitTensor.f64 -> var_qty

  (* `varPrimal v` extracts the primal `UnitTensor.f64` of `v`. *)
  val varPrimal : var_qty -> UnitTensor.f64

  (* `varUnit v` returns the physical `Unit.t` of `v`. *)
  val varUnit : var_qty -> Unit.t

  (* `varAdd (a, b)` adds two traced unit tensor variables. *)
  val varAdd : var_qty * var_qty -> var_qty

  (* `varSub (a, b)` subtracts two traced unit tensor variables. *)
  val varSub : var_qty * var_qty -> var_qty

  (* `varMul (a, b)` multiplies two traced unit tensor variables. *)
  val varMul : var_qty * var_qty -> var_qty

  (* `varDiv (a, b)` divides two traced unit tensor variables. *)
  val varDiv : var_qty * var_qty -> var_qty

  (* `varSum v` sums all elements of `v` into a scalar `var_qty` preserving its unit. *)
  val varSum : var_qty -> var_qty

  (* `gradTensor f x` computes `{loss, grad}` for scalar loss `f : var_qty -> var_qty` at `x` without exposing internal `Autograd.tape` handles. *)
  val gradTensor : (var_qty -> var_qty) -> UnitTensor.f64 -> {
    loss : Quantity.t,
    grad : UnitTensor.f64
  }
end
```

### 17. Structured Quantitative Finance Errors & Limits: `lib/finance` (`FINANCE_ERROR`, `FINANCE_LIMITS`, `D12`)

```sml
(* Structured diagnostic error codes and exception for `lib/finance`, replacing
   unstructured `Money.FinanceError of string` under Rune's canonical
   `<Lib>Error` convention.

   Area: Time and finance

   Equivalents: QuantLib `Error`; OpenGamma Strata `IllegalArgumentException` /
   `MarketDataNotFoundException`. *)
signature FINANCE_ERROR =
sig
  (* Diagnostic error classification for pricing, curves, markets, risk, and XVA. *)
  datatype error_code =
      InvalidCurrency      (* Unknown, malformed, or mismatched ISO-4217 currency code. *)
    | InvalidAmount        (* Non-finite, negative-where-positive-required, or overflowing monetary amount. *)
    | InvalidDate          (* Invalid schedule, maturity, or valuation date ordering. *)
    | InvalidCurve         (* Non-monotone pillars, invalid discount factor, or curve bootstrap failure. *)
    | InvalidSurface       (* Arbitrage-violating or malformed volatility surface / SABR parameters. *)
    | MissingMarketData    (* Required discount curve, credit curve, FX rate, or vol surface absent. *)
    | InvalidContract      (* Malformed derivative instrument, leg, or barrier specification. *)
    | ConvergenceFailure   (* Root-finder, curve bootstrapper, or PDE/calibration solver failed to converge. *)
    | LimitExceeded        (* Scenario cell, grid date, path count, or LSM degree limit exceeded. *)
    | UnsupportedOperation (* Unsupported pricing model, exercise style, or convention combination. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform structured exception raised across `lib/finance`. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end

(* Explicit resource ceilings for Monte Carlo simulation, PDE grids, and XVA
   exposure engines in `lib/finance`, replacing hardcoded module-internal caps.

   Area: Time and finance *)
signature FINANCE_LIMITS =
sig
  (* Resource ceilings preventing runaway Monte Carlo, PDE, or bootstrap allocations. *)
  type t = {
    maxScenarioCells : IntInf.int,
    maxPaths : int,
    maxGridDates : int,
    maxPdeSpaceNodes : int,
    maxPdeTimeSteps : int,
    maxLsmDegree : int,
    maxBootstrapIters : int,
    maxCurvePillars : int
  }

  (* Default workstation resource limits. *)
  val default : t

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous resource limits for large institutional risk runs. *)
  val unlimited : t

  (* `validate lim` verifies that every numeric cap in `lim` is strictly positive.

     Raises: `FinanceError.Error` with `LimitExceeded` if any cap is `<= 0`. *)
  val validate : t -> unit
end
```

### 18. Upgraded Conformance Runner Harness: `tests/runner/` (`CONF_HARNESS`, `D15`)

```sml
(* Extended shared CLI, tallying, directory walking, process capture, tool
   lookup, numeric tolerance, and temp-dir lifecycle harness for all 71+
   conformance test runners (`tests/runner/*conf.sml`).

   Area: Testing *)
signature CONF_HARNESS_V4 =
sig
  (* Parsed standard conformance-runner CLI options plus unrecognized trailing
     or suite-specific flags in `rest`. *)
  type cli_options = {
    filter : string option,
    maxPrint : int,
    listOnly : bool,
    verbose : bool,
    rest : string list
  }

  (* Mutable pass/skip/fail accumulator for a single conformance suite run. *)
  type tally

  (* `parseCliWith {defaultMaxPrint} args` parses standard flags (`--filter`,
     `--max-print`, `--max-errors`, `--list`, `--verbose`, `-v`) using
     `defaultMaxPrint` when not overridden on the command line. *)
  val parseCliWith : {defaultMaxPrint : int} -> string list -> cli_options

  (* `parseCli args` parses standard flags with `defaultMaxPrint = 20`. *)
  val parseCli : string list -> cli_options

  (* `newTally {suite, maxPrint}` creates a fresh conformance tally for `suite`. *)
  val newTally : {suite : string, maxPrint : int} -> tally

  (* `recordPass (t, name)` records a passing check `name` in `t`. *)
  val recordPass : tally * string -> unit

  (* `recordSkip (t, name, reason)` records a skipped check `name` with `reason` in `t`. *)
  val recordSkip : tally * string * string -> unit

  (* `recordFail (t, name, detail)` records a failing check `name` with failure `detail` in `t`. *)
  val recordFail : tally * string * string -> unit

  (* `matchesFilter (opts, name)` returns `true` when `opts` has no filter or `name` matches `#filter opts`. *)
  val matchesFilter : cli_options * string -> bool

  (* `walkFiles {root, exts}` recursively lists regular files under `root` matching `exts` in sorted order. *)
  val walkFiles : {root : string, exts : string list} -> string list

  (* `withTempDir prefix f` creates a unique temporary directory prefixed by `prefix`, runs `f dir`, and cleans up on exit. *)
  val withTempDir : string -> (string -> 'a) -> 'a

  (* `withWorkDir {prefix, keep} f` runs `f dir` in a unique temporary directory, preserving `dir` when `keep = true`. *)
  val withWorkDir : {prefix : string, keep : bool} -> (string -> 'a) -> 'a

  (* `whichTool name` searches `PATH` for an executable named `name`, returning its full path or `NONE`. *)
  val whichTool : string -> string option

  (* `runShellCapture cmd` runs shell command `cmd` capturing stdout and exit status via a private temp file. *)
  val runShellCapture : string -> {status : OS.Process.status, stdout : string}

  (* `parseReal s` parses a standard or scientific decimal real (handling leading `-`, `nan`, `inf`). *)
  val parseReal : string -> real option

  (* `approxAbs tol (actual, expected)` returns `true` iff both values are finite and `|actual - expected| <= tol`. *)
  val approxAbs : real -> real * real -> bool

  (* `approxRel {rtol, atol} (actual, expected)` returns `true` iff `|actual - expected| <= atol + rtol * |expected|`. *)
  val approxRel : {rtol : real, atol : real} -> real * real -> bool

  (* `finish t` prints up to `maxPrint` recorded failures and the summary line, returning `OS.Process.success` iff zero failures occurred. *)
  val finish : tally -> OS.Process.status
end
```

---

## Detailed Milestone Execution Plan (`M0`-`M12`)

### M0 -- Roadmap, Global Audit & Verified Public Signatures (`done 2026-12-24`)
- **Deliverables:** This roadmap ([lib-refactor4.md](lib-refactor4.md)): 6-shard
  2.24M-LOC audit across all 204 real libraries, `src/`, `tools/`, and
  `tests/runner/`; approved `D1`-`D15`; 46-bug catalog (`B1`-`B46`); target
  acyclic library graph; canonical 21-area taxonomy; and all 21 compiler- &
  `runedoc`-verified verbatim SML '97 signatures.
- **Verification Gate:** `RUNE_LINT=2 bin/rune --typecheck-only` (`0` errors,
  `0` warnings) + `bin/runedoc --lint` (`0` diagnostics) on all 18 signature
  files, `0` non-ASCII bytes, `0` `_prim`, and `bin/rune-doc-check` /
  `docs-consistency` checks clean.

### M1 -- Rebuild at `ffe97c5847`, Pre-Refactor Baselines & Immediate Live Build/Runner Regressions
- **Deliverables:**
  1. Rebuild `bin/rune`, `bin/runedoc`, `bin/rune-doc-check`, `bin/rune-test`,
     and `bin/rune-external` at fast-forwarded base `ffe97c5847` (since PR #132
     updated `lib/compiler` and `runtime/register/jit`), and capture
     pre-refactor performance baselines (`make perf-check` and `-O2 bin/runevm
     --count` on key math/scientific benchmarks: `tensor`, `sparse`, `fft`,
     `stats`, `math/poly`, `math/nt`, `ml`, `nlp`, `astro`, `bio`, `chem`,
     `gis`, `mesh`, `graph`).
  2. Fix `tests/runner/external-main.sml:99-175`: add missing `chemconf`
     dispatch arm (`B4`).
  3. Fix `Makefile:3669,3673` (`lib/examples/bio/*`, `lib/examples/nlp/*`) and
     remove stray single quotes at `Makefile:3679` (`B5`).
  4. Verify `B1` (dead `requires`), `B2` (non-ASCII), and `B3` (`Word31`)
     resolved on `master` in PR #132 (`ffe97c5847`) pass all 5 existing hygiene
     guards cleanly.
  5. Seal `lib/geom2d/geom2d.sml` opaquely with `:>`, fix stale `lib/nlp/viz`
     `lib/plot` comment/README (`B11`), and add dedicated `tests/repl/library_realinf*`
     component mappings to `tests/runner/components.tsv` (`B9`).
- **Verification Gate:** `bin/rune-test run -j 6 --no-build 'low-level/hygiene-*'`
  (all 5 existing `lib-refactor3` guards PASS), `bin/rune-external chemconf --list`,
  `bin/rune-test run -j 6 --level milestone --changed`.

### M2 -- Five Zero-`.plan`-Churn Cross-Cutting Foundations
- **Deliverables:**
  1. Create **`lib/protobuf`** (`ProtoWire :> PROTO_WIRE`, `requires binary
     io`, Area: `Data formats`) with slice + `ByteSource` streaming cursors,
     ZigZag `sint64`, packed readers, optional group skipping, and 31-bit-safe
     `IntInf.int` field tags/lengths (`B13`, `B14`).
  2. Create **`lib/suffix`** (`SuffixArray :> SUFFIX_ARRAY`, `requires
     collections unicode`, Area: `Data structures, binary, and I/O`) with O(n)
     SA-IS + Kasai LCP + BWT/LF-invert.
  3. Create **`lib/pretty/repl`** (`PrettyRepl :> PRETTY_REPL`, `requires
     unicode pretty`, Area: `Text and terminals`) using `DisplayWidth.columns`
     (`B28`).
  4. Extend **`lib/geom3d`** (`Geom3dSpatial :> GEOM3D_SPATIAL`): export
     balanced 3D `kdtree` and adaptive 3D `octree` alongside `cell_grid` and
     `periodic_grid`.
  5. Slim **`lib/tensor`** and **`lib/tensor/io`**: move `TensorNpy` from
     `lib/tensor` into `lib/tensor/io` (dropping `io` from core `lib/tensor`),
     add `TensorBundle :> TENSOR_BUNDLE` to `lib/tensor/io` (`requires binary
     io zip json tensor`), and split 0-caller `TensorBridge` out into opt-in
     domain bridge libraries (`tensor/image`, `tensor/audio`, `tensor/relation`,
     `tensor/realinf`).
  6. Add comprehensive unit tests (`tests/lib/{protobuf,suffix,pretty/repl,geom3d,tensor/io}`)
     and register new libraries in `Makefile`, `tests/runner/{tools,components,exampleprojects}`.
- **Verification Gate:** `make -j 4 plans` confirms **0 diff** to `rune.plan`,
  `runeisa.plan`, and `runeffi.plan`; `RUNE_LINT=2 bin/rune --basis-check` on
  all 5 libraries; `bin/rune-test run -j 6 --level milestone --changed`;
  `make -j 4 docs && make -j 4 check-docs`.

### M3 -- Decouple `lib/math/float`, Extract `lib/math/data`, Retire `LinAlg` & `ExactLinAlg`
- **Deliverables:**
  1. Extract **`lib/math/data`** (`MathData :> MATH_DATA`, `requires binary io
     compress unicode rational math/algebra`) consolidating all PARI external
     table loaders (`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`,
     `nftables`), deleting all 5 hardcoded `/home/ruud/math/pari/...` paths
     (`B6`), replacing post-decompression `.gz` checks with bounded
     `Gzip.decompressWith {maxOutput = SOME ...}` (`B12`), and dropping `io`
     from `lib/math/algebra` and `compress` from `lib/math/curve`.
  2. Decouple **`lib/math/float`** (`requires collections math/algebra` -- zero
     `tensor`!):
     - Retire `LinAlg` (`linalg{,_sig}.sml`): move `det3x3` to `Geom3d`,
       `svd3x3` to `Lapack` (and/or `Geom3d`), and migrate all 9 active callers
       (`astro`, `bio`, `chem`, `finance`, `graphviz`, `mesh`, `units/tensor`,
       `stats`, `stats/plot`) to `Tensor`/`Blas`/`Lapack` directly.
     - Move `Optimize.*Tensor` into **`lib/tensor`** (`TensorOptimize :>
       TENSOR_OPTIMIZE`, adding acyclic `math/float` to `lib/tensor/library.build`).
     - Replace `Integrate`'s Golub-Welsch `Lapack.eigh` call (`integrate.sml:560`)
       with a ~40-line pure tridiagonal QL/QR eigensolver.
     - Add `Optimize.brentMin`, `Special.clgamma`, and `Spline` B-spline /
       natural cubic regression basis evaluators (`clampedKnotVector`,
       `bsplineBasis`, `bsplineBasisAndDerivs`, `naturalCubicBasis`).
     - Unify all `lib/math/float` exceptions onto `MathError.Error` (`B35`).
  3. Delete 0-caller **`ExactLinAlg`** (`lib/tensor/exact_linalg{,_sig}.sml`,
     1,419 LOC; `B30`), update `tests/lib/sparse/exact_test.sml` & `tensorconf`
     to use `lib/math/linalg` (`IntMat`/`RatMat`) as oracle, and fix
     `TensorDtype.isExact` with an explicit `exact : bool` tag (`B26`).
- **Verification Gate:** Verify `audio`, `formula`, `ooxml`, `odf`,
  `language/scheme`, `language/lisp`, `gis`, `mathml/eval`, `plot`, and `cube`
  compile with zero transitive `tensor` dependency (where `tensor` isn't
  explicitly needed); `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-external tensorconf`; `bin/rune-external pariconf`; `make -j 4 docs
  && make -j 4 check-docs`.

### M4 -- Pure Math (`lib/math/*`), `Groebner`, `Ntt` & `lib/logic` Unification
- **Deliverables:**
  1. Move `GroebnerFn` (plus `RatGroebner`, `Gf2Groebner` opaquely sealed `:>`,
     `B11`) from `lib/logic` into **`lib/math/poly`** unified with `MPoly`
     (`GROEBNER`), `MathAlg.FIELD`, `RingCtx.field_ctx`, `MathError.Error`, and
     `MathBudget.t`; retire redundant `COEFF_FIELD`/`RatField`/`Gf2Field`/
     `PrimeFieldFn` wrappers in `lib/logic` (dropping `math/algebra` and
     `rational` from `lib/logic/library.build`).
  2. Move **`Ntt`** out of `lib/fft` into **`lib/math/poly`**, delegating
     primality, factoring, and primitive roots to `lib/math/nt` (`Prime`,
     `FactorInt`, `ZnStar`) and deleting ~340 LOC of duplicated number theory.
  3. Relocate misplaced `lib/math/*` members:
     - `QuadForm.{cholesky, jacobi, matQr, matHouseholder, matEigen, normL2,
       normLp}` -> `BallLinAlg` (`lib/math/realinf`).
     - `PolyCtx.{fft, fftInv}` -> `lib/math/realinf` (complex-ball FFT).
     - `PolyFactor.{contFrac*, bestAppr*}` -> `lib/math/nt` / `lib/math/realinf`.
     - Split `signature PERM` out of `abelian_group_sig.sml` into `perm_sig.sml`;
       add missing `MatCtx.subMat` (`B33`).
  4. Deduplicate `lib/math/*` internals & unify conventions:
     - Collapse 4 copies of Miller-Rabin/BPSW + 3 copies of Pollard-rho inside
       `lib/math/algebra` into one internal helper.
     - Expose one canonical Tonelli-Shanks `sqrtMod` in `lib/math/nt`, deleting
       4 private copies (`prime`, `factor_int`, `qfb`, `quad_form`).
     - Retire 0-caller `BallLinAlg.{lllReduce, pslq}` and share one LLL core
       across `lattice`, `zn_star`, `poly_factor`, `special_poly`.
     - Reconcile `BallCalc` vs `BallAnalysis` in `lib/math/realinf`, share root
       isolation/polishing with `PolyFactor`, unify all `math/realinf`
       exceptions (`BigFloat.BudgetError`, `BallLinAlg.LinAlgError`,
       `RealInf.PrecisionLimit`) onto `MathError.Error` (`B34`), and standardize
       leading curried `prec : int` across `math/realinf` & `math/linalg`
       (`B39`).
  5. Update `lib/compat/pari`, `lib/compat/pari/plot`, `lib/mathml/eval`,
     `lib/units/realinf`, and `tests/lib/math/*` in lockstep.
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-external pariconf`; `bin/rune-external realinfconf`;
  `bin/rune-external logicconf`; `bin/rune-doc-check docs-compat-isolation`;
  `make -j 4 docs && make -j 4 check-docs`.

### M5 -- Statistics, FFT, Autograd & Sparse Unification
- **Deliverables:**
  1. Replace `lib/math/stats` with zero-`tensor` **`lib/stats/core`**
     (`requires collections random math/float`, exporting `StatsError`,
     `StatsLimits`, `Dist`, and descriptive `Stats` with `RealVector.vector
     vector` `covMatrix`/`corMatrix`); migrate all 11 reverse dependents
     (`bio`, `cube` [which now also drops `math/float`!], `finance`, `formula`,
     `ml`, `ml/plot`, `plot`, `stats`, `stats/plot`).
  2. Wire **`lib/stats`** onto **`lib/fft`**: delete `lib/stats/stats_fft.sml`
     (361 LOC) and duplicate `periodogram`/`welchPsd`/window kernels in
     `time_series.sml`.
  3. Extract internal `lib/stats/stats_internal.sml`: collapse 22 copies of
     `translateBoundary`, 7 copies of quantile/median/MAD (delegating to
     `Stats.quantile`), 3 copies of Box-Muller, 3 copies of GLM links, QR least
     squares, and 2 B-spline basis builders (delegating to `Spline`), and drop
     all 36 dead `LinAlg` exception handlers.
  4. Clean **`lib/fft`**: replace `harmonic.sml:1353` complex log-gamma with
     `Special.clgamma`, `nufft.sml:32` Gauss-Legendre with
     `Integrate.gaussLegendre 32`, `spectral_window.sml:116` with
     `Special.besselIe`, `spectral.sml:511` `chi2Quantile` with `Dist.quantile`,
     `stft.sml:3143` `solveLinearSystem` with `Lapack.solve`, 2 local sorts
     with `ArraySort`, and 5 copies of `normalizeAxis` into `fft_util.sml`.
  5. Clean **`lib/autograd`**: replace `dual.sml:24-58` (`trigamma`,
     `sigmoidReal`, `softplusReal`) with `Special.{trigamma, expit, log1pexp}`.
  6. Clean **`lib/sparse`**: replace 3 hand-rolled SplitMix64 PRNGs with
     `Random` and 6+ local sorts with `ArraySort`, standardize `SparseBackend`
     from double-option to single-option callbacks (`B37`), and unify
     `SparseError`/`SparseLimits`.
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-external statsconf`; `bin/rune-external fftconf`;
  `bin/rune-external sparseconf`; `make -j 4 docs && make -j 4 check-docs`.

### M6 -- Graph, DOT, Mesh & Units Decoupling
- **Deliverables:**
  1. Split **`lib/graph/exact`** (`GraphExact`: `simplex`, `fd`) and
     **`lib/graph/sparse`** (`GraphSparse` + spectral community/centrality:
     `tensor`, `sparse`, replacing `graph_community.sml:1487`'s inline
     `buildLaplacian` with `GraphSparse.laplacian`). Rewrite
     `GraphCentrality.{hits, eigenvectorCentrality}` directly over
     `GraphCsr.view`, cutting core `lib/graph` to **`requires collections
     random`**.
  2. Split **`lib/dot/graph`** (`DotGraph`) off `lib/dot` so `lib/dot` (and
     `lib/logic`) drop `lib/graph`.
  3. Split **`lib/mesh/csg`** (`MeshCsg`: `rational`) and **`lib/mesh/geom`**
     (`MeshRemesh`, `MeshDiffGeom`, `MeshParam`, `MeshPointCloud`: `tensor`,
     `sparse`, `graph`) off core **`lib/mesh`** (`collections`, `random`,
     `geom2d`, `geom3d`, `math/float`); rebase `MeshSpatial` onto
     `Geom3dSpatial.{kdtree, octree}`; split codec limits out of `MeshLimits`
     into `mesh/io` and add `validate` (`B15`); deduplicate `sandboxDirResolver`
     in `lib/mesh/io`; add affine/triclinic voxel grid support to
     `MeshImplicit.marchingCubes`.
  4. Fix **`lib/units/tensor`** & **`lib/autograd`**: add `hyperConst`,
     `hyperScale`, `hyperNeg` and hyper transcendentals + hide `Autograd.tape`
     in `UnitAutograd.gradTensor` (`B27`, `B40`); align `UnitTensor.{reshape,
     slice, norm}` argument order with `Tensor` (`B31`) and drop `math/float`
     from `units/tensor`; align `GradLapack.{solveTriangular, svd, cholesky}`
     options with `Lapack` (`B32`); seal `RationalSimplex`/`FloatSimplex`
     opaquely (`B11`).
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-external graphconf`; `bin/rune-external meshconf`;
  `bin/rune-external unitsconf`; `make -j 4 docs && make -j 4 check-docs`.

### M7 -- Visualization & Plotting Unification
- **Deliverables:**
  1. Add **`VizText`** (`layoutText`, `drawText`, `haloNode`, canonical
     `legend_pos`, `image_options`) and **`VizLabel`** (shared 2D collision-free
     R-tree + annealing solver unifying `GraphLabel` and `GeoLabel`) to
     **`lib/viz`**.
  2. Move `PlotCalendar` out of `lib/plot` into **`lib/calendar/plot`**
     (dropping `calendar` from `lib/plot` and all 8 plot libraries).
  3. Move `toTikz` / `toTikzFromLayout` from `lib/graphio/viz` into
     **`lib/graphviz`** (`GraphVizTikz`).
  4. Rename `lib/bio/viz` -> **`lib/bio/plot`** and `lib/nlp/viz` ->
     **`lib/nlp/draw`** (`B42`), deleting hand-rolled `Draw->Svg`
     (`nlp_viz_parse.sml:701-923`, `B29`) and dual `SvgBuild` emitters
     (`bio_viz_{phylo,track}.sml`, dropping `svg` from both libraries).
  5. Replace all 13+ copy-pasted `layoutText` helpers, 3 `legend_pos` copies,
     and `astro/plot`'s `renderColorbar` (`VizLegend.buildColorbar`); drop
     redundant `FftPlot.{toDraw,toImage}` wrappers; standardize all `*Theme`
     modules (`type t`, `base : VizTheme.t` / `plotTheme : PlotTheme.t`,
     `withBase`/`withPlotTheme`, fixing `ChemDrawTheme` & `MeshDrawTheme`,
     `B41`), add `toPanel` to `ChemDepict`/`ChemDraw3d`/`DotViz`, and align
     `toImage` onto `VizText.image_options`.
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-doc-check docs-figures` (verify deterministic SVG figures across
  `viz`, `plot`, `graphviz`, `gis/viz`, `nlp/draw`, `mesh/draw`);
  `bin/rune-external plotconf`; `bin/rune-external graphvizconf`;
  `make -j 4 docs && make -j 4 check-docs`.

### M8 -- ML, Neural Networks, NLP & Speech Consolidation
- **Deliverables:**
  1. Extract **`lib/nlp/tokenizers`** (`BpeTokenizer`, `Tokenizer`,
     `SentencePiece`, `Tiktoken`, `TokenizerStream`): consolidate 4 BPE merge
     loops, 3 Unigram Viterbi passes, and 2 charmap decoders; migrate
     `SentencePiece` onto `lib/protobuf` (`ProtoWire`). Rebase `lib/nn/llm`
     `NnTokenizer` onto `lib/nlp/tokenizers` (~300 LOC GGUF + chat-template
     adapter, fixing `B20` NFKC and `B21` `PreLlama3` bugs).
  2. Extract **`lib/nlp/morph`** (`Stemmer`, `Lemmatizer`, `Hunspell`,
     `Spellcheck`) off core `lib/nlp`; rename `lib/nlp/rel` ->
     **`lib/nlp/relation`** (`B42`); migrate `NlpTrie.SuffixArray` onto
     `lib/suffix`; fix `NlpSpan.byteToSourcePos` (`B24`) and
     `NlpStats.extractCollocations` NUL-byte splitting (`B25`).
  3. Wire **`lib/nlp/speech`** onto **`lib/fft`**: add `Povey` to
     `SpectralWindow`, delete ~1,100 LOC duplicated FFT/STFT/ISTFT/Griffin-Lim/
     Mel/DCT/spectral flatness (fixing `B18` per-iteration plan rebuild and
     removing generic `SpeechFeature.{fft,ifft,rfft,irfft}`).
  4. Factor pure tensor forward kernels **`NnOps`** out of `lib/nn` (dispatched
     through `NnBackend`) and layer `NnLayer`/`Autograd` on top; migrate
     `OnnxRuntime` (and `Onnx` protobuf -> `ProtoWire`) and `LlmRuntime` onto
     `NnOps`.
  5. Split `SpeechWhisper` into **`lib/nn/whisper`** over `nn` + `nn/llm`
     (`Gguf`, `GgufQuant` fixing `B23` K-quant support, `LlmKvCache`, `NnOps`,
     `NnBackend`, `B37`).
  6. Migrate `MlPersist`, `StatsPersist`, and `NnCheckpoint` onto
     `TensorBundle`; swap `MlGp.getGh15` -> `Integrate.gaussHermite`,
     `MlPreproc` B-splines -> `Spline.bsplineBasisAndDerivs`, and align
     `NlpStats` CSR handoff with `SparseMat.f64`.
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-external nnconf`; `bin/rune-external mlconf`;
  `bin/rune-external nlpconf`; `make -j 4 docs && make -j 4 check-docs`.

### M9 -- Domain Sciences Splitting, Constants Unification & Algorithm Dedup
- **Deliverables:**
  1. **`lib/astro*`**: split into `lib/astro` (core), **`lib/astro/io`**
     (`Fits*`, `AstroVo`, TLE/OMM/IERS), **`lib/astro/ephem`** (42.8k static
     tables), and **`lib/astro/healpix`** (`Healpix`, isolating `fft`). Wire
     `AstroConst` / `AstroCosmo` onto `lib/units` `PhysConst` (CODATA 2022 +
     WGS84/GRS80 alignment) and `Geom3d` (removing hand-rolled `vec3`/`mat3`);
     replace 3 KD-trees with `Geom3dSpatial`, `AstroCosmo.adaptiveQuad` with
     `Integrate.quad`, `AstroOrbit.brentRoot` with `Optimize.brent`,
     `AstroTime.deltaTSeconds` with exposed `CalAstro.deltaTSeconds` from
     `lib/calendar`, `AstroSolve.solve3x3` with `Geom3d`/`Lapack`, and
     `AstroPhot`/`FitsArray` descriptive stats with `lib/stats/core`.
  2. **`lib/bio*`**: split into `lib/bio` (core) and **`lib/bio/io`** (14
     formats + BGZF/indexes/CRAM); rename `lib/bio/rel` -> **`lib/bio/relation`**
     (`B42`); replace `BioFmIndex` SA-IS/LCP/BWT with `lib/suffix`,
     `BioPhyloInfer.brentMinimize` with `Optimize.brentMin`, and `det4x4` with
     `Lapack.det`.
  3. **`lib/chem*`**: split into `lib/chem` (core) and **`lib/chem/io`**
     (MOL/SDF/CML/JSON, CIF, PDB/mmCIF/DCD, quantum log parsers, `ChemFormat`);
     wire `ChemQuantum` & `ChemForceField` onto `lib/units` `PhysConst` (fixing
     CODATA 2018 vs 2022 `bohrToAng` drift & truncated `kBoltzmann`, `B22`);
     delegate `ChemQuantum.marchingCubes` to triclinic-aware `MeshImplicit`
     (fixing unchecked `nx * ny * nz` `int` overflow, `B17`), `ChemReaction`
     rational RREF to `RatMat`, and add `ChemLimits.validate` (`B15`).
  4. **`lib/gis*`**: split **`lib/gis/network/io`** off `lib/gis/network`
     (dropping `gis/io`'s 12 deps from core routing); delegate unrestricted
     `GeoRoute` Dijkstra/A* to `GraphPath`; migrate `GisProtoWire` onto
     `lib/protobuf` (`ProtoWire`); fix `GisLimits` negative-value check &
     `IntInf.int` `maxInputBytes` (`B16`).
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-external astroconf`; `bin/rune-external bioconf`;
  `bin/rune-external chemconf`; `bin/rune-external gisconf`;
  `make -j 4 docs && make -j 4 check-docs`.

### M10 -- Cross-Library API Uniformity, REPL Printers & `Equivalents:`
- **Deliverables:**
  1. Standardize `<Lib>Error` (`exception Error of info`, `codeToString`,
     `format`, tupled `fail`) and `<Lib>Limits` (`default`, `strict`,
     `unlimited`, `validate`, `IntInf.int` byte caps) across all refactored
     scientific libraries, adding `FinanceError`/`FinanceLimits` (`B19`, `B36`),
     `AstroLimits`, `TensorLimits`, `SparseLimits`, `FftLimits`, `MlLimits`,
     `SpeechLimits` (`B38`), and migrating `finance/pricing.sml:505` `gl32Half`
     to `Integrate.gaussLegendre 32`.
  2. Standardize all `*Backend` registries onto single-option callbacks (`B37`).
  3. Migrate all **14 existing `*Repl` modules** onto `lib/pretty/repl`
     (`PrettyRepl`, fixing all 4 UTF-8 width bugs & 3 private `utf8Cols`,
     `B28`) and uniform `print_options` + `replOptions`/`setPrintOptions`/
     `getPrintOptions`/`installPrinters` conventions (`B46`).
  4. Add REPL pretty-printers for `Rational`, core `lib/math/*` opaque types
     (`IntPoly`, `RatPoly`, `IntMat`, `RatMat`, `Zn`, `FiniteField`, `Padic`),
     `PariGen`, `Astro`, `Bio`, `Gis`, `Finance`, and `Graph` (`B46`) with
     transcript tests in `tests/repl/`.
  5. Convert all `External equivalents:` comments to checked `Equivalents:`
     (`B44`) and ensure every new/refactored signature includes `Equivalents:`.
- **Verification Gate:** `bin/rune-test run -j 6 --level milestone --changed`;
  `bin/rune-test run -j 6 --no-build 'repl/default' 'repl/off'`;
  `bin/rune-external financeconf`; `make -j 4 docs && make -j 4 check-docs`.

### M11 -- Repo-Wide Hygiene, `ConfHarness` v4, Area Taxonomy & Tier-A Alignment
- **Deliverables:**
  1. Upgrade `tests/runner/confharness{,_sig}.sml` to `CONF_HARNESS_V4`
     (`parseCliWith`, `withWorkDir`, `whichTool`, `runShellCapture`,
     `parseReal`, `approxAbs`, `approxRel`); migrate `binfmtconf.sml`,
     `binfmt-bomb-bound.sml`, `mdconf.sml`, `jsonconf.sml` (`B10`), and the
     35-48 duplicated helper blocks across all 71 `*conf.sml` runners.
  2. Delete all remaining **11 hardcoded host/temp paths** (`/tmp/opencode/...`,
     `/home/ruud/...`) in `tests/runner/` and `tools/measure/gc-eval.sml`
     (`B7`); consolidate minor `isDir`/`trim`/`mkdirs`/`rmTree` clones in
     `src/` and `tools/` onto `FileIo`/`Ascii`.
  3. Update `docs/lib/README.md`, `Makefile` `DOCS_OVERVIEW`, `lib/*/README.md`,
     and `*_sig.sml` to the **21 canonical Areas** (`D14`), moving `chem/draw`
     to `Science and engineering` and `random` to `Mathematics`, fixing all 7
     raw-path H1 titles + `# CSV` (`B43`), and refreshing all 8 stale READMEs
     (`B45`).
  4. Prune `tests/runner/libhosts.sml` to the **17 mandatory compiler-portable
     libraries** (`D2`); sync `AGENTS.md` (17-lib closure + `RuneOnly` +
     example dirs, `B9`), `Makefile` `REPL_LIBS`, `tests/runner/tools.sml`
     `replLibs`, `tests/runner/components.tsv`, and `tests/runner/exampleprojects.sml`.
- **Verification Gate:** `make -j 4 plans && make -j 4 gen`;
  `make -j 4 docs && make -j 4 check-docs`;
  `bin/rune-test run -j 6 --no-build --tier docs-consistency`;
  `bin/rune-test run -j 4 --no-build 'runner/*'`;
  `bin/rune-test run -j 4 --no-build 'lib-hosts/mlton/*' 'lib-hosts/polyml/*'`.

### M12 -- Permanent Guards, 16 MiB `@bomb-bound` Proofs & Final Repo-Wide Closure Gate
- **Deliverables:**
  1. Tighten Guard 3 (`hygiene-word31` `wideToks` blind spot, `B8`) and install
     all **5 new permanent automated hygiene guards** (`D15`, Guards 6-10) in
     `tests/runner/buildchecks.sml`:
     - Guard 6 (`hygiene-no-host-paths`)
     - Guard 7 (`hygiene-external-dispatch`)
     - Guard 8 (`hygiene-area-colocation`)
     - Guard 9 (`hygiene-lib-registries`)
     - Guard 10 (`hygiene-equivalents-tag`)
  2. Add permanent 16 MiB capped-heap `@bomb-bound` regression tests for
     `MathData` `.gz` bombs (`B12`), `ProtoWire` 31-bit tag/depth/length bombs
     (`B13`, `B14`), `TensorBundle` container bombs, `ChemQuantum` `nx * ny * nz`
     overflow (`B17`), and `GisLimits` negative/huge caps (`B16`).
  3. Run the complete repo-wide closure gate (wrapping heavy `make` /
     `bin/rune-test` runs in `systemd-run --user` memory scopes with `-j 4`/`-j 6`
     caps on WSL2):
     - `make -j 4 plans && make -j 4 gen && make -j 4 check-codecs`
     - `make -j 2 bootstrap && bin/rune-test run -j 4 --no-build --tier check-reproducible`
     - `bin/rune-test run -j 4 --no-build --tier perf-check` (`<= 1.05x` baseline)
       and `-O2 bin/runevm --count` library benchmarks (`<= 1.05x` baseline)
     - `RUNE_LINT=2 bin/rune --library <lib> --basis-check` (`0` warnings across
       every real library)
     - `make -j 4 docs && make -j 4 check-docs` + `bin/rune-test run -j 4 --no-build --tier docs-consistency`
     - `bin/rune-test run -j 6 --no-build 'low-level/hygiene-*'` (all 10 guards PASS)
     - `bin/rune-test run -j 6 --no-build --tier test-lib` (including all new
       and existing 16 MiB `@bomb-bound` & `@stream-bound` jobs)
     - `make check-hosts HOSTS=mlton` then `make check-hosts HOSTS=polyml`
       (compiler builds + 17-lib `test-lib-hosts`)
     - `bin/rune-test run -j 4 --no-build --tier test-rprolog --tier test-rscheme --tier test-rlisp --tier test-rhc --tier test-kernel`
     - `bin/rune-test run -j 4 --no-build 'repl/default' 'repl/off' cross/@examples scenarios/install/rbc`
     - Self-contained `bin/rune-external` conformance suites (`0` failures)
  4. Record `## Outcome` below with verified before/after library count, LOC
     delta, performance ratios, resolved bugs, and gate outputs.

---

## Outcome

Completed milestones `M0` through `M12` on branch `scientific_math_library_refactor` (base `28895405d5`, fast-forwarded to `ffe97c5847` / PR #132):

- **Milestone Commit History (`M0`-`M12`)**:
  - `M0` (`c0d5076646`): 6-shard audit, `D1`-`D15` approval, `B1`-`B46` catalog, and 21 verified public SML '97 signatures.
  - `M1` (`38f9dbdc05`): Base rebuild at `ffe97c5847`, baseline capture, `chemconf` dispatch (`B4`), `Makefile` `test-bio`/`test-nlp`/quotes (`B5`), `components.tsv` (`B9`), opaque `Geom2d` sealing (`B11`).
  - `M2` (`0a64afe4b4`): Zero-`.plan`-churn foundations (`lib/protobuf`, `lib/suffix`, `lib/pretty/repl`, `Geom3dSpatial` `KdTree`/`Octree`, slim `lib/tensor/io` + `TensorBundle` + split domain bridges).
  - `M3` (`b0e6d78d4c`): `lib/math/data` extraction (`B6`, `B12`), zero-`tensor` `lib/math/float` + `LinAlg` retirement + `TensorOptimize`, `ExactLinAlg` deletion (`B30`), `TensorDtype.isExact` fix (`B26`).
  - `M4` (`3894b4f871`): Pure math (`lib/math/*`), `GroebnerFn` & `Ntt` -> `lib/math/poly`, `lib/logic` cleanup, `perm_sig.sml`, `MatCtx.subMat` (`B33`), `BallCalc`/`BallAnalysis` + `MathError` (`B34`), leading `prec : int` (`B39`), primality/Tonelli-Shanks/LLL deduplication.
  - `M5` (`54e764cb95`): `lib/stats/core` replacing `lib/math/stats`, `lib/stats` wired onto `lib/fft`, `lib/fft` & `lib/autograd` & `lib/sparse` deduplication and `SparseBackend`/`SparseError`/`SparseLimits` fixes (`B37`, `B38`).
  - `M6` (`13f723bcaa`): `lib/graph/{exact,sparse}`, `lib/dot/graph`, `lib/mesh/{csg,geom}`, `UnitAutograd` (`B27`, `B40`), `UnitTensor` (`B31`), `GradLapack` (`B32`), opaque `*Simplex` (`B11`).
  - `M7` (`f393a30faa`): `VizText` + `VizLabel`, `lib/calendar/plot`, `GraphVizTikz`, `bio/plot` & `nlp/draw` renames (`B29`, `B42`), `*Theme` & `toPanel` & `toImage` unification (`B41`).
  - `M8` (`0983f33ea2`): `lib/nlp/{tokenizers,morph}`, `NnTokenizer` rebase (`B20`, `B21`), `lib/nlp/speech` on `lib/fft` (`B18`), `lib/nn/whisper` (`B23`), `NnOps`, `TensorBundle`/`ProtoWire`/`SuffixArray` migrations, `NlpSpan`/`NlpStats` fixes (`B24`, `B25`).
  - `M9` (`e39e191003`): Domain splits `lib/astro/{io,ephem,healpix}`, `lib/bio/io`, `lib/chem/io`, `lib/gis/network/io`, `PhysConst` CODATA 2022 (`B22`), `MeshImplicit` triclinic `marchingCubes` (`B17`), `ChemLimits.validate` (`B15`), `GisLimits` `IntInf.int` cap (`B16`).
  - `M10` (`aa6c241911`): Uniform `<Lib>Error`, `<Lib>Limits`, `<Lib>Backend`, `PrettyRepl` (`B28`, `B46`), new REPL printers, `FinanceError`/`FinanceLimits` (`B19`, `B36`), checked `Equivalents:` (`B44`).
  - `M11` (`afaed3d974`): `ConfHarness` v4 & `binfmtconf`/`binfmt-bomb-bound`/`mdconf`/`jsonconf` migrations (`B10`), removal of remaining host/temp paths (`B7`), 21 canonical Areas + README refreshes (`B43`, `B45`), 17-library `libhosts.sml` + `AGENTS.md` + `REPL_LIBS` sync (`B9`).
  - `M12` (M12 closure commit / `HEAD` after Gate 1/2): Tightened Guard 3 (`wideToks`, `B8`), Guards 6-10 in `tests/runner/buildchecks.sml`, 5 new 16 MiB `@bomb-bound` suites, `Geom3d` zero-alloc `mat3` tuple ops & `AstroPhot` slice optimization, `tests/lib/font/diff_oracles.sml` & `tests/runner/otfconf.sml` fixes, and full Gate 1 closure verification.

### Architectural, Bug-Fix & Hygiene Totals
- **Design Decisions (`D1`-`D15`) & Bugs (`B1`-`B46`)**: Implemented all 15 approved architectural decisions and resolved all 46 cataloged bugs (`B1`-`B3` verified resolved at `ffe97c5847`; `B4`-`B46` resolved across `M1`-`M12`).
- **Structural & Library Metrics (`28895405d5` -> M12 working tree)**:
  - Non-generated `lib/*/library.build` libraries: **`204` -> `227`**.
  - `lib/` `.sml`/`.sig`/`library.build` files: **`3,778` -> `3,893`**, **`2,003,309` LOC** (`lib/` diff `28895405d5`..M12: `1,121 files changed, +42,751 / -43,258`, net **`-507` lines** even after adding `lib/protobuf`, `lib/suffix`, `lib/pretty/repl`, `lib/math/data`, `lib/stats/core`, `lib/calendar/plot`, `lib/dot/graph`, `lib/graph/{exact,sparse}`, `lib/mesh/{csg,geom}`, `lib/nn/whisper`, `lib/nlp/{tokenizers,morph}`, `lib/astro/{io,ephem,healpix}`, `lib/bio/io`, `lib/chem/io`, `lib/gis/network/io`, `lib/tensor/{image,audio,relation,realinf}`, and 16 MiB `@bomb-bound` tests).
  - Total `.sml`/`.sig`/`library.build` across `lib/` + `src/` + `tools/` + `tests/runner/`: **`2,243,764` LOC**; whole-repo diff `28895405d5`..M12: `3,445 files changed, +104,479 / -77,359`.
- **Permanent Guards & 16 MiB `@bomb-bound` Proofs (`M12`)**:
  - `tests/runner/buildchecks.sml` enforces **`Guards 1-10`**, including tightened Guard 3 (`hygiene-word31` with narrowed `wideToks`) and 5 new automated guards: Guard 6 (`hygiene-no-host-paths`), Guard 7 (`hygiene-external-dispatch`), Guard 8 (`hygiene-area-colocation`), Guard 9 (`hygiene-lib-registries`), and Guard 10 (`hygiene-equivalents-tag`).
  - Added 5 new 16 MiB capped-heap `@bomb-bound` suites: `MathData` (`tests/runner/math-data-bomb-bound.sml`), `ProtoWire` (`tests/runner/protobuf-bomb-bound.sml`), `TensorBundle` (`tests/runner/tensor-io-bomb-bound.sml`), `ChemQuantum` (`tests/runner/chem-bomb-bound.sml`), and `GisLimits` (`tests/runner/gis-bomb-bound.sml`), bringing `@bomb-bound` + `@stream-bound` to **`76/76 PASS`**.
- **M12 Gate Fixes & Hot-Path Optimizations**:
  - `Geom3d` / `AstroConst`: added zero-allocation row-major tuple `mat3` ops (`mat3Identity`, `mat3RotX`/`mat3RotY`/`mat3RotZ`, `mat3Mul`, `mat3Transpose`, `mat3ApplyVec3`) in `lib/geom3d/`, eliminating `mat4` vector boxing in `AstroConst` (`astro` `0.929x` baseline instructions).
  - `lib/astro/astro_phot.sml`: replaced per-iteration `Vector.tabulate` + `Stats.summarize` inside `sigmaClipped` with in-place `ArraySort.sortSlice`, `sortedMedianSlice`, and Welford `sliceMoments`.
  - `tests/lib/font/diff_oracles.sml`: added `TEXMFVAR` `luatex-cache` symlinking, increased `lualatex` timeout (`30s` -> `120s`), and cleaned up temporary directories via `rmTempDir` across all 5 oracles.
  - `tests/runner/otfconf.sml`: fixed `checkPositive` handling for bitmap-only CBDT/CBLC fonts (`/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf`) by checking for `glyf`/`CFF `/`CFF2` tables before invoking `OpenTypeOutline.glyphOutline` and verifying `OpenType.MissingRequiredTable` otherwise.

### Performance Gate (`<= 1.05x` Baseline)
- **`perf-check` tier**: **`66/66 PASS`**.
- **`-O2 bin/runevm --heap-size 67108864 --count` (all 14 scientific library benchmarks vs M1 baseline)**: max instruction ratio **`1.033x`** (within `<= 1.05x`), with notable speedups on `astro` (**`0.929x`**), `bio` (**`0.822x`**), and `mesh` (**`0.891x`**):

| Benchmark | Source | Baseline Inst | Measured Inst | Inst Ratio | Measured Bytes (Ratio) | Measured Objects (Ratio) | Status |
|---|---|---:|---:|---:|---:|---:|---|
| `tensor` | `tests/lib/tensor/bench.sml` | 2,520,840 | 2,528,806 | **1.003x** | 2,474,216 (1.013x) | 66,450 (1.018x) | **PASS** |
| `sparse` | `tests/lib/sparse/mat_algebra_test.sml` | 2,038,325 | 2,105,546 | **1.033x** | 2,454,312 (1.014x) | 79,360 (1.012x) | **PASS** |
| `fft` | `tests/lib/fft/core_plan_test.sml` | 1,030,600,294 | 1,030,600,894 | **1.000x** | 18,442,376 (1.000x) | 320,253 (1.000x) | **PASS** |
| `stats` | `tests/lib/stats/core_test.sml` | 39,780,498 | 39,852,679 | **1.002x** | 3,541,064 (1.003x) | 119,804 (1.003x) | **PASS** |
| `math_poly` | `tests/lib/math/poly/poly_part1.sml` | 113,311,209 | 109,186,755 | **0.964x** | 4,512,011,376 (0.999x) | 15,425,993 (0.989x) | **PASS** |
| `math_nt` | `tests/lib/math/nt/prime_factor.sml` | 4,795,936,991 | 4,796,408,719 | **1.000x** | 1,900,246,768 (1.000x) | 57,310,143 (1.000x) | **PASS** |
| `ml` | `tests/lib/ml/core_test.sml` | 1,873,807 | 1,874,486 | **1.000x** | 2,760,464 (1.001x) | 58,872 (1.001x) | **PASS** |
| `nlp` | `tests/lib/nlp/bench.sml` | 129,422,258 | 129,467,377 | **1.000x** | 162,166,088 (1.001x) | 4,935,749 (1.001x) | **PASS** |
| `astro` | `tests/lib/astro/bench.sml` | 67,319,637 | 62,549,964 | **0.929x** | 27,635,600 (1.060x) | 773,756 (1.079x) | **PASS** |
| `bio` | `tests/lib/bio/bench.sml` | 130,016,137 | 106,847,617 | **0.822x** | 64,555,016 (0.973x) | 1,697,448 (0.959x) | **PASS** |
| `chem` | `tests/lib/chem/bench.sml` | 639,165,242 | 640,698,639 | **1.002x** | 296,562,808 (1.002x) | 8,265,960 (1.002x) | **PASS** |
| `gis` | `tests/lib/gis/bench.sml` | 69,041,268 | 69,058,674 | **1.000x** | 43,233,160 (1.000x) | 1,399,122 (1.000x) | **PASS** |
| `mesh` | `tests/lib/mesh/bench.sml` | 64,619,932 | 57,605,412 | **0.891x** | 37,578,184 (0.802x) | 1,184,189 (0.776x) | **PASS** |
| `graph` | `tests/lib/graph/bench.sml` | 15,105,917 | 15,071,630 | **0.998x** | 9,809,152 (0.999x) | 308,211 (0.998x) | **PASS** |

### M12 Closure Gate Summary (Checks A-G)
- **Check A (Plans, Codegen, Codecs & Tools)**: `make plans` (`0` `.plan` diffs), `make gen` (all 12 `build/*` files clean), `make check-codecs` (**PASS**), and `make all bin/rune-test bin/rune-external bin/runedoc bin/rune-doc-check` (**PASS**).
- **Check B (Bootstrap & Reproducibility)**: `make bootstrap` **`7/7 PASS`**; `--tier check-reproducible` **`19/19 PASS`**.
- **Check C (Performance)**: `make perf-check` **`66/66 PASS`**; all 14 `-O2 --count` benchmarks `<= 1.033x` baseline instructions (**PASS**).
- **Check D (Basis-Check, Docs, Guards & Bounds)**:
  - `RUNE_LINT=2 --basis-check`: **`227/227` libraries checked, `0` failures, `0` warnings**.
  - `make docs && make check-docs` + `--tier docs-consistency`: **`13/13 PASS`**.
  - `'low-level/hygiene-*'` + `'runner/*'` (10 hygiene Guards 1-10 + 19 `runner/*` tests including `runner/canary/*` and `runner/matrix-*`): **`29/29 PASS`** (`10/10` + `19/19`).
  - `*@bomb-bound` + `*@stream-bound`: **`76/76 PASS`**.
  - `bin/rune-test components` (`230` components, `42,053` paths, `84,283` tests, `0` problems) & `levels` (`0` problems).
- **Check E (Non-Rune SML Host Compilers)**: **SKIPPED per explicit user instruction** ("compile with rune - don't ever run any other sml compiler"): `make check-hosts` (`mlton`, `polyml`), `host:*`, `lib-hosts/*`, `matrix/*`, and `hostBuilds`-gated `cross/@examples` were not executed. All Rune compiler, VM, bootstrap, library, language, REPL, and external checks passed, and the pure-Rune `bin/rune-test example-project-inventory` audit passed (`10 standalone, 27 ordinary project`).
- **Check F (Languages, Kernel, REPL, Examples, Install & `bin/rune-external`)**:
  - `--tier test-rprolog` **`24/24 PASS`**; `--tier test-kernel` **`9/9 PASS`**; `--tier test-rscheme` **`93/93 PASS`**; `--tier test-rlisp` **`120/120 PASS`**; `--tier test-rhc` **`314/314 PASS`**.
  - `'repl/default' 'repl/off' 'scenarios/install/rbc'`: **`9/9 PASS`**; `example-project-inventory`: **PASS** (`10 standalone, 27 ordinary project`).
  - `bin/rune-external` (after `tests/runner/otfconf.sml` CBDT/CBLC bitmap-only font fix): **`58/58` runnable `*conf` suites PASS**, including `otfconf` (`2091 pass, 0 fail, 0 skipped`), with `svgconf` skipped (requires `[DIR]`) and `mlton-made` excluded per the non-Rune compiler rule.
- **Check G (Full Library Suite)**: `--tier test-lib`: **`1808/1808 PASS`**.

---

## References

- [lib-refactor1.md](lib-refactor1.md), [lib-refactor2.md](lib-refactor2.md), [lib-refactor3.md](lib-refactor3.md)
- [math.md](../math/math.md), [pari.md](../math/pari.md)
- [tensor.md](tensor.md), [sparse.md](sparse.md), [fft.md](fft.md), [stats.md](stats.md), [ml.md](ml.md), [nn.md](nn.md), [nlp.md](nlp.md), [units.md](units.md), [mesh.md](mesh.md), [astro.md](astro.md), [bio.md](bio.md), [chem.md](chem.md), [gis.md](gis.md), [plot.md](plot.md), [graphviz.md](graphviz.md), [finance.md](finance.md), [logic.md](logic.md), [realinf.md](realinf.md)
- [AGENTS.md](../../../AGENTS.md), [Makefile](../../../Makefile), [docs/build.md](../../build.md), [docs/building.md](../../building.md), [docs/doc-comments.md](../../doc-comments.md), [docs/testing.md](../../testing.md), [docs/lib/README.md](../../lib/README.md)
- [buildchecks.sml](../../../tests/runner/buildchecks.sml), [docchecks.sml](../../../tests/runner/docchecks.sml), [confharness.sml](../../../tests/runner/confharness.sml), [external-main.sml](../../../tests/runner/external-main.sml), [libhosts.sml](../../../tests/runner/libhosts.sml), [tools.sml](../../../tests/runner/tools.sml)
