# Pillar 9 Roadmap: Unified `lib/compat/magma` (`MagmaVal`), `magmaconf` Multi-Oracle Harness, Golden Recorder, Bombs, Benchmarks & Examples

Sub-roadmap of [../magma.md](../magma.md) (`P9`). Unifies the eight
vertically sliced domain facades (`lib/compat/magma/{group,alg,rep,lie,commalg,
fields,geom,arith,discrete}`) under a thin polymorphic `MagmaVal` dispatcher
in **`lib/compat/magma`**, delivers the full offline-first multi-oracle
differential test suite **`bin/rune-external magmaconf`** plus the polite
sequential cache-backed **`https://magma-maths.org/calc/` V2.30 golden
recorder**, proves 16 MiB fixed-heap safety across all 24 `lib/math/*`
libraries, and ships deterministic `-O2 --count` benchmarks, six standalone
`RuneOnly` examples, and complete `runedoc` / CI integration.

Depends on: **Pillars 1-8** (note: `tests/runner/magmaconf.sml` and the golden
recorder tool are scaffolded right after Pillar 0 so Pillars 1-8 plug their
vertical slices in incrementally, while Pillar 9 performs final cross-pillar
unification and sign-off).

---

## Hybrid `lib/compat/magma` Architecture (`D9`)

### 1. Per-Vendor Isolated Facade Tree
```text
lib/compat/magma/
  group/     -> MagmaGrp, MagmaGrpPerm, MagmaGrpMat*, MagmaGrpPC, MagmaGrpFP, MagmaGrpBrd, MagmaGrpRWS, MagmaGrpCoh, MagmaGrpData, MagmaSgpFP
  alg/       -> MagmaAlgGen, MagmaAlgCon, MagmaAlgAss, MagmaAlgFP, MagmaAlgMat, MagmaAlgGrp, MagmaAlgBas, MagmaAlgInv, MagmaAlgClff, MagmaAlgNAss
  rep/       -> MagmaModAlg, MagmaChtr, MagmaRepSym, MagmaModPGalRep, MagmaGrpRep
  lie/       -> MagmaCartan, MagmaRootSys, MagmaRootDtm, MagmaGrpCox, MagmaGrpRfl, MagmaAlgLie*, MagmaAlgQEA, MagmaGrpLie, MagmaGrpRed, MagmaLieReps
  commalg/   -> MagmaRngPol, MagmaRngMPol, MagmaRngSer, MagmaRngLaz, MagmaRngPowAlg, MagmaNwtnPgon, MagmaGB, MagmaIdeal, MagmaRngMPolLoc, MagmaAlgAff, MagmaPMod, MagmaRngInvar, MagmaRngDiff
  fields/    -> MagmaFldNum, MagmaFldQuad, MagmaFldCyc, MagmaRngOrd*, MagmaFldAb, MagmaAlgEtQ, MagmaGrpDrch, MagmaFldAC, MagmaFldFun*, MagmaArtRep, MagmaRngLoc*, MagmaRngVal, MagmaRngGal, MagmaRngSlope, MagmaGalRep, MagmaModDed
  geom/      -> MagmaScheme, MagmaSheaf, MagmaCrv, MagmaGrphRes, MagmaAlgSrf, MagmaRieSrf, MagmaGrdRng, MagmaToric, MagmaSmpCpx, MagmaPlane, MagmaIncGeom, MagmaPolyhedra
  arith/     -> MagmaAlgQuat, MagmaCrvCon, MagmaCrvEll*, MagmaCrvG1, MagmaCrvG3, MagmaCrvHyp, MagmaCrvMod, MagmaSmallModCrv, MagmaGrpPSL2*, MagmaModFrm*, MagmaModSym, MagmaModBrdt, MagmaModSS, MagmaModAbVar, MagmaRepLoc, MagmaHgm, MagmaLseries
  discrete/  -> MagmaRing, MagmaMat, MagmaSMat, MagmaModTupFld, MagmaFldForms, MagmaLat*, MagmaQuad*, MagmaModRng, MagmaModCpx, MagmaTenSpc, MagmaEnumComb, MagmaTableau, MagmaAlgSym, MagmaDesign, MagmaHadamard, MagmaGraph, MagmaMultiGraph, MagmaNetwork, MagmaCode*, MagmaQECC, MagmaPseudoRandom, MagmaLP
  library.build -> MagmaVal, Magma (unified cross-domain polymorphic facade)
```

