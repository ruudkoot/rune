# Pillar 5 Roadmap: Ordinary Differential Equations, DAEs, BVPs, Sturm-Liouville & Integral Equations (`lib/math/diffeq`, `lib/math/float/Ode` & `lib/compat/nag/diffeq`)

Sub-roadmap of [../nag.md](../nag.md) (`P5`). Creates Rune's pure-SML
differential and integral equations library (**`lib/math/diffeq`**) above
`lib/tensor` and `lib/sparse` (preserving zero-`tensor` `lib/math/float/Ode`
for lightweight callers) to deliver complete NAG Mark 31.1 parity for Chapters
**`D02`** (*Ordinary Differential Equations*) and **`D05`** (*Integral
Equations*), paired with **`lib/compat/nag/diffeq`**.

Depends on: **Pillar 0** (`RealVector.vector` `Ode`), **Pillar 1** (`Integrate`,
`RootFind`), **Pillar 2** (`Lapack` banded/dense LU), and **Pillar 3**
(`lib/sparse` `SparseLu` / `SparseKrylov` for large stiff Jacobians).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`2` Chapters)

| Ch | NAG Mark 31.1 Scope | Layer 1 Modules (`lib/math/diffeq` + `math/float`) | `lib/compat/nag/diffeq` | Primary Oracles |
|---|---|---|---|---|
| `D02` (IVP) | Explicit RK suite (`d02p*`: RK(2,3)/(4,5)/(7,8) + dense output + root/event stopping); variable-order **Adams-Bashforth-Moulton** (`d02q*`/`d02c*`); stiff **BDF** (`d02n*`, orders 1-5, dense/banded/sparse Jacobians, Krylov Newton); implicit **Radau IIA** (order 5); symplectic integrators; mass matrices $M(t,y)y'=f$ | `lib/math/diffeq` (`Ivp`), `lib/math/float/Ode` | `NagD02Ivp` | `SciPy.integrate.solve_ivp` (`RK45`, `DOP853`, `BDF`, `Radau`), Hairer-Wanner DETEST |
| `D02` (DAE) | Implicit **Differential-Algebraic Equations** $F(t, y, y') = 0$ & singular mass-matrix index-1/2/3 DAEs (`d02n*`/`d02m*`, DASSL/IDA-style BDF + consistent initial condition solver + Radau IIA) | `lib/math/diffeq` (`Dae`) | `NagD02Dae` | Hairer-Wanner DAE benchmarks (Robertson, Pendulum, Akzo-Nobel, Transistor amplifier) |
| `D02` (BVP) | General nonlinear **Boundary Value Problems** via **Lobatto IIIA collocation** (`d02tk`/`tv`/`tz`, `bvp4c`/`COLNEW`-class with adaptive mesh refinement), **finite-difference with deferred correction** (`d02g*`), and **single/multiple shooting** (`d02h*`) | `lib/math/diffeq` (`Bvp`) | `NagD02Bvp` | `SciPy.integrate.solve_bvp`, Ascher-Mattheij-Russell BVP benchmarks |
| `D02` (SL) | Regular and singular **Sturm-Liouville eigenvalue problems** $-(p(x)y')' + q(x)y = \lambda w(x)y$ via scaled **Pr\"ufer angle shooting** (`d02ka`/`kd`/`ke`, SLEIGN2/SL02F-class) | `lib/math/diffeq` (`SturmLiouville`) | `NagD02Sl` | Analytic spectra (Bessel, Legendre, Mathieu, harmonic oscillator, hydrogen radial) |
| `D05` | Linear nonsingular **Fredholm 2nd-kind** (`d05aa`, El-Gendi Chebyshev & Nystr\"om); linear/nonlinear **Volterra 1st & 2nd-kind**; weakly-singular **Abel 1st & 2nd-kind** ($\int (x-t)^{-\alpha} k(x,t,y(t))\,dt$) via fractional linear multistep / BDF (`d05ba`-`be`) | `lib/math/diffeq` (`IntEq`) | `NagD05` | Closed-form analytic kernels, `mpmath`, residual convergence order |

---

## Acyclic `library.build` Blueprint

```text
lib/math/diffeq/library.build:
  requires collections math/algebra math/float tensor sparse pretty pretty/repl end
  exports (signature DIFFEQ_ERROR, structure DiffEqError,
           signature DIFFEQ_LIMITS, structure DiffEqLimits,
           signature IVP, structure Ivp,
           signature DAE, structure Dae,
           signature BVP, structure Bvp,
           signature STURM_LIOUVILLE, structure SturmLiouville,
           signature INT_EQ, structure IntEq,
           signature DIFFEQ_PRETTY, structure DiffEqPretty,
           signature DIFFEQ_REPL, structure DiffEqRepl)
  (* STRICTLY ZERO lib/io, ZERO lib/compress, ZERO compat/* *)

lib/compat/nag/diffeq/library.build:
  requires collections math/algebra math/float tensor sparse math/diffeq end
  exports (signature NAG_D02, structure NagD02,
           signature NAG_D05, structure NagD05)
```

---

## SML '97 Design Principles & Conventions

1. **Canonical `<Lib>Error` & `<Lib>Limits` (`D4`):** `DiffEqError.Error`
   (`InvalidConfig`, `InvalidInput`, `DimensionMismatch`, `SingularJacobian`,
   `InconsistentInitial`, `StepUnderflow`, `ConvergenceFailure`,
   `LimitExceeded`, `NonFiniteInput`) and `DiffEqLimits.t` (`maxStateDim`,
   `maxSteps`, `maxMeshNodes`, `maxNewtonIter`, `maxQuadNodes`, `maxBytes :
   IntInf.int`), tagged `Area: Numerical computing and statistics`.
2. **Problem/Solver Decoupling & Pluggable Jacobian Structure:**
   Every stiff/DAE/BVP problem accepts an explicit `jacobian` ADT:
   - `FiniteDiffDense` (automatic colored/column FD),
   - `FiniteDiffBanded of {ml : int, mu : int}` (Curtis-Powell-Reid $ml+mu+1$ coloring),
   - `FiniteDiffSparse of SparseMat.pattern` (graph-colored sparse FD),
   - `AnalyticDense of real * RealVector.vector -> Tensor.f64`,
   - `AnalyticBanded of ...`,
   - `AnalyticSparse of real * RealVector.vector -> SparseMat.t`, or
   - `MatrixFreeJvp of ...` (Newton-Krylov GMRES over `LinearOp.t`!).
3. **Continuous Dense Output & Root/Event Functions:**
   Every IVP and DAE solver returns a continuous $C^1$ dense-output interpolant
   `eval : real -> RealVector.vector` and supports multiple named event
   functions `{g : real * RealVector.vector -> real, direction : Rising |
   Falling | Both, terminal : bool}` localized to machine precision via Brent
   bracketing on the dense-output polynomial.

---

## Algorithmic Specifications by Subsystem

### 1. Advanced IVP Solvers (`Ivp`, `D02`)
- **Explicit High-Order RK:** Bogacki-Shampine `RK23` (`d02p*` low-tol),
  Dormand-Prince `RK45`, and **Hairer-N\o rsett-Wanner `DOP853`** (12-stage
  order-8(5,3) with 7th-order dense output and automatic stiffness detector).
- **Variable-Order Variable-Step Adams-Bashforth-Moulton (`Adams`, `d02q*`):**
  Shampine-Gordon / CVODE-style Nordsieck/divided-difference Adams orders
  1-12 with functional/modified-Newton iteration for smooth non-stiff problems.
- **Stiff BDF (`Bdf`, `d02n*`, orders 1-5):** Shampine-Reichelt / CVODE
  variable-order variable-step NDF/BDF with Jacobian reuse, exact LU refactor
  triggers, dense (`Lapack`), banded (`Lapack.solveBanded`), sparse
  (`SparseLu`), or Newton-Krylov (`SparseKrylov.gmres`) linear solves, and
  optional constant or state-dependent mass matrix $M(t,y)y'=f(t,y)$.
- **Implicit Runge-Kutta (`RadauIIA5`):** Hairer-Wanner 3-stage 5th-order
  L-stable Radau IIA with transformed real+complex-conjugate block Newton
  decomposition (halving linear-algebra cost vs naive $3n \times 3n$ solves),
  collocation dense output, and native support for stiff/singular mass matrices.
- **Symplectic Integrators:** St\"ormer-Verlet, Ruth-Forest-Yoshida 4th-order,
  and implicit midpoint for Hamiltonian systems.

### 2. Differential-Algebraic Equations (`Dae`, `D02` `d02n*`/`d02m*`)
- **Implicit DAE $F(t, y, y') = 0$:** Petzold **DASSL / SUNDIALS IDA**
  variable-order (1-5) BDF with variable-step leading coefficient, weighted RMS
  error norm excluding algebraic variables when requested, and Brown-Hindmarsh-
  Petzold consistent initial-condition Newton projection (`solveConsistentIC`
  for differential vs algebraic variable partitions).
- **Index-1/2/3 Support:** Both DASSL BDF (index 1 & Hessenberg index 2) and
  `RadauIIA5` (index 1, 2, and 3 with step-error scaling $h^{k-1}$ on index-$k$
  components).

### 3. Boundary Value Problems (`Bvp`, `D02` `d02g*`/`h*`/`t*`)
- **Lobatto IIIA Collocation (`collocate`, `d02tk`/`tv`/`tz`):**
  Kierzenka-Shampine (`bvp4c`) 4th-order & 6th-order Lobatto IIIA collocation
  with continuous residual error estimation, adaptive mesh redistribution/
  insertion, unknown parameters $p$, and almost-block-diagonal (ABD) sparse LU
  solves via `SparseLu`.
- **Finite-Difference with Deferred Correction (`deferredCorr`, `d02g*`):**
  Pereyra-Lentini trapezoidal/midpoint FD with iterated deferred correction and
  adaptive mesh equidistribution.
- **Single & Multiple Shooting (`shooting`, `d02h*`):** Parallel multiple
  shooting over `Ivp` coupled with damped Gauss-Newton / Powell hybrid
  condensation of the cyclic block-bidiagonal boundary system.

### 4. Sturm-Liouville Eigenvalue Problems (`SturmLiouville`, `D02` `d02k*`)
- **Scaled Pr\"ufer Shooting (`eigenvalue`, `eigenpair`, `d02ka`/`kd`/`ke`):**
  Pryce (SL02F / SLEIGN2) scaled Pr\"ufer phase $\theta(x)$ tracking exact
  eigenvalue index $k = 0, 1, 2, \dots$ via oscillation theorem, automatic
  asymptotic truncation of singular endpoints (limit-circle / limit-point
  classification), and shooting matching at interior split point $x_m$.

### 5. Integral Equations (`IntEq`, `D05`)
- **Fredholm Equations of the Second Kind (`fredholm2`, `d05aa`):**
  $y(x) - \lambda \int_a^b K(x, t) y(t)\,dt = g(x)$ via **El-Gendi Chebyshev
  expansion** (Clenshaw-Curtis nodes) and **Nystr\"om Gauss-Legendre**
  discretization with Atkinson iterative refinement and split-kernel support.
- **Volterra Equations of 1st & 2nd Kind (`volterra1`, `volterra2`):**
  Linear and nonlinear Volterra equations via Brunner collocation / Gregory
  block-by-block quadrature with Newton iteration at each step.
- **Weakly-Singular Abel Equations (`abel1`, `abel2`, `d05ba`-`be`):**
  Lubich **fractional linear multistep convolution quadrature** (Fractional
  BDF orders 2-6 with exact FFT-accelerated starting weights & history tail
  summation) for $\int_0^x (x-t)^{-\alpha} K(x, t, y(t))\,dt$ ($\alpha \in (0,1)$).

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p5`):**
  - `Ivp`: `SciPy.integrate.solve_ivp` (`DOP853`, `BDF`, `Radau`) + Hairer-Wanner
    DETEST stiff/non-stiff reference solutions (Van der Pol $\mu=1000$,
    Robertson, Oregonator, HIRES, E5, Arenstorf orbit, Kepler energy conservation).
  - `Dae`: Hairer-Wanner reference trajectories (Robertson DAE, Cartesian
    pendulum index-3, transistor amplifier, Akzo-Nobel).
  - `Bvp`: `SciPy.integrate.solve_bvp` + Bratu, Troesch, Mathieu BVP, Falkner-
    Skan, and singular-perturbation boundary-layer problems.
  - `SturmLiouville`: Exact spectra for harmonic oscillator, Bessel, Legendre,
    P\"oschl-Teller, and Mathieu equations (verifying index $k$ and $L^2$-normed
    eigenfunction residual).
  - `IntEq`: Exact closed-form Fredholm, nonlinear Volterra, and Abel ($\alpha =
    \frac{1}{2}, \frac{1}{3}$) test problems verifying empirical convergence
    order $O(h^p)$ and residual $\|Ly - g\|_\infty$.
- **16 MiB Fixed-Heap Bombs:** Blowup ODE $y' = y^2$, singular DAE, unsolvable
  BVP, and oversized mesh/step budgets capped cleanly by `DiffEqLimits.strict`.

---

## Milestone DAG (`P5.M0`-`P5.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P5.M0** | Draft and verify verbatim `*_sig.sml` headers for `lib/math/diffeq` and `lib/compat/nag/diffeq` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P1.M5`, `P2.M2`, `P3.M1` |
| **P5.M1** | Implement `DiffEqError`, `DiffEqLimits`, and `Ivp` (`RK23`, `RK45`, `DOP853`, `Adams`, `Bdf` 1-5, `RadauIIA5`, symplectic, dense/banded/sparse/JFNK Jacobians, mass matrices, root/event detection) | `P5.M0` |
| **P5.M2** | Implement `Dae` (DASSL/IDA BDF 1-5, consistent IC solver, `RadauIIA5` index-1/2/3 DAE) | `P5.M1` |
| **P5.M3** | Implement `Bvp` (Lobatto IIIA collocation w/ adaptive mesh, deferred-correction FD, single/multiple shooting) & `SturmLiouville` (scaled Pr\"ufer regular/singular) | `P5.M1` |
| **P5.M4** | Implement `IntEq` (`D05` Fredholm El-Gendi/Nystr\"om, linear/nonlinear Volterra 1st/2nd kind, weakly-singular Abel Lubich fractional BDF) | `P5.M0` |
| **P5.M5** | Implement `DiffEqPretty`, `DiffEqRepl`, and `lib/compat/nag/diffeq` (`NagD02`, `NagD05`) | `P5.M1`-`P5.M4` |
| **P5.M6** | Pillar 5 sign-off: `nagconf --only p5 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P5.M5` |
