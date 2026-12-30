# Linear Algebra

<!-- Area: Mathematics -->

Exact dense integer, rational, modular, generic, lattice, and quadratic-form
linear algebra in pure Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, and
`lib/math/realinf`, following Rune's global Magma/GAP row-vector convention
(0-based indexing, row Hermite Normal Form `T * A = H`, ascending Smith Normal
Form `d_1 | ... | d_k`, left kernels `{v : v * A = 0}`, row spaces, left solves
`X * A = B`, and row-basis lattices `G = B * B^T`, `T * B`, `T * G * T^T`).

## Modules

- `IntMat` (`INT_MAT`): Immutable dense integer matrices over `IntInf.int` with
  Bareiss and CRT modular determinants, exact fraction-free Bareiss Pfaffian
  (`pfaffian`), `detInt`, adjugate, Ryser/Glynn permanent, rank and `indexRank`,
  CRT-Hessenberg characteristic polynomial and minimal polynomial, block
  `directSum` and `kronecker`, row Hermite Normal Form (`hnf`,
  `hnfWithTransform`, `hnfMod`, `hnfModId`) plus explicit column HNF helpers
  (`colHnf`, `colHnfWithTransform`), ascending Smith Normal Form (`snf`,
  `elementaryDivisors`, `snfWithTransforms`, `snfRank`), exact LLL-reduced left
  and right integer kernels (`kerInt`, `rightKerInt`), and row saturation
  (`saturate`).
- `RatMat` (`RAT_MAT`): Exact dense rational matrices over `Rational.t` with
  denominator clearing, Hilbert matrices, `directSum`, `kronecker`, row-scaled
  Bareiss/CRT determinant, exact `pfaffian`, RREF with transform
  (`echelonForm`), Gauss-Jordan and Dixon lifting left/right solves (`invOpt`,
  `solveOpt`, `solveRightOpt`, `inverseImage`), row/column subspaces (`ker`,
  `rightKer`, `image`, `colSpace`, `imageCompl`, `intersect`, `supplement`),
  Hessenberg reduction, `charPoly`, `minPoly`, and Frobenius, Primary Rational,
  and Jordan canonical normal forms (`frobenius`, `primaryRationalForm`,
  `jordanFormOpt`).
- `MatFn` (`MATRIX`): Static functor building dense matrices over any
  compile-time `RING`.
- `MatCtx` (`MAT_CTX`): Generic linear algebra over runtime `RingCtx.ring_ctx`,
  `RingCtx.euclidean_ctx`, and `RingCtx.field_ctx` (`directSum`, `kronecker`,
  division-free `pfaffian`, `hnfEuclidean`, `snfEuclidean`, determinant, rank,
  inverse, `echelonForm`, left/right solves, inverse image, left/right kernel,
  row/column space, intersection, basis supplement, `charPoly`, `minPoly`,
  `frobenius`, `primaryRationalForm`, `jordanFormOpt`), plus arbitrary-modulus
  `Z/dZ` row-Howell linear algebra (`detMod`, `kerMod`, `imageMod`, `invMod`,
  `solveMod`, `modHnf`, `matReduce`).
- `Lattice` (`LATTICE`): Row-basis lattice reduction (`lll`, `lllGram`, `bkz`,
  `seysen`, `lllBall`), integer and algebraic relation detection (`linDep`,
  `algDep`), Fincke-Pohst / Schnorr-Euchner short- and closest-vector
  enumeration (`qfMinim`, `qfCvp`, `qfRep`, `thetaSeries`, `successiveMinima`,
  `dualGram`, lazy `forQfVec`), Plesken-Souvignier lattice automorphism and
  isomorphism backtracking (`qfAuto`, `qfAutoExport`, `qfIsomInit`, `qfIsom`,
  `qfOrbits`), and Voronoi perfection rank (`qfPerfection`).