- **Strict Per-Vendor Isolation (`D9`):** Enforced mechanically by
  `docs-compat-isolation` (`tests/runner/docchecks.sml`). Zero libraries under
  `lib/` outside `lib/compat/magma*` may depend on `compat/magma*`, and
  `lib/compat/magma*` may NEVER depend on `compat/pari*`.
- **Two-Level Flattened Doc Paths:** Every nested sub-library outputs its
  generated `runedoc` pages to `docs/lib/compat/magma-<sublib>` (matching
  `compat/pari/plot` -> `docs/lib/compat/pari-plot`) so `--basis-docs
  ../../basis` stays uniform across all libraries.
- **Shallow Zero-Logic Rule:** Every function in `lib/compat/magma/*` is a
  shallow adapter unpacking Magma arguments / option records, dispatching to
  Layer 1 `lib/math/*`, and re-wrapping tuple returns. Zero mathematical
  algorithms live under `lib/compat/*`.

### 2. Thin `MagmaVal` Dynamic Dispatcher
`lib/compat/magma/magma_val_sig.sml` (`MAGMA_VAL`) + `magma_sig.sml` (`MAGMA`)
provide:
- `MagmaVal.ctx` -- immutable execution context bundling `{budget : MathBudget.t,
  prec : int, rng : Random.gen, randMode : MathError.rand_mode, tables : MathData.config}`
  (zero hidden mutable globals; returns updated `ctx` when random draws occur).
- `MagmaVal.t` -- tagged sum type wrapping handles from every domain
  (`MInt`, `MRat`, `MReal`, `MComplex`, `MFinField`, `MGaloisRing`, `MPoly`,
  `MMPoly`, `MMat`, `MSMat`, `MLat`, `MPermGrp`, `MMatGrp`, `MPcGrp`, `MFpGrp`,
  `MAbelGrp`, `MAlg`, `MLieAlg`, `MIdeal`, `MFunField`, `MNumField`, `MScheme`,
  `MCurve`, `MModFrm`, `MCode`, `MPolytope`, `MGraph`, `MList`, `MTuple`, `MMap`, ...).
- `MagmaVal.format` / `MagmaVal.parseLiteral` -- canonical Magma ASCII
  formatting and literal parser used directly by `magmaconf` to compare Rune
  results against Magma V2.30 golden outputs!
- `Magma` polymorphic top-level wrappers for Magma's most heavily overloaded
  cross-domain intrinsics (`Order`, `Dimension`, `Rank`, `Basis`, `Generators`,
  `Kernel`, `Image`, `Quotient`, `Substructure`, `Ideal`, `Factorization`,
  `Roots`, `MinimalPolynomial`, `CharacteristicPolynomial`, `Discriminant`,
  `Norm`, `Trace`, `AutomorphismGroup`, `IsIsomorphic`, `Evaluate`, `Points`,
  `Divisor`, `LSeries`, `HeckeOperator`, `WeightDistribution`).

---

## Six-Tier Offline-First Multi-Oracle Verification (`bin/rune-external magmaconf`)

`tests/runner/magmaconf.sml` follows `tests/runner/pariconf.sml` and
`ConfHarness` (`--oracle-check` strict, `--no-oracle` offline golden-only,
`--only <pillar|suite>`, `--list`, zero hardcoded host paths):

