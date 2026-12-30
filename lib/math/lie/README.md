# Lie Theory and Reductive Groups

<!-- Area: Mathematics -->

Pure Standard ML '97 Lie theory and reductive algebraic group library
(`lib/math/lie`) covering all 12 Lie and reductive-group chapters of Magma
V2.30 (`H76` and `H104`-`H114`) over arbitrary runtime `RingCtx.field_ctx`,
cyclotomic fields, `AlgClosure`, and `Q(q)` with zero `lib/math/nf`, zero
`lib/io`, and zero `compat/*` dependencies.

## Global Conventions

- **1-based Coxeter generators, 0-based root indices:** Coxeter words use
  1-based simple generator indices `1..rank` matching Magma's `[1, 2, 1]`
  convention; root tables index `0..rank-1` simple roots, `0..N-1` positive
  roots, and `N..2N-1` their negatives.
- **Explicit budgets and pure state:** Every root enumeration, Bruhat/KL
  recursion, PBW/Hall-Shirshov straightening, Freudenthal multiplicity,
  Peterson Kac-Moody recursion, and quantum canonical basis search enforces
  `LIE_BUDGET.t` with zero hidden mutable caches.
- **Zero `lib/math/nf` cycle:** Non-crystallographic root systems (`H_3`,
  `H_4`, `I_2(m)`) and Shephard-Todd complex reflection groups (`G(m, p, n)`
  and `G_4..G_37`) use exact cyclotomic arithmetic (`ROOT_SYS.cyc_val`,
  matching `CHAR_TABLE.cyc_val`) and `AlgClosure`.

## Modules

- `LIE_BUDGET`: Resource ceilings (`maxLieDim`, `maxRoots`, `maxWeylOrder`,
  `maxPbwDegree`, `maxWeightDim`, `maxKlLength`, `maxKmHeight`) safe inside a
  16 MiB fixed-heap VM.
- `CARTAN` (`H105`): Cartan names (`A_n..G_2`, `H_3`, `H_4`, `I_2(m)`, affine
  `A_n~..G_2~`, direct sums), Cartan and Coxeter matrices, graphs, Dynkin
  diagrams, exponents, Coxeter numbers, and highest roots.
- `ROOT_SYS` (`H106`): Exact root and coroot systems over `Q`, cyclotomic
  subfields, and `AlgClosure`, root heights, extraspecial signs, lattices,
  simple reflections, Weyl orbits, and dominance reduction.
- `ROOT_DATUM` (`H107`): Split, twisted (`2A_n`, `2D_n`, `3D_4`, `2E_6`,
  `2B_2`, `2G_2`, `2F_4`), extended, and non-reduced `BC_n` root data,
  isogenies, duality, fundamental groups, and `MathMap` morphisms.
- `COXETER_GROUP` (`H108`): Interoperable `FpCoxeter`, `PermCoxeter`, and
  `MatCoxeter` realizations, Tits reduced words, strong Bruhat order, parabolic
  cosets, Kazhdan-Lusztig `R`- and `P`-polynomials, Poincare polynomials, and
  `BRAID_GROUP` links.
- `REFLECTION_GROUP` (`H109`): Real finite reflection groups and Shephard-Todd
  complex reflection groups `G(m, p, n)` and `G_4..G_37`, pseudo-reflections,
  basic degrees/codegrees, and Steinberg Poincare polynomials.
- `LIE_ALG` (`H110`): Structure-constant, matrix, Chevalley, Cartan-type
  modular (`W`, `S`, `H`, `K`), and Hall/Shirshov degree-bounded FP Lie
  algebras, ideals, quotients, centralizers, normalizers, and derivations.
- `LIE_STRUCT` (`H110`): de Graaf structure theory: Jacobi checks, series,
  radicals, Killing form, Cartan subalgebras, root spaces, Chevalley bases,
  Levi decompositions, type classification, and Bala-Carter nilpotent orbits.
- `UEA` (`H110`): Universal enveloping algebras `U(g)` with exact PBW
  multiplication, filtration, antipode, Casimir/center, and Verma quotients.
- `KAC_MOODY` (`H111`): Generalized Cartan matrices (finite, affine,
  indefinite), real vs imaginary roots, Peterson / Berman-Moody multiplicities,
  affine loop algebras, and Weyl-Kac character truncation.
- `QUANTUM_GRP` (`H112`): Quantized universal enveloping algebras `U_q(g)` over
  `Q(q)`, Lusztig PBW and canonical bases, bar involution, braid automorphisms
  `T_i`, crystal bases, and quantum `R`-matrices.
- `GROUP_OF_LIE_TYPE` (`H113`): Chevalley and twisted Steinberg/Suzuki/Ree
  groups `G(K)`, Steinberg generators, Chevalley commutator relations, Bruhat
  normal form, exact finite orders, representations, and Frobenius maps.
- `REDUCTIVE_GROUP` (`H76`, V2.29): Linear algebraic reductive groups over
  fields, classical and inner/outer forms, connected components, root data,
  splitting fields, maximal tori, Tits indices, and quaternion invariants.
- `LIE_REPS` (`H114`): Highest-weight modules `V(lambda)`, Weyl dimension,
  Freudenthal multiplicities, Klimyk tensor decompositions, symmetric/exterior
  powers, plethysm, branching rules, and Kashiwara / Littelmann crystal graphs.
- `LIE` (`H104`): Unified Lie architecture bundles and cross-conversions across
  all eight Lie-theoretic structures.
