# V5 (WCOJ / Leapfrog Triejoin & Datalog) Findings Draft (M6)

Note: Drafted for later merge into `experiments/relation/FINDINGS.md` (`H5` empirical follow-up).

- ID: F-V5-1
- Date: 2026-12-10
- Variant: V5 (`experiments/relation/v5_wcoj/`)
- Hypothesis: CSR-flat sorted multi-column tries (`TrieRel`) with $O(1)$ `openLevel`/`up`, $O(\log n)$ galloping/binary `seek`, and on-demand cached attribute-permutation tries enable Veldhuizen Leapfrog Triejoin (`Lftj.wcoj`) to avoid quadratic intermediate blowup on cyclic graph queries while sharing one pure SML '97 core across homogeneous unboxed tries (`int TrieRel.t`), heterogeneous polymorphic adapters (`Lftj.mkVarTy`), stratified semi-naive Datalog (`Datalog`), and the full `D6`/`D7` parity adapter (`V5`).
- Empirical Evidence:
  1. **Sub-quadratic scaling on skewed star+triangle graphs (`bin/rune -O2`, `bin/runevm --count`):**
     On a skewed hub graph ($0 \leftrightarrow 1..K$ plus chain $1..K$, where any binary 2-path equijoin `E(x,y) |> join E(y,z)` materializes $K^2 + 3K - 4$ intermediate pairs before closing the triangle):
     - $K = 200$ ($|E| = 599$, $597$ triangles, binary 2-paths $= 40{,}596$): `1,353,405` VM instructions, `1,472,624` bytes allocated, `54,699` objects.
     - $K = 400$ ($|E| = 1{,}199$, $1{,}197$ triangles, binary 2-paths $= 161{,}196$): `2,651,609` VM instructions (`1.96x`), `2,964,256` bytes (`2.01x`), `110,273` objects.
     - $K = 800$ ($|E| = 2{,}399$, $2{,}397$ triangles, binary 2-paths $= 642{,}396$): `5,264,973` VM instructions (`3.89x` over $K=200$), `6,043,088` bytes (`4.10x`), `225,399` objects.
     Total work scales linearly ($O(|E|)$, far below the worst-case AGM bound $O(|E|^{3/2})$ and avoiding the $O(K^2)$ intermediate blowup entirely).
  2. **QuickCheck & Differential Correctness (`v5_tests.sml`, `--lint=2`, `-O2`, `--heap-limit 16777216`):**
     All 13 test suites pass (13 passed, 0 failed), including `lib/test/property` QuickCheck checks proving `Lftj.wcoj` equals nested binary equijoins on arbitrary random graphs across triangles, 4-cliques, diamonds, self-loops, and empty relations; `Datalog.evalSemiNaive` matches `Datalog.evalNaive` on random transitive closure + stratified negation (reducing `ruleEvals` from 60 to 31 on a 30-node chain); and `V5` passes `D6` (`KeyConflict`, `NaNKey`, `TotalOrder`, `upsert`, `insertWith`), `UC8` (`Rational.t`, non-`eqtype` `RealInf.t`, custom ADTs), `divide`, `window`/`rolling`, `asofJoin`, `pivot`/`melt`, `explode`, `describe`, `sample`, and `Csv`/`JsonBridge`/`SqliteBridge`/`TableFmt`/`ParityHarness` round-trips inside a 16 MiB bounded heap.
  3. **SML '97 Typing & Representation Observations:**
     - Separating `TrieRel` (`'v t`) from `V5.cell` keeps graph/WCOJ kernels unboxed (`int TrieRel.t`) when all columns share a type, while `Lftj.mkVarTy` (generative `exn` prism) provides type-safe heterogeneous multi-way joins over arbitrary SML types (`int`, `string`, `Rational.t`) without compiler changes.
     - Requiring `V5.cell` for heterogeneous parity tables (`V5.rel`) disables SML polymorphic equality (`=`) on `V5.cell` because `CCustom` holds comparison closures; comparisons must route through `V5.cellOrdHash` or `ParityHarness.cellToParity` / `showCell`.
     - Sorting and deduplicating into flat CSR `levels`/`offsets` yields $O(\log n + k)$ `rangeLookup` and $O(|R| + |S|)$ `divide`, at the cost of full trie rebuild on persistent point mutations (`insert`/`upsert`/`delete`) and non-zero permutation-cache memory when multiple join orders are touched.
- Decision: Keep `TrieRel` polymorphic over `'v` (so `Lftj` and `Datalog` run directly on unboxed `int` tries when homogeneous, and via `cell` / `var_ty` when heterogeneous); expose `Lftj.wcoj` both directly on `TrieRel.t` and through `V5.wcoj` on `V5.rel`; cache permuted tries lazily per `TrieRel.t` on first access.
- Impact: Establishes `V5` as the asymptotic reference for cyclic multi-way joins (`UC6`, `B7`) and recursive Datalog, while quantifying the permutation-cache and mutation rebuild tradeoffs for `UC3`/`UC4` and Phase 2 hybrid synthesis (`V8`).
