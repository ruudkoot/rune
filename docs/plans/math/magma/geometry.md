# Pillar 6 Roadmap: Algebraic Geometry, Polytopes, Incidence Geometry & Topology (`lib/math/scheme`, `lib/math/polytope`, `lib/math/topology` & `lib/compat/magma/geom`)

Sub-roadmap of [../magma.md](../magma.md) (`P6`). Implements all **12** Magma
V2.30 chapters across **Parts XV, XVIII & XIX**: all **8** Algebraic Geometry
chapters (`H122`-`H129`), **1** Topology chapter (`H153` *Simplicial Complexes*),
and all **3** Geometry chapters (`H154`-`H156`: *Finite Planes*, *Incidence
Geometry*, *Convex Polytopes and Polyhedra*), reusing `lib/simplex` directly
for exact rational polyhedral feasibility and LP duality.

Depends on: **Pillar 1** (`lib/math/group`), **Pillar 4** (`lib/math/commalg`),
**Pillar 5** (`lib/math/funfield`, `lib/math/nf`), `lib/math/realinf`, and
lightweight `lib/simplex` (`collections`, `rational`).

---

## Magma V2.30 Chapter Coverage Ledger (`12` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules | `lib/compat/magma/geom` | Primary Oracles |
|---|---|---|---|---|
| `H122` | Schemes | `math/scheme` (`Scheme`, `SchemeMap`, `LinearSystem`) | `MagmaScheme` | Singular 4.3.2, Magma golden |
| `H123` | Coherent Sheaves | `math/scheme` (`Sheaf`) | `MagmaSheaf` | Singular 4.3.2, Magma golden |
| `H124` | Algebraic Curves | `math/scheme` (`AlgCurve`) | `MagmaCrv` | Singular 4.3.2, Magma V2.30 golden |
| `H125` | Resolution Graphs and Splice Diagrams | `math/scheme` (`ResGraph`) | `MagmaGrphRes` | Singular (`resolve`), Magma golden |
| `H126` | Algebraic Surfaces | `math/scheme` (`AlgSurface`) | `MagmaAlgSrf` | Singular, Magma V2.30 golden |
| `H127` | Riemann Surfaces | `math/scheme` (`RiemannSurf`) | `MagmaRieSrf` | FLINT/Arb, PARI, Magma golden |
| `H128` | Hilbert Series of Polarised Varieties | `math/scheme` (`PolarisedVar`) | `MagmaGrdRng` | Magma V2.30 golden + Hilbert self-check |
| `H129` | Toric Varieties | `math/scheme` (`ToricVar`) | `MagmaToric` | Polymake, Normaliz, Magma golden |
| `H153` | Simplicial Complexes | `math/topology` (`SimplicialCpx`) | `MagmaSmpCpx` | Polymake, Magma golden + Euler check |
| `H154` | Finite Planes | `math/polytope` (`FinitePlane`) | `MagmaPlane` | GAP 4.12.1, Magma golden |
| `H155` | Incidence Geometry | `math/polytope` (`IncidenceGeom`) | `MagmaIncGeom` | GAP 4.12.1, Magma golden |
| `H156` | Convex Polytopes and Polyhedra | `math/polytope` (`Polytope`, `Cone`, `Polyhedron`) | `MagmaPolyhedra` | Normaliz, Polymake, Magma golden |

---

## Acyclic `library.build` Blueprint

```text
lib/math/topology/library.build (NEW):
  requires collections rational math/algebra math/linalg sparse/exact end
  (* Pure boundary-matrix SNF/RREF homology over Z and FieldCtx *)

lib/math/polytope/library.build (NEW):
  requires collections random rational simplex math/algebra math/nt math/poly math/linalg sparse/exact math/group end
  (* Reuses lib/simplex for exact rational LP/feasibility/redundancy; ZERO lib/io *)

lib/math/scheme/library.build (NEW):
  requires collections random rational math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/group math/commalg math/nf math/funfield math/polytope end
  (* Connects PolyIdeal/PModule + AlgFunField/RiemannRoch + Polytope/Cone/Fan + RealBall/ComplexBall *)

lib/compat/magma/geom/library.build:
  requires collections random rational math/algebra math/data math/poly math/linalg math/commalg math/funfield math/topology math/polytope math/scheme end
```

---

## Algorithmic Specifications by Subsystem

