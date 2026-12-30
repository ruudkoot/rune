# Pillar 1 Roadmap: Special Functions, Polynomial & Transcendental Roots, Series/Laplace, Numerical Differentiation & Quadrature (`lib/math/float` & `lib/compat/nag/core`)

Sub-roadmap of [../nag.md](../nag.md) (`P1`). Brings Rune's zero-`tensor`
IEEE-754 numerical core (**`lib/math/float`**) to complete mathematical parity
with NAG Mark 31.1 Chapters **`S01`-`S22`** (*Special Functions*), **`C02`**
(*Zeros of Polynomials*), **`C05`** (*Roots of One or More Transcendental
Equations*), **`C06`** (*Summation of Series & Inverse Laplace Transform*; FFT
and Fast Gauss Transform live in [sparse-fft.md](sparse-fft.md)), **`D04`**
(*Numerical Differentiation*), and **`D01`** (*1D & Multidimensional
Quadrature*), paired with vertical-slice compatibility libraries under
**`lib/compat/nag/core`**.

Depends on: **Pillar 0** (`FloatConst`, `DotAcc`, unboxed `RealVector.vector`
unification in `lib/math/float`, and `lib/random` `RandomEngine`/`Qmc`).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`6` Chapters / `18` Sub-Chapters)

| Ch / Sub | NAG Mark 31.1 Scope | Layer 1 Modules (`lib/math/float`) | `lib/compat/nag/core` | Primary Oracles |
|---|---|---|---|---|
| `S01`-`S11` | Complex exp, `log1p`, trig, inverse trig, hyperbolic, inverse hyperbolic | `Complex`, `Special` | `NagS` (`s01*`-`s11*`) | `mpmath` (50 digits), `RealBall` |
| `S13` | Exponential, sine, cosine, hyperbolic sine/cosine integrals ($E_1, \mathrm{Ei}, E_n, \mathrm{Si}, \mathrm{Ci}, \mathrm{Shi}, \mathrm{Chi}, \mathrm{li}$) | `Special` | `NagS` (`s13aa`-`s13ad`) | `mpmath`, `SciPy.special`, `SpecialBall` |
| `S14` | Gamma, $\ln\Gamma$, complex $\Gamma/\ln\Gamma$, $\psi$, $\psi^{(n)}$, Beta, incomplete $\Gamma$ ($P, Q$ & inverses), incomplete Beta ($I_x$ & inverse), scaled gamma | `Special`, `Complex` | `NagS` (`s14aa`-`s14ba`) | `mpmath`, `SciPy.special`, `SpecialBall` |
| `S15` | $\mathrm{erf}$, $\mathrm{erfc}$, $\mathrm{erfcx}$, $\mathrm{erfi}$, $\mathrm{erfinv}$, $\mathrm{erfcinv}$, Normal CDF / $\log\Phi$, Faddeeva $w(z)$, Dawson $D(x)$ | `Special` | `NagS` (`s15ad`-`s15df`) | `mpmath`, `SciPy.special`, `SpecialBall` |
| `S17` | Airy $\mathrm{Ai}, \mathrm{Bi}, \mathrm{Ai}', \mathrm{Bi}'$ (real/complex, scaled); Bessel $J_\nu, Y_\nu$, Hankel $H_\nu^{(1)}, H_\nu^{(2)}$ (real/complex, scaled), spherical Bessel, zeros $j_{\nu,k}, y_{\nu,k}$ | `Special` | `NagS` (`s17ac`-`s17dl`) | `mpmath`, `SciPy.special` (Amos), `SpecialBall`, Wronskians |
| `S18` | Modified Bessel $I_\nu, K_\nu$ (real/complex, scaled), derivatives, fractional & integer orders | `Special` | `NagS` (`s18ac`-`s18gk`) | `mpmath`, `SciPy.special`, Wronskians |
| `S19` | Kelvin functions $\mathrm{ber}, \mathrm{bei}, \mathrm{ker}, \mathrm{kei}$ and derivatives + Struve $H_\nu, L_\nu$ | `Special` | `NagS` (`s19aa`-`s19ad`) | `mpmath`, `SciPy.special` |
| `S20` | Fresnel integrals $S(x), C(x)$ | `Special` | `NagS` (`s20ac`, `s20ad`) | `mpmath`, `SciPy.special`, `SpecialBall` |
| `S21` | Carlson symmetric elliptic integrals $R_C, R_F, R_D, R_J$; Legendre $K, E, F, \Pi$; Jacobian elliptic $\mathrm{sn}, \mathrm{cn}, \mathrm{dn}$ | `Special` | `NagS` (`s21ba`-`s21ca`) | `mpmath`, `SciPy.special`, `SpecialBall` |
| `S22` | Kummer ${}_1F_1(a;b;x)$ & Tricomi $U(a,b,x)$, Gauss ${}_2F_1(a,b;c;x)$ (real/complex), periodic & modified Mathieu functions ($\mathrm{ce}, \mathrm{se}, \mathrm{Mc}, \mathrm{Ms}$ + eigenvalues), orthogonal polys & spherical harmonics $Y_\ell^m$ | `Special` | `NagS` (`s22aa`-`s22bb`) | `mpmath`, `SciPy.special`, DLMF fixtures |
| `C02` | Real & complex polynomial zeros (`c02af`, `c02ag`), overflow-safe quadratic/cubic/quartic (`c02aj`-`c02al`) | `PolyRoots` | `NagC02` | `NumPy.roots`, `mpmath`, `PolyFactor` |
| `C05` | 1D roots (Brent/Bus-Dekker `c05ay`/`az`, Newton/Halley/TOMS-748), real/complex Lambert $W$ (`c05ba`-`bb`), nD nonlinear systems (Powell hybrid `c05qb`/`qc`/`rb`/`rc`, Broyden, damped Newton, Anderson, reverse-comm) | `RootFind`, `Special` | `NagC05` | `SciPy.optimize.root`, `mpmath`, residual checks |
| `C06` (series) | Convergence acceleration (Wynn $\varepsilon$, Levin $u$-transform `c06ba`), Chebyshev series summation (`c06da`), numerical inverse Laplace transform (Weeks, Crump, Talbot `c06la`/`lb`) | `Series` | `NagC06Series` | `mpmath` (`invertlaplace`, `nsum`), analytic pairs |
| `D04` | High-order 1D numerical derivatives up to order 14 via Neville/Lyness-Moler extrapolation (`d04aa`), Richardson grad/Jacobian/Hessian, complex-step, Savitzky-Golay | `NumDiff` | `NagD04` | `mpmath`, `Autograd`, analytic derivatives |
| `D01` | 1D QUADPACK (`QAGS`, `QAGI`, `QAGP`, `QAWO`, `QAWF`, `QAWC`, `QAWS`, `d01rj`/`rk`), Gauss-Jacobi/Chebyshev/Lobatto/Radau/Clenshaw-Curtis/tanh-sinh (`d01tb`), tabulated Gill-Miller (`d01ga`), iterated 2D/3D (`d01da`), multi-D Genz-Malik (`d01fc`), Smolyak sparse grids (`d01es`), MC/QMC (`d01gb`/`xb`) | `Integrate` | `NagD01` | `SciPy.integrate`, `mpmath`, `RealBall` |

