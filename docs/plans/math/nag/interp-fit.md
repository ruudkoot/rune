# Pillar 4 Roadmap: Multivariate Interpolation & Curve/Surface Fitting (`lib/math/interp`, `lib/math/float/Spline` & `lib/compat/nag/interp`)

Sub-roadmap of [../nag.md](../nag.md) (`P4`). Creates Rune's pure-SML
multivariate interpolation and approximation library (**`lib/math/interp`**)
and completes 1D spline additions in `lib/math/float/Spline` to deliver full
NAG Mark 31.1 parity for Chapters **`E01`** (*Interpolation*) and **`E02`**
(*Curve and Surface Fitting*), paired with **`lib/compat/nag/interp`**.

Depends on: **Pillar 0** (`RealVector.vector` `Spline`, `Geom2dError`,
`MeshError`), **Pillar 1** (`PolyRoots`, `Integrate`), and **Pillar 2**
(`Lapack` dense/banded LS & SVD; $L_1$/$L_\infty$ LP option integrates cleanly
with `lib/simplex` and later Pillar 7 `lib/math/opt`).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`2` Chapters)

| Ch | NAG Mark 31.1 Scope | Layer 1 Modules (`lib/math/interp` + `math/float`) | `lib/compat/nag/interp` | Primary Oracles |
|---|---|---|---|---|
| `E01` | 1D rational/barycentric/Hermite/cubic/monotonic splines (`e01ae`/`ba`/`be`-`bh`); 2D bicubic/B-spline on rectangular grid (`e01da`); 2D/3D/nD scattered data via **modified Shepard** (`e01sa`/`sb`/`sg`/`sh`/`tg`/`th`/`zg`/`zh`), **RBF / multiquadric / thin-plate** (`e01zm`), **Delaunay linear & Clough-Tocher $C^1$** | `math/float/Spline` + `lib/math/interp` (`Interp1d`, `InterpGrid`, `InterpScattered`) | `NagE01` | `SciPy.interpolate`, R `splines`, exact polynomial reproduction |
| `E02` | 1D/2D **FITPACK weighted least-squares & automatic-knot smoothing B-spline curves & surfaces** + derivatives/integrals (`e02ba`-`bg`, `e02ca`-`dd`); **constrained B-spline fitting**; **1D/2D Chebyshev series** fit/eval/deriv/integ (`e02ad`-`ak`); **$L_1$ & $L_\infty$ minimax Remez** polynomial fitting (`e02al`, `e02ga`, `e02gc`); **`f64` Pad\'e & AAA rational approximants** (`e02ra`, `e02rb`) | `lib/math/interp` (`BSplineFit`, `ChebFit`, `MinimaxFit`, `RationalApprox`) | `NagE02` | `SciPy.interpolate` (`FITPACK`), `NumPy.polynomial.chebyshev`, `mpmath.pade`, equioscillation checks |

---

## Acyclic `library.build` Blueprint

```text
lib/math/interp/library.build:
  requires collections random math/algebra math/float tensor geom2d mesh simplex pretty pretty/repl end
  exports (signature INTERP_ERROR, structure InterpError,
           signature INTERP_LIMITS, structure InterpLimits,
           signature INTERP_1D, structure Interp1d,
           signature INTERP_GRID, structure InterpGrid,
           signature INTERP_SCATTERED, structure InterpScattered,
           signature BSPLINE_FIT, structure BSplineFit,
           signature CHEB_FIT, structure ChebFit,
           signature MINIMAX_FIT, structure MinimaxFit,
           signature RATIONAL_APPROX, structure RationalApprox,
           signature INTERP_PRETTY, structure InterpPretty,
           signature INTERP_REPL, structure InterpRepl)
  (* STRICTLY ZERO lib/io, ZERO lib/compress, ZERO compat/* *)

lib/compat/nag/interp/library.build:
  requires collections math/algebra math/float tensor math/interp end
  exports (signature NAG_E01, structure NagE01,
           signature NAG_E02, structure NagE02)
```

---

## SML '97 Design Principles & Conventions

1. **Canonical `<Lib>Error` & `<Lib>Limits` (`D4`):** `InterpError.Error`
   (`InvalidConfig`, `InvalidInput`, `UnsortedNodes`, `DuplicateNodes`,
   `InsufficientData`, `SingularSystem`, `ConvergenceFailure`, `LimitExceeded`,
   `NonFiniteInput`) and `InterpLimits.t` (`maxNodes`, `maxDim`, `maxDegree`,
   `maxKnots`, `maxIter`, `maxCells : IntInf.int`), tagged `Area: Numerical
   computing and statistics`.
