# Associative & Central Simple Algebras

<!-- Area: Mathematics, time, and finance -->

Finite-dimensional associative algebras over `Q` and `F_p` and central simple
and quaternion algebras over number fields in pure Standard ML '97 over
Rune's GMP-backed `IntInf`, `lib/rational`, `lib/random`, `lib/math/algebra`,
`lib/math/nt`, `lib/math/poly`, `lib/math/linalg`, and `lib/math/nf`.

## Modules

- `AssocAlg` (`ASSOC_ALG`): Finite-dimensional associative algebras over `Q` or
  `F_p` defined by multiplication tables (`tableInit`, `groupAlg`,
  `groupCenter`), exact element arithmetic and regular matrix representations
  (`add`, `sub`, `neg`, `mul`, `sqr`, `pow`, `isInv`, `isDivL`, `divR`,
  `polEval`, `toMatrix`, `charPoly`, `norm`, `trace`, `invol`, `random`),
  structural predicates (`isAssociative`, `isCommutative`, `isSimple`,
  `isSemisimple`, `isDivision`), Dickson/Ronyai Jacobson radical (`radical`),
  center (`center`), Wedderburn-Malcev simple decomposition (`simpleDec`),
  central idempotent projections (`centralProj`), subalgebras and quotients
  (`subAlg`, `quotient`), tensor products (`tensor`), prime subalgebras
  (`primeSubAlg`), algebra isomorphism testing (`isIsom`), and first-class
  `RingCtx.ring_ctx` adapters (`ringCtx`).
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
  (`modPrInit`, `modPr`, `modPrLift`), and canonical HNF lattice/order arithmetic
  (`latHnf`, `latAdd`, `latInter`, `latMul`, `latContains`, `latElement`,
  `latIndex`, `latSubset`, `latLeftTransporter`, `latRightTransporter`).

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/nf --library math/csa` *)
    val s3 = List.map (fn xs => Perm.fromImages (Vector.fromList xs))
               [[1,2,3], [2,1,3], [2,3,1], [3,1,2], [1,3,2], [3,2,1]]
    val alg = AssocAlg.groupAlg (s3, NONE)
    val (rad, factors) = AssocAlg.simpleDec alg
    val dims = List.map (fn (f, _) => AssocAlg.dim f) factors  (* [1, 1, 4] *)

    (* Quaternion algebra (-1, -1)_Q (Hurwitz quaternions) *)
    val qField = Nf.init {poly = IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt 0, IntInf.fromInt 1]),
                          prec = 64, partialMaxOrder = false}
    val m1 = Nf.eltSub (qField, Nf.zero qField, Nf.one qField)
    val quat = CsAlg.initQuaternion {center = qField, a = m1, b = m1, maxOrder = true}
    val d = CsAlg.disc quat        (* ~64 *)
    val idx = CsAlg.index (quat, NONE)  (* 2 *)
