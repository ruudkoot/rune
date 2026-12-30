# Partial Differential Equations

Pure Standard ML '97 solvers for 1D parabolic and coupled ODE-DAE Method of
Lines systems, 1D hyperbolic conservation laws, 2D adaptive local uniform grid
refinement (ALUGR) parabolic systems, 2D and 3D elliptic equations, 2D
triangular P1/P2 finite elements, and 1D Black-Scholes financial PDEs
(`lib/math/pde`), providing Layer 1 numerical kernels for NAG Mark 31.1
Chapter `D03`.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`PdeError`](str/PdeError.md) ([`PDE_ERROR`](sig/PDE_ERROR.md)) and [`PdeLimits`](str/PdeLimits.md)
  ([`PDE_LIMITS`](sig/PDE_LIMITS.md)) enforce pre-allocation grid-node, element, time-step,
  refinement-level, component, and memory bounds.
- \*\*1D Method of Lines (`D03`):\*\* [`Pde1dMol`](str/Pde1dMol.md) ([`PDE_1D_MOL`](sig/PDE_1D_MOL.md)) provides
  conservative Skeel-Berzins flux-form finite differences in Cartesian,
  cylindrical, and spherical coordinates with optional coupled ODE/DAEs
  (`d03pc`, `d03ph`), piecewise Chebyshev-Lobatto / Gauss-Legendre C0
  collocation (`d03pd`), Keller Box first-order integration (`d03pr`), and
  Huang-Ren-Russell adaptive moving meshes (`MMPDE5`/`MMPDE6`, `d03pp`).
- \*\*1D Hyperbolic Conservation Laws (`D03`):\*\* [`PdeHyperbolic`](str/PdeHyperbolic.md)
  ([`PDE_HYPERBOLIC`](sig/PDE_HYPERBOLIC.md)) provides finite-volume Upwind, Lax-Friedrichs, Roe (with
  Harten entropy fix), Osher-Solomon, HLL, and HLLC numerical fluxes, an exact
  1D Euler gas-dynamics Riemann solver (`solveEulerRiemann`), TVD MUSCL slope
  limiters (`Minmod`, `VanLeer`, `Superbee`, `Mc`), 5th-order Jiang-Shu WENO5
  reconstruction, and SSP-RK3 or stiff BDF time integration (`d03pf`, `d03pl`,
  `d03ps`, `d03pu`\-`d03px`).
- \*\*2D Adaptive Method of Lines (`D03`):\*\* [`Pde2dMol`](str/Pde2dMol.md) ([`PDE_2D_MOL`](sig/PDE_2D_MOL.md)) provides
  2D parabolic and convection-diffusion MOL with Trompert-Verwer Adaptive Local
  Uniform Grid Refinement (ALUGR) nested patches coupled to implicit BDF2 and
  Rosenbrock time stepping over `SparseLu` (`d03ra`, `d03rb`).
- \*\*2D &amp; 3D Elliptic Solvers (`D03`):\*\* [`PdeElliptic`](str/PdeElliptic.md) ([`PDE_ELLIPTIC`](sig/PDE_ELLIPTIC.md)) provides
  O(N log N) 2D and 3D FFT/DCT/DST fast Poisson and Helmholtz solvers
  (`d03fa`), Stone's Strongly Implicit Procedure (SIP) for 5-point 2D and
  7-point 3D stencils (`d03ea`\-`d03ef`), geometric Red-Black Gauss-Seidel
  V/W-cycle multigrid, and Algebraic Multigrid (`SparsePrecond` \+
  `SparseKrylov`, `d03ua`).
- \*\*2D Triangular Finite Elements (`D03`/`D06`):\*\* [`PdeFem2d`](str/PdeFem2d.md) ([`PDE_FEM_2D`](sig/PDE_FEM_2D.md))
  provides P1 linear and P2 quadratic Lagrange triangular FEM over
  `Geom2dFemMesh.fem_mesh` with exact Dunavant quadrature, Dirichlet/Neumann/
  Robin assembly matching `Geom2dFemMesh.femSparsityPattern` (`d06cb`), and
  steady elliptic and transient parabolic (Crank-Nicolson / BDF2) solvers.
- \*\*1D Black-Scholes PDEs (`D03`):\*\* [`PdeBlackScholes`](str/PdeBlackScholes.md) ([`PDE_BLACK_SCHOLES`](sig/PDE_BLACK_SCHOLES.md))
  provides Crank-Nicolson with Rannacher startup and BDF2 PDE solvers with PSOR
  early-exercise for European, American, and single/double barrier options
  (`d03nc`), closed-form analytic parity (`d03nd`), and Vecer 1D PDE
  arithmetic average-price Asian option pricing (`d03ne`).
