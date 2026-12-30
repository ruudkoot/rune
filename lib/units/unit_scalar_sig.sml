(* Scalar numeric domain contract for functorized physical quantities.

   Supports IEEE-754 `real`, exact `Rational.t`, and caller-defined numeric
   rings or fields via `QuantityFn`.

   Area: Science and engineering *)
signature UNIT_SCALAR =
sig
  (* Underlying numeric scalar type. *)
  type t

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `fromInt n` embeds integer `n` into `t`. *)
  val fromInt : int -> t

  (* `fromReal x` converts IEEE-754 `real` `x` into `t`. *)
  val fromReal : real -> t

  (* `fromRationalOpt q` embeds exact rational `q` into `t`, returning `NONE` if not representable. *)
  val fromRationalOpt : Rational.t -> t option

  (* `toReal x` projects `x` to IEEE-754 binary64 `real`. *)
  val toReal : t -> real

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `divOp (a, b)` returns `a / b`. *)
  val divOp : t * t -> t

  (* `neg x` returns `-x`. *)
  val neg : t -> t

  (* `abs x` returns `|x|`. *)
  val abs : t -> t

  (* `powInt (x, n)` computes `x^n` for integer `n`. *)
  val powInt : t * int -> t

  (* `powRealOpt (x, p)` computes `x^p` for real exponent `p`, returning `NONE` if unsupported or out of domain. *)
  val powRealOpt : t * real -> t option

  (* `sqrtOpt x` computes `sqrt(x)`, returning `NONE` if exact square root is unavailable or `x < 0`. *)
  val sqrtOpt : t -> t option

  (* `cbrtOpt x` computes the real cube root of `x`, returning `NONE` if unavailable. *)
  val cbrtOpt : t -> t option

  (* `sinOpt x` computes `sin(x)` in radians, returning `NONE` if unsupported on exact domains. *)
  val sinOpt : t -> t option

  (* `cosOpt x` computes `cos(x)` in radians, returning `NONE` if unsupported on exact domains. *)
  val cosOpt : t -> t option

  (* `tanOpt x` computes `tan(x)` in radians, returning `NONE` if unsupported on exact domains. *)
  val tanOpt : t -> t option

  (* `asinOpt x` computes `asin(x)` in radians, returning `NONE` if unsupported or out of `[-1, 1]`. *)
  val asinOpt : t -> t option

  (* `acosOpt x` computes `acos(x)` in radians, returning `NONE` if unsupported or out of `[-1, 1]`. *)
  val acosOpt : t -> t option

  (* `atanOpt x` computes `atan(x)` in radians, returning `NONE` if unsupported. *)
  val atanOpt : t -> t option

  (* `atan2Opt (y, x)` computes `atan2(y, x)` in radians, returning `NONE` if unsupported. *)
  val atan2Opt : t * t -> t option

  (* `expOpt x` computes `exp(x)`, returning `NONE` if unsupported. *)
  val expOpt : t -> t option

  (* `lnOpt x` computes `ln(x)`, returning `NONE` if unsupported or `x <= 0`. *)
  val lnOpt : t -> t option

  (* `log10Opt x` computes `log10(x)`, returning `NONE` if unsupported or `x <= 0`. *)
  val log10Opt : t -> t option

  (* `compare (a, b)` orders `a` and `b`. *)
  val compare : t * t -> order

  (* `isFinite x` returns `true` iff `x` is finite (not `NaN` or infinity). *)
  val isFinite : t -> bool

  (* `toString x` renders `x` in canonical ASCII notation. *)
  val toString : t -> string
end
