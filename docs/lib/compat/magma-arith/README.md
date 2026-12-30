# Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade

Typed Magma V2.30 compatibility facade (`lib/compat/magma/arith`) layered over
`lib/math/csa`, `lib/math/curve`, `lib/math/modform`, and `lib/math/lfun`,
exposing exact Magma V2.30 intrinsic names across all 24 Pillar 7 chapters
(`H95` and `H130`\-`H152`, including V2.29 algebraic modular forms `H151`).

\#\# Isolation Boundary

`lib/compat/magma/arith` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries
may depend on `lib/compat/magma/*`. All core mathematical algorithms live in
Layer 1 libraries (`lib/math/csa`, `lib/math/curve`, `lib/math/modform`,
`lib/math/lfun`, and their underlying `lib/math/*` dependencies).

\#\# Signatures

- \*\*Quaternion Algebras &amp; Conics (`H95`, `H130`):\*\*
  [`MAGMA_ALG_QUAT`](sig/MAGMA_ALG_QUAT.md), [`MAGMA_CRV_CON`](sig/MAGMA_CRV_CON.md).
- \*\*Elliptic Curves &amp; Genus 1-3 Curves (`H131`\-`H136`):\*\*
  [`MAGMA_CRV_ELL`](sig/MAGMA_CRV_ELL.md), [`MAGMA_CRV_ELL_FF`](sig/MAGMA_CRV_ELL_FF.md), [`MAGMA_CRV_ELL_QNF`](sig/MAGMA_CRV_ELL_QNF.md),
  [`MAGMA_CRV_ELL_FUN`](sig/MAGMA_CRV_ELL_FUN.md), [`MAGMA_CRV_G1`](sig/MAGMA_CRV_G1.md), [`MAGMA_CRV_G3`](sig/MAGMA_CRV_G3.md).
- \*\*Hyperelliptic, Modular &amp; Shimura Curves (`H137`, `H140`\-`H143`):\*\*
  [`MAGMA_CRV_HYP`](sig/MAGMA_CRV_HYP.md), [`MAGMA_CRV_MOD`](sig/MAGMA_CRV_MOD.md), [`MAGMA_SMALL_MOD_CRV`](sig/MAGMA_SMALL_MOD_CRV.md),
  [`MAGMA_GRP_PSL2`](sig/MAGMA_GRP_PSL2.md), [`MAGMA_GRP_PSL2_SHIM`](sig/MAGMA_GRP_PSL2_SHIM.md).
- \*\*Modular Forms, Symbols, Brandt, Supersingular &amp; Modular Abelian Varieties (`H144`\-`H148`):\*\*
  [`MAGMA_MOD_FRM`](sig/MAGMA_MOD_FRM.md), [`MAGMA_MOD_SYM`](sig/MAGMA_MOD_SYM.md), [`MAGMA_MOD_BRDT`](sig/MAGMA_MOD_BRDT.md), [`MAGMA_MOD_SS`](sig/MAGMA_MOD_SS.md),
  [`MAGMA_MOD_AB_VAR`](sig/MAGMA_MOD_AB_VAR.md).
- \*\*Higher Modular Forms, Local Components, HGM &amp; L-Series (`H138`\-`H139`, `H149`\-`H152`):\*\*
  [`MAGMA_MOD_FRM_HIL`](sig/MAGMA_MOD_FRM_HIL.md), [`MAGMA_MOD_FRM_BIANCHI`](sig/MAGMA_MOD_FRM_BIANCHI.md), [`MAGMA_MOD_FRM_ALG`](sig/MAGMA_MOD_FRM_ALG.md),
  [`MAGMA_REP_LOC`](sig/MAGMA_REP_LOC.md), [`MAGMA_HGM`](sig/MAGMA_HGM.md), [`MAGMA_LSERIES`](sig/MAGMA_LSERIES.md).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`MAGMA_ALG_QUAT`](sig/MAGMA_ALG_QUAT.md) | Magma V2.30 Quaternion Algebras compatibility facade (`H95`). |
