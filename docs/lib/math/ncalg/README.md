# Non-Commutative &amp; Finite-Dimensional Algebras

Pure Standard ML '97 finite-dimensional and non-commutative algebra library
(`lib/math/ncalg`) covering Magma V2.30 Chapters `H88`\-`H94` and `H96`\-`H98`
over arbitrary runtime `RingCtx.field_ctx` with zero `lib/math/nf` dependency.

\#\# Modules

- [`AssocAlg`](str/AssocAlg.md) ([`ASSOC_ALG`](sig/ASSOC_ALG.md)): Pillar 0 finite-dimensional associative algebras
  over `Q`, `F_p`, and runtime `RingCtx.field_ctx`, with multiplication tables,
  regular matrix representations, Dickson/Ronyai Jacobson radical, center,
  Wedderburn-Malcev decomposition, subalgebras, quotients, tensor products,
  isomorphism testing, and [`AssocAlg.rel_quat_hook`](sig/ASSOC_ALG.md#type-rel_quat_hook) integration.
- [`NCALG_BUDGET`](sig/NCALG_BUDGET.md): Explicit resource ceilings paired with `MathBudget.t` for
  algebra dimensions, Bergman non-commutative Groebner bases, projective
  resolutions, Clifford dimensions, and group orders inside a 16 MiB VM heap.
- [`GEN_ALG`](sig/GEN_ALG.md) (`H88`): General (possibly non-associative/non-unital) algebras,
  left/right/two-sided ideals, subalgebras, quotients, annihilators, center,
  nuclei, centroid, derivations, direct sums, tensor products, and opposites.
- [`STRUCT_CONST_ALG`](sig/STRUCT_CONST_ALG.md) (`H89`): Dense and sparse structure-constant algebras,
  associative/commutative/Lie/Jordan/alternative checks, basis change, Peirce
  decompositions, and algebra homomorphisms.
- [`ASSOC_ALG_EXT`](sig/ASSOC_ALG_EXT.md) (`H90`): Arbitrary-field Jacobson radical (char `0` trace
  radical and char `p` Frobenius powers), central primitive idempotents,
  Wedderburn-Malcev splitting, and Ivanyos-Ronyai / Round-2 maximal `Z`\-orders.
- [`FP_ALG`](sig/FP_ALG.md) (`H91`): Free associative algebras, degree-bounded Bergman
  non-commutative Groebner bases (`MathError.decision`), graded Hilbert series,
  PBW / G-algebras, exterior algebras, and finite-dimensional quotient tables.
- [`MAT_ALG`](sig/MAT_ALG.md) (`H92`): Enveloping matrix subalgebras of `M_n(K)`, basis spinning,
  centralizers, centers, minimal/characteristic polynomials, Jacobson radical,
  primitive idempotents, and finite-field Wedderburn matrix decomposition.
- [`GROUP_ALG`](sig/GROUP_ALG.md) (`H93`): Group algebras `R[G]` over any `RingCtx.group_ctx` in
  dense vector or sparse term form, augmentation ideals, conjugacy class sums,
  class multiplication matrices, and central primitive character idempotents.
- [`BASIC_ALG`](sig/BASIC_ALG.md) (`H94`): Carlson path-tree basic algebras and quivers with
  admissible relations, simple/projective/injective modules, compact minimal
  projective resolutions, `Ext`, `Tor`, graded cohomology rings, and
  `A_infinity`\-multiplication maps.
- [`INV_ALG`](sig/INV_ALG.md) (`H96`): Brooksbank-Wilson `*`\-algebras with involution, adjoint
  algebras of reflexive forms, Taft `*`\-invariant Wedderburn decomposition,
  simple `*`\-algebra classification, and isometry / pseudo-isometry groups.
- [`CLIFFORD_ALG`](sig/CLIFFORD_ALG.md) (`H97`): Clifford algebras `Cl(V, Q)` over arbitrary fields
  including characteristic `2`, Z/2-grading, even subalgebra, main/reversion/
  Clifford conjugations, center, spinor norm, and faithful spinor matrix reps.
- [`NON_ASSOC_ALG`](sig/NON_ASSOC_ALG.md) (`H98`): Cayley-Dickson composition and split/non-split
  octonion algebras, triality triples, special and spin-factor Jordan algebras,
  and 27-dimensional exceptional Albert algebras `H_3(O)`.

\#\# Quick start

```sml
(* Load via `rune --library collections --library random --library rational --library math/algebra --library math/nt --library math/poly --library math/linalg --library sparse/exact --library math/ncalg` *)
val s3 = List.map (fn xs => Perm.fromImages (Vector.fromList xs))
           [[1,2,3], [2,1,3], [2,3,1], [3,1,2], [1,3,2], [3,2,1]]
val alg = AssocAlg.groupAlg (s3, NONE)
val (rad, factors) = AssocAlg.simpleDec alg
val dims = List.map (fn (f, _) => AssocAlg.dim f) factors  (* [1, 1, 4] *)
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ASSOC_ALG`](sig/ASSOC_ALG.md) | Finite-dimensional associative algebras over `Q`, `F_p`, or arbitrary runtime `RingCtx.field_ctx` given by multiplication tables: Wedderburn-Malcev radical and simple decomposition, center, subalgebras, quotients, tensor products, group algebras, and isomorphism testing. |
| [`ASSOC_ALG_EXT`](sig/ASSOC_ALG_EXT.md) | Associative algebra extensions (`H90`) over arbitrary runtime fields `'k RingCtx.field_ctx` and maximal orders over `Z`. |
| [`BASIC_ALG`](sig/BASIC_ALG.md) | Basic algebras (`H94`): Carlson path-tree basic algebras and quivers with admissible relations, projective resolutions, `Ext`, `Tor`, graded cohomology rings `Ext^*_A(S, S)`, and `A_infinity`\-multiplication maps `m_k`. |
| [`CLIFFORD_ALG`](sig/CLIFFORD_ALG.md) | Clifford algebras `Cl(V, Q)` (`H97`) over arbitrary runtime fields `'k RingCtx.field_ctx` including full characteristic-2 support. |
| [`FP_ALG`](sig/FP_ALG.md) | Finitely presented associative algebras (`H91`): free associative algebras `K<x_1, ..., x_n>`, Bergman non-commutative Groebner bases, PBW/G-algebras, and exterior algebras `Lambda(V)`. |
| [`GEN_ALG`](sig/GEN_ALG.md) | General finite-dimensional algebras (`H88`) over arbitrary runtime fields `'k RingCtx.field_ctx`, not required to be associative, commutative, or unital. |
| [`GROUP_ALG`](sig/GROUP_ALG.md) | Group algebras `R[G]` (`H93`) over arbitrary rings `'r RingCtx.ring_ctx` and generic groups `'g RingCtx.group_ctx` in dense vector or sparse term form. |
| [`INV_ALG`](sig/INV_ALG.md) | Brooksbank-Wilson algebras with involution (`H96`): `*`\-algebras, adjoint algebras of bilinear/quadratic forms, Taft `*`\-invariant Wedderburn decompositions, simple `*`\-algebra classification, and isometry groups. |
| [`MAT_ALG`](sig/MAT_ALG.md) | Matrix algebras (`H92`): full matrix algebras `M_n(K)` and enveloping subalgebras generated by matrices over arbitrary `'k RingCtx.field_ctx`. |
| [`NCALG_BUDGET`](sig/NCALG_BUDGET.md) | Resource budgets for non-commutative algebra and representation algorithms paired with `MathBudget.t`. |
| [`NON_ASSOC_ALG`](sig/NON_ASSOC_ALG.md) | Non-associative algebras (`H98`): Cayley-Dickson composition and octonion algebras, triality triples, special and spin-factor Jordan algebras, and 27-dimensional exceptional Albert algebras `H_3(O)`. |
| [`STRUCT_CONST_ALG`](sig/STRUCT_CONST_ALG.md) | Structure-constant algebras (`H89`) over arbitrary runtime fields `'k RingCtx.field_ctx` with dense or sparse multiplication tables. |

---

<sub>Generated by runedoc; do not edit.</sub>