- `QuadForm` (`QUAD_FORM`): General `n`-ary quadratic forms (`bil`, `eval`,
  `evalMat`, Lagrange/Gauss diagonalization `gaussRed`, Sylvester inertia
  `sign`, local determinant `minimize`, and Denis Simon's `solve` and `param`).
- `SparseMatBridge` (`SPARSE_MAT_BRIDGE`): Lossless conversions between dense
  `IntMat`, `RatMat`, and `MatCtx` matrices and `SparseExactCore.csr`, plus
  Magma `H28` sparse helpers (`density`, `directSum`, `kronecker`,
  `verticalJoin`, `horizontalJoin`, `submatrix`, `echelonForm`, `rowSpace`,
  `leftKernel`, `solveLeft`, `solveMatLeft`, `hnfInt`, `snfInt`,
  `leftKernelInt`, and `modularSolution`).
- `VecSpace` (`VEC_SPACE`): Embedded and abstract row-vector spaces over any
  `'a RingCtx.field_ctx` (Magma `H29`) with canonical RREF bases, user bases,
  membership, coordinates, subspace `sum`, `meet`, `complement`, `quotient`
  (with `MathMap.hom` projections), `directSum`, `dual`, `homSpace`, and
  inner-product spaces (`gramMatrix`, `orthogonalComplement`,
  `orthogonalBasis`).
- `PolarSpace` (`POLAR_SPACE`): Reflexive sesquilinear and quadratic forms
  (`Symplectic`, `Unitary`, `OrthogonalSym`, `OrthogonalQuad`) over arbitrary
  fields including characteristic `2` with Arf invariants, bilinear and
  singular radicals, Witt decomposition (`wittDecomposition`, `wittIndex`,
  `hyperbolicBasis`, `maximalTotallyIsotropic`), Magma standard-form
  `transformForm`, `formType`, and `isIsometry` (Magma `H30`).
- `ModRng` (`MOD_RNG`): Free and finitely generated `R`-modules over Euclidean
  domains (`RingCtx.euclidean_ctx`, including `Z` and `K[x]`) and general rings
  (`RingCtx.ring_ctx`) with row-HNF submodules, `member`, `coordinates`, `sum`,
  `meet`, `quotient`, exact ascending invariant factors and elementary divisors
  via `MatCtx.snfEuclidean`, `torsionSubmodule`, `kernel`, `image`, `homSpace`,
  and `directSum` (Magma `H59`-`H60`).
- `ChainComplex` (`CHAIN_COMPLEX`): Bounded graded chain complexes over `Z`
  (`IntMat` / `SparseExactCore`) and over arbitrary fields (`MatCtx`) under
  row-action convention (`d_{k+1} * d_k = 0`), providing `homologyZ`
  (`AbelianGroup.t`), `homologyField` (`VecSpace.t`), Betti numbers, Euler
  characteristic, exactness, chain maps with `inducedHomology`, `shift`,
  `directSum`, and `mappingCone` (Magma `H62`).
- `Multilinear` (`MULTILINEAR`): Brooksbank-Wilson multilinear maps and tensor
  spaces `V_1 x ... x V_v -> V_0` over arbitrary fields with structure-constant
  tensors, evaluation, `systemOfForms`, `slice`, `contraction`, per-slot
  `radical`, `isNondegenerate`, `isAlternating`, `isSymmetric`, linear-system
  `derivations`, `centroid`, `leftNucleus`, `midNucleus`, `rightNucleus`,
  `adjointAlgebra`, `homotopismCheck`, `isotopismCheck`, and
  `centralDecomposition` / `orthogonalDecomposition` via primitive orthogonal
  idempotents (Magma `H63`).
- `LatticeExt` (`LATTICE_EXT`): Magma `H31` lattice extensions in row-basis
  convention: standard and root lattices (`A_n`, `D_n`, `E_6`, `E_7`, `E_8`),
  Leech `Lambda_24`, Coxeter-Todd `K_12`, and Barnes-Wall `BW_16`; sublattices,
  `evenSublattice`, `dualLattice`, `overlayLattice`, `directSum`,
  `tensorProduct`, `index`, `discriminant`, `level`; exact `voronoiCell`
  (relevant vectors, exact double-description vertices, covering radius
  squared); Conway-Sloane `localJordan`, canonical `genusSymbol`, `isSameGenus`,
  exact Smith-Minkowski-Siegel `mass`; and Kneser `pNeighbours` and
  mass-certified `genusRepresentatives`.
- `QuadFormExt` (`QUAD_FORM_EXT`): Magma `H34` quadratic form extensions over
  finite fields `F_q` (`diagonalizeFinite`, `char2CanonicalFinite`,
  `arfInvariantFinite`, `wittIndexFinite`, `isotropicVectorFinite`,
  `isIsometricFinite`), local fields `Q_p` / `R`, and global `Q`
  (`diagonalizeRat`, `hasseWittInvariant`, `wittInvariant`, `ramifiedPrimes`,
  `isIsometricPadic`, `isIsometricRat`, `isIsotropicPadic`, `isIsotropicRat`,
  `wittIndexRat`, `isotropicSubspaceRat`, `wittDecompositionRat`).

## Quick start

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