---

## Acyclic `library.build` Blueprint

```text
lib/math/float/library.build:
  requires collections random math/algebra end
  exports (... FloatConst, DotAcc, Complex, Special, PolyRoots, RootFind,
           Series, NumDiff, Integrate, Optimize, Spline, Ode)
  (* STRICTLY ZERO lib/tensor, ZERO lib/sparse, ZERO lib/math/realinf, ZERO lib/io *)

lib/compat/nag/core/library.build:
  requires collections random math/algebra math/float end
  exports (signature NAG_C02, structure NagC02,
           signature NAG_C05, structure NagC05,
           signature NAG_C06_SERIES, structure NagC06Series,
           signature NAG_D01, structure NagD01,
           signature NAG_D04, structure NagD04,
           signature NAG_S, structure NagS)
```

Note on large sparse Jacobian-free Newton-Krylov (JFNK) nonlinear systems: small
and medium dense nonlinear systems (`C05` Powell hybrid `hybrd`/`hybrj`,
Broyden, damped Newton, Anderson acceleration) live directly in zero-`tensor`
`lib/math/float/RootFind` using a compact internal pure-SML Householder QR / LU
kernel over `RealArray.array`; large sparse JFNK over `LinearOp.t` +
`SparseKrylov` lives as a clean extension hook in Pillar 3 / Pillar 5 (`lib/sparse`
/ `lib/math/diffeq`) so `lib/math/float` never pulls in `lib/tensor` or `lib/sparse`.

