# Pillar 5 Roadmap: Global Function Fields, Extended Number Fields & Local Fields (`lib/math/funfield`, `lib/math/nf` ext, `lib/math/padic` ext & `lib/compat/magma/fields`)

Sub-roadmap of [../magma.md](../magma.md) (`P5`). Delivers **16** Magma V2.30
chapters across **Parts VI, VII & VIII**: building **`lib/math/funfield`**
from scratch (`H45`-`H47`, including **Witt Vectors** & **Drinfeld Modules**),
extending **`lib/math/nf`** (`H36`-`H43`, `H48`, `H61` -- adding V2.29's new
`H42` *\'Etale Algebras*, `CycField`, `ArtinRep`, Montes maximal orders,
arbitrary-degree Fieker-Kl\"uners Galois groups, and general Dedekind modules),
and extending **`lib/math/padic`** (`H49`-`H50`, `H57`-`H58` -- adding general
unramified/ramified local extensions, $p$-adic slope rings $S^\nu$, and local
Weil-Deligne Galois representations).

Depends on: **Pillar 0**, **Pillar 1** (`lib/math/group` for arbitrary-degree
Galois groups & Artin reps), and **Pillar 4** (`lib/math/poly` multivariate
factoring & Puiseux/Newton polygons, `lib/math/commalg`).

---

## Magma V2.30 Chapter Coverage Ledger (`16` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules | `lib/compat/magma/fields` | Primary Oracles |
|---|---|---|---|---|
| `H36` | Number Fields (Magma extensions) | `math/nf` (`Nf`, `Rnf`: relative towers, embeddings, composita) | `MagmaFldNum` | PARI 2.19.1, FLINT, Magma golden |
| `H37` | Quadratic Fields (Magma extensions) | `math/nf` (`QuadField`: norm equations, continued fractions) | `MagmaFldQuad` | PARI 2.19.1, Magma golden |
| `H38` | Cyclotomic Fields | `math/nf` (`CycField`: dense/sparse cyclotomics, conductor, conjugation) | `MagmaFldCyc` | PARI 2.19.1, GAP 4.12.1 |
| `H39` | Number Fields and Orders (Magma extensions) | `math/nf` (`Nf`, `Ideal`, `Bnf`, `Thue`: Montes maximal orders, non-maximal orders, $S$-units) | `MagmaRngOrd` | PARI 2.19.1, Magma golden |
| `H40` | Galois Groups and Automorphisms (Magma extensions) | `math/nf` (`Galois`: Fieker-Kl\"uners arbitrary degree over $\mathbb{Q}$, $K$, $K(t)$) | `MagmaRngOrdGal` | PARI 2.19.1, GAP, Magma golden |
| `H41` | Class Field Theory (Magma extensions) | `math/nf` (`Bnr`: `AbelianExtension`, Artin map, norm groups, Kummer) | `MagmaFldAb` | PARI 2.19.1, Magma golden |
| `H42` | \'Etale Algebras *(V2.29)* | `math/nf` (`EtaleAlg`: $\prod K_i$, orders, ideal class monoid, Picard, weak equiv) | `MagmaAlgEtQ` | Magma V2.30 golden + self-check |
| `H43` | Dirichlet and Hecke Characters (Magma extensions) | `math/nt` (`ZnStar`), `math/nf` (`GChar`: Hecke character groups, conductors) | `MagmaGrpDrch` | PARI 2.19.1, FLINT/Arb |
| `H45` | Rational Function Fields | `math/funfield` (`RatFunField`: $K(t_1,\dots,t_n)$, partial fractions, autos) | `MagmaFldFunRat` | Singular 4.3.2, SymPy, Magma golden |
| `H46` | Algebraic Function Fields | `math/funfield` (`AlgFunField`, `FunOrder`, `Places`, `Divisor`, `RiemannRoch`) | `MagmaFldFunG` | Magma V2.30 golden + self-check |
| `H47` | Class Field Theory for Global Function Fields (+ Witt Vectors & Drinfeld Modules) | `math/funfield` (`FunCft`, `WittRing`, `DrinfeldMod`) | `MagmaFldFunAb` | Magma V2.30 golden + self-check |
| `H48` | Artin Representations | `math/nf` (`ArtinRep`: conductors, Frobenius, Euler factors, twists, L-series) | `MagmaArtRep` | PARI 2.19.1 (`lfunartin`), Magma golden |
| `H49` | $p$-Adic Rings and Their Extensions (Magma extensions) | `math/padic` (`Padic`, `PadicExt`: unramified/totally ramified, local CFT, completion) | `MagmaRngLoc` | PARI 2.19.1, FLINT 3, Magma golden |
| `H50` | General $p$-Adic Extensions | `math/padic` (`LocalField`: arbitrary extensions, ramification filtration, autos, subfields) | `MagmaRngLocA` | PARI 2.19.1, Magma golden |
| `H57` | Series Rings over $p$-Adic Rings | `math/padic` (`SlopeRing`: $S^\nu$ Banach/Robba series, Weierstrass prep, factoring) | `MagmaRngSlope` | Magma V2.30 golden + self-check |
| `H58` | Local Galois Representations | `math/padic` (`LocalGalRep`: Weil-Deligne, Swan/Artin conductors, local $L$/$\varepsilon$) | `MagmaGalRep` | LMFDB, Magma V2.30 golden |
| `H61` | Modules over Dedekind Domains | `math/nf` (`ModDed`: pseudomatrices over $\mathcal{O}_K$ & $\mathcal{O}_F$, Steinitz, HNF/SNF) | `MagmaModDed` | PARI (`nfhnf`/`nfsnf`), Magma golden |

*(Note: `H61` sits cleanly in Pillar 5 because Dedekind modules share pseudomatrix HNF/SNF across both `math/nf` and `math/funfield`; `H44`, `H54`, `H55` live in `lib/math/algebra` from Pillar 0 and are wrapped in `MagmaFields` here.)*

---

## Acyclic `library.build` Blueprint

```text
lib/math/padic/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/linalg end

lib/math/nf/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/padic math/linalg math/realinf math/group end

lib/math/funfield/library.build (NEW):
  requires collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group math/commalg end
  (* ZERO lib/math/nf cycle! Shared Dedekind pseudomatrix logic parameterized by RingCtx.dedekind_ctx *)

lib/compat/magma/fields/library.build:
  requires collections random rational math/algebra math/data math/poly math/padic math/linalg math/nf math/funfield end
```

---

## Algorithmic Specifications by Subsystem

### 1. Algebraic & Rational Function Fields (`lib/math/funfield`, `H45`-`H47`)
- **Rational Function Fields (`RatFunField`, `H45`):** Univariate $K(t)$ and
  multivariate $K(t_1, \dots, t_n)$ over any `FieldCtx` (using Pillar 4's
  multivariate GCD in `MPoly`), squarefree partial fraction decomposition,
  rational automorphisms ($\operatorname{PGL}_2(K)$), and `FieldCtx` adapter.
- **Algebraic Function Fields (`AlgFunField`, `FunOrder`, `H46`):**
  - Towers $F/E/K(t)$ over finite fields $\mathbb{F}_q$, $\mathbb{Q}$, number
    fields, or arbitrary `FieldCtx`; equation orders, **finite and infinite
    maximal orders** via **Montes / Round-2** over $K[t]$ and $K[1/t]$;
    exact constant field determination (`exactConstantField`); `genus` via
    Riemann-Hurwitz / different ideal; integral bases; element `norm`, `trace`,
    `minPoly`, `valuation`.
  - **Places & Divisors (`Places`, `Divisor`, `H46`):** Decomposition of
    places (finite & infinite), residue class fields, local uniformizers,
    place-completion embeddings into `PowerSeries`, principal divisors,
    divisor arithmetic, degree, support, canonical class, **Weierstrass
    places** (V2.30 `WeierstrassPlaces`), differentials & Weil differentials,
    residues, Cartier operator in char $p$.
  - **Hess's Riemann-Roch Algorithm (`RiemannRoch`, `H46`):** Computing
    $\mathcal{L}(D)$ via reduced basis of ideal lattices in finite + infinite
    maximal orders (Paulus-Hess lattice reduction over $K[t]$), returning
    explicit `MathMap.hom` $K^{\ell(D)} \to F$, index of speciality, gap
    numbers, and automorphism groups of function fields (Roquette/Hess).
  - **Global Function Field Class Group & Units (`FunClassGroup`, `H46`):**
    Hess's index-calculus / relation-lattice algorithm for $\operatorname{Pic}^0(F/\mathbb{F}_q)$,
    Zeta function / $L$-polynomial $L_F(T)$ via place counts + functional
    equation, $S$-unit group & regulator, principal divisor test.
- **Global Function Field CFT, Witt Vectors & Drinfeld Modules (`H47`):**
  - **Ray class groups & CFT (`FunCft`):** Ray divisor groups modulo effective
    divisor $\mathfrak{m}$, Artin reciprocity, conductor, cyclic Kummer &
    Artin-Schreier extensions, explicit defining equations (`abelianExtension`).
  - **Witt Vectors (`WittRing`, `RngWitt`):** Finite-length $p$-typical Witt
    vectors $W_n(R)$ over any $\mathbb{F}_p$-algebra `RingCtx`, Witt addition/
    multiplication polynomials, Verschiebung $V$, Frobenius $F$, Teichm\"uller
    lifts, and **Artin-Schreier-Witt** cyclic $p^n$-extensions!
  - **Drinfeld & Carlitz Modules (`DrinfeldMod`):** Twisted polynomial rings
    $F\{\tau\}$ ($\tau a = a^q \tau$), rank-1 **Carlitz & Hayes-Drinfeld
    modules**, torsion modules $\Lambda[\mathfrak{a}]$, narrow ray class fields
    of global function fields generated by Drinfeld torsion.

### 2. Extended Number Fields, \'Etale Algebras, Artin Reps & Dedekind Modules (`lib/math/nf`, `H36`-`H43`, `H48`, `H61`)
- **Montes Maximal Orders & Non-Maximal Orders (`H39`):** Default **OM /
  Montes algorithm** (matching Magma V2.30's default!) for prime ideal
  decomposition and $p$-maximal orders at huge indices, plus full support for
  arbitrary non-maximal orders $\mathcal{O} \subseteq \mathcal{O}_K$
  (conductor, invertible vs non-invertible ideals, Picard group of non-maximal
  orders, colon ideals).
- **Cyclotomic Fields (`CycField`, `H38`):** Dedicated dense/sparse cyclotomic
  arithmetic $\mathbb{Q}(\zeta_m)$, conductor minimization, complex conjugation,
  Galois automorphisms $\zeta_m \mapsto \zeta_m^k$, real embeddings.
- **Arbitrary-Degree Galois Groups (`Galois`, `H40`):** Upgrades PARI's
  degree-limited `polgalois` with **Fieker-Kl\"uners' arbitrary-degree
  Stauduhar algorithm** over $\mathbb{Q}$, number fields, and $K(t)$ using
  $p$-adic root approximations (`lib/math/padic`), `PermGroup` maximal
  subgroups (`lib/math/group`), and short coset invariants, returning an
  exact `PermGroup.t` + root mapping!
- **\'Etale Algebras over $\mathbb{Q}$ (`EtaleAlg`, `H42` -- V2.29):**
  Marseglia's algorithms for finite \'etale $\mathbb{Q}$-algebras
  $A = \prod_{i=1}^r K_i$: orders in $A$, fractional ideals, multiplicator
  rings, **weak equivalence classes**, **ideal class monoid**
  $\operatorname{ICM}(\mathcal{O})$, Picard group $\operatorname{Pic}(\mathcal{O})$,
  and exact isomorphism testing of ideals (crucial for abelian varieties over
  $\mathbb{F}_q$!).
- **Artin Representations (`ArtinRep`, `H48`):** Tim Dokchitser's algorithms
  over `Galois` + `CharTable` (`lib/math/rep` or character values): Artin
  conductors via ramification/inertia filtration, Frobenius elements & local
  Euler factors at good and ramified primes, direct sums, tensor products,
  induction/restriction, twists, and direct bridge into `LSeries`/`LFun`.
- **Dedekind Modules (`ModDed`, `H61`):** Generic pseudomatrix module engine
  over any `RingCtx.dedekind_ctx` (unifying $\mathcal{O}_K$ from `math/nf` and
  $\mathcal{O}_F$ from `math/funfield` with ZERO duplication!): Steinitz class,
  Cohen's pseudomatrix row HNF & ascending SNF, elementary divisors,
  submodules, quotients, and `MathMap.hom` module homomorphisms.

### 3. Extended Local Fields, Slope Rings & Local Galois Reps (`lib/math/padic`, `H49`-`H50`, `H57`-`H58`)
- **Unramified & Totally Ramified Extensions (`PadicExt`, `H49`) and General
  Local Fields (`LocalField`, `H50`):** Fixed-precision, free-precision, and
  exact lazy $p$-adic towers; Eisenstein & general irreducible defining
  polynomials; completion of number fields & function fields at places;
  ramification filtration (lower & upper numbering $G_i, G^v$), inertia & wild
  inertia subgroups, `automorphismGroup`, `subfields`, `isIsomorphic`
  (Krasner's lemma), and local CFT (norm subgroups, local Artin symbol).
- **Slope Rings (`SlopeRing`, `H57`):** Caruso-Roe-Vaccon $S^\nu$-rings
  ($p$-adic power series converging on discs of valuation $\nu$),
  **Weierstrass preparation & division**, Newton polygons, and Hensel
  polynomial factorization over $S^\nu$.
- **Local Galois Representations (`LocalGalRep`, `H58`):** Dokchitser-Dokchitser
  Weil-Deligne representations of $\operatorname{Gal}(\overline{\mathbb{Q}}_p/\mathbb{Q}_p)$
  (principal series, Steinberg/special, tamely & wildly ramified induced
  representations), Artin & Swan conductors, inertia invariants, local
  $L$-factors, and Deligne local root numbers / $\varepsilon$-factors.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracles:**
  - **PARI/GP 2.19.1 & FLINT 3**: number fields, cyclotomics, maximal orders,
    ray class fields, Artin L-factors (`lfunartin`), local fields (`padicfields`),
    pseudomatrix HNF/SNF (`nfhnf`/`nfsnf`).
  - **GAP 4.12.1**: cyclotomics, Galois permutation group isomorphism checks.
  - **Singular 4.3.2 & SymPy**: multivariate rational function fields, partial
    fractions.
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/fields-local.json`):**
  Algebraic function fields over $\mathbb{F}_q$ & $\mathbb{Q}$ (genus, places,
  Riemann-Roch dimensions, class groups, Weierstrass places), Witt vector
  Artin-Schreier-Witt extensions, Drinfeld modules, V2.29 \'etale algebra
  $\operatorname{ICM}(\mathcal{O})$ & weak equivalence classes, Fieker-Kl\"uners
  degree 12-16 Galois groups, $S^\nu$ slope ring factorizations, and local
  Weil-Deligne $\varepsilon$-factors.
- **Self-Verifiers:** Riemann-Roch theorem $\ell(D) - \ell(K - D) = \deg(D) + 1 - g$
  and explicit pole-order checks on every basis element of $\mathcal{L}(D)$;
  Montes maximal order discriminant $\operatorname{disc}(\mathcal{O}_K) \cdot [\mathcal{O}_K : \mathbb{Z}[\alpha]]^2 = \operatorname{disc}(f)$;
  Artin conductor-discriminant formula; Weil-Deligne $\varepsilon$-factor
  functional-equation product $\prod_v \varepsilon_v = 1$.
- **16 MiB Bomb Bounds:** High-degree function field / Montes / Fieker-Kl\"uners
  requests halt cleanly under budget inside 16 MiB fixed heap.

---

## Milestone DAG (`P5.M0`-`P5.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P5.M0** | Draft and verify verbatim `lib/math/funfield/*_sig.sml`, extended `lib/math/{nf,padic}/*_sig.sml`, and `lib/compat/magma/fields/*_sig.sml` with `rune --typecheck-only` & `runedoc --lint` | `P1.M8`, `P4.M8` |
| **P5.M1** | `lib/math/padic` upgrades: `PadicExt` (`H49`), `LocalField` (`H50`), `SlopeRing` (`H57`), `LocalGalRep` (`H58`) | `P5.M0` |
| **P5.M2** | `lib/math/nf` upgrades: `CycField` (`H38`), Montes maximal orders & non-maximal orders (`H39`), `ModDed` generic Dedekind modules (`H61`), `Galois` Fieker-Kl\"uners (`H40`) | `P5.M1` |
| **P5.M3** | `lib/math/nf` advanced: `EtaleAlg` (`H42` -- V2.29), `ArtinRep` (`H48`), CFT & Hecke extensions (`H36`-`H37`, `H41`, `H43`) | `P5.M2` |
| **P5.M4** | `lib/math/funfield` core: `RatFunField` (`H45`), `AlgFunField`, `FunOrder` (Montes finite/infinite orders), `Places`, `Divisor`, differentials (`H46`) | `P5.M0` |
| **P5.M5** | `lib/math/funfield` advanced: Hess `RiemannRoch`, `FunClassGroup`, $L$-polynomials, Weierstrass places (`H46`) | `P5.M4` |
| **P5.M6** | `lib/math/funfield` CFT: `FunCft`, `WittRing` (Artin-Schreier-Witt), `DrinfeldMod` (Carlitz/Drinfeld rank-1) (`H47`) | `P5.M5` |
| **P5.M7** | Typed `lib/compat/magma/fields` facade (`MagmaFldNum`, `MagmaFldQuad`, `MagmaFldCyc`, `MagmaRngOrd`, `MagmaRngOrdGal`, `MagmaFldAb`, `MagmaAlgEtQ`, `MagmaGrpDrch`, `MagmaFldAC`, `MagmaFldFunRat`, `MagmaFldFunG`, `MagmaFldFunAb`, `MagmaArtRep`, `MagmaRngLoc*`, `MagmaRngVal`, `MagmaRngGal`, `MagmaRngSlope`, `MagmaGalRep`, `MagmaModDed`) | `P5.M3`, `P5.M6` |
| **P5.M8** | Pillar 5 vertical-slice verification gate: PARI/FLINT/GAP/Singular/Magma-golden `magmaconf`, `props.sml`, 16 MiB bombs, `runedoc`, `make check-docs` | `P5.M7` |
