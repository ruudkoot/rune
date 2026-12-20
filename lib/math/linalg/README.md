# Linear Algebra

<!-- Area: Mathematics, time, and finance -->

Exact dense integer, rational, modular, generic, lattice, and quadratic-form
linear algebra in pure Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, and
`lib/math/realinf`.

## Modules

- `IntMat` (`INT_MAT`): Immutable dense integer matrices over `IntInf.int` with
  Bareiss and CRT modular determinants, `detInt`, adjugate, Ryser/Glynn
  permanent, rank and `indexRank`, CRT-Hessenberg characteristic polynomial and
  minimal polynomial, column Hermite Normal Form (`hnf`, `hnfWithTransform`,
  `hnfMod`, `hnfModId`), Smith Normal Form (`snf`, `snfWithTransforms`,
  `snfRank`), exact LLL-reduced integer right kernel (`kerInt`), and `matrixQz`.
- `RatMat` (`RAT_MAT`): Exact dense rational matrices over `Rational.t` with
  denominator clearing, Hilbert matrices, row-scaled Bareiss/CRT determinant,
  Gauss-Jordan and Dixon lifting linear solves (`invOpt`, `solveOpt`,
  `inverseImage`), subspaces (`ker`, `image`, `imageCompl`, `intersect`,
  `supplement`), Hessenberg reduction, `charPoly`, `minPoly`, and Frobenius
  rational canonical normal form.
- `MatFn` (`MATRIX`): Static functor building dense matrices over any
  compile-time `RING`.
- `MatCtx` (`MAT_CTX`): Generic linear algebra over runtime `RingCtx.ring_ctx`
  and `RingCtx.field_ctx` (determinant, rank, inverse, solve, inverse image,
  kernel, image, intersection, basis supplement, `charPoly`, `minPoly`,
  `frobenius`), plus arbitrary-modulus `Z/dZ` linear algebra (`detMod`,
  `kerMod`, `imageMod`, `invMod`, `solveMod`, `modHnf`, `matReduce`).
- `Lattice` (`LATTICE`): Exact/Gram LLL (`lll`, `lllGram`, `lllBall`), integer
  and algebraic relation detection (`linDep`, `algDep`), Fincke-Pohst /
  Schnorr-Euchner short- and closest-vector enumeration (`qfMinim`, `qfCvp`,
  `qfRep`, lazy `forQfVec`), Plesken-Souvignier lattice automorphism and
  isomorphism backtracking (`qfAuto`, `qfAutoExport`, `qfIsomInit`, `qfIsom`,
  `qfOrbits`), and Voronoi perfection rank (`qfPerfection`).
- `QuadForm` (`QUAD_FORM`): General `n`-ary quadratic forms (`bil`, `eval`,
  `evalMat`, Lagrange/Gauss diagonalization `gaussRed`, Sylvester inertia
  `sign`, certified `cholesky` and `jacobi`, local determinant `minimize`,
  Denis Simon's `solve` and `param`), plus certified `BallLinAlg` wrappers
  (`matQr`, `matHouseholder`, `matEigen`, `normL2`, `normLp`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/realinf --library math/linalg` *)
    val m = IntMat.fromRows (Vector.fromList [
      Vector.fromList (List.map IntInf.fromInt [2, 4, 6]),
      Vector.fromList (List.map IntInf.fromInt [1, 3, 5])
    ])
    val {h, u} = IntMat.hnfWithTransform m
    val d = IntMat.snf m
    val k = IntMat.kerInt m
    val e8 = IntMat.tabulate (8, 8, fn (i, j) => IntInf.fromInt (if i = j then 2 else 0))
    val minVecs = Lattice.qfMinim {gram = e8, boundOpt = NONE, maxVecsOpt = NONE}