### 1. Simplicial Complexes & Homology (`lib/math/topology`, `H153`)
- Immutable sorted-simplex representation (`SimplicialCpx`) stored by maximal
  facets + face lattice; `dimension`, `faces`, `fVector`, `hVector`,
  `eulerCharacteristic`, `link`, `star`, `cone`, `suspension`, `join`,
  `product`, `barycentricSubdivision`, `alexanderDual`, `isPure`,
  `isFlagComplex`, `isCohenMacaulay` (Reisner criterion).
- Standard constructors: spheres $S^n$, balls, tori, $\mathbb{R}P^2$, Klein
  bottle, lens spaces, order complexes of posets, flag/clique complexes from
  `lib/graph`, Vietoris-Rips & \v{C}ech complexes.
- **Exact Boundary Matrices & Homology:** Sparse boundary matrices
  $\partial_k : C_k \to C_{k-1}$ in `SparseExactCore.csr`; integral homology
  $H_k(X; \mathbb{Z})$ via `SparseExactCore.sparseSnfInt` -> `AbelianGroup.t`
  (free Betti rank + ascending torsion invariants!); field homology/cohomology
  $H_k(X; F)$, $H^k(X; F)$ via `SparseExactCore.rank`; simplicial maps &
  induced maps on homology (`MathMap.hom`).

### 2. Convex Polytopes, Cones, Polyhedra & Finite Incidence Geometry (`lib/math/polytope`, `H154`-`H156`)
- **Cones, Polytopes & Polyhedra (`Polytope`, `Cone`, `Polyhedron`, `H156`):**
  - Dual $V$-representation (vertices + rays + lineality) and $H$-representation
    (inequalities + equations) over $\mathbb{Q}$ and $\mathbb{Z}$ via **Fukuda-
    Prodon Double Description (DD) / Motzkin-Burger** with exact rational
    redundancy elimination backed by `lib/simplex` (`RationalSimplex`).
  - Face lattice, `fVector`, `dimension`, `isFullDimensional`, `isSimplicial`,
    `isSimple`, `isSmooth`, `isReflexive`, `isCanonical`, `isTerminal`,
    `dual`/`polar`, `minkowskiSum`, `intersection`, `convexHull`,
    `triangulation` (placing/pulling/regular), exact rational `volume`,
    **lattice points (`points`)** (branch-and-bound + HNF slicing),
    **Hilbert basis** of pointed cones (Normaliz-style primal/dual algorithm),
    **Ehrhart polynomial & Ehrhart series** (via triangulation + Brion/
    Barvinok generating function or exact interpolation from dilated counts),
    and built-in 2D reflexive polygon (16 polygons) / small 3D tables +
    `MathTables.polytopeHook` for PALP / Kreuzer-Skarke reflexive polytopes.
