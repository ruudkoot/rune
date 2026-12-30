# Magma V2.30 Unified Compatibility Facade

<!-- Area: Mathematics -->

Unified dynamic Magma V2.30 compatibility facade (`lib/compat/magma`) providing
the tagged value ADT `MagmaVal`, canonical Magma ASCII literal parsing and
formatting, and the cross-domain polymorphic intrinsic dispatcher `Magma`
unifying all nine typed domain facades under `lib/compat/magma/*`.

## Isolation Boundary

`lib/compat/magma` is a strictly isolated vendor compatibility facade. It never
imports `lib/compat/pari*`, and zero libraries under `lib/` outside
`lib/compat/magma*` may depend on `lib/compat/magma*`. Every intrinsic in
`Magma` is a shallow adapter unpacking `MagmaVal.t`, forwarding budgets and
arguments to the typed domain facades under `lib/compat/magma/*`, and
re-wrapping results; zero mathematical algorithms live under `lib/compat/*`.

## Architecture

- **`MagmaVal` (`MAGMA_VAL`):** Immutable execution context `ctx` bundling
  `MathBudget.t`, working bit precision, deterministic `Random.gen`,
  `MathError.rand_mode`, and `MathData.config`; concrete tagged dynamic sum
  type `t` covering scalars, polynomials, dense/sparse matrices, lattices,
  groups, algebras, character tables, Lie structures, ideals, number/function
  fields, polytopes, schemes, curves, modular forms, Brandt modules,
  L-functions, codes, graphs, tableaux, containers, and dynamic maps;
  `typeName`, `equal`, canonical Magma ASCII `format`, and pure recursive-descent
  `parseLiteral`.
- **`Magma` (`MAGMA`):** Polymorphic top-level wrappers for Magma's 25
  cross-domain overloaded intrinsics (`Order`, `Dimension`, `Rank`, `Basis`,
  `Generators`, `Kernel`, `Image`, `Quotient`, `Substructure`, `Ideal`,
  `Factorization`, `Roots`, `MinimalPolynomial`, `CharacteristicPolynomial`,
  `Discriminant`, `Norm`, `Trace`, `AutomorphismGroup`, `IsIsomorphic`,
  `Evaluate`, `Points`, `Divisor`, `LSeries`, `HeckeOperator`,
  `WeightDistribution`), dispatching directly across all nine domain facades:
  - `compat/magma/group` (`MagmaGrpPerm`, `MagmaGrpMatFF`, `MagmaGrpPC`,
    `MagmaGrpFP`, `MagmaGrpFree`, `MagmaGrpAb`, `MagmaGrpAuto`)
  - `compat/magma/alg` (`MagmaAlgCon`)
  - `compat/magma/rep` (`MagmaChtr`)
  - `compat/magma/lie` (`MagmaRootDtm`, `MagmaGrpCox`, `MagmaAlgLie`)
  - `compat/magma/commalg` (`MagmaIdeal`, `MagmaRngPol`, `MagmaRngMPol`)
  - `compat/magma/fields` (`MagmaFldNum`, `MagmaFldFunG`, `MagmaRngGal`)
  - `compat/magma/geom` (`MagmaScheme`, `MagmaPolyhedra`)
  - `compat/magma/arith` (`MagmaCrvEll`, `MagmaCrvEllQNF`, `MagmaCrvHyp`,
    `MagmaModFrm`, `MagmaModBrdt`, `MagmaLseries`)
  - `compat/magma/discrete` (`MagmaRing`, `MagmaMat`, `MagmaSMat`, `MagmaLat`,
    `MagmaCodeFld`, `MagmaGraph`, `MagmaTableau`)
