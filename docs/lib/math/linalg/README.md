# Linear Algebra

Exact dense integer, rational, modular, generic, lattice, and quadratic-form
linear algebra in pure Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, and
`lib/math/realinf`, following Rune's global Magma/GAP row-vector convention
(0-based indexing, row Hermite Normal Form `T * A = H`, ascending Smith Normal
Form `d_1 | ... | d_k`, left kernels `{v : v * A = 0}`, row spaces, left solves
`X * A = B`, and row-basis lattices `G = B * B^T`, `T * B`, `T * G * T^T`).

\#\# Modules

- [`IntMat`](str/IntMat.md) ([`INT_MAT`](sig/INT_MAT.md)): Immutable dense integer matrices over `IntInf.int` with
  Bareiss and CRT modular determinants, exact fraction-free Bareiss Pfaffian
  (`pfaffian`), `detInt`, adjugate, Ryser/Glynn permanent, rank and `indexRank`,
  CRT-Hessenberg characteristic polynomial and minimal polynomial, block
  `directSum` and `kronecker`, row Hermite Normal Form (`hnf`,
  `hnfWithTransform`, `hnfMod`, `hnfModId`) plus explicit column HNF helpers
  (`colHnf`, `colHnfWithTransform`), ascending Smith Normal Form (`snf`,
  `elementaryDivisors`, `snfWithTransforms`, `snfRank`), exact LLL-reduced left
  and right integer kernels (`kerInt`, `rightKerInt`), and row saturation
  (`saturate`).
- [`RatMat`](str/RatMat.md) ([`RAT_MAT`](sig/RAT_MAT.md)): Exact dense rational matrices over `Rational.t` with
  denominator clearing, Hilbert matrices, `directSum`, `kronecker`, row-scaled
  Bareiss/CRT determinant, exact `pfaffian`, RREF with transform
  (`echelonForm`), Gauss-Jordan and Dixon lifting left/right solves (`invOpt`,
  `solveOpt`, `solveRightOpt`, `inverseImage`), row/column subspaces (`ker`,
  `rightKer`, `image`, `colSpace`, `imageCompl`, `intersect`, `supplement`),
  Hessenberg reduction, `charPoly`, `minPoly`, and Frobenius, Primary Rational,
  and Jordan canonical normal forms (`frobenius`, `primaryRationalForm`,
  `jordanFormOpt`).
- [`MatFn`](fun/MatFn.md) ([`MATRIX`](sig/MATRIX.md)): Static functor building dense matrices over any
  compile-time `RING`.
- [`MatCtx`](str/MatCtx.md) ([`MAT_CTX`](sig/MAT_CTX.md)): Generic linear algebra over runtime `RingCtx.ring_ctx`,
  `RingCtx.euclidean_ctx`, and `RingCtx.field_ctx` (`directSum`, `kronecker`,
  division-free `pfaffian`, `hnfEuclidean`, `snfEuclidean`, determinant, rank,
  inverse, `echelonForm`, left/right solves, inverse image, left/right kernel,
  row/column space, intersection, basis supplement, `charPoly`, `minPoly`,
  `frobenius`, `primaryRationalForm`, `jordanFormOpt`), plus arbitrary-modulus
  `Z/dZ` row-Howell linear algebra (`detMod`, `kerMod`, `imageMod`, `invMod`,
  `solveMod`, `modHnf`, `matReduce`).
- [`Lattice`](str/Lattice.md) ([`LATTICE`](sig/LATTICE.md)): Row-basis lattice reduction (`lll`, `lllGram`, `bkz`,
  `seysen`, `lllBall`), integer and algebraic relation detection (`linDep`,
  `algDep`), Fincke-Pohst / Schnorr-Euchner short- and closest-vector
  enumeration (`qfMinim`, `qfCvp`, `qfRep`, `thetaSeries`, `successiveMinima`,
  `dualGram`, lazy `forQfVec`), Plesken-Souvignier lattice automorphism and
  isomorphism backtracking (`qfAuto`, `qfAutoExport`, `qfIsomInit`, `qfIsom`,
  `qfOrbits`), and Voronoi perfection rank (`qfPerfection`).
- [`QuadForm`](str/QuadForm.md) ([`QUAD_FORM`](sig/QUAD_FORM.md)): General `n`\-ary quadratic forms (`bil`, `eval`,
  `evalMat`, Lagrange/Gauss diagonalization `gaussRed`, Sylvester inertia
  `sign`, local determinant `minimize`, and Denis Simon's `solve` and `param`).

\#\# Quick start

```sml
(* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/realinf --library math/linalg` *)
val m = IntMat.fromRows (Vector.fromList [
  Vector.fromList (List.map IntInf.fromInt [2, 4, 6]),
  Vector.fromList (List.map IntInf.fromInt [1, 3, 5])
])
val {h, t} = IntMat.hnfWithTransform m
val d = IntMat.snf m
val k = IntMat.kerInt m
val e8 = IntMat.tabulate (8, 8, fn (i, j) => IntInf.fromInt (if i = j then 2 else 0))
val minVecs = Lattice.qfMinim {gram = e8, boundOpt = NONE, maxVecsOpt = NONE}
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`INT_MAT`](sig/INT_MAT.md) | Exact dense integer linear algebra over `Z` following Rune's global Magma/GAP row-vector convention: row Hermite Normal Form (`T * A = H`), ascending Smith Normal Form (`d_1 \| d_2 \| ... \| d_k`), left integer kernel (`{v in Z^m : v * A = 0}`), row space, Bareiss/modular determinant, permanent, characteristic/minimal polynomials, Kronecker/direct-sum/Pfaffian, and explicit column-oriented helpers for PARI compatibility. |
| [`LATTICE`](sig/LATTICE.md) | Exact and real lattice reduction, integer relation detection, short and closest vector enumeration, duals, theta series, successive minima, and lattice automorphism/isomorphism groups following Rune's global Magma/GAP row-basis convention (`G = B * B^T`, transformation `T * B`, Gram action `T * G * T^T`, row vectors `v * G * v^T`). |
| [`MATH_LINALG_REPL`](sig/MATH_LINALG_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`IntMat.t`](sig/INT_MAT.md#type-t) and [`RatMat.t`](sig/RAT_MAT.md#type-t). |
| [`MATRIX`](sig/MATRIX.md) | Static functor signature for dense matrices over a compile-time `RING`. |
| [`MAT_CTX`](sig/MAT_CTX.md) | Runtime-context exact linear algebra over any `RingCtx` / `EuclideanCtx` / `FieldCtx` (row-vector convention) and modular linear algebra over `Z/dZ`. |
| [`QUAD_FORM`](sig/QUAD_FORM.md) | General n-ary quadratic forms over exact integers and rationals. |
| [`RAT_MAT`](sig/RAT_MAT.md) | Exact dense rational linear algebra over `Q` following Rune's global Magma/GAP row-vector convention: RREF with transform (`transform * A = echelon`), left kernel (`{v : v * A = 0}`), row space (`image`), left linear solves (`X * A = B`), Jordan/Frobenius/PrimaryRational/Hessenberg normal forms, Kronecker/direct-sum/Pfaffian, and explicit right-action helpers. |

## Functors

| Functor |  |
| --- | --- |
| [`MatFn`](fun/MatFn.md) | MatFn: static functor building dense matrices over any compile-time `RING`. |

---

<sub>Generated by runedoc; do not edit.</sub>
