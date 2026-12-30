# Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/arith`) layered over
`lib/math/csa`, `lib/math/curve`, `lib/math/modform`, and `lib/math/lfun`,
exposing exact Magma V2.30 intrinsic names across all 24 Pillar 7 chapters
(`H95` and `H130`-`H152`, including V2.29 algebraic modular forms `H151`).

## Isolation Boundary

`lib/compat/magma/arith` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries
may depend on `lib/compat/magma/*`. All core mathematical algorithms live in
Layer 1 libraries (`lib/math/csa`, `lib/math/curve`, `lib/math/modform`,
`lib/math/lfun`, and their underlying `lib/math/*` dependencies).

## Signatures

- **Quaternion Algebras & Conics (`H95`, `H130`):**
  `MAGMA_ALG_QUAT`, `MAGMA_CRV_CON`.
- **Elliptic Curves & Genus 1-3 Curves (`H131`-`H136`):**
  `MAGMA_CRV_ELL`, `MAGMA_CRV_ELL_FF`, `MAGMA_CRV_ELL_QNF`,
  `MAGMA_CRV_ELL_FUN`, `MAGMA_CRV_G1`, `MAGMA_CRV_G3`.
- **Hyperelliptic, Modular & Shimura Curves (`H137`, `H140`-`H143`):**
  `MAGMA_CRV_HYP`, `MAGMA_CRV_MOD`, `MAGMA_SMALL_MOD_CRV`,
  `MAGMA_GRP_PSL2`, `MAGMA_GRP_PSL2_SHIM`.
- **Modular Forms, Symbols, Brandt, Supersingular & Modular Abelian Varieties (`H144`-`H148`):**
  `MAGMA_MOD_FRM`, `MAGMA_MOD_SYM`, `MAGMA_MOD_BRDT`, `MAGMA_MOD_SS`,
  `MAGMA_MOD_AB_VAR`.
- **Higher Modular Forms, Local Components, HGM & L-Series (`H138`-`H139`, `H149`-`H152`):**
  `MAGMA_MOD_FRM_HIL`, `MAGMA_MOD_FRM_BIANCHI`, `MAGMA_MOD_FRM_ALG`,
  `MAGMA_REP_LOC`, `MAGMA_HGM`, `MAGMA_LSERIES`.
