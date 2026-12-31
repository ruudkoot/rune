# NAG Compatibility: Special Functions, Roots, Series, Differentiation & Quadrature

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/core`) covering
chapters `C02`, `C05`, `C06` (series and inverse Laplace), `D01`, `D04`, and
`S01`-`S22` via shallow delegation over `lib/math/float`.

## Isolation Boundary

`lib/compat/nag/core` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All numerical algorithms live in
Layer 1 (`lib/math/float`); every chapter module exposes canonical NAG short
names alongside descriptive long-name aliases, with pure immutable step-state
reverse-communication adapters where NAG defines `irevcm` (`c05az`, `d01ra`,
`d01rk`).

## Signatures

- **Zeros of Polynomials (`C02`):** `NAG_C02` (`NagC02`) delegating to
  `PolyRoots`.
- **Transcendental Roots & Nonlinear Systems (`C05`):** `NAG_C05` (`NagC05`)
  delegating to `RootFind` and `Special`, including pure step-state reverse
  communication for `c05az`.
- **Series Acceleration & Inverse Laplace (`C06`):** `NAG_C06_SERIES`
  (`NagC06Series`) delegating to `Series`.
- **1D & Multidimensional Quadrature (`D01`):** `NAG_D01` (`NagD01`) delegating
  to `Integrate`, including pure step-state reverse communication for `d01ra`
  and `d01rk`.
- **Numerical Differentiation (`D04`):** `NAG_D04` (`NagD04`) delegating to
  `NumDiff`.
- **Special Functions (`S01`-`S22`):** `NAG_S` (`NagS`) delegating to
  `Special`, `Complex`, and Basis `Math`.
