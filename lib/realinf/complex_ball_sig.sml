(* Rigorous complex rectangular ball arithmetic `re + i * im`, modeled on
   Fredrik Johansson's Arb (`acb_t`).

   Every complex ball denotes the closed Cartesian rectangle
   `{x + i*y : x in re, y in im}` and preserves strict mathematical containment.

   Area: Mathematics, time, and finance *)
signature COMPLEX_BALL =
sig
  (* ---- Types ---- *)

  (* Certified complex rectangular enclosure `re + i * im`. *)
  type t

  (* ---- Constants and constructors ---- *)

  (* Exact complex zero `0 + 0i`. *)
  val zero : t

  (* Exact complex one `1 + 0i`. *)
  val one : t

  (* Exact imaginary unit `0 + 1i`. *)
  val i : t

  (* Indeterminate complex ball containing all complex values. *)
  val indeterminate : t

  (* `rect (re, im)` constructs the complex ball `re + i * im`.

     Example: `isZero (rect (RealBall.zero, RealBall.zero))` *)
  val rect : RealBall.t * RealBall.t -> t

  (* `fromRealBall x` embeds real ball `x` as `x + 0i`. *)
  val fromRealBall : RealBall.t -> t

  (* `fromInt n` constructs the exact complex integer `n + 0i`. *)
  val fromInt : int -> t

  (* `fromIntInf n` constructs the exact complex integer `n + 0i`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromRational prec q` constructs a certified complex ball enclosing real rational `q`. *)
  val fromRational : int -> Rational.t -> t

  (* `fromRationalPair prec (re, im)` constructs a certified complex ball enclosing `re + i * im`. *)
  val fromRationalPair : int -> Rational.t * Rational.t -> t

  (* `fromString prec s` parses `"a"`, `"bi"`, `"b*i"`, `"a + bi"`, or parenthesized/bracketed ball forms into a complex ball. *)
  val fromString : int -> string -> t option

  (* ---- Projections and predicates ---- *)

  (* `re z` returns the real component ball of `z`. *)
  val re : t -> RealBall.t

  (* `im z` returns the imaginary component ball of `z`. *)
  val im : t -> RealBall.t

  (* `conj z` returns the exact complex conjugate `re z - i * im z`. *)
  val conj : t -> t

  (* `neg z` returns the exact additive inverse `-z`. *)
  val neg : t -> t

  (* `isExact z` returns `true` iff both `re z` and `im z` are exact. *)
  val isExact : t -> bool

  (* `isFinite z` returns `true` iff both `re z` and `im z` are finite. *)
  val isFinite : t -> bool

  (* `isReal z` returns `true` iff `im z` is exact zero. *)
  val isReal : t -> bool

  (* `isZero z` returns `true` iff both `re z` and `im z` are exact zero. *)
  val isZero : t -> bool

  (* `containsZero z` returns `true` iff `0` belongs to both `re z` and `im z`. *)
  val containsZero : t -> bool

  (* `contains (outer, inner)` returns `true` iff `inner` is a subset of `outer`. *)
  val contains : t * t -> bool

  (* `overlaps (z, w)` returns `true` iff `z` and `w` share at least one complex point. *)
  val overlaps : t * t -> bool

  (* `relAccuracyBits z` returns certified relative accuracy bits of `z` against `|z|`. *)
  val relAccuracyBits : t -> int

  (* `trim z` trims insignificant trailing midpoint bits of both components while preserving containment. *)
  val trim : t -> t

  (* `addError (z, err)` widens both `re z` and `im z` radii upward by `err`. *)
  val addError : t * Mag.t -> t

  (* `addError2Exp (z, e)` widens both `re z` and `im z` radii upward by `2^e`. *)
  val addError2Exp : t * IntInf.int -> t

  (* ---- Certified three-valued predicates ---- *)

  (* `eq (z, w)` returns `SurelyTrue` iff both are exact and equal, `SurelyFalse` if disjoint, else `Unknown`. *)
  val eq : t * t -> RealBall.tri

  (* `ne (z, w)` returns `SurelyTrue` if disjoint, `SurelyFalse` if both exact and equal, else `Unknown`. *)
  val ne : t * t -> RealBall.tri

  (* `provablyNe (z, w)` returns `true` iff `z` and `w` are provably distinct. *)
  val provablyNe : t * t -> bool

  (* ---- Certified arithmetic ---- *)

  (* `add prec (z, w)` computes a certified enclosure of `z + w` at `prec` bits. *)
  val add : int -> t * t -> t

  (* `sub prec (z, w)` computes a certified enclosure of `z - w` at `prec` bits. *)
  val sub : int -> t * t -> t

  (* `mul prec (z, w)` computes a certified enclosure of `z * w` at `prec` bits. *)
  val mul : int -> t * t -> t

  (* `divide prec (z, w)` computes an overflow-safe certified enclosure of `z / w` (`indeterminate` if `0 in w`). *)
  val divide : int -> t * t -> t

  (* `inv prec z` computes a certified enclosure of `1 / z` (`indeterminate` if `0 in z`). *)
  val inv : int -> t -> t

  (* `sqr prec z` computes a certified enclosure of `z^2`. *)
  val sqr : int -> t -> t

  (* `mulI z` returns the exact product `i * z = (-im z) + i * (re z)`. *)
  val mulI : t -> t

  (* `divI z` returns the exact quotient `z / i = (im z) - i * (re z)`. *)
  val divI : t -> t

  (* `scale prec (s, z)` multiplies both components of `z` by real ball `s`. *)
  val scale : int -> RealBall.t * t -> t

  (* `mul2Exp (z, e)` scales both components of `z` exactly by `2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `powInt prec (z, n)` computes a certified enclosure of `z^n` for any integer `n`. *)
  val powInt : int -> t * IntInf.int -> t

  (* `abs prec z` computes an overflow-safe certified enclosure of `|z| = sqrt (re^2 + im^2)`. *)
  val abs : int -> t -> RealBall.t

  (* `absSq prec z` computes a certified enclosure of `|z|^2 = re^2 + im^2`. *)
  val absSq : int -> t -> RealBall.t

  (* `arg prec z` computes the principal argument in `(-pi, pi]`, widening across the cut `(-inf, 0]`. *)
  val arg : int -> t -> RealBall.t

  (* `sqrt prec z` computes the principal complex square root (`Re >= 0`, cut on `(-inf, 0)`). *)
  val sqrt : int -> t -> t

  (* `rsqrt prec z` computes the principal reciprocal square root `1 / sqrt z`. *)
  val rsqrt : int -> t -> t

  (* `union prec (z, w)` returns the tightest rectangular complex ball enclosing both `z` and `w`. *)
  val union : int -> t * t -> t

  (* `intersect prec (z, w)` returns `SOME b` enclosing `z cap w` if they overlap, else `NONE`. *)
  val intersect : int -> t * t -> t option

  (* ---- Formatting and adaptive refinement ---- *)

  (* `toString {digits, mode} z` formats `z` using `mode` with up to `digits` decimal digits per part. *)
  val toString : {digits : int, mode : RealBall.fmt_mode} -> t -> string

  (* `toBallString (digits, z)` formats `z` in rectangular midpoint-radius notation. *)
  val toBallString : int * t -> string

  (* `pretty (digits, z)` builds a `Compiler.pretty` document for REPL display of `z`. *)
  val pretty : int * t -> Compiler.pretty

  (* `refine {initPrec, maxPrec} f ok` doubles precision from `initPrec` up to `maxPrec` until `ok (f p)` holds. *)
  val refine : {initPrec : int, maxPrec : int} -> (int -> t) -> (t -> bool) -> t option
end
