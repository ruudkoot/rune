(* Core SML '97 algebraic signature hierarchy and canonical static ring/field
   instantiations (`IntRing`, `RatField`, `Gf2Field`, `MathPrimeFieldFn`).

   Area: Mathematics, time, and finance

   Equivalents: SageMath `Rings`, `Fields`, `EuclideanDomains`; FLINT `gr.h`;
   Axiom/FriCAS `Ring`, `EuclideanDomain`, `Field`. *)

(* Types equipped with mathematical equality, total ordering, and ASCII formatting.

   Area: Mathematics, time, and finance *)
signature EQ_TYPE =
sig
  (* Underlying value type. *)
  type t

  (* `equal (a, b)` tests exact mathematical equality of `a` and `b`. *)
  val equal : t * t -> bool

  (* `compare (a, b)` gives a deterministic total order compatible with `equal`. *)
  val compare : t * t -> order

  (* `toString a` renders `a` in canonical ASCII notation. *)
  val toString : t -> string
end

(* Associative unital monoid.

   Area: Mathematics, time, and finance *)
signature MONOID =
sig
  include EQ_TYPE

  (* Identity element of the monoid. *)
  val identity : t

  (* `combine (a, b)` computes the monoid product of `a` and `b`. *)
  val combine : t * t -> t

  (* `pow (a, n)` computes the `n`-th monoid power of `a` for `n >= 0`.

     Raises: `MathError.Error` if `n < 0`. *)
  val pow : t * IntInf.int -> t
end

(* Group with exact inverses.

   Area: Mathematics, time, and finance *)
signature GROUP =
sig
  include MONOID

  (* `inv a` returns the two-sided inverse of `a`. *)
  val inv : t -> t

  (* `powSigned (a, n)` computes `a^n` for any integer `n` (including `n < 0`). *)
  val powSigned : t * IntInf.int -> t
end

(* Unital semiring.

   Area: Mathematics, time, and finance *)
signature SEMI_RING =
sig
  include EQ_TYPE

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `isZero a` returns `true` iff `equal (a, zero)`. *)
  val isZero : t -> bool

  (* `isOne a` returns `true` iff `equal (a, one)`. *)
  val isOne : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` for non-negative `n`.

     Raises: `MathError.Error` if `n < 0`. *)
  val pow : t * IntInf.int -> t
end

(* Unital associative ring (not necessarily commutative).

   Area: Mathematics, time, and finance *)
signature RING =
sig
  include SEMI_RING

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `fromInt n` embeds integer `n` into the ring via the canonical homomorphism `Z -> R`. *)
  val fromInt : IntInf.int -> t

  (* Characteristic of the ring (`0` for characteristic zero). *)
  val characteristic : IntInf.int

  (* `invOpt a` returns `SOME (a^-1)` if `a` is a unit, or `NONE` otherwise. *)
  val invOpt : t -> t option
end

(* Commutative unital ring.

   Area: Mathematics, time, and finance *)
signature COMM_RING =
sig
  include RING
end

(* Commutative integral domain (no nonzero zero-divisors) with exact divisibility.

   Area: Mathematics, time, and finance *)
signature INTEGRAL_DOMAIN =
sig
  include COMM_RING

  (* `exactDiv (a, b)` returns `SOME q` with `a = q * b`, or `NONE` if `b` does not divide `a`. *)
  val exactDiv : t * t -> t option

  (* `unitNormal a` splits `a = u * c` into unit `u` and canonical associate `c` (with `c = 0` iff `a = 0`). *)
  val unitNormal : t -> {unitPart : t, canonical : t}
end

(* Euclidean domain with division with remainder and extended GCD.

   Area: Mathematics, time, and finance *)
signature EUCLIDEAN_DOMAIN =
sig
  include INTEGRAL_DOMAIN

  (* `divRem (a, b)` returns `(q, r)` satisfying `a = q * b + r` with `r = 0` or smaller Euclidean norm.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divRem : t * t -> t * t

  (* `gcd (a, b)` returns the canonical greatest common divisor of `a` and `b`. *)
  val gcd : t * t -> t

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}

  (* `lcm (a, b)` returns the canonical least common multiple of `a` and `b`. *)
  val lcm : t * t -> t
end

(* Exact field with total multiplicative inversion on nonzero elements.

   Area: Mathematics, time, and finance

   Equivalents: `lib/logic` `COEFF_FIELD`; SageMath `Field`; FLINT `gr_ctx`. *)
signature FIELD =
sig
  include EUCLIDEAN_DOMAIN

  (* `inv a` returns `a^-1`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : t -> t

  (* `divF (a, b)` returns `a * inv b`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : t * t -> t

  (* `fromRational r` embeds exact rational `r` when denominator is invertible in the field.

     Raises: `MathError.Error` with `DivByZero` if the denominator vanishes in this characteristic. *)
  val fromRational : Rational.t -> t
end

(* Totally ordered field (`Q`, real algebraic subfields).

   Area: Mathematics, time, and finance *)
signature ORDERED_FIELD =
sig
  include FIELD

  (* `sign a` returns `~1`, `0`, or `1`. *)
  val sign : t -> int

  (* `abs a` returns `|a|`. *)
  val abs : t -> t
end

(* Static finite field `F_q`.

   Area: Mathematics, time, and finance *)
signature FINITE_FIELD =
sig
  include FIELD

  (* Prime characteristic `p` of the field. *)
  val prime : IntInf.int

  (* Extension degree `n = [F_q : F_p]`. *)
  val degree : int

  (* Cardinality `q = p^n`. *)
  val order : IntInf.int

  (* Multiplicative generator of `F_q^*`. *)
  val primRoot : t

  (* `frobenius (a, k)` computes `a^(p^k)` efficiently. *)
  val frobenius : t * int -> t
end

(* Discrete valuation field (such as `Q_p` or Laurent series `K((x))`).

   Area: Mathematics, time, and finance *)
signature VALUED_FIELD =
sig
  include FIELD

  (* `valuation a` returns `SOME v` for nonzero `a` and `NONE` for `0` (`+oo`). *)
  val valuation : t -> int option

  (* `precision a` returns the relative precision (in digits/terms) of `a`, or `NONE` if exact. *)
  val precision : t -> int option
end

(* Canonical static ring and field structures shared by `lib/math/*` and `lib/logic`.

   Area: Mathematics, time, and finance *)
signature MATH_ALG =
sig
  (* Arbitrary-precision integer Euclidean domain `Z` over `IntInf.int`. *)
  structure IntRing : EUCLIDEAN_DOMAIN where type t = IntInf.int

  (* Exact arbitrary-precision rational ordered field `Q` over `Rational.t`. *)
  structure RatField : ORDERED_FIELD where type t = Rational.t

  (* Two-element finite field `F_2`. *)
  structure Gf2Field : FINITE_FIELD where type t = bool
end
