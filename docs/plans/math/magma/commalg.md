# Pillar 4 Roadmap: Commutative Algebra, Series & Differential Rings (`lib/math/poly` ext, `lib/math/commalg` & `lib/compat/magma/commalg`)

Sub-roadmap of [../magma.md](../magma.md) (`P4`). Extends `lib/math/poly` in
place for Magma's polynomial, Puiseux/lazy/algebraic series, and Newton polygon
chapters (`H24`-`H25` ext, `H51`-`H53`, `H56`) and builds **`lib/math/commalg`**
implementing all **7** chapters of **Part XIV: Commutative Algebra**
(`H115`-`H121`: Faug\`ere $F_4$, ideal theory & primary decomposition, local
polynomial rings & Mora standard bases, affine algebras, graded/free modules &
minimal free resolutions, finite & reductive invariant theory, and differential
rings/operators).

Depends on: **Pillar 0** (`RingCtx` v2, `MathMap`, `lib/sparse/exact`,
row-vector `lib/math/linalg`), with `H120` (*Invariant Theory*) syncing on
**Pillar 1** (`lib/math/group`) for finite matrix/permutation group invariants.

---

## Magma V2.30 Chapter Coverage Ledger (`13` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules | `lib/compat/magma/commalg` | Primary Oracles |
|---|---|---|---|---|
| `H24` | Univariate Polynomial Rings (Magma extensions) | `math/poly` (`PolyCtx`, `PolyFactor`: factoring over $K(t)$, $\mathbb{Z}/p^k\mathbb{Z}$, `AlgClosure`) | `MagmaRngPol` | PARI 2.19.1, FLINT 3, Singular |
| `H25` | Multivariate Polynomial Rings (Magma extensions) | `math/poly` (`MPoly`: multivariate GCD, exactDiv, resultant, factorization over arbitrary `FieldCtx`) | `MagmaRngMPol` | Singular 4.3.2, FLINT 3, SymPy |
| `H51` | Power, Laurent and Puiseux Series | `math/poly` (`PowerSeries`, `PuiseuxSeries`: fractional exponents, reversion, roots, factoring) | `MagmaRngSer` | PARI 2.19.1, FLINT 3, Magma golden |
| `H52` | Lazy Power Series Rings | `math/poly` (`LazySeries`: univariate & multivariate recursive on-demand streams) | `MagmaRngLaz` | SymPy, Magma golden |
| `H53` | Algebraic Power Series Rings | `math/poly` (`AlgSeries`: implicit polynomial + Hensel-lifted multivariate series) | `MagmaRngPowAlg` | Singular, Magma golden |
| `H56` | Newton Polygons | `math/poly` (`NewtonPoly`: univariate/bivariate faces, vertices, slopes, Puiseux expansions) | `MagmaNwtnPgon` | PARI, Singular, Magma golden |
| `H115` | Gr\"obner Bases | `math/poly` (`GroebnerCtx`), `math/commalg` (`F4`, `Fglm`, `GbWalk`, `HilbertGb`) | `MagmaGB` | Singular 4.3.2, SymPy, Magma golden |
| `H116` | Polynomial Ring Ideal Operations | `math/commalg` (`PolyIdeal`: GTZ/SY primary decomp, radical, saturation, colon, Hilbert, norm, triangular) | `MagmaIdeal` | Singular 4.3.2, Magma golden |
| `H117` | Local Polynomial Rings | `math/commalg` (`LocalPoly`: local orders, Mora standard bases, Milnor/Tjurina) | `MagmaRngMPolLoc` | Singular 4.3.2, Magma golden |
| `H118` | Affine Algebras | `math/commalg` (`AffineAlg`: $K[x]/I$, Noether normalization, finite-dim reps) | `MagmaAlgAff` | Singular 4.3.2, Magma golden |
| `H119` | Modules over Multivariate Rings | `math/commalg` (`PModule`: graded/free modules, syzygies, minimal free resolutions, Betti, Ext/Tor, depth) | `MagmaPMod` | Singular 4.3.2, Magma golden |
| `H120` | Invariant Theory | `math/commalg` (`InvarRing`: Molien, primary/secondary/fundamental invariants, Reynolds, Derksen, modular) | `MagmaRngInvar` | Singular 4.3.2 (`finvar`), Magma golden |
| `H121` | Differential Rings | `math/commalg` (`DiffRing`: differential fields/operators, van Hoeij/Beke factoring, symmetric powers, formal sols) | `MagmaRngDiff` | SymPy, Magma V2.30 golden |

---

## Acyclic `library.build` Blueprint

```text
lib/math/poly/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/realinf end
  (* ZERO lib/math/linalg cycle! GroebnerCtx stays pure polynomial; F4 over SparseExactCore lives in commalg *)

lib/math/commalg/library.build:
  requires collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group end
  (* ZERO lib/math/nf, ZERO lib/io, ZERO compat/* *)

lib/compat/magma/commalg/library.build:
  requires collections random rational math/algebra math/poly math/linalg math/group math/commalg end
```

---

## Algorithmic Specifications by Subsystem

### 1. `lib/math/poly` Upgrades (`H24`-`H25`, `H51`-`H53`, `H56`, `GroebnerCtx`)
- **Multivariate GCD & Factorization (`MPoly`, `H25`):** Zippel sparse modular
  GCD & EEZ-GCD over $\mathbb{Z}$ and $\mathbb{F}_q$; multivariate Hensel
  lifting + recombination factorization over $\mathbb{Q}$, $\mathbb{F}_q$, and
  finite algebraic extensions `FieldCtx`; multivariate resultants &
  subresultants; first-class `MPoly.ringCtx` adapter.
- **Runtime-Context Groebner Bases (`GroebnerCtx`):** Lifts the existing
  static-functor `GroebnerFn` onto runtime `'a RingCtx.field_ctx` AND
  `'a RingCtx.euclidean_ctx` (for Groebner bases over $\mathbb{Z}$ via
  D-polynomials / Kandri-Rody-Kapur), adding **matrix monomial orders** and
  **local / negative orders** (`NegLex`, `NegGrevLex`, `ProductOrder`,
  `MatrixOrder`).
- **Puiseux, Lazy & Algebraic Series + Newton Polygons (`H51`-`H53`, `H56`):**
  - `PuiseuxSeries`: fractional-exponent series $\sum c_k x^{k/e}$ with
    exact valuation, reversion, Newton-Puiseux root extraction, factorization.
  - `LazySeries`: pure immutable thunk-backed streams (univariate &
    multivariate) supporting recursive fixed-point definitions (`fix`),
    exact prefix evaluation up to total degree $d$, zero hidden `ref` caches
    (memoizing via explicit functional cache or immutable prefix-tree handles).
  - `AlgSeries`: Alonso-Castro-Jim\'enez / Duvals-style exact representation of
    multivariate algebraic power series via squarefree implicit polynomial +
    Hensel-lifted truncation.
  - `NewtonPoly`: lower convex hull of valuation/degree points, faces,
    vertices, edge slopes, face polynomials, and full **Newton-Puiseux
    expansion** for plane-curve branches (directly consumed by Pillar 6
    `ResGraph` and `AlgCurve`!).

### 2. High-Performance Groebner Engines (`F4`, `Fglm`, `GbWalk`, `HilbertGb`, `H115`)
- **Faug\`ere $F_4$ (`F4`):** Symbolic preprocessing building Macaulay
  matrices in `SparseExactCore.csr`, exact sparse RREF via
  `SparseExactCore.echelonForm` (over $\mathbb{F}_p$, $\mathbb{F}_q$, and
  modular/CRT-reconstructed $\mathbb{Q}$ with exact verification!), normal
  selection strategy, Gebauer-M\"oller criteria, and Sugar/homogeneous
  selection. Explicit `CommAlgBudget.t` -> `Decided | Undetermined`.
- **Order Conversion (`Fglm`, `GbWalk`, `HilbertGb`):**
  - **FGLM** for zero-dimensional ideals (exact $O(n D^3)$ linear algebra
    change of basis from `grevlex` to `lex`!).
  - **Collart-Kalkbrener-Mall Groebner Walk** (generic perturbation walk for
    positive-dimensional ideals).
  - **Traverso Hilbert-Driven** Groebner computation when the Hilbert series
    is known in advance.

### 3. Polynomial Ideals, Local Rings & Affine Algebras (`H116`-`H118`)
- **Ideal Theory (`PolyIdeal`, `H116`):**
  - Elimination ideals, ideal intersection, quotient/colon $(I : J)$,
    saturation $(I : J^\infty)$ via Bayer-Stillman / Rabinowitsch trick.
  - **Hilbert series & Hilbert polynomial** (Bayer-Stillman monomial-ideal
    divide-and-conquer), exact Krull `dimension`, degree, multiplicity.
  - **Radical & Primary Decomposition:** Gianni-Trager-Zacharias (GTZ) for
    zero-dimensional ideals (via FGLM + shape lemma / generic linear form) and
    **Shimoyama-Yokoyama (SY)** + Eisenbud-Huneke-Vasconcelos (EHV) for
    positive-dimensional ideals (both char 0 and prime char $p$ with
    $p$-th root Frobenius extraction!).
  - **Triangular decomposition** (Lazard / Kalkbrener / Wu-Ritt), zero-dim
    `variety` over base field or `AlgClosure`, and **de Jong's algorithm** for
    integral closure / `normalization` of affine domains.
- **Local Polynomial Rings (`LocalPoly`, `H117`):** Localization
  $K[x_1, \dots, x_n]_{\langle x_1, \dots, x_n \rangle}$, **Mora's tangent-cone
  standard basis algorithm** (ecart-ordered normal form), local dimension,
  isolated singularity **Milnor number** $\mu$ and **Tjurina number** $\tau$.
- **Affine Algebras (`AffineAlg`, `H118`):** Quotient $K[x]/I$ wrapped as
  immutable `RingCtx.ring_ctx` + `algebra_ctx`, **Noether normalization**
  (Logar / Greuel-Pfister), `isFiniteDimensional`, multiplication/representation
  matrices of finite-dim quotients, and `MathMap.hom` ring homomorphisms.

### 4. Modules over Multivariate Rings (`PModule`, `H119`)
- Free, embedded, and reduced graded $P$-modules over $P = K[x_1, \dots, x_n]$
  with TOP/POT monomial orders; module Groebner bases & $F_4$.
- **Schreyer's algorithm** for `syzygyModule` and **La Scala-Stillman**
  `minimalFreeResolution`, graded **Betti table**, Castelnuovo-Mumford
  `regularity`, projective dimension, Auslander-Buchsbaum `depth`,
  `hilbertSeries`, `hom`, `ext`, `tor`, `annihilator`, and `fittingIdeals`.

### 5. Invariant Theory (`InvarRing`, `H120`)
- **Non-modular finite groups ($p \nmid |G|$):** **Molien series** (via group
  elements/conjugacy classes), Reynolds operator, **Kemper's optimal primary
  invariants** (HSOP via Groebner dimension check), Hironaka **secondary
  invariants** (Cohen-Macaulay decomposition), minimal algebra generators
  (`fundamentalInvariants`), and invariant syzygy ideal (`algebra`).
- **Modular finite groups ($p \mid |G|$):** Linear-algebra homogeneous
  invariants per degree (`invariantsOfDegree`), **Kemper's modular primary/
  secondary invariant algorithm** (Cohen-Macaulay & non-CM Steenrod/transfer
  checks).
- **Reductive algebraic groups ($\mathrm{SL}_n$, tori):** **Derksen's
  algorithm** (computing the Derksen ideal via elimination + Reynolds
  projection) for linearly reductive group invariants.

### 6. Differential Rings & Operators (`DiffRing`, `H121`)
- Differential fields $(K(t), \delta)$ and algebraic extensions, non-commutative
  **Ore / differential operator rings** $K[\partial]$ (Euclidean left/right
  division, LCLM, GCRD, adjoint operator).
- **Factorization of linear differential operators:** Riccati equation +
  exponential/rational solutions + **van Hoeij's local-data / eigenring
  factorization** & Beke's exterior-power method, `symmetricPower`,
  `exteriorPower`, **Frobenius / formal local solutions** around regular and
  irregular singular points, and Picard-Vessiot / differential Galois
  invariants for low orders.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracle:** **Singular 4.3.2** (`/usr/bin/Singular`)
  verifying Groebner/F4 bases, FGLM, elimination, colon/saturation, Hilbert
  series/polynomials, Krull dimension, GTZ/SY primary decomposition, radicals,
  Mora local standard bases, Milnor/Tjurina numbers, Noether normalization,
  syzygies, minimal free resolutions, Betti tables, Ext/Tor, and `finvar`
  invariant rings (Molien, primary & secondary invariants).
- **Secondary Local Oracles:** **FLINT 3** & **PARI/GP 2.19.1** (univariate/
  multivariate factoring & series), **SymPy** (multivariate GCD/factoring,
  differential operators).
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/commalg.json`):**
  Modular invariant theory (non-CM cases), Derksen reductive invariants,
  de Jong normalization, Puiseux/algebraic series, van Hoeij differential
  operator factorization.
- **Self-Verifiers:** Every Groebner basis satisfies Buchberger's criterion
  (all S-polynomials reduce to 0) and mutual containment with input generators;
  primary decomposition verifies $\bigcap Q_i = I$ and $\sqrt{Q_i}$ prime;
  minimal free resolution verifies exactness ($d_{i+1} \circ d_i = 0$ and
  homology vanishes); invariants verify $f^g = f$ for all generators $g \in G$;
  differential factorization verifies exact operator product $L = L_1 \cdots L_k$.
- **16 MiB Bomb Bounds:** Cyclic-$n$ / Katsura-$n$ / Mayr-Meyer ideal bombs
  halt cleanly with `Undetermined` inside 16 MiB fixed heap via
  `CommAlgBudget`.

---

## Milestone DAG (`P4.M0`-`P4.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P4.M0** | Draft and verify verbatim `lib/math/poly/*_sig.sml` ext, `lib/math/commalg/*_sig.sml`, and `lib/compat/magma/commalg/*_sig.sml` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P4.M1** | `lib/math/poly` upgrades: multivariate GCD & factoring (`H24`-`H25`), runtime `GroebnerCtx` with matrix & local orders (`H115`), `PuiseuxSeries`, `LazySeries`, `AlgSeries`, `NewtonPoly` (`H51`-`H53`, `H56`) | `P4.M0` |
| **P4.M2** | `lib/math/commalg` Groebner engines: `F4` over `SparseExactCore`, `Fglm`, `GbWalk`, `HilbertGb` (`H115`) | `P4.M1` |
| **P4.M3** | `PolyIdeal` (`H116`: Hilbert series, dim, colon, saturation, radical, GTZ/SY primary decomp, triangular sets, de Jong normalization) + `AffineAlg` (`H118`: Noether normalization) | `P4.M2` |
| **P4.M4** | `LocalPoly` (`H117`: Mora standard bases, Milnor/Tjurina) + `PModule` (`H119`: graded/free modules, syzygies, minimal free resolutions, Betti, Ext/Tor, depth) | `P4.M3` |
| **P4.M5** | `InvarRing` (`H120`: non-modular & modular finite-group invariants + Derksen reductive invariants) | `P4.M3`, `P1.M3` |
| **P4.M6** | `DiffRing` (`H121`: differential operators, van Hoeij/Beke factorization, symmetric powers, formal local solutions) | `P4.M1` |
| **P4.M7** | Typed `lib/compat/magma/commalg` facade (`MagmaRngPol`, `MagmaRngMPol`, `MagmaRngSer`, `MagmaRngLaz`, `MagmaRngPowAlg`, `MagmaNwtnPgon`, `MagmaGB`, `MagmaIdeal`, `MagmaRngMPolLoc`, `MagmaAlgAff`, `MagmaPMod`, `MagmaRngInvar`, `MagmaRngDiff`) | `P4.M4`, `P4.M5`, `P4.M6` |
| **P4.M8** | Pillar 4 vertical-slice verification gate: Singular 4.3.2 + FLINT + SymPy + Magma V2.30 golden `magmaconf`, `props.sml`, 16 MiB bombs, `runedoc`, `make check-docs` | `P4.M7` |
