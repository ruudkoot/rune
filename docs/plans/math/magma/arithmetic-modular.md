# Pillar 7 Roadmap: Extended Arithmetic Geometry, Quaternion Orders & Higher Modular Forms (`lib/math/{csa,curve,modform,lfun}` ext & `lib/compat/magma/arith`)

Sub-roadmap of [../magma.md](../magma.md) (`P7`). Implements all **24** Magma
V2.30 arithmetic-geometry, quaternion-order, and higher modular-forms chapters
across **Parts XI, XVI & XVII** (`H95`, `H130`-`H152`, including V2.29's new
`H151` *Algebraic Modular Forms*) by extending Rune's existing `lib/math/csa`,
`lib/math/curve`, `lib/math/modform`, and `lib/math/lfun` cleanly in-place
with zero duplication of the completed PARI/GP 2.19.1 port.

Depends on: **Pillar 2** (`lib/math/ncalg`, `lib/math/rep`), **Pillar 5**
(`lib/math/funfield`, `lib/math/nf` ext, `lib/math/padic` ext), and **Pillar 6**
(`lib/math/scheme` for conics, genus-1 models, plane quartics, modular curves,
and Riemann surfaces).

---

## Magma V2.30 Chapter Coverage Ledger (`24` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules | `lib/compat/magma/arith` | Primary Oracles |
|---|---|---|---|---|
| `H95` | Quaternion Algebras (Magma extensions) | `math/csa` (`CsAlg`, `QuatAlg`: over $\mathbb{Q}, K, F(t)$, Eichler orders, ideal classes, unit groups) | `MagmaAlgQuat` | PARI 2.19.1, Magma V2.30 golden |
| `H130` | Rational Curves and Conics | `math/curve` (`Conic`: Legendre/Simon/NF points, parametrization, quaternion bridge) | `MagmaCrvCon` | PARI 2.19.1 (`qfsolve`), Magma golden |
| `H131` | Elliptic Curves (Magma extensions) | `math/curve` (`Ell`: arbitrary `FieldCtx`, isogenies, pairings, automorphisms) | `MagmaCrvEll` | PARI 2.19.1, Magma golden |
| `H132` | Elliptic Curves over Finite Fields (Magma extensions) | `math/curve` (`Ell`: SEA, Satoh/Kedlaya/AGM small char, abelian group, dlog, isogeny graphs) | `MagmaCrvEllFF` | PARI 2.19.1, Magma golden |
| `H133` | Elliptic Curves over $\mathbb{Q}$ and Number Fields (Magma extensions) | `math/curve` (`Ell`, `EllDescent`, `EllDb`: 2/3/4/8-descent, Cassels-Tate, $S$-integral points, Heegner) | `MagmaCrvEllQNF` | PARI 2.19.1, LMFDB/Cremona, Magma golden |
| `H134` | Elliptic Curves over Function Fields | `math/curve` (`EllFun`: Tate over $K(t)/F$, conductor, torsion, 2-descent, height pairing, $L$-fun) | `MagmaCrvEllFun` | Magma V2.30 golden + self-check |
| `H135` | Models of Genus One Curves | `math/curve` (`Genus1Model`: Fisher degrees 2-5, invariants, Hessian, minimise/reduce, $n$-coverings) | `MagmaCrvG1` | Magma V2.30 golden + invariant check |
| `H136` | Plane Quartics (Genus 3 Curves) | `math/curve` (`PlaneQuartic`: Dixmier-Ohno invariants, reconstruction, bitangents, autos, twists) | `MagmaCrvG3` | LMFDB, Magma V2.30 golden |
| `H137` | Hyperelliptic Curves (Magma extensions) | `math/curve` (`Hyperell`, `JacHyp`: Igusa/Shioda, Cantor Jacobian, 2-Selmer, Chabauty-Coleman, Richelot, Kummer) | `MagmaCrvHyp` | PARI 2.19.1, LMFDB, Magma golden |
| `H138` | Hypergeometric Motives (Magma extensions) | `math/lfun` (`Hgm`: wild primes, Artin & elliptic identifications, Euler factors) | `MagmaHgm` | PARI 2.19.1, LMFDB, Magma golden |
| `H139` | L-Functions (Magma extensions) | `math/lfun` (`LFun`: Dokchitser, twists, tensor products, symmetric powers, zeros, functional eq) | `MagmaLseries` | PARI 2.19.1, FLINT/Arb, Magma golden |
| `H140` | Modular Curves | `math/curve` (`ModCurve`: classical/Atkin/canonical modular polys, $X_0(N)$, Atkin-Lehner, moduli points) | `MagmaCrvMod` | PARI (`polmodular`), Magma golden |
| `H141` | Small Modular Curves | `math/curve` (`SmallModCurve`: built-in small levels + `MathTables` LMFDB hook, $j$-maps, isogeny points) | `MagmaSmallModCrv` | LMFDB, Magma V2.30 golden |
| `H142` | Congruence Subgroups of $\operatorname{PSL}_2(\mathbb{R})$ | `math/modform` (`CongSubgrp`: $\Gamma_0/\Gamma_1/\Gamma(N)$, Farey symbols, fundamental domains, cusps) | `MagmaGrpPSL2` | PARI (`msfarey`), Magma golden |
| `H143` | Arithmetic Fuchsian Groups and Shimura Curves | `math/curve` (`ShimuraCurve`: indefinite quaternion orders, Voight fundamental domains, presentations) | `MagmaGrpPSL2Shim` | Magma V2.30 golden + hyperbolic area |
| `H144` | Modular Forms (Magma extensions) | `math/modform` (`ModForm`: integer & half-integral weight, Hecke, Atkin-Lehner, newforms) | `MagmaModFrm` | PARI 2.19.1, LMFDB, Magma golden |
| `H145` | Modular Symbols (Magma extensions) | `math/modform` (`ModSym`: Manin symbols, periods, modular degree, winding elements, Pollack-Stevens) | `MagmaModSym` | PARI 2.19.1, Magma golden |
| `H146` | Brandt Modules | `math/modform` (`BrandtMod`: definite quaternion orders, Brandt matrices, Hecke, theta series) | `MagmaModBrdt` | PARI, LMFDB, Magma golden |
| `H147` | Supersingular Divisors on Modular Curves | `math/modform` (`ModSS`: supersingular $j$-invariants, Mestre-Oesterl\'e modules, monodromy pairing) | `MagmaModSS` | Magma V2.30 golden + Eichler-Selberg |
| `H148` | Modular Abelian Varieties | `math/modform` (`ModAbVar`: $J_0(N), J_1(N), A_f$, endomorphisms, component groups, Tamagawa, torsion) | `MagmaModAbVar` | LMFDB, Magma V2.30 golden |
| `H149` | Hilbert Modular Forms | `math/modform` (`HilbertMF`: definite & indefinite quaternion algorithms over totally real fields, Hecke) | `MagmaModFrmHil` | LMFDB, Magma V2.30 golden |
| `H150` | Modular Forms over Imaginary Quadratic Fields | `math/modform` (`BianchiMF`: Bianchi cusp forms via Vorono\"i/polyhedral tessellations, Hecke) | `MagmaModFrmBianchi` | LMFDB, Magma V2.30 golden |
| `H151` | Algebraic Modular Forms *(V2.29)* | `math/modform` (`AlgMF`: definite orthogonal/unitary groups, Kneser neighbors, Hecke eigenforms) | `MagmaModFrmAlg` | Magma V2.30 golden + Hecke commutativity |
| `H152` | Admissible Representations of $\operatorname{GL}_2(\mathbb{Q}_p)$ | `math/modform` (`AdmissibleGL2`: local components of classical/Hilbert newforms, Weil-Deligne, conductor) | `MagmaRepLoc` | LMFDB, Magma V2.30 golden |

---

## Acyclic `library.build` Blueprint

```text
lib/math/csa/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/linalg math/nf math/funfield math/ncalg end

lib/math/curve/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/padic math/linalg math/realinf math/group math/nf math/funfield math/scheme math/csa end

lib/math/modform/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact math/realinf math/group math/nf math/csa math/curve end

lib/math/lfun/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/rep math/curve math/modform end

lib/compat/magma/arith/library.build:
  requires collections random rational math/algebra math/data math/poly math/linalg math/realinf math/nf math/funfield math/scheme math/csa math/curve math/modform math/lfun end
```

---

## Algorithmic Specifications by Subsystem

### 1. Quaternion Algebras & Global Orders (`lib/math/csa`, `H95`)
- Extends `CsAlg` with dedicated **Quaternion Algebras (`QuatAlg`)** over
  $\mathbb{Q}$, number fields $K$, and rational/algebraic function fields
  $F(t)$ (Kirschmer-Voight): exact `ramifiedPlaces`, Hilbert norm residue
  symbols, maximal & Eichler orders over $\mathbb{Z}, \mathcal{O}_K,
  \mathbb{F}_q[t]$, **left ideal class sets** (`leftIdealClasses` via
  Brandt/Kneser enumeration + `Lattice.qfIsom` for definite orders and strong
  approximation / Eichler mass formula verification), `rightOrder`,
  `normSpace`, `unitGroup` (finite definite + Fuchsian indefinite), and
  quaternion-conic correspondence.

### 2. Conics, Elliptic Curves, Higher Descents, Function Fields & Genus 1-3 (`lib/math/curve`, `H130`-`H137`)
- **Conics (`Conic`, `H130`):** Rational point existence & finding over
  $\mathbb{Q}$ (Legendre / Simon `QuadForm.solve`), number fields (Hasse-
  Minkowski + norm equations), and $\mathbb{F}_q(t)$; stereographic
  parametrization $\mathbb{P}^1 \xrightarrow{\sim} C$; quaternion algebra
  correspondence.
- **Elliptic Curves Extensions (`Ell`, `EllDescent`, `EllFun`, `H131`-`H134`):**
  - **Small-characteristic finite fields (`H132`):** Satoh's canonical lift &
    AGM/Kedlaya point counting alongside existing SEA; exact abelian group
    structure $E(\mathbb{F}_q) \cong \mathbb{Z}/n_1 \times \mathbb{Z}/n_2$ via
    Weil pairing + BSGS/Pollard rho; isogeny volcanoes & graphs.
  - **Higher Descents & Integral Points (`EllDescent`, `H133`):** Extends
    PARI's 2-descent with Cremona/Fisher/Womack/Stamminger **3-descent**,
    **4-descent**, **8-descent**, **Cassels-Tate pairing** on 2-Selmer /
    4-Selmer elements, $n$-isogeny descents, **Mordell-Weil saturation** over
    $\mathbb{Q}$ and number fields, and Smart/Stroeker-Tzanakis/elliptic-log
    **$S$-integral points** (`integralPoints`, `sIntegralPoints`, returning
    explicit `Decided | Undetermined` with proven/GRH status!).
  - **Elliptic Curves over Function Fields (`EllFun`, `H134`):** Tate's
    algorithm at all finite & infinite places of $K(t)/F$, conductor divisor,
    Kodaira symbols, torsion subgroup, **2-descent over function fields**
    (Ulmer / Creutz), canonical N\'eron-Tate height pairing via intersection
    numbers, and exact $L$-function polynomial $L(E/F, T)$.
- **Genus One Models (`Genus1Model`, `H135`):** Tom Fisher's algorithms for
  genus-1 models of degrees $n = 2$ (binary quartics), $n = 3$ (plane cubics),
  $n = 4$ (quadric intersections in $\mathbb{P}^3$), and $n = 5$ (Pfaffians of
  $5 \times 5$ alternating linear forms): classical invariants $(c_4, c_6)$,
  Hessian, Jacobian elliptic curve, **Cremona-Fisher-Stoll minimisation and
  reduction** (`minimise`, `reduce`), $n$-covering maps, and equivalence.
- **Plane Quartics / Genus 3 (`PlaneQuartic`, `H136`):** Smooth non-
  hyperelliptic genus-3 curves in $\mathbb{P}^2$: **Dixmier-Ohno invariants**,
  Lercier-Ritzenthaler reconstruction from invariants, 28 bitangents,
  automorphism group (`PermGroup` / `MatGroup`), and twist classification.
- **Hyperelliptic Curves & Jacobians (`Hyperell`, `JacHyp`, `H137`):**
  - **Cantor arithmetic** on Mumford representations $(a(x), b(x))$ of
    $\operatorname{Jac}(C)$ over arbitrary `FieldCtx` (all genera $g \ge 2$).
  - **Genus-2 arithmetic (Stoll / Flynn-Smart / Cassels-Flynn):** Igusa,
    Igusa-Clebsch, and Shioda invariants; **Stoll's 2-Selmer group &
    2-descent** on $\operatorname{Jac}(C)$ (`twoSelmerGroup`); **Chabauty0 &
    Chabauty-Coleman** (`chabauty`) computing provably complete rational point
    sets when $r < g$ using $p$-adic Coleman integrals over `lib/math/padic`;
    **Kummer surface** models & canonical height bounds; **Richelot
    $(2,2)$-isogenies**; and analytic Jacobians bridged cleanly to Pillar 6's
    `RiemannSurf`.

### 3. Modular & Shimura Curves, Congruence Subgroups & Higher Modular Forms (`lib/math/modform` & `lib/math/curve`, `H140`-`H152`)
- **Modular Curves & Congruence Subgroups (`ModCurve`, `SmallModCurve`, `CongSubgrp`, `H140`-`H142`):**
  Classical, Atkin, and canonical modular polynomials $\Phi_N$, models of
  $X_0(N)$ and $X_1(N)$, Atkin-Lehner involutions, moduli/isogeny point
  interpretation, built-in small modular curve database ($N \le 40$) +
  `MathTables.lmfdbHook`; $\Gamma_0(N), \Gamma_1(N), \Gamma(N)$ Farey symbols,
  cusps, elliptic points, fundamental domains, and $\operatorname{PSL}_2(\mathbb{Z})$
  word decomposition.
- **Arithmetic Fuchsian Groups & Shimura Curves (`ShimuraCurve`, `H143`):**
  John Voight's algorithm for indefinite quaternion orders over totally real
  fields: normalized Dirichlet **fundamental domain** in $\mathcal{H}$ via
  certified `RealBall`/`ComplexBall`, side-pairing generators, finite
  presentation (`FpGroup`!), signature $(g; e_1, \dots, e_r)$, and hyperbolic
  area check via Eichler's volume formula.
- **Brandt & Supersingular Modules (`BrandtMod`, `ModSS`, `H146`-`H147`):**
  Pizer/Kohel Brandt matrices from definite quaternion ideal classes
  (`QuatAlg.leftIdealClasses`), Hecke decomposition, theta series of norm
  forms; Mestre-Oesterl\'e supersingular $j$-invariant modules over
  $\mathbb{F}_{p^2}$ with monodromy pairing & Hecke operators.
- **Modular Abelian Varieties (`ModAbVar`, `H148`):** William Stein's modular
  abelian varieties $J_0(N), J_1(N), A_f$ backed by `ModSym` homology lattices:
  isogeny decomposition, endomorphism rings, intersection/component groups,
  Tamagawa numbers, rational torsion bounds (Ogg/Mazur + Frobenius traces),
  and $L$-series (`LFun`).
- **Hilbert, Bianchi & Algebraic Modular Forms (`HilbertMF`, `BianchiMF`, `AlgMF`, `H149`-`H151`):**
  - **Hilbert Modular Forms (`H149`):** Demb\'el\'e-Donnelly-Voight definite
    quaternion algorithm (and indefinite / Shimura-curve homology where narrow
    class/degree requires it) over totally real fields $F$: Hecke operators
    $T_\mathfrak{p}$, Atkin-Lehner involutions, newform eigenbases.
  - **Bianchi Modular Forms (`H150`):** Bianchi cusp forms over imaginary
    quadratic fields $K = \mathbb{Q}(\sqrt{-d})$ via **Vorono\"i / hyperbolic
    polyhedral tessellations** of $\mathcal{H}_3$ (Cremona / Gunnells-Yasaki),
    edge/face homology via `SparseExactCore`, Hecke operators, and newform
    decomposition.
  - **Algebraic Modular Forms (`H151` -- V2.29):** Assaf-Greenberg-Hein-Voight
    algorithms on definite orthogonal & unitary groups over $\mathbb{Q}$ and
    totally real fields using **Kneser $p$-neighbor graphs** on lattice genera
    (shared directly with Pillar 8 `Lattice`/`NfLattice`!), Hecke operators,
    and eigenform decomposition.
- **Admissible Representations of $\operatorname{GL}_2(\mathbb{Q}_p)$ (`AdmissibleGL2`, `H152`):**
  Loeffler-Weinstein local component classification (`localComponent`) of
  classical and Hilbert newforms into principal series, Steinberg/special,
  and supercuspidal types, Weil-Deligne parameters (`LocalGalRep`), and
  conductors.
- **Extended Motivic $L$-Functions & HGM (`LFun`, `Hgm`, `H138`-`H139`):**
  Extends `lib/math/lfun` with Magma's general tensor products, symmetric
  powers, Artin representations (`ArtinRep`), elliptic curves over function
  fields, Hilbert/Bianchi/algebraic modular forms, and HGM wild-prime
  identification.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracles:**
  - **PARI/GP 2.19.1 & FLINT 3 / Arb**: quaternion algebras, conics, elliptic
    curves, SEA, pairings, Tate reduction, modular forms/symbols, $L$-series,
    HGM, genus-2 Igusa & Kedlaya.
  - **LMFDB Golden Fixtures (`tests/external/magma/golden/lmfdb_*.tsv`)**:
    elliptic curves over number fields, genus-2 curves & 2-Selmer/Chabauty,
    plane quartics, Hilbert modular forms, Bianchi modular forms, local
    $\operatorname{GL}_2(\mathbb{Q}_p)$ components.
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/arith-mod.json`):**
  3/4/8-descent & Cassels-Tate, Fisher degree 2-5 genus-1 models, Dixmier-Ohno
  plane quartics, elliptic curves over $\mathbb{F}_q(t)$, Voight Fuchsian
  fundamental domains, Brandt & supersingular modules, `ModAbVar` component
  groups, V2.29 orthogonal algebraic modular form Hecke eigenvalues.
- **Self-Verifiers:** Eichler mass formula $\sum 1/|\mathcal{O}_i^\times| = \operatorname{mass}$
  for quaternion ideal classes & Kneser genera; Hecke commutativity
  $T_\mathfrak{p} T_\mathfrak{q} = T_\mathfrak{q} T_\mathfrak{p}$ across
  Brandt/Hilbert/Bianchi/Algebraic MFs; hyperbolic area formula for Fuchsian
  fundamental domains; Cantor Jacobian associativity & torsion verification;
  functional equation `LFun.checkFeq` on every new motivic $L$-series.
- **16 MiB Bomb Bounds:** High-level Brandt/Hilbert/Bianchi spaces, huge
  $S$-integral search bounds, and deep $n$-descent searches terminate cleanly
  with `Undetermined` or `MathError.Budget` inside 16 MiB fixed heap.

---

## Milestone DAG (`P7.M0`-`P7.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P7.M0** | Draft and verify verbatim extended `lib/math/{csa,curve,modform,lfun}/*_sig.sml` and `lib/compat/magma/arith/*_sig.sml` with `rune --typecheck-only` & `runedoc --lint` | `P2.M7`, `P5.M8`, `P6.M8` |
| **P7.M1** | `lib/math/csa`: `QuatAlg` extensions (`H95`: global/function-field orders, left ideal classes, Eichler mass, unit groups) + `Conic` (`H130`) | `P7.M0` |
| **P7.M2** | `lib/math/curve` elliptic & genus-1: small-char Satoh/AGM (`H131`-`H132`), `EllDescent` 3/4/8-descent + Cassels-Tate + $S$-integral (`H133`), `EllFun` (`H134`), `Genus1Model` (`H135`) | `P7.M1` |
| **P7.M3** | `lib/math/curve` higher genus & modular curves: `PlaneQuartic` (`H136`), `JacHyp` Cantor + 2-Selmer + Chabauty-Coleman + Richelot + Kummer (`H137`), `ModCurve` & `SmallModCurve` (`H140`-`H141`), `ShimuraCurve` (`H143`) | `P7.M2` |
| **P7.M4** | `lib/math/modform` classical/quaternionic: `CongSubgrp` (`H142`), `ModForm`/`ModSym` Magma ext (`H144`-`H145`), `BrandtMod` (`H146`), `ModSS` (`H147`), `ModAbVar` (`H148`) | `P7.M1`, `P7.M3` |
| **P7.M5** | `lib/math/modform` higher & local: `HilbertMF` (`H149`), `BianchiMF` (`H150`), `AlgMF` (`H151` -- V2.29), `AdmissibleGL2` (`H152`) | `P7.M4` |
| **P7.M6** | `lib/math/lfun` extensions (`H138`-`H139`: Artin, function-field, Hilbert/Bianchi/algebraic MF, tensor products, symmetric powers) | `P7.M5` |
| **P7.M7** | Typed `lib/compat/magma/arith` facade (`MagmaAlgQuat`, `MagmaCrvCon`, `MagmaCrvEll*`, `MagmaCrvG1`, `MagmaCrvG3`, `MagmaCrvHyp`, `MagmaCrvMod`, `MagmaSmallModCrv`, `MagmaGrpPSL2*`, `MagmaModFrm*`, `MagmaModSym`, `MagmaModBrdt`, `MagmaModSS`, `MagmaModAbVar`, `MagmaRepLoc`, `MagmaHgm`, `MagmaLseries`) | `P7.M6` |
| **P7.M8** | Pillar 7 vertical-slice verification gate: PARI/FLINT/LMFDB/Magma-golden `magmaconf`, `props.sml`, 16 MiB bombs, `runedoc`, `make check-docs` | `P7.M7` |
