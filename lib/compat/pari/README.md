# PARI/GP Compatibility Facade

<!-- Area: Mathematics, time, and finance -->

Shallow PARI/GP 2.19.1 compatibility layer over Rune's strongly typed Layer 1
`lib/math/*` libraries (`PariGen` and `PariPart1`).

## Isolation Boundary

`lib/compat/pari` is strictly an end-user / differential-testing compatibility
facade. Zero libraries under `lib/` may depend on `lib/compat/*`; all core
mathematical algorithms live in `lib/math/*`, and every function in `PariPart1`
is a thin adapter unpacking `PariGen.gen` arguments, dispatching to `lib/math/*`,
and re-wrapping the result.

## Modules

- `PariGen` (`PARI_GEN`): Dynamic GP value sum type (`GInt`, `GReal`, `GFrac`,
  `GComplex`, `GIntMod`, `GFfElt`, `GPadic`, `GQuad`, `GPolMod`, `GPol`,
  `GSer`, `GRFrac`, `GQfb`, `GVec`, `GCol`, `GMat`, `GList`, `GStr`,
  `GVecSmall`, `GInf`, `GMap`, `GClosure`, and Wave-B math handles), immutable
  execution context `PariGen.ctx`, GP type tag inspection, canonical GP
  formatting, and GP literal/expression parsing.
- `PARI`: Complete 1,101-member PARI/GP 2.19.1 mathematical compatibility
  signature.
- `PariPart1` (`PARI_PART1`): Wave-B implementation covering number theory,
  combinatorics, `znstar` / Conrey Dirichlet characters, GP conversions and
  operators, 12 mathematical iterators, univariate/multivariate polynomials,
  special polynomials, rational functions, formal power series, p-adics, exact
  and ball linear algebra, lattices, quadratic forms, real/complex
  transcendentals, `BallAnalysis` numerical calculus, and `LSeries`.
