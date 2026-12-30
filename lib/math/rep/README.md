# Representation Theory

<!-- Area: Mathematics -->

Pure Standard ML '97 representation theory library (`lib/math/rep`) covering
all 5 representation-theory chapters of Magma V2.30 (`H99`-`H103`): modules
over algebras, Holt-Rees MeatAxe, ordinary and Brauer character tables,
symmetric group Specht representations, mod-`p` local Galois representations,
and V2.29 abstract group representations, with zero `lib/math/nf` dependency.

## Global Conventions

- **Right row-action modules:** Action matrices act on row vectors on the right
  (`v |-> v * M_i`), matching `SPIN_BASIS` in `lib/math/group`, `MAT_ALG` in
  `lib/math/ncalg`, and Magma/GAP module conventions.
- **Explicit randomness and budgets:** Every MeatAxe, Brauer, and randomized
  splitting search threads `Random.gen` and `MathError.rand_mode` explicitly,
  and all exponential or potentially large enumerations enforce `NCALG_BUDGET.t`.
- **Zero `lib/math/nf` cycle:** Character values use self-contained exact
  cyclotomic arithmetic modulo `Phi_m(x)` with conversions into `AlgClosure.elt`.

## Modules

- `MOD_ALG` (`H99`): Right row-action `A`-modules and `K[G]`-modules, spinning,
  submodules, quotients, direct sums, duals, tensor/exterior/symmetric powers,
  induction, restriction, `Hom` spaces, and endomorphism algebras.
- `MEATAXE` (`H99`): Holt-Rees MeatAxe over finite fields reusing `SPIN_BASIS`:
  Norton irreducibility, absolute irreducibility, constituents, composition
  series, Lux-Muller-Ringe submodule lattices, and Krull-Schmidt summands.
- `CHAR_TABLE` (`H100`): Dixon-Schneider ordinary character tables over exact
  cyclotomic values, character ring operations, symmetrization, Frobenius-Schur
  indicators, Brauer character tables, decomposition and Cartan matrices,
  `p`-blocks, Schur indices, and rational character tables.
- `SYM_REP` (`H101`): Partitions, standard Young tableaux, Young's natural,
  seminormal, and orthogonal Specht module forms, Murnaghan-Nakayama characters,
  branching rules, Littlewood-Richardson and Kronecker coefficients, and
  alternating-group splitting.
- `MODP_GAL_REP` (`H102`): Breuil-Kisin modules over `W(k)[[u]]`, etale
  `phi`-modules, Wach modules, Fontaine-Laffaille modules, and mod-`p`
  reductions of crystalline and semistable representations over `lib/math/padic`.
- `GRP_REP` (`H103`): Abstract group representation category wrapping
  `MathMap.hom` into `GL_n(K)` with characters, functorial constructions,
  intertwining hom spaces, and Maschke/MeatAxe decomposition.
