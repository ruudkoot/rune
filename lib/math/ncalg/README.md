# Non-Commutative & Finite-Dimensional Algebras

<!-- Area: Mathematics -->

Pure Standard ML '97 finite-dimensional and non-commutative algebra library
(`lib/math/ncalg`) covering Magma V2.30 Chapters `H88`-`H94` and `H96`-`H98`
over arbitrary runtime `RingCtx.field_ctx` with zero `lib/math/nf` dependency.

## Modules

- `AssocAlg` (`ASSOC_ALG`): Pillar 0 finite-dimensional associative algebras
  over `Q`, `F_p`, and runtime `RingCtx.field_ctx`, with multiplication tables,
  regular matrix representations, Dickson/Ronyai Jacobson radical, center,
  Wedderburn-Malcev decomposition, subalgebras, quotients, tensor products,
  isomorphism testing, and `AssocAlg.rel_quat_hook` integration.
- `NCALG_BUDGET`: Explicit resource ceilings paired with `MathBudget.t` for
  algebra dimensions, Bergman non-commutative Groebner bases, projective
  resolutions, Clifford dimensions, and group orders inside a 16 MiB VM heap.
- `GEN_ALG` (`H88`): General (possibly non-associative/non-unital) algebras,
  left/right/two-sided ideals, subalgebras, quotients, annihilators, center,
  nuclei, centroid, derivations, direct sums, tensor products, and opposites.
- `STRUCT_CONST_ALG` (`H89`): Dense and sparse structure-constant algebras,
  associative/commutative/Lie/Jordan/alternative checks, basis change, Peirce
  decompositions, and algebra homomorphisms.
- `ASSOC_ALG_EXT` (`H90`): Arbitrary-field Jacobson radical (char `0` trace
  radical and char `p` Frobenius powers), central primitive idempotents,
  Wedderburn-Malcev splitting, and Ivanyos-Ronyai / Round-2 maximal `Z`-orders.
- `FP_ALG` (`H91`): Free associative algebras, degree-bounded Bergman
  non-commutative Groebner bases (`MathError.decision`), graded Hilbert series,
  PBW / G-algebras, exterior algebras, and finite-dimensional quotient tables.
- `MAT_ALG` (`H92`): Enveloping matrix subalgebras of `M_n(K)`, basis spinning,
  centralizers, centers, minimal/characteristic polynomials, Jacobson radical,
  primitive idempotents, and finite-field Wedderburn matrix decomposition.
- `GROUP_ALG` (`H93`): Group algebras `R[G]` over any `RingCtx.group_ctx` in
  dense vector or sparse term form, augmentation ideals, conjugacy class sums,
  class multiplication matrices, and central primitive character idempotents.
- `BASIC_ALG` (`H94`): Carlson path-tree basic algebras and quivers with
  admissible relations, simple/projective/injective modules, compact minimal
  projective resolutions, `Ext`, `Tor`, graded cohomology rings, and
  `A_infinity`-multiplication maps.
- `INV_ALG` (`H96`): Brooksbank-Wilson `*`-algebras with involution, adjoint
  algebras of reflexive forms, Taft `*`-invariant Wedderburn decomposition,
  simple `*`-algebra classification, and isometry / pseudo-isometry groups.
- `CLIFFORD_ALG` (`H97`): Clifford algebras `Cl(V, Q)` over arbitrary fields
  including characteristic `2`, Z/2-grading, even subalgebra, main/reversion/
  Clifford conjugations, center, spinor norm, and faithful spinor matrix reps.
- `NON_ASSOC_ALG` (`H98`): Cayley-Dickson composition and split/non-split
  octonion algebras, triality triples, special and spin-factor Jordan algebras,
  and 27-dimensional exceptional Albert algebras `H_3(O)`.

## Quick start

    (* Load via `rune --library collections --library random --library rational --library math/algebra --library math/nt --library math/poly --library math/linalg --library sparse/exact --library math/ncalg` *)
    val s3 = List.map (fn xs => Perm.fromImages (Vector.fromList xs))
               [[1,2,3], [2,1,3], [2,3,1], [3,1,2], [1,3,2], [3,2,1]]
    val alg = AssocAlg.groupAlg (s3, NONE)
    val (rad, factors) = AssocAlg.simpleDec alg
    val dims = List.map (fn (f, _) => AssocAlg.dim f) factors  (* [1, 1, 4] *)
