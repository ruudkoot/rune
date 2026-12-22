(* Specialized quadratic number field operations: discriminants, fundamental
   units, regulators, class groups via binary quadratic forms, Hilbert class
   fields, and ray class fields of quadratic fields.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `quaddisc`, `quadpoly`, `quadgen`, `quadunit`,
   `quadunitindex`, `quadunitnorm`, `quadregulator`, `quadclassunit`,
   `quadhilbert`, `quadray`. *)
signature QUAD_FIELD =
sig
  (* Quadratic integer `a + b * w` where `w = (D + sqrt(D))/2` (`D = 0, 1 mod 4`). *)
  eqtype quad_elt

  (* Class group and regulator result for a quadratic order of discriminant `D`. *)
  type class_unit = {
    disc : IntInf.int,
    group : AbelianGroup.t,
    gens : Qfb.t list,
    regulator : RealBall.t,
    status : MathError.grh_status
  }

  (* `disc x` returns the fundamental discriminant of `Q(sqrt(x))` for non-square rational `x`.

     Equivalents: PARI/GP `quaddisc`. *)
  val disc : Rational.t -> IntInf.int

  (* `poly d` returns the canonical minimal polynomial `x^2 - (d mod 2)*x + ((d mod 2) - d)/4` of discriminant `d`.

     Equivalents: PARI/GP `quadpoly`. *)
  val poly : IntInf.int -> IntPoly.t

  (* `gen d` returns the quadratic generator `w` of discriminant `d`.

     Equivalents: PARI/GP `quadgen`. *)
  val gen : IntInf.int -> quad_elt

  (* `unit d` returns the fundamental unit `epsilon > 1` of the real quadratic order of discriminant `d > 0`.

     Raises: `MathError.Error` with `Domain` if `d <= 0` or `d` is a square.

     Equivalents: PARI/GP `quadunit`. *)
  val unit : IntInf.int -> quad_elt

  (* `unitIndex d` returns the Hasse unit index `[O_K^* : O_K^+*]` (or `[O^* : O_f^*]`) for discriminant `d`.

     Equivalents: PARI/GP `quadunitindex`. *)
  val unitIndex : IntInf.int -> IntInf.int

  (* `unitNorm d` returns the norm `N(epsilon)` in `{~1, 1}` of the fundamental unit for `d > 0`.

     Equivalents: PARI/GP `quadunitnorm`. *)
  val unitNorm : IntInf.int -> int

  (* `regulator prec d` computes the regulator `ln(epsilon)` of real quadratic discriminant `d > 0` at `prec` bits.

     Equivalents: PARI/GP `quadregulator`. *)
  val regulator : int -> IntInf.int -> RealBall.t

  (* `classUnit prec d` computes the class group, generators, and regulator of discriminant `d` via subexponential McCurley/Buchmann.

     Equivalents: PARI/GP `quadclassunit`. *)
  val classUnit : int -> IntInf.int -> class_unit

  (* `hilbert d` computes a defining polynomial over `Q` of the Hilbert class field of `Q(sqrt(d))`.

     Equivalents: PARI/GP `quadhilbert`. *)
  val hilbert : IntInf.int -> IntPoly.t

  (* `ray (d, conductor)` computes a defining polynomial of the ray class field modulo `conductor` over `Q(sqrt(d))`.

     Equivalents: PARI/GP `quadray`. *)
  val ray : IntInf.int * IntInf.int -> IntPoly.t
end
