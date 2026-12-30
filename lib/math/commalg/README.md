# Commutative Algebra

<!-- Area: Mathematics -->

High-performance Groebner engines, polynomial ideal theory, local polynomial
rings, affine algebras, graded polynomial modules, finite and reductive
invariant theory, and differential rings and operators in pure Standard ML '97.

## Modules

- `COMM_ALG_BUDGET`: Resource ceilings pairing `MathBudget.t` with sparse
  Macaulay matrix and Groebner limits.
- `F4`: Faugere's F4 Groebner basis algorithm over `SparseExactCore` CSR
  Macaulay matrices with verified multi-prime modular `Q` reconstruction.
- `FGLM`: Exact `O(n D^3)` linear-algebra order conversion for
  zero-dimensional ideals.
- `GB_WALK`: Collart-Kalkbrener-Mall straight-line, perturbed, and fractal
  Groebner walks for positive-dimensional ideals.
- `HILBERT_GB`: Traverso's Hilbert-driven Groebner basis engine paired with
  Bayer-Stillman monomial-ideal Hilbert series computation.
- `POLY_IDEAL`: Ideal algebra (intersection, colon, saturation, elimination),
  Hilbert series and polynomials, Krull dimension, radical, GTZ and
  Shimoyama-Yokoyama primary decomposition, triangular decomposition,
  zero-dimensional varieties, and de Jong normalization.
- `LOCAL_POLY`: Localizations `K[x_1, ..., x_n]_{<x_1, ..., x_n>}`, Mora
  tangent-cone standard bases, local dimension and multiplicity, tangent cones,
  and Milnor and Tjurina numbers.
- `AFFINE_ALG`: Affine quotient algebras `K[x]/I`, Logar / Greuel-Pfister
  Noether normalization, finite-dimensional multiplication matrices, `RingCtx`
  and `AlgebraCtx` adapters, and `MathMap.hom` homomorphisms.
- `P_MODULE`: Graded and free `P`-modules with TOP/POT orders, Schreyer
  syzygies, La Scala-Stillman minimal free resolutions, graded Betti tables,
  Castelnuovo-Mumford regularity, projective dimension, depth, `Hom`, `Ext`,
  `Tor`, annihilators, and Fitting ideals.
- `INVAR_RING`: Finite matrix/permutation/`RingCtx.group_ctx` and reductive
  torus/`SL_n` invariant theory (Molien series, Reynolds operator, Kemper
  non-modular and modular primary/secondary invariants, Hironaka
  decompositions, fundamental invariants, and Derksen's algorithm), decoupled
  from `lib/math/group`.
- `DIFF_RING`: Differential fields `(K(t), delta)`, non-commutative Ore
  differential operator rings `K[D]` (left/right division, GCRD/GCLD,
  LCLM/LCRM, adjoint, symmetric and exterior powers), rational/exponential
  solutions, van Hoeij and Beke factorization, and formal local Frobenius
  solutions.
