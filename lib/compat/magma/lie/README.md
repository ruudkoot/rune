# Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/lie`) layered over
`lib/math/lie`, exposing exact Magma V2.30 intrinsic names and tuple returns
across all 12 Lie theory and reductive algebraic group chapters (`H76` and
`H104`-`H114`).

## Isolation Boundary

`lib/compat/magma/lie` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries may
depend on `lib/compat/magma/*`. All core Lie-theoretic and reductive-group
algorithms live in `lib/math/lie`.

## Signatures

- `MAGMA_LIE` (`H104`): Unified Lie bundles and cross-conversions across Cartan
  systems, root systems, root data, Coxeter/reflection groups, Lie algebras,
  groups of Lie type, and reductive groups.
- `MAGMA_CARTAN` (`H105`): Cartan names, Cartan and Coxeter matrices, graphs,
  Dynkin diagrams, Coxeter numbers, exponents, and highest roots.
- `MAGMA_ROOT_SYS` (`H106`): Root and coroot systems over `Q` and exact
  cyclotomic fields, root heights, extraspecial signs, reflections, and orbits.
- `MAGMA_ROOT_DTM` (`H107`): Split, twisted, extended, and non-reduced `BC_n`
  root data, isogenies, duality, fundamental groups, and morphisms.
- `MAGMA_GRP_COX` (`H108`): Interoperable `FpCoxeter`, `PermCoxeter`, and
  `MatCoxeter` realizations, Bruhat order, Kazhdan-Lusztig polynomials, and
  braid groups.
- `MAGMA_GRP_RFL` (`H109`): Real finite reflection groups and Shephard-Todd
  complex reflection groups `G(m, p, n)` and `G_4..G_37`.
- `MAGMA_ALG_LIE` (`H110`): Structure-constant, matrix, Chevalley, Cartan-type
  modular, and FP Lie algebras, de Graaf structure theory, nilpotent orbits,
  and PBW universal enveloping algebras.
- `MAGMA_ALG_LIE_KM` (`H111`): Kac-Moody and affine Lie algebras, Peterson /
  Berman-Moody root multiplicities, and Weyl-Kac character truncation.
- `MAGMA_ALG_QEA` (`H112`): Quantized universal enveloping algebras `U_q(g)`
  over `Q(q)`, Lusztig canonical bases, bar map, braid actions, and `R`-matrices.
- `MAGMA_GRP_LIE` (`H113`): Chevalley and twisted Steinberg/Suzuki/Ree groups,
  Bruhat normal forms, finite orders, representations, and Frobenius maps.
- `MAGMA_GRP_RED` (`H76`, V2.29): Linear algebraic reductive groups, classical
  and inner/outer forms, connected components, splitting fields, maximal tori,
  and quaternion-algebra invariants.
- `MAGMA_LIE_REPS` (`H114`): Highest-weight modules, Weyl dimension,
  Freudenthal multiplicities, Klimyk tensor decompositions, plethysm, branching
  rules, and Kashiwara / Littelmann crystal graphs.
