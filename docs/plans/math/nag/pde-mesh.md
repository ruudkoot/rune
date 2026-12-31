# Pillar 6 Roadmap: Partial Differential Equations & 2D/3D FEM Quality Meshing (`lib/math/pde`, `lib/geom2d`, `lib/mesh` & `lib/compat/nag/pde`)

Sub-roadmap of [../nag.md](../nag.md) (`P6`). Creates Rune's pure-SML PDE
solver library (**`lib/math/pde`**) and extends **`lib/geom2d`** and
**`lib/mesh`** with FEM-quality meshing to achieve full NAG Mark 31.1 parity
for Chapters **`D03`** (*Partial Differential Equations*) and **`D06`**
(*Mesh Generation*), paired with **`lib/compat/nag/pde`**.

Depends on: **Pillar 0** (`Geom2dError`, `MeshError.Error`), **Pillar 3**
(`lib/sparse` direct/AMG/Krylov & `lib/fft` DCT/DST fast Poisson), and
**Pillar 5** (`lib/math/diffeq` stiff BDF/DAE Method-of-Lines time integrators).
*(Note: `D06` 2D CDT and Advancing-Front mesh generation in `lib/geom2d` has
zero dependency on `P3`/`P5` and can begin immediately after `P0`.)*

---

## NAG Mark 31.1 Chapter Coverage Ledger (`2` Chapters)

| Ch | NAG Mark 31.1 Scope | Layer 1 Modules (`lib/math/pde` + `geom2d`/`mesh`) | `lib/compat/nag/pde` | Primary Oracles |
|---|---|---|---|---|
| `D03` (1D MOL) | 1D parabolic/coupled ODE-DAE Method of Lines: finite difference (`d03pc`, `d03ph`), Chebyshev $C^0$ collocation (`d03pd`), Keller box (`d03pr`), adaptive moving mesh (`d03pp`), remeshing (`d03pl`) | `lib/math/pde` (`Pde1dMol`) | `NagD03` | Manufactured solutions, `SciPy` MOL, convergence order $O(\Delta x^p)$ |
| `D03` (Hyperbolic) | 1D hyperbolic conservation laws & convection-diffusion: upwind finite-volume, **Roe**, **Osher**, **HLL/HLLC**, exact Riemann solvers, MUSCL/WENO slope limiters (`d03pf`, `d03pl`, `d03ps`, `d03pu`-`px`) | `lib/math/pde` (`PdeHyperbolic`) | `NagD03` | Sod shock tube, Lax-Wendroff/Burgers exact Riemann solutions, TVD & mass conservation |
| `D03` (2D MOL) | 2D time-dependent parabolic/convection-diffusion MOL with **Adaptive Local Uniform Grid Refinement** (ALUGR, `d03ra`, `d03rb`) | `lib/math/pde` (`Pde2dMol`) | `NagD03` | Exact 2D diffusion/advection solutions, convergence checks |
| `D03` (Elliptic) | 2D/3D steady-state elliptic PDEs (Poisson, Helmholtz, general convection-diffusion): Stone's **SIP**, **FFT/DCT fast Poisson**, **geometric & algebraic multigrid** (`d03ea`-`ef`, `d03fa`, `d03ua`) | `lib/math/pde` (`PdeElliptic`) | `NagD03` | `SciPy.sparse` / FFT exact spectra, manufactured solutions |
| `D03` (BS & FEM) | 1D Black-Scholes PDE solver (`d03nc`/`nd`/`ne`) bridging `lib/finance`; 2D linear/quadratic triangular **FEM assembly** & sparsity pattern (`d06cb`) over `lib/geom2d`/`lib/sparse` | `lib/math/pde` (`PdeFem2d`, `PdeBlackScholes`) | `NagD03` | Analytic Black-Scholes (`OptionPricing`), exact FEM Poisson/elasticity solutions |
| `D06` | **2D FEM-quality mesh generation:** boundary discretization (`d06ba`), incremental/Delaunay-Voronoi (`d06aa`, `d06ab`) w/ **CDT + Ruppert/Chew quality refinement**, **Advancing-Front** (`d06ac`), barycentric/Laplacian smoothing (`d06ca`), 2D FEM sparsity pattern (`d06cb`), anisotropic metric adaptation, mesh join/transform (`d06db`) + 3D quality tet extensions in `lib/mesh` | `lib/geom2d` (`Geom2dFemMesh`), `lib/mesh` (`MeshTetQuality`) | `NagD06` | `SciPy.spatial.Delaunay`, Euler characteristic $V-E+F=\chi$, min-angle/area quality checks |

---

## Acyclic `library.build` Blueprint

