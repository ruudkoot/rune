# Magma V2.30 Group Theory Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/group`) layered over
`lib/math/group` and `lib/math/data`, exposing exact Magma V2.30 intrinsic
names, tuple returns, and explicit option records across all 23 group and
semigroup chapters (`H64`-`H75`, `H77`-`H87`).

## Isolation Boundary

`lib/compat/magma/group` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries
may depend on `lib/compat/magma/*`. All core group-theoretic algorithms live in
`lib/math/group`; `MAGMA_GRP_DATA` bridges `MathData.config` and `MathTables`
GAP hooks into pure `GROUP_DB`.

## Signatures

- **Core, Abelian, SLP & Black-Box (`H64`, `H71`, `H77`, `H85`):** `MAGMA_GRP`,
  `MAGMA_GRP_AB`, `MAGMA_GRP_SLP`, `MAGMA_GRP_BB`.
- **Permutation Groups (`H65`):** `MAGMA_GRP_PERM`.
- **Matrix Groups (`H66`-`H69`):** `MAGMA_GRP_MAT`, `MAGMA_GRP_MAT_FF`,
  `MAGMA_GRP_MAT_INF`, `MAGMA_GRP_MAT_QZ`.
- **Soluble & Polycyclic Groups (`H70`, `H81`):** `MAGMA_GRP_PC`,
  `MAGMA_GRP_GPC`.
- **Almost Simple, Automorphisms, Cohomology & Databases (`H72`-`H75`):**
  `MAGMA_GRP_ASIM`, `MAGMA_GRP_AUTO`, `MAGMA_GRP_COH`, `MAGMA_GRP_DATA`.
- **Free, FP, Braid, Rewriting, Automatic & Semigroups (`H78`-`H80`, `H82`-`H84`, `H86`-`H87`):**
  `MAGMA_GRP_FREE`, `MAGMA_GRP_FP`, `MAGMA_GRP_BRD`, `MAGMA_GRP_RWS`,
  `MAGMA_GRP_ATC`, `MAGMA_SGP_FP`, `MAGMA_MON_RWS`.
