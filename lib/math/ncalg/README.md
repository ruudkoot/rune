# Non-Commutative & Finite-Dimensional Algebras

<!-- Area: Mathematics -->

Finite-dimensional associative algebras over `Q`, `F_p`, and arbitrary runtime
`RingCtx.field_ctx` in pure Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/random`, `lib/math/algebra`, `lib/math/nt`, `lib/math/poly`,
and `lib/math/linalg`, with zero `lib/math/nf` dependency.

## Modules

- `AssocAlg` (`ASSOC_ALG`): Finite-dimensional associative algebras over `Q`,
  `F_p`, or arbitrary runtime `RingCtx.field_ctx` defined by multiplication
  tables (`tableInit`, `genInit`, `genMul`, `genAlgebraCtx`, `groupAlg`,
  `groupCenter`), exact element arithmetic and regular matrix representations
  (`add`, `sub`, `neg`, `mul`, `sqr`, `pow`, `isInv`, `isDivL`, `divR`,
  `polEval`, `toMatrix`, `charPoly`, `norm`, `trace`, `invol`, `random`),
  structural predicates (`isAssociative`, `isCommutative`, `isSimple`,
  `isSemisimple`, `isDivision`, `isDivisionWithHook`), Dickson/Ronyai Jacobson
  radical (`radical`), center (`center`), Wedderburn-Malcev simple decomposition
  (`simpleDec`), central idempotent projections (`centralProj`), subalgebras and
  quotients (`subAlg`, `quotient`), tensor products (`tensor`), prime
  subalgebras (`primeSubAlg`), algebra isomorphism testing (`isIsom`,
  `isIsomWithHook`), and first-class `RingCtx.ring_ctx` adapters (`ringCtx`).
  Relative quaternion algebras over number-field centers (`dim Z > 1`,
  `d = 4 * dim Z`) plug in cleanly via `AssocAlg.rel_quat_hook` supplied by
  `CsAlg.relQuatHook` in `lib/math/csa`.

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/ncalg` *)
    val s3 = List.map (fn xs => Perm.fromImages (Vector.fromList xs))
               [[1,2,3], [2,1,3], [2,3,1], [3,1,2], [1,3,2], [3,2,1]]
    val alg = AssocAlg.groupAlg (s3, NONE)
    val (rad, factors) = AssocAlg.simpleDec alg
    val dims = List.map (fn (f, _) => AssocAlg.dim f) factors  (* [1, 1, 4] *)