---

## SML '97 Design Principles & Conventions

1. **Zero-`tensor` Pure-SML Numerical Core:** All vectors use unboxed
   `RealVector.vector` (or `Complex.t vector`), all errors use
   `MathError.Error`, and all modules carry `Area: Mathematics` and checked
   `Equivalents: NAG Mark 31.1 ...` clauses.
2. **ULP Accuracy & Overflow/Underflow Safety:** Every special function in
   `Special` targets `<= 4` ULP on normal domains (`<= 16` ULP near zeros or
   branch cuts), provides exponentially scaled variants (`erfcx`, `besselIe`,
   `besselKe`, `airyAie`, `airyBie`, `besselJe`, `besselYe`, `hankelH1e`,
   `hankelH2e`) preventing intermediate overflow/underflow, and follows C99 /
   DLMF principal branch cuts uniformly.
3. **Zero Duplication with `lib/stats/core/Dist`:** Lift the private incomplete
   gamma and incomplete beta inverse routines currently hidden inside
   `lib/stats/core/dist.sml` into public `Special.{regGammaPInv, regGammaQInv,
   regBetaIInv}` and have `Dist.quantile` call `Special` directly.
4. **Explicit Randomness & Pure Step-State Reverse Communication:**
   Monte Carlo & QMC quadrature (`Integrate.quadMc`, `Integrate.quadQmc`) take
   explicit `Random.gen` / `Qmc.state`. Reverse-communication NAG routines
   (`c05az`, `d01rj`, `d01ra`) are modeled as pure immutable step-state
   machines inside `lib/compat/nag/core` over closure-based Layer 1 drivers.

---

## Algorithmic Specifications by Subsystem

### 1. Special Functions Complete Parity (`Special`, `S01`-`S22`)
- **Exponential, Trigonometric & Fresnel Integrals (`S13`, `S20`):**
  Power series for small $|x|$, Lentz continued fraction for $E_1(x)$ and
  $E_n(x)$ ($x > 1$), Chebyshev rational minimax + asymptotic auxiliary
  functions $f(x), g(x)$ for $\mathrm{Si}, \mathrm{Ci}, S(x), C(x)$, and
  $\mathrm{Shi}, \mathrm{Chi}, \mathrm{li}$.
- **Gamma, Beta & Error/Faddeeva Extensions (`S14`, `S15`):**
  Halley/DiDonato-Morris inversion for `regGammaPInv`, `regGammaQInv`,
  `regBetaIInv`; `erfcinv` accurate into extreme tail ($p \to 10^{-300}$);
  **Poppe-Wijers / Zaghloul-Ali Algorithm 916** for complex Faddeeva
  $w(z) = e^{-z^2}\mathrm{erfc}(-iz)$, Dawson's integral $D(x)$, and
  $\mathrm{erfi}(x)$; Lambert $W_0(x), W_{-1}(x)$ and complex $W_k(z)$ via
  Corless-Gonnet-Hare-Jeffrey Halley iteration (`c05ba`/`c05bb`).