| [`MAGMA_CRV_CON`](sig/MAGMA_CRV_CON.md) | Magma V2.30 Rational Curves and Conics compatibility facade (`H130`). |
| [`MAGMA_CRV_ELL`](sig/MAGMA_CRV_ELL.md) | Magma V2.30 Elliptic Curves compatibility facade (`H131`). |
| [`MAGMA_CRV_ELL_FF`](sig/MAGMA_CRV_ELL_FF.md) | Magma V2.30 Elliptic Curves over Finite Fields compatibility facade (`H132`). |
| [`MAGMA_CRV_ELL_FUN`](sig/MAGMA_CRV_ELL_FUN.md) | Magma V2.30 Elliptic Curves over Function Fields compatibility facade (`H134`). |
| [`MAGMA_CRV_ELL_QNF`](sig/MAGMA_CRV_ELL_QNF.md) | Magma V2.30 Elliptic Curves over `Q` and Number Fields compatibility facade (`H133`). |
| [`MAGMA_CRV_G1`](sig/MAGMA_CRV_G1.md) | Magma V2.30 Models of Genus One Curves compatibility facade (`H135`). |
| [`MAGMA_CRV_G3`](sig/MAGMA_CRV_G3.md) | Magma V2.30 Plane Quartics (Genus 3 Curves) compatibility facade (`H136`). |
| [`MAGMA_CRV_HYP`](sig/MAGMA_CRV_HYP.md) | Magma V2.30 Hyperelliptic Curves and Jacobians compatibility facade (`H137`). |
| [`MAGMA_CRV_MOD`](sig/MAGMA_CRV_MOD.md) | Magma V2.30 Modular Curves compatibility facade (`H140`). |
| [`MAGMA_GRP_PSL2`](sig/MAGMA_GRP_PSL2.md) | Magma V2.30 Congruence Subgroups of `PSL_2(R)` compatibility facade (`H142`). |
| [`MAGMA_GRP_PSL2_SHIM`](sig/MAGMA_GRP_PSL2_SHIM.md) | Magma V2.30 Arithmetic Fuchsian Groups and Shimura Curves compatibility facade (`H143`). |
| [`MAGMA_HGM`](sig/MAGMA_HGM.md) | Magma V2.30 Hypergeometric Motives compatibility facade (`H138`). |
| [`MAGMA_LSERIES`](sig/MAGMA_LSERIES.md) | Magma V2.30 L-Functions compatibility facade (`H139`). |
| [`MAGMA_MOD_AB_VAR`](sig/MAGMA_MOD_AB_VAR.md) | Magma V2.30 Modular Abelian Varieties compatibility facade (`H148`). |
| [`MAGMA_MOD_BRDT`](sig/MAGMA_MOD_BRDT.md) | Magma V2.30 Brandt Modules compatibility facade (`H146`). |
| [`MAGMA_MOD_FRM`](sig/MAGMA_MOD_FRM.md) | Magma V2.30 Modular Forms compatibility facade (`H144`). |
| [`MAGMA_MOD_FRM_ALG`](sig/MAGMA_MOD_FRM_ALG.md) | Magma V2.30 Algebraic Modular Forms compatibility facade (`H151`, V2.29). |
| [`MAGMA_MOD_FRM_BIANCHI`](sig/MAGMA_MOD_FRM_BIANCHI.md) | Magma V2.30 Modular Forms over Imaginary Quadratic Fields (Bianchi) compatibility facade (`H150`). |
| [`MAGMA_MOD_FRM_HIL`](sig/MAGMA_MOD_FRM_HIL.md) | Magma V2.30 Hilbert Modular Forms compatibility facade (`H149`). |
| [`MAGMA_MOD_SS`](sig/MAGMA_MOD_SS.md) | Magma V2.30 Supersingular Divisors on Modular Curves compatibility facade (`H147`). |
| [`MAGMA_MOD_SYM`](sig/MAGMA_MOD_SYM.md) | Magma V2.30 Modular Symbols compatibility facade (`H145`). |
| [`MAGMA_REP_LOC`](sig/MAGMA_REP_LOC.md) | Magma V2.30 Admissible Representations of `GL_2(Q_p)` compatibility facade (`H152`). |
| [`MAGMA_SMALL_MOD_CRV`](sig/MAGMA_SMALL_MOD_CRV.md) | Magma V2.30 Small Modular Curves compatibility facade (`H141`). |

---

<sub>Generated by runedoc; do not edit.</sub>
