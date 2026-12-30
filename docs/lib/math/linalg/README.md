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
- [`SparseMatBridge`](str/SparseMatBridge.md) ([`SPARSE_MAT_BRIDGE`](sig/SPARSE_MAT_BRIDGE.md)): Lossless conversions between dense
  [`IntMat`](str/IntMat.md), [`RatMat`](str/RatMat.md), and [`MatCtx`](str/MatCtx.md) matrices and `SparseExactCore.csr`, plus
  Magma `H28` sparse helpers (`density`, `directSum`, `kronecker`,
  `verticalJoin`, `horizontalJoin`, `submatrix`, `echelonForm`, `rowSpace`,
  `leftKernel`, `solveLeft`, `solveMatLeft`, `hnfInt`, `snfInt`,
  `leftKernelInt`, and `modularSolution`).
- [`VecSpace`](str/VecSpace.md) ([`VEC_SPACE`](sig/VEC_SPACE.md)): Embedded and abstract row-vector spaces over any
  `'a RingCtx.field_ctx` (Magma `H29`) with canonical RREF bases, user bases,
  membership, coordinates, subspace `sum`, `meet`, `complement`, `quotient`
  (with `MathMap.hom` projections), `directSum`, `dual`, `homSpace`, and
  inner-product spaces (`gramMatrix`, `orthogonalComplement`,
  `orthogonalBasis`).
- [`PolarSpace`](str/PolarSpace.md) ([`POLAR_SPACE`](sig/POLAR_SPACE.md)): Reflexive sesquilinear and quadratic forms
  (`Symplectic`, `Unitary`, `OrthogonalSym`, `OrthogonalQuad`) over arbitrary
  fields including characteristic `2` with Arf invariants, bilinear and
  singular radicals, Witt decomposition (`wittDecomposition`, `wittIndex`,
  `hyperbolicBasis`, `maximalTotallyIsotropic`), Magma standard-form
  `transformForm`, `formType`, and `isIsometry` (Magma `H30`).
