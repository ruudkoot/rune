# Group Theory

Pure Standard ML '97 computational group theory library (`lib/math/group`)
covering finite permutation, matrix, soluble PC, polycyclic, black-box, SLP,
almost simple, automorphism, cohomology, free, finitely presented, braid,
rewriting, automatic/hyperbolic groups, and finitely presented semigroups
across all 23 group-theory chapters of Magma V2.30 (`H64`\-`H75`, `H77`\-`H87`),
with zero `lib/io`, zero `lib/math/data`, and zero mutable `ref` caches.

\#\# Global Conventions

- \*\*Right-action uniformity:\*\* Permutations multiply left-to-right
  (`i^(p * q) = (i^p)^q`), matrices act on row vectors (`v |-> v * g`),
  conjugation is `g^-1 * x * g`, commutators are `[x, y] = x^-1 * y^-1 * x * y`,
  and homomorphisms compose diagrammatically via `MathMap.composeHom`.
- \*\*Indexing:\*\* Matrices, vectors, coset tables, and PC generator indices are
  0-based; `Perm.t` points and signed free/FP/RWS generator symbols are
  1-based (`1..n`).
- \*\*Explicit randomness and budgets:\*\* Every randomized search threads
  `Random.gen` and `MathError.rand_mode` (defaulting to verified
  `MathError.LasVegas` \-\> `MathError.Proven`), and every semi-decidable
  procedure enforces [`GROUP_BUDGET.t`](sig/GROUP_BUDGET.md#type-t) and returns `MathError.decision`.

\#\# Modules

- \*\*Core &amp; Black-Box (`H64`, `H71`, `H77`, `H85`):\*\* [`GROUP_BUDGET`](sig/GROUP_BUDGET.md),
  [`GROUP_OPS`](sig/GROUP_OPS.md), [`SPIN_BASIS`](sig/SPIN_BASIS.md), [`SLP_GROUP`](sig/SLP_GROUP.md), [`BLACK_BOX_GROUP`](sig/BLACK_BOX_GROUP.md).
- \*\*Permutation Groups (`H65`):\*\* [`BSGS`](sig/BSGS.md), [`PERM_GROUP`](sig/PERM_GROUP.md), [`PERM_BACKTRACK`](sig/PERM_BACKTRACK.md),
  [`PERM_SUBGROUPS`](sig/PERM_SUBGROUPS.md).
- \*\*Soluble &amp; Polycyclic Groups (`H70`, `H81`):\*\* [`PC_COLLECTOR`](sig/PC_COLLECTOR.md), [`PC_GROUP`](sig/PC_GROUP.md),
  [`GPC_GROUP`](sig/GPC_GROUP.md).
- \*\*Matrix Groups &amp; Almost Simple (`H66`\-`H69`, `H72`):\*\* [`MAT_GROUP`](sig/MAT_GROUP.md),
  [`COMP_TREE`](sig/COMP_TREE.md), [`MAT_GROUP_FF`](sig/MAT_GROUP_FF.md), [`MAT_GROUP_INF`](sig/MAT_GROUP_INF.md), [`MAT_GROUP_QZ`](sig/MAT_GROUP_QZ.md),
  [`ALMOST_SIMPLE`](sig/ALMOST_SIMPLE.md).
- \*\*Automorphisms, Cohomology &amp; Databases (`H73`\-`H75`):\*\* [`AUTO_GROUP`](sig/AUTO_GROUP.md),
  [`GROUP_COHOM`](sig/GROUP_COHOM.md), [`GROUP_DB`](sig/GROUP_DB.md).
- \*\*Free, FP, Braid, Rewriting, Automatic &amp; Semigroups (`H78`\-`H80`, `H82`\-`H84`, `H86`\-`H87`):\*\*
  [`FREE_GROUP`](sig/FREE_GROUP.md), [`FP_GROUP`](sig/FP_GROUP.md), [`TODD_COXETER`](sig/TODD_COXETER.md), [`FP_QUOTIENTS`](sig/FP_QUOTIENTS.md), [`BRAID_GROUP`](sig/BRAID_GROUP.md),
  [`RWS_GROUP`](sig/RWS_GROUP.md), [`RWS_MONOID`](sig/RWS_MONOID.md), [`AUTO_HYP_GROUP`](sig/AUTO_HYP_GROUP.md), [`FP_SEMIGROUP`](sig/FP_SEMIGROUP.md).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ALMOST_SIMPLE`](sig/ALMOST_SIMPLE.md) | Almost simple groups (`H72`): simple group naming, standard generators, and classical maximal subgroup constructors. |
| [`AUTO_GROUP`](sig/AUTO_GROUP.md) | Automorphism groups (`H74`) for finite permutation, soluble PC, and abelian groups via Cannon-Holt radical lifting. |
| [`AUTO_HYP_GROUP`](sig/AUTO_HYP_GROUP.md) | Automatic and hyperbolic groups (`H84`): word-difference automata, growth series, and small-cancellation `C'(1/6)` hyperbolicity. |
| [`BLACK_BOX_GROUP`](sig/BLACK_BOX_GROUP.md) | Black-box groups (`H71`) and immutable Product Replacement (`RandomProcess`) with optional straight-line program ([`SLP_GROUP.slp`](sig/SLP_GROUP.md#type-slp)) witness tracking. |
| [`BRAID_GROUP`](sig/BRAID_GROUP.md) | Artin braid groups `B_n` (`H82`) with Artin and BKL Garside normal forms, ultra-summit conjugacy, and Burau / Lawrence-Krammer representations. |
| [`BSGS`](sig/BSGS.md) | Base and Strong Generating Set (BSGS) engine (`H65`) for finite right-action permutation groups on `{1, ..., n}`. |
| [`COMP_TREE`](sig/COMP_TREE.md) | Aschbacher C1-C8 reductions, constructive classical recognition, and immutable Composition Trees (`H67`) over finite fields. |
| [`FP_GROUP`](sig/FP_GROUP.md) | Finitely presented groups (`H79`\-`H80`): presentations `<X \| R>`, Tietze simplification, Reidemeister-Schreier rewriting, and abelianization. |
| [`FP_QUOTIENTS`](sig/FP_QUOTIENTS.md) | Quotient engines for finitely presented groups (`H80`): abelian, `p`, nilpotent, soluble, finite-target, and simple quotients. |
| [`FP_SEMIGROUP`](sig/FP_SEMIGROUP.md) | Finitely presented semigroups and monoids (`H86`), transformation representations, and Green's `L`, `R`, `H`, `D`, `J` relations. |
| [`FREE_GROUP`](sig/FREE_GROUP.md) | Free groups (`H78`) with reduced words, cyclically reduced conjugacy, Nielsen reduction, and Stallings graph foldings. |
| [`GPC_GROUP`](sig/GPC_GROUP.md) | Infinite and finite polycyclic groups (`H81`) given by consistent polycyclic presentations with arbitrary finite or infinite cyclic relative orders. |
| [`GROUP_BUDGET`](sig/GROUP_BUDGET.md) | Resource budgets for group-theoretic algorithms paired with `MathBudget.t`. |
| [`GROUP_COHOM`](sig/GROUP_COHOM.md) | Group cohomology and extensions (`H75`) over finite fields, `Z`, and `Z/mZ` via Holt's cohomology module. |
| [`GROUP_DB`](sig/GROUP_DB.md) | Built-in group databases and pure external-table hooks (`H73`) for Small, Transitive, Primitive, Perfect, and Atlas Simple groups with zero file I/O. |
| [`GROUP_OPS`](sig/GROUP_OPS.md) | Generic right-action group operations over `RingCtx.group_ctx` (`H64`) and general homomorphism bridges for `AbelianGroup` (`H77`). |
| [`MAT_GROUP`](sig/MAT_GROUP.md) | Matrix groups over arbitrary rings (`H66`) following Rune's global Magma/GAP row-vector right-action convention (`v \|-> v * g`, 0-based matrix indexing). |
| [`MAT_GROUP_FF`](sig/MAT_GROUP_FF.md) | Matrix groups over finite fields (`H67`) backed by immutable Aschbacher Composition Trees ([`COMP_TREE.node`](sig/COMP_TREE.md#type-node)) and `LMG*` structural algorithms. |
| [`MAT_GROUP_INF`](sig/MAT_GROUP_INF.md) | Matrix groups over infinite fields (`H68`): congruence homomorphisms, finiteness decision, and Polenta solubility/nilpotency algorithms. |
| [`MAT_GROUP_QZ`](sig/MAT_GROUP_QZ.md) | Matrix groups over `Q` and `Z` (`H69`): invariant Gram forms, Bravais groups, and `GL(n, Z)` / `GL(n, Q)` conjugacy and normalizers. |
| [`PC_COLLECTOR`](sig/PC_COLLECTOR.md) | Collection-From-The-Left (CFTL) collector and consistency verifier for finite power-conjugate presentations (`H70`). |
| [`PC_GROUP`](sig/PC_GROUP.md) | Finite soluble groups represented by consistent power-conjugate (PC) presentations (`H70`), IGS, special ag-systems, and p-group generation. |
| [`PERM_BACKTRACK`](sig/PERM_BACKTRACK.md) | Leon partition-refinement backtrack search (`H65`) for permutation groups: stabilizers, centralizers, normalizers, conjugacy, and Sylow subgroups. |
| [`PERM_GROUP`](sig/PERM_GROUP.md) | Finite right-action permutation groups (`H65`) with immutable BSGS handles, orbits, Atkinson block systems, actions, and constructors. |
| [`PERM_SUBGROUPS`](sig/PERM_SUBGROUPS.md) | Structural series, radical, socle, conjugacy classes, normal/maximal subgroups, and subgroup lattices for permutation groups (`H65`). |
| [`RWS_GROUP`](sig/RWS_GROUP.md) | Groups defined by dedicated KBMAG free-monoid string rewrite systems (`H83`) with trie reduction and bounded Knuth-Bendix completion. |
| [`RWS_MONOID`](sig/RWS_MONOID.md) | Monoids defined by dedicated KBMAG free-monoid string rewrite systems (`H87`) with trie reduction and bounded Knuth-Bendix completion. |
| [`SLP_GROUP`](sig/SLP_GROUP.md) | Straight-line program (SLP) groups (`H85`) representing group elements as immutable DAGs of products, inverses, powers, conjugates, and commutators. |
| [`SPIN_BASIS`](sig/SPIN_BASIS.md) | Minimal finite-field row-module spin and Norton irreducibility core over `RingCtx.field_ctx`, `RingCtx.finite_field_ctx`, and `MatCtx.mat`. |
| [`TODD_COXETER`](sig/TODD_COXETER.md) | Havas/ACE-style Todd-Coxeter coset enumeration (`H80`) and Sims' Low-Index Subgroups backtrack enumeration. |

---

<sub>Generated by runedoc; do not edit.</sub>
