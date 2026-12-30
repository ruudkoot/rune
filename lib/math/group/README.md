# Group Theory

<!-- Area: Mathematics -->

Pure Standard ML '97 computational group theory library (`lib/math/group`)
covering finite permutation, matrix, soluble PC, polycyclic, black-box, SLP,
almost simple, automorphism, cohomology, free, finitely presented, braid,
rewriting, automatic/hyperbolic groups, and finitely presented semigroups
across all 23 group-theory chapters of Magma V2.30 (`H64`-`H75`, `H77`-`H87`),
with zero `lib/io`, zero `lib/math/data`, and zero mutable `ref` caches.

## Global Conventions

- **Right-action uniformity:** Permutations multiply left-to-right
  (`i^(p * q) = (i^p)^q`), matrices act on row vectors (`v |-> v * g`),
  conjugation is `g^-1 * x * g`, commutators are `[x, y] = x^-1 * y^-1 * x * y`,
  and homomorphisms compose diagrammatically via `MathMap.composeHom`.
- **Indexing:** Matrices, vectors, coset tables, and PC generator indices are
  0-based; `Perm.t` points and signed free/FP/RWS generator symbols are
  1-based (`1..n`).
- **Explicit randomness and budgets:** Every randomized search threads
  `Random.gen` and `MathError.rand_mode` (defaulting to verified
  `MathError.LasVegas` -> `MathError.Proven`), and every semi-decidable
  procedure enforces `GROUP_BUDGET.t` and returns `MathError.decision`.

## Modules

- **Core & Black-Box (`H64`, `H71`, `H77`, `H85`):** `GROUP_BUDGET`,
  `GROUP_OPS`, `SPIN_BASIS`, `SLP_GROUP`, `BLACK_BOX_GROUP`.
- **Permutation Groups (`H65`):** `BSGS`, `PERM_GROUP`, `PERM_BACKTRACK`,
  `PERM_SUBGROUPS`.
- **Soluble & Polycyclic Groups (`H70`, `H81`):** `PC_COLLECTOR`, `PC_GROUP`,
  `GPC_GROUP`.
- **Matrix Groups & Almost Simple (`H66`-`H69`, `H72`):** `MAT_GROUP`,
  `COMP_TREE`, `MAT_GROUP_FF`, `MAT_GROUP_INF`, `MAT_GROUP_QZ`,
  `ALMOST_SIMPLE`.
- **Automorphisms, Cohomology & Databases (`H73`-`H75`):** `AUTO_GROUP`,
  `GROUP_COHOM`, `GROUP_DB`.
- **Free, FP, Braid, Rewriting, Automatic & Semigroups (`H78`-`H80`, `H82`-`H84`, `H86`-`H87`):**
  `FREE_GROUP`, `FP_GROUP`, `TODD_COXETER`, `FP_QUOTIENTS`, `BRAID_GROUP`,
  `RWS_GROUP`, `RWS_MONOID`, `AUTO_HYP_GROUP`, `FP_SEMIGROUP`.
