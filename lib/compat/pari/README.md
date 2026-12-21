# PARI/GP Compatibility Facade

<!-- Area: Mathematics, time, and finance -->

Shallow PARI/GP 2.19.1 compatibility layer over Rune's strongly typed Layer 1
`lib/math/*` libraries (`PariGen`, `PariPart1`, and full 1,101-function `Pari`),
with a companion plotting bridge in `lib/compat/pari/plot` (`PariPlot`, 33
graphic functions).

## Isolation Boundary

`lib/compat/pari` (including `lib/compat/pari/plot`) is strictly an end-user /
differential-testing compatibility facade. Zero libraries under `lib/`
outside `lib/compat/*` may depend on `lib/compat/*`; all core mathematical
algorithms live in `lib/math/*`, and every function in `PariPart1` and `Pari`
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
- `PariPart1` (`PARI_PART1`): Lower-domain implementation covering number theory,
  combinatorics, `znstar` / Conrey Dirichlet characters, GP conversions and
  operators, 12 mathematical iterators, univariate/multivariate polynomials,
  special polynomials, rational functions, formal power series, p-adics, exact
  and ball linear algebra, lattices, quadratic forms, real/complex
  transcendentals, `BallAnalysis` numerical calculus, and `LSeries`.
- `Pari` (`PARI`): Full 1,101-function facade extending `PariPart1` across
  number fields (`nf*`, `bnf*`, `bnr*`, `ideal*`, `rnf*`, `galois*`, `gchar*`,
  `quad*`, `thue*`, `subcyclo*`), associative & central simple algebras
  (`alg*`), elliptic & hyperelliptic/genus-2 curves (`ell*`, `hyperell*`,
  `genus2*`), modular forms & modular symbols (`mf*`, `ms*`, `ellweilcurve`,
  `ellpadic*`), hypergeometric motives (`hgm*`), and upper-domain L-functions
  (`lfun*`, `mffromlfun`).
- `lib/compat/pari/plot` (`PariPlot :> PARI_PLOT`): All 33 PARI/GP `graphic`
  plotting and SVG/PS/PNG/PDF/ASCII export functions layered over `lib/plot`
  and `lib/draw`.