```text
lib/geom2d/library.build:
  requires collections end
  exports (... Geom2dError, Geom2dMesh, Geom2dFemMesh)

lib/math/pde/library.build:
  requires collections math/algebra math/float tensor sparse fft geom2d mesh math/diffeq pretty pretty/repl end
  exports (signature PDE_ERROR, structure PdeError,
           signature PDE_LIMITS, structure PdeLimits,
           signature PDE_1D_MOL, structure Pde1dMol,
           signature PDE_HYPERBOLIC, structure PdeHyperbolic,
           signature PDE_2D_MOL, structure Pde2dMol,
           signature PDE_ELLIPTIC, structure PdeElliptic,
           signature PDE_FEM_2D, structure PdeFem2d,
           signature PDE_BLACK_SCHOLES, structure PdeBlackScholes,
           signature PDE_PRETTY, structure PdePretty,
           signature PDE_REPL, structure PdeRepl)
  (* STRICTLY ZERO lib/io, ZERO lib/compress, ZERO compat/* *)

lib/compat/nag/pde/library.build:
  requires collections math/algebra math/float tensor sparse geom2d mesh math/diffeq math/pde end
  exports (signature NAG_D03, structure NagD03,
           signature NAG_D06, structure NagD06)
```

---

## SML '97 Design Principles & Conventions

1. **Canonical `<Lib>Error` & `<Lib>Limits` (`D4`):** `PdeError.Error`
   (`InvalidConfig`, `InvalidDomain`, `InvalidBoundary`, `CflViolation`,
   `SingularSystem`, `ConvergenceFailure`, `LimitExceeded`, `NonFiniteInput`)
   and `PdeLimits.t` (`maxGridNodes`, `maxElements`, `maxTimeSteps`,
   `maxRefinementLevels`, `maxComponents`, `maxBytes : IntInf.int`), tagged
   `Area: Numerical computing and statistics`.
2. **Direct Reuse of `lib/math/diffeq`, `lib/sparse`, `lib/fft` & `lib/geom2d`:**
   All 1D/2D MOL semi-discretizations hand off directly to `lib/math/diffeq`
   (`Ivp.Bdf` / `Dae` with banded or sparse Jacobians), elliptic solves reuse
   `SparseDirect` / `SparsePrecond.Amg` / `SparseKrylov` and `lib/fft` `Dct`
   (fast Poisson), and 2D FEM meshes reuse `Geom2dMesh`'s adaptive-exact
   `orient2d` / `incircle` predicates.

---

## Algorithmic Specifications by Subsystem

### 1. 1D Parabolic/DAE Method of Lines (`Pde1dMol`, `D03` `d03p*`)
- **Flux-Form Spatial Discretizations:** Conservative finite-difference /
  Skeel-Berzins spatial discretization (Cartesian, cylindrical, spherical
  polar coordinates $m \in \{0, 1, 2\}$) coupling $n_{\text{pde}}$ PDEs with
  $n_{\text{ode}}$ auxiliary boundary/global ODEs/DAEs (`d03pc`/`d03ph`).
- **Chebyshev $C^0$ Collocation (`d03pd`):** Piecewise polynomial $C^0$
  collocation at Gauss-Legendre points per subinterval for high-order smooth
  solutions.
- **Keller Box Scheme (`d03pr`) & Adaptive Moving Mesh (`d03pp`):**
  First-order system Keller box discretization and Huang-Ren-Russell /
  Zegeling moving-mesh PDE (`MMPDE5`/`MMPDE6`) for steep fronts and blow-up
  layers.

### 2. 1D Hyperbolic Conservation Laws (`PdeHyperbolic`, `D03` `d03pf`/`pl`/`ps`/`pu`-`px`)
- **Finite-Volume Numerical Fluxes:** Roe approximate Riemann solver (with
  Harten entropy fix), Osher-Solomon flux, HLL & HLLC fluxes, Lax-Friedrichs,
  and exact Euler gas-dynamics Riemann solver.
- **High-Resolution Reconstruction:** Second-order MUSCL with TVD slope
  limiters (minmod, van Leer, Superbee, MC) and 5th-order Jiang-Shu **WENO5**,
  integrated in time with SSP-RK3 (Shu-Osher) or `Ivp.Bdf` for stiff source terms.

### 3. 2D Adaptive MOL & 2D/3D Elliptic Solvers (`Pde2dMol`, `PdeElliptic`, `D03` `d03e*`/`f*`/`r*`)
- **2D Adaptive Local Uniform Grid Refinement (`d03ra`/`d03rb`):** Trompert-
  Verwer nested local uniform refinement patches driven by spatial curvature
  monitors, coupled to implicit BDF / Rosenbrock time stepping over `SparseLu`.
- **2D & 3D Elliptic Solvers:**
  - **FFT/DCT Fast Poisson & Helmholtz (`d03fa`):** Exact $O(N \log N)$
    separable Dirichlet/Neumann/Periodic solvers via `lib/fft/Dct` & `Fft`
    tridiagonal-in-frequency solves.
  - **Stone's Strongly Implicit Procedure (SIP, `d03ea`/`eb`/`ec`)** and
    **Geometric Red-Black Gauss-Seidel Multigrid + `SparsePrecond.Amg`** for
    general variable-coefficient 5-point/7-point/9-point 2D/3D elliptic systems.