| Tier | Local Oracle / Source | Probed Binary / Env | Domains Verified |
|---|---|---|---|
| **Tier 1** | **GAP 4.12.1** | `GAP_BIN` / `/usr/bin/gap -q` | Perm/Matrix/PC/FP/Polycyclic/Braid/Semigroup groups, character tables, MeatAxe, cohomology, Small/Transitive/Primitive DBs, Lie algebras, polar spaces, linear codes, designs |
| **Tier 2** | **Singular 4.3.2** | `SINGULAR_BIN` / `/usr/bin/Singular -q` | Multivariate GCD/factoring, F4/Groebner/FGLM, primary decomp, radicals, local Mora standard bases, Milnor/Tjurina, syzygies, minimal free resolutions, Betti tables, invariant theory, schemes, non-comm `Letterplace` |
| **Tier 3** | **PARI/GP 2.19.1 & FLINT 3 / Arb / Calcium** | `PARI_GP_BIN`, `-lflint` | Number theory, polynomials, $p$-adics, lattices, number fields, CSAs, elliptic & hyperelliptic curves, modular forms/symbols, $L$-functions, certified ball evaluations |
| **Tier 4** | **Normaliz, Polymake, nauty (`dreadnaut`), bliss, Z3, Python (`SymPy`/`SciPy`/`NetworkX`/`mpmath`/`gmpy2`)** | PATH / env overrides | Convex polytopes/cones/fans/Ehrhart/toric varieties, graph/design/Hadamard/code canonical forms & autos, exact LP/MILP, tableaux/RSK/symmetric functions |
| **Tier 5** | **Independent Mathematical Self-Verifiers** | Built into Rune | BSGS generator/Schreier checks, character orthogonality, Jacobi/Chevalley/Bruhat checks, Buchberger S-poly & exactness checks, Riemann-Roch theorem, Eichler mass formula, Hecke commutativity, MacWilliams & Pauli commutation, LP strong duality |
| **Tier 6** | **Committed Magma V2.30 Golden Fixtures** | `tests/external/magma/golden/*.json` (100% offline!) | Replays verified Magma V2.30 outputs across all 9 pillars, focusing especially on Magma-unique algorithms (function fields, Witt/Drinfeld, V2.29 \'etale algebras/reductive groups/group reps/algebraic MFs, Del Pezzo/K3, Neurohr Riemann surfaces, Fisher genus-1 models, Dixmier-Ohno quartics, Chabauty-Coleman, Voight Shimura curves, Hilbert/Bianchi MFs, AG/$\mathbb{Z}_4$/quantum codes) |

### Polite Sequential `https://magma-maths.org/calc/` V2.30 Golden Recorder (`scripts/record-magma-golden.py`)

Strictly a **manual / developer-invoked offline fixture recorder** -- NEVER
called by `make check`, `bin/rune-test`, or `bin/rune-external magmaconf`!
Enforces hard politeness and calculator invariants:
1. **Strict single-flight concurrency (`max_concurrency = 1`):** Enforced via
   an OS `flock` lockfile (`~/.cache/rune-magma-calc.lock`) so even accidental
   parallel invocations can NEVER send more than one HTTP request at once.
2. **Polite rate throttling:** Minimum `3.0` second pause between consecutive
   requests, exponential backoff on HTTP 429/5xx, hard abort after 3 failures.
3. **Aggressive batching within V2.30 calculator limits:** Packs 20-50 test
   cases per single request (`< 40 KiB` UTF-8 Magma script under the `50 KiB`
   input cap; structured compact JSON/TSV stdout `< 16 KiB` under the `20 KiB`
   output cap; each batch `< 30s` CPU well below the `5 min` / `640 MiB` cap).
4. **Content-addressed caching & provenance:** Stores SHA-256 of every Magma
   query script alongside exact Magma V2.30 version banner, timestamp, and
   verified output in `tests/external/magma/golden/<pillar>.json`, so unchanged
   queries are NEVER re-sent over the network.

---

## 16 MiB Fixed-Heap Bomb Suite, Benchmarks & Standalone Examples

### 1. 16 MiB Fixed-Heap Bomb Proof (`tests/runner/math-bomb-bound.sml` -> `math/@bomb-bound`)
Extends Rune's existing 16 MiB fixed-heap bomb test (`--heap-size 16777216
--heap-limit 16777216`) to include adversarial inputs across every new Pillar
1-8 library:
- `group`: degree-$10^6$ perm, infinite Todd-Coxeter presentation, non-terminating KBMAG RWS, deep LowIndexSubgroups.
- `ncalg`/`rep`/`lie`: non-terminating `FpAlg` Groebner, high-dim Clifford, high-weight Freudenthal, huge quantum canonical basis.
- `commalg`/`scheme`/`polytope`: Cyclic-$n$ / Mayr-Meyer F4 bomb, vertex-explosion DD polytope, deep blowup chain.
- `funfield`/`curve`/`modform`/`code`: high-degree Montes/Riemann-Roch, huge $S$-integral / descent search, oversized Zimmermann minimum-weight & Kneser genus bombs.
Every bomb must terminate cleanly with `Undetermined` or `MathError.Budget`
with zero OOM aborts.

### 2. Deterministic `-O2 --count` Benchmarks (`tests/lib/math/magma_bench.sml`)
Tracks instruction counts and allocation counts across representative
workloads in all 9 pillars: BSGS on $M_{24}$ / $\mathrm{PSL}_3(\mathbb{F}_4)$,
Dixon-Schneider character table of $A_7$ / $\mathrm{SL}_2(\mathbb{F}_7)$,
$F_4$ on Katsura-5 / Cyclic-5 over $\mathbb{F}_{32003}$, GTZ primary
decomposition, Hess Riemann-Roch on Hermitian curve over $\mathbb{F}_{16}$,
Normaliz-parity 4D reflexive polytope Ehrhart, genus-2 2-Selmer + Chabauty,
Hilbert modular forms over $\mathbb{Q}(\sqrt{5})$, and Brouwer-Zimmermann
minimum weight on binary Golay $G_{24}$ & $[31, 16]$ BCH codes.

### 3. Six Standalone `RuneOnly` Examples (`examples/math/`)
Registered in `tests/runner/exampleprojects.sml`, each supporting default run,
`--help`, and optional `--out DIR` plot/report export:
1. `examples/math/galois_group_atlas/` -- Fieker-Kl\"uners Galois group +
   BSGS subgroup lattice + Dixon-Schneider character table + Artin $L$-series.
2. `examples/math/invariant_scheme/` -- Finite-group invariant ring (Molien +
   primary/secondary invariants) -> quotient variety -> minimal free resolution
   & Betti table.
3. `examples/math/ag_goppa_code/` -- Hermitian algebraic function field ->
   places & Hess Riemann-Roch -> AG Goppa code -> weight enumerator & decoding.
4. `examples/math/genus2_chabauty/` -- Genus-2 curve -> Cantor Jacobian ->
   2-Selmer bound -> Chabauty-Coleman rational points + Neurohr period matrix.
5. `examples/math/hilbert_algebraic_mf/` -- Hilbert modular forms over
   $\mathbb{Q}(\sqrt{5})$ & V2.29 orthogonal algebraic modular forms via Kneser
   neighbors + Hecke eigenvalues.
6. `examples/math/toric_quantum/` -- Reflexive polytope -> toric Fano variety
   & Ehrhart polynomial + CSS quantum stabilizer code & symplectic weights.

---

## Milestone DAG (`P9.M0`-`P9.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P9.M0** | Draft and verify verbatim `lib/compat/magma/{magma_val_sig,magma_sig}.sml` with `rune --typecheck-only` & `runedoc --lint`; scaffold `tests/runner/magmaconf.sml` and `scripts/record-magma-golden.py` early (right after `P0.M7` so `P1`-`P8` plug in incrementally) | `P0.M7` (scaffold) / `P1`-`P8` (final) |
| **P9.M1** | Implement unified `MagmaVal` dynamic ADT, canonical Magma ASCII parser/formatter, and `Magma` cross-domain polymorphic intrinsic dispatcher wrapping all 9 domain facades | `P1`-`P8` |
| **P9.M2** | Complete `bin/rune-external magmaconf` unifying all 6 oracle tiers + mechanical 173-chapter V2.30 completeness ledger checker | `P9.M1` |
| **P9.M3** | Complete 16 MiB fixed-heap `math/@bomb-bound` coverage across all 24 `lib/math/*` libraries + `tests/lib/math/magma_bench.sml` `-O2 --count` benchmarks | `P9.M1` |
| **P9.M4** | Six standalone `RuneOnly` examples under `examples/math/` registered in `tests/runner/exampleprojects.sml` | `P9.M1` |
| **P9.M5** | Full `runedoc` pages (`docs/lib/math/*`, `docs/lib/compat/magma*`, refreshed `docs/lib/README.md`), `Makefile`/`tools.sml`/`components.tsv`/`AGENTS.md` wiring, REPL `:load math/...` & `:load compat/magma` verification | `P9.M2`, `P9.M3`, `P9.M4` |
| **P9.M6** | Final campaign sign-off: `make docs`, `make check-docs`, `make check-docs-generated`, `bin/rune-test --tier test-lib`, `test-repl`, `test-doc`, `pariconf --oracle-check`, `magmaconf --oracle-check`, `math/@bomb-bound`, `cross/@examples`, `make check`, and `## Outcome` | `P9.M5` |
