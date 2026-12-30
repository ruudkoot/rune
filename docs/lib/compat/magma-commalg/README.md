# Magma Commutative Algebra Facade

Typed Magma V2.30 compatibility facades covering all 13 Pillar 4 Handbook
chapters: univariate and multivariate polynomial rings (`H24`\-`H25`), power/
Laurent/Puiseux/lazy/algebraic series (`H51`\-`H53`), Newton polygons (`H56`),
and Part XIV Commutative Algebra (`H115`\-`H121`).

\#\# Modules

- [`MAGMA_RNG_POL`](sig/MAGMA_RNG_POL.md) (`H24`): Univariate polynomial ring intrinsics over `Z`, `Q`,
  `F_q`, `K(t)`, `Z/p^k Z`, and `AlgClosure`.
- [`MAGMA_RNG_MPOL`](sig/MAGMA_RNG_MPOL.md) (`H25`): Multivariate polynomial ring GCD, exact division,
  resultants, discriminants, and factorization.
- [`MAGMA_RNG_SER`](sig/MAGMA_RNG_SER.md) (`H51`): Power, Laurent, and Puiseux series intrinsics.
- [`MAGMA_RNG_LAZ`](sig/MAGMA_RNG_LAZ.md) (`H52`): Lazy multivariate power series ring intrinsics.
- [`MAGMA_RNG_POW_ALG`](sig/MAGMA_RNG_POW_ALG.md) (`H53`): Algebraic power series intrinsics.
- [`MAGMA_NWTN_PGON`](sig/MAGMA_NWTN_PGON.md) (`H56`): Newton polygons and plane-curve Puiseux
  expansions.
- [`MAGMA_GB`](sig/MAGMA_GB.md) (`H115`): Groebner basis, F4, FGLM, Walk, Hilbert-driven, and
  elimination intrinsics.
- [`MAGMA_IDEAL`](sig/MAGMA_IDEAL.md) (`H116`): Ideal intersection, colon, saturation, Hilbert series
  and polynomial, radical, primary and triangular decomposition, varieties, and
  normalization.
- [`MAGMA_RNG_MPOL_LOC`](sig/MAGMA_RNG_MPOL_LOC.md) (`H117`): Local polynomial rings, Mora standard bases,
  and Milnor and Tjurina numbers.
- [`MAGMA_ALG_AFF`](sig/MAGMA_ALG_AFF.md) (`H118`): Affine algebras, Noether normalization, and
  finite-dimensional representations.
- [`MAGMA_PMOD`](sig/MAGMA_PMOD.md) (`H119`): Graded polynomial modules, syzygies, minimal free
  resolutions, Betti tables, regularity, depth, `Hom`, `Ext`, `Tor`,
  annihilators, and Fitting ideals.
- [`MAGMA_RNG_INVAR`](sig/MAGMA_RNG_INVAR.md) (`H120`): Non-modular, modular, and reductive invariant
  theory intrinsics.
- [`MAGMA_RNG_DIFF`](sig/MAGMA_RNG_DIFF.md) (`H121`): Differential fields, Ore differential operators,
  factorization, symmetric/exterior powers, and formal local solutions.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`MAGMA_ALG_AFF`](sig/MAGMA_ALG_AFF.md) | Typed Magma V2.30 affine algebra facade (`H118`: `AlgAff`), wrapping `AFFINE_ALG` quotients `K[x]/I`, Noether normalization, finite-dimensional vector-space bases, representation matrices, and homomorphisms. |
| [`MAGMA_GB`](sig/MAGMA_GB.md) | Typed Magma V2.30 Groebner basis facade (`H115`: `GB`), wrapping `GroebnerCtx`, `F4`, `Fglm`, `GbWalk`, and `HilbertGb`. |
| [`MAGMA_IDEAL`](sig/MAGMA_IDEAL.md) | Typed Magma V2.30 polynomial ideal facade (`H116`: `Ideal`), wrapping `POLY_IDEAL` operations: intersection, colon, saturation, elimination, Hilbert series and polynomial, dimension, radical, primary decomposition, triangular decomposition, varieties, and normalization. |
| [`MAGMA_NWTN_PGON`](sig/MAGMA_NWTN_PGON.md) | Typed Magma V2.30 Newton polygon facade (`H56`: `NwtnPgon`), wrapping `NewtonPoly` lower convex hulls, faces, slopes, face functions, `p`\-adic Newton polygons, and plane-curve Puiseux expansions. |
| [`MAGMA_PMOD`](sig/MAGMA_PMOD.md) | Typed Magma V2.30 multivariate polynomial module facade (`H119`: `ModMPol`), wrapping `P_MODULE` free/sub/quotient graded modules, syzygies, minimal free resolutions, Betti tables, regularity, depth, `Hom`, `Ext`, `Tor`, annihilators, and Fitting ideals. |
| [`MAGMA_RNG_DIFF`](sig/MAGMA_RNG_DIFF.md) | Typed Magma V2.30 differential rings and operators facade (`H121`: `RngDiff`), wrapping `DIFF_RING` differential fields, Ore operator arithmetic, LCLM/GCRD, adjoints, symmetric/exterior powers, van Hoeij/Beke factorization, and formal Frobenius local solutions. |
| [`MAGMA_RNG_INVAR`](sig/MAGMA_RNG_INVAR.md) | Typed Magma V2.30 invariant theory facade (`H120`: `RngInvar`), wrapping `INVAR_RING` for finite matrix groups, permutation groups, and reductive algebraic groups (`SL_n`, tori) without depending on `lib/math/group`. |
| [`MAGMA_RNG_LAZ`](sig/MAGMA_RNG_LAZ.md) | Typed Magma V2.30 lazy power series ring facade (`H52`: `RngLaz`), wrapping pure immutable `LazySeries` univariate and multivariate streams. |
| [`MAGMA_RNG_MPOL`](sig/MAGMA_RNG_MPOL.md) | Typed Magma V2.30 multivariate polynomial ring facade (`H25`: `RngMPol`), wrapping `MPoly` GCD, exact division, resultants, discriminants, evaluation, substitution, and multivariate factorization over `Z`, `Q`, `F_q`, and arbitrary `FieldCtx` domains. |
| [`MAGMA_RNG_MPOL_LOC`](sig/MAGMA_RNG_MPOL_LOC.md) | Typed Magma V2.30 local polynomial ring facade (`H117`: `RngMPolLoc`), wrapping `LOCAL_POLY` Mora standard bases, local dimension, tangent cones, and Milnor and Tjurina numbers. |
| [`MAGMA_RNG_POL`](sig/MAGMA_RNG_POL.md) | Typed Magma V2.30 univariate polynomial ring facade (`H24`: `RngPol`), wrapping `IntPoly`, `RatPoly`, `PolyCtx`, and `PolyFactor` over `Z`, `Q`, finite fields, rational function fields `K(t)`, local rings `Z/p^k Z`, algebraic extensions, and `AlgClosure`. |
| [`MAGMA_RNG_POW_ALG`](sig/MAGMA_RNG_POW_ALG.md) | Typed Magma V2.30 algebraic power series ring facade (`H53`: `RngPowAlg`), wrapping `AlgSeries` exact implicit-polynomial + Hensel-lifted power series. |
| [`MAGMA_RNG_SER`](sig/MAGMA_RNG_SER.md) | Typed Magma V2.30 power, Laurent, and Puiseux series facade (`H51`: `RngSer`), wrapping `PowerSeries` and `PuiseuxSeries`. |

---

<sub>Generated by runedoc; do not edit.</sub>
