# Pillar 1 Roadmap: Group Theory (`lib/math/group` & `lib/compat/magma/group`)

Sub-roadmap of [../magma.md](../magma.md) (`P1`). Implements all **23** finite,
infinite, finitely presented, polycyclic, braid, rewrite-system, automatic,
hyperbolic, straight-line-program, and semigroup/monoid group-theory chapters
of Magma V2.30 (**Parts IX & X**: `H64`-`H75` and `H77`-`H87`; `H76` *Reductive
Groups* lives in [lie.md](lie.md), and `H77` *Abelian Groups* core lives in
`lib/math/algebra` from Pillar 0 and is bridged here into general group
homomorphisms and `MagmaGroup`).

Depends on: **Pillar 0** (`lib/math/algebra` v2, `lib/math/linalg` row-vector
refactor, `lib/sparse/exact`, `lib/math/poly`, `lib/math/data` v2 hooks).

---

## Magma V2.30 Chapter Coverage Ledger (`23` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules (`lib/math/group`) | `lib/compat/magma/group` | Primary Oracles |
|---|---|---|---|---|
| `H64` | Groups | `GroupOps`, `GroupBudget` | `MagmaGrp` | GAP 4.12.1, self-verifiers |
| `H65` | Permutation Groups | `PermGroup`, `Bsgs`, `PermBacktrack`, `PermSubgroups` | `MagmaGrpPerm` | GAP 4.12.1, Magma V2.30 golden |
| `H66` | Matrix Groups over General Rings | `MatGroup` | `MagmaGrpMat` | GAP 4.12.1 |
| `H67` | Matrix Groups over Finite Fields | `MatGroupFF`, `CompTree` | `MagmaGrpMatFF` | GAP 4.12.1 (`recog`), Magma golden |
| `H68` | Matrix Groups over Infinite Fields | `MatGroupInf` | `MagmaGrpMatInf` | GAP 4.12.1 (`Polenta`), Magma golden |
| `H69` | Matrix Groups over $\mathbb{Q}$ and $\mathbb{Z}$ | `MatGroupQZ` | `MagmaGrpMatQZ` | GAP 4.12.1, PARI `qfauto`, Magma golden |
| `H70` | Finite Soluble Groups | `PcGroup`, `PcCollector` | `MagmaGrpPC` | GAP 4.12.1 |
| `H71` | Black-Box Groups | `BlackBoxGroup` | `MagmaGrpBB` | GAP 4.12.1 |
| `H72` | Almost Simple Groups | `AlmostSimple` | `MagmaGrpASim` | GAP 4.12.1, Magma golden |
| `H73` | Databases of Groups | `GroupDb` (built-in + `MathTables` GAP hooks) | `MagmaGrpData` | GAP 4.12.1 (`smallgrp`/`transgrp`/`primgrp`) |
| `H74` | Automorphism Groups | `AutoGroup` | `MagmaGrpAuto` | GAP 4.12.1 (`AutPGrp`), Magma golden |
| `H75` | Cohomology and Extensions | `GroupCohom` | `MagmaGrpCoh` | GAP 4.12.1 (`cohomolo`/`hap`), Magma golden |
| `H77` | Abelian Groups (bridge to `AbelianGroup`) | `GroupOps` / `lib/math/algebra` `AbelianGroup` | `MagmaGrpAb` | GAP 4.12.1, PARI 2.19.1 |
| `H78` | Free Groups | `FreeGroup` | `MagmaGrpFree` | GAP 4.12.1 |
| `H79` | Introduction to FP-Groups | `FpGroup` | `MagmaGrpFP` | GAP 4.12.1 |
| `H80` | Finitely Presented Groups | `FpGroup`, `ToddCoxeter`, `FpQuotients` | `MagmaGrpFP` | GAP 4.12.1 (`ACE`/`nq`/`pq`), Magma golden |
| `H81` | Polycyclic Groups | `GpcGroup` | `MagmaGrpGPC` | GAP 4.12.1 (`polycyclic`), Magma golden |
| `H82` | Braid Groups | `BraidGroup` | `MagmaGrpBrd` | GAP (`CHEVIE`), Magma golden + self-check |
| `H83` | Groups Defined by Rewrite Systems | `RwsGroup` (dedicated KBMAG string rewriting) | `MagmaGrpRWS` | GAP (`kbmag`), Magma golden |
| `H84` | Automatic and Hyperbolic Groups | `AutoHypGroup` | `MagmaGrpAtc` | GAP (`kbmag`), Magma golden |
| `H85` | Groups of Straight-Line Programs | `SlpGroup` | `MagmaGrpSLP` | GAP 4.12.1 (`StraightLineProgram`) |
| `H86` | Finitely Presented Semigroups | `FpSemigroup` | `MagmaSgpFP` | GAP 4.12.1 (`semigroups`) |
| `H87` | Monoids Given by Rewrite Systems | `RwsMonoid` | `MagmaMonRWS` | GAP (`kbmag`), Magma golden |