- [`ModRng`](str/ModRng.md) ([`MOD_RNG`](sig/MOD_RNG.md)): Free and finitely generated `R`\-modules over Euclidean
  domains (`RingCtx.euclidean_ctx`, including `Z` and `K[x]`) and general rings
  (`RingCtx.ring_ctx`) with row-HNF submodules, `member`, `coordinates`, `sum`,
  `meet`, `quotient`, exact ascending invariant factors and elementary divisors
  via [`MatCtx.snfEuclidean`](sig/MAT_CTX.md#val-snfeuclidean), `torsionSubmodule`, `kernel`, `image`, `homSpace`,
  and `directSum` (Magma `H59`\-`H60`).
- [`ChainComplex`](str/ChainComplex.md) ([`CHAIN_COMPLEX`](sig/CHAIN_COMPLEX.md)): Bounded graded chain complexes over `Z`
  ([`IntMat`](str/IntMat.md) / `SparseExactCore`) and over arbitrary fields ([`MatCtx`](str/MatCtx.md)) under
  row-action convention (`d_{k+1} * d_k = 0`), providing `homologyZ`
  (`AbelianGroup.t`), `homologyField` ([`VecSpace.t`](sig/VEC_SPACE.md#type-t)), Betti numbers, Euler
  characteristic, exactness, chain maps with `inducedHomology`, `shift`,
  `directSum`, and `mappingCone` (Magma `H62`).
- [`Multilinear`](str/Multilinear.md) ([`MULTILINEAR`](sig/MULTILINEAR.md)): Brooksbank-Wilson multilinear maps and tensor
  spaces `V_1 x ... x V_v -> V_0` over arbitrary fields with structure-constant
  tensors, evaluation, `systemOfForms`, `slice`, `contraction`, per-slot
  `radical`, `isNondegenerate`, `isAlternating`, `isSymmetric`, linear-system
  `derivations`, `centroid`, `leftNucleus`, `midNucleus`, `rightNucleus`,
  `adjointAlgebra`, `homotopismCheck`, `isotopismCheck`, and
  `centralDecomposition` / `orthogonalDecomposition` via primitive orthogonal
  idempotents (Magma `H63`).
- [`LatticeExt`](str/LatticeExt.md) ([`LATTICE_EXT`](sig/LATTICE_EXT.md)): Magma `H31` lattice extensions in row-basis
  convention: standard and root lattices (`A_n`, `D_n`, `E_6`, `E_7`, `E_8`),
  Leech `Lambda_24`, Coxeter-Todd `K_12`, and Barnes-Wall `BW_16`; sublattices,
  `evenSublattice`, `dualLattice`, `overlayLattice`, `directSum`,
  `tensorProduct`, `index`, `discriminant`, `level`; exact `voronoiCell`
  (relevant vectors, exact double-description vertices, covering radius
  squared); Conway-Sloane `localJordan`, canonical `genusSymbol`, `isSameGenus`,
  exact Smith-Minkowski-Siegel `mass`; and Kneser `pNeighbours` and
  mass-certified `genusRepresentatives`.
- [`QuadFormExt`](str/QuadFormExt.md) ([`QUAD_FORM_EXT`](sig/QUAD_FORM_EXT.md)): Magma `H34` quadratic form extensions over
  finite fields `F_q` (`diagonalizeFinite`, `char2CanonicalFinite`,
  `arfInvariantFinite`, `wittIndexFinite`, `isotropicVectorFinite`,
  `isIsometricFinite`), local fields `Q_p` / `R`, and global `Q`
  (`diagonalizeRat`, `hasseWittInvariant`, `wittInvariant`, `ramifiedPrimes`,
  `isIsometricPadic`, `isIsometricRat`, `isIsotropicPadic`, `isIsotropicRat`,
  `wittIndexRat`, `isotropicSubspaceRat`, `wittDecompositionRat`).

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
| [`CHAIN_COMPLEX`](sig/CHAIN_COMPLEX.md) | Bounded graded chain complexes `... -> C_{k+1} --d_{k+1}--> C_k --d_k--> C_{k-1} -> ...` over `Z` ([`IntMat`](str/IntMat.md) / `SparseExactCore`) and over arbitrary exact fields `'a RingCtx.field_ctx` ([`MatCtx`](str/MatCtx.md)), following Magma V2.30 Chapter `H62`. |
| [`INT_MAT`](sig/INT_MAT.md) | Exact dense integer linear algebra over `Z` following Rune's global Magma/GAP row-vector convention: row Hermite Normal Form (`T * A = H`), ascending Smith Normal Form (`d_1 \| d_2 \| ... \| d_k`), left integer kernel (`{v in Z^m : v * A = 0}`), row space, Bareiss/modular determinant, permanent, characteristic/minimal polynomials, Kronecker/direct-sum/Pfaffian, and explicit column-oriented helpers for PARI compatibility. |
| [`LATTICE`](sig/LATTICE.md) | Exact and real lattice reduction, integer relation detection, short and closest vector enumeration, duals, theta series, successive minima, and lattice automorphism/isomorphism groups following Rune's global Magma/GAP row-basis convention (`G = B * B^T`, transformation `T * B`, Gram action `T * G * T^T`, row vectors `v * G * v^T`). |
| [`LATTICE_EXT`](sig/LATTICE_EXT.md) | Extended lattice constructions, sublattices, duals, overlays, Voronoi cells, Conway-Sloane local Jordan decompositions and genus symbols, exact Smith-Minkowski-Siegel mass formula, and Kneser `p`\-neighbor genus enumeration following Magma V2.30 Chapter `H31`. |
| [`MATH_LINALG_REPL`](sig/MATH_LINALG_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`IntMat.t`](sig/INT_MAT.md#type-t) and [`RatMat.t`](sig/RAT_MAT.md#type-t). |
| [`MATRIX`](sig/MATRIX.md) | Static functor signature for dense matrices over a compile-time `RING`. |
| [`MAT_CTX`](sig/MAT_CTX.md) | Runtime-context exact linear algebra over any `RingCtx` / `EuclideanCtx` / `FieldCtx` (row-vector convention) and modular linear algebra over `Z/dZ`. |
| [`MOD_RNG`](sig/MOD_RNG.md) | Free and finitely generated `R`\-modules over Euclidean domains `'a RingCtx.euclidean_ctx` (including `Z` via [`IntMat`](str/IntMat.md) and `K[x]`) and free modules over general rings `'a RingCtx.ring_ctx` (Magma V2.30 `H59`\-`H60`). |
| [`MULTILINEAR`](sig/MULTILINEAR.md) | Brooksbank-Wilson multilinear maps and tensor spaces `V_1 x ... x V_v -> V_0` over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H63`). |
| [`POLAR_SPACE`](sig/POLAR_SPACE.md) | Reflexive sesquilinear and quadratic forms (polar spaces) over arbitrary exact fields `'a RingCtx.field_ctx`, including full characteristic-2 support with quadratic forms `Q(u + v) = Q(u) + Q(v) + B(u, v)` and Arf invariants. |
| [`QUAD_FORM`](sig/QUAD_FORM.md) | General n-ary quadratic forms over exact integers and rationals. |
| [`QUAD_FORM_EXT`](sig/QUAD_FORM_EXT.md) | Quadratic forms over finite fields `F_q` (including characteristic 2 and Arf invariants), local fields `Q_p` and `R`, and the rational field `Q` following Magma V2.30 Chapter `H34`. |
| [`RAT_MAT`](sig/RAT_MAT.md) | Exact dense rational linear algebra over `Q` following Rune's global Magma/GAP row-vector convention: RREF with transform (`transform * A = echelon`), left kernel (`{v : v * A = 0}`), row space (`image`), left linear solves (`X * A = B`), Jordan/Frobenius/PrimaryRational/Hessenberg normal forms, Kronecker/direct-sum/Pfaffian, and explicit right-action helpers. |
| [`SPARSE_MAT_BRIDGE`](sig/SPARSE_MAT_BRIDGE.md) | Interoperability bridge between dense [`IntMat`](str/IntMat.md), [`RatMat`](str/RatMat.md), and [`MatCtx`](str/MatCtx.md) matrices and exact sparse `SparseExactCore.csr` matrices, plus Magma-style row-vector sparse matrix helpers. |
| [`VEC_SPACE`](sig/VEC_SPACE.md) | Embedded and abstract row-vector spaces over arbitrary exact fields `'a RingCtx.field_ctx` following Magma V2.30 Chapter `H29`. |

## Functors

| Functor |  |
| --- | --- |
| [`MatFn`](fun/MatFn.md) | MatFn: static functor building dense matrices over any compile-time `RING`. |

---

<sub>Generated by runedoc; do not edit.</sub>
