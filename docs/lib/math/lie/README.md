# Lie Theory and Reductive Groups

Pure Standard ML '97 Lie theory and reductive algebraic group library
(`lib/math/lie`) covering all 12 Lie and reductive-group chapters of Magma
V2.30 (`H76` and `H104`\-`H114`) over arbitrary runtime `RingCtx.field_ctx`,
cyclotomic fields, `AlgClosure`, and `Q(q)` with zero `lib/math/nf`, zero
`lib/io`, and zero `compat/*` dependencies.

\#\# Global Conventions

- \*\*1-based Coxeter generators, 0-based root indices:\*\* Coxeter words use
  1-based simple generator indices `1..rank` matching Magma's `[1, 2, 1]`
  convention; root tables index `0..rank-1` simple roots, `0..N-1` positive
  roots, and `N..2N-1` their negatives.
- \*\*Explicit budgets and pure state:\*\* Every root enumeration, Bruhat/KL
  recursion, PBW/Hall-Shirshov straightening, Freudenthal multiplicity,
  Peterson Kac-Moody recursion, and quantum canonical basis search enforces
  [`LIE_BUDGET.t`](sig/LIE_BUDGET.md#type-t) with zero hidden mutable caches.
- \*\*Zero `lib/math/nf` cycle:\*\* Non-crystallographic root systems (`H_3`,
  `H_4`, `I_2(m)`) and Shephard-Todd complex reflection groups (`G(m, p, n)`
  and `G_4..G_37`) use exact cyclotomic arithmetic ([`ROOT_SYS.cyc_val`](sig/ROOT_SYS.md#type-cyc_val),
  matching `CHAR_TABLE.cyc_val`) and `AlgClosure`.

\#\# Modules

- [`LIE_BUDGET`](sig/LIE_BUDGET.md): Resource ceilings (`maxLieDim`, `maxRoots`, `maxWeylOrder`,
  `maxPbwDegree`, `maxWeightDim`, `maxKlLength`, `maxKmHeight`) safe inside a
  16 MiB fixed-heap VM.
- [`CARTAN`](sig/CARTAN.md) (`H105`): Cartan names (`A_n..G_2`, `H_3`, `H_4`, `I_2(m)`, affine
  `A_n~..G_2~`, direct sums), Cartan and Coxeter matrices, graphs, Dynkin
  diagrams, exponents, Coxeter numbers, and highest roots.
- [`ROOT_SYS`](sig/ROOT_SYS.md) (`H106`): Exact root and coroot systems over `Q`, cyclotomic
  subfields, and `AlgClosure`, root heights, extraspecial signs, lattices,
  simple reflections, Weyl orbits, and dominance reduction.
- [`ROOT_DATUM`](sig/ROOT_DATUM.md) (`H107`): Split, twisted (`2A_n`, `2D_n`, `3D_4`, `2E_6`,
  `2B_2`, `2G_2`, `2F_4`), extended, and non-reduced `BC_n` root data,
  isogenies, duality, fundamental groups, and `MathMap` morphisms.
- [`COXETER_GROUP`](sig/COXETER_GROUP.md) (`H108`): Interoperable `FpCoxeter`, `PermCoxeter`, and
  `MatCoxeter` realizations, Tits reduced words, strong Bruhat order, parabolic
  cosets, Kazhdan-Lusztig `R`\- and `P`\-polynomials, Poincare polynomials, and
  `BRAID_GROUP` links.
- [`REFLECTION_GROUP`](sig/REFLECTION_GROUP.md) (`H109`): Real finite reflection groups and Shephard-Todd
  complex reflection groups `G(m, p, n)` and `G_4..G_37`, pseudo-reflections,
  basic degrees/codegrees, and Steinberg Poincare polynomials.
- [`LIE_ALG`](sig/LIE_ALG.md) (`H110`): Structure-constant, matrix, Chevalley, Cartan-type
  modular (`W`, `S`, `H`, `K`), and Hall/Shirshov degree-bounded FP Lie
  algebras, ideals, quotients, centralizers, normalizers, and derivations.
- [`LIE_STRUCT`](sig/LIE_STRUCT.md) (`H110`): de Graaf structure theory: Jacobi checks, series,
  radicals, Killing form, Cartan subalgebras, root spaces, Chevalley bases,
  Levi decompositions, type classification, and Bala-Carter nilpotent orbits.
- [`UEA`](sig/UEA.md) (`H110`): Universal enveloping algebras `U(g)` with exact PBW
  multiplication, filtration, antipode, Casimir/center, and Verma quotients.
- [`KAC_MOODY`](sig/KAC_MOODY.md) (`H111`): Generalized Cartan matrices (finite, affine,
  indefinite), real vs imaginary roots, Peterson / Berman-Moody multiplicities,
  affine loop algebras, and Weyl-Kac character truncation.
- [`QUANTUM_GRP`](sig/QUANTUM_GRP.md) (`H112`): Quantized universal enveloping algebras `U_q(g)` over
  `Q(q)`, Lusztig PBW and canonical bases, bar involution, braid automorphisms
  `T_i`, crystal bases, and quantum `R`\-matrices.
- [`GROUP_OF_LIE_TYPE`](sig/GROUP_OF_LIE_TYPE.md) (`H113`): Chevalley and twisted Steinberg/Suzuki/Ree
  groups `G(K)`, Steinberg generators, Chevalley commutator relations, Bruhat
  normal form, exact finite orders, representations, and Frobenius maps.
- [`REDUCTIVE_GROUP`](sig/REDUCTIVE_GROUP.md) (`H76`, V2.29): Linear algebraic reductive groups over
  fields, classical and inner/outer forms, connected components, root data,
  splitting fields, maximal tori, Tits indices, and quaternion invariants.
- [`LIE_REPS`](sig/LIE_REPS.md) (`H114`): Highest-weight modules `V(lambda)`, Weyl dimension,
  Freudenthal multiplicities, Klimyk tensor decompositions, symmetric/exterior
  powers, plethysm, branching rules, and Kashiwara / Littelmann crystal graphs.
- [`LIE`](sig/LIE.md) (`H104`): Unified Lie architecture bundles and cross-conversions across
  all eight Lie-theoretic structures.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`CARTAN`](sig/CARTAN.md) | Coxeter systems, Cartan matrices, Coxeter matrices, Coxeter graphs, and Dynkin diagrams (`H105`). |
| [`COXETER_GROUP`](sig/COXETER_GROUP.md) | Coxeter groups (`H108`) with interoperable finitely presented (`FpCoxeter`), root-permutation (`PermCoxeter`), and Tits matrix reflection (`MatCoxeter`) realizations. |
| [`GROUP_OF_LIE_TYPE`](sig/GROUP_OF_LIE_TYPE.md) | Chevalley and twisted Steinberg, Suzuki, and Ree groups of Lie type `G(K)` (`H113`) over arbitrary exact fields `'k RingCtx.field_ctx`. |
| [`KAC_MOODY`](sig/KAC_MOODY.md) | Kac-Moody Lie algebras (`H111`) over generalized Cartan matrices: finite, affine, and indefinite types, real vs imaginary roots, Peterson and Berman-Moody root multiplicities, affine loop-central-derivation algebras, and Weyl-Kac character truncation. |
| [`LIE`](sig/LIE.md) | Unified Lie theory architecture and cross-conversions (`H104`) linking [`CARTAN`](sig/CARTAN.md), [`ROOT_SYS`](sig/ROOT_SYS.md), [`ROOT_DATUM`](sig/ROOT_DATUM.md), [`COXETER_GROUP`](sig/COXETER_GROUP.md), [`REFLECTION_GROUP`](sig/REFLECTION_GROUP.md), [`LIE_ALG`](sig/LIE_ALG.md), [`GROUP_OF_LIE_TYPE`](sig/GROUP_OF_LIE_TYPE.md), and [`REDUCTIVE_GROUP`](sig/REDUCTIVE_GROUP.md). |
| [`LIE_ALG`](sig/LIE_ALG.md) | Lie algebras (`H110`) over arbitrary runtime fields `'k RingCtx.field_ctx`: structure-constant, matrix, Chevalley, Cartan-type modular, and degree-bounded finitely presented Lie algebras. |
| [`LIE_BUDGET`](sig/LIE_BUDGET.md) | Resource budgets for Lie theory, Coxeter systems, root data, quantum groups, Kac-Moody algebras, and representation algorithms paired with `MathBudget.t`. |
| [`LIE_REPS`](sig/LIE_REPS.md) | Representations of Lie groups and Lie algebras (`H114`): highest-weight modules `V(lambda)`, Weyl dimension formula, Freudenthal multiplicities, Klimyk tensor decompositions, symmetric/exterior powers, plethysm, branching rules, and Kashiwara / Littelmann crystal graphs. |
| [`LIE_STRUCT`](sig/LIE_STRUCT.md) | de Graaf structure theory of finite-dimensional Lie algebras (`H110`): series, radicals, Killing form, Cartan subalgebras, root spaces, Chevalley bases, Levi decomposition, classification, and nilpotent orbits. |
| [`QUANTUM_GRP`](sig/QUANTUM_GRP.md) | Quantized universal enveloping algebras `U_q(g)` (`H112`) over `Q(q)` using de Graaf's algorithms: Lusztig PBW bases, Lusztig canonical bases, bar involution, Lusztig braid automorphisms `T_i`, crystals, and `R`\-matrices. |
| [`REDUCTIVE_GROUP`](sig/REDUCTIVE_GROUP.md) | Linear algebraic reductive groups over arbitrary exact fields (`H76`, new in Magma V2.29). |
| [`REFLECTION_GROUP`](sig/REFLECTION_GROUP.md) | Real finite reflection groups and Shephard-Todd complex reflection groups (`H109`) over exact cyclotomic fields and `AlgClosure`. |
| [`ROOT_DATUM`](sig/ROOT_DATUM.md) | Split, twisted, extended, and non-reduced crystallographic root data (`H107`) with explicit isogeny lattices, fundamental groups, duality, and `MathMap` morphisms. |
| [`ROOT_SYS`](sig/ROOT_SYS.md) | Finite crystallographic and non-crystallographic root systems (`H106`) over `Q`, real cyclotomic subfields, and `AlgClosure`. |
| [`UEA`](sig/UEA.md) | Universal enveloping algebras `U(g)` (`H110`) with exact Poincare-Birkhoff-Witt (PBW) basis multiplication via Chevalley commutation, filtration, Casimir and central elements, and finite-dimensional Verma quotients. |

---

<sub>Generated by runedoc; do not edit.</sub>
