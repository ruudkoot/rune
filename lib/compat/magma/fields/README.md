# Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/fields`) layered over
`lib/math/nf`, `lib/math/padic`, `lib/math/funfield`, `lib/math/algebra`, and
`lib/math/data`, exposing exact Magma V2.30 intrinsic names across all 20
number-field, local-field, function-field, Dedekind-module, algebraic-closure,
valuation-ring, and Galois-ring chapters (`H36`-`H50`, `H54`-`H55`,
`H57`-`H58`, `H61`).

## Isolation Boundary

`lib/compat/magma/fields` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries
may depend on `lib/compat/magma/*`. All core mathematical algorithms live in
`lib/math/nf`, `lib/math/padic`, `lib/math/funfield`, and `lib/math/algebra`.

## Signatures

- **Number, Quadratic & Cyclotomic Fields (`H36`-`H38`):** `MAGMA_FLD_NUM`,
  `MAGMA_FLD_QUAD`, `MAGMA_FLD_CYC`.
- **Orders, Galois Groups & Subfields (`H39`-`H40`):** `MAGMA_RNG_ORD`,
  `MAGMA_RNG_ORD_GAL`.
- **Class Field Theory, Etale Algebras & Characters (`H41`-`H43`):**
  `MAGMA_FLD_AB`, `MAGMA_ALG_ET_Q`, `MAGMA_GRP_DRCH`.
- **Artin Representations & Dedekind Modules (`H48`, `H61`):**
  `MAGMA_ART_REP`, `MAGMA_MOD_DED`.
- **Rational, Algebraic & Abelian Function Fields (`H45`-`H47`):**
  `MAGMA_FLD_FUN_RAT`, `MAGMA_FLD_FUN_G`, `MAGMA_FLD_FUN_AB`.
- **p-Adic Extensions, Local Fields, Slope Rings & Local Galois Reps (`H49`-`H50`, `H57`-`H58`):**
  `MAGMA_RNG_LOC`, `MAGMA_RNG_LOC_A`, `MAGMA_RNG_SLOPE`, `MAGMA_GAL_REP`.
- **Algebraic Closures, Valuation Rings & Galois Rings (`H44`, `H54`-`H55`):**
  `MAGMA_FLD_AC`, `MAGMA_RNG_VAL`, `MAGMA_RNG_GAL`.