---

## Acyclic `library.build` Blueprint

```text
lib/math/group/library.build:
  requires collections random rational math/algebra math/nt math/poly math/linalg sparse/exact end
  (* ZERO lib/io, ZERO lib/compress, ZERO lib/math/nf, ZERO lib/logic, ZERO compat/* *)

lib/compat/magma/group/library.build:
  requires collections random rational math/algebra math/data math/linalg math/group end
```

---

## SML '97 Design Principles & Global Conventions

1. **Right-Action Uniformity (`D4`):** Every permutation group, matrix group
   action on row vectors (`v * g`), Schreier tree edge (`pt^g`), conjugation
   (`g^-1 * x * g`), commutator (`x^-1 * y^-1 * x * y`), and homomorphism
   composition (`f * g` = `MathMap.composeHom`) follows Rune's global
   Magma/GAP right-action convention.
2. **Strict Zero-`ref` Immutability (`D7`):**
   - `PermGroup.t` is an immutable enriched handle carrying `{degree, gens,
     bsgs : Bsgs.t, provenance : MathError.provenance, order : IntInf.int}`.
     `PermGroup.fromGens` computes the BSGS once and returns the immutable
     handle (with `PermGroup.fromGensUnverified` / `verifyBsgs` for opt-in
     `MonteCarlo`).
   - `PcGroup.t`, `GpcGroup.t`, `FpGroup.t`, `MatGroupFF.t` (carrying its
     immutable `CompTree.node` tree), and `RwsGroup.t` (carrying its immutable
     rewrite rules + trie/FSA) contain zero hidden `ref` caches.
3. **Explicit Randomness & Semi-Decidability (`D8`):**
   - `GroupBudget.t` pairs with `MathBudget.t`:
     `{math : MathBudget.t, maxCosets : int, maxBacktrackNodes : int,
     maxRewriteRules : int, maxFsaStates : int, maxSubgroups : int,
     maxCompTreeDepth : int}`.
   - Randomized algorithms (Random Schreier-Sims, Product Replacement,
     Composition Tree, `LMG*`, MeatAxe inside `MatGroupFF`) take explicit
     `Random.gen`, default to `MathError.LasVegas` (Sims verification ->
     `Proven`), and support opt-in `MathError.MonteCarlo {errorBound}`
     (`Probable`).
   - Semi-decidable procedures (`ToddCoxeter.enumerate`, `RwsGroup.knuthBendix`,
     `AutoHypGroup.automaticStructure`, `FpGroup.isTrivial`,
     `MatGroupInf.isFinite`) return `('a, 'p) MathError.decision`.
4. **Dedicated Free-Monoid String Rewriting (`D5`):** `RwsGroup`, `RwsMonoid`,
   and `AutoHypGroup` use packed `int vector` words (`+i` generator, `~i`
   inverse), ShortLex / WreathProd / Recursive orderings, Aho-Corasick / trie
   reduction, and word-difference DFAs -- never funneling string rewriting
   through first-order `Term.t`.

---

## Algorithmic Specifications by Subsystem

### 1. Permutation Groups & BSGS (`H64`, `H65`)
- **BSGS (`Bsgs`):** Deterministic Schreier-Sims for small degrees ($n \le 100$)
  and Randomized Schreier-Sims with shallow Schreier trees + **Sims Verify**
  (and Todd-Coxeter-Sims verification) for larger degrees; base change via
  conjugation and cyclic base swaps; exact `sift`, `order`, `strongGens`,
  `transversal`, `randomElement` (uniform via BSGS).
- **Orbits, Blocks & Actions (`PermGroup`):** Orbit-stabilizer, Schreier
  vectors, Atkinson's $O(n^2)$ / $O(n \log n)$ minimal block system finder,
  `isTransitive`, `isPrimitive`, `actionOnOrbits`, `actionOnBlocks`,
  `actionOnCosets`, `GSet` actions.
- **Partition Backtrack (`PermBacktrack`):** Leon's partition-refinement
  backtrack search (`setStabilizer`, `centralizer`, `normalizer`,
  `intersection`, `isConjugate`, `conjugatingElement`, `sylowSubgroup` via
  Kantor/Butler-Cannon).