- **Finite Planes (`FinitePlane`, `H154`):** Projective planes $\mathrm{PG}(2, q)$
  and affine planes $\mathrm{AG}(2, q)$ over `FiniteField`, non-Desarguesian
  planes (Hughes, Hall, Moulton, nearfield-derived translation planes via
  Pillar 0's `NearField`!), point/line incidence matrices, ovals/hyperovals,
  unitals, Baer subplanes, central collineations, and full `collineationGroup`
  (via `PermGroup` / nauty bridge).
- **Incidence Geometry (`IncidenceGeom`, `H155`):** Buekenhout-Tits incidence
  geometries and **coset geometries** $\Gamma(G; (G_i)_{i \in I})$ over
  `lib/math/group`, rank, type function, `residue`, `diagram` (Buekenhout
  gonalities $g_{ij}, d_{ij}$), `isConnected`, `isResiduallyConnected`,
  `isThin`/`isFirm`/`isThick`, `isFlagTransitive`, `automorphismGroup`
  (Leemans).

### 3. Schemes, Coherent Sheaves, Curves, Surfaces, Riemann Surfaces & Toric Varieties (`lib/math/scheme`, `H122`-`H129`)
- **Schemes & Morphisms (`Scheme`, `SchemeMap`, `LinearSystem`, `H122`):**
  - Ambient spaces: affine $\mathbb{A}^n_K$, ordinary projective
    $\mathbb{P}^n_K$, weighted projective $\mathbb{P}(w_0, \dots, w_n)$, and
    product-projective $\mathbb{P}^{n_1} \times \cdots \times \mathbb{P}^{n_r}$
    over any `FieldCtx`.
  - Scheme subvarieties defined by `PolyIdeal` (saturated homogeneous ideals
    for projective/weighted/product ambients), `dimension`, `degree`,
    `arithmeticGenus`, `isReduced`, `isIrreducible`, `irreducibleComponents`
    (via Pillar 4 primary decomposition), `singularSubscheme`, `isNonsingular`
    (Jacobian criterion), `intersection`, `union`, `difference`, `blowup`
    (Rees algebra elimination), `linearSystem` (base locus, sections),
    `divisor`, `rationalPoints` (over $\mathbb{F}_q$), `pointSearch` (bounded
    height over $\mathbb{Q}$), V2.30 `pointsOverAlgebraicClosure` (via
    `AlgClosure`), and `SchemeMap` (polynomial/rational maps, `image`,
    `pullback`, `inverse`, `isInvertible`, graph closure).
- **Coherent Sheaves (`Sheaf`, `H123`):** Coherent sheaves on projective
  schemes represented by finitely generated graded `PModule`s (modulo finite-
  length saturation `saturateSheaf`), `structureSheaf`, `canonicalSheaf`
  ($\operatorname{Ext}^c_S(S/I, S(-n-1))$), Serre twist $\mathcal{F}(n)$,
  `globalSectionSubmodule`, **Serre-Grothendieck sheaf cohomology
  $h^i(\mathcal{F}(n))$** via local duality + minimal free resolutions
  (`PModule.minimalFreeResolution`), `sheafHoms`, and Cartier/Weil divisor-to-
  sheaf correspondence.
- **Algebraic Curves & Resolution Graphs (`AlgCurve`, `ResGraph`, `H124`-`H125`):**
  - Bridges `Scheme` directly to Pillar 5's `AlgFunField` (function field of
    irreducible curve $C$): geometric `genus`, arithmetic genus, singular
    points & multiplicities, `places`, `divisorGroup`, `riemannRochSpace`,
    `canonicalMap` & `canonicalImage` (non-hyperelliptic canonical embedding,
    hyperelliptic detection), V2.30 `weierstrassPoints`, `automorphismGroup`,
    `isIsomorphic`, and **rational curve parametrization** (adjoint linear
    systems -> conic -> $\mathbb{P}^1$).
  - **Resolution Graphs & Splice Diagrams (`ResGraph`, `H125`):** Embedded
    desingularization of plane curve singularities via iterated point blow-ups
    and Newton-Puiseux branch expansions (`NewtonPoly`), dual resolution graph
    with self-intersection numbers & multiplicities, Eisenbud-Neumann **splice
    diagrams**, and local intersection matrices.
- **Algebraic Surfaces (`AlgSurface`, `H126`):** Surface invariants ($p_g, q,
  K^2, \chi$), **Beck-Schicho formal desingularization** (`resolveSing`),
  adjoint linear systems, `canonicalMap`, **Kodaira-Enriques classification**
  (`kodairaEnriquesType`), minimal model contraction of $(-1)$-curves,
  **Del Pezzo surfaces** (degrees $1 \dots 9$, anticanonical models, lines,
  parametrization / conic bundles), rational surface parametrization, and K3
  surface models.
- **Numerical Riemann Surfaces (`RiemannSurf`, `H127`):** Christian Neurohr's
  certified algorithm over `ComplexBall` / `BallCalc` (`lib/math/realinf`):
  branch points & monodromy permutation representation of plane curve $f(x,y)=0$,
  Tretkoff-Tretkoff canonical symplectic homology basis, certified Gauss-
  Legendre / double-exponential integration of holomorphic differentials
  $\omega_1, \dots, \omega_g$ along cycles -> certified **big and small
  period matrices** $\Omega, \tau$, certified **Abel-Jacobi map**, and
  numerical **endomorphism ring & Rosati involution** via `Lattice.linDep`.
- **Hilbert Series of Polarised Varieties (`PolarisedVar`, `H128`):**
  Brown-Kasprzyk orbifold Riemann-Roch formulas, **baskets of cyclic quotient
  singularities** (`Basket`), K3 / Fano 3-fold / Calabi-Yau 3-fold Hilbert
  series & `hilbertNumerator`, and built-in canonical graded ring families.
