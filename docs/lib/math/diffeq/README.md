# Differential and Integral Equations

Pure Standard ML '97 solvers for stiff and non-stiff initial-value ODEs,
implicit and singular mass-matrix DAEs, nonlinear two-point boundary-value
problems, regular and singular Sturm-Liouville eigenvalue problems, and
Fredholm, Volterra, and weakly-singular Abel integral equations
(`lib/math/diffeq`), providing Layer 1 numerical kernels for NAG Mark 31.1
Chapters `D02` and `D05`.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`DiffEqError`](str/DiffEqError.md) ([`DIFFEQ_ERROR`](sig/DIFFEQ_ERROR.md)) and
  [`DiffEqLimits`](str/DiffEqLimits.md) ([`DIFFEQ_LIMITS`](sig/DIFFEQ_LIMITS.md)) enforce pre-allocation state-dimension,
  step, mesh, Newton-iteration, quadrature-node, and byte bounds.
- \*\*Initial-Value Problems (`D02`):\*\* [`Ivp`](str/Ivp.md) ([`IVP`](sig/IVP.md)) provides Bogacki-Shampine
  `RK23`, Dormand-Prince `RK45`, Hairer-Norsett-Wanner `DOP853` (order 8(5,3)
  with 7th-order dense output and stiffness detection), variable-order
  Adams-Bashforth-Moulton (orders 1-12), stiff variable-order BDF (orders 1-5)
  with pluggable dense, banded, sparse, and matrix-free Newton-Krylov GMRES
  Jacobians and optional mass matrices, L-stable 3-stage 5th-order
  `RadauIIA5`, symplectic integrators (`StormerVerlet`, `Yoshida4`,
  `ImplicitMidpoint`), continuous C1 dense output, and Brent-localized
  multi-event detection.
- \*\*Differential-Algebraic Equations (`D02`):\*\* [`Dae`](str/Dae.md) ([`DAE`](sig/DAE.md)) provides
  Petzold DASSL / SUNDIALS IDA variable-order (1-5) BDF for implicit DAEs
  `F(t, y, y') = 0`, Brown-Hindmarsh-Petzold consistent initial-condition
  Newton projection (`solveConsistentIC`), and `RadauIIA5` DAE integration
  supporting index-1, index-2, and index-3 singular mass-matrix systems.
- \*\*Boundary-Value Problems (`D02`):\*\* [`Bvp`](str/Bvp.md) ([`BVP`](sig/BVP.md)) provides Kierzenka-
  Shampine 4th- and 6th-order Lobatto IIIA collocation with continuous
  residual estimation, adaptive mesh refinement, unknown parameters, and
  sparse ABD LU (`SparseLu`), Pereyra-Lentini finite differences with
  iterated deferred correction, and single/multiple shooting over [`Ivp`](str/Ivp.md).
- \*\*Sturm-Liouville Eigenvalue Problems (`D02`):\*\* [`SturmLiouville`](str/SturmLiouville.md)
  ([`STURM_LIOUVILLE`](sig/STURM_LIOUVILLE.md)) solves regular and singular self-adjoint Sturm-Liouville
  problems via Pryce scaled Prufer angle shooting, tracking exact eigenvalue
  indices with interior matching, asymptotic singular-endpoint truncation, and
  L2-normalized eigenfunctions.
- \*\*Integral Equations (`D05`):\*\* [`IntEq`](str/IntEq.md) ([`INT_EQ`](sig/INT_EQ.md)) solves linear nonsingular
  Fredholm 2nd-kind equations (smooth and split kernels via El-Gendi Chebyshev
  and Nystrom Gauss-Legendre with Atkinson refinement), linear and nonlinear
  Volterra 1st- and 2nd-kind equations (Gregory and Brunner collocation), and
  weakly-singular Abel 1st- and 2nd-kind equations via Lubich fractional
  linear multistep BDF convolution quadrature (orders 2-6).
- \*\*Pretty-Printing &amp; REPL Integration:\*\* [`DiffEqPretty`](str/DiffEqPretty.md) ([`DIFFEQ_PRETTY`](sig/DIFFEQ_PRETTY.md)) and
  [`DiffEqRepl`](str/DiffEqRepl.md) ([`DIFFEQ_REPL`](sig/DIFFEQ_REPL.md)).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`BVP`](sig/BVP.md) | Two-point nonlinear boundary-value problem (BVP) solvers: Lobatto IIIA collocation (`bvp4c`/6th-order), deferred-correction finite differences, and single/multiple shooting. |
| [`DAE`](sig/DAE.md) | Differential-algebraic equation (DAE) solvers: Petzold DASSL / SUNDIALS IDA variable-order (1-5) BDF, consistent initial-condition Newton projection, and RadauIIA5 index-1/2/3 integration. |
| [`DIFFEQ_ERROR`](sig/DIFFEQ_ERROR.md) | Structured diagnostic error codes and uniform exception shared across `lib/math/diffeq` and `lib/compat/nag/diffeq`. |
| [`DIFFEQ_LIMITS`](sig/DIFFEQ_LIMITS.md) | Pre-allocation and solver resource bounds shared across `lib/math/diffeq` to guard against blowup ODEs, oversized meshes, and runaway iterations. |
| [`DIFFEQ_PRETTY`](sig/DIFFEQ_PRETTY.md) | Pretty-printing layout documents and summaries for `lib/math/diffeq` IVP, DAE, BVP, Sturm-Liouville, and integral-equation solutions using `lib/pretty`. |
| [`DIFFEQ_REPL`](sig/DIFFEQ_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Ivp.solution`](sig/IVP.md#type-solution), [`Dae.solution`](sig/DAE.md#type-solution), [`Bvp.solution`](sig/BVP.md#type-solution), [`SturmLiouville.eigenpair_result`](sig/STURM_LIOUVILLE.md#type-eigenpair_result), and [`IntEq.solution`](sig/INT_EQ.md#type-solution). |
| [`INT_EQ`](sig/INT_EQ.md) | Integral equation solvers: linear nonsingular Fredholm 2nd-kind (smooth and split kernels), linear and nonlinear Volterra 1st- and 2nd-kind, and weakly-singular Abel 1st- and 2nd-kind via Lubich fractional BDF. |
| [`IVP`](sig/IVP.md) | Initial-value ODE solvers: explicit RK23/RK45/DOP853, variable-order Adams (1-12), stiff BDF (1-5), L-stable RadauIIA5, and symplectic integrators. |
| [`STURM_LIOUVILLE`](sig/STURM_LIOUVILLE.md) | Regular and singular Sturm-Liouville eigenvalue problems `-(p(x) y')' + q(x) y = lambda * w(x) * y` via Pryce scaled Prufer angle shooting. |

---

<sub>Generated by runedoc; do not edit.</sub>
