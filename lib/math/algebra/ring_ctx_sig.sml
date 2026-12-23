(* First-class immutable runtime algebraic domain dictionaries (`RingCtx`,
   `EuclideanCtx`, `FieldCtx`, `FiniteFieldCtx`, `ValuedFieldCtx`) enabling
   generic polynomial, matrix, series, algebra, and curve algorithms over both
   static SML rings and runtime-parameterized domains (`Z/nZ`, `F_q`, `Q_p`,
   number fields `K`, relative extensions `L/K`).

   Area: Mathematics, time, and finance

   Equivalents: FLINT `gr_ctx_t`; SageMath `Parent`; Nemo `Ring`. *)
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

  (* Runtime dictionary for a Euclidean domain. *)
  type 'a euclidean_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
    divRem : 'a * 'a -> 'a * 'a,
    gcd : 'a * 'a -> 'a,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  (* Runtime dictionary for an exact field. *)
  type 'a field_ctx = {
    ring : 'a ring_ctx,
    inv : 'a -> 'a,
    divF : 'a * 'a -> 'a,
    fromRational : Rational.t -> 'a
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

  (* ---- Built-in canonical contexts ---- *)

  (* Runtime Euclidean context for `Z = IntInf.int`. *)
  val intEuclideanCtx : IntInf.int euclidean_ctx

  (* Runtime ring context for `Z = IntInf.int`. *)
  val intRingCtx : IntInf.int ring_ctx

  (* Runtime field context for `Q = Rational.t`. *)
  val ratFieldCtx : Rational.t field_ctx

  (* Runtime finite-field context for `F_2 = bool`. *)
  val gf2FiniteFieldCtx : bool finite_field_ctx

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

  (* `fieldToEuclidean ctx` views any `field_ctx` as a `euclidean_ctx`. *)
  val fieldToEuclidean : 'a field_ctx -> 'a euclidean_ctx

  (* `polyQuotientRing ctx (modulus, varName)` builds a ring context for `K[x]/(modulus)` when `K` is a field.

     Raises: `MathError.Error` with `Domain` if `modulus` is constant or empty. *)
  val polyQuotientRing : 'a field_ctx -> 'a vector * string -> 'a vector ring_ctx
end
