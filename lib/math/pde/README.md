# Partial Differential Equations

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 solvers for 1D parabolic and coupled ODE-DAE Method of
Lines systems, 1D hyperbolic conservation laws, 2D adaptive local uniform grid
refinement (ALUGR) parabolic systems, 2D and 3D elliptic equations, 2D
triangular P1/P2 finite elements, and 1D Black-Scholes financial PDEs
(`lib/math/pde`), providing Layer 1 numerical kernels for NAG Mark 31.1
Chapter `D03`.

## Modules

- **Errors & Resource Limits:** `PdeError` (`PDE_ERROR`) and `PdeLimits`
  (`PDE_LIMITS`) enforce pre-allocation grid-node, element, time-step,
  refinement-level, component, and memory bounds.
- **1D Method of Lines (`D03`):** `Pde1dMol` (`PDE_1D_MOL`) provides
  conservative Skeel-Berzins flux-form finite differences in Cartesian,
  cylindrical, and spherical coordinates with optional coupled ODE/DAEs
  (`d03pc`, `d03ph`), piecewise Chebyshev-Lobatto / Gauss-Legendre C0
  collocation (`d03pd`), Keller Box first-order integration (`d03pr`), and
  Huang-Ren-Russell adaptive moving meshes (`MMPDE5`/`MMPDE6`, `d03pp`).
- **1D Hyperbolic Conservation Laws (`D03`):** `PdeHyperbolic`
  (`PDE_HYPERBOLIC`) provides finite-volume Upwind, Lax-Friedrichs, Roe (with
  Harten entropy fix), Osher-Solomon, HLL, and HLLC numerical fluxes, an exact
  1D Euler gas-dynamics Riemann solver (`solveEulerRiemann`), TVD MUSCL slope
  limiters (`Minmod`, `VanLeer`, `Superbee`, `Mc`), 5th-order Jiang-Shu WENO5
  reconstruction, and SSP-RK3 or stiff BDF time integration (`d03pf`, `d03pl`,
  `d03ps`, `d03pu`-`d03px`).
- **2D Adaptive Method of Lines (`D03`):** `Pde2dMol` (`PDE_2D_MOL`) provides
  2D parabolic and convection-diffusion MOL with Trompert-Verwer Adaptive Local
  Uniform Grid Refinement (ALUGR) nested patches coupled to implicit BDF2 and
  Rosenbrock time stepping over `SparseLu` (`d03ra`, `d03rb`).
- **2D & 3D Elliptic Solvers (`D03`):** `PdeElliptic` (`PDE_ELLIPTIC`) provides
  O(N log N) 2D and 3D FFT/DCT/DST fast Poisson and Helmholtz solvers
  (`d03fa`), Stone's Strongly Implicit Procedure (SIP) for 5-point 2D and
  7-point 3D stencils (`d03ea`-`d03ef`), geometric Red-Black Gauss-Seidel
  V/W-cycle multigrid, and Algebraic Multigrid (`SparsePrecond` +
  `SparseKrylov`, `d03ua`).
- **2D Triangular Finite Elements (`D03`/`D06`):** `PdeFem2d` (`PDE_FEM_2D`)
  provides P1 linear and P2 quadratic Lagrange triangular FEM over
  `Geom2dFemMesh.fem_mesh` with exact Dunavant quadrature, Dirichlet/Neumann/
  Robin assembly matching `Geom2dFemMesh.femSparsityPattern` (`d06cb`), and
  steady elliptic and transient parabolic (Crank-Nicolson / BDF2) solvers.
- **1D Black-Scholes PDEs (`D03`):** `PdeBlackScholes` (`PDE_BLACK_SCHOLES`)
  provides Crank-Nicolson with Rannacher startup and BDF2 PDE solvers with PSOR
  early-exercise for European, American, and single/double barrier options
  (`d03nc`), closed-form analytic parity (`d03nd`), and Vecer 1D PDE
  arithmetic average-price Asian option pricing (`d03ne`).
- **Pretty-Printing & REPL Integration:** `PdePretty` (`PDE_PRETTY`) and
  `PdeRepl` (`PDE_REPL`).
