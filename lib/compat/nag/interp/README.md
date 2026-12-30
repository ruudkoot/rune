# NAG Compatibility: Interpolation & Curve/Surface Fitting (E01-E02)

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/interp`) covering
Chapter `E01` (*Interpolation*) and Chapter `E02` (*Curve and Surface
Fitting*) via shallow delegation over `lib/math/interp` and
`lib/math/float/Spline`.

## Isolation Boundary

`lib/compat/nag/interp` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All 1D, gridded, scattered,
B-spline, Chebyshev, minimax, and rational approximation kernels live in Layer
1 (`lib/math/interp` and `lib/math/float`); every chapter module exposes
canonical NAG short names alongside descriptive long-name aliases as thin
wrappers.

## Signatures

- **Interpolation (`E01`):** `NAG_E01` (`NagE01`) covering osculatory
  Newton-Hermite (`e01ae`), 1D cubic and monotone PCHIP spline interpolation,
  derivatives, and integration (`e01ba`, `e01be`-`e01bh`), 2D bicubic spline
  interpolation on rectangular grids (`e01da`), 2D C1 Clough-Tocher scattered
  interpolation (`e01sa`, `e01sb`), 2D/3D/nD Renka modified Shepard
  (`e01sg`/`sh`, `e01tg`/`th`, `e01zg`/`zh`), and nD RBF interpolation
  (`e01zm`).
- **Curve and Surface Fitting (`E02`):** `NAG_E02` (`NagE02`) covering 1D/2D
  Chebyshev series fitting, evaluation, differentiation, and integration
  (`e02ad`-`e02ak`, `e02ca`-`e02cb`), continuous Remez minimax polynomials
  (`e02al`), 1D/2D fixed-knot weighted least-squares and FITPACK automatic-knot
  smoothing B-splines with derivatives and integrals (`e02ba`-`e02bg`,
  `e02da`-`e02df`), discrete L1 and L-infinity linear fitting (`e02ga`,
  `e02gc`), and Robust Pade rational approximation (`e02ra`, `e02rb`).
