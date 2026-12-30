# Magma V2.30 Algebra Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/alg`) layered over
`lib/math/ncalg`, exposing exact Magma V2.30 intrinsic names and tuple returns
across all 10 non-quaternion algebra chapters (`H88`-`H94`, `H96`-`H98`).

## Isolation Boundary

`lib/compat/magma/alg` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries may
depend on `lib/compat/magma/*`. All core algebra algorithms live in
`lib/math/ncalg`.

## Signatures

- `MAGMA_ALG_GEN` (`H88`): General non-associative and associative algebras.
- `MAGMA_ALG_CON` (`H89`): Dense and sparse structure-constant algebras.
- `MAGMA_ALG_ASS` (`H90`): Associative algebras over arbitrary fields and
  maximal `Z`-orders.
- `MAGMA_ALG_FP` (`H91`): Free and finitely presented algebras, Bergman
  non-commutative Groebner bases, PBW/Weyl algebras, and exterior algebras.
- `MAGMA_ALG_MAT` (`H92`): Matrix algebras, centralizers, radicals, and
  Wedderburn decomposition.
- `MAGMA_ALG_GRP` (`H93`): Group algebras, augmentation ideals, involutions,
  class sums, and central primitive idempotents.
- `MAGMA_ALG_BAS` (`H94`): Basic algebras, compact projective resolutions,
  `Ext`, `Tor`, cohomology rings, and `A_infinity` maps.
- `MAGMA_ALG_INV` (`H96`): Brooksbank-Wilson `*`-algebras with involution,
  Taft decompositions, and isometry groups.
- `MAGMA_ALG_CLFF` (`H97`): Clifford algebras over arbitrary fields (including
  characteristic `2`), even subalgebras, spinor norms, and spinor reps.
- `MAGMA_ALG_NASS` (`H98`): Composition/octonion algebras, triality, Jordan
  algebras, and 27-dimensional exceptional Albert algebras.
