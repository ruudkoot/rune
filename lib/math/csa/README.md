# Central Simple Algebras

<!-- Area: Mathematics -->

Central simple, cyclic, and quaternion algebras over `Q`, number fields, and
rational function fields in pure Standard ML '97 over Rune's GMP-backed
`IntInf`, `lib/rational`, `lib/random`, `lib/math/algebra`, `lib/math/nt`,
`lib/math/poly`, `lib/math/linalg`, `lib/math/ncalg`, `lib/math/nf`, and
`lib/math/funfield`.

Finite-dimensional associative algebras over `Q`, `F_p`, and arbitrary runtime
`RingCtx.field_ctx` (`AssocAlg`) live in `lib/math/ncalg` with zero `lib/math/nf`
dependency; `CsAlg.relQuatHook` plugs number-field relative quaternion
division and isomorphism testing into `AssocAlg.isDivisionWithHook` and
`AssocAlg.isIsomWithHook`.

## Modules

- `CsAlg` (`CS_ALG`): Cyclic algebras `(L/K, sigma, b)`, quaternion algebras
  `(a, b)_K`, and Hasse-invariant-specified central simple algebras over arbitrary
  number fields (`initCyclic`, `initQuaternion`, `initFromHasse`, `newPrec`),
  Round-2/Friedrichs maximal orders `O_A` (`basis`, `invBasis`, `disc`,
  `makeIntegral`), element arithmetic and reduced invariants (`add`, `sub`,
  `neg`, `mul`, `sqr`, `pow`, `invOpt`, `norm`, `trace`, `charPoly`,
  `algToBasis`, `basisToAlg`, `eltFromNf`, `isQuatAlg`, `quatToBasis`,
  `basisToQuat`, `relMulTable`), exact local Hasse invariants at finite and real
  places (`hasse`, `hasseFinite`, `hasseInf`, `index`, `isRamified`,
  `ramifiedPlaces`), Albert-Brauer-Hasse-Noether global splitting and explicit
  matrix isomorphisms `A -> M_d(K)` (`isSplit`, `split`, `splittingData`,
  `splittingField`), Skolem-Noether conjugation (`skolemNoether`), Eichler
  orders (`eichlerBasis`), residue matrix reductions `O_A / pr * O_A ~= M_d(F_q)`
  (`modPrInit`, `modPr`, `modPrLift`), canonical HNF lattice/order arithmetic
  (`latHnf`, `latAdd`, `latInter`, `latMul`, `latContains`, `latElement`,
  `latIndex`, `latSubset`, `latLeftTransporter`, `latRightTransporter`), and
  the pure relative-quaternion hook `relQuatHook` for `AssocAlg`.
- `QuatAlg` (`QUAT_ALG`): Dedicated Magma V2.30 H95 quaternion algebras over
  `Q` (`quat_q`), number fields `K` (`quat_nf`), and rational function fields
  `K(t)` / `F_q(t)` (`quat_fun`, supporting both standard Hilbert symbols
  `(a, b)_K` in char <> 2 and Artin-Schreier `[a, b)_K` in char = 2): local
  Hilbert and Schmid-Witt symbols, exact `ramifiedPlaces*`, reduced
  discriminants, explicit `isMatrixRing*` splitting isomorphisms, `normSpace*`
  and `normConic*`, maximal and Eichler orders (`maximalOrder*`, `eichlerOrder*`,
  `pMaximalOrder*`, `isMaximalOrder*`, `isEichlerOrder*`, `orderIntersection*`)
  backed by row-HNF over `Z` and `K[t]` and `ModDed` pseudomatrices over `O_K`,
  full fractional ideal arithmetic (`leftOrder*`, `rightOrder*`, `idealNorm*`,
  `conjugateIdeal*`, `idealMul*`, `idealColonLeft*`, `idealColonRight*`,
  `connectingIdeal*`), and definite Kirschmer-Voight `p`-neighbor ideal class
  enumeration certified against the exact Eichler mass formula (`eichlerMass*`,
  `unitGroupQ`, `unitGroupNormOneNf`, `unitIndexNf`, `pNeighbors*`,
  `leftIdealClasses*`, `classNumber*`, `isIsomorphicIdeal*`, `gramMatrixQ`,
  `representationNumbersQ`, `thetaSeriesQ`).

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/ncalg --library math/nf --library math/funfield --library math/csa` *)
    val b2 = QuatAlg.fromDiscQ ([IntInf.fromInt 2], true)
    val oMax = QuatAlg.maximalOrderQ b2
    val h = QuatAlg.classNumberQ oMax       (* 1 *)
    val u = QuatAlg.unitGroupOrderQ oMax    (* 24 *)
    val m = QuatAlg.eichlerMassQ oMax       (* 1/12 *)