2. **Reuse Existing Geometry & Spline Cores:** Reuse `lib/math/float/Spline`
   for Cox-de Boor B-spline evaluation and 1D cubics, `lib/geom2d/Geom2dMesh`
   for exact 2D Delaunay triangulation & Voronoi cells, `lib/mesh/MeshHull` for
   3D Delaunay tetrahedralization, and `lib/simplex` for exact $L_1$/$L_\infty$
   fitting -- zero duplicated triangulators or Cox-de Boor kernels.
3. **Immutable Fitted Interpolants:** Every interpolant (`InterpGrid.t`,
   `InterpScattered.t`, `BSplineFit.curve`, `BSplineFit.surface`,
   `ChebFit.poly1d`, `ChebFit.poly2d`, `RationalApprox.t`) is an immutable
   value supporting `eval`, `evalBatch : Tensor.f64 -> Tensor.f64`, `grad`, and
   `integrate` where defined.

---

## Algorithmic Specifications by Subsystem

### 1. 1D Advanced Interpolation (`Interp1d`, `E01`)
- **Barycentric Lagrange & Chebyshev-Node Interpolation:** Berrut-Trefethen
  second barycentric formula ($O(n)$ eval, zero Runge blowup on Chebyshev nodes).
- **Floater-Hormann Rational Interpolation (`barycentricRational`):** Pole-free
  arbitrary-order $d$ rational interpolation on arbitrary distinct nodes.
- **General Osculatory Hermite (`hermite`, `e01ae`):** Divided-difference
  Newton-Hermite interpolation matching arbitrary derivative orders at each
  node, plus arbitrary-degree 1D interpolating B-splines (`not-a-knot` /
  prescribed derivatives via banded `Lapack.solveBanded`).

### 2. 2D & nD Gridded Interpolation (`InterpGrid`, `E01`)
- **Regular Grid Interpolator:** Arbitrary-dimension separable nearest,
  multilinear, bicubic (Catmull-Rom / Keys / exact $C^2$ tensor-product cubic
  spline `e01da`), and arbitrary-degree tensor-product B-spline interpolation
  with exact partial derivatives $\partial_{x_i}$ and definite integration over
  axis-aligned boxes.

### 3. 2D/3D/nD Scattered Data Interpolation (`InterpScattered`, `E01`)
- **Modified Quadratic & Cubic Shepard (`e01sg`/`sh`/`tg`/`th`/`zg`/`zh`):**
  Renka (ACM TOMS 660 / 661 / 790) local quadratic/cubic nodal functions via
  weighted least squares over $N_q$ nearest neighbors blended with compactly
  supported Franke-Little weights over $N_w$ neighbors + analytical gradients,
  backed by a pure KD-tree / cell spatial index for $O(\log n)$ queries.
- **Radial Basis Functions (`e01zm`):** Thin-plate spline ($r^2 \ln r$),
  multiquadric ($\sqrt{r^2 + c^2}$), inverse multiquadric, Gaussian, polyharmonic
  ($r^{2k-1}$ / $r^{2k}\ln r$), and compactly supported Wendland $C^2/C^4$ RBFs
  augmented with polynomial reproduction terms (degree $0, 1, 2$) solved via
  symmetric indefinite `Lapack.ldlt`.
- **Triangulation-Based 2D/3D (`delaunayLinear`, `cloughTocher2d`, `naturalNeighbor2d`):**
  2D/3D piecewise linear over `Geom2dMesh.delaunay` / `MeshHull`, **$C^1$
  Clough-Tocher macro-element** cubic interpolation (Alfeld / Renka-Cline
  gradient estimation), and Sibson natural-neighbor interpolation over clipped
  Voronoi cells.

### 4. FITPACK B-Spline Curve & Surface Fitting (`BSplineFit`, `E02`)
- **Fixed-Knot Weighted Least-Squares (`e02ba`, `e02da`):** Banded Householder
  QR (Givens reduction on observation matrix) for 1D B-spline curves and
  tensor-product 2D B-spline surfaces with rank-deficient SVD fallback.