- \*\*Pretty-Printing &amp; REPL Integration:\*\* [`PdePretty`](str/PdePretty.md) ([`PDE_PRETTY`](sig/PDE_PRETTY.md)) and
  [`PdeRepl`](str/PdeRepl.md) ([`PDE_REPL`](sig/PDE_REPL.md)).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`PDE_1D_MOL`](sig/PDE_1D_MOL.md) | 1D parabolic and coupled ODE-DAE Method of Lines PDE solvers: conservative Skeel-Berzins flux-form finite differences (Cartesian, cylindrical, and spherical coordinates), Chebyshev/Gauss-Legendre C0 collocation, Keller Box first-order discretization, and adaptive moving meshes (`MMPDE5`/`MMPDE6`). |
| [`PDE_2D_MOL`](sig/PDE_2D_MOL.md) | 2D time-dependent parabolic and convection-diffusion Method of Lines solver with Trompert-Verwer Adaptive Local Uniform Grid Refinement (ALUGR) nested patches coupled to implicit BDF2 and Rosenbrock time stepping over `SparseLu`. |
| [`PDE_BLACK_SCHOLES`](sig/PDE_BLACK_SCHOLES.md) | 1D Black-Scholes financial PDE solvers: Crank-Nicolson with Rannacher half-step startup, BDF2, and Projected SOR (PSOR) early-exercise for European, American, and single/double barrier options, plus closed-form analytic pricing (`d03nd`) and Vecer 1D PDE arithmetic average-price Asian options (`d03ne`). |
| [`PDE_ELLIPTIC`](sig/PDE_ELLIPTIC.md) | 2D and 3D steady-state elliptic PDE solvers: O(N log N) FFT/DCT/DST fast Poisson and Helmholtz solvers, Stone's Strongly Implicit Procedure (SIP) for 5-point 2D and 7-point 3D stencils, geometric Red-Black Gauss-Seidel V/W-cycle multigrid, and Algebraic Multigrid (`SparsePrecond` \+ `SparseKrylov`). |
| [`PDE_ERROR`](sig/PDE_ERROR.md) | Structured diagnostic error codes and uniform exception shared across `lib/math/pde` and `lib/compat/nag/pde`. |
| [`PDE_FEM_2D`](sig/PDE_FEM_2D.md) | 2D triangular P1 (linear) and P2 (quadratic) Lagrange finite-element method over Geom2dFemMesh.fem\_mesh using exact Dunavant quadrature (up to degree 6), Dirichlet/Neumann/Robin boundary assembly matching Geom2dFemMesh.femSparsityPattern, and steady elliptic plus transient parabolic (Crank-Nicolson / BDF2) solvers. |
| [`PDE_HYPERBOLIC`](sig/PDE_HYPERBOLIC.md) | 1D finite-volume hyperbolic conservation laws and convection-diffusion: Upwind, Lax-Friedrichs, Roe (with Harten entropy fix), Osher-Solomon, HLL, HLLC, exact 1D Euler gas-dynamics Riemann solver, TVD MUSCL slope limiters, 5th-order WENO5 reconstruction, and SSP-RK3 / stiff BDF integration. |
| [`PDE_LIMITS`](sig/PDE_LIMITS.md) | Pre-allocation and solver resource bounds shared across `lib/math/pde` to guard against oversized 2D/3D grids, runaway refinement, and heap bombs. |
| [`PDE_PRETTY`](sig/PDE_PRETTY.md) | Pretty-printing layout documents and summaries for `lib/math/pde` 1D MOL, hyperbolic, 2D ALUGR MOL, 2D/3D elliptic, 2D FEM, and Black-Scholes PDE solutions using `lib/pretty`. |
| [`PDE_REPL`](sig/PDE_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Pde1dMol.solution`](sig/PDE_1D_MOL.md#type-solution), [`PdeHyperbolic.solution`](sig/PDE_HYPERBOLIC.md#type-solution), [`Pde2dMol.solution`](sig/PDE_2D_MOL.md#type-solution), [`PdeElliptic.result_2d`](sig/PDE_ELLIPTIC.md#type-result_2d), [`PdeElliptic.result_3d`](sig/PDE_ELLIPTIC.md#type-result_3d), [`PdeFem2d.solution`](sig/PDE_FEM_2D.md#type-solution), and [`PdeBlackScholes.pde_result`](sig/PDE_BLACK_SCHOLES.md#type-pde_result). |

---

<sub>Generated by runedoc; do not edit.</sub>