- **Airy, Bessel, Hankel, Kelvin & Struve (`S17`, `S18`, `S19`):**
  Amos (ACM TOMS 644) / Gil-Segura-Temme algorithms across all quadrants:
  power series, Miller/Olver backward recurrence, Steed continued fraction
  CF1/CF2 with Wronskian normalization, Debye & Hankel uniform asymptotic
  expansions for large order/argument; spherical Bessel $j_n, y_n, i_n, k_n$;
  Bessel zeros $j_{\nu,k}, y_{\nu,k}$ via McMahon initial guess + Halley polish;
  Kelvin functions from $J_\nu(x e^{3\pi i/4})$ / $K_\nu(x e^{\pi i/4})$;
  Struve $H_\nu, L_\nu$ via Maclaurin + asymptotic + MacLeod Chebyshev.
- **Elliptic Integrals & Jacobian Elliptic Functions (`S21`):**
  **Carlson duplication algorithm** (`rf`, `rc`, `rd`, `rj`) to full 53-bit
  precision; Legendre $K, E, F(\phi, m), E(\phi, m), \Pi(n; \phi, m)$ derived
  directly from Carlson forms; Arithmetic-Geometric Mean (AGM) descending
  Landen transformation for Jacobian $\mathrm{sn}, \mathrm{cn}, \mathrm{dn}$
  and complex argument extensions.
- **Hypergeometric, Mathieu & Orthogonal Polynomials (`S22`):**
  Pearson-Olver-Porter multi-regime evaluation for ${}_1F_1(a;b;x)$,
  Tricomi $U(a,b,x)$ (Miller recurrence + asymptotic), and Gauss
  ${}_2F_1(a,b;c;z)$ (linear Euler/Pfaff/analytic-continuation transformations
  around $z=0, 1, \infty, \frac{1}{2}$ + reflection near $z = e^{\pm i\pi/3}$);
  **Mathieu characteristic values $a_r(q), b_r(q)$** via symmetric tridiagonal
  eigenvalue problem + Fourier coefficient eigenvectors for $\mathrm{ce}_r,
  \mathrm{se}_r$ and Bessel-product series for modified Mathieu $\mathrm{Mc},
  \mathrm{Ms}$; fast `f64` three-term recurrences for Legendre $P_n, P_\ell^m$,
  spherical harmonics $Y_\ell^m(\theta,\phi)$ (Condon-Shortley, overflow-safe
  normalized recurrence), Chebyshev $T_n/U_n$, Hermite $H_n$, Laguerre $L_n^\alpha$,
  Jacobi $P_n^{(\alpha,\beta)}$, real Riemann $\zeta(x)$, Hurwitz $\zeta(s,a)$,
  and dilogarithm $\mathrm{Li}_2(x)$.
- **Selective `lib/math/realinf` Sync:** Add arbitrary-precision Mathieu
  characteristic values and $\mathrm{ce}_r/\mathrm{se}_r$ to `SpecialBall`
  (closing the only `S01`-`S22` family not yet in `SpecialBall`).

### 2. Polynomial Roots (`PolyRoots`, `C02`)
- Overflow-safe closed forms for degrees 2, 3, and 4 (Kahan discriminant
  guard + depressed cubic/Ferrari + 1-2 Newton polish steps).
- **Jenkins-Traub three-stage variable-shift algorithm** (real quadratic-factor
  `rpoly` `c02ag` and complex linear-factor `cpoly` `c02af`) with Cauchy-radius
  scaling and composite deflation + **Aberth-Ehrlich simultaneous iteration**
  fallback for high-multiplicity clusters + final original-polynomial Newton
  polishing with condition/backward-error bounds.

### 3. Transcendental Roots & Nonlinear Systems (`RootFind`, `C05`)
- **1D:** Safeguarded Brent/Bus-Dekker (`c05ay`), **Alefeld-Potra-Shi TOMS 748**
  (cubic/inverse-quadratic enclosure), safeguarded Newton-Raphson & Halley,
  automatic geometric bracketing (`bracket`).
