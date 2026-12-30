# Magma Commutative Algebra Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facades covering all 13 Pillar 4 Handbook
chapters: univariate and multivariate polynomial rings (`H24`-`H25`), power/
Laurent/Puiseux/lazy/algebraic series (`H51`-`H53`), Newton polygons (`H56`),
and Part XIV Commutative Algebra (`H115`-`H121`).

## Modules

- `MAGMA_RNG_POL` (`H24`): Univariate polynomial ring intrinsics over `Z`, `Q`,
  `F_q`, `K(t)`, `Z/p^k Z`, and `AlgClosure`.
- `MAGMA_RNG_MPOL` (`H25`): Multivariate polynomial ring GCD, exact division,
  resultants, discriminants, and factorization.
- `MAGMA_RNG_SER` (`H51`): Power, Laurent, and Puiseux series intrinsics.
- `MAGMA_RNG_LAZ` (`H52`): Lazy multivariate power series ring intrinsics.
- `MAGMA_RNG_POW_ALG` (`H53`): Algebraic power series intrinsics.
- `MAGMA_NWTN_PGON` (`H56`): Newton polygons and plane-curve Puiseux
  expansions.
- `MAGMA_GB` (`H115`): Groebner basis, F4, FGLM, Walk, Hilbert-driven, and
  elimination intrinsics.
- `MAGMA_IDEAL` (`H116`): Ideal intersection, colon, saturation, Hilbert series
  and polynomial, radical, primary and triangular decomposition, varieties, and
  normalization.
- `MAGMA_RNG_MPOL_LOC` (`H117`): Local polynomial rings, Mora standard bases,
  and Milnor and Tjurina numbers.
- `MAGMA_ALG_AFF` (`H118`): Affine algebras, Noether normalization, and
  finite-dimensional representations.
- `MAGMA_PMOD` (`H119`): Graded polynomial modules, syzygies, minimal free
  resolutions, Betti tables, regularity, depth, `Hom`, `Ext`, `Tor`,
  annihilators, and Fitting ideals.
- `MAGMA_RNG_INVAR` (`H120`): Non-modular, modular, and reductive invariant
  theory intrinsics.
- `MAGMA_RNG_DIFF` (`H121`): Differential fields, Ore differential operators,
  factorization, symmetric/exterior powers, and formal local solutions.
