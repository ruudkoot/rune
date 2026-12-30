# Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade

Typed Magma V2.30 compatibility facade (`lib/compat/magma/lie`) layered over
`lib/math/lie`, exposing exact Magma V2.30 intrinsic names and tuple returns
across all 12 Lie theory and reductive algebraic group chapters (`H76` and
`H104`\-`H114`).

\#\# Isolation Boundary

`lib/compat/magma/lie` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries may
depend on `lib/compat/magma/*`. All core Lie-theoretic and reductive-group
algorithms live in `lib/math/lie`.

\#\# Signatures

- [`MAGMA_LIE`](sig/MAGMA_LIE.md) (`H104`): Unified Lie bundles and cross-conversions across Cartan
  systems, root systems, root data, Coxeter/reflection groups, Lie algebras,
  groups of Lie type, and reductive groups.
- [`MAGMA_CARTAN`](sig/MAGMA_CARTAN.md) (`H105`): Cartan names, Cartan and Coxeter matrices, graphs,
  Dynkin diagrams, Coxeter numbers, exponents, and highest roots.
- [`MAGMA_ROOT_SYS`](sig/MAGMA_ROOT_SYS.md) (`H106`): Root and coroot systems over `Q` and exact
  cyclotomic fields, root heights, extraspecial signs, reflections, and orbits.
- [`MAGMA_ROOT_DTM`](sig/MAGMA_ROOT_DTM.md) (`H107`): Split, twisted, extended, and non-reduced `BC_n`
  root data, isogenies, duality, fundamental groups, and morphisms.
- [`MAGMA_GRP_COX`](sig/MAGMA_GRP_COX.md) (`H108`): Interoperable `FpCoxeter`, `PermCoxeter`, and
  `MatCoxeter` realizations, Bruhat order, Kazhdan-Lusztig polynomials, and
  braid groups.
- [`MAGMA_GRP_RFL`](sig/MAGMA_GRP_RFL.md) (`H109`): Real finite reflection groups and Shephard-Todd
  complex reflection groups `G(m, p, n)` and `G_4..G_37`.
- [`MAGMA_ALG_LIE`](sig/MAGMA_ALG_LIE.md) (`H110`): Structure-constant, matrix, Chevalley, Cartan-type
  modular, and FP Lie algebras, de Graaf structure theory, nilpotent orbits,
  and PBW universal enveloping algebras.
- [`MAGMA_ALG_LIE_KM`](sig/MAGMA_ALG_LIE_KM.md) (`H111`): Kac-Moody and affine Lie algebras, Peterson /
  Berman-Moody root multiplicities, and Weyl-Kac character truncation.
- [`MAGMA_ALG_QEA`](sig/MAGMA_ALG_QEA.md) (`H112`): Quantized universal enveloping algebras `U_q(g)`
  over `Q(q)`, Lusztig canonical bases, bar map, braid actions, and `R`\-matrices.
- [`MAGMA_GRP_LIE`](sig/MAGMA_GRP_LIE.md) (`H113`): Chevalley and twisted Steinberg/Suzuki/Ree groups,
  Bruhat normal forms, finite orders, representations, and Frobenius maps.
- [`MAGMA_GRP_RED`](sig/MAGMA_GRP_RED.md) (`H76`, V2.29): Linear algebraic reductive groups, classical
  and inner/outer forms, connected components, splitting fields, maximal tori,
  and quaternion-algebra invariants.
- [`MAGMA_LIE_REPS`](sig/MAGMA_LIE_REPS.md) (`H114`): Highest-weight modules, Weyl dimension,
  Freudenthal multiplicities, Klimyk tensor decompositions, plethysm, branching
  rules, and Kashiwara / Littelmann crystal graphs.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`MAGMA_ALG_LIE`](sig/MAGMA_ALG_LIE.md) | Typed Magma V2.30 Lie algebra and universal enveloping algebra facade (`H110`: [`MagmaAlgLie`](str/MagmaAlgLie.md)), wrapping `LIE_ALG`, `LIE_STRUCT`, and `UEA`. |