- **Dierckx FITPACK Automatic-Knot Smoothing Splines (`e02be`, `e02dd`):**
  Adaptive knot insertion minimizing $\int (s^{(k)})^2\,dx$ subject to
  weighted residual $\sum w_i (y_i - s(x_i))^2 \le S$ via rational-interpolation
  root finding for the smoothing parameter $p$ (matching Dierckx 1993 / SciPy
  `splrep` / `bisplrep`), plus exact evaluation, arbitrary-order derivatives,
  and definite integrals (`e02bb`-`bd`, `e02db`-`df`).
- **Shape-Constrained B-Spline Fitting:** Non-negative, monotone, convex, and
  endpoint-clamped B-spline regression via quadratic programming / active-set
  projection.

### 5. Chebyshev Series, $L_1$/$L_\infty$ Minimax & Pad\'e/AAA (`ChebFit`, `MinimaxFit`, `RationalApprox`, `E02`)
- **1D & 2D Chebyshev Series (`e02ad`-`ak`):** Clenshaw evaluation, Forsythe
  orthogonal polynomial weighted least squares, exact Chebyshev differentiation
  & integration recurrences, and Chebyshev-to-monomial conversion.
- **$L_1$ & $L_\infty$ Discrete/Continuous Minimax Fitting (`e02al`, `e02ga`, `e02gc`):**
  Barrodale-Roberts simplex for discrete $L_1$ and $L_\infty$ linear regression,
  plus the **second Remez exchange algorithm** for continuous Chebyshev
  minimax approximation on $[a, b]$ with equioscillation error certificate.
- **Float Pad\'e & AAA Rational Approximation (`e02ra`, `e02rb`):**
  SVD-stabilized **Robust Pad\'e** (Gonnet-G\"uttel-Trefethen 2013, immune to
  Froissart doublets) and **Nakatsukasa-S\`ete-Trefethen AAA algorithm** for
  real/complex rational approximation on arbitrary sets.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p4`):**
  - `SciPy.interpolate`: `BarycentricInterpolator`, `RegularGridInterpolator`,
    `RBFInterpolator`, `CloughTocher2DInterpolator`, `splrep`/`splev`/`splint`,
    `bisplrep`/`bisplev`, `pade`.
  - `NumPy.polynomial.chebyshev` & R `splines`.
  - Self-verifiers: exact reproduction of degree-$k$ polynomials on scattered
    and gridded data, $C^1$/$C^2$ continuity at knots and triangle edges,
    Remez equioscillation alternation sign & amplitude check, and AAA max-error
    certificate.
- **16 MiB Fixed-Heap Bombs:** Collinear/duplicate scattered sites, excessive
  knot/grid sizes exceeding `InterpLimits.strict`, and high-degree ill-conditioned
  Pad\'e/Remez bombs raise `InterpError.Error` cleanly without OOM.

---

## Milestone DAG (`P4.M0`-`P4.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P4.M0** | Draft and verify verbatim `*_sig.sml` headers for `lib/math/interp` and `lib/compat/nag/interp` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P1.M3`, `P2.M2` |
| **P4.M1** | Implement `InterpError`, `InterpLimits`, `Interp1d` (barycentric, Floater-Hormann, Hermite, arbitrary-degree B-spline), and `InterpGrid` (nD multilinear/bicubic/tensor B-spline) | `P4.M0` |
| **P4.M2** | Implement `InterpScattered` (KD-tree spatial index, Renka modified Shepard 2D/3D/nD, RBF thin-plate/multiquadric/Wendland, Delaunay linear, Clough-Tocher $C^1$, natural neighbor) | `P4.M1` |
| **P4.M3** | Implement `BSplineFit` (fixed-knot banded QR 1D/2D, Dierckx FITPACK automatic-knot smoothing curves & surfaces, derivatives, integrals, shape constraints) | `P4.M1` |
| **P4.M4** | Implement `ChebFit` (1D/2D Chebyshev Forsythe LS/eval/deriv/integ), `MinimaxFit` ($L_1$/$L_\infty$ Barrodale-Roberts + Remez exchange), and `RationalApprox` (Robust Pad\'e & AAA) | `P4.M1` |
| **P4.M5** | Implement `InterpPretty`, `InterpRepl`, and `lib/compat/nag/interp` (`NagE01`, `NagE02`) | `P4.M2`-`P4.M4` |
| **P4.M6** | Pillar 4 sign-off: `nagconf --only p4 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P4.M5` |
