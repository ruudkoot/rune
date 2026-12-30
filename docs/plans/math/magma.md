# Roadmap: Computational Algebra, Geometry, Number Theory, Combinatorics, Coding Theory & Magma V2.30 Compatibility (`lib/math/*` & `lib/compat/magma/*`)

The completed PARI/GP 2.19.1 port ([pari.md](pari.md), `M0`-`M34`, done
2026-12-21) established Rune's first pure-SML '97 Layer 1 computational
mathematics stack (`lib/math/{algebra,data,float,realinf,nt,poly,padic,linalg,nf,csa,curve,modform,lfun}`
plus `lib/compat/pari` and `lib/compat/pari/plot`) over GMP-backed `IntInf`
and Tier-A `lib/rational`, alongside existing Rune libraries `lib/graph`
(+ `lib/graph/exact`, including McKay nauty), `lib/simplex`, `lib/sparse`,
`lib/tensor`, `lib/logic`, and `lib/stats`.

As the **second major mathematical library port** under Rune's three-layer
mathematical architecture ([math.md](math.md)), this master umbrella roadmap
and its **nine domain pillar sub-roadmaps** (`docs/plans/math/magma/*.md`)
port **all mathematical functionality of Magma V2.30** (accounting mechanically
for all **173** Handbook chapters across **23** Parts at
`https://docs.magma-maths.org/`: **156** mathematical chapters `H18`-`H173`
in scope, and **17** Magma language/aggregate chapters `H1`-`H17` explicitly
mapped to SML '97, `lib/collections`, and `MathMap`) into a strictly acyclic,
100% pure-SML '97, zero-`_prim`, zero-C-FFI, zero-`ref`, zero-graphics,
I/O-free Layer 1 `lib/math/*` ecosystem -- refactoring existing libraries
aggressively to eliminate all duplication between PARI, Magma, and future
SageMath-class library ports, and pairing each pillar with a vertically sliced
hybrid `lib/compat/magma/*` completeness facade and offline-first multi-oracle
differential verification (`bin/rune-external magmaconf`):

- **Pillar 0 -- Algebraic Foundations, Global Convention Unification & Refactoring (this document, `P0.M0`-`P0.M7`):**
  Tightens `docs-compat-isolation` to per-vendor isolation; extracts pure
  zero-`io`/zero-`tensor` `lib/sparse/exact` over `RingCtx` and pure
  zero-`bdd`/zero-`dot` `lib/logic/rewrite`; splits `AssocAlg` out of
  `lib/math/csa` into `lib/math/ncalg` (removing the `math/nf` dependency
  cycle); unifies Layer 1 globally onto Magma/GAP conventions (right-action
  `Perm`, finitely generated ascending `AbelianGroup`, row-HNF / ascending-SNF /
  left-kernel / row-space `IntMat`/`RatMat`/`MatCtx`, row-basis `Lattice`,
  Conway-default `FiniteField`, 0-based matrix/vector indexing) while keeping
  `lib/compat/pari` and `pariconf` 100% green; upgrades `lib/math/algebra` v2
  (`MathError` randomness/semi-decidability types, `MathAlg` `UFD`/`PID`/
  `DEDEKIND_DOMAIN`/`LOCAL_RING`/`NEAR_FIELD`, `RingCtx` v2, first-class
  `MathMap`, `GaloisRing`, constructive immutable `AlgClosure`, `ValRing`,
  `NearField`); and extends `lib/math/data` (`MathData` / `MathTables`) with
  pure hooks for open public datasets.
- **Pillar 1 -- Group Theory ([magma/groups.md](magma/groups.md), `H64`-`H87` excl. `H76`):**
  `lib/math/group` + `lib/compat/magma/group`: Permutation groups (BSGS /
  Schreier-Sims, backtrack search, subgroup lattices, automorphisms), Matrix
  groups over finite/infinite/$\mathbb{Q}$/$\mathbb{Z}$ fields (Aschbacher
  Composition Tree, Polenta, Kirschmer-Souvignier), Soluble/PC & infinite
  Polycyclic groups, Black-box / SLP / Almost-simple groups, Free & FP groups
  (Todd-Coxeter, Reidemeister-Schreier, Tietze, abelian/$p$/nilpotent/soluble/
  simple quotients, LowIndexSubgroups), Braid groups (Garside/BKL), dedicated
  free-monoid/group KBMAG string rewriting & Automatic/Hyperbolic groups, FP
  semigroups/monoids, Group Cohomology ($H^0, H^1, H^2$ & extensions), and
  group databases via `MathTables`.
- **Pillar 2 -- Non-Commutative Algebras & Representation Theory ([magma/algebras-rep.md](magma/algebras-rep.md), `H88`-`H103` excl. `H95`):**
  `lib/math/ncalg` + `lib/math/rep` + `lib/compat/magma/{alg,rep}`: General,
  structure-constant, associative (over arbitrary `FieldCtx` + maximal orders
  over $\mathbb{Z}$/Dedekind), finitely presented (non-commutative Groebner /
  PBW / exterior), matrix, group, basic/quiver (projective resolutions,
  Ext/Tor, $A_\infty$), involution ($*$-algebras), Clifford, and
  non-associative (octonion/composition/Jordan) algebras; Holt-Rees MeatAxe &
  $A$/$K[G]$-modules, ordinary & Brauer character tables (Dixon-Schneider,
  Schur indices), symmetric-group Specht modules, mod-$p$ $(\varphi,\Gamma)$/
  Breuil-Kisin Galois reps, and V2.29 abstract group representations.
- **Pillar 3 -- Lie Theory & Reductive Groups ([magma/lie.md](magma/lie.md), `H76`, `H104`-`H114`):**
  `lib/math/lie` + `lib/compat/magma/lie`: Cartan/Coxeter systems, root
  systems & root data, Coxeter groups (Bruhat, Kazhdan-Lusztig) & real/complex
  Shephard-Todd reflection groups, V2.29 reductive algebraic groups, Lie
  algebras (structure-constant, matrix, simple/reductive, Levi, nilpotent
  orbits, UEA), Kac-Moody algebras, quantum groups $U_q(\mathfrak{g})$ &
  Lusztig canonical bases, groups of Lie type (Chevalley/twisted), and
  highest-weight / Freudenthal / Weyl / crystal representations.
- **Pillar 4 -- Commutative Algebra, Series & Differential Rings ([magma/commalg.md](magma/commalg.md), `H24`-`H25` ext, `H51`-`H53`, `H56`, `H115`-`H121`):**
  `lib/math/poly` upgrades + `lib/math/commalg` + `lib/compat/magma/commalg`:
  Runtime-context `GroebnerCtx`, Faug\`ere $F_4$, FGLM, Groebner walk,
  Hilbert-driven GB, multivariate GCD & factorization over arbitrary fields,
  Puiseux/lazy/algebraic power series & Newton polygons, ideal theory (GTZ/SY
  primary decomposition, radical, saturation, colon, normalization, triangular
  sets), local polynomial rings (Mora standard bases, Milnor/Tjurina), affine
  algebras (Noether normalization), graded/free $P$-modules (syzygies, minimal
  free resolutions, Betti tables, Ext/Tor), finite & reductive Invariant
  Theory (Molien, primary/secondary, Derksen), and differential rings/operators.
- **Pillar 5 -- Global Function Fields, Extended Number Fields & Local Fields ([magma/fields-local.md](magma/fields-local.md), `H36`-`H43` ext, `H45`-`H50`, `H57`-`H58`, `H61`):**
  `lib/math/funfield` + `lib/math/padic` ext + `lib/math/nf` ext +
  `lib/compat/magma/fields`: Rational & algebraic function fields $F/k(x)$
  (finite/infinite maximal orders, places, divisors, Hess Riemann-Roch,
  differentials, class/unit groups, global function field CFT, Witt vectors,
  Artin-Schreier-Witt extensions, rank-1 Drinfeld/Carlitz modules), Dedekind
  modules (`ModDed`), V2.29 \'etale algebras over $\mathbb{Q}$ (`EtaleAlg`),
  Artin representations (`ArtinRep`), Fieker-Kl\"uners arbitrary-degree Galois
  groups, general ramified local fields (`LocalField`), $p$-adic slope rings
  ($S^\nu$), and local Weil-Deligne Galois representations.
- **Pillar 6 -- Algebraic Geometry, Polytopes, Incidence Geometry & Topology ([magma/geometry.md](magma/geometry.md), `H122`-`H129`, `H153`-`H156`):**
  `lib/math/scheme` + `lib/math/polytope` + `lib/math/topology` +
  `lib/compat/magma/geom`: Affine/projective/weighted/product schemes &
  morphisms, coherent sheaves & cohomology, general algebraic curves (genus,
  places, Riemann-Roch, canonical maps, Weierstrass points, parametrization),
  resolution graphs & splice diagrams, algebraic surfaces (Kodaira-Enriques,
  Del Pezzo, K3, formal desingularization), numerical Riemann surfaces
  (Neurohr period matrices, Abel-Jacobi), Hilbert series of polarised
  varieties, toric varieties & fans, exact rational convex polytopes/cones/
  polyhedra (Ehrhart, lattice points, polar duality, reflexive polytopes over
  `lib/simplex`), finite projective/affine planes, Buekenhout-Tits incidence/
  coset geometries, and simplicial complexes & homology.
- **Pillar 7 -- Extended Arithmetic Geometry, Quaternion/CSA Orders & Higher Modular Forms ([magma/arithmetic-modular.md](magma/arithmetic-modular.md), `H95`, `H130`-`H152`):**
  `lib/math/csa` ext + `lib/math/curve` ext + `lib/math/modform` ext +
  `lib/math/lfun` ext + `lib/compat/magma/arith`: Quaternion orders over
  global fields & left ideal classes, conics, elliptic curves over finite/
  number/function fields (Satoh/Kedlaya, 3/4/8-descent, Cassels-Tate,
  $S$-integral points), Fisher genus-1 models (degrees 2-5), plane quartics
  (Dixmier-Ohno), hyperelliptic curves & Jacobians (Cantor, 2-Selmer,
  Chabauty-Coleman, Richelot, Kummer, analytic Jacobians), modular & small
  modular curves, congruence subgroups of $\mathrm{PSL}_2(\mathbb{R})$,
  arithmetic Fuchsian groups & Shimura curves, Brandt & supersingular modules,
  Modular Abelian Varieties (`ModAbVar`), Hilbert modular forms, Bianchi
  modular forms, V2.29 Algebraic Modular Forms (orthogonal/unitary),
  admissible representations of $\mathrm{GL}_2(\mathbb{Q}_p)$, and extended
  motivic $L$-series & hypergeometric motives.
- **Pillar 8 -- Linear/Multilinear Algebra, Lattices/Forms, Combinatorics, Coding Theory & Optimization ([magma/lattices-comb-code.md](magma/lattices-comb-code.md), `H18`-`H22`, `H26`-`H35`, `H59`-`H60`, `H62`-`H63`, `H157`-`H173`):**
  `lib/math/linalg` ext + `lib/math/comb` + `lib/math/code` + `lib/graph`/
  `lib/simplex`/`lib/sparse/exact` bridges + `lib/compat/magma/discrete`:
  Vector spaces, free modules, chain complexes, polar/sesquilinear spaces,
  multilinear tensor spaces (centroids/nuclei/derivations/homotopisms),
  lattices over number fields & with group action (Kneser neighbours, genus,
  Bravais groups), quadratic forms over finite/local/number fields, tableaux &
  RSK, symmetric functions (Schur/Hall-Littlewood/plethysm), incidence
  structures & $t$-designs, Hadamard matrices, algebraic graph/multigraph/
  network bridges over `lib/graph` (reusing `GraphIso.canonicalNauty`), linear
  codes over $\mathbb{F}_q$ (Zimmermann minimum weight, BCH/RS/RM/Golay, BKLC),
  AG Goppa codes, LDPC, ring/$\mathbb{Z}_4$/additive codes, quantum stabilizer
  & CSS codes, pseudo-random LFSR/Berlekamp-Massey sequences, and exact/MILP
  optimization bridge over `lib/simplex`.
- **Pillar 9 -- Unified `lib/compat/magma`, `magmaconf` Multi-Oracle Harness, Bombs, Benchmarks & Examples ([magma/compat-oracle.md](magma/compat-oracle.md)):**
  Thin `MagmaVal` dynamic polymorphic dispatcher uniting all vertical-slice
  `lib/compat/magma/*` facades, `bin/rune-external magmaconf` across all local
  offline oracles (PARI/GP 2.19.1, GAP 4.12.1, Singular 4.3.2, FLINT 3/Arb/
  Calcium, Normaliz, Polymake, nauty/bliss, SymPy/SciPy/NetworkX, Z3) +
  polite sequential cache-backed `https://magma-maths.org/calc/` V2.30 golden
  recorder, 16 MiB fixed-heap bomb proofs, `-O2 --count` benchmarks,
  standalone `RuneOnly` examples, and full `runedoc`/CI integration.

Written on 2026-12-29 in the `magma_math_roadmap` worktree. All sixteen
architectural decisions (`D1`-`D16`) were reviewed and approved by the owner
during a five-round `/grill-me` design interview. All **20** verbatim Pillar 0
`*_sig.sml` headers at the end of this document were verified before writing
with `/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings,
`0` non-ASCII bytes, `0` `_prim`) and checked against every `docs/doc-comments.md`
rule (including `Area:`, `Equivalents:`, `Raises:`, and usage heads; full
`bin/runedoc --lint` executes at `P0.M1` / `make check-docs`).

What it rests on:

- **Magma V2.30 Handbook (`https://docs.magma-maths.org/`):** Direct chapter-by-chapter
  audit of all **23** Parts and **173** Chapters (`H1`-`H173`, including the
  four new V2.29/V2.30 chapters: *\'Etale Algebras* `H42`, *Reductive Groups*
  `H76`, *Group Representations* `H103`, *Algebraic Modular Forms* `H151`, and
  V2.30's fold of `H172` *Pseudo-Random Bit Sequences* into Coding Theory) plus
  verified online calculator limits at `https://magma-maths.org/calc/` (V2.30+,
  5 min wall/CPU, 640 MiB guest RAM, 50 KiB input, 20 KiB output).
- **The Rune codebase:** Direct inspection of [math.md](math.md),
  [pari.md](pari.md), all 13 `lib/math/*/library.build` files and signatures,
  `lib/compat/pari/`, `lib/graph/` (`GraphIso.canonicalNauty`), `lib/simplex/`,
  `lib/sparse/` (`SparseExact`), `lib/logic/` (`Rewrite`, `Completion`),
  `tests/runner/{docchecks,docfaults,external-main,pariconf}.sml`, and
  `docs/doc-comments.md`.
- **Workstation offline multi-oracle inventory:** Live installed **PARI/GP
  2.19.1** (`/usr/bin/gp` + local build), **GAP 4.12.1** (`/usr/bin/gap`),
  **Singular 4.3.2** (`/usr/bin/Singular`), **FLINT 3 / Arb / Calcium**
  (`/usr/include/flint`, `-lflint`), **Normaliz** (`/usr/bin/normaliz`),
  **Polymake** (`/usr/bin/polymake`), **nauty** (`/usr/bin/dreadnaut`) and
  **bliss** (`/usr/bin/bliss`), **Z3** (`/usr/bin/z3`), and **Python 3 +
  SymPy 1.12 + `mpmath` 1.2.1 + `gmpy2` + NumPy 1.26.4 + SciPy 1.11.4 +
  NetworkX 2.8.8**, supplemented by a strictly sequential, throttled,
  cache-backed golden recorder against `https://magma-maths.org/calc/`.

---

## Critical Review of Draft & Comparative System Survey

The draft (`docs/plans/math/magma.md`) explicitly asked us to read critically
and object wherever improvements are warranted. Positioning Rune's SML '97
architecture across the seven reference computational algebra systems exposes
both the unique strengths to adopt from Magma V2.30 and the exact pitfalls to
avoid:

| System | Type & Abstraction Model | Rigor, Caching & Conventions | Strengths to Adopt | Pitfalls to Avoid in Rune |
|---|---|---|---|---|
| **Magma V2.30** | Proprietary strongly typed category hierarchy (~15,000+ heavily overloaded intrinsics), multi-return values, `:` keyword params, parent-owned elements | Exact algebraic types + row vectors, right perm action, ascending SNF, Conway `GF(q)`; mutable lazy attribute caches on objects; `RandomSchreier` probabilistic defaults | Unmatched breadth across groups, Lie, rep theory, commutative algebra, schemes/surfaces, function fields, higher descents, Hilbert/Bianchi/algebraic MFs, coding theory | Never replicate 100x ad-hoc overloading into one flat SML structure; never hide mutable caches or global RNG in Layer 1; never ship closed binary DBs |
| **PARI/GP 2.19.1** | Single untyped `GEN` + unique flat global names | Column vectors, left perm action, descending SNF; global precision/GRH flags | Fast NT/NF/elliptic/modform/L-fun algorithms already ported in `lib/math/*` | Resolved via Pillar 0 global Magma/GAP convention unification + thin `lib/compat/pari` adapters |
| **GAP 4.12.1** | Dynamically typed functional/OO language with method dispatch & mutable attribute filters | Right perm action, row vectors, ascending SNF, Conway `GF(q)`, rich open group libraries (`smallgrp`/`transgrp`/`primgrp`) | Open-format group libraries for `MathData`, exact offline oracle for all group/rep/Lie algorithms | Dynamic filter dispatch hides static types; SML '97 `group_ctx` + explicit enriched immutable handles give full static safety |
| **Singular 4.3.2** | Ring-scoped DSL with active `basering` global | Local & global monomial orders, Mora/Buchberger/F4/syzygy/primary-decomp | Exact offline oracle for all commutative algebra, local rings, resolutions, invariant theory | Mutable global `basering` violates referential transparency; pass explicit ring/ideal descriptors |
| **FLINT 3 / Arb / Calcium** | Specialized C structs + runtime `gr_ctx_t` capability probes | Certified ball enclosures (`arb`/`acb`) + exact `truth_t` | `RingCtx` v2 capability probes (`ring_caps`) + certified ball enclosures + `RealBall`/`ComplexBall` | Void-pointer `gr_ptr` lacks static typing; SML '97 `'a ring_ctx` is statically typed |
| **Normaliz / Polymake** | Specialized C++/Perl polyhedral & toric engines | Exact GMP rational cones/polytopes/Ehrhart/fans | Exact offline oracle for `lib/math/polytope` and `lib/math/scheme` toric varieties | Perl/C++ dynamic wrappers; pure SML over `lib/simplex` + `IntMat` stays clean and portable |
| **SageMath / OSCAR** | Python / Julia umbrella unifying PARI+GAP+Singular+FLINT+Normaliz | Explicit `Parent`/`Element` coercion graphs | Clean cross-domain bridges across 20+ domains | Avoid Python dynamic coercion surprises and multi-backend glue duplication; refactor shared Layer 1 engines directly |

### Six Critical Objections to the Draft (and Adopted Resolutions)

1. **Objection 1 (Scale -- 10-15x PARI/GP cannot live cleanly in one monolithic 150K-line roadmap):**
   PARI/GP 2.19.1 had 1,364 functions and already required a 17,220-line
   roadmap (`pari.md`). Magma V2.30 spans **173 Handbook chapters** and
   **~15,000+ overloaded intrinsics** across 23 Parts. Inlining 150+ verbatim
   signature files upfront into one document would lock in Pillar 7/8 APIs
   before Pillar 0/1/4 prove out `RingCtx` v2 and `MathMap` in real code.
   - **Resolution (`D1`):** Structure the roadmap as one master umbrella
     document (`docs/plans/math/magma.md`) plus **nine cohesive pillar
     sub-roadmaps** (`docs/plans/math/magma/*.md`). Verify Pillar 0's **20**
     foundational `*_sig.sml` headers upfront now (`0` compiler errors), and
     enforce a mandatory `M0` compiler- & `runedoc`-verified signature gate at
     the start of each pillar before implementation begins.
2. **Objection 2 (Six PARI-vs-Magma mathematical convention inversions already exist in `lib/math/{algebra,linalg}`):**
   Codebase inspection revealed six concrete inversions between our PARI-ported
   Layer 1 and Magma/GAP: left vs right permutation multiplication, column vs
   row HNF, descending vs ascending SNF and abelian invariants, right vs left
   kernels (column vs row spaces), column-basis vs row-basis lattices, and
   sparse vs Conway finite-field defining polynomials. Leaving split-brain
   conventions across Layer 1 would guarantee subtle conjugation/transpose bugs
   as we port Magma, GAP, and Singular.
   - **Resolution (`D4`):** Unify **all** of Layer 1 (`Perm`, `AbelianGroup`,
     `IntMat`, `RatMat`, `MatCtx`, `Lattice`, `FiniteField`, `SparseExactCore`)
     globally onto Magma/GAP conventions in Pillar 0 (keeping SML-native
     0-based indexing for matrices/vectors/graphs and 1-based `{1..n}` for
     `Perm`), while adapting `lib/compat/pari` to invert back to PARI
     conventions and verifying zero regressions with `pariconf`.
3. **Objection 3 (Magma's 30-100x ad-hoc intrinsic overloading breaks a flat `Pari`-style compat structure in SML '97):**
   In PARI/GP every function has a unique global name (`ellap`, `nfinit`,
   `factorint`). In Magma, `Order`, `Dimension`, `Basis`, `Kernel`, `Ideal`,
   `Factorization`, `IsIsomorphic`, `AutomorphismGroup`, and `Points` each have
   dozens of distinct mathematical signatures, plus multiple return values and
   `:` keyword parameters.
   - **Resolution (`D9`):** Build a **hybrid `lib/compat/magma/*` facade**:
     domain-scoped typed compat structures (`MagmaGroup`, `MagmaAlg`,
     `MagmaRep`, `MagmaLie`, `MagmaCommAlg`, `MagmaFields`, `MagmaGeom`,
     `MagmaArith`, `MagmaDiscrete`) with exact Magma intrinsic names, tuple
     returns, and explicit option records for `:` parameters, unified in
     Pillar 9 by a thin `MagmaVal` dynamic polymorphic dispatcher for
     cross-domain intrinsics and oracle scripting. Tighten
     `docs-compat-isolation` to enforce per-vendor isolation
     (`compat/magma/*` may never import `compat/pari*`).
4. **Objection 4 (Hidden dependency traps in `lib/math/csa`, `lib/sparse`, `lib/logic`, and `lib/math/data`):**
   Codebase inspection revealed four concrete dependency traps:
   (a) `lib/math/csa` bundles `AssocAlg` with `CsAlg` and requires `math/nf`
   solely for 4 private helpers (`assoc_alg.sml:4628-5336`), which would block
   `lib/math/rep` and `lib/math/lie` from using `AssocAlg` without pulling in
   `math/nf`;
   (b) `lib/sparse` already implements Markowitz LU, structured GE, scalar &
   64-bit GF(2) Block Wiedemann, and Dixon lifting, but pulls in `io`,
   `pretty/repl`, and `tensor`;
   (c) `lib/logic` pulls in `bdd`, `dot`, and `pretty`, and its `Completion` is
   first-order `Term.t` rewriting rather than free-monoid KBMAG string/FSA
   rewriting;
   (d) `lib/graph` already provides McKay nauty (`GraphIso.canonicalNauty`) with
   only `collections` + `random`, and `lib/simplex` has only `collections` +
   `rational`.
   - **Resolution (`D3`, `D5`):** In Pillar 0, split `AssocAlg` into
     `lib/math/ncalg` (extracting lines 4628-5336 behind `rel_quat_hook`
     supplied by `lib/math/csa`); extract pure zero-`io`/zero-`pretty`/
     zero-`tensor` `lib/sparse/exact` over `RingCtx` from `lib/sparse`; extract
     pure zero-`bdd`/zero-`dot` `lib/logic/rewrite` from `lib/logic`; keep
     specialized KBMAG string/FSA rewriting in `lib/math/group`; reuse
     lightweight `lib/graph` and `lib/simplex` directly; and keep all external
     dataset I/O behind pure `MathTables` hooks in `lib/math/data`.
5. **Objection 5 (Online `https://magma-maths.org/calc/` cannot serve as a live CI test harness):**
   `magma-maths.org/calc/` is a shared, rate-limited public web service (5 min
   CPU, 640 MiB RAM, 50 KiB input, 20 KiB output, strictly 1 request at a time
   per user mandate) and is unreachable inside sandboxed CI.
   - **Resolution (`D11`):** Use an **offline-first multi-oracle harness**
     (`bin/rune-external magmaconf`) powered by the workstation's already-installed
     local oracles (**PARI/GP 2.19.1, GAP 4.12.1, Singular 4.3.2, FLINT 3 /
     Arb / Calcium, Normaliz, Polymake, nauty/bliss, SymPy/SciPy/NetworkX, Z3**)
     plus independent mathematical self-verifiers, paired with a strictly
     sequential, politely throttled, cache-backed `magma-maths.org/calc/` V2.30
     golden-vector recorder that commits verified Magma fixtures under
     `tests/external/magma/golden/` for 100% offline reproducible CI replay.
6. **Objection 6 (Mutable attribute caching, hidden global RNG, Monte Carlo defaults, and non-terminating procedures):**
   Magma mutably caches BSGS/Groebner/maximal-order attributes directly on
   objects, uses a global PRNG, defaults `RandomSchreier` to probabilistic
   mode, and exposes semi-decidable FP-group procedures.
   - **Resolution (`D6`, `D7`, `D8`):** Enforce strict **zero-`ref`
     immutability** in Layer 1 (explicit immutable enriched handles / witnesses
     like `Nf.t`, `Bnf.t`, `AlgClosure.closure`); thread explicit `Random.gen`
     into every randomized algorithm with `LasVegas` (verified exact, `Proven`)
     as default and opt-in `MonteCarlo {errorBound}` tagged `Probable`; and
     return explicit `('a, 'p) MathError.decision = Decided | Undetermined`
     under `MathBudget.t` + domain-specific budgets for every semi-decidable
     algorithm.

---

## Architectural Decisions (`D1`-`D16`)

```mermaid
flowchart BT
  rat["lib/rational (Tier-A 6-host)"]
  grph["lib/graph (+ exact, nauty)"]
  simp["lib/simplex (exact rational LP/MILP)"]
  lrew["lib/logic/rewrite (pure term rewriting)"]

  alg["lib/math/algebra v2 (RingCtx v2, MathMap, Perm, AbelianGroup, FiniteField, GaloisRing, AlgClosure, ValRing, NearField)"]
  dat["lib/math/data v2 (MathData, MathTables -- PURE HOOK I/O BOUNDARY)"]
  spex["lib/sparse/exact (pure CSR/Markowitz/Wiedemann/Dixon over RingCtx)"]
  ri["lib/math/realinf (RealBall, ComplexBall, BallAnalysis, LSeries)"]
  nt["lib/math/nt (Prime, FactorInt, ArithFn, ZnStar, Comb, Qfb)"]
  poly["lib/math/poly (IntPoly, RatPoly, PolyCtx, PolyFactor, MPoly, GroebnerCtx, Series, NewtonPoly)"]
  pad["lib/math/padic (Padic, LocalField, SlopeRing, LocalGalRep)"]
  la["lib/math/linalg (IntMat, RatMat, MatCtx, Lattice, QuadForm, ModRng, Polar, Multilinear)"]
  grp["lib/math/group (PermGrp, MatGrp, PcGrp, FpGrp, Braid, RwsGrp, Cohom)"]
  nca["lib/math/ncalg (AssocAlg, MatAlg, GrpAlg, BasicAlg, FpAlg, InvAlg, Clifford, NonAssoc)"]
  rep["lib/math/rep (MeatAxe, ModAlg, CharTab, Specht, ModPGalRep, GrpRep)"]
  lie["lib/math/lie (Cartan, RootSys, Coxeter, ReductiveGrp, LieAlg, KacMoody, QuantumGrp, GrpLie, LieReps)"]
  ca["lib/math/commalg (F4, FGLM, Ideal, LocalPoly, AffineAlg, PMod, Invar, DiffRing)"]
  nf["lib/math/nf (Nf, Ideal, Bnf, Rnf, Bnr, Galois, EtaleAlg, ArtinRep, GChar)"]
  ff["lib/math/funfield (RatFunField, AlgFunField, Places, RiemannRoch, FunCft, Witt, Drinfeld)"]
  top["lib/math/topology (SimplicialCpx, ChainHomology)"]
  ptop["lib/math/polytope (Polytope, Cone, Fan, Ehrhart, FinitePlane, IncidenceGeom)"]
  sch["lib/math/scheme (Scheme, Sheaf, AlgCurve, ResGraph, AlgSurface, RiemannSurf, Polarised, Toric)"]
  csa["lib/math/csa (CsAlg, QuatAlg, GlobalOrders, LeftIdealClasses)"]
  cur["lib/math/curve (Conic, Ell, EllFun, Genus1Model, PlaneQuartic, Hyperell, ModCurve, Shimura)"]
  mf["lib/math/modform (CongSubgrp, ModForm, ModSym, Brandt, ModSS, ModAbVar, HilbertMF, BianchiMF, AlgMF, AdmissibleGL2)"]
  lf["lib/math/lfun (LFun, Hgm)"]
  cmb["lib/math/comb (Tableaux, SymFn, Design, Hadamard, AlgGraph)"]
  cod["lib/math/code (LinCode, AgCode, Ldpc, RingCode, Z4Code, AddCode, QuantumCode, Lfsr)"]

  cpari["lib/compat/pari (+ plot) -- VENDOR ISOLATED"]
  cmagma["lib/compat/magma/* (+ MagmaVal) -- VENDOR ISOLATED"]

  rat --> alg
  alg --> dat
  alg --> spex
  alg --> ri
  alg --> nt
  ri --> nt
  nt --> poly
  ri --> poly
  poly --> pad
  spex --> la
  poly --> la
  ri --> la
  nt --> la
  la --> grp
  poly --> grp
  grp --> nca
  la --> nca
  poly --> nca
  nca --> rep
  grp --> rep
  pad --> rep
  grp --> lie
  nca --> lie
  rep --> lie
  poly --> ca
  la --> ca
  grp --> ca
  pad --> nf
  la --> nf
  poly --> nf
  ri --> nf
  grp --> nf
  poly --> ff
  la --> ff
  ca --> ff
  la --> top
  simp --> ptop
  la --> ptop
  grp --> ptop
  ca --> sch
  ff --> sch
  ptop --> sch
  ri --> sch
  nf --> csa
  ff --> csa
  nca --> csa
  nf --> cur
  ff --> cur
  pad --> cur
  sch --> cur
  csa --> cur
  cur --> mf
  csa --> mf
  nf --> mf
  pad --> mf
  la --> mf
  cur --> lf
  mf --> lf
  nf --> lf
  rep --> lf
  grph --> cmb
  grp --> cmb
  la --> cmb
  nt --> cmb
  la --> cod
  ff --> cod
  grp --> cod
  spex --> cod
  lf --> cpari
  csa --> cpari
  lf --> cmagma
  lie --> cmagma
  sch --> cmagma
  top --> cmagma
  cmb --> cmagma
  cod --> cmagma
```

### `D1` -- Master Umbrella Roadmap + Nine Pillar Sub-Roadmaps & Per-Pillar `M0` Signature Gates
`docs/plans/math/magma.md` is the single master architectural blueprint,
refactoring specification, complete 173-chapter V2.30 ledger, and Pillar 0
roadmap (with **20** compiler-verified verbatim `*_sig.sml` headers upfront).
Nine cohesive sub-roadmaps under `docs/plans/math/magma/*.md` hold full
domain algorithmic specifications, milestone DAGs, oracle matrices, and
`lib/compat/magma/*` mappings. Every pillar (1 through 9) opens with a
mandatory `M0` milestone that drafts and verifies all verbatim `*_sig.sml`
headers for that pillar with `rune --typecheck-only` and `runedoc --lint`
before any implementation code is written.

### `D2` -- Exact Magma V2.30 Functional Scope (173-Chapter Accounting)
Every one of the **173** chapters across **23** Parts of the live Magma V2.30
Handbook (`https://docs.magma-maths.org/`, released 2026-10-15) is accounted
for in the ledger below:
- **156 Mathematical Chapters (`InScopeMath`, `H18`-`H173`):** 100% ported into
  Rune's Layer 1 `lib/math/*` libraries (and pure bridges over `lib/graph`,
  `lib/simplex`, `lib/sparse/exact`, `lib/logic/rewrite`), including all four
  V2.29/V2.30 chapters (`H42` \'Etale Algebras, `H76` Reductive Groups,
  `H103` Group Representations, `H151` Algebraic Modular Forms) and V2.30's
  fold of `H172` Pseudo-Random Bit Sequences into Coding Theory.
- **17 Language & Aggregate Chapters (`ExcludedLang`, `H1`-`H17`, Parts I-II):**
  Magma DSL syntax, packages, I/O, environment, parallelism, semantics,
  profiler, debugger, and aggregate containers are NOT reimplemented as a
  separate language runtime -- Rune already provides SML '97, `lib/collections`,
  `rune-repl`, and future Layer 2/3 (`lib/symbolic`, `src/rsym`). The sole
  mathematical core of `H17` (*Mappings* -- `map`, `pmap`, `hom`, `Kernel`,
  `Image`, `@@`) IS ported directly as `MathMap` in `lib/math/algebra`.
- **Non-Handbook Packages Explicitly Noted:** *Siegel Modular Forms*,
  *Arithmetic Kleinian Groups*, and *Matroids* are confirmed absent from
  Magma V2.30's built-in 173-chapter Handbook (external user packages /
  SageMath / OSCAR domains) and are therefore outside this roadmap's scope.

### `D3` -- Strictly Acyclic Layer 1 `lib/math/*` Taxonomy & `AssocAlg` Decoupling
Extend the 13 existing `lib/math/*` libraries in-place (`algebra`, `data`,
`float`, `realinf`, `nt`, `poly`, `padic`, `linalg`, `nf`, `csa`, `curve`,
`modform`, `lfun`) and add **11** new acyclic Layer 1 libraries:
`ncalg`, `group`, `rep`, `lie`, `commalg`, `funfield`, `scheme`, `polytope`,
`comb`, `code`, and `topology`. In Pillar 0, split `AssocAlg` out of
`lib/math/csa` into `lib/math/ncalg`, lifting lines `4628`-`5336` of
`assoc_alg.sml` (relative quaternion algebras over number-field centers) behind
the pure hook `AssocAlg.rel_quat_hook` supplied by `lib/math/csa` -- breaking
the `AssocAlg -> Nf` edge so `rep` and `lie` depend cleanly on `ncalg` without
cycles.

### `D4` -- Global Layer 1 Unification onto Magma/GAP Mathematical Conventions
Refactor all existing Layer 1 modules in Pillar 0 (`P0.M4`) onto one uniform
global convention across `lib/math/*` (eliminating all 6 PARI-vs-Magma
inversions):
1. **`Perm`**: right-action multiplication `compose (p, q)` with
   `i^(p * q) = (i^p)^q = q(p(i))` on 1-based `{1, ..., n}` (`composeLeft`
   retained explicitly for PARI compat).
2. **`AbelianGroup`**: finitely generated $\mathbb{Z}^r \oplus \bigoplus \mathbb{Z}/d_i\mathbb{Z}$
   with `freeRank : int` and ascending torsion invariants `d_1 | ... | d_k`.
3. **`IntMat`, `RatMat`, `MatCtx`, `SparseExactCore`**: SML-native **0-based**
   indexing with **row-vector** action `v * A`: row HNF (`T * A = H`),
   ascending SNF (`d_1 | ... | d_k`), left kernel (`{v : v * A = 0}`), row
   space (`image`), left solve (`X * A = B`), with explicit dual helpers
   (`colHnf`, `rightKer`, `colSpace`, `solveRightOpt`).
4. **`Lattice`**: **row-basis** vectors (`G = B * B^T`, `T * B`, `T * G * T^T`,
   `v * G * v^T`, `U * G * U^T = G`).
5. **`FiniteField`**: **Conway polynomials** by default (built-in small table +
   `MathTables.conwayHook`, deterministic fallback outside table; `initSparse`
   retained for PARI `ffinit` parity).
All internal `lib/math/*` callers and `lib/compat/pari` are updated atomically
in `P0.M4` and proved regression-free against `pariconf` and `tests/lib/math/`.

### `D5` -- Clean Refactoring of `lib/sparse`, `lib/logic`, `lib/graph`, and `lib/simplex`
Zero duplication with existing Rune libraries and zero heavy-dependency leakage:
- **`lib/sparse` -> extract `lib/sparse/exact` (`P0.M2`):** Extract a pure
  zero-`io`, zero-`pretty`, zero-`tensor` exact sparse core (`SparseExactCore`)
  over `RingCtx` reusing the Markowitz LU, structured GE, scalar & 64-bit GF(2)
  Block Wiedemann, and Dixon lifting kernels already in `lib/sparse`, plus
  adding sparse row HNF / ascending SNF / modular solves. Refactor `lib/sparse`
  to wrap `lib/sparse/exact` cleanly without code duplication.
- **`lib/logic` -> extract `lib/logic/rewrite` (`P0.M2`):** Extract pure
  zero-`bdd`, zero-`dot`, zero-`pretty` first-order term rewriting & completion
  (`Signature`, `Term`, `TermOrder`, `Unify`, `Rewrite`, `Completion`) into
  `lib/logic/rewrite`, with `lib/logic` re-exporting it. Keep dedicated
  free-monoid/group KBMAG string rewriting (`int vector` words, ShortLex/
  WreathProd, trie/FSA word-difference automata) specialized inside
  `lib/math/group`.
- **`lib/graph` (+ `lib/graph/exact`) and `lib/simplex`:** Already lightweight
  (`collections`/`random` and `collections`/`rational`); depend on them
  directly from `lib/math/comb` (reusing `GraphIso.canonicalNauty` for
  automorphism groups bridged to `Perm` / `PermGroup`!) and `lib/math/polytope`
  (reusing `RationalSimplex` for exact LP/MILP and polyhedral feasibility).

### `D6` -- Scalable SML '97 Algebraic Core (`lib/math/algebra` v2 & `MathMap`)
Extend `lib/math/algebra` in `P0.M3` so PARI, Magma, and future SageMath-style
libraries share one uniform algebraic substrate:
- Static signatures `UFD`, `PID`, `DEDEKIND_DOMAIN`, `LOCAL_RING`, `NEAR_FIELD`
  extending `EQ_TYPE`..`VALUED_FIELD`.
- Runtime dictionaries `RingCtx` v2: `ring_caps`, `integral_domain_ctx`,
  `ufd_ctx`, `pid_ctx`, `dedekind_ctx`, `ordered_field_ctx`, `group_ctx`,
  `module_ctx`, `algebra_ctx`.
- First-class morphisms `MathMap` (`map`, `hom`, `iso` with diagrammatic right-
  action composition `composeHom`, kernel/image/preimage/section witnesses).
- New basic algebraic structures: `GaloisRing` (`H55`), constructive immutable
  `AlgClosure` (`H44`), `ValRing` (`H54`), `NearField` (`H23`).
- Conversions in Layer 1 remain **strictly explicit**; automatic coercion lives
  solely in `MagmaVal`, Layer 2 (`lib/symbolic`), and Layer 3 (`src/rsym`).

### `D7` -- Strict Zero-`ref` Immutability in Layer 1
Every Layer 1 `lib/math/*` type is 100% immutable with zero hidden `ref`
caches. Expensive derived structures (BSGS chains, reduced/F4 Groebner bases,
maximal orders, Riemann-Roch bases, character tables, D5 algebraic-closure
splittings) are represented as explicit immutable enriched handles or returned
witnesses (`with*` constructors or threaded state like `AlgClosure.closure`).
Stateful convenience caching belongs strictly to `lib/compat/magma` or Layer 3
`src/rsym`.

### `D8` -- Explicit Randomness (`Random.gen`), Las Vegas Default & Semi-Decidability
- Every randomized algebraic algorithm (Schreier-Sims, Product Replacement,
  MeatAxe, Composition Tree, Wiedemann, Cantor-Zassenhaus) takes an explicit
  `Random.gen` (zero global mutable RNG), defaults to `MathError.LasVegas`
  (verified exact -> `Proven`), and offers opt-in
  `MathError.MonteCarlo {errorBound}` tagged `Probable`.
- Every semi-decidable algorithm (Todd-Coxeter coset enumeration, Knuth-Bendix
  completion, higher descent, integral points) returns
  `('a, 'p) MathError.decision = Decided of 'a | Undetermined of {reason, partial}`
  governed by `MathBudget.t` (whose existing 7-field record stays stable!) plus
  domain-specific budget records (`GroupBudget`, `Groebner.budget`,
  `SchemeBudget`, `SparseExactCore.budget`).

### `D9` -- Hybrid `lib/compat/magma/*` Facade & Per-Vendor Isolation Guard
- Each pillar (1-8) ships a vertically sliced domain-scoped typed compat
  structure under `lib/compat/magma/<domain>` (`MagmaGroup`, `MagmaAlg`,
  `MagmaRep`, `MagmaLie`, `MagmaCommAlg`, `MagmaFields`, `MagmaGeom`,
  `MagmaArith`, `MagmaDiscrete`) matching Magma category names, exact intrinsic
  names, tuple returns for multi-return intrinsics, and explicit option records
  for `:` keyword parameters.
- Pillar 9 adds the thin `MagmaVal` dynamic polymorphic dispatcher for
  heavily overloaded cross-domain intrinsics (`Order`, `Dimension`, `Basis`,
  `Kernel`, `Factorization`, `IsIsomorphic`, `AutomorphismGroup`, `LSeries`)
  and oracle scripting.
- `P0.M1` tightens `docs-compat-isolation` (`tests/runner/docchecks.sml` +
  fault test in `docfaults.sml`) to enforce **per-vendor isolation**:
  non-compat libraries may never import `compat/*`, AND
  `lib/compat/<vendor>/*` may only import `compat/<vendor>` or
  `compat/<vendor>/*` (preventing any cross-dependency between `compat/magma`
  and `compat/pari`). Doc outputs flatten cleanly to 2 levels
  (`docs/lib/compat/magma-<domain>`, mirroring `compat/pari/plot`).

### `D10` -- 100% Pure SML '97, I/O-Free `lib/math/*` & Pure `MathData` v2 Hooks
Preserve `pari.md` `D7`-`D8` verbatim: zero `_prim`, zero C FFI, zero
non-ASCII bytes, zero top-level `open`, zero graphics in `lib/math/*`,
Rune-only. All 24 `lib/math/*` libraries outside `lib/math/data` remain 100%
free of `lib/io` and `lib/compress`. Multi-GB Magma databases are supported via
compact built-in algorithmic generators/small tables (SmallGroups $\le 64$,
TransitiveGroups $\le 12$, PrimitiveGroups $\le 20$, small Conway polynomials,
standard BKLC bounds, 2D/small 3D reflexive polytopes, Cremona $N \le 100$)
plus bounded pure-SML `MathTables` hooks in `lib/math/data` reading open public
datasets (GAP `smallgrp`/`transgrp`/`primgrp`/`perfgrp`, Conway tables, BKLC,
PALP/Kreuzer-Skarke reflexive polytopes, LMFDB JSON/TSV, PARI packages).

### `D11` -- Offline-First Multi-Oracle Verification (`magmaconf`) + Cached Magma V2.30 Recorder
Every pillar closes with its vertical slice of `bin/rune-external magmaconf`
verifying both Layer 1 `lib/math/*` and `lib/compat/magma/*` across six
independent tiers:
1. **GAP 4.12.1** (`/usr/bin/gap`) -- finite/perm/matrix/PC/FP groups,
   character tables, MeatAxe/modules, cohomology, Lie algebras, Conway polys.
2. **Singular 4.3.2** (`/usr/bin/Singular`) -- Groebner/F4/FGLM, primary
   decomposition, radicals, local rings, syzygies, resolutions, invariant
   theory, algebraic curves/surfaces.
3. **PARI/GP 2.19.1 & FLINT 3 / Arb / Calcium** -- NT, polynomials, $p$-adics,
   lattices, number fields, CSAs, elliptic/genus-2 curves, modular forms/
   symbols, $L$-functions.
4. **Normaliz, Polymake, nauty (`dreadnaut`), bliss, Z3, SymPy/SciPy/NetworkX**
   -- polytopes, cones, fans, Ehrhart, toric geometry, graph isomorphism &
   automorphism groups, exact LP/MILP, symmetric functions, tableaux.
5. **Independent Mathematical Self-Verifiers** -- Schreier-Sims orbit-stabilizer
   & presentation checks, MeatAxe invariance, Bruhat/Cartan/Jacobi identities,
   Buchberger S-poly & syzygy checks, Riemann-Roch dimension/pole bounds,
   Chabauty/descent point checks, Hecke commutativity, MacWilliams weight
   identities, stabilizer commutation.
6. **Strictly Sequential Cached `https://magma-maths.org/calc/` V2.30 Golden Recorder**
   -- standalone offline-recording tool (NEVER run in sandboxed CI; strictly
   1 request at a time, 2-5s polite delay, batching 20-50 queries per `< 50 KiB`
   script producing `< 20 KiB` JSON/TSV output within 5 min / 640 MiB cap) that
   commits verified Magma V2.30 golden fixtures under
   `tests/external/magma/golden/<pillar>.json` for 100% deterministic offline
   replay across Magma-unique domains (function fields, schemes/surfaces,
   genus-1/2/3 descent, Hilbert/Bianchi/algebraic modular forms, quantum/AG
   codes, multilinear algebra).

### `D12` -- Genuine Textbook & Research-Grade Algorithms Everywhere
Every chapter implements the genuine mathematical algorithm (zero toy stubs or
placeholder returns): BSGS + backtrack, Holt-Rees MeatAxe, Aschbacher
Composition Tree, F4 + FGLM + GTZ/SY primary decomposition, Hess Riemann-Roch,
Mumford + 2/3/4/8-descent + Chabauty-Coleman, Brandt/Hilbert/Bianchi/algebraic
modular forms, Brouwer-Zimmermann + AG/LDPC/stabilizer codes, with explicit
honest pure-SML runtime/memory test regimes verified inside Rune's VM envelope.

### `D13` -- Vertical-Slice Pillar Delivery
Each pillar (1-8) ships its Layer 1 `lib/math/*` modules, its typed
`lib/compat/magma/<domain>` compat slice, its `magmaconf` local-oracle tests +
Magma V2.30 golden fixtures, its QuickCheck property suite (`props.sml`), its
16 MiB fixed-heap bomb proofs (`math/@bomb-bound`), and its `runedoc` pages
before closing -- catching API friction and algorithmic defects immediately
rather than deferring verification to Pillar 9.

### `D14` -- Updated `Equivalents:` Cross-References & REPL Ergonomics
Every new and refactored `lib/math/*` signature includes checked `Equivalents:`
clauses naming Magma V2.30 alongside PARI/GP, GAP, Singular, FLINT, Normaliz,
and SageMath, and every new library registers clean `rune-repl --library` /
`:load math/...` support and pretty-printers.

### `D15` -- Benchmarks, 16 MiB Bomb Bounds & Standalone Examples
Pillar 9 ships deterministic `-O2 --count` benchmarks covering every pillar
(`tests/lib/math/magma_bench.sml`), full 16 MiB fixed-heap bomb proofs across
all 24 `lib/math/*` libraries, and six standalone `RuneOnly` examples under
`examples/math/` demonstrating cross-pillar workflows (Galois/group/character
analysis, invariant theory & schemes, function-field AG Goppa codes,
genus-2 Chabauty + Hilbert modular forms, toric polytopes, quantum stabilizer
codes).

### `D16` -- Clean Handoff to Layer 2 (`lib/symbolic`) and Layer 3 (`src/rsym`)
With `RingCtx` v2, `MathMap`, strict zero-`ref` immutability, explicit
randomness/budgets, and uniform Magma/GAP Layer 1 conventions, future Layer 2
(`lib/symbolic`) and Layer 3 (`src/rsym`) can layer symbolic manipulation,
automatic parent coercion, and interactive notebooks directly atop all 24
`lib/math/*` libraries without refactoring Layer 1 again.

---

## Master Pillar DAG (`P0`-`P9`) & Sub-Roadmap Index

| Pillar | Sub-Roadmap | Magma V2.30 Chapters | Target Libraries | Depends on | State |
|---|---|---|---|---|---|
| **P0** | [magma.md](magma.md) (this doc, `P0.M0`-`P0.M7`) | `H17` (core), `H23`, `H44`, `H54`, `H55` + global foundations | `math/algebra` v2, `math/data` v2, `math/linalg` refactor, `math/ncalg` split, `sparse/exact`, `logic/rewrite`, `docs-compat-isolation` | `pari.md` `M34` | **done 2026-12-29** |
| **P1** | [magma/groups.md](magma/groups.md) | `H64`-`H87` (excl. `H76`; `H77` in P0/P1) | `lib/math/group`, `lib/compat/magma/group` | `P0` | **done 2026-12-29** |
| **P2** | [magma/algebras-rep.md](magma/algebras-rep.md) | `H88`-`H103` (excl. `H95`) | `lib/math/ncalg`, `lib/math/rep`, `lib/compat/magma/{alg,rep}` | `P0`, `P1` | **done 2026-12-29** |
| **P3** | [magma/lie.md](magma/lie.md) | `H76`, `H104`-`H114` | `lib/math/lie`, `lib/compat/magma/lie` | `P1`, `P2` | **done 2026-12-29** |
| **P4** | [magma/commalg.md](magma/commalg.md) | `H24`-`H25` ext, `H51`-`H53`, `H56`, `H115`-`H121` | `lib/math/poly` ext, `lib/math/commalg`, `lib/compat/magma/commalg` | `P0`, `P1` (for `H120` finite invariants) | **done 2026-12-29** |
| **P5** | [magma/fields-local.md](magma/fields-local.md) | `H36`-`H43` ext, `H45`-`H50`, `H57`-`H58`, `H61` | `lib/math/funfield`, `lib/math/padic` ext, `lib/math/nf` ext, `lib/compat/magma/fields` | `P0`, `P1`, `P4` | **done 2026-12-30** |
| **P6** | [magma/geometry.md](magma/geometry.md) | `H122`-`H129`, `H153`-`H156` | `lib/math/scheme`, `lib/math/polytope`, `lib/math/topology`, `lib/compat/magma/geom` | `P1`, `P4`, `P5`, `lib/simplex` | **done 2026-12-30** |
| **P7** | [magma/arithmetic-modular.md](magma/arithmetic-modular.md) | `H95`, `H130`-`H152` | `lib/math/csa` ext, `lib/math/curve` ext, `lib/math/modform` ext, `lib/math/lfun` ext, `lib/compat/magma/arith` | `P2`, `P5`, `P6` | **done 2026-12-30** |
| **P8** | [magma/lattices-comb-code.md](magma/lattices-comb-code.md) | `H18`-`H22`, `H26`-`H35`, `H59`-`H60`, `H62`-`H63`, `H157`-`H173` | `lib/math/linalg` ext, `lib/math/comb`, `lib/math/code`, `lib/compat/magma/discrete` (+ `lib/graph`, `lib/simplex`, `lib/sparse/exact`) | `P0`, `P1`, `P2`, `P5` | **done 2026-12-30** |
| **P9** | [magma/compat-oracle.md](magma/compat-oracle.md) | All 156 math chapters unified (`H18`-`H173`) | `lib/compat/magma` (`MagmaVal`), `tests/runner/magmaconf.sml`, golden recorder, bombs, benches, examples, docs | `P1`-`P8` | **Done 2026-12-30 (P9.M0-P9.M6)** |

### Parallelism Across Pillars

- Immediately after **`P0`** lands, three tracks execute in parallel:
  1. **`P1` (`groups`) -> `P2` (`algebras-rep`) -> `P3` (`lie`)**
  2. **`P4` (`commalg`)** (core F4/ideals/local/modules/diff rings run in parallel with `P1`; `H120` Invariant Theory syncs on `P1` matrix/perm groups)
  3. **`P8` lower track** (`linalg` vector spaces / free modules / polar spaces / multilinear / lattices / quadratic forms, plus `comb` tableaux / symmetric functions / `lib/graph` bridges & `lib/simplex` LP bridge) runs in parallel with `P1`-`P4` (only `H166` AG codes wait on `P5` `funfield` and design/code automorphism groups sync on `P1`).
- Once **`P1` + `P4`** complete, **`P5` (`fields-local`)** unlocks **`P6` (`geometry`)** and **`P8` AG codes**.
- Once **`P2` + `P5` + `P6`** complete, **`P7` (`arithmetic-modular`)** executes in parallel with **`P3` (`lie`)** and **`P8` closing**.
- **`P9`** integrates `MagmaVal`, full `magmaconf`, cross-pillar benchmarks, examples, and full docs once `P1`-`P8` close.

---

## Complete 173-Chapter Magma V2.30 Handbook Completeness Ledger (`H1`-`H173`)

Every single chapter of the live Magma V2.30 Handbook (`https://docs.magma-maths.org/`,
23 Parts, 173 Chapters) is explicitly accounted for below: **17** language &
aggregate chapters (`ExcludedLang`) and **156** mathematical chapters
(`InScopeMath`, zero omitted).

> **Explicit Scope Note on Non-Handbook Topics:** *Siegel Modular Forms*,
> *Arithmetic Kleinian Groups*, and *Matroids* are confirmed NOT to be built-in
> Magma V2.30 Handbook chapters (they live in external user packages / SageMath /
> OSCAR) and are not fabricated here. *Witt Vectors* (`RngWitt`) and *Drinfeld
> Modules* are sub-sections of `H47` (*Class Field Theory for Global Function
> Fields*) and are explicitly implemented in Pillar 5.

### Part I: The Magma Language (`H1`-`H8`, 8 chapters -- `ExcludedLang`)

| Ch | Title | Status | Rune Equivalent / Rationale |
|---|---|---|---|
| `H1` | Statements and Expressions | `ExcludedLang` | Native SML '97 expressions, pattern matching, exceptions (`lib/basis`) |
| `H2` | Functions, Procedures and Packages | `ExcludedLang` | Native SML '97 functions, structures, signatures, functors, `library.build` |
| `H3` | Input and Output | `ExcludedLang` | `lib/basis` `TextIO`/`BinIO`, `lib/io`, `lib/pretty`, `lib/math/data` |
| `H4` | Environment and Options | `ExcludedLang` | Explicit `MathBudget.t`, `Random.gen`, `OS.Process`, `Timer` (zero mutable globals) |
| `H5` | Parallelism | `ExcludedLang` | Rune runtime / future concurrency roadmap (Layer 1 stays pure & thread-safe) |
| `H6` | Magma Semantics | `ExcludedLang` | Static SML '97 type system + `RingCtx` v2 + `MagmaVal` dynamic facade (`P9`) |
| `H7` | The Magma Profiler | `ExcludedLang` | `runevm --count` / Rune profiling tools |
| `H8` | Debugging Magma Code | `ExcludedLang` | `rune-dap` debugger & `rune-repl` |

### Part II: Sets, Sequences, and Mappings (`H9`-`H17`, 9 chapters -- `ExcludedLang`, mathematical core of `H17` ported in `P0`)

| Ch | Title | Status | Rune Equivalent / Rationale |
|---|---|---|---|
| `H9` | Introduction to Aggregates | `ExcludedLang` | SML '97 `list`, `vector`, `array`, `lib/collections` |
| `H10` | Sets | `ExcludedLang` | `lib/collections` balanced/hash sets + `Comb` subset iterators (`P8`) |
| `H11` | Sequences | `ExcludedLang` | `List`, `Vector`, `Array`, `DynArray`, `MathIter` |
| `H12` | Tuples and Cartesian Products | `ExcludedLang` | Native SML '97 tuples + `MathIter` Cartesian streams |
| `H13` | Lists | `ExcludedLang` | Native SML '97 `'a list` + `MagmaVal.MList` (`P9`) |
| `H14` | Associative Arrays | `ExcludedLang` | `lib/collections` maps / hash tables |
| `H15` | Coproducts | `ExcludedLang` | Native SML '97 algebraic `datatype` sums |
| `H16` | Records | `ExcludedLang` | Native SML '97 records |
| `H17` | Mappings | `ExcludedLang` (core `InScopeMath` in `P0`) | Language syntax excluded; mathematical `map`, `pmap`, `hom`, `iso`, `Kernel`, `Image`, `@@` ported as `MathMap` (`lib/math/algebra`, `P0`) |

### Part III: Basic Rings (`H18`-`H26`, 9 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H18` | Introduction to Rings | `P0`, `P8` | `math/algebra` (`MathAlg`, `RingCtx`, `MathMap`) | `MagmaRing` (`compat/magma/discrete`) | PARI, FLINT, Magma golden |
| `H19` | Ring of Integers | `P8` (extends PARI) | `math/nt` (`Prime`, `FactorInt`, `ArithFn`), `math/algebra` | `MagmaRing` | PARI 2.19.1, FLINT 3, `gmpy2` |
| `H20` | Integer Residue Class Rings | `P8` (extends PARI) | `math/algebra` (`Zn`), `math/nt` (`ZnStar`) | `MagmaRing` | PARI 2.19.1, FLINT 3 |
| `H21` | Rational Field | `P8` (extends PARI) | `lib/rational`, `math/algebra` (`RatField`) | `MagmaRing` | PARI 2.19.1, FLINT 3, SymPy |
| `H22` | Finite Fields | `P0`, `P8` | `math/algebra` (`FiniteField` Conway lattice, `MathTables.conwayHook`) | `MagmaRing` | GAP 4.12, FLINT 3, PARI, Magma golden |
| `H23` | Nearfields | `P0` | `math/algebra` (`NearField`: Dickson & 7 Zassenhaus) | `MagmaRing` | GAP (`SONATA`/self-check), Magma golden |
| `H24` | Univariate Polynomial Rings | `P4` (extends PARI) | `math/poly` (`IntPoly`, `RatPoly`, `PolyCtx`, `PolyFactor`) | `MagmaCommAlg` | PARI 2.19.1, FLINT 3, Singular |
| `H25` | Multivariate Polynomial Rings | `P4` (extends PARI) | `math/poly` (`MPoly`: multivariate GCD, factoring over `FieldCtx`) | `MagmaCommAlg` | Singular 4.3.2, FLINT 3, SymPy |
| `H26` | Real and Complex Fields | `P8` (extends PARI) | `math/realinf` (`RealBall`, `ComplexBall`, `SpecialBall`, `BallAnalysis`) | `MagmaRing` | FLINT/Arb, `mpmath`, PARI 2.19.1 |

### Part IV: Matrices and Linear Algebra (`H27`-`H30`, 4 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H27` | Matrices | `P0`, `P8` | `math/linalg` (`IntMat`, `RatMat`, `MatCtx`), `math/realinf` (`BallLinAlg`) | `MagmaDiscrete` | FLINT 3, PARI, GAP, SymPy |
| `H28` | Sparse Matrices | `P0`, `P8` | `lib/sparse/exact` (`SparseExactCore`), `math/linalg` (`SparseMatBridge`) | `MagmaDiscrete` | Singular, FLINT, SciPy, Magma golden |
| `H29` | Vector Spaces | `P8` | `math/linalg` (`VecSpace`: embedded/abstract, quotients, complements, Hom) | `MagmaDiscrete` | GAP 4.12, SymPy, Magma golden |
| `H30` | Polar Spaces | `P8` | `math/linalg` (`PolarSpace`: symplectic/unitary/orthogonal, Witt, isometries) | `MagmaDiscrete` | GAP (`forms`), Magma golden |

### Part V: Lattices and Quadratic Forms (`H31`-`H35`, 5 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H31` | Lattices | `P0`, `P8` | `math/linalg` (`Lattice`: row-basis LLL/BKZ/Seysen, Voronoi, Genus, Neighbours) | `MagmaDiscrete` | PARI 2.19.1, FLINT, Magma golden |
| `H32` | Lattices over Number Fields | `P8` | `math/linalg` / `math/nf` (`NfLattice`: pseudobases, genera, Kneser neighbors) | `MagmaDiscrete` | PARI, Magma golden + self-check |
| `H33` | Lattices with Group Action | `P8` | `math/linalg` + `math/group` (`GLattice`: Bravais, invariant forms, sublattices) | `MagmaDiscrete` | GAP 4.12, PARI `qfauto`, Magma golden |
| `H34` | Quadratic Forms | `P8` (extends PARI) | `math/linalg` (`QuadForm`: Witt/Hasse over `Q`/`F_q`/`Q_p`/`K`, Simon isotropic) | `MagmaDiscrete` | PARI 2.19.1, Magma golden |
| `H35` | Binary Quadratic Forms | `P8` (extends PARI) | `math/nt` (`Qfb`: Gauss composition, class group, ambiguous forms, Weber) | `MagmaDiscrete` | PARI 2.19.1, FLINT |

### Part VI: Global Fields (`H36`-`H48`, 13 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H36` | Number Fields | `P5` (extends PARI) | `math/nf` (`Nf`, `Rnf`) | `MagmaFields` | PARI 2.19.1, FLINT, Magma golden |
| `H37` | Quadratic Fields | `P5` (extends PARI) | `math/nf` (`QuadField`) | `MagmaFields` | PARI 2.19.1, Magma golden |
| `H38` | Cyclotomic Fields | `P5` (extends PARI) | `math/nf` (`CycField`: dense/sparse cyclotomics, conductor, conjugation) | `MagmaFields` | PARI 2.19.1, GAP 4.12 |
| `H39` | Number Fields and Orders | `P5` (extends PARI) | `math/nf` (`Nf`, `Ideal`, `Bnf`, `Thue`: Montes maximal orders, non-maximal orders) | `MagmaFields` | PARI 2.19.1, Magma golden |
| `H40` | Galois Groups and Automorphisms | `P5` (extends PARI) | `math/nf` (`Galois`: Fieker-Kl\"uners arbitrary degree over `Q`, `K`, `K(t)`) | `MagmaFields` | PARI 2.19.1, GAP 4.12, Magma golden |
| `H41` | Class Field Theory | `P5` (extends PARI) | `math/nf` (`Bnr`: ray class fields, Artin map, abelian extensions) | `MagmaFields` | PARI 2.19.1, Magma golden |
| `H42` | \'Etale Algebras *(V2.29)* | `P5` | `math/nf` (`EtaleAlg`: $\prod K_i$, orders, ideal class monoid, Picard, weak equiv) | `MagmaFields` | Magma V2.30 golden + self-check |
| `H43` | Dirichlet and Hecke Characters | `P5` (extends PARI) | `math/nt` (`ZnStar`), `math/nf` (`GChar`) | `MagmaFields` | PARI 2.19.1, FLINT/Arb |
| `H44` | Algebraically Closed Fields | `P0` | `math/algebra` (`AlgClosure`: immutable D5/Steel splitting closure) | `MagmaFields` | SymPy, FLINT/Calcium, Magma golden |
| `H45` | Rational Function Fields | `P5` | `math/funfield` (`RatFunField`: $K(t_1,\dots,t_n)$, partial fractions, autos) | `MagmaFields` | Singular 4.3.2, SymPy, Magma golden |
| `H46` | Algebraic Function Fields | `P5` | `math/funfield` (`AlgFunField`, `FunOrder`, `Places`, `Divisor`, `RiemannRoch`) | `MagmaFields` | Magma V2.30 golden + self-check |
| `H47` | Class Field Theory for Global Function Fields (+ Witt Vectors & Drinfeld Modules) | `P5` | `math/funfield` (`FunCft`, `WittRing`, `DrinfeldMod`: ray class, ASW, Carlitz/Drinfeld) | `MagmaFields` | Magma V2.30 golden + self-check |
| `H48` | Artin Representations | `P5` | `math/nf` (`ArtinRep`: conductors, Frobenius, Euler factors, twists, L-series) | `MagmaFields` | PARI 2.19.1 (`lfunartin`), Magma golden |

### Part VII: Local Fields (`H49`-`H58`, 10 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H49` | $p$-Adic Rings and Their Extensions | `P5` (extends PARI) | `math/padic` (`Padic`, `PadicExt`: unramified/totally ramified, local CFT) | `MagmaFields` | PARI 2.19.1, FLINT 3, Magma golden |
| `H50` | General $p$-Adic Extensions | `P5` | `math/padic` (`LocalField`: arbitrary extensions, ramification filtration, autos) | `MagmaFields` | PARI 2.19.1 (`padicfields`), Magma golden |
| `H51` | Power, Laurent and Puiseux Series | `P4` (extends PARI) | `math/poly` (`PowerSeries`, `PuiseuxSeries`: fractional exponents, roots, factoring) | `MagmaCommAlg` | PARI 2.19.1, FLINT, Magma golden |
| `H52` | Lazy Power Series Rings | `P4` | `math/poly` (`LazySeries`: univariate & multivariate recursive on-demand streams) | `MagmaCommAlg` | SymPy, Magma golden |
| `H53` | Algebraic Power Series Rings | `P4` | `math/poly` (`AlgSeries`: implicit polynomial + Hensel-lifted multivariate series) | `MagmaCommAlg` | Singular, Magma golden |
| `H54` | Valuation Rings | `P0` | `math/algebra` (`ValRing`: $\mathbb{Z}_{(p)}$ and $K[t]_{(f)}$ / $K[t]_{(\infty)}$) | `MagmaFields` | Magma golden + self-check |
| `H55` | Galois Rings | `P0` | `math/algebra` (`GaloisRing`: $\operatorname{GR}(p^k, r)$, Teichm\"uller, Frobenius) | `MagmaFields` | Magma golden + self-check |
| `H56` | Newton Polygons | `P4` | `math/poly` (`NewtonPoly`: univariate/bivariate faces, slopes, Puiseux expansions) | `MagmaCommAlg` | PARI, Singular, Magma golden |
| `H57` | Series Rings over $p$-Adic Rings | `P5` | `math/padic` (`SlopeRing`: $S^\nu$ Banach/Robba series, Weierstrass prep, factoring) | `MagmaFields` | Magma V2.30 golden + self-check |
| `H58` | Local Galois Representations | `P5` | `math/padic` (`LocalGalRep`: Weil-Deligne, Swan/Artin conductors, local $L$/$\varepsilon$) | `MagmaFields` | Magma V2.30 golden + LMFDB |

### Part VIII: Modules (`H59`-`H63`, 5 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H59` | Introduction to Modules | `P0`, `P8` | `math/algebra` (`RingCtx.module_ctx`, `MathMap`), `math/linalg` (`ModRng`) | `MagmaDiscrete` | GAP 4.12, Singular, Magma golden |
| `H60` | Free Modules | `P8` | `math/linalg` (`ModRng`: finitely generated PID/Euclidean/general $R$-modules, Hom) | `MagmaDiscrete` | PARI, Singular, Magma golden |
| `H61` | Modules over Dedekind Domains | `P5` (extends `Rnf`) | `math/nf` (`ModDed`: pseudomatrices, Steinitz classes, HNF/SNF over $\mathcal{O}_K$ & $\mathcal{O}_F$) | `MagmaFields` | PARI `nfhnf`/`nfsnf`, Magma golden |
| `H62` | Chain Complexes | `P8` | `math/linalg` (`ChainComplex`: boundary maps, homology, chain maps, cones) | `MagmaDiscrete` | Singular, Magma golden + self-check |
| `H63` | Multilinear Algebra | `P8` | `math/linalg` (`Multilinear`: tensor spaces, derivations, centroids, nuclei, adjoints, homotopisms) | `MagmaDiscrete` | Magma V2.30 golden + self-check |

### Part IX: Finite Groups (`H64`-`H76`, 13 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H64` | Groups | `P1` | `math/group` (`GroupOps`: generic subgroup lattice, Sylow/Hall, chief/comp series, actions) | `MagmaGroup` | GAP 4.12.1 |
| `H65` | Permutation Groups | `P1` | `math/group` (`PermGroup`: BSGS / Schreier-Sims, backtrack, blocks, normalizer, conjugacy) | `MagmaGroup` | GAP 4.12.1, Magma golden |
| `H66` | Matrix Groups over General Rings | `P1` | `math/group` (`MatGroup`: `GL`/`SL`/`Sp`/`GO`/`GU`, generic matrix actions) | `MagmaGroup` | GAP 4.12.1 |
| `H67` | Matrix Groups over Finite Fields | `P1` | `math/group` (`MatGroupFF`: Aschbacher, CompositionTree, constructive recognition, `LMG*`) | `MagmaGroup` | GAP 4.12.1 (`recog`), Magma golden |
| `H68` | Matrix Groups over Infinite Fields | `P1` | `math/group` (`MatGroupInf`: `IsFinite`, congruence homs, Polenta solubility/nilpotency) | `MagmaGroup` | GAP 4.12.1 (`Polenta`), Magma golden |
| `H69` | Matrix Groups over $\mathbb{Q}$ and $\mathbb{Z}$ | `P1` | `math/group` (`MatGroupQZ`: invariant PD forms, $\operatorname{GL}(n,\mathbb{Z})$ normalizer/conjugacy) | `MagmaGroup` | GAP, PARI `qfauto`, Magma golden |
| `H70` | Finite Soluble Groups | `P1` | `math/group` (`PcGroup`: PC presentations, collector, Hall/Sylow/Carter, $p$-quotient, iso) | `MagmaGroup` | GAP 4.12.1 |
| `H71` | Black-Box Groups | `P1` | `math/group` (`BlackBoxGroup`: Product Replacement, standard generators) | `MagmaGroup` | GAP 4.12.1 |
| `H72` | Almost Simple Groups | `P1` | `math/group` (`AlmostSimple`: classical maximals, simple group naming, comp factors) | `MagmaGroup` | GAP 4.12.1, Magma golden |
| `H73` | Databases of Groups | `P1` | `math/group` (`GroupDb`: built-in small tables + `MathTables` GAP hooks) | `MagmaGroup` | GAP 4.12.1 (`smallgrp`/`transgrp`/`primgrp`) |
| `H74` | Automorphism Groups | `P1` | `math/group` (`AutoGroup`: `AutomorphismGroup`, inner/outer, holomorph, perm rep) | `MagmaGroup` | GAP 4.12.1 (`AutPGrp`), Magma golden |
| `H75` | Cohomology and Extensions | `P1` | `math/group` (`GroupCohom`: $H^0, H^1, H^2$, extensions, cocycles, inflation/restriction) | `MagmaGroup` | GAP 4.12.1 (`hap`/`cohomolo`), Magma golden |
| `H76` | Reductive Groups *(V2.29)* | `P3` | `math/lie` (`ReductiveGroup`: $\mathrm{Sp}/\mathrm{SO}/\mathrm{SU}$, splitting fields, Cartan, inner forms) | `MagmaLie` | Magma V2.30 golden + self-check |

### Part X: Finitely-Presented Groups (`H77`-`H87`, 11 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H77` | Abelian Groups | `P0`, `P1` | `math/algebra` (`AbelianGroup`: FG abelian, SNF, dual, Hom, subgroups) | `MagmaGroup` | GAP 4.12.1, PARI |
| `H78` | Free Groups | `P1` | `math/group` (`FreeGroup`: reduced words, Nielsen reduction, Stallings foldings) | `MagmaGroup` | GAP 4.12.1 |
| `H79` | Introduction to FP-Groups | `P1` | `math/group` (`FpGroup`: presentations, word arithmetic, homomorphisms) | `MagmaGroup` | GAP 4.12.1 |
| `H80` | Finitely Presented Groups | `P1` | `math/group` (`FpGroup`: Todd-Coxeter, Reidemeister-Schreier, LowIndex, Tietze, quotients) | `MagmaGroup` | GAP 4.12.1 (`ACE`/`nq`/`pq`), Magma golden |
| `H81` | Polycyclic Groups | `P1` | `math/group` (`GpcGroup`: infinite polycyclic Deep Thought collector, normalizers, centralizers) | `MagmaGroup` | GAP 4.12.1 (`polycyclic`), Magma golden |
| `H82` | Braid Groups | `P1` | `math/group` (`BraidGroup`: Garside/BKL normal forms, conjugacy summit sets, Burau/LK reps) | `MagmaGroup` | GAP (`CHEVIE`), Magma golden + self-check |
| `H83` | Groups Defined by Rewrite Systems | `P1` | `math/group` (`RwsGroup`: dedicated free-monoid/group KBMAG Knuth-Bendix, word reduction) | `MagmaGroup` | GAP (`kbmag`), Magma golden |
| `H84` | Automatic and Hyperbolic Groups | `P1` | `math/group` (`AutoHypGroup`: word-difference FSA, automatic structures, growth, hyperbolicity) | `MagmaGroup` | GAP (`kbmag`), Magma golden |
| `H85` | Groups of Straight-Line Programs | `P1` | `math/group` (`SlpGroup`: straight-line program words, compact evaluation, witnesses) | `MagmaGroup` | GAP 4.12.1 (`StraightLineProgram`) |
| `H86` | Finitely Presented Semigroups | `P1` | `math/group` (`FpSemigroup`: free/FP semigroups & monoids, semigroup Todd-Coxeter, Green's relations) | `MagmaGroup` | GAP 4.12.1 (`semigroups`) |
| `H87` | Monoids Given by Rewrite Systems | `P1` | `math/group` (`RwsMonoid`: monoid Knuth-Bendix, confluent reduction, growth/enumeration) | `MagmaGroup` | GAP (`kbmag`), Magma golden |

### Part XI: Algebras (`H88`-`H98`, 11 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H88` | General Algebras | `P2` | `math/ncalg` (`GenAlg`: abstract finite-dim algebras, ideals, quotients, homs) | `MagmaAlg` | GAP 4.12.1, Magma golden |
| `H89` | Structure Constant Algebras | `P2` | `math/ncalg` (`StructConstAlg`: multiplication tables over `RingCtx`, identity checks) | `MagmaAlg` | GAP 4.12.1, Magma golden |
| `H90` | Associative Algebras | `P0`, `P2` | `math/ncalg` (`AssocAlg`: Wedderburn-Malcev, radical, orders over $\mathbb{Z}$/Dedekind) | `MagmaAlg` | PARI 2.19.1, GAP, Magma golden |
| `H91` | Finitely Presented Algebras | `P2` | `math/ncalg` (`FpAlg`: free algebras, non-commutative Groebner bases, PBW, exterior) | `MagmaAlg` | Singular (`Plural`/`Letterplace`), Magma golden |
| `H92` | Matrix Algebras | `P2` | `math/ncalg` (`MatAlg`: full/sub-matrix algebras, center, centralizer, radical, Wedderburn) | `MagmaAlg` | GAP 4.12.1, Magma golden |
| `H93` | Group Algebras | `P2` | `math/ncalg` (`GroupAlg`: $R[G]$ over arbitrary `group_ctx`, augmentation, class sums, idempotents) | `MagmaAlg` | GAP 4.12.1, PARI |
| `H94` | Basic Algebras | `P2` | `math/ncalg` (`BasicAlg`: quiver/relations, projective resolutions, cohomology rings, $A_\infty$) | `MagmaAlg` | GAP (`QPA`), Magma golden |
| `H95` | Quaternion Algebras | `P7` (extends PARI) | `math/csa` (`CsAlg`, `QuatAlg`: over $\mathbb{Q}, K, F(t)$, maximal/Eichler orders, ideal classes, units) | `MagmaArith` | PARI 2.19.1, Magma golden |
| `H96` | Algebras with Involution | `P2` | `math/ncalg` (`InvAlg`: $*$-algebras, adjoint algebras, Taft decomposition, isometry groups) | `MagmaAlg` | Magma V2.30 golden + self-check |
| `H97` | Clifford Algebras | `P2` | `math/ncalg` (`CliffordAlg`: quadratic-space Clifford, involutions, even subalg, spin reps) | `MagmaAlg` | SymPy, Magma golden + self-check |
| `H98` | Non-Associative Algebras | `P2` | `math/ncalg` (`NonAssocAlg`: composition/octonion algebras, Jordan/Albert algebras, triality) | `MagmaAlg` | Magma V2.30 golden + self-check |

### Part XII: Representation Theory (`H99`-`H103`, 5 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H99` | Modules over an Algebra and Group Representations | `P2` | `math/rep` (`ModAlg`, `MeatAxe`: Holt-Rees, constituents, submodule lattice, Hom, tensor, ind/res) | `MagmaRep` | GAP 4.12.1 (`MeatAxe`), Magma golden |
| `H100` | Characters of Finite Groups | `P2` | `math/rep` (`CharTable`: Dixon-Schneider ordinary & Brauer tables, Schur index, symmetrization) | `MagmaRep` | GAP 4.12.1 (`ctbllib`), Magma golden |
| `H101` | Representations of Symmetric Groups | `P2` | `math/rep` (`SymRep`: Specht modules, Young seminormal/orthogonal, Murnaghan-Nakayama) | `MagmaRep` | GAP 4.12.1, SymPy, Magma golden |
| `H102` | Mod $p$ Galois Representations | `P2` | `math/rep` (`ModPGalRep`: $(\varphi,\Gamma)$/Breuil-Kisin/Wach modules, crystalline/semistable) | `MagmaRep` | Magma V2.30 golden + self-check |
| `H103` | Group Representations *(V2.29)* | `P2` | `math/rep` (`GrpRep`: abstract group representation category, homs, decomposition) | `MagmaRep` | GAP 4.12.1, Magma V2.30 golden |

### Part XIII: Lie Theory (`H104`-`H114`, 11 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H104` | Introduction to Lie Theory | `P3` | `math/lie` (unified architecture over `Cartan`, `RootSys`, `LieAlg`, `GrpLie`) | `MagmaLie` | GAP 4.12.1 |
| `H105` | Coxeter Systems | `P3` | `math/lie` (`Cartan`: Cartan/Coxeter matrices, Coxeter graphs, Dynkin diagrams, Cartan names) | `MagmaLie` | GAP 4.12.1, SymPy |
| `H106` | Root Systems | `P3` | `math/lie` (`RootSys`: crystallographic & non-crystallographic roots/coroots, weights, Weyl orbits) | `MagmaLie` | GAP 4.12.1, Magma golden |
| `H107` | Root Data | `P3` | `math/lie` (`RootDatum`: split/twisted/extended/non-reduced root data, isogenies, duals) | `MagmaLie` | GAP, Magma golden |
| `H108` | Coxeter Groups | `P3` | `math/lie` (`CoxeterGroup`: FP/perm/matrix Coxeter groups, Bruhat order, Kazhdan-Lusztig polys) | `MagmaLie` | GAP (`CHEVIE`), Magma golden |
| `H109` | Reflection Groups | `P3` | `math/lie` (`ReflectionGroup`: real & Shephard-Todd complex reflection groups, degrees/invariants) | `MagmaLie` | GAP (`CHEVIE`), Magma golden |
| `H110` | Lie Algebras | `P3` | `math/lie` (`LieAlg`: struct-const, matrix, simple/reductive, Killing, Cartan, Levi, nilpotent orbits, UEA) | `MagmaLie` | GAP 4.12.1 (`SLA`), Magma golden |
| `H111` | Kac-Moody Lie Algebras | `P3` | `math/lie` (`KacMoody`: generalized Cartan, affine Lie algebras, root multiplicities) | `MagmaLie` | Magma golden + Peterson/Berman-Moody self-check |
| `H112` | Quantum Groups | `P3` | `math/lie` (`QuantumGrp`: $U_q(\mathfrak{g})$, Lusztig canonical bases, braid actions, $R$-matrices) | `MagmaLie` | GAP (`QuaGroup`), Magma golden |
| `H113` | Groups of Lie Type | `P3` | `math/lie` (`GroupOfLieType`: Chevalley & twisted Steinberg/Ree/Suzuki, Bruhat normal form, reps) | `MagmaLie` | GAP, Magma golden |
| `H114` | Representations of Lie Groups and Algebras | `P3` | `math/lie` (`LieReps`: highest-weight, Freudenthal/Weyl, tensor, branching, plethysm, crystals) | `MagmaLie` | GAP, SymPy, Magma golden |

### Part XIV: Commutative Algebra (`H115`-`H121`, 7 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H115` | Gr\"obner Bases | `P4` | `math/poly` (`GroebnerCtx`), `math/commalg` (`F4`, `Fglm`, `GbWalk`, `HilbertGb`) | `MagmaCommAlg` | Singular 4.3.2, SymPy, Magma golden |
| `H116` | Polynomial Ring Ideal Operations | `P4` | `math/commalg` (`PolyIdeal`: GTZ/SY primary decomp, radical, saturation, colon, Hilbert, norm, triangular) | `MagmaCommAlg` | Singular 4.3.2, Magma golden |
| `H117` | Local Polynomial Rings | `P4` | `math/commalg` (`LocalPoly`: local orders, Mora standard bases, Milnor/Tjurina numbers) | `MagmaCommAlg` | Singular 4.3.2, Magma golden |
| `H118` | Affine Algebras | `P4` | `math/commalg` (`AffineAlg`: $K[x]/I$, Noether normalization, finite-dim rep matrices) | `MagmaCommAlg` | Singular 4.3.2, Magma golden |
| `H119` | Modules over Multivariate Rings | `P4` | `math/commalg` (`PModule`: graded/free modules, syzygies, minimal free resolutions, Betti, Ext/Tor, depth) | `MagmaCommAlg` | Singular 4.3.2, Magma golden |
| `H120` | Invariant Theory | `P4` | `math/commalg` (`InvarRing`: Molien, primary/secondary/fundamental invariants, Reynolds, Derksen, modular) | `MagmaCommAlg` | Singular 4.3.2 (`finvar`), Magma golden |
| `H121` | Differential Rings | `P4` | `math/commalg` (`DiffRing`: differential fields/operators, van Hoeij/Beke factoring, symmetric powers, formal sols) | `MagmaCommAlg` | SymPy, Magma V2.30 golden |

### Part XV: Algebraic Geometry (`H122`-`H129`, 8 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H122` | Schemes | `P6` | `math/scheme` (`Scheme`, `SchemeMap`: affine/proj/weighted/product, components, blowup, linear systems, divisors) | `MagmaGeom` | Singular 4.3.2, Magma golden |
| `H123` | Coherent Sheaves | `P6` | `math/scheme` (`Sheaf`: twists, sheaf cohomology $h^i(\mathcal{F}(n))$, global sections, saturation, Hom) | `MagmaGeom` | Singular 4.3.2, Magma golden |
| `H124` | Algebraic Curves | `P6` | `math/scheme` (`AlgCurve`: genus, singularities, places, Riemann-Roch, canonical map, Weierstrass, autos, param) | `MagmaGeom` | Singular 4.3.2, Magma V2.30 golden |
| `H125` | Resolution Graphs and Splice Diagrams | `P6` | `math/scheme` (`ResGraph`: embedded plane-curve resolution, Puiseux pairs, splice diagrams, intersection mats) | `MagmaGeom` | Singular (`resolve`), Magma golden |
| `H126` | Algebraic Surfaces | `P6` | `math/scheme` (`AlgSurface`: Kodaira-Enriques, minimal model, Del Pezzo deg 1-9, K3, formal desingularization) | `MagmaGeom` | Singular, Magma golden |
| `H127` | Riemann Surfaces | `P6` | `math/scheme` (`RiemannSurf`: Neurohr certified ball homology/Abel-Jacobi/period matrices/Rosati) | `MagmaGeom` | FLINT/Arb, PARI (`hyperell`), Magma golden |
| `H128` | Hilbert Series of Polarised Varieties | `P6` | `math/scheme` (`PolarisedVar`: baskets of singularities, K3/Fano/CY Hilbert numerators & graded ring DB) | `MagmaGeom` | Magma V2.30 golden + Hilbert self-check |
| `H129` | Toric Varieties | `P6` | `math/scheme` (`ToricVar`: fans, Cox rings, Weil/Cartier divisors, Riemann-Roch, Mori cone, resolution) | `MagmaGeom` | Polymake, Normaliz, Magma golden |

### Part XVI: Arithmetic Geometry (`H130`-`H139`, 10 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H130` | Rational Curves and Conics | `P7` | `math/curve` (`Conic`: Legendre/Simon/NF rational point, parametrization, bad primes, quaternion bridge) | `MagmaArith` | PARI 2.19.1 (`qfsolve`), Magma golden |
| `H131` | Elliptic Curves | `P7` (extends PARI) | `math/curve` (`Ell`: general `FieldCtx`, pairings, V\'elu, isogenies, automorphisms) | `MagmaArith` | PARI 2.19.1, Magma golden |
| `H132` | Elliptic Curves over Finite Fields | `P7` (extends PARI) | `math/curve` (`Ell`: SEA, Satoh/Kedlaya/AGM small char, abelian group, dlog, isogeny graphs) | `MagmaArith` | PARI 2.19.1, Magma golden |
| `H133` | Elliptic Curves over $\mathbb{Q}$ and Number Fields | `P7` (extends PARI) | `math/curve` (`Ell`, `EllDescent`, `EllDb`: 2/3/4/8-descent, Cassels-Tate, $S$-integral points, Heegner) | `MagmaArith` | PARI 2.19.1, LMFDB/Cremona, Magma golden |
| `H134` | Elliptic Curves over Function Fields | `P7` | `math/curve` (`EllFun`: Tate over $K(t)/F$, conductor, torsion, 2-descent, height pairing, L-function) | `MagmaArith` | Magma V2.30 golden + self-check |
| `H135` | Models of Genus One Curves | `P7` | `math/curve` (`Genus1Model`: Fisher degrees 2, 3, 4, 5, invariants, Hessian, minimise/reduce, $n$-coverings) | `MagmaArith` | Magma V2.30 golden + invariant self-check |
| `H136` | Plane Quartics (Genus 3 Curves) | `P7` | `math/curve` (`PlaneQuartic`: Dixmier-Ohno invariants, reconstruction, bitangents, autos, twists) | `MagmaArith` | Magma V2.30 golden + LMFDB |
| `H137` | Hyperelliptic Curves | `P7` (extends PARI) | `math/curve` (`Hyperell`, `JacHyp`: Igusa/Shioda, Cantor Jacobian, 2-Selmer, Chabauty-Coleman, Richelot, Kummer) | `MagmaArith` | PARI 2.19.1, LMFDB, Magma golden |
| `H138` | Hypergeometric Motives | `P7` (extends PARI) | `math/lfun` (`Hgm`: Euler factors, wild primes, Artin/elliptic identifications) | `MagmaArith` | PARI 2.19.1, LMFDB, Magma golden |
| `H139` | L-Functions | `P7` (extends PARI) | `math/lfun` (`LFun`: Dokchitser, twists, tensor products, symmetric powers, zeros, functional eq) | `MagmaArith` | PARI 2.19.1, FLINT/Arb, Magma golden |

### Part XVII: Modular Arithmetic Geometry (`H140`-`H152`, 13 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H140` | Modular Curves | `P7` | `math/curve` (`ModCurve`: classical/Atkin/canonical modular polys, $X_0(N)$, Atkin-Lehner, moduli points) | `MagmaArith` | PARI (`polmodular`), Magma golden |
| `H141` | Small Modular Curves | `P7` | `math/curve` (`SmallModCurve`: built-in small levels + `MathTables` hook, $j$-maps, isogeny points) | `MagmaArith` | LMFDB, Magma V2.30 golden |
| `H142` | Congruence Subgroups of $\operatorname{PSL}_2(\mathbb{R})$ | `P7` | `math/modform` (`CongSubgrp`: $\Gamma_0/\Gamma_1/\Gamma(N)$, Farey symbols, fundamental domains, cusps) | `MagmaArith` | PARI (`msfarey`), Magma golden |
| `H143` | Arithmetic Fuchsian Groups and Shimura Curves | `P7` | `math/curve` (`ShimuraCurve`: indefinite quaternion orders, Voight fundamental domains, presentations) | `MagmaArith` | Magma V2.30 golden + hyperbolic area check |
| `H144` | Modular Forms | `P7` (extends PARI) | `math/modform` (`ModForm`: integer & half-integral weight, Hecke, Atkin-Lehner, newforms) | `MagmaArith` | PARI 2.19.1, LMFDB, Magma golden |
| `H145` | Modular Symbols | `P7` (extends PARI) | `math/modform` (`ModSym`: Manin symbols, periods, modular degree, winding elements, Pollack-Stevens) | `MagmaArith` | PARI 2.19.1, Magma golden |
| `H146` | Brandt Modules | `P7` | `math/modform` (`BrandtMod`: definite quaternion orders, Brandt matrices, Hecke, theta series) | `MagmaArith` | PARI, LMFDB, Magma golden |
| `H147` | Supersingular Divisors on Modular Curves | `P7` | `math/modform` (`ModSS`: supersingular $j$-invariants, Mestre-Oesterl\'e modules, monodromy pairing) | `MagmaArith` | Magma V2.30 golden + Eichler-Selberg check |
| `H148` | Modular Abelian Varieties | `P7` | `math/modform` (`ModAbVar`: $J_0(N), J_1(N), A_f$, endomorphisms, component groups, Tamagawa, torsion) | `MagmaArith` | LMFDB, Magma V2.30 golden |
| `H149` | Hilbert Modular Forms | `P7` | `math/modform` (`HilbertMF`: definite & indefinite quaternion algorithms over totally real fields, Hecke) | `MagmaArith` | LMFDB, Magma V2.30 golden |
| `H150` | Modular Forms over Imaginary Quadratic Fields | `P7` | `math/modform` (`BianchiMF`: Bianchi cusp forms via Vorono\"i/polyhedral tessellations, Hecke) | `MagmaArith` | LMFDB, Magma V2.30 golden |
| `H151` | Algebraic Modular Forms *(V2.29)* | `P7` | `math/modform` (`AlgMF`: definite orthogonal/unitary groups, Kneser neighbors, Hecke eigenforms) | `MagmaArith` | Magma V2.30 golden + Hecke commutativity |
| `H152` | Admissible Representations of $\operatorname{GL}_2(\mathbb{Q}_p)$ | `P7` | `math/modform` (`AdmissibleGL2`: local components of classical/Hilbert newforms, Weil-Deligne, conductor) | `MagmaArith` | LMFDB, Magma V2.30 golden |

### Part XVIII: Topology (`H153`, 1 chapter -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H153` | Simplicial Complexes | `P6` | `math/topology` (`SimplicialCpx`: facets/faces, cone/suspension/join, barycentric subdiv, integral/field homology) | `MagmaGeom` | Polymake, Magma golden + Euler-Poincar\'e check |

### Part XIX: Geometry (`H154`-`H156`, 3 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H154` | Finite Planes | `P6` | `math/polytope` (`FinitePlane`: projective/affine, Desarguesian/Hughes/Hall/translation, collineation groups, ovals) | `MagmaGeom` | GAP, Magma golden + incidence checks |
| `H155` | Incidence Geometry | `P6` | `math/polytope` (`IncidenceGeom`: Buekenhout-Tits & coset geometries, diagrams, residues, flag-transitivity, autos) | `MagmaGeom` | GAP, Magma golden |
| `H156` | Convex Polytopes and Polyhedra | `P6` | `math/polytope` (`Polytope`, `Cone`, `Polyhedron`: double description, Ehrhart, lattice points, dual, reflexive) | `MagmaGeom` | Normaliz, Polymake, Magma golden |

### Part XX: Combinatorics (`H157`-`H164`, 8 chapters -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H157` | Enumerative Combinatorics | `P8` (extends PARI) | `math/nt` (`Comb`: factorial, binomial, Stirling, Bell, Fibonacci/Lucas, Catalan, Eulerian, partitions) | `MagmaDiscrete` | PARI 2.19.1, SymPy, FLINT |
| `H158` | Partitions, Words and Young Tableaux | `P8` | `math/comb` (`Tableau`: partitions, skew/standard/semistandard tableaux, RSK, Jeu de Taquin, plactic) | `MagmaDiscrete` | SymPy, Magma golden + RSK bijection check |
| `H159` | Symmetric Functions | `P8` | `math/comb` (`SymFn`: Schur/$e$/$h$/$p$/$m$ bases, transitions, plethysm, inner product, Kostka, LR) | `MagmaDiscrete` | SymPy, Magma golden + transition identities |
| `H160` | Incidence Structures and Designs | `P8` | `math/comb` (`Design`: $t$-designs, BIBDs, Steiner, difference sets, block graphs, resolutions, autos via nauty) | `MagmaDiscrete` | GAP (`design`), nauty/bliss, Magma golden |
| `H161` | Hadamard Matrices | `P8` | `math/comb` (`Hadamard`: Paley/Sylvester/Williamson, normalization, canonical form, 4-profiles, equivalence/autos) | `MagmaDiscrete` | nauty/bliss, Magma golden + $H H^T = n I$ |
| `H162` | Graphs | `P8` | `math/comb` (`AlgGraph` over `lib/graph` + `lib/graph/exact` + `GraphIso.canonicalNauty` + `math/group`) | `MagmaDiscrete` | NetworkX, nauty/bliss, GAP, Magma golden |
| `H163` | Multigraphs | `P8` | `math/comb` (`AlgGraph` multigraph/multidigraph bridge over `lib/graph` parallel edges, loops, planar/triconn) | `MagmaDiscrete` | NetworkX, Magma golden |
| `H164` | Networks | `P8` | `math/comb` (`AlgNetwork` exact integer capacity flow/cut/disjoint-paths over `lib/graph` + exact Dinic) | `MagmaDiscrete` | NetworkX, `lib/simplex`, Magma golden |

### Part XXI: Coding Theory (`H165`-`H171`, plus `H172` folded here in V2.30 -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H165` | Linear Codes over Finite Fields | `P8` | `math/code` (`LinCode`: BCH/RS/RM/Golay/cyclic/QR, Zimmermann min weight, weight dist, MacWilliams, decode, autos, BKLC) | `MagmaDiscrete` | GAP (`GUAVA`), nauty/bliss, Magma golden |
| `H166` | Algebraic-Geometric Codes | `P8` | `math/code` (`AgCode`: Goppa evaluation & differential codes over `math/funfield`, designed distance, decode) | `MagmaDiscrete` | Magma V2.30 golden + Singleton/Riemann-Roch |
| `H167` | Low Density Parity Check Codes | `P8` | `math/code` (`LdpcCode`: sparse parity-check over `lib/sparse/exact`, Gallager/Margulis, girth, BP decode) | `MagmaDiscrete` | Magma golden + syndrome self-check |
| `H168` | Linear Codes over Finite Rings | `P8` | `math/code` (`RingCode`: codes over `Zn` & `GaloisRing`, Lee/Euclidean/Hamming weights, duals, Gray) | `MagmaDiscrete` | Magma V2.30 golden + MacWilliams self-check |
| `H169` | Linear Codes over $\mathbb{Z}_4$ | `P8` | `math/code` (`Z4Code`: Kerdock, Preparata, RM-$\mathbb{Z}_4$, Hadamard-$\mathbb{Z}_4$, Gray map, Lee dist, autos) | `MagmaDiscrete` | Magma V2.30 golden + Gray-isometry check |
| `H170` | Additive Codes | `P8` | `math/code` (`AddCode`: $K$-additive codes over $\mathbb{F}_{q^r}$, trace/symplectic/Hermitian inner products, autos) | `MagmaDiscrete` | Magma V2.30 golden + dual-weight check |
| `H171` | Quantum Codes | `P8` | `math/code` (`QuantumCode`: stabilizer & CSS codes, symplectic weights, min weight, quasi-cyclic, BKQC) | `MagmaDiscrete` | Magma V2.30 golden + Pauli commutation check |

### Part XXII: Cryptography (`H172`, folded into Part XXI in V2.30 -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H172` | Pseudo-Random Bit Sequences | `P8` | `math/code` (`Lfsr`: LFSRs, Berlekamp-Massey, shrinking/alternating-step, auto/cross-correlation, decimation; SHA-1 via `lib/digest`) | `MagmaDiscrete` | Magma golden + Berlekamp-Massey recurrence check |

### Part XXIII: Optimization (`H173`, 1 chapter -- `InScopeMath`)

| Ch | Title | Pillar | Layer 1 Library & Modules | `lib/compat/magma/*` | Primary Oracles |
|---|---|---|---|---|---|
| `H173` | Linear Programming | `P8` | `math/polytope` (`LpBridge` over `lib/simplex`: exact rational, float, integer/MILP, 0-1 LP, duals) | `MagmaDiscrete` | SciPy (`linprog`/`milp`), Z3, Magma golden |

**Ledger Totals:** `8 (Part I) + 9 (Part II) = 17 ExcludedLang` (`H17` mathematical core ported as `MathMap`) + `156 InScopeMath` (`H18`-`H173`) = **173 / 173 Magma V2.30 Handbook Chapters** (`0` gaps, `0` duplicates).

---

## Pillar 0 Detailed Specification & Milestone DAG (`P0.M0`-`P0.M7`)

| Milestone | What | Depends on | State |
|---|---|---|---|
| **P0.M0** | Master roadmap ([magma.md](magma.md)), updated [math.md](math.md), all 9 pillar sub-roadmaps (`docs/plans/math/magma/*.md`), 173-chapter V2.30 ledger, and 20 compiler-verified verbatim Pillar 0 `*_sig.sml` headers | `pari.md` `M34` | **done 2026-12-29** |
| **P0.M1** | Tighten `docs-compat-isolation` (`tests/runner/docchecks.sml` + fault test in `tests/runner/docfaults.sml`) to enforce per-vendor `lib/compat/<vendor>/*` isolation; verify `runedoc --lint` across all Pillar 0 signatures | `P0.M0` | **done 2026-12-29** |
| **P0.M2** | Extract pure lightweight cores: `lib/sparse/exact` (`SparseExactCore` over `RingCtx`, zero `io`/`pretty`/`tensor`, reusing Markowitz LU, structured GE, scalar/64-bit GF(2) Block Wiedemann, Dixon lifting + adding sparse row HNF/ascending SNF/modular solve; refactor `lib/sparse` to wrap it) AND `lib/logic/rewrite` (`Signature`, `Term`, `TermOrder`, `Unify`, `Rewrite`, `Completion`, zero `bdd`/`dot`/`pretty`; refactor `lib/logic` to depend on it) | `P0.M1` | **done 2026-12-29** |
| **P0.M3** | `lib/math/algebra` v2: extend `MathError` (`rand_mode`, `decision`, `verified`), `MathAlg` (`UFD`, `PID`, `DEDEKIND_DOMAIN`, `LOCAL_RING`, `NEAR_FIELD`), `RingCtx` v2 (`ring_caps`, `integral_domain_ctx`, `ufd_ctx`, `pid_ctx`, `dedekind_ctx`, `ordered_field_ctx`, `group_ctx`, `module_ctx`, `algebra_ctx`), add `MathMap`, `GaloisRing` (`H55`), constructive immutable `AlgClosure` (`H44`), `ValRing` (`H54`), `NearField` (`H23`), and Conway-default `FiniteField` (built-in table + `initWithHook` + `initSparse`) | `P0.M1` | **done 2026-12-29** |
| **P0.M4** | Global Magma/GAP Layer 1 convention refactor: flip `Perm` (right action), `AbelianGroup` (finitely generated ascending + element arithmetic + presentations/homs), `IntMat` / `RatMat` / `MatCtx` (row HNF, ascending SNF, left kernel, row space, RREF with transform, Euclidean HNF/SNF, PrimaryRational/Jordan/Pfaffian/Kronecker), and `Lattice` (row-basis vectors, BKZ, Seysen, dual, theta, successive minima); update all internal callers across `lib/math/{nt,poly,padic,linalg,nf,csa,curve,modform,lfun}` and adapt `lib/compat/pari`; prove zero regressions with full `pariconf` + `tests/lib/math/` | `P0.M2`, `P0.M3` | **done 2026-12-29** |
| **P0.M5** | Split `AssocAlg` out of `lib/math/csa` into new `lib/math/ncalg` (requires `rational random math/algebra math/nt math/poly math/linalg`, zero `math/nf`); lift `assoc_alg.sml:4628-5336` relative-quaternion helpers behind `AssocAlg.rel_quat_hook` wired by `lib/math/csa`; add generic runtime-field `'k gen_alg` | `P0.M4` | **done 2026-12-29** |
| **P0.M6** | Upgrade `lib/math/data` (`MathData` v2 & `MathTables` v2) with generic package enum (`ConwayPolys`, `SmallGroups`, `TransGroups`, `PrimGroups`, `PerfectGroups`, `BklcCodes`, `ReflexivePolytopes`, `LmfdbTables`, `CustomPkg`), bounded `readPackageBytes` & `parseTsvLines`, and pure lookup hooks (`conwayHook`, `smallGroupHook`, `transGroupHook`, `primGroupHook`, `bklcHook`, `polytopeHook`, `lmfdbHook`), preserving all 6 PARI packages and 4 PARI hooks | `P0.M3` | **done 2026-12-29** |
| **P0.M7** | Pillar 0 integration & verification gate: wire `Makefile`, `tests/runner/tools.sml`, `tests/runner/components.tsv`, `AGENTS.md`; run `make docs`, `make check-docs`, `bin/rune-external pariconf`, `tests/lib/math/`, `tests/lib/sparse/`, `tests/lib/logic/`, `math/@bomb-bound`, and `make check` | `P0.M4`, `P0.M5`, `P0.M6` | **done 2026-12-29** |

### Key Pillar 0 Implementation Notes

- **`docs-compat-isolation` Per-Vendor Check (`P0.M1`):** In
  `tests/runner/docchecks.sml`, extract the vendor segment `<v>` from any
  `lib/compat/<v>/...` path; permit `compat/<v>` or `compat/<v>/*` in its
  `requires` clause, and fail if it references `compat/<other>` (`other <> v`).
  Keep the existing rule that no file outside `lib/compat/` may reference any
  `compat` library. Add a negative fault test in `tests/runner/docfaults.sml`
  verifying that `lib/compat/magma` requiring `compat/pari` fails the check.
- **Zero-Regression PARI Convention Audit (`P0.M4`):** Every existing internal
  caller in `lib/math/nf` (`galois.sml`, `ideal.sml`, `rnf.sml`, `bnf.sml`,
  `bnr.sml`), `lib/math/linalg` (`quad_form.sml`, `lattice.sml`), `lib/math/curve`,
  `lib/math/modform`, and `lib/compat/pari` (`pari_part1.sml`, `pari.sml`) must
  be audited systematically against the 5 flipped conventions:
  1. `Perm.compose (p, q)` -> right action (`lib/compat/pari` calls `Perm.composeLeft`).
  2. `AbelianGroup` -> ascending `invariants` + `freeRank` (`lib/compat/pari` reverses `invariants` to PARI's descending `cyc` and transposes `hnfRows` to PARI's column HNF).
  3. `IntMat`/`RatMat`/`MatCtx` -> row HNF (`colHnf` for PARI), ascending SNF (reverse for PARI), left kernel (`rightKer`/`rightKerInt` for PARI), row space (`colSpace` for PARI), left solve (`solveRightOpt` for PARI).
  4. `Lattice` -> row-basis (`transpose` on entry/exit inside `lib/compat/pari` for `qflll`/`qflllgram`/`qfisom`/`qfauto`).
  5. `FiniteField` -> Conway default (`initSparse` in `lib/compat/pari` where exact PARI `ffinit` polynomial equality is tested).
- **`lib/sparse/exact` Extraction (`P0.M2`):** Requires only `collections random rational math/algebra` (zero `io`, `pretty`, `tensor`, `binary`). `lib/sparse/sparse_exact.sml` becomes a thin adapter converting `'a TensorDtype.dtype` <-> `'a RingCtx.field_ctx` and `'a SparseMat.t` <-> `'a SparseExactCore.csr`, preserving 100% of `lib/sparse`'s existing public signature and tests while making exact sparse solvers natively available across `lib/math/linalg`, `lib/math/group`, `lib/math/commalg`, and `lib/math/code`.
- **`lib/logic/rewrite` Extraction (`P0.M2`):** Requires only `collections binary unicode digest` (zero `bdd`, `dot`, `pretty`, `source`). `lib/logic/library.build` adds `logic/rewrite` to `requires` and re-exports `Signature`, `Term`, `TermOrder`, `Unify`, `Rewrite`, `Completion` verbatim so zero existing callers break.

---

## Verbatim Compiler-Verified Pillar 0 Signatures (20 Files)

All 20 signature files below were verified with `/home/ruud/.local/bin/rune --typecheck-only`
(`0` errors, `0` warnings, `0` non-ASCII bytes, `0` `_prim`) and validated
against `docs/doc-comments.md` (usage heads, `Area:`, `Equivalents:`, `Raises:`,
section headings). Full `bin/runedoc --lint` executes at `P0.M1` when writing
the files into `lib/`.

### Group A: `lib/math/algebra` v2 (11 signature files)

#### `lib/math/algebra/math_error_sig.sml`

```sml
(* Structured error taxonomy, mathematical rigor markers, randomized algorithm
   modes, and semi-decidable outcome types shared across all `lib/math/*`
   libraries.

   Area: Mathematics

   Equivalents: PARI/GP `errname`, `factor_proven`; FLINT `truth_t`; Magma
   `Proof`, `Verify`. *)
signature MATH_ERROR =
sig
  (* ---- Error classification ---- *)

  (* Structured classification of mathematical and resource failures. *)
  datatype kind =
      Domain              (* Input lies outside the mathematical domain of definition. *)
    | DivByZero           (* Division or inversion by zero or a non-unit zero-divisor. *)
    | Singular            (* Singular matrix, degenerate curve, or vanishing discriminant. *)
    | NotPrime            (* Prime modulus or prime ideal required where composite given. *)
    | NotIrreducible      (* Irreducible defining polynomial required. *)
    | DimensionMismatch   (* Incompatible vector, matrix, lattice, or basis dimensions. *)
    | RingMismatch        (* Elements belong to incompatible rings, fields, or curves. *)
    | Precision           (* Insufficient bit, p-adic, or power-series precision. *)
    | Budget              (* Operation exceeded an explicit time, size, or degree budget. *)
    | DataMissing         (* Optional external mathematical table (elldata/seadata/smallgrp/...) absent. *)
    | Unsupported         (* Operation not defined for the requested parameter regime. *)

  (* Uniform structured exception raised by `lib/math/*` on precondition or budget failure. *)
  exception Error of {kind : kind, oper : string, msg : string}

  (* ---- Rigor, proof provenance, randomness, and semi-decidability ---- *)

  (* Distinguishes unconditionally proved results from probabilistic/unverified results. *)
  datatype provenance =
      Proven              (* Unconditionally proved (APR-CL, ECPP, Sims verify, or deterministic bound). *)
    | Probable            (* Probabilistic or unverified Monte Carlo witness (e.g. BPSW or unverified BSGS). *)

  (* Distinguishes unconditional class-group/unit results from GRH-conditional ones. *)
  datatype grh_status =
      Unconditional       (* Certified free of GRH via `Bnf.certify` or small-discriminant bound. *)
    | AssumedGRH          (* Computed assuming the Generalized Riemann Hypothesis. *)

  (* Distinguishes mathematically certified ball enclosures from heuristic numerical estimates. *)
  datatype rigor =
      Certified           (* Enclosing ball carries a rigorous mathematical error proof. *)
    | Heuristic           (* Numerical acceleration/extrapolation without a formal tail proof. *)

  (* Verification mode for randomized algebraic algorithms (Schreier-Sims, MeatAxe, Composition Tree). *)
  datatype rand_mode =
      LasVegas                                   (* Default: randomized search followed by exact verification (`Proven`). *)
    | MonteCarlo of {errorBound : Rational.t}    (* Opt-in probabilistic bound `<= errorBound` (`Probable`). *)

  (* Explicit bounded outcome for semi-decidable procedures (Todd-Coxeter, Knuth-Bendix, descent, integral points). *)
  datatype ('a, 'p) decision =
      Decided of 'a                                   (* Procedure terminated with a complete exact answer. *)
    | Undetermined of {reason : string, partial : 'p} (* Stopped cleanly at `MathBudget` with partial witness. *)

  (* Value paired with explicit mathematical proof provenance. *)
  type 'a verified = {
    value : 'a,
    provenance : provenance
  }

  (* ---- Helpers ---- *)

  (* `raiseError (kind, oper, msg)` raises `Error {kind = kind, oper = oper, msg = msg}`.

     Raises: `Error` unconditionally with the supplied diagnostic payload. *)
  val raiseError : kind * string * string -> 'a

  (* `kindToString k` returns a lowercase ASCII identifier naming error kind `k`.

     Example: `MathError.kindToString MathError.DivByZero = "div-by-zero"` *)
  val kindToString : kind -> string

  (* `format {kind, oper, msg}` formats an error payload as a concise single-line diagnostic. *)
  val format : {kind : kind, oper : string, msg : string} -> string
end
```

#### `lib/math/algebra/math_alg_sig.sml`

```sml
(* Core SML '97 algebraic signature hierarchy and canonical static ring/field
   instantiations (`IntRing`, `RatField`, `Gf2Field`, `MathPrimeFieldFn`).

   Extended in Magma Pillar 0 with `UFD`, `PID`, `DEDEKIND_DOMAIN`,
   `LOCAL_RING`, and `NEAR_FIELD` signatures to scale uniformly across PARI,
   Magma, and future SageMath-class libraries.

   Area: Mathematics

   Equivalents: SageMath `Rings`, `Fields`, `EuclideanDomains`, `UniqueFactorizationDomains`;
   FLINT `gr.h`; Magma `Rng`, `RngInt`, `Fld`, `FldFin`, `FldNear`;
   Axiom/FriCAS `Ring`, `UniqueFactorizationDomain`, `PrincipalIdealDomain`, `Field`. *)

(* Types equipped with mathematical equality, total ordering, and ASCII formatting.

   Area: Mathematics *)
signature EQ_TYPE =
sig
  (* Underlying value type. *)
  type t

  (* `equal (a, b)` tests exact mathematical equality of `a` and `b`. *)
  val equal : t * t -> bool

  (* `compare (a, b)` gives a deterministic total order compatible with `equal`. *)
  val compare : t * t -> order

  (* `toString a` renders `a` in canonical ASCII notation. *)
  val toString : t -> string
end

(* Associative unital monoid.

   Area: Mathematics *)
signature MONOID =
sig
  include EQ_TYPE

  (* Identity element of the monoid. *)
  val identity : t

  (* `combine (a, b)` computes the monoid product of `a` and `b`. *)
  val combine : t * t -> t

  (* `pow (a, n)` computes the `n`-th monoid power of `a` for `n >= 0`.

     Raises: `MathError.Error` if `n < 0`. *)
  val pow : t * IntInf.int -> t
end

(* Group with exact inverses.

   Area: Mathematics *)
signature GROUP =
sig
  include MONOID

  (* `inv a` returns the two-sided inverse of `a`. *)
  val inv : t -> t

  (* `powSigned (a, n)` computes `a^n` for any integer `n` (including `n < 0`). *)
  val powSigned : t * IntInf.int -> t
end

(* Unital semiring.

   Area: Mathematics *)
signature SEMI_RING =
sig
  include EQ_TYPE

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `isZero a` returns `true` iff `equal (a, zero)`. *)
  val isZero : t -> bool

  (* `isOne a` returns `true` iff `equal (a, one)`. *)
  val isOne : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` for non-negative `n`.

     Raises: `MathError.Error` if `n < 0`. *)
  val pow : t * IntInf.int -> t
end

(* Unital associative ring (not necessarily commutative).

   Area: Mathematics *)
signature RING =
sig
  include SEMI_RING

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `fromInt n` embeds integer `n` into the ring via the canonical homomorphism `Z -> R`. *)
  val fromInt : IntInf.int -> t

  (* Characteristic of the ring (`0` for characteristic zero). *)
  val characteristic : IntInf.int

  (* `invOpt a` returns `SOME (a^-1)` if `a` is a unit, or `NONE` otherwise. *)
  val invOpt : t -> t option
end

(* Commutative unital ring.

   Area: Mathematics *)
signature COMM_RING =
sig
  include RING
end

(* Commutative integral domain (no nonzero zero-divisors) with exact divisibility.

   Area: Mathematics *)
signature INTEGRAL_DOMAIN =
sig
  include COMM_RING

  (* `exactDiv (a, b)` returns `SOME q` with `a = q * b`, or `NONE` if `b` does not divide `a`. *)
  val exactDiv : t * t -> t option

  (* `unitNormal a` splits `a = u * c` into unit `u` and canonical associate `c` (with `c = 0` iff `a = 0`). *)
  val unitNormal : t -> {unitPart : t, canonical : t}
end

(* Unique factorization domain with GCD, LCM, and irreducible factorization.

   Area: Mathematics

   Equivalents: SageMath `UniqueFactorizationDomains`; Axiom/FriCAS
   `UniqueFactorizationDomain`. *)
signature UFD =
sig
  include INTEGRAL_DOMAIN

  (* `gcd (a, b)` returns the canonical greatest common divisor of `a` and `b`. *)
  val gcd : t * t -> t

  (* `lcm (a, b)` returns the canonical least common multiple of `a` and `b`. *)
  val lcm : t * t -> t

  (* `factor a` factors nonzero `a = unitPart * prod p_i^{e_i}` into canonical irreducibles.

     Raises: `MathError.Error` with `Domain` if `isZero a`. *)
  val factor : t -> {unitPart : t, factors : (t * int) list}
end

(* Principal ideal domain with Bezout extended GCD.

   Area: Mathematics

   Equivalents: SageMath `PrincipalIdealDomains`; Axiom/FriCAS
   `PrincipalIdealDomain`. *)
signature PID =
sig
  include UFD

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}
end

(* Euclidean domain with division with remainder and extended GCD.

   Area: Mathematics *)
signature EUCLIDEAN_DOMAIN =
sig
  include INTEGRAL_DOMAIN

  (* `divRem (a, b)` returns `(q, r)` satisfying `a = q * b + r` with `r = 0` or smaller Euclidean norm.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divRem : t * t -> t * t

  (* `gcd (a, b)` returns the canonical greatest common divisor of `a` and `b`. *)
  val gcd : t * t -> t

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}

  (* `lcm (a, b)` returns the canonical least common multiple of `a` and `b`. *)
  val lcm : t * t -> t
end

(* Commutative Dedekind domain with fractional ideal arithmetic and prime factorization.

   Area: Mathematics

   Equivalents: Magma `RngOrd`, `RngFunOrd`; SageMath `DedekindDomains`. *)
signature DEDEKIND_DOMAIN =
sig
  include INTEGRAL_DOMAIN

  (* Fractional ideal type of the Dedekind domain. *)
  type ideal

  (* `idealFromGens gens` constructs the integral ideal generated by `gens`. *)
  val idealFromGens : t list -> ideal

  (* `idealAdd (i, j)` computes the ideal sum `i + j`. *)
  val idealAdd : ideal * ideal -> ideal

  (* `idealMul (i, j)` computes the ideal product `i * j`. *)
  val idealMul : ideal * ideal -> ideal

  (* `idealFactor i` factors nonzero ideal `i` into prime ideals with signed multiplicities. *)
  val idealFactor : ideal -> (ideal * int) list

  (* `isPrincipal i` returns `SOME a` if `i = (a)` is principal, else `NONE`. *)
  val isPrincipal : ideal -> t option
end

(* Local ring with unique maximal ideal and discrete or general valuation test.

   Area: Mathematics

   Equivalents: Magma `RngLoc`, `RngVal`, `RngMPolLoc`. *)
signature LOCAL_RING =
sig
  include COMM_RING

  (* `isUnit a` returns `true` iff `a` lies outside the unique maximal ideal. *)
  val isUnit : t -> bool

  (* `valuation a` returns `SOME v` (`v >= 0`) for nonzero `a` in a DVR, or `NONE` for `0`. *)
  val valuation : t -> int option
end

(* Exact field with total multiplicative inversion on nonzero elements.

   Area: Mathematics

   Equivalents: `lib/logic` `COEFF_FIELD`; SageMath `Field`; FLINT `gr_ctx`;
   Magma `Fld`. *)
signature FIELD =
sig
  include EUCLIDEAN_DOMAIN

  (* `inv a` returns `a^-1`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : t -> t

  (* `divF (a, b)` returns `a * inv b`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : t * t -> t

  (* `fromRational r` embeds exact rational `r` when denominator is invertible in the field.

     Raises: `MathError.Error` with `DivByZero` if the denominator vanishes in this characteristic. *)
  val fromRational : Rational.t -> t
end

(* Totally ordered field (`Q`, real algebraic subfields).

   Area: Mathematics *)
signature ORDERED_FIELD =
sig
  include FIELD

  (* `sign a` returns `~1`, `0`, or `1`. *)
  val sign : t -> int

  (* `abs a` returns `|a|`. *)
  val abs : t -> t
end

(* Static finite field `F_q`.

   Area: Mathematics *)
signature FINITE_FIELD =
sig
  include FIELD

  (* Prime characteristic `p` of the field. *)
  val prime : IntInf.int

  (* Extension degree `n = [F_q : F_p]`. *)
  val degree : int

  (* Cardinality `q = p^n`. *)
  val order : IntInf.int

  (* Multiplicative generator of `F_q^*`. *)
  val primRoot : t

  (* `frobenius (a, k)` computes `a^(p^k)` efficiently. *)
  val frobenius : t * int -> t
end

(* Discrete valuation field (such as `Q_p` or Laurent series `K((x))`).

   Area: Mathematics *)
signature VALUED_FIELD =
sig
  include FIELD

  (* `valuation a` returns `SOME v` for nonzero `a` and `NONE` for `0` (`+oo`). *)
  val valuation : t -> int option

  (* `precision a` returns the relative precision (in digits/terms) of `a`, or `NONE` if exact. *)
  val precision : t -> int option
end

(* Right nearfield: additive group with one-sided right distributivity `(a + b) * c = a * c + b * c` and nonzero multiplicative group.

   Area: Mathematics

   Equivalents: Magma `FldNear`. *)
signature NEAR_FIELD =
sig
  include EQ_TYPE

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `isZero a` returns `true` iff `equal (a, zero)`. *)
  val isZero : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `mul (a, b)` returns the nearfield product `a * b`. *)
  val mul : t * t -> t

  (* `inv a` returns the multiplicative inverse `a^-1` of nonzero `a`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : t -> t
end

(* Canonical static ring and field structures shared by `lib/math/*` and `lib/logic`.

   Area: Mathematics *)
signature MATH_ALG =
sig
  (* Arbitrary-precision integer Euclidean domain `Z` over `IntInf.int`. *)
  structure IntRing : EUCLIDEAN_DOMAIN where type t = IntInf.int

  (* Exact arbitrary-precision rational ordered field `Q` over `Rational.t`. *)
  structure RatField : ORDERED_FIELD where type t = Rational.t

  (* Two-element finite field `F_2`. *)
  structure Gf2Field : FINITE_FIELD where type t = bool
end
```

#### `lib/math/algebra/ring_ctx_sig.sml`

```sml
(* First-class immutable runtime algebraic domain dictionaries (`RingCtx` v2)
   covering rings, integral domains, UFDs, PIDs, Euclidean domains, Dedekind
   domains, fields, ordered/finite/valued fields, groups, modules, and algebras
   with optional capability probes (`ring_caps`).

   Area: Mathematics

   Equivalents: FLINT `gr_ctx_t`; SageMath `Parent`; Nemo `Ring`; Magma `Rng`,
   `Grp`, `ModRng`, `AlgGen`. *)
signature RING_CTX =
sig
  (* ---- Runtime algebraic domain dictionaries ---- *)

  (* Runtime dictionary for a unital ring (possibly non-commutative). *)
  type 'a ring_ctx = {
    name : string,
    isCommutative : bool,
    characteristic : IntInf.int,
    zero : 'a,
    one : 'a,
    isZero : 'a -> bool,
    equal : 'a * 'a -> bool,
    compare : 'a * 'a -> order,
    toString : 'a -> string,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    mul : 'a * 'a -> 'a,
    fromInt : IntInf.int -> 'a,
    invOpt : 'a -> 'a option
  }

  (* Optional FLINT-style runtime capability probes attached alongside a `ring_ctx`. *)
  type 'a ring_caps = {
    isField : bool,
    isIntegralDomain : bool,
    isUfd : bool,
    isFinite : bool,
    orderOpt : IntInf.int option,
    exactDivOpt : ('a * 'a -> 'a option) option,
    gcdOpt : ('a * 'a -> 'a) option,
    factorOpt : ('a -> {unitPart : 'a, factors : ('a * int) list}) option,
    randomOpt : (Random.gen -> 'a * Random.gen) option
  }

  (* Runtime dictionary for a commutative integral domain. *)
  type 'a integral_domain_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a}
  }

  (* Runtime dictionary for a unique factorization domain. *)
  type 'a ufd_ctx = {
    domain : 'a integral_domain_ctx,
    gcd : 'a * 'a -> 'a,
    lcm : 'a * 'a -> 'a,
    factor : 'a -> {unitPart : 'a, factors : ('a * int) list}
  }

  (* Runtime dictionary for a principal ideal domain. *)
  type 'a pid_ctx = {
    ufd : 'a ufd_ctx,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  (* Runtime dictionary for a Euclidean domain. *)
  type 'a euclidean_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
    divRem : 'a * 'a -> 'a * 'a,
    gcd : 'a * 'a -> 'a,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  (* Runtime dictionary for a Dedekind domain paired with its fractional ideal type `'i`. *)
  type ('a, 'i) dedekind_ctx = {
    domain : 'a integral_domain_ctx,
    idealFromGens : 'a list -> 'i,
    idealAdd : 'i * 'i -> 'i,
    idealMul : 'i * 'i -> 'i,
    idealFactor : 'i -> ('i * int) list,
    isPrincipal : 'i -> 'a option
  }

  (* Runtime dictionary for an exact field. *)
  type 'a field_ctx = {
    ring : 'a ring_ctx,
    inv : 'a -> 'a,
    divF : 'a * 'a -> 'a,
    fromRational : Rational.t -> 'a
  }

  (* Runtime dictionary for a totally ordered exact field. *)
  type 'a ordered_field_ctx = {
    field : 'a field_ctx,
    sign : 'a -> int,
    abs : 'a -> 'a
  }

  (* Runtime dictionary for a finite field `F_{p^n}`. *)
  type 'a finite_field_ctx = {
    field : 'a field_ctx,
    prime : IntInf.int,
    degree : int,
    order : IntInf.int,
    primRoot : 'a,
    frobenius : 'a * int -> 'a
  }

  (* Runtime dictionary for a discrete valuation field (`Q_p`, `K((t))`). *)
  type 'a valued_field_ctx = {
    field : 'a field_ctx,
    valuation : 'a -> int option,
    precision : 'a -> int option
  }

  (* Runtime dictionary for a group (finite or infinite, right-action convention for permutations). *)
  type 'g group_ctx = {
    name : string,
    isAbelian : bool,
    identity : 'g,
    isIdentity : 'g -> bool,
    equal : 'g * 'g -> bool,
    compare : 'g * 'g -> order,
    toString : 'g -> string,
    mul : 'g * 'g -> 'g,
    inv : 'g -> 'g,
    pow : 'g * IntInf.int -> 'g,
    orderOpt : IntInf.int option,
    randomOpt : (Random.gen -> 'g * Random.gen) option
  }

  (* Runtime dictionary for a left/right `R`-module (Magma row-module default: scalar action `scale (r, m)`). *)
  type ('r, 'm) module_ctx = {
    name : string,
    ring : 'r ring_ctx,
    zero : 'm,
    isZero : 'm -> bool,
    equal : 'm * 'm -> bool,
    compare : 'm * 'm -> order,
    toString : 'm -> string,
    add : 'm * 'm -> 'm,
    sub : 'm * 'm -> 'm,
    neg : 'm -> 'm,
    scale : 'r * 'm -> 'm,
    isFree : bool,
    rankOpt : int option
  }

  (* Runtime dictionary for an `R`-algebra (not necessarily associative, commutative, or unital). *)
  type ('r, 'a) algebra_ctx = {
    moduleCtx : ('r, 'a) module_ctx,
    oneOpt : 'a option,
    mul : 'a * 'a -> 'a,
    isAssociative : bool,
    isCommutative : bool,
    dimOpt : int option
  }

  (* ---- Built-in canonical contexts ---- *)

  (* Runtime Euclidean context for `Z = IntInf.int`. *)
  val intEuclideanCtx : IntInf.int euclidean_ctx

  (* Runtime ring context for `Z = IntInf.int`. *)
  val intRingCtx : IntInf.int ring_ctx

  (* Runtime field context for `Q = Rational.t`. *)
  val ratFieldCtx : Rational.t field_ctx

  (* Runtime ordered-field context for `Q = Rational.t`. *)
  val ratOrderedFieldCtx : Rational.t ordered_field_ctx

  (* Runtime finite-field context for `F_2 = bool`. *)
  val gf2FiniteFieldCtx : bool finite_field_ctx

  (* `defaultCaps ctx` builds conservative capability probes directly from `ring_ctx`. *)
  val defaultCaps : 'a ring_ctx -> 'a ring_caps

  (* `fieldCaps ctx` builds capability probes for exact field `ctx`. *)
  val fieldCaps : 'a field_ctx -> 'a ring_caps

  (* `finiteFieldCaps ctx` builds capability probes (including uniform `randomOpt`) for finite field `ctx`. *)
  val finiteFieldCaps : 'a finite_field_ctx -> 'a ring_caps

  (* ---- Generic operations over any context ---- *)

  (* `pow ctx (a, n)` computes `a^n` in `ctx` by binary exponentiation (`n < 0` uses `invOpt`).

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `a` is not a unit. *)
  val pow : 'a ring_ctx -> 'a * IntInf.int -> 'a

  (* `sum ctx xs` sums the elements of `xs` in `ctx`, returning `#zero ctx` for `[]`. *)
  val sum : 'a ring_ctx -> 'a list -> 'a

  (* `prod ctx xs` multiplies the elements of `xs` in `ctx`, returning `#one ctx` for `[]`. *)
  val prod : 'a ring_ctx -> 'a list -> 'a

  (* `lcm ctx (a, b)` computes the canonical least common multiple in `ctx`. *)
  val lcm : 'a euclidean_ctx -> 'a * 'a -> 'a

  (* `euclideanToDomain ctx` views any `euclidean_ctx` as an `integral_domain_ctx`. *)
  val euclideanToDomain : 'a euclidean_ctx -> 'a integral_domain_ctx

  (* `fieldToEuclidean ctx` views any `field_ctx` as a `euclidean_ctx`. *)
  val fieldToEuclidean : 'a field_ctx -> 'a euclidean_ctx

  (* `ringToAlgebra ctx` views commutative ring `ctx` as an algebra over itself. *)
  val ringToAlgebra : 'a ring_ctx -> ('a, 'a) algebra_ctx

  (* `polyQuotientRing ctx (modulus, varName)` builds a ring context for `K[x]/(modulus)` when `K` is a field.

     Raises: `MathError.Error` with `Domain` if `modulus` is constant or empty. *)
  val polyQuotientRing : 'a field_ctx -> 'a vector * string -> 'a vector ring_ctx
end
```

#### `lib/math/algebra/math_map_sig.sml`

```sml
(* First-class immutable mathematical maps, structure-preserving homomorphisms,
   and bijective isomorphisms with optional preimage/section, kernel, and image
   witnesses across all `lib/math/*` algebraic domains.

   Area: Mathematics

   Equivalents: Magma `map`, `pmap`, `hom`, `Kernel`, `Image`, `Domain`,
   `Codomain`, `@@`; SageMath `Morphism`, `RingHomomorphism`,
   `GroupHomomorphism`. *)
signature MATH_MAP =
sig
  (* ---- Types ---- *)

  (* Algebraic category preserved by a homomorphism. *)
  datatype hom_kind =
      GeneralMap     (* Set-theoretic or partial map without algebraic structure. *)
    | GroupHom       (* Group homomorphism preserving product and identity. *)
    | RingHom        (* Unital ring homomorphism preserving `+`, `*`, `1`. *)
    | FieldHom       (* Field embedding preserving field operations. *)
    | ModuleHom      (* `R`-linear module homomorphism. *)
    | AlgebraHom     (* `R`-algebra homomorphism. *)
    | SchemeMap      (* Morphism or rational map of algebraic schemes. *)

  (* General (possibly partial) mathematical map `D -> C` with optional preimage. *)
  type ('a, 'b) map = {
    domainName : string,
    codomainName : string,
    applyOpt : 'a -> 'b option,
    preimageOpt : ('b -> 'a option) option
  }

  (* First-class homomorphism carrying structural metadata and optional witnesses. *)
  type ('a, 'b) hom = {
    kind : hom_kind,
    map : ('a, 'b) map,
    isInjectiveOpt : bool option,
    isSurjectiveOpt : bool option,
    kernelGensOpt : 'a list option,
    imageGensOpt : 'b list option
  }

  (* First-class bijective isomorphism with explicit forward and backward homomorphisms. *)
  type ('a, 'b) iso = {
    forward : ('a, 'b) hom,
    backward : ('b, 'a) hom
  }

  (* ---- Construction ---- *)

  (* `totalMap {domainName, codomainName, apply, preimageOpt}` builds a total mathematical map. *)
  val totalMap : {
    domainName : string,
    codomainName : string,
    apply : 'a -> 'b,
    preimageOpt : ('b -> 'a option) option
  } -> ('a, 'b) map

  (* `partialMap {domainName, codomainName, applyOpt, preimageOpt}` builds a partial mathematical map. *)
  val partialMap : {
    domainName : string,
    codomainName : string,
    applyOpt : 'a -> 'b option,
    preimageOpt : ('b -> 'a option) option
  } -> ('a, 'b) map

  (* `identityMap name` returns the identity map on domain `name`. *)
  val identityMap : string -> ('a, 'a) map

  (* `makeHom {kind, map, isInjectiveOpt, isSurjectiveOpt, kernelGensOpt, imageGensOpt}` builds a homomorphism. *)
  val makeHom : {
    kind : hom_kind,
    map : ('a, 'b) map,
    isInjectiveOpt : bool option,
    isSurjectiveOpt : bool option,
    kernelGensOpt : 'a list option,
    imageGensOpt : 'b list option
  } -> ('a, 'b) hom

  (* `identityHom (kind, name)` returns the identity homomorphism of category `kind` on `name`. *)
  val identityHom : hom_kind * string -> ('a, 'a) hom

  (* `makeIso (fwd, bwd)` constructs an isomorphism from mutually inverse homomorphisms `fwd` and `bwd`. *)
  val makeIso : ('a, 'b) hom * ('b, 'a) hom -> ('a, 'b) iso

  (* ---- Evaluation, preimage, and composition ---- *)

  (* `apply (m, x)` evaluates `m` at `x`.

     Raises: `MathError.Error` with `Domain` if `x` is outside the domain of definition. *)
  val apply : ('a, 'b) map * 'a -> 'b

  (* `applyHom (h, x)` evaluates homomorphism `h` at `x`.

     Raises: `MathError.Error` with `Domain` if `x` is outside the domain of definition. *)
  val applyHom : ('a, 'b) hom * 'a -> 'b

  (* `preimage (m, y)` computes a preimage of `y` under `m` when a section/preimage oracle is present.

     Raises: `MathError.Error` with `Unsupported` if `m` carries no preimage function. *)
  val preimage : ('a, 'b) map * 'b -> 'a option

  (* `preimageHom (h, y)` computes a preimage of `y` under homomorphism `h`.

     Raises: `MathError.Error` with `Unsupported` if `h` carries no preimage function. *)
  val preimageHom : ('a, 'b) hom * 'b -> 'a option

  (* `composeMap (f, g)` returns the sequential composition `x |-> g (f x)` (diagrammatic right-action order matching Magma `f * g`).

     Equivalents: Magma `*` on maps. *)
  val composeMap : ('a, 'b) map * ('b, 'c) map -> ('a, 'c) map

  (* `composeHom (f, g)` returns the diagrammatic composite homomorphism `x |-> g (f x)`. *)
  val composeHom : ('a, 'b) hom * ('b, 'c) hom -> ('a, 'c) hom

  (* `invertIso iso` swaps `forward` and `backward` of `iso`. *)
  val invertIso : ('a, 'b) iso -> ('b, 'a) iso

  (* `composeIso (i1, i2)` composes isomorphisms `i1 : A -> B` and `i2 : B -> C`. *)
  val composeIso : ('a, 'b) iso * ('b, 'c) iso -> ('a, 'c) iso

  (* `verifyIsoOn (eqA, eqB) (iso, sampleA, sampleB)` checks `bwd (fwd a) = a` and `fwd (bwd b) = b` on sample lists. *)
  val verifyIsoOn : (('a * 'a -> bool) * ('b * 'b -> bool)) -> ('a, 'b) iso * 'a list * 'b list -> bool
end
```

#### `lib/math/algebra/perm_sig.sml`

```sml
(* Finite permutations on `{1, ..., n}` following Rune's global Magma/GAP
   right-action convention: `compose (p, q)` satisfies `i^(p * q) = (i^p)^q = q(p(i))`.

   Includes disjoint cycle decomposition, cycle constructors, conjugation,
   commutators, support, parity, Lehmer coding, and `RingCtx.group_ctx`
   adapters.

   Area: Mathematics

   Equivalents: Magma `GrpPermElt`, `CycleDecomposition`, `Order`, `Sign`,
   `Support`; GAP `PermList`, `CycleStructurePerm`; PARI/GP `numtoperm`,
   `permtonum`, `permcycles`, `permorder`, `permsign`; SymPy `Permutation`. *)
signature PERM =
sig
  (* Permutation of `{1, ..., n}` stored as a validated 1-based image vector. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `identity n` returns the identity permutation on `{1, ..., n}` (`n >= 0`). *)
  val identity : int -> t

  (* `fromImages v` validates a 1-based permutation image vector of `{1, ..., n}`.

     Raises: `MathError.Error` with `Domain` if `v` is not a bijection of `{1, ..., n}`. *)
  val fromImages : int vector -> t

  (* `fromCycles (n, cycs)` constructs the permutation on `{1, ..., n}` given by the right-action product of cycle lists `cycs`.

     Raises: `MathError.Error` with `Domain` if any entry lies outside `1..n` or a cycle repeats a point. *)
  val fromCycles : int * int list list -> t

  (* `toImages p` returns the 1-based image vector `[1^p, ..., n^p]`. *)
  val toImages : t -> int vector

  (* `degree p` returns `n`. *)
  val degree : t -> int

  (* `isIdentity p` returns `true` iff `i^p = i` for all `1 <= i <= degree p`. *)
  val isIdentity : t -> bool

  (* ---- Action and right-action group arithmetic ---- *)

  (* `apply (p, i)` returns `i^p` for `1 <= i <= degree p`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val apply : t * int -> int

  (* `compose (p, q)` returns the Magma/GAP right-action product `p * q` with `i^(p * q) = (i^p)^q = q(p(i))`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val compose : t * t -> t

  (* `composeLeft (p, q)` returns the left-composition `(p o q)(i) = p(q(i))` (retained explicitly for PARI compatibility).

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val composeLeft : t * t -> t

  (* `inv p` returns the inverse permutation `p^-1`. *)
  val inv : t -> t

  (* `pow (p, k)` computes `p^k` for any signed integer `k` via cycle powers. *)
  val pow : t * IntInf.int -> t

  (* `conjugate (p, g)` computes `g^-1 * p * g` under right-action multiplication.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val conjugate : t * t -> t

  (* `commutator (p, q)` computes `[p, q] = p^-1 * q^-1 * p * q` under right-action multiplication.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val commutator : t * t -> t

  (* ---- Cycle structure, support, order, sign, and Lehmer rank ---- *)

  (* `cycles p` decomposes `p` into canonical disjoint cycles (including 1-cycles).

     Equivalents: Magma `CycleDecomposition`; PARI/GP `permcycles`; SymPy `Permutation.full_cyclic_form`. *)
  val cycles : t -> int list list

  (* `support p` returns the sorted list of points `i in 1..n` with `i^p <> i`.

     Equivalents: Magma `Support`. *)
  val support : t -> int list

  (* `order p` computes the multiplicative order of `p` as the LCM of cycle lengths.

     Equivalents: Magma `Order`; PARI/GP `permorder`; SymPy `Permutation.order`. *)
  val order : t -> IntInf.int

  (* `sign p` returns `1` for even permutations and `~1` for odd permutations.

     Equivalents: Magma `Sign`; PARI/GP `permsign`; SymPy `Permutation.signature`. *)
  val sign : t -> int

  (* `numToPerm (n, k)` returns the `k`-th permutation of `S_n` (`0 <= k < n!`) in PARI's Lehmer order.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k` is out of range.

     Equivalents: PARI/GP `numtoperm`. *)
  val numToPerm : int * IntInf.int -> t

  (* `permToNum p` returns the PARI Lehmer rank `k in [0, n!)` of `p`.

     Equivalents: PARI/GP `permtonum`. *)
  val permToNum : t -> IntInf.int

  (* `groupCtx n` exposes the symmetric group `S_n` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : int -> t RingCtx.group_ctx
end
```

#### `lib/math/algebra/abelian_group_sig.sml`

```sml
(* Finitely generated abelian groups `Z^r (+) Z/d_1 Z (+) ... (+) Z/d_k Z`
   following Rune's global Magma/GAP convention: torsion invariants in
   ascending divisibility order `d_1 | d_2 | ... | d_k` (`d_i > 1`), row-HNF
   subgroups, element arithmetic, presentations, homomorphisms, subgroup
   lattices, and character duality.

   Area: Mathematics

   Equivalents: Magma `AbelianGroup`, `FreeAbelianGroup`, `Invariants`,
   `TorsionSubgroup`, `Subgroups`, `Hom`; PARI/GP `subgrouplist`, `charconj`,
   `chardiv`, `chareval`, `chargalois`, `charker`, `charmul`, `charorder`,
   `charpow`; SageMath `AdditiveAbelianGroup`. *)
signature ABELIAN_GROUP =
sig
  (* ---- Types ---- *)

  (* Finitely generated abelian group `Z^freeRank (+) (+) Z/d_i Z` with `1 < d_1 | ... | d_k`. *)
  type t = {
    freeRank : int,
    invariants : IntInf.int list
  }

  (* Element of `t` stored in canonical coordinates `(freeCoords, torsionCoords)`. *)
  eqtype elt

  (* Finite abelian group character represented by exponents modulo ascending `invariants`. *)
  type char_elem = IntInf.int list

  (* Row-HNF subgroup descriptor (rows generating a subgroup of `Z^m` containing the relation lattice). *)
  type subgroup = {
    index : IntInf.int option,
    hnfRows : IntInf.int vector vector
  }

  (* ---- Construction and structure ---- *)

  (* `freeAbelian r` constructs the free abelian group `Z^r` (`r >= 0`).

     Raises: `MathError.Error` with `Domain` if `r < 0`.

     Equivalents: Magma `FreeAbelianGroup`. *)
  val freeAbelian : int -> t

  (* `fromInvariants (freeRank, invs)` normalizes positive cyclic moduli `invs` into ascending divisibility chain `d_1 | ... | d_k` (`d_i > 1`).

     Raises: `MathError.Error` with `Domain` if `freeRank < 0` or any entry is `<= 0`.

     Equivalents: Magma `AbelianGroup`. *)
  val fromInvariants : int * IntInf.int list -> t

  (* `fromRelations (numGens, relRows)` computes the canonical Smith decomposition of `Z^numGens / <relRows>` together with projection and lift maps.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid dimensions.

     Equivalents: Magma `AbelianGroup` from relations. *)
  val fromRelations : int * IntInf.int vector vector -> {
    group : t,
    project : IntInf.int vector -> elt,
    lift : elt -> IntInf.int vector
  }

  (* `isFinite g` returns `true` iff `#freeRank g = 0`. *)
  val isFinite : t -> bool

  (* `freeRank g` returns the torsion-free rank `r`. *)
  val freeRank : t -> int

  (* `invariants g` returns ascending torsion invariant factors `[d_1, ..., d_k]` with `d_1 | ... | d_k`.

     Equivalents: Magma `Invariants`, `ElementaryDivisors`. *)
  val invariants : t -> IntInf.int list

  (* `primaryInvariants g` returns sorted prime-power elementary divisors `[p_1^{e_1}, ...]`.

     Equivalents: Magma `PrimaryAbelianInvariants`. *)
  val primaryInvariants : t -> IntInf.int list

  (* `orderOpt g` returns `SOME |g|` if finite, or `NONE` if infinite. *)
  val orderOpt : t -> IntInf.int option

  (* `order g` returns `|g|` for finite `g`.

     Raises: `MathError.Error` with `Domain` if `g` is infinite. *)
  val order : t -> IntInf.int

  (* `torsionSubgroup g` returns the finite torsion subgroup of `g`.

     Equivalents: Magma `TorsionSubgroup`. *)
  val torsionSubgroup : t -> t

  (* `directSum (g1, g2)` returns the canonical direct sum `g1 (+) g2`. *)
  val directSum : t * t -> t

  (* ---- Element arithmetic ---- *)

  (* `zero g` returns the identity element of `g`. *)
  val zero : t -> elt

  (* `fromCoords (g, coords)` reduces generator coordinate vector `coords` into canonical form in `g`.

     Raises: `MathError.Error` with `DimensionMismatch` if length differs from `freeRank + length invariants`. *)
  val fromCoords : t * IntInf.int vector -> elt

  (* `toCoords x` returns canonical coordinate vector of `x`. *)
  val toCoords : elt -> IntInf.int vector

  (* `add (g, a, b)` computes `a + b` in `g`. *)
  val add : t * elt * elt -> elt

  (* `sub (g, a, b)` computes `a - b` in `g`. *)
  val sub : t * elt * elt -> elt

  (* `neg (g, a)` computes `-a` in `g`. *)
  val neg : t * elt -> elt

  (* `scale (g, k, a)` computes `k * a` in `g`. *)
  val scale : t * IntInf.int * elt -> elt

  (* `elemOrderOpt (g, a)` returns `SOME ord` if `a` has finite order, or `NONE` if infinite order. *)
  val elemOrderOpt : t * elt -> IntInf.int option

  (* `groupCtx g` exposes `g` as a first-class additive `RingCtx.group_ctx`. *)
  val groupCtx : t -> elt RingCtx.group_ctx

  (* ---- Subgroups, quotients, and homomorphisms ---- *)

  (* `subgroup (g, gens)` computes the subgroup generated by `gens` with canonical inclusion homomorphism. *)
  val subgroup : t * elt list -> {sub : t, inclusion : (elt, elt) MathMap.hom}

  (* `quotient (g, gens)` computes `g / <gens>` with canonical quotient homomorphism. *)
  val quotient : t * elt list -> {quot : t, projection : (elt, elt) MathMap.hom}

  (* `homFromImages (src, dst, genImages)` validates and constructs a group homomorphism from images of canonical generators.

     Raises: `MathError.Error` with `Domain` if the torsion relations are not preserved. *)
  val homFromImages : t * t * elt list -> (elt, elt) MathMap.hom

  (* `subgroupList {bound, exactIndex} g` enumerates all finite-index subgroups of finite `g` of index `<= bound` (or exact index when `exactIndex = true`).

     Raises: `MathError.Error` with `Domain` if `g` is infinite.

     Equivalents: Magma `Subgroups`; PARI/GP `subgrouplist`. *)
  val subgroupList : {bound : IntInf.int option, exactIndex : bool} -> t -> subgroup list

  (* ---- Character group operations (finite groups) ---- *)

  (* `charMul (g, c1, c2)` multiplies characters `c1` and `c2` in the dual group `g^`.

     Equivalents: PARI/GP `charmul`. *)
  val charMul : t * char_elem * char_elem -> char_elem

  (* `charDiv (g, c1, c2)` computes `c1 * c2^-1` in `g^`.

     Equivalents: PARI/GP `chardiv`. *)
  val charDiv : t * char_elem * char_elem -> char_elem

  (* `charConj (g, c)` returns the complex-conjugate (inverse) character `c^-1`.

     Equivalents: PARI/GP `charconj`. *)
  val charConj : t * char_elem -> char_elem

  (* `charPow (g, c, k)` raises character `c` to signed integer power `k`.

     Equivalents: PARI/GP `charpow`. *)
  val charPow : t * char_elem * IntInf.int -> char_elem

  (* `charOrder (g, c)` returns the exact multiplicative order of character `c`.

     Equivalents: PARI/GP `charorder`. *)
  val charOrder : t * char_elem -> IntInf.int

  (* `charKer (g, c)` returns the row-HNF subgroup `ker(c) <= g`.

     Equivalents: PARI/GP `charker`. *)
  val charKer : t * char_elem -> subgroup

  (* `charEvalRational (g, c, x)` returns `r in Q/Z` such that `c(x) = exp(2*pi*i*r)`.

     Equivalents: PARI/GP `chareval`. *)
  val charEvalRational : t * char_elem * IntInf.int list -> Rational.t

  (* `charGalois (g, c)` returns the Galois-conjugacy orbit of character `c`.

     Equivalents: PARI/GP `chargalois`. *)
  val charGalois : t * char_elem -> char_elem list
end
```

#### `lib/math/algebra/finite_field_sig.sml`

```sml
(* Arbitrary finite fields `F_{p^n}` with canonical Conway-polynomial default
   construction (Magma/GAP compatible subfield embedding lattice), pure lookup
   hook for external Conway tables, sparse irreducible option, Frobenius,
   discrete logarithms, subfield embeddings, extensions, and `FiniteFieldCtx`
   adapters.

   Area: Mathematics

   Equivalents: Magma `GF`, `FiniteField`, `ConwayPolynomial`, `Embed`,
   `PrimitiveElement`, `Frobenius`, `Log`; PARI/GP `ffinit`, `ffgen`,
   `ffprimroot`, `fforder`, `fflog`, `fffrobenius`, `ffnbirred`, `ffmap`,
   `ffcompomap`, `ffinvmap`, `ffembed`, `ffextend`, `ffmaprel`; FLINT
   `fq_default`; SageMath `GF`. *)
signature FINITE_FIELD_MOD =
sig
  (* ---- Types ---- *)

  (* Handle for a finite field `F_{p^n} = F_p[t]/(P(t))`. *)
  type field

  (* Element of a finite field `F_{p^n}`. *)
  eqtype elt

  (* Field homomorphism `sigma : F_{p^m} -> F_{p^n}` (`m | n`). *)
  type morphism

  (* Pure lookup hook supplying ascending coefficients of the Conway polynomial `C_{p,n}(t)`. *)
  type conway_hook = IntInf.int * int -> IntInf.int vector option

  (* ---- Construction and inspection ---- *)

  (* `init (p, n)` constructs `F_{p^n}` using the built-in Conway polynomial when tabulated, falling back to a deterministic monic irreducible over `F_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `n < 1`.

     Equivalents: Magma `GF(p, n)`, `FiniteField(p, n)`; FLINT `fq_ctx_init`; SageMath `GF(p^n)`. *)
  val init : IntInf.int * int -> field

  (* `initWithHook hook (p, n)` consults `hook (p, n)` for a Conway polynomial before falling back to built-in tables or deterministic construction.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `NotIrreducible`. *)
  val initWithHook : conway_hook -> IntInf.int * int -> field

  (* `initSparse (p, n)` constructs `F_{p^n}` using a deterministic sparse monic irreducible polynomial over `F_p` (PARI `ffinit` convention).

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `n < 1`.

     Equivalents: PARI/GP `ffinit`. *)
  val initSparse : IntInf.int * int -> field

  (* `fromPoly (p, coeffs)` constructs `F_p[t]/(P)` from ascending `F_p` coefficients `coeffs` of monic irreducible `P`.

     Raises: `MathError.Error` with `NotPrime` or `NotIrreducible` if invalid.

     Equivalents: Magma `ext<GF(p) | P>`; PARI/GP `ffgen(T)`. *)
  val fromPoly : IntInf.int * IntInf.int vector -> field

  (* `isConway f` returns `true` iff the defining polynomial of `f` is certified to be the Conway polynomial `C_{p,n}`.

     Equivalents: Magma `ExistsConwayPolynomial`. *)
  val isConway : field -> bool

  (* `prime f` returns the prime characteristic `p` of `f`. *)
  val prime : field -> IntInf.int

  (* `degree f` returns the extension degree `n = [f : F_p]`. *)
  val degree : field -> int

  (* `order f` returns the cardinality `q = p^n`. *)
  val order : field -> IntInf.int

  (* `modulusPoly f` returns the defining monic irreducible polynomial coefficients over `F_p` (ascending). *)
  val modulusPoly : field -> IntInf.int vector

  (* `gen f` returns the canonical generator `t mod P(t)` of `f`.

     Equivalents: Magma `Generator`; PARI/GP `ffgen`. *)
  val gen : field -> elt

  (* `nbIrred (p, n)` returns the exact number of monic irreducible polynomials of degree `n` over `F_p`.

     Equivalents: PARI/GP `ffnbirred`. *)
  val nbIrred : IntInf.int * int -> IntInf.int

  (* ---- Element conversions and arithmetic ---- *)

  (* `zero f` returns `0` in `f`. *)
  val zero : field -> elt

  (* `one f` returns `1` in `f`. *)
  val one : field -> elt

  (* `ofInt (f, k)` embeds integer `k` into `f`. *)
  val ofInt : field * IntInf.int -> elt

  (* `fromCoeffs (f, cs)` creates an element from ascending `F_p` coefficients reduced modulo `modulusPoly f`. *)
  val fromCoeffs : field * IntInf.int vector -> elt

  (* `toCoeffs (f, x)` returns the canonical ascending `F_p` coefficient vector of length `<= degree f`. *)
  val toCoeffs : field * elt -> IntInf.int vector

  (* `isZero x` tests whether `x = 0`. *)
  val isZero : elt -> bool

  (* `add (f, a, b)` computes `a + b` in `f`. *)
  val add : field * elt * elt -> elt

  (* `sub (f, a, b)` computes `a - b` in `f`. *)
  val sub : field * elt * elt -> elt

  (* `neg (f, a)` computes `-a` in `f`. *)
  val neg : field * elt -> elt

  (* `mul (f, a, b)` computes `a * b` in `f`. *)
  val mul : field * elt * elt -> elt

  (* `inv (f, a)` computes `a^-1` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : field * elt -> elt

  (* `divF (f, a, b)` computes `a / b` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : field * elt * elt -> elt

  (* `pow (f, a, e)` computes `a^e` in `f` for any integer `e`. *)
  val pow : field * elt * IntInf.int -> elt

  (* ---- Frobenius, multiplicative group, and discrete logarithm ---- *)

  (* `frobenius (f, x, k)` computes `x^(p^k)` for integer `k` (supporting negative `k` mod `degree f`).

     Equivalents: Magma `Frobenius`; PARI/GP `fffrobenius`; FLINT `fq_frobenius`. *)
  val frobenius : field * elt * int -> elt

  (* `trace (f, x)` returns the absolute trace `Tr_{F_q/F_p}(x)` in `[0, p)`. *)
  val trace : field * elt -> IntInf.int

  (* `norm (f, x)` returns the absolute norm `N_{F_q/F_p}(x)` in `[0, p)`. *)
  val norm : field * elt -> IntInf.int

  (* `minPoly (f, x)` returns the monic minimal polynomial of `x` over `F_p` (ascending coefficients). *)
  val minPoly : field * elt -> IntInf.int vector

  (* `charPoly (f, x)` returns the monic characteristic polynomial of `x` over `F_p` (ascending coefficients). *)
  val charPoly : field * elt -> IntInf.int vector

  (* `primRoot f` returns a multiplicative generator of `F_q^*` along with the factorization of `q - 1`.

     Equivalents: Magma `PrimitiveElement`; PARI/GP `ffprimroot`. *)
  val primRoot : field -> {gen : elt, groupOrderFactors : (IntInf.int * int) list}

  (* `elemOrder (f, x, orderOpt)` computes the exact multiplicative order of nonzero `x` in `F_q^*`.

     Raises: `MathError.Error` with `Domain` if `isZero x`.

     Equivalents: Magma `Order`; PARI/GP `fforder`. *)
  val elemOrder : field * elt * (IntInf.int * int) list option -> IntInf.int

  (* `dlog (f, x, base, baseOrderOpt)` computes the discrete logarithm `e >= 0` such that `base^e = x`, or `NONE` if no solution exists.

     Equivalents: Magma `Log`; PARI/GP `fflog`. *)
  val dlog : field * elt * elt * (IntInf.int * int) list option -> IntInf.int option

  (* `sqrtOpt (f, x)` returns `SOME r` with `r^2 = x` in `f`, or `NONE` if `x` is a non-square. *)
  val sqrtOpt : field * elt -> elt option

  (* `toString (f, varName, x)` formats `x` as a polynomial in `varName`. *)
  val toString : field * string * elt -> string

  (* ---- Field morphisms, embeddings, and extensions ---- *)

  (* `embed (src, dst)` constructs a canonical embedding `src -> dst` (respecting the Conway compatibility lattice `gen_src |-> gen_dst^((q_dst-1)/(q_src-1))` whenever both are Conway) whenever `prime src = prime dst` and `degree src | degree dst`.

     Raises: `MathError.Error` with `Domain` if no embedding exists.

     Equivalents: Magma `Embed`; PARI/GP `ffembed`. *)
  val embed : field * field -> morphism

  (* `extend (base, relPoly)` constructs an extension `L/base` defined by irreducible `relPoly` over `base`, returning `(L, embedding)`.

     Raises: `MathError.Error` with `NotIrreducible` if `relPoly` is reducible over `base`.

     Equivalents: Magma `ext<base | relPoly>`; PARI/GP `ffextend`. *)
  val extend : field * elt vector -> field * morphism

  (* `applyMap (m, x)` evaluates morphism `m` at `x`.

     Equivalents: PARI/GP `ffmap`. *)
  val applyMap : morphism * elt -> elt

  (* `compoMap (m1, m2)` returns the composite morphism `m1 o m2`.

     Raises: `MathError.Error` with `RingMismatch` if codomain of `m2` differs from domain of `m1`.

     Equivalents: PARI/GP `ffcompomap`. *)
  val compoMap : morphism * morphism -> morphism

  (* `invMap m` returns the partial inverse (or full inverse for isomorphisms) of `m`.

     Equivalents: PARI/GP `ffinvmap`. *)
  val invMap : morphism -> morphism

  (* `mapRel (m, relPoly)` computes the relative polynomial of `codomain m` over `image m` or expresses elements via `m`.

     Equivalents: PARI/GP `ffmaprel`. *)
  val mapRel : morphism * elt vector -> elt vector

  (* `toMathHom m` lifts finite-field morphism `m` into a first-class `MathMap.hom`. *)
  val toMathHom : morphism -> (elt, elt) MathMap.hom

  (* ---- Runtime algebraic contexts ---- *)

  (* `fieldCtx f` exposes `f` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : field -> elt RingCtx.field_ctx

  (* `finiteFieldCtx f` exposes `f` as a first-class `RingCtx.finite_field_ctx`. *)
  val finiteFieldCtx : field -> elt RingCtx.finite_field_ctx
end
```

#### `lib/math/algebra/galois_ring_sig.sml`

```sml
(* Finite Galois rings `GR(p^k, r) = (Z/p^k Z)[t]/(f(t))` where `f` is monic
   of degree `r` and irreducible modulo `p`, including Teichmuller lifts,
   Frobenius automorphisms, trace/norm, and residue-field reduction.

   Area: Mathematics

   Equivalents: Magma `GaloisRing`, `TeichmullerSystem`, `FrobeniusImage`,
   `ResidueField`; SageMath `GaloisRing`. *)
signature GALOIS_RING =
sig
  (* ---- Types ---- *)

  (* Handle for Galois ring `GR(p^k, r)`. *)
  type ring

  (* Element of `GR(p^k, r)`. *)
  eqtype elt

  (* ---- Construction and inspection ---- *)

  (* `init (p, k, r)` constructs `GR(p^k, r)` using a canonical lift of the Conway/irreducible polynomial of degree `r` over `F_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `k < 1` or `r < 1`.

     Equivalents: Magma `GaloisRing(p, k, r)`. *)
  val init : IntInf.int * int * int -> ring

  (* `fromPoly (p, k, coeffs)` constructs `(Z/p^k Z)[t]/(f)` from monic ascending `coeffs` irreducible modulo `p`.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, or `Domain`. *)
  val fromPoly : IntInf.int * int * IntInf.int vector -> ring

  (* `prime r` returns the prime `p`. *)
  val prime : ring -> IntInf.int

  (* `precision r` returns the exponent `k` (`characteristic = p^k`). *)
  val precision : ring -> int

  (* `degree r` returns the extension degree `r`. *)
  val degree : ring -> int

  (* `order r` returns the cardinality `p^(k*r)`. *)
  val order : ring -> IntInf.int

  (* `modulusPoly r` returns the defining monic polynomial coefficients modulo `p^k` (ascending). *)
  val modulusPoly : ring -> IntInf.int vector

  (* `residueField r` returns the residue finite field `GR(p^k, r) / (p) = F_{p^r}`. *)
  val residueField : ring -> FiniteField.field

  (* ---- Element arithmetic and structure ---- *)

  (* `zero r` returns `0` in `r`. *)
  val zero : ring -> elt

  (* `one r` returns `1` in `r`. *)
  val one : ring -> elt

  (* `gen r` returns the canonical generator `t mod f(t)`. *)
  val gen : ring -> elt

  (* `ofInt (r, n)` embeds integer `n` into `r`. *)
  val ofInt : ring * IntInf.int -> elt

  (* `fromCoeffs (r, cs)` creates an element from ascending integer coefficients reduced modulo `(p^k, f)`. *)
  val fromCoeffs : ring * IntInf.int vector -> elt

  (* `toCoeffs (r, x)` extracts canonical ascending coefficients in `[0, p^k)`. *)
  val toCoeffs : ring * elt -> IntInf.int vector

  (* `isZero x` tests whether `x = 0`. *)
  val isZero : elt -> bool

  (* `isUnit (r, x)` tests whether `x` is invertible in `r` (nonzero modulo `p`). *)
  val isUnit : ring * elt -> bool

  (* `valuation (r, x)` returns `SOME v` (`0 <= v < k`) with `p^v || x`, or `NONE` if `isZero x`. *)
  val valuation : ring * elt -> int option

  (* `add (r, a, b)` computes `a + b` in `r`. *)
  val add : ring * elt * elt -> elt

  (* `sub (r, a, b)` computes `a - b` in `r`. *)
  val sub : ring * elt * elt -> elt

  (* `neg (r, a)` computes `-a` in `r`. *)
  val neg : ring * elt -> elt

  (* `mul (r, a, b)` computes `a * b` in `r`. *)
  val mul : ring * elt * elt -> elt

  (* `invOpt (r, a)` returns `SOME (a^-1)` if `a` is a unit, else `NONE`. *)
  val invOpt : ring * elt -> elt option

  (* `pow (r, a, n)` computes `a^n` (`n < 0` requires unit `a`).

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `a` is not a unit. *)
  val pow : ring * elt * IntInf.int -> elt

  (* `reduceToResidue (r, x)` projects `x` to `residueField r`. *)
  val reduceToResidue : ring * elt -> FiniteField.elt

  (* `teichmullerLift (r, y)` lifts `y in F_{p^r}` to the unique `(p^r - 1)`-th root of unity (or `0`) in `r`.

     Equivalents: Magma `TeichmullerSystem`. *)
  val teichmullerLift : ring * FiniteField.elt -> elt

  (* `frobenius (r, x, e)` applies the `e`-th power of the Frobenius automorphism of `GR(p^k, r)` over `Z/p^k Z`.

     Equivalents: Magma `FrobeniusImage`. *)
  val frobenius : ring * elt * int -> elt

  (* `trace (r, x)` returns `Tr_{GR(p^k,r)/(Z/p^k Z)}(x)` as an integer in `[0, p^k)`. *)
  val trace : ring * elt -> IntInf.int

  (* `norm (r, x)` returns `N_{GR(p^k,r)/(Z/p^k Z)}(x)` as an integer in `[0, p^k)`. *)
  val norm : ring * elt -> IntInf.int

  (* `toString (r, varName, x)` renders `x` as a canonical polynomial string in `varName`. *)
  val toString : ring * string * elt -> string

  (* `ringCtx r` exposes `r` as a first-class commutative `RingCtx.ring_ctx`. *)
  val ringCtx : ring -> elt RingCtx.ring_ctx
end
```

#### `lib/math/algebra/alg_closure_sig.sml`

```sml
(* Constructive algebraic closure `Kbar` of an exact field `K` using immutable
   D5 / Steel lazy triangular splitting systems with zero hidden mutable state.

   All operations that may discover zero-divisors or adjoin new algebraic roots
   thread the updated immutable closure state `'k closure` explicitly.

   Area: Mathematics

   Equivalents: Magma `AlgebraicClosure`, `Roots`, `Simplify`, `Prune`,
   `MinimalPolynomial`, `Conjugates`; SageMath `QQbar`. *)
signature ALG_CLOSURE =
sig
  (* ---- Types ---- *)

  (* Immutable algebraic closure state over base field elements `'k`. *)
  type 'k closure

  (* Element of an algebraic closure represented modulo the active triangular ideal. *)
  type 'k elt

  (* Outcome of an operation that may split a reducible modulus into factor branches. *)
  datatype ('k, 'a) split_result =
      Resolved of 'k closure * 'a               (* Unique canonical result in updated closure. *)
    | Split of ('k closure * 'a) list           (* Reducible modulus split into disjoint branches. *)

  (* ---- Construction and root adjunction ---- *)

  (* `init (bdg, baseCtx)` initializes an empty algebraic closure over exact field `baseCtx` guarded by `bdg`.

     Equivalents: Magma `AlgebraicClosure(K)`. *)
  val init : MathBudget.t * 'k RingCtx.field_ctx -> 'k closure

  (* `baseField ac` returns the underlying base `RingCtx.field_ctx`. *)
  val baseField : 'k closure -> 'k RingCtx.field_ctx

  (* `numVars ac` returns the number of adjoined algebraic generators in `ac`. *)
  val numVars : 'k closure -> int

  (* `fromBase (ac, c)` embeds base field element `c` into `ac`. *)
  val fromBase : 'k closure * 'k -> 'k elt

  (* `zero ac` returns `0` in `ac`. *)
  val zero : 'k closure -> 'k elt

  (* `one ac` returns `1` in `ac`. *)
  val one : 'k closure -> 'k elt

  (* `adjoinRoot (ac, poly)` adjoins a formal root `alpha` of non-constant monic `poly` (ascending coefficients over `ac`).

     Raises: `MathError.Error` with `Domain` or `Budget` if `poly` is constant or exceeds budget. *)
  val adjoinRoot : 'k closure * 'k elt vector -> 'k closure * 'k elt

  (* `roots (ac, poly)` splits `poly` completely over `ac`, returning `(ac', [(root, multiplicity)])`.

     Equivalents: Magma `Roots` over `FldAC`. *)
  val roots : 'k closure * 'k elt vector -> 'k closure * ('k elt * int) list

  (* ---- Arithmetic, simplification, and exact predicates ---- *)

  (* `add (ac, a, b)` computes `a + b` modulo the triangular basis of `ac`. *)
  val add : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `sub (ac, a, b)` computes `a - b` modulo the triangular basis of `ac`. *)
  val sub : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `neg (ac, a)` computes `-a` in `ac`. *)
  val neg : 'k closure * 'k elt -> 'k elt

  (* `mul (ac, a, b)` computes `a * b` modulo the triangular basis of `ac`. *)
  val mul : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `isZero (ac, a)` decides exact zero-equivalence of `a` (triggering lazy D5 simplification when needed). *)
  val isZero : 'k closure * 'k elt -> 'k closure * bool

  (* `equal (ac, a, b)` decides exact equality `a = b` in `ac`. *)
  val equal : 'k closure * 'k elt * 'k elt -> 'k closure * bool

  (* `inv (ac, a)` computes `a^-1` in `ac` (simplifying/splitting if `a` shares a factor with a defining modulus).

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val inv : 'k closure * 'k elt -> ('k, 'k elt) split_result

  (* `simplify ac` reduces the active triangular ideal to an irreducible absolute-field basis.

     Equivalents: Magma `Simplify`. *)
  val simplify : 'k closure -> 'k closure

  (* `prune ac` eliminates unused algebraic generators from `ac`.

     Equivalents: Magma `Prune`. *)
  val prune : 'k closure -> 'k closure

  (* `minPoly (ac, a)` computes the monic minimal polynomial of `a` over `baseField ac` (ascending coefficients).

     Equivalents: Magma `MinimalPolynomial`. *)
  val minPoly : 'k closure * 'k elt -> 'k closure * 'k vector

  (* `absDegree (ac, a)` returns the degree `[K(a) : K]`.

     Equivalents: Magma `AbsoluteDegree`. *)
  val absDegree : 'k closure * 'k elt -> 'k closure * int

  (* `conjugates (ac, a)` returns all Galois conjugates of `a` over `baseField ac` inside an updated closure.

     Equivalents: Magma `Conjugates`. *)
  val conjugates : 'k closure * 'k elt -> 'k closure * 'k elt list

  (* `toString (ac, a)` formats `a` in canonical ASCII notation. *)
  val toString : 'k closure * 'k elt -> string
end
```

#### `lib/math/algebra/val_ring_sig.sml`

```sml
(* Discrete valuation rings `Z_(p)` (localization of `Z` at prime `p`) and
   `K[t]_(f)` / `K[t]_(oo)` (localizations of univariate rational function
   fields), supporting exact valuations, uniformizers, Euclidean arithmetic,
   and `EuclideanCtx` adapters.

   Area: Mathematics

   Equivalents: Magma `ValuationRing`, `Valuation`, `UniformizingElement`,
   `EuclideanNorm`. *)
signature VAL_RING =
sig
  (* ---- Types ---- *)

  (* Discrete valuation ring over `Q` at finite prime `p`. *)
  type rat_vr

  (* Element of `Z_(p)` (exact rational with `v_p(x) >= 0`). *)
  eqtype rat_elt

  (* Discrete valuation ring of `K(t)` at irreducible `f(t)` or at infinity (`1/t`). *)
  type 'k fun_vr

  (* Element of a function-field valuation ring (numerator, denominator pair in lowest terms with `v >= 0`). *)
  type 'k fun_elt = 'k vector * 'k vector

  (* ---- Rational valuation rings `Z_(p)` ---- *)

  (* `ratInit p` constructs the localization `Z_(p) = {a/b in Q : p does not divide b}`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma `ValuationRing(Rationals(), p)`. *)
  val ratInit : IntInf.int -> rat_vr

  (* `ratPrime vr` returns the defining prime `p`. *)
  val ratPrime : rat_vr -> IntInf.int

  (* `ratUniformizer vr` returns the uniformizer `p` in `Z_(p)`. *)
  val ratUniformizer : rat_vr -> rat_elt

  (* `ratEmbed (vr, q)` embeds `q in Q` into `Z_(p)` if `v_p(q) >= 0`.

     Raises: `MathError.Error` with `Domain` if `v_p(q) < 0`. *)
  val ratEmbed : rat_vr * Rational.t -> rat_elt

  (* `ratToRational x` returns the underlying exact rational of `x`. *)
  val ratToRational : rat_elt -> Rational.t

  (* `ratValuation (vr, x)` returns `SOME v` (`v >= 0`) for nonzero `x`, or `NONE` for `0`. *)
  val ratValuation : rat_vr * rat_elt -> int option

  (* `ratDivRem (vr, a, b)` computes Euclidean `(q, r)` in `Z_(p)` with `a = q*b + r` and `r = 0` or `v_p(r) < v_p(b)`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`. *)
  val ratDivRem : rat_vr * rat_elt * rat_elt -> rat_elt * rat_elt

  (* `ratEuclideanCtx vr` exposes `Z_(p)` as a first-class `RingCtx.euclidean_ctx`. *)
  val ratEuclideanCtx : rat_vr -> rat_elt RingCtx.euclidean_ctx

  (* ---- Function-field valuation rings `K[t]_(f)` and `K[t]_(oo)` ---- *)

  (* `funInitAtPoly (kCtx, irredPoly)` constructs `K[t]_(irredPoly)`.

     Raises: `MathError.Error` with `NotIrreducible` if `irredPoly` is not irreducible over `kCtx`.

     Equivalents: Magma `ValuationRing(K(t), f)`. *)
  val funInitAtPoly : 'k RingCtx.field_ctx * 'k vector -> 'k fun_vr

  (* `funInitAtInf kCtx` constructs the valuation ring at infinity `{f/g in K(t) : deg f <= deg g}`.

     Equivalents: Magma `ValuationRing(K(t))`. *)
  val funInitAtInf : 'k RingCtx.field_ctx -> 'k fun_vr

  (* `funUniformizer vr` returns the canonical uniformizer of `vr` (`f` or `1/t`). *)
  val funUniformizer : 'k fun_vr -> 'k fun_elt

  (* `funValuation (vr, x)` returns `SOME v` (`v >= 0`) for nonzero `x`, or `NONE` for `0`. *)
  val funValuation : 'k fun_vr * 'k fun_elt -> int option

  (* `funEuclideanCtx vr` exposes `vr` as a first-class `RingCtx.euclidean_ctx`. *)
  val funEuclideanCtx : 'k fun_vr -> 'k fun_elt RingCtx.euclidean_ctx
end
```

#### `lib/math/algebra/near_field_sig.sml`

```sml
(* Finite right nearfields: Dickson nearfields `DN(q, v)` for all valid
   Dickson pairs `(q, v)` and all seven exceptional Zassenhaus nearfields of
   orders `5^2, 7^2, 11^2, 11^2, 23^2, 29^2, 59^2`.

   Area: Mathematics

   Equivalents: Magma `DicksonNearfield`, `ZassenhausNearfield`,
   `IsDicksonPair`, `DicksonPairs`, `Kernel`, `PrimeField`. *)
signature NEAR_FIELD_MOD =
sig
  (* ---- Types ---- *)

  (* Finite right nearfield (Dickson or exceptional Zassenhaus). *)
  type t

  (* Element of a finite nearfield. *)
  eqtype elt

  (* ---- Construction and inspection ---- *)

  (* `isDicksonPair (q, v)` tests whether `(q, v)` satisfies Dickson's nearfield pair condition.

     Equivalents: Magma `IsDicksonPair`. *)
  val isDicksonPair : IntInf.int * int -> bool

  (* `dickson (q, v)` constructs the Dickson nearfield of order `q^v` from valid Dickson pair `(q, v)`.

     Raises: `MathError.Error` with `Domain` if `(q, v)` is not a valid Dickson pair.

     Equivalents: Magma `DicksonNearfield`. *)
  val dickson : IntInf.int * int -> t

  (* `zassenhaus idx` constructs the `idx`-th exceptional Zassenhaus nearfield (`1 <= idx <= 7`).

     Raises: `MathError.Error` with `Domain` if `idx` is outside `1..7`.

     Equivalents: Magma `ZassenhausNearfield`. *)
  val zassenhaus : int -> t

  (* `order nf` returns the cardinality `|nf|`. *)
  val order : t -> IntInf.int

  (* `characteristic nf` returns the prime characteristic `p` of the additive group. *)
  val characteristic : t -> IntInf.int

  (* `kernelField nf` returns the distributive kernel finite field `K(nf) = {k : k*(a+b) = k*a + k*b}`.

     Equivalents: Magma `Kernel`. *)
  val kernelField : t -> FiniteField.field

  (* `isField nf` returns `true` iff multiplication is also left-distributive. *)
  val isField : t -> bool

  (* ---- Element arithmetic ---- *)

  (* `zero nf` returns additive identity `0`. *)
  val zero : t -> elt

  (* `one nf` returns multiplicative identity `1`. *)
  val one : t -> elt

  (* `elements nf` enumerates all elements of small nearfield `nf` under `MathBudget.default`. *)
  val elements : t -> elt list

  (* `add (nf, a, b)` computes `a + b`. *)
  val add : t * elt * elt -> elt

  (* `sub (nf, a, b)` computes `a - b`. *)
  val sub : t * elt * elt -> elt

  (* `neg (nf, a)` computes `-a`. *)
  val neg : t * elt -> elt

  (* `mul (nf, a, b)` computes the nearfield right-distributive product `a * b`. *)
  val mul : t * elt * elt -> elt

  (* `inv (nf, a)` returns `a^-1` for nonzero `a`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val inv : t * elt -> elt

  (* `multGroupCtx nf` exposes the nonzero multiplicative group of `nf` under multiplication as a `RingCtx.group_ctx`. *)
  val multGroupCtx : t -> elt RingCtx.group_ctx

  (* `toString (nf, x)` renders `x` in canonical ASCII notation. *)
  val toString : t * elt -> string
end
```

### Group B: `lib/math/linalg` Global Magma/GAP Convention Refactor (4 signature files)

#### `lib/math/linalg/int_mat_sig.sml`

```sml
(* Exact dense integer linear algebra over `Z` following Rune's global Magma/GAP
   row-vector convention: row Hermite Normal Form (`T * A = H`), ascending
   Smith Normal Form (`d_1 | d_2 | ... | d_k`), left integer kernel
   (`{v in Z^m : v * A = 0}`), row space, Bareiss/modular determinant,
   permanent, characteristic/minimal polynomials, Kronecker/direct-sum/Pfaffian,
   and explicit column-oriented helpers for PARI compatibility.

   Area: Mathematics

   Equivalents: Magma `HermiteForm`, `SmithForm`, `ElementaryDivisors`,
   `Kernel`, `NullspaceMatrix`, `Determinant`, `Pfaffian`, `KroneckerProduct`;
   PARI/GP `Mat`, `matdet`, `mathnf`, `matsnf`, `matkerint`, `matrixqz`;
   FLINT `fmpz_mat.h`; SageMath `MatrixSpace(ZZ)`. *)
signature INT_MAT =
sig
  (* Immutable exact `m`-by-`n` integer matrix stored row-major (0-based indexing). *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `fromRows rows` builds a validated rectangular integer matrix (enforcing `MathBudget.default`).

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows or `Budget` if oversized. *)
  val fromRows : IntInf.int vector vector -> t

  (* `fromCols cols` builds a matrix whose columns are `cols`. *)
  val fromCols : IntInf.int vector vector -> t

  (* `tabulate (r, c, f)` builds an `r`-by-`c` matrix with entry `(i, j)` equal to `f (i, j)`. *)
  val tabulate : int * int * (int * int -> IntInf.int) -> t

  (* `zero (r, c)` returns the `r`-by-`c` zero matrix. *)
  val zero : int * int -> t

  (* `identity n` returns the `n`-by-`n` identity matrix.

     Equivalents: Magma `IdentityMatrix`; PARI/GP `matid`. *)
  val identity : int -> t

  (* `diagonal ds` builds a square diagonal matrix from `ds`.

     Equivalents: Magma `DiagonalMatrix`; PARI/GP `matdiagonal`. *)
  val diagonal : IntInf.int vector -> t

  (* `pascal (n, qOpt)` returns the `(n+1)`-by-`(n+1)` Pascal triangle matrix (with `q`-binomial entries when `SOME q`).

     Equivalents: PARI/GP `matpascal`. *)
  val pascal : int * IntInf.int option -> t

  (* `companion p` returns the companion matrix of monic integer polynomial `p`.

     Equivalents: Magma `CompanionMatrix`; PARI/GP `matcompanion`. *)
  val companion : IntPoly.t -> t

  (* `rows m` returns the row count of `m`. *)
  val rows : t -> int

  (* `cols m` returns the column count of `m`. *)
  val cols : t -> int

  (* `size m` returns `(rows m, cols m)`.

     Equivalents: PARI/GP `matsize`. *)
  val size : t -> int * int

  (* `sub (m, i, j)` returns entry `(i, j)` (0-indexed). *)
  val sub : t * int * int -> IntInf.int

  (* `toRows m` extracts the row vectors of `m`. *)
  val toRows : t -> IntInf.int vector vector

  (* `toCols m` extracts the column vectors of `m`. *)
  val toCols : t -> IntInf.int vector vector

  (* `isDiagonal m` returns `true` iff `m` is square and all off-diagonal entries are zero.

     Equivalents: Magma `IsDiagonal`; PARI/GP `matisdiagonal`. *)
  val isDiagonal : t -> bool

  (* ---- Basic arithmetic and block assembly ---- *)

  (* `transpose m` returns `m^T`.

     Equivalents: Magma `Transpose`; PARI/GP `mattranspose`. *)
  val transpose : t -> t

  (* `concatBlocks blocks` assembles a block matrix from a 2D grid of matrices.

     Equivalents: Magma `BlockMatrix`; PARI/GP `matconcat`. *)
  val concatBlocks : t vector vector -> t

  (* `directSum mats` forms the block-diagonal direct sum of `mats`.

     Equivalents: Magma `DiagonalJoin`. *)
  val directSum : t list -> t

  (* `kronecker (a, b)` computes the Kronecker tensor product `a (x) b`.

     Equivalents: Magma `KroneckerProduct`. *)
  val kronecker : t * t -> t

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : IntInf.int * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `mulDiag (a, diagVec)` multiplies `a * diag(diagVec)`.

     Equivalents: PARI/GP `matmuldiagonal`. *)
  val mulDiag : t * IntInf.int vector -> t

  (* `mulToDiag (a, b)` computes the diagonal vector of `a * b` in `O(m*n)`.

     Equivalents: PARI/GP `matmultodiagonal`. *)
  val mulToDiag : t * t -> IntInf.int vector

  (* `pow (a, n)` returns `a^n` for square `a` and `n >= 0`. *)
  val pow : t * IntInf.int -> t

  (* `trace a` returns the trace of square matrix `a`.

     Equivalents: Magma `Trace`; PARI/GP `trace`. *)
  val trace : t -> IntInf.int

  (* ---- Exact determinants, Pfaffian, adjoint, permanent, rank, and polynomials ---- *)

  (* `det a` computes exact `det(a)` via fraction-free Bareiss / CRT modular algorithm.

     Equivalents: Magma `Determinant`; PARI/GP `matdet`; FLINT `fmpz_mat_det`. *)
  val det : t -> IntInf.int

  (* `pfaffian a` computes the exact Pfaffian of skew-symmetric square integer matrix `a`.

     Raises: `MathError.Error` with `Domain` if `a` is not skew-symmetric.

     Equivalents: Magma `Pfaffian`. *)
  val pfaffian : t -> IntInf.int

  (* `detInt a` computes a multiple of the lattice determinant of `a` via Gauss-Bareiss.

     Equivalents: PARI/GP `matdetint`. *)
  val detInt : t -> IntInf.int

  (* `adjoint a` computes the classical adjugate matrix `adj(a)` with `a * adj(a) = det(a) * I`.

     Equivalents: Magma `Adjoint`; PARI/GP `matadjoint`. *)
  val adjoint : t -> t

  (* `permanent a` computes the matrix permanent via Ryser's Gray-code algorithm.

     Equivalents: PARI/GP `matpermanent`. *)
  val permanent : t -> IntInf.int

  (* `rank a` returns the exact rank of `a` over `Q`.

     Equivalents: Magma `Rank`; PARI/GP `matrank`. *)
  val rank : t -> int

  (* `indexRank a` returns `(rowIndices, colIndices)` of a maximal nonsingular submatrix of `a`.

     Equivalents: PARI/GP `matindexrank`. *)
  val indexRank : t -> int vector * int vector

  (* `charPoly a` computes `det(x * I - a)` in `Z[x]`.

     Equivalents: Magma `CharacteristicPolynomial`; PARI/GP `charpoly`; FLINT `fmpz_mat_charpoly`. *)
  val charPoly : t -> IntPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Z[x]`.

     Equivalents: Magma `MinimalPolynomial`; PARI/GP `minpoly`. *)
  val minPoly : t -> IntPoly.t

  (* ---- Row Hermite Normal Form, Ascending Smith Normal Form, Left Kernel, and Saturation ---- *)

  (* `hnf a` computes the canonical upper-triangular row Hermite Normal Form `H` of `a` (`T * a = H`, Magma convention).

     Equivalents: Magma `HermiteForm`; FLINT `fmpz_mat_hnf`. *)
  val hnf : t -> t

  (* `hnfWithTransform a` computes `{h, t}` where `t * a = h`, `t` unimodular, and `h` is in row HNF.

     Equivalents: Magma `HermiteForm`. *)
  val hnfWithTransform : t -> {h : t, t : t}

  (* `hnfMod (a, detMultiple)` computes row HNF of full-rank `a` modulo `detMultiple`. *)
  val hnfMod : t * IntInf.int -> t

  (* `hnfModId (a, d)` computes row HNF of `[a; d * I]` efficiently. *)
  val hnfModId : t * IntInf.int -> t

  (* `colHnf a` computes the column Hermite Normal Form `H` (`a * U = H`, explicit helper for PARI compatibility).

     Equivalents: PARI/GP `mathnf`. *)
  val colHnf : t -> t

  (* `colHnfWithTransform a` returns `{h, u}` with `a * u = h`, `u` unimodular, and `h` in column HNF.

     Equivalents: PARI/GP `mathnf(a, 1)`. *)
  val colHnfWithTransform : t -> {h : t, u : t}

  (* `snf a` returns the canonical ascending Smith diagonal `[d_1, ..., d_k, 0, ...]` with `d_1 | d_2 | ... | d_k` (`d_i > 0`, Magma convention).

     Equivalents: Magma `SmithForm`; FLINT `fmpz_mat_snf`. *)
  val snf : t -> IntInf.int vector

  (* `elementaryDivisors a` returns the strictly positive ascending invariant factors `[d_1, ..., d_k]` (`d_1 | ... | d_k`).

     Equivalents: Magma `ElementaryDivisors`. *)
  val elementaryDivisors : t -> IntInf.int list

  (* `snfWithTransforms a` returns `{u, v, d}` with unimodular `u, v` satisfying `u * a * v = diag(d)` and `d` ascending.

     Equivalents: Magma `SmithForm`. *)
  val snfWithTransforms : t -> {u : t, v : t, d : IntInf.int vector}

  (* `snfRank (d, rankOpt)` computes the rank/structure summary from SNF diagonal `d`.

     Equivalents: PARI/GP `snfrank`. *)
  val snfRank : IntInf.int vector * int option -> int

  (* `kerInt a` computes an LLL-reduced Z-basis (as rows) of the left integer kernel `{v in Z^m : v * a = 0}`.

     Equivalents: Magma `NullspaceMatrix`, `KernelMatrix`. *)
  val kerInt : t -> t

  (* `rightKerInt a` computes an LLL-reduced Z-basis (as columns) of the right integer kernel `{x in Z^n : a * x = 0}` (explicit PARI helper).

     Equivalents: PARI/GP `matkerint`. *)
  val rightKerInt : t -> t

  (* `saturate (a, p)` saturates the row lattice of `a` at prime `p` (`p = 0` saturates all primes; `p = ~1`/`~2` match PARI `matrixqz` modes on rows).

     Equivalents: Magma `Saturation`; PARI/GP `matrixqz`. *)
  val saturate : t * IntInf.int -> t
end
```

#### `lib/math/linalg/rat_mat_sig.sml`

```sml
(* Exact dense rational linear algebra over `Q` following Rune's global Magma/GAP
   row-vector convention: RREF with transform (`transform * A = echelon`), left
   kernel (`{v : v * A = 0}`), row space (`image`), left linear solves
   (`X * A = B`), Jordan/Frobenius/PrimaryRational/Hessenberg normal forms,
   Kronecker/direct-sum/Pfaffian, and explicit right-action helpers.

   Area: Mathematics

   Equivalents: Magma `EchelonForm`, `Kernel`, `Image`, `Solution`,
   `FrobeniusForm`, `JordanForm`, `PrimaryRationalForm`, `Pfaffian`;
   PARI/GP `matsolve`, `matker`, `matimage`, `matfrobenius`, `mathess`;
   FLINT `fmpq_mat.h`; SageMath `MatrixSpace(QQ)`. *)
signature RAT_MAT =
sig
  (* Immutable exact `m`-by-`n` rational matrix stored row-major (0-based indexing). *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `fromRows rows` builds a validated rectangular rational matrix. *)
  val fromRows : Rational.t vector vector -> t

  (* `fromIntMat m` embeds `IntMat.t` into `Q^{r x c}`. *)
  val fromIntMat : IntMat.t -> t

  (* `clearDenom m` returns `(intMat, denom)` with `m = (1/denom) * intMat`, `denom > 0`. *)
  val clearDenom : t -> IntMat.t * IntInf.int

  (* `identity n` returns the `n`-by-`n` rational identity matrix. *)
  val identity : int -> t

  (* `hilbert n` returns the exact `n`-by-`n` Hilbert matrix `H_{i,j} = 1/(i + j + 1)`.

     Equivalents: PARI/GP `mathilbert`; FLINT `fmpq_mat_hilbert_matrix`. *)
  val hilbert : int -> t

  (* `rows m` returns the row count. *)
  val rows : t -> int

  (* `cols m` returns the column count. *)
  val cols : t -> int

  (* `sub (m, i, j)` returns entry `(i, j)`. *)
  val sub : t * int * int -> Rational.t

  (* `toRows m` extracts the rows of `m`. *)
  val toRows : t -> Rational.t vector vector

  (* `transpose m` returns `m^T`. *)
  val transpose : t -> t

  (* `directSum mats` forms the block-diagonal direct sum of `mats`. *)
  val directSum : t list -> t

  (* `kronecker (a, b)` computes the Kronecker tensor product `a (x) b`. *)
  val kronecker : t * t -> t

  (* ---- Exact arithmetic, RREF, and row-vector subspaces ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : Rational.t * t -> t

  (* `det a` computes exact `det(a)` in `Q`. *)
  val det : t -> Rational.t

  (* `pfaffian a` computes the exact Pfaffian of skew-symmetric square rational matrix `a`.

     Raises: `MathError.Error` with `Domain` if `a` is not skew-symmetric. *)
  val pfaffian : t -> Rational.t

  (* `invOpt a` computes exact `a^(-1)` in `Q`, or `NONE` if singular. *)
  val invOpt : t -> t option

  (* `echelonForm a` computes reduced row echelon form `{echelon, transform, pivots, rank}` with `transform * a = echelon`.

     Equivalents: Magma `EchelonForm`. *)
  val echelonForm : t -> {echelon : t, transform : t, pivots : int vector, rank : int}

  (* `solveOpt (a, b)` solves `X * a = b` (Magma left-solution convention) for nonsingular square `a`, or `NONE`.

     Equivalents: Magma `Solution`. *)
  val solveOpt : t * t -> t option

  (* `solveRightOpt (a, b)` solves `a * X = b` for nonsingular square `a`, or `NONE` (explicit PARI helper).

     Equivalents: PARI/GP `matsolve`. *)
  val solveRightOpt : t * t -> t option

  (* `inverseImage (a, b)` finds one `X` with `X * a = b` for arbitrary rectangular `a`, or `NONE` if inconsistent.

     Equivalents: Magma `Solution`. *)
  val inverseImage : t * t -> t option

  (* `ker a` returns a matrix whose rows form a basis of the left kernel `{v : v * a = 0}`.

     Equivalents: Magma `Kernel`, `NullspaceMatrix`. *)
  val ker : t -> t

  (* `rightKer a` returns a matrix whose columns form a basis of the right kernel `{x : a * x = 0}` (explicit PARI helper).

     Equivalents: PARI/GP `matker`. *)
  val rightKer : t -> t

  (* `image a` returns a matrix whose rows form a basis of the row space `im(v |-> v * a)`.

     Equivalents: Magma `Image`, `RowSpace`. *)
  val image : t -> t

  (* `colSpace a` returns a matrix whose columns form a basis of the column space `im(x |-> a * x)` (explicit PARI helper).

     Equivalents: PARI/GP `matimage`. *)
  val colSpace : t -> t

  (* `imageCompl a` returns the pivot-complement indices for a complement of the row space of `a`. *)
  val imageCompl : t -> int vector

  (* `intersect (a, b)` returns a row basis of `rowSpace(a) cap rowSpace(b)`.

     Equivalents: Magma `meet` on subspaces; PARI/GP `matintersect` (on rows). *)
  val intersect : t * t -> t

  (* `supplement a` extends linearly independent rows of `a` to an invertible square matrix. *)
  val supplement : t -> t

  (* `rank a` returns `rank(a)`. *)
  val rank : t -> int

  (* ---- Normal forms ---- *)

  (* `charPoly a` computes `det(x * I - a)` in `Q[x]`. *)
  val charPoly : t -> RatPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Q[x]`. *)
  val minPoly : t -> RatPoly.t

  (* `frobenius a` returns `{form, basis, invariantFactors}` with `basis * a * basis^-1 = form` (rational canonical form).

     Equivalents: Magma `FrobeniusForm`; PARI/GP `matfrobenius`. *)
  val frobenius : t -> {form : t, basis : t, invariantFactors : RatPoly.t list}

  (* `primaryRationalForm a` returns the primary rational (Weierstrass) canonical form `{form, basis, elementaryDivisors}` over `Q`.

     Equivalents: Magma `PrimaryRationalForm`. *)
  val primaryRationalForm : t -> {form : t, basis : t, elementaryDivisors : (RatPoly.t * int) list}

  (* `jordanFormOpt a` returns `SOME {form, basis, blocks}` if all eigenvalues of `a` lie in `Q`, else `NONE`.

     Equivalents: Magma `JordanForm`. *)
  val jordanFormOpt : t -> {form : t, basis : t, blocks : (Rational.t * int) list} option

  (* `hessenberg a` reduces `a` to upper Hessenberg form via exact similarity transforms.

     Equivalents: PARI/GP `mathess`. *)
  val hessenberg : t -> t
end
```

#### `lib/math/linalg/mat_sig.sml`

```sml
(* Generic exact matrices over any static `RING`/`FIELD` (`MATRIX`) or runtime
   `RingCtx`/`EuclideanCtx`/`FieldCtx` (`MAT_CTX`) following Rune's global
   Magma/GAP row-vector convention: RREF with transform, row HNF and ascending
   SNF over any `EuclideanCtx` (`Z`, `K[x]`, DVRs), left kernel, row space,
   Frobenius / PrimaryRational / Jordan canonical forms, Kronecker / Pfaffian,
   and row Howell modular linear algebra over `Z/dZ`.

   Area: Mathematics

   Equivalents: Magma `Matrix`, `EchelonForm`, `HermiteForm`, `SmithForm`,
   `Kernel`, `Image`, `FrobeniusForm`, `PrimaryRationalForm`, `JordanForm`,
   `Pfaffian`, `KroneckerProduct`; PARI/GP `matdetmod`, `matkermod`,
   `matimagemod`, `matinvmod`, `matsolvemod`, `matmodhnf`, `matreduce`;
   FLINT `fmpz_mod_mat.h`, `fq_default_mat.h`. *)

(* Static functor signature for dense matrices over a compile-time `RING`.

   Area: Mathematics *)
signature MATRIX =
sig
  (* Entry ring element type. *)
  type elem

  (* Dense immutable `m`-by-`n` matrix. *)
  type t

  (* `fromRows rows` builds a validated rectangular matrix. *)
  val fromRows : elem vector vector -> t

  (* `identity n` returns the `n`-by-`n` identity matrix. *)
  val identity : int -> t

  (* `rows m` returns the number of rows. *)
  val rows : t -> int

  (* `cols m` returns the number of columns. *)
  val cols : t -> int

  (* `sub (m, i, j)` returns entry `(i, j)`. *)
  val sub : t * int * int -> elem

  (* `transpose m` returns `m^T`. *)
  val transpose : t -> t

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `trace a` returns the trace of square `a`. *)
  val trace : t -> elem
end

(* Runtime-context exact linear algebra over any `RingCtx` / `EuclideanCtx` /
   `FieldCtx` (row-vector convention) and modular linear algebra over `Z/dZ`.

   Area: Mathematics *)
signature MAT_CTX =
sig
  (* Rectangular row-major matrix over `'a` (0-based indexing). *)
  type 'a mat = 'a vector vector

  (* ---- Generic ring operations ---- *)

  (* `add ctx (a, b)` computes `a + b` over `ctx`. *)
  val add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `subMat ctx (a, b)` computes `a - b` over `ctx`. *)
  val subMat : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `mul ctx (a, b)` computes `a * b` over `ctx`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `transpose m` transposes rectangular matrix `m`. *)
  val transpose : 'a mat -> 'a mat

  (* `directSum ctx mats` builds the block-diagonal direct sum of `mats` over `ctx`. *)
  val directSum : 'a RingCtx.ring_ctx -> 'a mat list -> 'a mat

  (* `kronecker ctx (a, b)` computes `a (x) b` over `ctx`. *)
  val kronecker : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `pfaffian ctx a` computes the exact Pfaffian of skew-symmetric square `a` over commutative ring `ctx`.

     Raises: `MathError.Error` with `Domain` if `a` is not skew-symmetric. *)
  val pfaffian : 'a RingCtx.ring_ctx -> 'a mat -> 'a

  (* ---- Generic Euclidean-domain normal forms (unlocks `K[x]`-matrices and PID modules) ---- *)

  (* `hnfEuclidean ctx a` computes row HNF `{h, t}` (`t * a = h`, `t` unimodular) over Euclidean domain `ctx`.

     Equivalents: Magma `HermiteForm` over `K[x]` / Euclidean rings. *)
  val hnfEuclidean : 'a RingCtx.euclidean_ctx -> 'a mat -> {h : 'a mat, t : 'a mat}

  (* `snfEuclidean ctx a` computes ascending Smith Normal Form `{u, v, d}` (`u * a * v = diag(d)`, `d_1 | ... | d_k`) over Euclidean domain `ctx`.

     Equivalents: Magma `SmithForm` over `K[x]` / Euclidean rings. *)
  val snfEuclidean : 'a RingCtx.euclidean_ctx -> 'a mat -> {u : 'a mat, v : 'a mat, d : 'a vector}

  (* ---- Generic field linear algebra (Magma row-vector convention) ---- *)

  (* `det ctx a` computes `det(a)` over field `ctx`. *)
  val det : 'a RingCtx.field_ctx -> 'a mat -> 'a

  (* `rank ctx a` computes `rank(a)` over field `ctx`. *)
  val rank : 'a RingCtx.field_ctx -> 'a mat -> int

  (* `invOpt ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular. *)
  val invOpt : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option

  (* `echelonForm ctx a` computes RREF `{echelon, transform, pivots, rank}` with `transform * a = echelon` over field `ctx`.

     Equivalents: Magma `EchelonForm`. *)
  val echelonForm : 'a RingCtx.field_ctx -> 'a mat -> {echelon : 'a mat, transform : 'a mat, pivots : int vector, rank : int}

  (* `solveOpt ctx (a, b)` solves `X * a = b` over field `ctx`, or `NONE` if singular.

     Equivalents: Magma `Solution`. *)
  val solveOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `solveRightOpt ctx (a, b)` solves `a * X = b` over field `ctx`, or `NONE` (explicit PARI helper). *)
  val solveRightOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `inverseImage ctx (a, b)` finds one `X` with `X * a = b` over field `ctx`, or `NONE`. *)
  val inverseImage : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `ker ctx a` returns a row basis of the left kernel `{v : v * a = 0}` over field `ctx`.

     Equivalents: Magma `Kernel`, `NullspaceMatrix`. *)
  val ker : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `rightKer ctx a` returns a column basis of `{x : a * x = 0}` over field `ctx` (explicit PARI helper). *)
  val rightKer : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `image ctx a` returns a row basis of the row space `im(v |-> v * a)` over field `ctx`.

     Equivalents: Magma `Image`, `RowSpace`. *)
  val image : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `colSpace ctx a` returns a column basis of `im(x |-> a * x)` over field `ctx` (explicit PARI helper). *)
  val colSpace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `intersect ctx (a, b)` computes a row basis of `rowSpace(a) cap rowSpace(b)` over field `ctx`. *)
  val intersect : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat

  (* `supplement ctx a` extends linearly independent rows of `a` to a square basis over `ctx`. *)
  val supplement : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `charPoly ctx a` computes `det(x * I - a)` in `K[x]`. *)
  val charPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `minPoly ctx a` computes the monic minimal polynomial of `a` in `K[x]`. *)
  val minPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `frobenius ctx a` computes the Frobenius rational canonical form `{form, basis, invariantFactors}` with `basis * a * basis^-1 = form`.

     Equivalents: Magma `FrobeniusForm`. *)
  val frobenius : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}

  (* `primaryRationalForm ctx a` computes primary rational canonical form over `ctx` given an irreducible-factorization callback for `K[x]`.

     Equivalents: Magma `PrimaryRationalForm`. *)
  val primaryRationalForm :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      -> 'a mat
      -> {form : 'a mat, basis : 'a mat, elementaryDivisors : ('a PolyCtx.poly * int) list}

  (* `jordanFormOpt ctx factorPoly a` returns `SOME {form, basis, blocks}` if `charPoly a` splits into linear factors over `ctx`, else `NONE`.

     Equivalents: Magma `JordanForm`. *)
  val jordanFormOpt :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      -> 'a mat
      -> {form : 'a mat, basis : 'a mat, blocks : ('a * int) list} option

  (* ---- Modular integer matrix operations over `Z/dZ` (arbitrary `d >= 1`, row convention) ---- *)

  (* `detMod (a, d)` computes `det(a) mod d` for arbitrary `d >= 1`.

     Equivalents: PARI/GP `matdetmod`. *)
  val detMod : IntMat.t * IntInf.int -> IntInf.int

  (* `kerMod (a, d)` computes a row-Howell generating matrix of `{v mod d : v * a = 0 (mod d)}`.

     Equivalents: Magma `KernelMatrix` over `Z/dZ`; PARI/GP `matkermod` (row form). *)
  val kerMod : IntMat.t * IntInf.int -> IntMat.t

  (* `imageMod (a, d)` computes a row-Howell basis of the row span of `a` in `(Z/dZ)^n`.

     Equivalents: Magma `RowSpace` over `Z/dZ`; PARI/GP `matimagemod` (row form). *)
  val imageMod : IntMat.t * IntInf.int -> IntMat.t

  (* `invMod (a, d)` computes `a^(-1) mod d`, or `NONE` if `gcd (det a, d) <> 1`.

     Equivalents: PARI/GP `matinvmod`. *)
  val invMod : IntMat.t * IntInf.int -> IntMat.t option

  (* `solveMod (a, d, b, allFlag)` solves `x * a = b (mod d)` returning `NONE` if inconsistent or `SOME (x0, leftKerBasis)`.

     Equivalents: Magma `Solution` over `Z/dZ`; PARI/GP `matsolvemod` (row form). *)
  val solveMod : IntMat.t * IntInf.int vector * IntInf.int vector * bool -> (IntInf.int vector * IntMat.t) option

  (* `modHnf (a, d)` computes the row Howell normal form of `a` modulo `d`.

     Equivalents: Magma `HowellForm`; PARI/GP `matmodhnf` (row form). *)
  val modHnf : IntMat.t * IntInf.int -> IntMat.t

  (* `matReduce cmp pairs` collects and merges `(key, multiplicity)` entries into canonical sorted reduced form (PARI `matreduce`).

     Equivalents: PARI/GP `matreduce`. *)
  val matReduce : ('a * 'a -> order) -> ('a * IntInf.int) list -> ('a * IntInf.int) list
end
```

#### `lib/math/linalg/lattice_sig.sml`

```sml
(* Exact and real lattice reduction, integer relation detection, short and
   closest vector enumeration, duals, theta series, successive minima, and
   lattice automorphism/isomorphism groups following Rune's global Magma/GAP
   row-basis convention (`G = B * B^T`, transformation `T * B`, Gram action
   `T * G * T^T`, row vectors `v * G * v^T`).

   Area: Mathematics

   Equivalents: Magma `Lattice`, `LatticeWithGram`, `LLL`, `BKZ`, `Seysen`,
   `ShortestVectors`, `ShortVectors`, `ClosestVectors`, `SuccessiveMinima`,
   `ThetaSeries`, `Dual`, `AutomorphismGroup`, `IsIsometric`; PARI/GP `qflll`,
   `qflllgram`, `lindep`, `algdep`, `qfminim`, `qfcvp`, `qfrep`, `forqfvec`,
   `qfauto`, `qfautoexport`, `qfisominit`, `qfisom`, `qforbits`,
   `qfperfection`; FLINT `fmpz_lll.h`; SageMath `IntegerLattice`. *)
signature LATTICE =
sig
  (* ---- Types ---- *)

  (* Precomputed invariants for Plesken-Souvignier lattice isomorphism testing (`qfisominit`). *)
  type isom_data

  (* Result of Fincke-Pohst short-vector enumeration (`qfminim`). *)
  type minim_result = {
    count : IntInf.int,                 (* Total count of nonzero lattice vectors of norm `<= bound` (both `+/- v`). *)
    maxNorm : Rational.t,               (* Maximum norm among enumerated vectors. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` half-space row representatives `v`. *)
  }

  (* Result of closest vector problem (`qfcvp`). *)
  type cvp_result = {
    count : IntInf.int,                 (* Total count of closest lattice vectors within distance bound. *)
    maxDist : RealBall.t,               (* Maximum squared distance `(x - target) * gram * (x - target)^T`. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` closest row vectors `x`. *)
  }

  (* Result of lattice automorphism group computation (`qfauto`, left-acting `U * gram * U^T = gram`). *)
  type auto_group = {
    order : IntInf.int,                 (* Exact order of the finite automorphism group `Aut(gram)`. *)
    generators : IntMat.t list          (* Unimodular integer generating matrices `U` with `U * gram * U^T = gram`. *)
  }

  (* ---- LLL / L^2 / BKZ / Seysen reduction and integer relations ---- *)

  (* `lll {delta, removeDeps} basisRows` computes unimodular `T` reducing row-basis lattice `basisRows` (`T * basisRows`).

     Equivalents: Magma `LLL`; PARI/GP `qflll` (row form); FLINT `fmpz_lll`. *)
  val lll : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t

  (* `lllGram {delta} gram` computes unimodular `T` reducing symmetric positive-semidefinite Gram matrix `gram` (`T * gram * T^T`).

     Equivalents: Magma `LLLGram`; PARI/GP `qflllgram` (row form). *)
  val lllGram : {delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `bkz {blockSize, delta} basisRows` computes unimodular `T` yielding a BKZ-reduced row basis `T * basisRows`.

     Raises: `MathError.Error` with `Domain` if `blockSize < 2`.

     Equivalents: Magma `BKZ`. *)
  val bkz : {blockSize : int, delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `seysen basisRows` computes unimodular `T` reducing both row basis `basisRows` and its dual simultaneously (Seysen reduction).

     Equivalents: Magma `Seysen`. *)
  val seysen : IntMat.t -> IntMat.t

  (* `lllBall prec {delta} basisRows` computes unimodular LLL transformation `T` for a real ball row-basis matrix.

     Equivalents: Magma `LLL` on real lattices; PARI/GP `qflll`. *)
  val lllBall : int -> {delta : Rational.t} -> BallLinAlg.real_mat -> IntMat.t

  (* `linDep prec {bitDrop} xs` finds a small nonzero integer vector `m` with `sum m_i * x_i ~ 0` via LLL / PSLQ.

     Equivalents: Magma `LinearRelation`; PARI/GP `lindep`; mpmath `identify`. *)
  val linDep : int -> {bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector

  (* `algDep prec {degree, bitDrop} z` finds an irreducible integer polynomial of degree `<= degree` nearly vanishing at `z`.

     Equivalents: Magma `MinimalPolynomial` (numeric); PARI/GP `algdep`; SageMath `algdep`. *)
  val algDep : int -> {degree : int, bitDrop : int option} -> ComplexBall.t -> IntPoly.t

  (* ---- Fincke-Pohst short/closest vectors, dual, successive minima, and theta series ---- *)

  (* `qfMinim {gram, boundOpt, maxVecsOpt}` enumerates nonzero row `x in Z^n` with `x * gram * x^T <= bound` (minimal norm if `NONE`).

     Raises: `MathError.Error` with `Domain` if `gram` is not positive definite.

     Equivalents: Magma `ShortestVectors`, `ShortVectors`; PARI/GP `qfminim`. *)
  val qfMinim : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result

  (* `qfCvp prec {gram, target, boundOpt, maxVecsOpt}` finds lattice row vectors `x in Z^n` closest to `target` under `gram`.

     Equivalents: Magma `ClosestVectors`; PARI/GP `qfcvp`. *)
  val qfCvp : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result

  (* `qfRep {gram, bound, oddOnly}` returns `[r_1, ..., r_bound]` counting half-representations `x * gram * x^T = 2*k` (or `k`).

     Equivalents: PARI/GP `qfrep`. *)
  val qfRep : {gram : IntMat.t, bound : int, oddOnly : bool} -> IntInf.int vector

  (* `thetaSeries {gram, prec}` returns the coefficients `[a_0, a_1, ..., a_prec]` of `sum_{v in L} q^{v * gram * v^T}` (`a_0 = 1`).

     Equivalents: Magma `ThetaSeries`. *)
  val thetaSeries : {gram : IntMat.t, prec : int} -> IntInf.int vector

  (* `successiveMinima gram` returns the successive minima `[lambda_1, ..., lambda_n]` paired with achieving lattice row vectors.

     Equivalents: Magma `SuccessiveMinima`. *)
  val successiveMinima : IntMat.t -> (IntInf.int * IntInf.int vector) list

  (* `dualGram gram` returns the rational Gram matrix `gram^-1` of the dual lattice `L^*`.

     Raises: `MathError.Error` with `Singular` if `gram` is singular.

     Equivalents: Magma `Dual`. *)
  val dualGram : IntMat.t -> RatMat.t

  (* `forQfVec (gram, bound)` lazily streams all nonzero half-space row vectors `x` with `x * gram * x^T <= bound`.

     Equivalents: PARI/GP `forqfvec`. *)
  val forQfVec : IntMat.t * IntInf.int -> IntInf.int vector MathIter.stream

  (* ---- Lattice automorphisms, isomorphisms, orbits, and perfection ---- *)

  (* `qfAuto (gram, extraGrams)` computes the finite automorphism group `Aut(gram)` (`U * gram * U^T = gram`) via Plesken-Souvignier backtracking.

     Equivalents: Magma `AutomorphismGroup` on lattices; PARI/GP `qfauto`. *)
  val qfAuto : IntMat.t * IntMat.t list -> auto_group

  (* `qfAutoExport (grp, format)` exports `grp` as a GAP (`"gap"`) or Magma (`"magma"`) group specification string.

     Equivalents: PARI/GP `qfautoexport`. *)
  val qfAutoExport : auto_group * string -> string

  (* `qfIsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for isomorphism testing against `gram`.

     Equivalents: PARI/GP `qfisominit`. *)
  val qfIsomInit : IntMat.t * IntInf.int option -> isom_data

  (* `qfIsom (g1, g2)` returns `SOME T` (unimodular with `T * g1 * T^T = g2`) if `g1` and `g2` are isometric, else `NONE`.

     Equivalents: Magma `IsIsometric`; PARI/GP `qfisom`. *)
  val qfIsom : isom_data * IntMat.t -> IntMat.t option

  (* `qfOrbits (grp, vecs)` partitions row vectors `vecs` into disjoint orbits under the finite matrix group `grp` (`v |-> v * U`).

     Equivalents: PARI/GP `qforbits`. *)
  val qfOrbits : auto_group * IntInf.int vector list -> IntInf.int vector list list

  (* `qfPerfection gram` computes the perfection rank of positive-definite Gram matrix `gram`.

     Equivalents: PARI/GP `qfperfection`. *)
  val qfPerfection : IntMat.t -> int
end
```

### Group C: Extracted Core Libraries & `lib/math/data` v2 Hooks (5 signature files)

#### `lib/math/ncalg/assoc_alg_sig.sml`

```sml
(* Finite-dimensional associative algebras over `Q`, `F_p`, or arbitrary runtime
   `RingCtx.field_ctx` given by multiplication tables: Wedderburn-Malcev radical
   and simple decomposition, center, subalgebras, quotients, tensor products,
   group algebras, and isomorphism testing.

   Extracted from `lib/math/csa` into `lib/math/ncalg` in Pillar 0 with zero
   `lib/math/nf` dependency (relative quaternion algebras over number-field
   centers plug in via explicit pure hook `rel_quat_hook` supplied by
   `lib/math/csa`), enabling `lib/math/rep` and `lib/math/lie` to build cleanly
   on `AssocAlg` without dependency cycles.

   Area: Mathematics

   Equivalents: Magma `AssociativeAlgebra`, `JacobsonRadical`, `Centre`,
   `DirectSumDecomposition`, `WedderburnDecomposition`; PARI/GP `algtableinit`,
   `algradical`, `algsimpledec`, `algcenter`, `algsubalg`, `algquotient`,
   `algtensor`, `alggroup`, `algisisom`. *)
signature ASSOC_ALG =
sig
  (* ---- Types ---- *)

  (* Finite-dimensional associative algebra over `Q` or `F_p` specified by multiplication matrices `[M_1, ..., M_d]`. *)
  type t

  (* Element represented as a row coordinate vector in the algebra's basis. *)
  eqtype elt

  (* Generic structure-constant associative algebra over an arbitrary runtime `RingCtx.field_ctx`. *)
  type 'k gen_alg = {
    field : 'k RingCtx.field_ctx,
    dim : int,
    oneOpt : 'k vector option,
    mulTables : 'k MatCtx.mat vector
  }

  (* Algebra representation kind matching PARI `algtype`. *)
  datatype alg_kind =
      TableAlg    (* General multiplication-table algebra (`algtableinit`). *)
    | CyclicAlg   (* Cyclic algebra `(L/K, sigma, b)`. *)
    | QuatAlg     (* Quaternion algebra `(a, b)_K`. *)

  (* Optional pure hook supplied by `lib/math/csa` for relative quaternion algebras over a number-field center (`dim Z > 1`, `d = 4 * dim Z`). *)
  type rel_quat_hook = {
    isDivision : t -> bool option,
    isIsom : t * t -> RatMat.t option
  }

  (* ---- Construction and inspection ---- *)

  (* `tableInit (mulTables, primeOpt)` builds an associative algebra from multiplication matrices over `Q` (`NONE`) or `F_p` (`SOME p`).

     Equivalents: Magma `AssociativeAlgebra`; PARI/GP `algtableinit`. *)
  val tableInit : RatMat.t vector * IntInf.int option -> t

  (* `genInit (ctx, mulTables)` validates and constructs a generic associative algebra over runtime field `ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if tables are malformed or non-associative.

     Equivalents: Magma `AssociativeAlgebra<K, n | ...>`. *)
  val genInit : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k gen_alg

  (* `genMul (al, x, y)` multiplies coordinate vectors `x` and `y` in generic algebra `al`. *)
  val genMul : 'k gen_alg * 'k vector * 'k vector -> 'k vector

  (* `genAlgebraCtx al` exposes generic algebra `al` as a first-class `RingCtx.algebra_ctx`. *)
  val genAlgebraCtx : 'k gen_alg -> ('k, 'k vector) RingCtx.algebra_ctx

  (* `groupAlg (group, primeOpt)` builds the group algebra `K[G]` of finite permutation group `group`.

     Equivalents: Magma `GroupAlgebra`; PARI/GP `alggroup`. *)
  val groupAlg : Perm.t list * IntInf.int option -> t

  (* `groupCenter (group, primeOpt)` builds the center `Z(K[G])` of the group algebra `K[G]`.

     Equivalents: PARI/GP `alggroupcenter`. *)
  val groupCenter : Perm.t list * IntInf.int option -> t

  (* `dim al` returns the dimension `d` of `al` over its base field.

     Equivalents: Magma `Dimension`; PARI/GP `algdim`. *)
  val dim : t -> int

  (* `char al` returns the characteristic `p` (`0` for `Q`).

     Equivalents: Magma `Characteristic`; PARI/GP `algchar`. *)
  val char : t -> IntInf.int

  (* `algType al` returns the representation kind of `al`.

     Equivalents: PARI/GP `algtype`. *)
  val algType : t -> alg_kind

  (* `mulTable al` returns the multiplication matrices `[M_1, ..., M_d]`.

     Equivalents: PARI/GP `algmultable`. *)
  val mulTable : t -> RatMat.t vector

  (* ---- Element arithmetic and linear representation ---- *)

  (* `fromCoords cs` builds an algebra element from basis coordinates. *)
  val fromCoords : Rational.t vector -> elt

  (* `toCoords x` returns basis coordinates of `x`. *)
  val toCoords : elt -> Rational.t vector

  (* `add (al, x, y)` computes `x + y`.

     Equivalents: PARI/GP `algadd`. *)
  val add : t * elt * elt -> elt

  (* `sub (al, x, y)` computes `x - y`.

     Equivalents: PARI/GP `algsub`. *)
  val sub : t * elt * elt -> elt

  (* `neg (al, x)` computes `-x`.

     Equivalents: PARI/GP `algneg`. *)
  val neg : t * elt -> elt

  (* `mul (al, x, y)` computes `x * y`.

     Equivalents: PARI/GP `algmul`. *)
  val mul : t * elt * elt -> elt

  (* `sqr (al, x)` computes `x^2`.

     Equivalents: PARI/GP `algsqr`. *)
  val sqr : t * elt -> elt

  (* `pow (al, x, n)` computes `x^n` for signed integer `n`.

     Equivalents: PARI/GP `algpow`. *)
  val pow : t * elt * IntInf.int -> elt

  (* `isInv (al, x)` returns `SOME (x^-1)` if `x` is invertible, else `NONE`.

     Equivalents: Magma `IsUnit`; PARI/GP `algisinv`, `alginv`. *)
  val isInv : t * elt -> elt option

  (* `isDivL (al, x, y)` returns `SOME z` with `x * z = y`, or `NONE` if no left quotient exists.

     Equivalents: PARI/GP `algisdivl`, `algdivl`. *)
  val isDivL : t * elt * elt -> elt option

  (* `divR (al, x, y)` returns `SOME z` with `z * y = x`, or `NONE`.

     Equivalents: PARI/GP `algdivr`. *)
  val divR : t * elt * elt -> elt option

  (* `polEval (al, poly, x)` evaluates scalar polynomial `poly(x)` in `al`.

     Equivalents: PARI/GP `algpoleval`. *)
  val polEval : t * RatPoly.t * elt -> elt

  (* `toMatrix (al, x, rightMul)` returns the matrix of multiplication by `x` (`rightMul = true` for right multiplication).

     Equivalents: Magma `RepresentationMatrix`; PARI/GP `algtomatrix`. *)
  val toMatrix : t * elt * bool -> RatMat.t

  (* `charPoly (al, x)` returns the reduced/regular characteristic polynomial of `x`.

     Equivalents: Magma `CharacteristicPolynomial`; PARI/GP `algcharpoly`. *)
  val charPoly : t * elt -> RatPoly.t

  (* `norm (al, x)` returns the norm of `x`.

     Equivalents: Magma `Norm`; PARI/GP `algnorm`. *)
  val norm : t * elt -> Rational.t

  (* `trace (al, x)` returns the trace of `x`.

     Equivalents: Magma `Trace`; PARI/GP `algtrace`. *)
  val trace : t * elt -> Rational.t

  (* `invol (al, x)` applies the canonical involution to `x`.

     Equivalents: PARI/GP `alginvol`. *)
  val invol : t * elt -> elt

  (* `random (rng, al, bound)` draws a random element of `al` with bounded coefficients.

     Equivalents: PARI/GP `algrandom`. *)
  val random : Random.gen * t * IntInf.int -> elt * Random.gen

  (* ---- Structural predicates, Wedderburn decomposition, and algebra constructions ---- *)

  (* `isAssociative (mulTables, primeOpt)` checks whether multiplication tables define an associative algebra.

     Equivalents: Magma `IsAssociative`; PARI/GP `algisassociative`. *)
  val isAssociative : RatMat.t vector * IntInf.int option -> bool

  (* `isCommutative al` checks whether `al` is commutative.

     Equivalents: Magma `IsCommutative`; PARI/GP `algiscommutative`. *)
  val isCommutative : t -> bool

  (* `isSimple al` checks whether `al` is a simple algebra.

     Equivalents: Magma `IsSimple`; PARI/GP `algissimple`. *)
  val isSimple : t -> bool

  (* `isSemisimple al` checks whether the Jacobson radical of `al` is zero.

     Equivalents: Magma `IsSemisimple`; PARI/GP `algissemisimple`. *)
  val isSemisimple : t -> bool

  (* `isDivision al` checks whether `al` is a division algebra over `Q` or `F_p` (use `isDivisionWithHook` when center is a number field of degree `> 1`).

     Equivalents: PARI/GP `algisdivision`. *)
  val isDivision : t -> bool

  (* `isDivisionWithHook hook al` tests division algebra using `hook` for relative quaternion algebras over number fields. *)
  val isDivisionWithHook : rel_quat_hook -> t -> bool

  (* `radical al` returns a row-basis matrix of the Jacobson radical `rad(al)`.

     Equivalents: Magma `JacobsonRadical`; PARI/GP `algradical`. *)
  val radical : t -> RatMat.t

  (* `center al` returns `(centerAlg, inclusionMat)` for the center `Z(al)`.

     Equivalents: Magma `Centre`; PARI/GP `algcenter`. *)
  val center : t -> t * RatMat.t

  (* `simpleDec al` computes `(radicalBasis, [(simpleFactor, projMat)])` via Wedderburn-Malcev decomposition.

     Equivalents: Magma `DirectSumDecomposition`; PARI/GP `algsimpledec`. *)
  val simpleDec : t -> RatMat.t * (t * RatMat.t) list

  (* `centralProj (al, idempotents)` decomposes `al` along central orthogonal idempotents.

     Equivalents: PARI/GP `algcentralproj`. *)
  val centralProj : t * elt list -> (t * RatMat.t) list

  (* `subAlg (al, basisMat)` constructs the subalgebra generated by the rows of `basisMat`.

     Equivalents: Magma `sub<al | ...>`; PARI/GP `algsubalg`. *)
  val subAlg : t * RatMat.t -> t * RatMat.t

  (* `quotient (al, idealBasis)` constructs the quotient algebra `al / I` (row basis `idealBasis`).

     Equivalents: Magma `quo<al | I>`; PARI/GP `algquotient`. *)
  val quotient : t * RatMat.t -> t * RatMat.t

  (* `tensor (al1, al2)` constructs the tensor product algebra `al1 (x) al2`.

     Equivalents: Magma `TensorProduct`; PARI/GP `algtensor`. *)
  val tensor : t * t -> t

  (* `primeSubAlg al` computes the prime subalgebra (over `F_p` or `Q`) of `al`.

     Equivalents: PARI/GP `algprimesubalg`. *)
  val primeSubAlg : t -> t * RatMat.t

  (* `isIsom (al1, al2)` returns `SOME isoMat` if `al1` and `al2` are isomorphic algebras, else `NONE`.

     Equivalents: Magma `IsIsomorphic`; PARI/GP `algisisom`. *)
  val isIsom : t * t -> RatMat.t option

  (* `isIsomWithHook hook (al1, al2)` tests algebra isomorphism using `hook` for relative quaternion algebras over number fields. *)
  val isIsomWithHook : rel_quat_hook -> t * t -> RatMat.t option

  (* `ringCtx al` exposes `al` as a first-class (possibly non-commutative) `RingCtx.ring_ctx`. *)
  val ringCtx : t -> elt RingCtx.ring_ctx
end
```

#### `lib/sparse/exact/sparse_exact_core_sig.sml`

```sml
(* Pure, lightweight exact sparse linear algebra over `RingCtx` extracted from
   `lib/sparse` with zero `lib/io`, `lib/pretty`, or `lib/tensor` dependencies.

   Provides compressed sparse row/column storage (`csr`), Gustavson SpGEMM,
   Markowitz-pivoted exact sparse LU/RREF, structured Gaussian elimination,
   scalar and block Wiedemann (including 64-bit bit-packed GF(2) nullspace),
   Dixon p-adic lifting, and sparse exact row HNF / ascending SNF / modular
   solvers following Rune's global Magma/GAP row-vector convention.

   Area: Mathematics

   Equivalents: Magma `SparseMatrix`, `EchelonForm`, `HermiteForm`,
   `SmithForm`, `ElementaryDivisors`, `ModularSolution`, `NullspaceMatrix`;
   LinBox `SparseMatrix`; SymPy `SparseMatrix`. *)
signature SPARSE_EXACT_CORE =
sig
  (* ---- Types ---- *)

  (* Immutable 0-based Compressed Sparse Row matrix over `'a`. *)
  type 'a csr

  (* Markowitz-pivoted sparse LU result `P * A * Q = L * U`. *)
  type 'a lu_result = {
    rowPerm : int vector,
    colPerm : int vector,
    l : 'a csr,
    u : 'a csr,
    pivSign : int,
    rank : int
  }

  (* Explicit sparse fill and iteration limits paired with `MathBudget.t`. *)
  type budget = {
    maxNnz : int,
    maxFillFactor : int,
    maxIters : int
  }

  (* Default sparse exact budget. *)
  val defaultBudget : budget

  (* ---- Construction and inspection ---- *)

  (* `fromTriplets ctx {rows, cols, entries}` builds a canonical sorted CSR matrix summing duplicate `(i, j)` entries and dropping zeros.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid indices or oversized dimensions.

     Equivalents: Magma `SparseMatrix`. *)
  val fromTriplets : 'a RingCtx.ring_ctx -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a csr

  (* `toTriplets m` returns all nonzero `(row, col, value)` triplets in row-major sorted order. *)
  val toTriplets : 'a csr -> (int * int * 'a) list

  (* `rows m` returns the row count. *)
  val rows : 'a csr -> int

  (* `cols m` returns the column count. *)
  val cols : 'a csr -> int

  (* `nnz m` returns the number of stored nonzero entries. *)
  val nnz : 'a csr -> int

  (* `sub ctx (m, i, j)` returns entry `(i, j)` (0-based). *)
  val sub : 'a RingCtx.ring_ctx -> 'a csr * int * int -> 'a

  (* `transpose m` returns the transpose `m^T` in CSR format. *)
  val transpose : 'a csr -> 'a csr

  (* ---- Sparse arithmetic ---- *)

  (* `add ctx (a, b)` computes `a + b`. *)
  val add : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr

  (* `subMat ctx (a, b)` computes `a - b`. *)
  val subMat : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr

  (* `scale ctx (c, a)` computes `c * a`. *)
  val scale : 'a RingCtx.ring_ctx -> 'a * 'a csr -> 'a csr

  (* `mul ctx (a, b)` computes `a * b` via Gustavson SpGEMM. *)
  val mul : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr

  (* `spmvLeft ctx (v, a)` computes row-vector product `v * a`. *)
  val spmvLeft : 'a RingCtx.ring_ctx -> 'a vector * 'a csr -> 'a vector

  (* `spmvRight ctx (a, x)` computes column-vector product `a * x`. *)
  val spmvRight : 'a RingCtx.ring_ctx -> 'a csr * 'a vector -> 'a vector

  (* ---- Markowitz LU, RREF, rank, nullspace, and exact solves over fields ---- *)

  (* `markowitzLu bdg ctx a` computes exact Markowitz-pivoted sparse LU over field `ctx`.

     Raises: `MathError.Error` with `Budget` if fill exceeds `bdg`. *)
  val markowitzLu : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a lu_result

  (* `echelonForm bdg ctx a` returns reduced row echelon form `{echelon, pivots, rank}` over field `ctx`.

     Equivalents: Magma `EchelonForm` on `SMat`. *)
  val echelonForm : budget -> 'a RingCtx.field_ctx -> 'a csr -> {echelon : 'a csr, pivots : int vector, rank : int}

  (* `rank bdg ctx a` computes exact rank of `a` over field `ctx`. *)
  val rank : budget -> 'a RingCtx.field_ctx -> 'a csr -> int

  (* `det bdg ctx a` computes exact determinant of square `a` over field `ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` if `a` is non-square. *)
  val det : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a

  (* `leftNullspace bdg ctx a` computes a basis of `{v : v * a = 0}` as row vectors over field `ctx`.

     Equivalents: Magma `NullspaceMatrix` on `SMat`. *)
  val leftNullspace : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a vector list

  (* `rightNullspace bdg ctx a` computes a basis of `{x : a * x = 0}` as column vectors over field `ctx`. *)
  val rightNullspace : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a vector list

  (* `solveLeft bdg ctx (a, b)` solves square invertible `x * a = b`, returning `SOME x` or `NONE` if singular. *)
  val solveLeft : budget -> 'a RingCtx.field_ctx -> 'a csr * 'a vector -> 'a vector option

  (* `solveAllLeft bdg ctx (a, b)` returns `SOME {particular, nullBasis}` for general `x * a = b`, or `NONE` if inconsistent. *)
  val solveAllLeft : budget -> 'a RingCtx.field_ctx -> 'a csr * 'a vector -> {particular : 'a vector, nullBasis : 'a vector list} option

  (* ---- Structured Gaussian elimination, Wiedemann, and Dixon lifting ---- *)

  (* `structuredGe bdg ctx a` performs fill-bounded structured Gaussian elimination returning reduced active core and eliminated row order. *)
  val structuredGe : budget -> 'a RingCtx.field_ctx -> 'a csr -> {reduced : 'a csr, elimOrder : int vector}

  (* `wiedemannSolveLeft bdg ctx (rng, a, b)` solves square invertible `x * a = b` via Las Vegas scalar Wiedemann with exact check. *)
  val wiedemannSolveLeft : budget -> 'a RingCtx.field_ctx -> Random.gen * 'a csr * 'a vector -> 'a vector option * Random.gen

  (* `blockWiedemannNullspaceLeft bdg ctx {blockSize, maxBasis} (rng, a)` computes verified left nullspace vectors via Block Wiedemann. *)
  val blockWiedemannNullspaceLeft :
      budget -> 'a RingCtx.field_ctx -> {blockSize : int, maxBasis : int}
      -> Random.gen * 'a csr -> 'a vector list * Random.gen

  (* `blockWiedemannGf2Nullspace bdg {maxBasis} (rng, a)` computes GF(2) left nullspace vectors via 64-bit bit-packed Block Wiedemann. *)
  val blockWiedemannGf2Nullspace :
      budget -> {maxBasis : int} -> Random.gen * bool csr -> bool vector list * Random.gen

  (* `dixonSolveInt bdg (a, b)` solves square invertible integer system `x * a = b` over `Q` via Dixon p-adic lifting. *)
  val dixonSolveInt : budget -> IntInf.int csr * IntInf.int vector -> Rational.t vector option

  (* `dixonSolveRat bdg (a, b)` solves square invertible rational system `x * a = b` over `Q` via Dixon p-adic lifting. *)
  val dixonSolveRat : budget -> Rational.t csr * Rational.t vector -> Rational.t vector option

  (* ---- Sparse integer HNF, SNF, and modular solvers ---- *)

  (* `sparseHnfInt bdg a` computes exact row Hermite Normal Form of sparse integer matrix `a`.

     Equivalents: Magma `HermiteForm` on `SMat`. *)
  val sparseHnfInt : budget -> IntInf.int csr -> IntInf.int csr

  (* `sparseSnfInt bdg a` computes exact ascending elementary divisors `[d_1, ..., d_k]` (`d_1 | ... | d_k`) of sparse integer matrix `a`.

     Equivalents: Magma `ElementaryDivisors`, `SmithForm` on `SMat`. *)
  val sparseSnfInt : budget -> IntInf.int csr -> IntInf.int list

  (* `modularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`.

     Equivalents: Magma `ModularSolution`. *)
  val modularSolution : budget -> IntInf.int csr * IntInf.int vector * IntInf.int -> IntInf.int vector option
end
```

#### `lib/logic/rewrite/rewrite_core_sig.sml`

```sml
(* Pure lightweight term-rewriting and Knuth-Bendix completion umbrella extracted
   from `lib/logic` into `lib/logic/rewrite` with zero `lib/bdd`, `lib/dot`,
   `lib/pretty`, `SAT`, `FOL`, or `Modal` dependencies.

   Exports `Signature`, `Term`, `TermOrder`, `Unify`, `Rewrite`, and
   `Completion` directly for equational and universal-algebra consumers, while
   `lib/logic` re-exports them without duplication. Dedicated free-monoid and
   group string-rewriting (`KBMAG` / `RWSGroup`) stays specialized over integer
   word vectors inside `lib/math/group`.

   Area: Logic and solvers

   Equivalents: Magma `RewriteSystem`; GAP `KBMAG` (term-rewriting counterpart). *)
signature REWRITE_CORE =
sig
  (* Many-sorted algebraic signature declarations. *)
  structure Signature : SIGNATURE

  (* First-order terms, positions, substitutions, and equations. *)
  structure Term : TERM

  (* Reduction orderings (KBO, LPO, RPO). *)
  structure TermOrder : TERM_ORDER

  (* Syntactic and AC unification over first-order terms. *)
  structure Unify : UNIFY

  (* Term rewriting, normalization, and confluence checks. *)
  structure Rewrite : REWRITE

  (* Classic, Huet, Ordered, and Peterson-Stickel AC Knuth-Bendix completion. *)
  structure Completion : COMPLETION
end
```

#### `lib/math/data/math_data_sig.sml`

```sml
(* Bounded pure-SML loader for optional external mathematical data packages
   covering both PARI/GP packages (`elldata`, `seadata`, `galdata`, `galpol`,
   `nflistdata`, `nftables`) and open public datasets for Magma-ported domains
   (Conway polynomials, GAP `smallgrp`/`transgrp`/`primgrp`/`perfgrp`, BKLC
   linear-code bounds, PALP/Kreuzer-Skarke reflexive polytopes, and LMFDB
   JSON/TSV tables) in plain-text, binary, and pre-allocation bounded `.gz`
   formats with zero hardcoded host paths.

   Area: Mathematics

   Equivalents: Magma `SmallGroupDatabase`, `TransitiveGroupDatabase`,
   `PrimitiveGroupDatabase`, `BKLC`, `ReflexivePolytopes`, `ModularCurveDatabase`;
   PARI/GP `datadir`, `elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`,
   `nftables`. *)
signature MATH_DATA =
sig
  (* ---- Parsed literal AST ---- *)

  (* Minimal AST for plain-text GP/GAP-style nested literal expressions used across external math tables. *)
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

  (* Named optional external mathematical dataset packages (PARI + Magma open formats). *)
  datatype package =
      EllData
    | SeaData
    | GalData
    | GalPol
    | NfListData
    | NfTables
    | ConwayPolys
    | SmallGroups
    | TransGroups
    | PrimGroups
    | PerfectGroups
    | BklcCodes
    | ReflexivePolytopes
    | LmfdbTables
    | CustomPkg of string

  (* Data-directory configuration passed explicitly to database-backed queries. *)
  type config = {
    dataDir : string option,    (* Explicit root containing package subdirectories. *)
    budget : MathBudget.t       (* Pre-allocation byte and parse-depth bounds. *)
  }

  (* Default configuration consulting `RUNE_MATH_DATA`, then `PARI_DATADIR`, with zero hardcoded local paths. *)
  val defaultConfig : config

  (* `resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable. *)
  val resolveDataDir : config -> string option

  (* `packageName pkg` returns the package subdirectory name (`"elldata"`, `"conway"`, `"smallgrp"`, etc.). *)
  val packageName : package -> string

  (* `hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable. *)
  val hasPackage : config * package -> bool

  (* `parseDatum (bdg, text)` parses a single GP/GAP literal expression under `bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` on syntax or size violation. *)
  val parseDatum : MathBudget.t * string -> datum

  (* `parseTsvLines (bdg, text)` parses tab-separated non-comment lines under `bdg`.

     Raises: `MathError.Error` with `Budget` if total size exceeds `#maxDataBytes bdg`. *)
  val parseTsvLines : MathBudget.t * string -> string vector list

  (* `readPackageText (cfg, pkg, relPath)` reads raw UTF-8/ASCII text from `<dataDir>/<pkg>/<relPath>`.

     Transparently decompresses `.gz` files bounded by `#maxDataBytes (#budget cfg)` before allocation.

     Raises: `MathError.Error` with `DataMissing` if absent or `Budget` if compressed or uncompressed size exceeds budget. *)
  val readPackageText : config * package * string -> string

  (* `readPackageBytes (cfg, pkg, relPath)` reads raw bytes from `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) bounded by `#maxDataBytes`.

     Raises: `MathError.Error` with `DataMissing` or `Budget`. *)
  val readPackageBytes : config * package * string -> Word8Vector.vector

  (* `loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) under `cfg`.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageFile : config * package * string -> datum

  (* `loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` (plain or `.gz`) as data literals.

     Raises: `MathError.Error` with `DataMissing`, `Domain`, or `Budget`. *)
  val loadPackageLines : config * package * string -> datum list
end
```

#### `lib/math/data/math_tables_sig.sml`

```sml
(* Consolidated pure-lookup hooks for external mathematical data packages
   (PARI/GP `seadata`, `elldata`, `galdata`, `galpol`, `nflistdata`, `nftables`
   plus Magma-domain open datasets for Conway polynomials, GAP group libraries,
   BKLC code tables, PALP reflexive polytopes, and LMFDB records).

   Bridges `MathData` (`lib/math/data`) to pure `lib/math/*` libraries so every
   Layer 1 mathematical library remains 100% free of `lib/io` and `lib/compress`.

   Area: Mathematics

   Equivalents: Magma `ConwayPolynomial`, `SmallGroupDatabase`,
   `TransitiveGroupDatabase`, `PrimitiveGroupDatabase`, `BKLC`,
   `ReflexivePolytopes`; PARI/GP `seadata`, `elldata`, `galdata`, `galpol`,
   `nflistdata`, `nftables`. *)
signature MATH_TABLES =
sig
  (* ---- PARI table hook types (preserved intact) ---- *)

  (* Pure `seadata` lookup hook mapping prime level `ell` to coefficient rows of `Phi_ell(X, Y)`. *)
  type sea_hook = int -> IntInf.int vector vector option

  (* Decoded `elldata` curve record `(name, [a1, a2, a3, a4, a6], [(x, y), ...])`. *)
  type ell_entry_raw = {
    name : string,
    model : Rational.t list,
    generators : (Rational.t * Rational.t) list
  }

  (* Pure `elldata` lookup hook mapping conductor `N` to Cremona curve records. *)
  type ell_hook = int -> ell_entry_raw list option

  (* Pure `galdata` / `galpol` lookup hook for `Galois`. *)
  type gal_hook = {
    readBytes : string -> Word8Vector.vector option,
    readNames : int -> string vector option,
    readPolText : int * int * string -> string option
  }

  (* Pure `nflistdata` / `nftables` lookup hook for `NfTables`. *)
  type nf_hook = {
    readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option,
    readQtExprs : int * int * IntInf.int -> IntInf.int vector list option,
    readNfTable : string -> (IntInf.int vector * IntInf.int) list option
  }

  (* ---- Magma open-dataset pure hook types ---- *)

  (* Pure Conway polynomial lookup hook mapping `(p, n)` to ascending `F_p` coefficients of `C_{p,n}(t)`. *)
  type conway_hook = IntInf.int * int -> IntInf.int vector option

  (* Pure SmallGroups lookup hook mapping `(order, id)` to a PC/permutation group presentation payload. *)
  type small_group_hook = {
    countOfOrder : int -> int option,
    loadSpec : int * int -> MathData.datum option
  }

  (* Pure TransitiveGroups / PrimitiveGroups lookup hook mapping `(degree, id)` to permutation generator images. *)
  type perm_db_hook = {
    countOfDegree : int -> int option,
    loadGens : int * int -> {name : string, order : IntInf.int, gens : int vector list} option
  }

  (* Pure BKLC linear-code table hook mapping `(q, n, k)` to `(lowerDist, upperDist, generatorRowsOpt)`. *)
  type bklc_hook = IntInf.int * int * int -> {
    lowerBound : int,
    upperBound : int,
    genRowsOpt : IntInf.int vector vector option
  } option

  (* Pure PALP / Kreuzer-Skarke reflexive polytope lookup hook mapping `(dim, id)` to integer vertex rows. *)
  type polytope_hook = int * int -> IntInf.int vector vector option

  (* Pure LMFDB record lookup hook mapping `(collection, label)` to parsed TSV/key-value fields. *)
  type lmfdb_hook = string * string -> (string * string) list option

  (* ---- Hook constructors ---- *)

  (* `seaHook cfg` returns a bounded `seadata` lookup hook backed by `cfg`. *)
  val seaHook : MathData.config -> sea_hook

  (* `ellHook cfg` returns a bounded `elldata` lookup hook backed by `cfg`. *)
  val ellHook : MathData.config -> ell_hook

  (* `galHook cfg` returns a bounded `galdata`/`galpol` lookup hook backed by `cfg`. *)
  val galHook : MathData.config -> gal_hook

  (* `nfHook cfg` returns a bounded `nflistdata`/`nftables` lookup hook backed by `cfg`. *)
  val nfHook : MathData.config -> nf_hook

  (* `conwayHook cfg` returns a bounded Conway-polynomial lookup hook backed by `cfg`. *)
  val conwayHook : MathData.config -> conway_hook

  (* `smallGroupHook cfg` returns a bounded GAP-format `smallgrp` lookup hook backed by `cfg`. *)
  val smallGroupHook : MathData.config -> small_group_hook

  (* `transGroupHook cfg` returns a bounded GAP-format `transgrp` lookup hook backed by `cfg`. *)
  val transGroupHook : MathData.config -> perm_db_hook

  (* `primGroupHook cfg` returns a bounded GAP-format `primgrp` lookup hook backed by `cfg`. *)
  val primGroupHook : MathData.config -> perm_db_hook

  (* `bklcHook cfg` returns a bounded BKLC code-table lookup hook backed by `cfg`. *)
  val bklcHook : MathData.config -> bklc_hook

  (* `polytopeHook cfg` returns a bounded PALP reflexive-polytope lookup hook backed by `cfg`. *)
  val polytopeHook : MathData.config -> polytope_hook

  (* `lmfdbHook cfg` returns a bounded LMFDB table lookup hook backed by `cfg`. *)
  val lmfdbHook : MathData.config -> lmfdb_hook
end
```

---

## Outcome

All Pillars `P0`-`P9` (including final `P9.M6` campaign sign-off) completed on
2026-12-30 in the `magma_math_roadmap` worktree.

### Deliverables & Scope

- **Layer 1 Pure-SML Mathematics (`24` libraries under `lib/math/*`, `504` `.sml` files):**
  `13` original PARI-era libraries (`algebra`, `data`, `float`, `realinf`,
  `nt`, `poly`, `padic`, `linalg`, `nf`, `csa`, `curve`, `modform`, `lfun` --
  `8` extended in-place), `1` Pillar 0 split (`ncalg`), and `10` new Pillar
  1-8 libraries (`group`, `rep`, `lie`, `commalg`, `funfield`, `topology`,
  `polytope`, `scheme`, `comb`, `code`), plus pure extracted `lib/sparse/exact`
  and `lib/logic/rewrite`.
- **Per-Vendor Isolated Magma V2.30 Compatibility Facade (`10` libraries under `lib/compat/magma*`, `162` `.sml` files):**
  `9` domain-scoped typed facades (`compat/magma/{group,alg,rep,lie,commalg,
  fields,geom,arith,discrete}`) unified by thin polymorphic `MagmaVal` /
  `Magma` dispatcher in `lib/compat/magma`.
- **173/173 Magma V2.30 Handbook Chapters:** Mechanically verified on disk by
  `magmaconf [p9-chapter-ledger]` (`16` excluded language/aggregate chapters
  `H1`-`H16` + `157` in-scope chapters `H17`-`H173` including `MathMap` + `9/9`
  committed Magma V2.30 golden fixture files under `tests/external/magma/golden/`).
- **Test & Example Coverage:** `142` unit/property/benchmark test files under
  `tests/lib/math/`, `10` compat test files under `tests/lib/compat/magma/`,
  `19` 16 MiB fixed-heap adversarial bombs in `tests/runner/math-bomb-bound.sml`
  (`lib/math/@bomb-bound` over `49` libraries), `-O2 --count` benchmark suite
  `tests/lib/math/magma_bench.sml` (`lib/math/magma-bench`), and `6` new
  standalone `RuneOnly` cross-pillar examples registered in
  `tests/runner/exampleprojects.sml`:
  `invariant_scheme`, `ag_goppa_code`, `toric_quantum`, `galois_group_atlas`,
  `genus2_chabauty`, and `hilbert_algebraic_mf`.
- **Repository Wiring & Documentation (`P9.M5`):**
  All `20` new libraries wired into `Makefile` (`REPL_LIBS`,
  `DOCS_DEDICATED_LIBS`, `DOCS_MATH_*`, `DOCS_COMPAT_MAGMA_*`, `DOCS_OVERVIEW`,
  `docs`, `check-docs-generated`, `bin/rune-external.rbc`, `CONF_TARGETS`),
  `tests/runner/tools.sml` (`replLibs`, `exampleLibraries`, `lib-math-bomb-bound`,
  `math/@bomb-bound`, `math/magma-bench`), `tests/runner/external-main.sml`
  (`magmaconf` dispatch), `tests/runner/components.tsv` (`253` components,
  `42,837` paths, `84,144` tests), and `tests/repl/library_magma.{in,expected}`
  (plus refreshed dependency load lines in `library_{chem,math,pari}.expected`).

### Verified `P9.M5` & `P9.M6` Final Campaign Sign-Off Gates

- **Per-Vendor Compat Isolation (`bin/rune-doc-check docs-compat-isolation`):**
  `OK (302 build files checked: 290 outside lib/compat/, 12 inside lib/compat/)`.
- **All 10 Hygiene Guards (`bin/rune-test run -j 4 low-level/hygiene-*`):**
  `PASS 15 of 15 tests (15 PASS), 14.5 s wall` (`dead-requires`, `ascii`,
  `word31`, `builder-parity`, `library-hygiene`, `no-host-paths`,
  `external-dispatch`, `area-colocation`, `lib-registries`, `equivalents-tag`
  + 5 runner canaries).
- **Full-Stack `RUNE_LINT=2` (`astlint`) Audit:** `EXIT=0`, `0` alarms across
  all `34` libraries (`401` exported structures, `1,566` declarations) after
  annotating `14` flexible-record `[15 Clos]` local helpers across `11`
  `lib/math/*` files.
- **Documentation (`bin/runedoc`):** `bin/runedoc --lint` `PASS`, all `34`
  `docs/lib/math/*` and `docs/lib/compat/magma*` doc sites (`997` `.md` pages)
  plus `DOCS_OVERVIEW` (`docs/lib/README.md`, `depends.md`, `index/*`, `59`
  files) generated and `--check` verified (`0` errors, `0` warnings).
- **Multi-Oracle Conformance (`bin/rune-external magmaconf`):**
  - `--no-oracle`: `PASS magmaconf: 25 pass, 0 fail, 0 skipped (25 total)`.
  - `--oracle-check`: `PASS magmaconf: 25 pass, 0 fail, 0 skipped (25 total)`
    against live GAP 4.12.1, Singular 4.3.2, PARI/GP 2.19.1, Normaliz 3.10.2,
    Polymake 4.11, nauty, bliss, Z3, SymPy/SciPy/NetworkX, Tier 5 self-checks,
    and `9/9` Tier 6 Magma V2.30 golden fixtures.
- **Functional & Integration Suites (`bin/rune-test`):**
  - `cross/@examples`, `lib/math/@bomb-bound`, `lib/math/magma-bench`, all `6`
    new `lib/examples/math/*` projects, and `lib/compat/magma/{magma_unified_test,@check,@examples}`:
    `PASS 17 of 17 tests (17 PASS), 98.4 s wall`.
  - `@check` and `@examples` for all `27` remaining extended/new `math/*` and
    `compat/magma/*` libraries: `PASS 59 of 59 tests (59 PASS), 34.3 s wall`.
  - REPL: `:load math/group` + `:load compat/magma/group` (`tests/repl/library_magma.in`)
    and `:load compat/magma` verified end-to-end on `bin/rune-repl.img`;
    all `47` transcripts in `tests/repl/` (`repl/default`, including updated
    `library_{chem,math,pari}.expected` and `library_magma.expected`) verified
    byte-for-byte.

### Final `P9.M6` Campaign Verification Summary

- **`make -j 4 JOBS=4 plans` & core binaries (`bin/rune`, `bin/runevm`, `bin/runedoc`, `bin/rune-doc-check`, `bin/rune-test`, `bin/rune-external`):** PASS (`0` stale plans).
- **`bin/rune-test components`:** `253` components, `42,837` paths, `84,144` tests (`0` unmapped, `0` ambiguous, `0` unused).
- **`python3 scripts/record-magma-golden.py --verify-cache --strict`:** `VERIFY-CACHE OK: manifests=9, golden_files=9, recorded_cases=95/95`.
- **`PARI_SRC_DIR=/home/ruud/math/pari/pari-2.19.1 bin/rune-external pariconf --oracle-check`:** `PASS 20/20` (zero PARI regressions across Layer 1 convention unification).
- **`bin/rune-external magmaconf --no-oracle` & `--oracle-check`:** `PASS 25/25` (`0` failed, `0` skipped) across all `9` live local oracles, Tier 5 mathematical self-verifiers, Tier 6 offline golden fixtures, `p9-chapter-ledger` (`173/173`), and `p9-unified-magma`.
- **`make -j 4 JOBS=4 check-docs`:** PASS across the entire repository.
- **`bin/rune-test run -j 4 --tier test-repl`:** `PASS 11/11` (all `47` transcripts across default/off/stack modes).
- **`bin/rune-test run -j 4 --tier test-doc`:** `PASS 44/44`.
- **`bin/rune-test run -j 4 lib/math lib/compat/magma lib/compat/pari lib/sparse/exact lib/logic/rewrite lib/examples/math cross/@examples`:** `PASS 274/274` (`0` failed).
- **`bin/rune-test levels`:** `0 problems` (`11993.6 s` of `12000.0 s` milestone budget).
- **`make -j 4 JOBS=4 check`:** `RESULT: PASS 13948 of 13948 tests (13933 PASS, 15 SKIP), 0 FAIL` (including `make/check-docs-generated`, `exe/@bootstrap`, `runner/levels`, `lib/logic/@check`, and all `15/15` hygiene guards).
- **Upstream Magma V2.30-1 Bug Documented:** Live verification against `https://calculator.magma-maths.org/execute` (`Magma V2.30-1`) uncovered an internal package crash in `package/Module/ModRng/modblock.m` lines 16 and 70 (`SocleLayers` on every nonzero `ModRng`/`ModGrp`/`ModAlgBas` and `RadicalLayers` on every non-semisimple module calling `Image(f, x)` instead of `f(x)`), documented with a verbatim reproducer in `docs/bugreport/magma/modrng/radical-socle-layers-image-crash/`.
