# Multivariate Interpolation &amp; Curve/Surface Fitting

Pure Standard ML '97 multivariate interpolation, B-spline curve and surface
fitting, Chebyshev polynomial approximation, discrete and continuous minimax
approximation, and rational approximation (`lib/math/interp`), providing Layer
1 numerical kernels for NAG Mark 31.1 Chapters `E01` and `E02`.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`InterpError`](str/InterpError.md) ([`INTERP_ERROR`](sig/INTERP_ERROR.md)) and
  [`InterpLimits`](str/InterpLimits.md) ([`INTERP_LIMITS`](sig/INTERP_LIMITS.md)) enforce pre-allocation node, dimension,
  degree, knot, iteration, and cell bounds.
- \*\*1D Advanced Interpolation (`E01`):\*\* [`Interp1d`](str/Interp1d.md) ([`INTERP_1D`](sig/INTERP_1D.md)) provides
  Berrut-Trefethen barycentric Lagrange and Chebyshev interpolation, pole-free
  Floater-Hormann rational interpolation, general osculatory Newton-Hermite
  interpolation, and arbitrary-degree banded B-spline interpolation.
- \*\*Gridded nD Interpolation (`E01`):\*\* [`InterpGrid`](str/InterpGrid.md) ([`INTERP_GRID`](sig/INTERP_GRID.md)) provides
  arbitrary-dimension regular-grid nearest, multilinear, Catmull-Rom, C2
  bicubic/tricubic spline, and tensor-product B-spline interpolation with
  analytical gradients and exact box integration.
- \*\*Scattered 2D/3D/nD Interpolation (`E01`):\*\* [`InterpScattered`](str/InterpScattered.md)
  ([`INTERP_SCATTERED`](sig/INTERP_SCATTERED.md)) provides a pure KD-tree index, Renka modified quadratic
  and cubic Shepard interpolation, polynomial-augmented RBF interpolation
  (thin-plate spline, multiquadric, inverse multiquadric, Gaussian,
  polyharmonic, Wendland C2/C4), 2D/3D Delaunay piecewise-linear, 2D C1
  Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation.
- \*\*FITPACK B-Spline Fitting (`E02`):\*\* [`BSplineFit`](str/BSplineFit.md) ([`BSPLINE_FIT`](sig/BSPLINE_FIT.md)) provides
  fixed-knot weighted least-squares curves and surfaces, Dierckx automatic-knot
  smoothing splines, exact evaluation/derivatives/integrals, and
  shape-constrained B-spline fitting.
- \*\*Chebyshev, Minimax &amp; Rational Approximation (`E02`):\*\* [`ChebFit`](str/ChebFit.md)
  ([`CHEB_FIT`](sig/CHEB_FIT.md)), [`MinimaxFit`](str/MinimaxFit.md) ([`MINIMAX_FIT`](sig/MINIMAX_FIT.md)), and [`RationalApprox`](str/RationalApprox.md)
  ([`RATIONAL_APPROX`](sig/RATIONAL_APPROX.md)) provide 1D/2D Forsythe Chebyshev fitting and calculus,
  discrete L1/Linf Barrodale-Roberts/Phillips fitting, continuous second Remez
  exchange with equioscillation certificates, SVD-stabilized Robust Pade, and
  real/complex AAA rational approximation.
- \*\*Pretty-Printing &amp; REPL Integration:\*\* [`InterpPretty`](str/InterpPretty.md) ([`INTERP_PRETTY`](sig/INTERP_PRETTY.md)) and
  [`InterpRepl`](str/InterpRepl.md) ([`INTERP_REPL`](sig/INTERP_REPL.md)).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`BSPLINE_FIT`](sig/BSPLINE_FIT.md) | FITPACK-style 1D B-spline curve and 2D tensor-product B-spline surface fitting: fixed-knot weighted least squares via banded Givens QR with SVD fallback, Dierckx automatic-knot smoothing splines, exact evaluation, arbitrary-order partial derivatives, definite integrals, and shape-constrained B-spline fitting. |
| [`CHEB_FIT`](sig/CHEB_FIT.md) | 1D and 2D Chebyshev series representation, Clenshaw evaluation, Forsythe orthogonal polynomial weighted least-squares fitting, exact Chebyshev differentiation and integration recurrences, and monomial basis conversion. |
| [`INTERP_1D`](sig/INTERP_1D.md) | One-dimensional advanced interpolation: Berrut-Trefethen barycentric Lagrange and Chebyshev interpolation, pole-free Floater-Hormann rational interpolation, osculatory Newton-Hermite interpolation, and arbitrary-degree banded interpolating B-splines. |
| [`INTERP_ERROR`](sig/INTERP_ERROR.md) | Structured diagnostic error codes and uniform exception shared across `lib/math/interp` and `lib/compat/nag/interp`. |
| [`INTERP_GRID`](sig/INTERP_GRID.md) | Arbitrary-dimension regular-grid interpolation supporting nearest-neighbor, multilinear, Catmull-Rom cubic convolution, C2 bicubic/nD cubic splines, and arbitrary-degree tensor-product B-splines with exact gradients and axis-aligned box integration. |
| [`INTERP_LIMITS`](sig/INTERP_LIMITS.md) | Pre-allocation and solver resource bounds shared across `lib/math/interp` to guard against oversized grids, knot bombs, and runaway iterations. |
| [`INTERP_PRETTY`](sig/INTERP_PRETTY.md) | Pretty-printing layout documents and summaries for `lib/math/interp` interpolants, B-spline curves and surfaces, Chebyshev polynomials, Remez certificates, and rational approximants using `lib/pretty`. |
| [`INTERP_REPL`](sig/INTERP_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Interp1d.t`](sig/INTERP_1D.md#type-t), [`InterpGrid.t`](sig/INTERP_GRID.md#type-t), [`InterpScattered.t`](sig/INTERP_SCATTERED.md#type-t), [`BSplineFit.curve`](sig/BSPLINE_FIT.md#type-curve), [`BSplineFit.surface`](sig/BSPLINE_FIT.md#type-surface), [`ChebFit.poly1d`](sig/CHEB_FIT.md#type-poly1d), [`ChebFit.poly2d`](sig/CHEB_FIT.md#type-poly2d), [`RationalApprox.t`](sig/RATIONAL_APPROX.md#type-t), and [`RationalApprox.complex_t`](sig/RATIONAL_APPROX.md#type-complex_t). |
| [`INTERP_SCATTERED`](sig/INTERP_SCATTERED.md) | Scattered 2D, 3D, and n-dimensional interpolation backed by a pure KD-tree spatial index: Renka modified quadratic and cubic Shepard, polynomial-augmented Radial Basis Functions (thin-plate spline, multiquadric, inverse multiquadric, Gaussian, polyharmonic, Wendland C2/C4), 2D/3D Delaunay linear, 2D C1 Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation. |
| [`MINIMAX_FIT`](sig/MINIMAX_FIT.md) | Discrete L1 and L-infinity linear fitting (Barrodale-Roberts / Barrodale-Phillips simplex with optional `FloatSimplex` optimality certification) and continuous Chebyshev minimax polynomial approximation via the second Remez exchange algorithm with exact equioscillation certificates. |
| [`RATIONAL_APPROX`](sig/RATIONAL_APPROX.md) | Floating-point rational approximation: Gonnet-Guttel-Trefethen SVD-stabilized Robust Pade approximants (immune to Froissart doublets) and Nakatsukasa-Sete- Trefethen real and complex AAA barycentric rational approximants with exact pole, residue, and zero extraction. |

---

<sub>Generated by runedoc; do not edit.</sub>