- **nD Dense Systems $F(x) = 0$:** **MINPACK Powell hybrid dogleg (`hybrd`/
  `hybrj`, `c05qb`/`c05qc`/`c05rb`/`c05rc`)** with QR Givens rank-1 Broyden
  updates and diagonal column scaling; damped Newton with Armijo backtracking;
  Good/Bad Broyden; and Type-I/II **Anderson acceleration** for fixed points.

### 4. Series Acceleration & Numerical Inverse Laplace (`Series`, `C06`)
- **Sequence & Series Acceleration:** Wynn $\varepsilon$-algorithm (lifted from
  private `Integrate.quad`), **Levin $u$-, $t$-, and $d$-transforms**
  (`c06ba`), Euler/van Wijngaarden alternating transform, and Clenshaw
  Chebyshev summation (`c06da`).
- **Inverse Laplace Transform $\mathcal{L}^{-1}\{F(s)\}(t)$:**
  - **Weeks method** (`c06lb`): Laguerre-series expansion via FFT on shifted
    abscissa $\sigma$ with automatic $(\sigma, b)$ selection.
  - **Crump / de Hoog-Knight-Stokes quotient-difference method** (`c06la`):
    Fourier-series discretization accelerated by Wynn $\varepsilon$ / qd.
  - **Fixed Talbot contour quadrature** (Abate-Valk\'o) for smooth decay.

### 5. Numerical Differentiation (`NumDiff`, `D04`)
- **High-order 1D derivatives up to order 14 (`d04aa`):** Lyness-Moler /
  Neville polynomial extrapolation on geometric step sequence with explicit
  truncation + roundoff error estimates.
- **Multivariate & Specialized:** Central/Richardson-extrapolated `gradient`,
  `jacobian`, `hessian` with automatic optimal step scaling; exact
  imaginary-part **complex-step derivative** ($f'(x) \approx \operatorname{Im}
  f(x + ih)/h$, zero subtractive cancellation); and Savitzky-Golay polynomial
  smoothing & derivative weights on uniform or non-uniform grids.

### 6. 1D & Multidimensional Quadrature (`Integrate`, `D01`)
- **1D Adaptive QUADPACK Completion:** Breakpoint `QAGP` (`d01ak`/user points),
  oscillatory $\cos(\omega x)/\sin(\omega x)$ Clenshaw-Curtis modified moments
  `QAWO` & semi-infinite Fourier `QAWF` (`d01an`/`d01am`), Cauchy principal
  value `QAWC` (`d01aq`), algebraic-logarithmic endpoint singularities `QAWS`
  (`d01ap`), plus thread-safe modern `d01rj`/`d01rk` options.
- **Gaussian, Clenshaw-Curtis, Double-Exponential & Tabular Rules:**
  Golub-Welsch `gaussJacobi`, `gaussChebyshev1`/`2`, `gaussLobatto`,
  `gaussRadau`, `gaussRational` (`d01tb`); FFT/DCT Clenshaw-Curtis;
  Takahasi-Mori `tanhSinh`; tabulated `trapz`, `simpson`, and **Gill-Miller
  4th-order cubic finite-difference quadrature** (`d01ga`).
- **Multidimensional Quadrature:** Iterated variable-limit 2D/3D (`d01da`,
  `dblquad`/`tplquad`); **Genz-Malik degree-7 adaptive cubature** (`d01fc`,
  hyper-rectangles up to $d \le 15$); **Smolyak sparse grids** (`d01es`,
  nested Patterson / Clenshaw-Curtis / Gauss-Kronrod 1D rules for moderate-to-
  high $d$); and stratified/antithetic **Monte Carlo (`d01gb`)** & randomized
  **QMC (`d01xb` over `lib/random/Qmc`)** with unbiased error estimates.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p1`):**
  - `Special` (`S01`-`S22`): differential comparison against 50-digit **`mpmath`**
    and Rune's **`SpecialBall`** across normal, small, large, negative,
    complex, and near-zero regimes + Wronskian & recurrence identities
    ($J_\nu Y_{\nu+1} - J_{\nu+1} Y_\nu = -2/(\pi x)$, $I_\nu K_{\nu+1} +
    I_{\nu+1} K_\nu = 1/x$, $\mathrm{Ai}\,\mathrm{Bi}' - \mathrm{Ai}'\,\mathrm{Bi} = 1/\pi$,
    $\mathrm{sn}^2 + \mathrm{cn}^2 = 1$).
  - `PolyRoots`: `NumPy.roots` + Vieta & polynomial residual $\|p(r_i)\| /
    \sum |a_k| |r_i|^k$ on Wilkinson $W_{20}$, clustered, and ill-scaled polys.
  - `RootFind`: `SciPy.optimize.root` on Mor\'e-Garbow-Hillstrom root benchmarks
    (Powell singular, Rosenbrock, Helical valley, Wood, Broyden tridiagonal).
  - `Series` / `NumDiff` / `Integrate`: `mpmath.invertlaplace`, `Autograd`
    exact derivatives, `SciPy.integrate.quad`/`nquad`, and `RealBall` reference
    integrals on Genz test families (oscillatory, product peak, corner peak,
    Gaussian, $C^0$, discontinuous).
- **16 MiB Fixed-Heap Bombs (`math/@bomb-bound`):** Degree-1000 polynomial,
  non-integrable $1/x^2$ singularity with `maxSubdivisions = 500`, dimension-50
  Genz-Malik cap check, high-level Smolyak sparse-grid node budget check, and
  divergent series acceleration -- all must return `converged = false` or raise
  `MathError.Error` cleanly without OOM.

---

## Milestone DAG (`P1.M0`-`P1.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P1.M0** | Draft and verify verbatim `*_sig.sml` headers for `Special` ext, `PolyRoots`, `RootFind`, `Series`, `NumDiff`, `Integrate` ext, and `lib/compat/nag/core` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P1.M1** | Implement `Special` `S13`-`S15` extensions (`Ei`/`E1`/`En`/`Si`/`Ci`/`Shi`/`Chi`/`li`, `regGammaPInv`/`QInv`/`regBetaIInv` lifted from `Dist`, `erfcinv`, Faddeeva `wofz`, Dawson, `erfi`, Lambert $W$) + migrate `Dist.quantile` | `P1.M0` |
| **P1.M2** | Implement `Special` `S17`-`S22` (`Airy`, real/complex Bessel `J/Y/I/K` & Hankel, spherical, zeros, Kelvin, Struve, Fresnel, Carlson/Legendre elliptic & Jacobi `sn/cn/dn`, `${}_1F_1`/`U`/`{}_2F_1`, Mathieu, orthogonal polys & $Y_\ell^m$) + Mathieu in `SpecialBall` | `P1.M1` |
| **P1.M3** | Implement `PolyRoots` (`C02` Jenkins-Traub/Laguerre/Aberth/degrees 2-4) & `RootFind` (`C05` 1D TOMS-748/Newton/Halley + nD Powell hybrid `hybrd`/`hybrj`, Broyden, damped Newton, Anderson) | `P1.M0` |
| **P1.M4** | Implement `Series` (`C06` Wynn/Levin/Chebyshev + Weeks/Crump/Talbot inverse Laplace) & `NumDiff` (`D04` Neville high-order, Richardson, complex-step, Savitzky-Golay) | `P1.M0` |
| **P1.M5** | Implement `Integrate` extensions (`D01` `QAGP`/`QAWO`/`QAWF`/`QAWC`/`QAWS`, Gauss-Jacobi/Cheb/Lobatto/Radau/CC/tanh-sinh, Gill-Miller, `dblquad`/`tplquad`, Genz-Malik, Smolyak sparse grids, MC/QMC) | `P1.M2`, `P1.M4` |
| **P1.M6** | Implement `lib/compat/nag/core` (`NagC02`, `NagC05`, `NagC06Series`, `NagD01`, `NagD04`, `NagS`) including pure step-state `irevcm` adapters for `c05az`/`d01rj` | `P1.M1`-`P1.M5` |
| **P1.M7** | Pillar 1 sign-off: `nagconf --only p1 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P1.M6` |
