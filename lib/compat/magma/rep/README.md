# Magma V2.30 Representation Theory Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/rep`) layered over
`lib/math/rep`, exposing exact Magma V2.30 intrinsic names and tuple returns
across all 5 representation-theory chapters (`H99`-`H103`).

## Isolation Boundary

`lib/compat/magma/rep` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries may
depend on `lib/compat/magma/*`. All core representation-theory algorithms live
in `lib/math/rep`.

## Signatures

- `MAGMA_MOD_ALG` (`H99`): Right `A`-modules and `K[G]`-modules, `AHom`,
  `GHom`, and Holt-Rees MeatAxe irreducibility, composition series, submodule
  lattices, and indecomposable summands.
- `MAGMA_CHTR` (`H100`): Dixon-Schneider ordinary character tables, character
  ring operations, Brauer character tables, decomposition and Cartan matrices,
  `p`-blocks, Schur indices, and rational character tables.
- `MAGMA_REP_SYM` (`H101`): Symmetric and alternating group representations,
  Specht modules in Young's natural, seminormal, and orthogonal forms, and
  Murnaghan-Nakayama characters.
- `MAGMA_MODP_GAL_REP` (`H102`): Breuil-Kisin, etale `phi`-, Wach, and
  Fontaine-Laffaille modules and mod-`p` crystalline/semistable reductions.
- `MAGMA_GRP_REP` (`H103`): Abstract V2.29 group representations, characters,
  homomorphism spaces, equivalence, and Maschke/MeatAxe decomposition.