- **Toric Varieties (`ToricVar`, `H129`):** Brown-Kasprzyk toric geometry over
  `Polytope`/`Cone`: fans (`Fan`), dual lattice pairs $(N, M)$, Cox homogeneous
  coordinate rings (`MPoly`), toric Weil & Cartier divisors, divisor class
  group & Picard group (`AbelianGroup`), `riemannRochBasis` (from lattice
  points of section polytope $P_D$!), `isSmooth`, `isSimplicial`, `isComplete`,
  `isProjective`, `isFano`, `moriCone`, `nefCone`, toric `resolution`
  (star subdivisions), and `toricMap`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracles:**
  - **Normaliz & Polymake** (`/usr/bin/normaliz`, `/usr/bin/polymake`):
    convex polytopes, cones, fans, Ehrhart polynomials, Hilbert bases, lattice
    points, duals, simplicial homology, toric variety smoothness/Fano/Mori cone.
  - **Singular 4.3.2**: scheme dimension/degree/components, blowups, coherent
    sheaf cohomology, curve genera, singularity resolution.
  - **GAP 4.12.1**: finite plane collineation groups, coset geometry diagrams.
  - **FLINT/Arb & PARI**: Riemann surface period matrices (cross-checked on
    hyperelliptic curves against `Hyperell.periods`).
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/geometry.json`):**
  Weighted projective schemes, sheaf cohomology tables, Del Pezzo degree 1-9
  parametrizations, Neurohr non-hyperelliptic genus-3/4 period matrices,
  Brown-Kasprzyk polarised K3/Fano baskets, splice diagrams, Hughes/Hall
  finite planes.
- **Self-Verifiers:** Riemann-Roch & Euler characteristic identities
  ($\sum (-1)^k \dim H_k = \sum (-1)^k f_k$); Riemann period relations
  $\tau = \tau^T, \operatorname{Im}(\tau) \succ 0$; polytope Euler-Poincar\'e
  & Ehrhart reciprocity; toric $\dim H^0(X, \mathcal{O}(D)) = |P_D \cap M|$;
  scheme map pullback/composition laws.
- **16 MiB Bomb Bounds:** High-dimensional DD polytope vertex-explosion bombs,
  non-terminating blowups, and oversized sheaf-cohomology twists halt cleanly
  under `SchemeBudget` / `PolytopeBudget` inside 16 MiB fixed heap.

---

## Milestone DAG (`P6.M0`-`P6.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P6.M0** | Draft and verify verbatim `lib/math/{topology,polytope,scheme}/*_sig.sml` and `lib/compat/magma/geom/*_sig.sml` with `rune --typecheck-only` & `runedoc --lint` | `P1.M8`, `P4.M8`, `P5.M8` |
| **P6.M1** | `lib/math/topology`: `SimplicialCpx` (`H153`: facets, operations, integral & field homology) | `P6.M0` |
| **P6.M2** | `lib/math/polytope`: `Cone`, `Polytope`, `Polyhedron` (`H156`: DD over `lib/simplex`, Hilbert basis, Ehrhart, lattice points, reflexive + `MathTables.polytopeHook`) | `P6.M0` |
| **P6.M3** | `lib/math/polytope`: `FinitePlane` (`H154`), `IncidenceGeom` (`H155`) | `P6.M2` |
| **P6.M4** | `lib/math/scheme` core: `Scheme`, `SchemeMap`, `LinearSystem` (`H122`), `Sheaf` (`H123`), `ToricVar` (`H129`), `PolarisedVar` (`H128`) | `P6.M2` |
| **P6.M5** | `lib/math/scheme` curves & resolution: `AlgCurve` (`H124`), `ResGraph` (`H125`), `RiemannSurf` (`H127`: Neurohr certified balls) | `P6.M4` |
| **P6.M6** | `lib/math/scheme` surfaces: `AlgSurface` (`H126`: formal desingularization, Kodaira-Enriques, Del Pezzo 1-9, K3, rational surfaces) | `P6.M5` |
| **P6.M7** | Typed `lib/compat/magma/geom` facade (`MagmaScheme`, `MagmaSheaf`, `MagmaCrv`, `MagmaGrphRes`, `MagmaAlgSrf`, `MagmaRieSrf`, `MagmaGrdRng`, `MagmaToric`, `MagmaSmpCpx`, `MagmaPlane`, `MagmaIncGeom`, `MagmaPolyhedra`) | `P6.M1`, `P6.M3`, `P6.M6` |
| **P6.M8** | Pillar 6 vertical-slice verification gate: Normaliz/Polymake/Singular/GAP/PARI/Magma-golden `magmaconf`, `props.sml`, 16 MiB bombs, `runedoc`, `make check-docs` | `P6.M7` |