- **Structure & Subgroup Lattice (`PermSubgroups`):** Derived series, lower &
  upper central series, solvable radical (`radical` via Babai-Luks /
  Holt-Cannon), socle, chief & composition series (`chiefSeries`,
  `compositionFactors` with simple group naming), **Cannon-Holt-Slattery**
  conjugacy classes, **Cannon-Cox-Holt** `normalSubgroups`, `maximalSubgroups`
  (Aschbacher/O'Nan-Scott reduction), and cyclic-extension `subgroupLattice`.
- **Standard Constructors:** `sym n`, `alt n`, `cyclic n`, `dihedral n`,
  `directProduct`, `wreathProduct` (imprimitive & product action),
  `subdirectProduct`, `semidirectProduct`.

### 2. Matrix Groups (`H66`-`H69`)
- **General Matrix Groups (`MatGroup`, `H66`):** Classical generators over any
  `RingCtx.ring_ctx` (`GL`, `SL`, `Sp`, `GO`, `SO`, `Omega`, `GU`, `SU`),
  row-space linear actions, faithful permutation representation for small
  finite groups.
- **Matrix Groups over Finite Fields (`MatGroupFF`, `CompTree`, `H67`):**
  - Inline Holt-Rees MeatAxe reduction (shared cleanly with `lib/math/rep` in
    Pillar 2; Pillar 1 implements the finite-field irreducible-splitting
    kernel or imports a shared `MeatAxeCore` factorized cleanly into `linalg`
    or `group` -- specifically, placing minimal finite-field `SpinBasis` /
    Norton irreducibility helper in `math/linalg` avoids any `group <-> rep`
    cycle!).
  - **Aschbacher classification & Composition Tree (`CompTree`):** Geometric
    reductions ($C_1$ reducible, $C_2$ imprimitive, $C_3$ semilinear, $C_4$/$C_7$
    tensor products, $C_5$ subfield, $C_6$ extraspecial normalizer, $C_8$
    classical form preservation) + constructive recognition of classical
    groups (`recogniseSL`, `recogniseClassical`, `recogniseSmallDegree`) +
    black-box leaf recognition -> `LMGOrder`, `LMGMembership`, `LMGSylow`,
    `LMGChiefFactors`, `LMGCompositionFactors`, `LMGRadical`.
- **Infinite Fields (`MatGroupInf`, `H68`):** Congruence homomorphism modulo
  good prime/ideal (Minkowski kernel theorem), exact `isFinite` (decidable
  over $\mathbb{Q}$, $K$, $K(t)$), **Polenta** algorithms (`isSoluble`,
  `isNilpotent`, `isAbelian`, `isCompletelyReducible`, polycyclic presentation
  of soluble matrix groups).
- **$\mathbb{Q}$ and $\mathbb{Z}$ Matrix Groups (`MatGroupQZ`, `H69`):**
  Reynold-averaged positive-definite invariant Gram matrix via `Lattice`,
  finiteness & isomorphism via `Lattice.qfAuto` / `Lattice.qfIsom`,
  Kirschmer-Souvignier `normalizerGLZ` and `isConjugateGLZ` / `GLQ`.

### 3. Finite Soluble / PC Groups & Infinite Polycyclic Groups (`H70`, `H81`)
- **Finite PC Groups (`PcGroup`, `PcCollector`, `H70`):** Consistent
  power-conjugate presentations, collection from the left (CFTL), special
  ag-systems (Leedham-Green), induced generating sequences (IGS),
  `hallSubgroup`, `sylowBasis`, `carterSubgroup`, `fittingSubgroup`,
  `frattiniSubgroup`, `complements` (1-cocycles), `conjugacyClasses`
  (Mecky-Neub\"user), `normalSubgroups`, `maximalSubgroups`, `subgroups`,
  **Eick-Leedham-Green-O'Brien** `isIsomorphic` & `automorphismGroup` for
  $p$-groups and soluble groups, plus Newman-O'Brien `$p$-group generation`.
- **Infinite Polycyclic Groups (`GpcGroup`, `H81`):** Consistent polycyclic
  presentations with infinite cyclic relative orders, Deep Thought /
  from-the-left collector, subgroup membership, index, normalizer,
  centralizer, torsion/Fitting subgroups, nilpotent quotient presentations.

### 4. Black-Box, SLP, Almost Simple, Automorphism Groups, Cohomology & DBs (`H71`-`H75`)
- **SLP & Black-Box (`SlpGroup`, `BlackBoxGroup`, `H85`, `H71`):** DAG
  straight-line programs (`evaluate`, `compress`, `length`), **Celler-Leedham-
  Green-Murray-Niemeyer-O'Brien** Product Replacement (`RandomProcess`),
  black-box constructive membership witnesses.
- **Almost Simple Groups (`AlmostSimple`, `H72`):** Simple group recognition
  by order/element orders/composition factors (`simpleGroupName`), classical
  maximal subgroup constructors (`classicalMaximals` for low-dimension
  classical groups), standard generators.
- **Automorphism Groups (`AutoGroup`, `H74`):** Cannon-Holt automorphism group
  algorithm via soluble radical lifting + characteristic subgroup series,
  `innerAutomorphisms`, `outerOrder`, `isInner`, `holomorph`, faithful
  permutation representation of $\operatorname{Aut}(G)$.
- **Cohomology & Extensions (`GroupCohom`, `H75`):** Holt's cohomology module
  over finite fields / $\mathbb{Z}$ / $\mathbb{Z}/m\mathbb{Z}$ (`H^0`, `H^1`
  derivations/inner derivations, `H^2` via presentation + linear system over
  `MatCtx`/`SparseExactCore`), `splitExtensions`, `extensions`,
  `distinctExtensions` (orbits under $\operatorname{Aut}(G) \times \operatorname{Aut}(M)$),
  inflation, restriction, and corestriction.
- **Group Databases (`GroupDb`, `H73`):** Compact built-in algorithmic
  generators/tables offline (`SmallGroups` order $\le 64$, `TransitiveGroups`
  deg $\le 12$, `PrimitiveGroups` deg $\le 20$, small perfect & atlas simple
  groups) + pure `MathTables` hooks (`smallGroupHook`, `transGroupHook`,
  `primGroupHook`) reading GAP `smallgrp`/`transgrp`/`primgrp`/`perfgrp`
  datasets cleanly with zero I/O inside `lib/math/group`.

### 5. Free, FP, Braid, Rewriting, Automatic/Hyperbolic & Semigroups (`H78`-`H80`, `H82`-`H84`, `H86`-`H87`)
- **Free Groups (`FreeGroup`, `H78`):** Reduced words, cyclically reduced
  conjugacy, Nielsen reduction (`nielsenBasis`), Stallings graph foldings
  (exact subgroup membership, index, intersection, free-group automorphisms).
- **Finitely Presented Groups (`FpGroup`, `ToddCoxeter`, `FpQuotients`, `H79`-`H80`):**
  - **Havas/ACE-style Todd-Coxeter** coset enumeration (HLT + Felsch
    strategies, coincidence processing, standardization, explicit `maxCosets`
    budget -> `Decided | Undetermined`).
  - **Reidemeister-Schreier** (`rewrite`) + **Tietze simplification**
    (`simplify`: elimination of redundant generators/relators, substring
    replacement).
  - **Sims `lowIndexSubgroups`** & `lowIndexNormalSubgroups` (backtrack over
    partial coset tables).
  - **Quotient engines:** `abelianQuotient` (via `AbelianGroup.fromRelations`
    / `IntMat.snf`), Havas-Newman **$p$-quotient (`pQuotient`)**, Nickel
    **nilpotent quotient (`nilpotentQuotient`)**, Plesken-Br\"uckner / Niemeyer
    **soluble quotient (`solubleQuotient`)**, and `simpleQuotients` /
    `gQuotients` (homomorphism search into target finite group).
- **Braid Groups (`BraidGroup`, `H82`):** Artin presentation & Birman-Ko-Lee
  (BKL) dual presentation, **Garside left/right greedy normal forms** (`CFP`),
  exact word problem, **Elrifai-Morton / Gebhardt ultra-summit sets** for
  conjugacy (`isConjugate`, `conjugatingElement`), centralizers, and Burau +
  Lawrence-Krammer matrix representations.
- **String Rewriting, Automatic & Hyperbolic Groups (`RwsGroup`, `RwsMonoid`, `AutoHypGroup`, `H83`, `H84`, `H87`):**
  - **KBMAG-style Knuth-Bendix** on free monoids/groups: ShortLex, WtLex, and
    WreathProd orderings; trie-indexed left-to-right reduction; overlap critical
    pair queue with confluence check & budget cap (`Decided | Undetermined`).
  - **Automatic structures (`AutoHypGroup`):** Word-difference FSA
    construction, multiplier automata, word acceptor DFA, axiom verification
    (Holt-Epstein), rational growth series (`growthFunction`), and
    small-cancellation $C'(1/6)$ / Dehn-algorithm hyperbolicity certification.
- **FP Semigroups (`FpSemigroup`, `H86`):** Free & FP semigroups/monoids,
  semigroup Todd-Coxeter, finite transformation semigroup conversion, and
  **Green's relations** ($\mathcal{L}, \mathcal{R}, \mathcal{H}, \mathcal{D},
  \mathcal{J}$ classes, regular $\mathcal{D}$-classes, Sch\"utzenberger groups).

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracle:** **GAP 4.12.1** (`/usr/bin/gap`) verifying
  group orders, BSGS/orbits/blocks/stabilizers, conjugacy classes, normal &
  maximal subgroups, subgroup lattices, Sylow/Hall subgroups, PC/polycyclic
  groups, matrix group orders & composition factors, Todd-Coxeter coset
  indices, Reidemeister-Schreier, low-index subgroups, $p$/nilpotent quotients,
  automorphism group orders, $H^1$/$H^2$ dimensions, SmallGroups/TransitiveGroups
  lookup, and Green's relations.
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/groups.json`):**
  CompositionTree/LMG on finite matrix groups, Polenta infinite matrix groups,
  $\operatorname{GL}(n,\mathbb{Z})$ conjugacy, Braid ultra-summit conjugacy,
  KBMAG automatic growth functions, and `DistinctExtensions` cohomology counts.
- **Mathematical Self-Verifiers:** Every BSGS verifies all generator images &
  Schreier relations; every subgroup/conjugacy/homomorphism verifies closure
  and homomorphism law; every extension verifies 2-cocycle identity and group
  axioms; every braid conjugacy verifies $c^{-1} u c = v$ in Garside normal
  form; every confluent RWS verifies all critical-pair overlaps join.
- **16 MiB Bomb Bounds (`math/@bomb-bound`):** Malicious inputs (degree-$10^6$
  permutation claims, infinite FP group `ToddCoxeter` hitting `maxCosets`,
  non-terminating `RwsGroup` hitting `maxRewriteRules`, huge `LowIndexSubgroups`
  depth) terminate cleanly with `Undetermined` or `MathError.Budget` inside
  `--heap-size 16777216 --heap-limit 16777216`.

---

## Milestone DAG (`P1.M0`-`P1.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P1.M0** | Draft and verify all verbatim `lib/math/group/*_sig.sml` and `lib/compat/magma/group/*_sig.sml` headers with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P1.M1** | `GroupBudget`, `GroupOps`, `PermGroup`, `Bsgs`, `PermBacktrack`, `PermSubgroups` (`H64`, `H65`) + `SlpGroup` (`H85`) + `BlackBoxGroup` (`H71`) | `P1.M0` |
| **P1.M2** | `PcCollector`, `PcGroup` (`H70`), `GpcGroup` (`H81`), `AbelianGroup` bridge (`H77`) | `P1.M1` |
| **P1.M3** | `MatGroup` (`H66`), `MatGroupFF` + `CompTree` (`H67`), `MatGroupInf` (`H68`), `MatGroupQZ` (`H69`), `AlmostSimple` (`H72`) | `P1.M1`, `P1.M2` |
| **P1.M4** | `AutoGroup` (`H74`), `GroupCohom` (`H75`), `GroupDb` (`H73`: built-in small tables + `MathTables` GAP hooks) | `P1.M2`, `P1.M3` |
| **P1.M5** | `FreeGroup` (`H78`), `FpGroup`, `ToddCoxeter`, `FpQuotients` (`H79`, `H80`: Reidemeister-Schreier, Tietze, LowIndex, Abelian/$p$/Nilpotent/Soluble/Simple quotients) | `P1.M1`, `P1.M2` |
| **P1.M6** | `BraidGroup` (`H82`), `RwsGroup` (`H83`), `RwsMonoid` (`H87`), `AutoHypGroup` (`H84`), `FpSemigroup` (`H86`) | `P1.M5` |
| **P1.M7** | Typed `lib/compat/magma/group` facade (`MagmaGrp`, `MagmaGrpPerm`, `MagmaGrpMat*`, `MagmaGrpPC`, `MagmaGrpFP`, `MagmaGrpBrd`, `MagmaGrpRWS`, `MagmaGrpCoh`, `MagmaGrpData`, `MagmaSgpFP`) | `P1.M4`, `P1.M6` |
| **P1.M8** | Pillar 1 vertical-slice verification gate: GAP 4.12.1 + Magma V2.30 golden `magmaconf` slice, `props.sml` QuickCheck properties, 16 MiB bomb proofs, `runedoc` pages, `make check-docs` | `P1.M7` |
