# Multivariate Interpolation & Curve/Surface Fitting

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 multivariate interpolation, B-spline curve and surface
fitting, Chebyshev polynomial approximation, discrete and continuous minimax
approximation, and rational approximation (`lib/math/interp`), providing Layer
1 numerical kernels for NAG Mark 31.1 Chapters `E01` and `E02`.

## Modules

- **Errors & Resource Limits:** `InterpError` (`INTERP_ERROR`) and
  `InterpLimits` (`INTERP_LIMITS`) enforce pre-allocation node, dimension,
  degree, knot, iteration, and cell bounds.
- **1D Advanced Interpolation (`E01`):** `Interp1d` (`INTERP_1D`) provides
  Berrut-Trefethen barycentric Lagrange and Chebyshev interpolation, pole-free
  Floater-Hormann rational interpolation, general osculatory Newton-Hermite
  interpolation, and arbitrary-degree banded B-spline interpolation.
- **Gridded nD Interpolation (`E01`):** `InterpGrid` (`INTERP_GRID`) provides
  arbitrary-dimension regular-grid nearest, multilinear, Catmull-Rom, C2
  bicubic/tricubic spline, and tensor-product B-spline interpolation with
  analytical gradients and exact box integration.
- **Scattered 2D/3D/nD Interpolation (`E01`):** `InterpScattered`
  (`INTERP_SCATTERED`) provides a pure KD-tree index, Renka modified quadratic
  and cubic Shepard interpolation, polynomial-augmented RBF interpolation
  (thin-plate spline, multiquadric, inverse multiquadric, Gaussian,
  polyharmonic, Wendland C2/C4), 2D/3D Delaunay piecewise-linear, 2D C1
  Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation.
- **FITPACK B-Spline Fitting (`E02`):** `BSplineFit` (`BSPLINE_FIT`) provides
  fixed-knot weighted least-squares curves and surfaces, Dierckx automatic-knot
  smoothing splines, exact evaluation/derivatives/integrals, and
  shape-constrained B-spline fitting.
- **Chebyshev, Minimax & Rational Approximation (`E02`):** `ChebFit`
  (`CHEB_FIT`), `MinimaxFit` (`MINIMAX_FIT`), and `RationalApprox`
  (`RATIONAL_APPROX`) provide 1D/2D Forsythe Chebyshev fitting and calculus,
  discrete L1/Linf Barrodale-Roberts/Phillips fitting, continuous second Remez
  exchange with equioscillation certificates, SVD-stabilized Robust Pade, and
  real/complex AAA rational approximation.
- **Pretty-Printing & REPL Integration:** `InterpPretty` (`INTERP_PRETTY`) and
  `InterpRepl` (`INTERP_REPL`).
