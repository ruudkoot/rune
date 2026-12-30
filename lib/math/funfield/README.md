# Function Fields

<!-- Area: Mathematics -->

Rational and algebraic function fields `K(t_1, ..., t_n)` and `F = K(x)[y]/(f)`
over finite fields, rationals, and general exact fields, including finite and
infinite maximal orders, places, divisors, differentials, Riemann-Roch spaces,
class groups, class field theory, Witt vectors, and Drinfeld modules.

## Modules

- `FUNFIELD_BUDGET` (`FunFieldBudget`): Explicit resource ceilings pairing
  `MathBudget.t` with extension-degree, order-enlargement, place-enumeration,
  local-series, Riemann-Roch, class-group, and Witt-vector bounds.
- `RAT_FUN_FIELD` (`RatFunField`, Magma `H45`): Univariate `K(t)` and
  multivariate `K(t_1, ..., t_n)` rational function fields in canonical reduced
  form, partial fraction decomposition, and `PGL_2(K)` rational automorphisms.
- `ALG_FUN_FIELD` (`AlgFunField`, Magma `H46`): Algebraic function fields
  `F = K(x)[y]/(f(x, y))` and towers `F/E/K(x)` over finite fields, `Q`, and
  arbitrary `RingCtx.field_ctx`, with norm, trace, minimal polynomials, exact
  constant fields, genus, and `RingCtx.field_ctx` adapters.
- `FUN_ORDER` (`FunOrder`, Magma `H46`): Finite and infinite equation orders
  and maximal orders via Round-2 / Montes over `K[x]` and `K[1/x]`, integral
  bases, discriminants, fractional ideals, prime decomposition, differents, and
  `RingCtx.dedekind_ctx` adapters.
- `PLACES` (`Places`, Magma `H46`): Finite and infinite places, ramification
  and inertia invariants, exact valuations, uniformizers, residue class fields,
  evaluation, local power/Puiseux series embeddings `F -> kappa(P)((t))`, and
  degree-`d` place enumeration over finite fields.
- `DIVISOR` (`Divisor`, Magma `H46`): Free abelian divisor group `Div(F)`,
  principal and canonical divisors, differentials `Omega_F`, local residues,
  and the Cartier operator in positive characteristic.
- `RIEMANN_ROCH` (Magma `H46`): Hess's Riemann-Roch algorithm for `L(D)` via
  reduced ideal lattices, index of speciality, gap numbers, Weierstrass places,
  and function field automorphisms.
- `FUN_CLASS_GROUP` (Magma `H46`): Global function field class groups
  `Pic^0(F/F_q)`, `L`-polynomials and zeta functions, principal divisor testing,
  and `S`-unit groups.
- `FUN_CFT` (Magma `H47`): Ray divisor class groups, Artin reciprocity,
  conductors, Kummer and Artin-Schreier extensions, and explicit abelian
  extensions of global function fields.
- `WITT_RING` (Magma `H47`): Finite-length `p`-typical Witt vectors `W_n(R)`,
  Verschiebung, Frobenius, Teichmuller lifts, and Artin-Schreier-Witt cyclic
  `p^n`-extensions.
- `DRINFELD_MOD` (Magma `H47`): Twisted Ore polynomial rings `F{tau}`, rank-1
  Carlitz and Hayes-Drinfeld modules, torsion modules, and explicit narrow ray
  class fields.
