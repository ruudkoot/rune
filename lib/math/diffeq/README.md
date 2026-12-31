# Differential and Integral Equations

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 solvers for stiff and non-stiff initial-value ODEs,
implicit and singular mass-matrix DAEs, nonlinear two-point boundary-value
problems, regular and singular Sturm-Liouville eigenvalue problems, and
Fredholm, Volterra, and weakly-singular Abel integral equations
(`lib/math/diffeq`), providing Layer 1 numerical kernels for NAG Mark 31.1
Chapters `D02` and `D05`.

## Modules

- **Errors & Resource Limits:** `DiffEqError` (`DIFFEQ_ERROR`) and
  `DiffEqLimits` (`DIFFEQ_LIMITS`) enforce pre-allocation state-dimension,
  step, mesh, Newton-iteration, quadrature-node, and byte bounds.
- **Initial-Value Problems (`D02`):** `Ivp` (`IVP`) provides Bogacki-Shampine
  `RK23`, Dormand-Prince `RK45`, Hairer-Norsett-Wanner `DOP853` (order 8(5,3)
  with 7th-order dense output and stiffness detection), variable-order
  Adams-Bashforth-Moulton (orders 1-12), stiff variable-order BDF (orders 1-5)
  with pluggable dense, banded, sparse, and matrix-free Newton-Krylov GMRES
  Jacobians and optional mass matrices, L-stable 3-stage 5th-order
  `RadauIIA5`, symplectic integrators (`StormerVerlet`, `Yoshida4`,
  `ImplicitMidpoint`), continuous C1 dense output, and Brent-localized
  multi-event detection.
- **Differential-Algebraic Equations (`D02`):** `Dae` (`DAE`) provides
  Petzold DASSL / SUNDIALS IDA variable-order (1-5) BDF for implicit DAEs
  `F(t, y, y') = 0`, Brown-Hindmarsh-Petzold consistent initial-condition
  Newton projection (`solveConsistentIC`), and `RadauIIA5` DAE integration
  supporting index-1, index-2, and index-3 singular mass-matrix systems.
- **Boundary-Value Problems (`D02`):** `Bvp` (`BVP`) provides Kierzenka-
  Shampine 4th- and 6th-order Lobatto IIIA collocation with continuous
  residual estimation, adaptive mesh refinement, unknown parameters, and
  sparse ABD LU (`SparseLu`), Pereyra-Lentini finite differences with
  iterated deferred correction, and single/multiple shooting over `Ivp`.
- **Sturm-Liouville Eigenvalue Problems (`D02`):** `SturmLiouville`
  (`STURM_LIOUVILLE`) solves regular and singular self-adjoint Sturm-Liouville
  problems via Pryce scaled Prufer angle shooting, tracking exact eigenvalue
  indices with interior matching, asymptotic singular-endpoint truncation, and
  L2-normalized eigenfunctions.
- **Integral Equations (`D05`):** `IntEq` (`INT_EQ`) solves linear nonsingular
  Fredholm 2nd-kind equations (smooth and split kernels via El-Gendi Chebyshev
  and Nystrom Gauss-Legendre with Atkinson refinement), linear and nonlinear
  Volterra 1st- and 2nd-kind equations (Gregory and Brunner collocation), and
  weakly-singular Abel 1st- and 2nd-kind equations via Lubich fractional
  linear multistep BDF convolution quadrature (orders 2-6).
- **Pretty-Printing & REPL Integration:** `DiffEqPretty` (`DIFFEQ_PRETTY`) and
  `DiffEqRepl` (`DIFFEQ_REPL`).