| [`MAGMA_ALG_LIE_KM`](sig/MAGMA_ALG_LIE_KM.md) | Typed Magma V2.30 Kac-Moody Lie algebra compatibility facade (`H111`: [`MagmaAlgLieKM`](str/MagmaAlgLieKM.md)), wrapping `KAC_MOODY` for generalized Cartan matrices, Peterson/Berman-Moody root multiplicities, affine algebras, and Weyl-Kac characters. |
| [`MAGMA_ALG_QEA`](sig/MAGMA_ALG_QEA.md) | Typed Magma V2.30 quantum group compatibility facade (`H112`: [`MagmaAlgQEA`](str/MagmaAlgQEA.md)), wrapping `QUANTUM_GRP` for `U_q(g)` over `Q(q)`, Lusztig PBW and canonical bases, bar involution, braid actions `T_i`, crystals, and `R`\-matrices. |
| [`MAGMA_CARTAN`](sig/MAGMA_CARTAN.md) | Typed Magma V2.30 Coxeter system compatibility facade (`H105`: [`MagmaCartan`](str/MagmaCartan.md)), wrapping `CARTAN` for Cartan names, matrices, Coxeter graphs, Dynkin diagrams, exponents, Coxeter numbers, and highest roots. |
| [`MAGMA_GRP_COX`](sig/MAGMA_GRP_COX.md) | Typed Magma V2.30 Coxeter group compatibility facade (`H108`: [`MagmaGrpCox`](str/MagmaGrpCox.md)), wrapping `COXETER_GROUP` across `FpCoxeter`, `PermCoxeter`, and `MatCoxeter` realizations, Bruhat order, Kazhdan-Lusztig polynomials, and braids. |
| [`MAGMA_GRP_LIE`](sig/MAGMA_GRP_LIE.md) | Typed Magma V2.30 group of Lie type compatibility facade (`H113`: [`MagmaGrpLie`](str/MagmaGrpLie.md)), wrapping `GROUP_OF_LIE_TYPE` for Chevalley and twisted Steinberg/Suzuki/Ree groups, Bruhat normal forms, orders, and representations. |
| [`MAGMA_GRP_RED`](sig/MAGMA_GRP_RED.md) | Typed Magma V2.30 reductive algebraic group compatibility facade (`H76`: [`MagmaGrpRed`](str/MagmaGrpRed.md), new in V2.29), wrapping `REDUCTIVE_GROUP`. |
| [`MAGMA_GRP_RFL`](sig/MAGMA_GRP_RFL.md) | Typed Magma V2.30 reflection group compatibility facade (`H109`: [`MagmaGrpRfl`](str/MagmaGrpRfl.md)), wrapping `REFLECTION_GROUP` for real finite reflection groups and Shephard-Todd complex reflection groups `G(m, p, n)` and `G_4..G_37`. |
| [`MAGMA_LIE`](sig/MAGMA_LIE.md) | Typed Magma V2.30 unified Lie-theory facade (`H104`: [`MagmaLie`](str/MagmaLie.md)), wrapping `LIE` for cross-conversions across Cartan systems, root systems, root data, Coxeter/reflection groups, Lie algebras, groups of Lie type, and reductive groups. |
| [`MAGMA_LIE_REPS`](sig/MAGMA_LIE_REPS.md) | Typed Magma V2.30 Lie representation compatibility facade (`H114`: [`MagmaLieReps`](str/MagmaLieReps.md)), wrapping `LIE_REPS` for highest-weight modules, Weyl dimension, Freudenthal multiplicities, tensor/plethysm/branching rules, and crystals. |
| [`MAGMA_ROOT_DTM`](sig/MAGMA_ROOT_DTM.md) | Typed Magma V2.30 root datum compatibility facade (`H107`: [`MagmaRootDtm`](str/MagmaRootDtm.md)), wrapping `ROOT_DATUM` for split, twisted, extended, and non-reduced root data, isogenies, duality, fundamental groups, and morphisms. |
| [`MAGMA_ROOT_SYS`](sig/MAGMA_ROOT_SYS.md) | Typed Magma V2.30 root system compatibility facade (`H106`: [`MagmaRootSys`](str/MagmaRootSys.md)), wrapping `ROOT_SYS` over `Q`, real cyclotomic subfields, and `AlgClosure`. |

---

<sub>Generated by runedoc; do not edit.</sub>
