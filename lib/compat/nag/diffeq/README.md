# NAG Compatibility: Differential & Integral Equations (D02, D05)

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/diffeq`) covering
Chapter `D02` (*Ordinary Differential Equations*) and Chapter `D05`
(*Integral Equations*) via shallow delegation over `lib/math/diffeq`.

## Isolation Boundary

`lib/compat/nag/diffeq` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All ODE, DAE, BVP, Sturm-Liouville,
and integral-equation kernels live in Layer 1 (`lib/math/diffeq`); every
chapter module exposes canonical NAG short names alongside descriptive
long-name aliases as thin wrappers.

## Signatures

- **Ordinary Differential Equations (`D02`):** `NAG_D02` (`NagD02`) covering
  variable-order Adams (`d02cj`, `d02qf`), stiff BDF with root stopping and
  dense/banded/sparse Jacobians (`d02ej`, `d02mv`, `d02nb`, `d02nc`, `d02ne`),
  explicit Runge-Kutta setup and range integration (`d02pv`, `d02pe`),
  Lobatto IIIA collocation setup/solve/interpolation (`d02tv`, `d02tk`,
  `d02tz`), deferred-correction finite-difference BVPs (`d02ga`, `d02gb`),
  shooting BVPs (`d02ha`), and regular/singular Sturm-Liouville eigenvalues
  and eigenfunctions (`d02ka`, `d02kd`, `d02ke`).
- **Integral Equations (`D05`):** `NAG_D05` (`NagD05`) covering linear
  nonsingular Fredholm 2nd-kind smooth and split-kernel equations (`d05aa`,
  `d05ab`) and weakly-singular Abel-Volterra 1st- and 2nd-kind equations
  (`d05ba`, `d05bd`, `d05be`).
