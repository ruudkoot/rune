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
- `CsAlg` (upcoming in M22): Cyclic algebras, quaternion algebras, and central
  simple algebras over number fields, local Hasse invariants, Albert-Brauer-Hasse-Noether
  splitting, Skolem-Noether conjugation, Eichler orders, and maximal orders /
  lattice transporters.

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt --library math/poly --library math/linalg --library math/nf --library math/csa` *)
    val s3 = List.map (fn xs => Perm.fromImages (Vector.fromList xs))
               [[1,2,3], [2,1,3], [2,3,1], [3,1,2], [1,3,2], [3,2,1]]
    val alg = AssocAlg.groupAlg (s3, NONE)
    val (rad, factors) = AssocAlg.simpleDec alg
    val dims = List.map (fn (f, _) => AssocAlg.dim f) factors  (* [1, 1, 4] *)
