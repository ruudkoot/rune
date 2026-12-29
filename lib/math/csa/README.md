# Central Simple Algebras

<!-- Area: Mathematics -->

Central simple, cyclic, and quaternion algebras over number fields in pure
Standard ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`, `lib/random`,
`lib/math/algebra`, `lib/math/nt`, `lib/math/poly`, `lib/math/linalg`,
`lib/math/ncalg`, and `lib/math/nf`.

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

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/ncalg --library math/nf --library math/csa` *)
    val qField = Nf.init {poly = IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt 0, IntInf.fromInt 1]),
                          prec = 64, partialMaxOrder = false}
    val m1 = Nf.eltSub (qField, Nf.zero qField, Nf.one qField)
    val quat = CsAlg.initQuaternion {center = qField, a = m1, b = m1, maxOrder = true}
    val d = CsAlg.disc quat        (* ~64 *)
    val idx = CsAlg.index (quat, NONE)  (* 2 *)
