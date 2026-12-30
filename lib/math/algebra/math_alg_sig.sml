(* Core SML '97 algebraic signature hierarchy and canonical static ring/field
   instantiations (`IntRing`, `RatField`, `Gf2Field`, `MathPrimeFieldFn`).

   Extended in Magma Pillar 0 with `UFD`, `PID`, `DEDEKIND_DOMAIN`,
   `LOCAL_RING`, and `NEAR_FIELD` signatures to scale uniformly across PARI,
   Magma, and future SageMath-class libraries.

   Area: Mathematics

   Equivalents: SageMath `Rings`, `Fields`, `EuclideanDomains`, `UniqueFactorizationDomains`;
   FLINT `gr.h`; Magma `Rng`, `RngInt`, `Fld`, `FldFin`, `FldNear`;
   Axiom/FriCAS `Ring`, `UniqueFactorizationDomain`, `PrincipalIdealDomain`, `Field`. *)

(* Types equipped with mathematical equality, total ordering, and ASCII formatting.

   Area: Mathematics *)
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

   Area: Mathematics *)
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

   Area: Mathematics *)
signature GROUP =
sig
  include MONOID

  (* `inv a` returns the two-sided inverse of `a`. *)
  val inv : t -> t

  (* `powSigned (a, n)` computes `a^n` for any integer `n` (including `n < 0`). *)
  val powSigned : t * IntInf.int -> t
end

(* Unital semiring.

   Area: Mathematics *)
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

   Area: Mathematics *)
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

   Area: Mathematics *)
signature COMM_RING =
sig
  include RING
end

(* Commutative integral domain (no nonzero zero-divisors) with exact divisibility.

   Area: Mathematics *)
signature INTEGRAL_DOMAIN =
sig
  include COMM_RING

  (* `exactDiv (a, b)` returns `SOME q` with `a = q * b`, or `NONE` if `b` does not divide `a`. *)
  val exactDiv : t * t -> t option

  (* `unitNormal a` splits `a = u * c` into unit `u` and canonical associate `c` (with `c = 0` iff `a = 0`). *)
  val unitNormal : t -> {unitPart : t, canonical : t}
end

(* Unique factorization domain with GCD, LCM, and irreducible factorization.

   Area: Mathematics

   Equivalents: SageMath `UniqueFactorizationDomains`; Axiom/FriCAS
   `UniqueFactorizationDomain`. *)
signature UFD =
sig
  include INTEGRAL_DOMAIN

  (* `gcd (a, b)` returns the canonical greatest common divisor of `a` and `b`. *)
  val gcd : t * t -> t

  (* `lcm (a, b)` returns the canonical least common multiple of `a` and `b`. *)
  val lcm : t * t -> t

  (* `factor a` factors nonzero `a = unitPart * prod p_i^{e_i}` into canonical irreducibles.

     Raises: `MathError.Error` with `Domain` if `isZero a`. *)
  val factor : t -> {unitPart : t, factors : (t * int) list}
end

(* Principal ideal domain with Bezout extended GCD.

   Area: Mathematics

   Equivalents: SageMath `PrincipalIdealDomains`; Axiom/FriCAS
   `PrincipalIdealDomain`. *)
signature PID =
sig
  include UFD

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}
end

(* Euclidean domain with division with remainder and extended GCD.

   Area: Mathematics *)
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

(* Commutative Dedekind domain with fractional ideal arithmetic and prime factorization.

   Area: Mathematics

   Equivalents: Magma `RngOrd`, `RngFunOrd`; SageMath `DedekindDomains`. *)
signature DEDEKIND_DOMAIN =
sig
  include INTEGRAL_DOMAIN

  (* Fractional ideal type of the Dedekind domain. *)
  type ideal

  (* `idealFromGens gens` constructs the integral ideal generated by `gens`. *)
  val idealFromGens : t list -> ideal

  (* `idealAdd (i, j)` computes the ideal sum `i + j`. *)
  val idealAdd : ideal * ideal -> ideal

  (* `idealMul (i, j)` computes the ideal product `i * j`. *)
  val idealMul : ideal * ideal -> ideal

  (* `idealFactor i` factors nonzero ideal `i` into prime ideals with signed multiplicities. *)
  val idealFactor : ideal -> (ideal * int) list

  (* `isPrincipal i` returns `SOME a` if `i = (a)` is principal, else `NONE`. *)
  val isPrincipal : ideal -> t option
end

(* Local ring with unique maximal ideal and discrete or general valuation test.

   Area: Mathematics

   Equivalents: Magma `RngLoc`, `RngVal`, `RngMPolLoc`. *)
signature LOCAL_RING =
sig
  include COMM_RING

  (* `isUnit a` returns `true` iff `a` lies outside the unique maximal ideal. *)
  val isUnit : t -> bool

  (* `valuation a` returns `SOME v` (`v >= 0`) for nonzero `a` in a DVR, or `NONE` for `0`. *)
  val valuation : t -> int option
end

(* Exact field with total multiplicative inversion on nonzero elements.

   Area: Mathematics

   Equivalents: `lib/logic` `COEFF_FIELD`; SageMath `Field`; FLINT `gr_ctx`;
   Magma `Fld`. *)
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

   Area: Mathematics *)
signature ORDERED_FIELD =
sig
  include FIELD

  (* `sign a` returns `~1`, `0`, or `1`. *)
  val sign : t -> int

  (* `abs a` returns `|a|`. *)
  val abs : t -> t
end

(* Static finite field `F_q`.

   Area: Mathematics *)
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

   Area: Mathematics *)
signature VALUED_FIELD =
sig
  include FIELD

  (* `valuation a` returns `SOME v` for nonzero `a` and `NONE` for `0` (`+oo`). *)
  val valuation : t -> int option

  (* `precision a` returns the relative precision (in digits/terms) of `a`, or `NONE` if exact. *)
  val precision : t -> int option
end

(* Right nearfield: additive group with one-sided right distributivity `(a + b) * c = a * c + b * c` and nonzero multiplicative group.

   Area: Mathematics

   Equivalents: Magma `FldNear`. *)
signature NEAR_FIELD =
sig
  include EQ_TYPE

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `isZero a` returns `true` iff `equal (a, zero)`. *)
  val isZero : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `mul (a, b)` returns the nearfield product `a * b`. *)
  val mul : t * t -> t

  (* `inv a` returns the multiplicative inverse `a^-1` of nonzero `a`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : t -> t
end

(* Canonical static ring and field structures shared by `lib/math/*` and `lib/logic`.

   Area: Mathematics *)
signature MATH_ALG =
sig
  (* Arbitrary-precision integer Euclidean domain `Z` over `IntInf.int`. *)
  structure IntRing : EUCLIDEAN_DOMAIN where type t = IntInf.int

  (* Exact arbitrary-precision rational ordered field `Q` over `Rational.t`. *)
  structure RatField : ORDERED_FIELD where type t = Rational.t

  (* Two-element finite field `F_2`. *)
  structure Gf2Field : FINITE_FIELD where type t = bool
end
