(* First-class immutable runtime algebraic domain dictionaries (`RingCtx` v2)
   covering rings, integral domains, UFDs, PIDs, Euclidean domains, Dedekind
   domains, fields, ordered/finite/valued fields, groups, modules, and algebras
   with optional capability probes (`ring_caps`).

   Area: Mathematics

   Equivalents: FLINT `gr_ctx_t`; SageMath `Parent`; Nemo `Ring`; Magma `Rng`,
   `Grp`, `ModRng`, `AlgGen`. *)
signature RING_CTX =
sig
  (* ---- Runtime algebraic domain dictionaries ---- *)

  (* Runtime dictionary for a unital ring (possibly non-commutative). *)
  type 'a ring_ctx = {
    name : string,
    isCommutative : bool,
    characteristic : IntInf.int,
    zero : 'a,
    one : 'a,
    isZero : 'a -> bool,
    equal : 'a * 'a -> bool,
    compare : 'a * 'a -> order,
    toString : 'a -> string,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    mul : 'a * 'a -> 'a,
    fromInt : IntInf.int -> 'a,
    invOpt : 'a -> 'a option
  }

  (* Optional FLINT-style runtime capability probes attached alongside a `ring_ctx`. *)
  type 'a ring_caps = {
    isField : bool,
    isIntegralDomain : bool,
    isUfd : bool,
    isFinite : bool,
    orderOpt : IntInf.int option,
    exactDivOpt : ('a * 'a -> 'a option) option,
    gcdOpt : ('a * 'a -> 'a) option,
    factorOpt : ('a -> {unitPart : 'a, factors : ('a * int) list}) option,
    randomOpt : (Random.gen -> 'a * Random.gen) option
  }

  (* Runtime dictionary for a commutative integral domain. *)
  type 'a integral_domain_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a}
  }

  (* Runtime dictionary for a unique factorization domain. *)
  type 'a ufd_ctx = {
    domain : 'a integral_domain_ctx,
    gcd : 'a * 'a -> 'a,
    lcm : 'a * 'a -> 'a,
    factor : 'a -> {unitPart : 'a, factors : ('a * int) list}
  }

  (* Runtime dictionary for a principal ideal domain. *)
  type 'a pid_ctx = {
    ufd : 'a ufd_ctx,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  (* Runtime dictionary for a Euclidean domain. *)
  type 'a euclidean_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
    divRem : 'a * 'a -> 'a * 'a,
    gcd : 'a * 'a -> 'a,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  (* Runtime dictionary for a Dedekind domain paired with its fractional ideal type `'i`. *)
  type ('a, 'i) dedekind_ctx = {
    domain : 'a integral_domain_ctx,
    idealFromGens : 'a list -> 'i,
    idealAdd : 'i * 'i -> 'i,
    idealMul : 'i * 'i -> 'i,
    idealFactor : 'i -> ('i * int) list,
    isPrincipal : 'i -> 'a option
  }

  (* Runtime dictionary for an exact field. *)
  type 'a field_ctx = {
    ring : 'a ring_ctx,
    inv : 'a -> 'a,
    divF : 'a * 'a -> 'a,
    fromRational : Rational.t -> 'a
  }

  (* Runtime dictionary for a totally ordered exact field. *)
  type 'a ordered_field_ctx = {
    field : 'a field_ctx,
    sign : 'a -> int,
    abs : 'a -> 'a
  }

  (* Runtime dictionary for a finite field `F_{p^n}`. *)
  type 'a finite_field_ctx = {
    field : 'a field_ctx,
    prime : IntInf.int,
    degree : int,
    order : IntInf.int,
    primRoot : 'a,
    frobenius : 'a * int -> 'a
  }

  (* Runtime dictionary for a discrete valuation field (`Q_p`, `K((t))`). *)
  type 'a valued_field_ctx = {
    field : 'a field_ctx,
    valuation : 'a -> int option,
    precision : 'a -> int option
  }

  (* Runtime dictionary for a group (finite or infinite, right-action convention for permutations). *)
  type 'g group_ctx = {
    name : string,
    isAbelian : bool,
    identity : 'g,
    isIdentity : 'g -> bool,
    equal : 'g * 'g -> bool,
    compare : 'g * 'g -> order,
    toString : 'g -> string,
    mul : 'g * 'g -> 'g,
    inv : 'g -> 'g,
    pow : 'g * IntInf.int -> 'g,
    orderOpt : IntInf.int option,
    randomOpt : (Random.gen -> 'g * Random.gen) option
  }

  (* Runtime dictionary for a left/right `R`-module (Magma row-module default: scalar action `scale (r, m)`). *)
  type ('r, 'm) module_ctx = {
    name : string,
    ring : 'r ring_ctx,
    zero : 'm,
    isZero : 'm -> bool,
    equal : 'm * 'm -> bool,
    compare : 'm * 'm -> order,
    toString : 'm -> string,
    add : 'm * 'm -> 'm,
    sub : 'm * 'm -> 'm,
    neg : 'm -> 'm,
    scale : 'r * 'm -> 'm,
    isFree : bool,
    rankOpt : int option
  }

  (* Runtime dictionary for an `R`-algebra (not necessarily associative, commutative, or unital). *)
  type ('r, 'a) algebra_ctx = {
    moduleCtx : ('r, 'a) module_ctx,
    oneOpt : 'a option,
    mul : 'a * 'a -> 'a,
    isAssociative : bool,
    isCommutative : bool,
    dimOpt : int option
  }

  (* ---- Built-in canonical contexts ---- *)

  (* Runtime Euclidean context for `Z = IntInf.int`. *)
  val intEuclideanCtx : IntInf.int euclidean_ctx

  (* Runtime ring context for `Z = IntInf.int`. *)
  val intRingCtx : IntInf.int ring_ctx

  (* Runtime field context for `Q = Rational.t`. *)
  val ratFieldCtx : Rational.t field_ctx

  (* Runtime ordered-field context for `Q = Rational.t`. *)
  val ratOrderedFieldCtx : Rational.t ordered_field_ctx

  (* Runtime finite-field context for `F_2 = bool`. *)
  val gf2FiniteFieldCtx : bool finite_field_ctx

  (* `defaultCaps ctx` builds conservative capability probes directly from `ring_ctx`. *)
  val defaultCaps : 'a ring_ctx -> 'a ring_caps

  (* `fieldCaps ctx` builds capability probes for exact field `ctx`. *)
  val fieldCaps : 'a field_ctx -> 'a ring_caps

  (* `finiteFieldCaps ctx` builds capability probes (including uniform `randomOpt`) for finite field `ctx`. *)
  val finiteFieldCaps : 'a finite_field_ctx -> 'a ring_caps

  (* ---- Generic operations over any context ---- *)

  (* `pow ctx (a, n)` computes `a^n` in `ctx` by binary exponentiation (`n < 0` uses `invOpt`).

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `a` is not a unit. *)
  val pow : 'a ring_ctx -> 'a * IntInf.int -> 'a

  (* `sum ctx xs` sums the elements of `xs` in `ctx`, returning `#zero ctx` for `[]`. *)
  val sum : 'a ring_ctx -> 'a list -> 'a

  (* `prod ctx xs` multiplies the elements of `xs` in `ctx`, returning `#one ctx` for `[]`. *)
  val prod : 'a ring_ctx -> 'a list -> 'a

  (* `lcm ctx (a, b)` computes the canonical least common multiple in `ctx`. *)
  val lcm : 'a euclidean_ctx -> 'a * 'a -> 'a

  (* `euclideanToDomain ctx` views any `euclidean_ctx` as an `integral_domain_ctx`. *)
  val euclideanToDomain : 'a euclidean_ctx -> 'a integral_domain_ctx

  (* `fieldToEuclidean ctx` views any `field_ctx` as a `euclidean_ctx`. *)
  val fieldToEuclidean : 'a field_ctx -> 'a euclidean_ctx

  (* `ringToAlgebra ctx` views commutative ring `ctx` as an algebra over itself. *)
  val ringToAlgebra : 'a ring_ctx -> ('a, 'a) algebra_ctx

  (* `polyQuotientRing ctx (modulus, varName)` builds a ring context for `K[x]/(modulus)` when `K` is a field.

     Raises: `MathError.Error` with `Domain` if `modulus` is constant or empty. *)
  val polyQuotientRing : 'a field_ctx -> 'a vector * string -> 'a vector ring_ctx
end