### 4. 2D FEM Assembly & Black-Scholes PDE (`PdeFem2d`, `PdeBlackScholes`)
- **2D Triangular FEM (`P1` linear & `P2` quadratic Lagrange elements):**
  Exact Dunavant triangle quadrature, Dirichlet/Neumann/Robin boundary
  assembly into `SparseMat.t` (`Csr`), sparsity pattern export matching
  `d06cb`, and steady/transient parabolic & elliptic solvers.
- **1D Black-Scholes PDE (`d03nc`/`nd`/`ne`):** Unified Crank-Nicolson /
  Rannacher / BDF2 solver with early-exercise PSOR/penalty for American and
  barrier options, consistent with `lib/finance/Pricing` and `OptionPricing`.

### 5. 2D/3D FEM Quality Meshing (`Geom2dFemMesh`, `MeshTetQuality`, `D06`)
- **Boundary Discretization (`d06ba`):** Parametric curve & piecewise-linear
  boundary sampling with sizing functions and multi-hole domain orientation.
- **Constrained Delaunay Triangulation (CDT) + Ruppert/Chew Refinement (`d06aa`/`d06ab`):**
  Exact segment recovery via `orient2d`/`incircle`, cavity insertion,
  encroached-subsegment splitting, and circumcenter Steiner insertion enforcing
  minimum angle $\theta_{\min} \ge 25^\circ$-$30^\circ$ and maximum triangle
  area / spatially varying sizing fields.
- **Advancing-Front Triangulation (`d06ac`):** Front-edge priority queue with
  local ideal-vertex placement, intersection checks, and front merging.
- **Smoothing, Anisotropic Metric Adaptation & Utilities (`d06ca`/`cb`/`db`):**
  Barycentric / smart Laplacian / angle-optimizing smoothing, Riemannian metric
  tensor edge-length adaptation (flip/split/collapse/smooth), 2D FEM node-to-
  node CSR sparsity extraction (`d06cb`), mesh join/transform (`d06db`), and
  3D boundary-conforming quality tetrahedral refinement hooks in `lib/mesh`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p6`):**
  - Method of Manufactured Solutions (MMS) verifying exact empirical spatial
    convergence order ($O(h^2)$ FD/P1-FEM, $O(h^3)$ P2-FEM, $O(h^5)$ WENO5)
    for 1D MOL, 2D MOL, 2D/3D Elliptic, and 2D FEM.
  - Sod shock tube & inviscid Burgers analytical solutions confirming shock
    speed (Rankine-Hugoniot), entropy satisfaction, and mass conservation.
  - `SciPy.sparse.linalg` / `FFT` ground truth on 2D/3D Poisson/Helmholtz.
  - `D06` mesh invariants: Euler characteristic $V - E + F = 1 - g_{\text{holes}}$,
    Delaunay empty-circumcircle property, zero inverted/overlapping elements,
    every boundary constraint recovered, minimum angle $\ge \theta_{\min}$.
- **16 MiB Fixed-Heap Bombs:** Over-refined meshes, self-intersecting polygons
  (caught by `Geom2dError.NonSimplePolygon`), impossible angle constraints
  ($\theta_{\min} > 34^\circ$), and oversized 3D grids capped cleanly by
  `PdeLimits.strict`.

---

## Milestone DAG (`P6.M0`-`P6.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P6.M0** | Draft and verify verbatim `*_sig.sml` headers for `Geom2dFemMesh`, `MeshTetQuality`, `lib/math/pde`, and `lib/compat/nag/pde` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P3.M1`, `P5.M2` |
| **P6.M1** | Implement `D06` 2D FEM meshing in `lib/geom2d` (`Geom2dFemMesh`: boundary discr., CDT + Ruppert/Chew quality refinement, Advancing-Front, smoothing, anisotropic metric, join/transform) & 3D quality hooks in `lib/mesh` | `P0.M4`, `P6.M0` |
| **P6.M2** | Implement `PdeError`, `PdeLimits`, `Pde1dMol` (FD, Chebyshev $C^0$, Keller box, moving mesh), and `PdeHyperbolic` (upwind, Roe, Osher, HLL/HLLC, exact Euler, MUSCL/WENO5) | `P6.M0` |
| **P6.M3** | Implement `Pde2dMol` (ALUGR adaptive 2D MOL) and `PdeElliptic` (2D/3D FFT/DCT fast Poisson, Stone SIP, geometric/AMG multigrid) | `P6.M2` |
| **P6.M4** | Implement `PdeFem2d` (P1/P2 triangular FEM assembly + `d06cb` sparsity) and `PdeBlackScholes` (`d03nc`/`nd`/`ne`) | `P6.M1`, `P6.M3` |
| **P6.M5** | Implement `PdePretty`, `PdeRepl`, and `lib/compat/nag/pde` (`NagD03`, `NagD06`) | `P6.M1`-`P6.M4` |
| **P6.M6** | Pillar 6 sign-off: `nagconf --only p6 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P6.M5` |
