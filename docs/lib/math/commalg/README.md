# Commutative Algebra

High-performance Groebner engines, polynomial ideal theory, local polynomial
rings, affine algebras, graded polynomial modules, finite and reductive
invariant theory, and differential rings and operators in pure Standard ML '97.

\#\# Modules

- [`COMM_ALG_BUDGET`](sig/COMM_ALG_BUDGET.md): Resource ceilings pairing `MathBudget.t` with sparse
  Macaulay matrix and Groebner limits.
- [`F4`](sig/F4.md): Faugere's F4 Groebner basis algorithm over `SparseExactCore` CSR
  Macaulay matrices with verified multi-prime modular `Q` reconstruction.
- [`FGLM`](sig/FGLM.md): Exact `O(n D^3)` linear-algebra order conversion for
  zero-dimensional ideals.
- [`GB_WALK`](sig/GB_WALK.md): Collart-Kalkbrener-Mall straight-line, perturbed, and fractal
  Groebner walks for positive-dimensional ideals.
- [`HILBERT_GB`](sig/HILBERT_GB.md): Traverso's Hilbert-driven Groebner basis engine paired with
  Bayer-Stillman monomial-ideal Hilbert series computation.
- [`POLY_IDEAL`](sig/POLY_IDEAL.md): Ideal algebra (intersection, colon, saturation, elimination),
  Hilbert series and polynomials, Krull dimension, radical, GTZ and
  Shimoyama-Yokoyama primary decomposition, triangular decomposition,
  zero-dimensional varieties, and de Jong normalization.
- [`LOCAL_POLY`](sig/LOCAL_POLY.md): Localizations `K[x_1, ..., x_n]_{<x_1, ..., x_n>}`, Mora
  tangent-cone standard bases, local dimension and multiplicity, tangent cones,
  and Milnor and Tjurina numbers.
- [`AFFINE_ALG`](sig/AFFINE_ALG.md): Affine quotient algebras `K[x]/I`, Logar / Greuel-Pfister
  Noether normalization, finite-dimensional multiplication matrices, `RingCtx`
  and `AlgebraCtx` adapters, and `MathMap.hom` homomorphisms.
- [`P_MODULE`](sig/P_MODULE.md): Graded and free `P`\-modules with TOP/POT orders, Schreyer
  syzygies, La Scala-Stillman minimal free resolutions, graded Betti tables,
  Castelnuovo-Mumford regularity, projective dimension, depth, `Hom`, `Ext`,
  `Tor`, annihilators, and Fitting ideals.
- [`INVAR_RING`](sig/INVAR_RING.md): Finite matrix/permutation/`RingCtx.group_ctx` and reductive
  torus/`SL_n` invariant theory (Molien series, Reynolds operator, Kemper
  non-modular and modular primary/secondary invariants, Hironaka
  decompositions, fundamental invariants, and Derksen's algorithm), decoupled
  from `lib/math/group`.
- [`DIFF_RING`](sig/DIFF_RING.md): Differential fields `(K(t), delta)`, non-commutative Ore
  differential operator rings `K[D]` (left/right division, GCRD/GCLD,
  LCLM/LCRM, adjoint, symmetric and exterior powers), rational/exponential
  solutions, van Hoeij and Beke factorization, and formal local Frobenius
  solutions.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`AFFINE_ALG`](sig/AFFINE_ALG.md) | Affine commutative algebras `A = K[x_1, ..., x_n] / I` over any `RingCtx.field_ctx`, providing canonical normal-form arithmetic, `RingCtx` and `AlgebraCtx` adapters, Logar / Greuel-Pfister Noether normalization, finite-dimensional vector-space bases and multiplication representations, and `MathMap.hom` algebra homomorphisms. |
| [`COMM_ALG_BUDGET`](sig/COMM_ALG_BUDGET.md) | Resource budgets for commutative algebra algorithms (F4, FGLM, Groebner walk, primary decomposition, Mora standard bases, minimal free resolutions, invariant theory, and differential operator factorization), pairing `MathBudget.t` with sparse Macaulay matrix and Groebner ceilings. |
| [`DIFF_RING`](sig/DIFF_RING.md) | Differential fields `(K(t), delta)` and non-commutative Ore / differential operator rings `K[D]`, providing Euclidean left/right division, GCRD/GCLD, LCLM/LCRM, formal adjoints, symmetric and exterior powers, Riccati/rational/ exponential solutions, van Hoeij and Beke operator factorization, and formal Frobenius/local solutions at regular and irregular singular points. |
| [`F4`](sig/F4.md) | Faugere's F4 Groebner basis algorithm over `SparseExactCore` CSR Macaulay matrices, supporting arbitrary `RingCtx.field_ctx`, finite fields `F_q`, and modular CRT-reconstructed `Q` with exact verification. |
| [`FGLM`](sig/FGLM.md) | Faugere-Gianni-Lazard-Mora (FGLM) exact linear-algebra Groebner basis order conversion for zero-dimensional polynomial ideals, converting a `GrevLex` Groebner basis to `Lex` or any target global monomial order in `O(n D^3)`. |
| [`GB_WALK`](sig/GB_WALK.md) | Collart-Kalkbrener-Mall Groebner Walk for converting Groebner bases of arbitrary (including positive-dimensional) polynomial ideals between global monomial orders via straight-line, perturbed, or fractal walks across the Groebner fan. |
| [`HILBERT_GB`](sig/HILBERT_GB.md) | Traverso's Hilbert-driven Groebner basis algorithm using Bayer-Stillman monomial-ideal Hilbert series computation to prune redundant critical pairs whenever the target Hilbert series is known in advance. |
| [`INVAR_RING`](sig/INVAR_RING.md) | Invariant theory of finite matrix groups, finite permutation groups, abstract `RingCtx.group_ctx` representations, and linearly reductive algebraic groups (tori and `SL_n`), decoupled from `lib/math/group`. |
| [`LOCAL_POLY`](sig/LOCAL_POLY.md) | Local polynomial rings `K[x_1, ..., x_n]_{<x_1, ..., x_n>}` with local monomial orders (`NegGrevLex` / `NegLex`), Mora tangent-cone standard bases, local ideal operations, local Krull dimension and multiplicity, tangent cones, and isolated singularity Milnor and Tjurina numbers. |
| [`POLY_IDEAL`](sig/POLY_IDEAL.md) | Polynomial ideal theory over arbitrary `RingCtx.field_ctx` domains: elimination, intersection, colon/quotient, saturation, Bayer-Stillman Hilbert series and Hilbert polynomials, exact Krull dimension and degree, radical, Gianni-Trager-Zacharias (GTZ) and Shimoyama-Yokoyama (SY) primary decomposition, triangular decomposition, zero-dimensional varieties, and de Jong normalization. |
| [`P_MODULE`](sig/P_MODULE.md) | Graded and free modules over multivariate polynomial rings `P = K[x_1, ..., x_n]` with TOP/POT monomial orders, module Groebner bases, Schreyer syzygies, La Scala-Stillman minimal free resolutions, graded Betti tables, regularity, projective dimension, Auslander-Buchsbaum depth, Hilbert series, `Hom`, `Ext`, `Tor`, annihilators, and Fitting ideals. |

---

<sub>Generated by runedoc; do not edit.</sub>
