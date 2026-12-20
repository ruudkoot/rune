(* Ordered field arithmetic interface required by `SimplexFn`.

   Exact instantiations (such as `RationalSimplex` over exact rationals) perform
   exact zero tests and comparisons, whereas floating-point instantiations
   (such as `FloatSimplex` over `real`) incorporate an epsilon tolerance.

   Area: Logic and solvers *)
signature SIMPLEX_FIELD =
sig
  (* The scalar coefficient type of the linear solver. *)
  type num

  (* The additive identity zero. *)
  val zero : num

  (* The multiplicative identity one. *)
  val one : num

  (* `add (x, y)` is the sum of `x` and `y`. *)
  val add : num * num -> num

  (* `sub (x, y)` is the difference of `x` minus `y`. *)
  val sub : num * num -> num

  (* `mul (x, y)` is the product of `x` and `y`. *)
  val mul : num * num -> num

  (* `x div y` is the quotient of `x` divided by a non-zero `y`. *)
  val div : num * num -> num

  (* `neg x` is the additive inverse of `x`. *)
  val neg : num -> num

  (* `abs x` is the non-negative magnitude of `x`. *)
  val abs : num -> num

  (* `compare (x, y)` orders `x` and `y` in the field's total order. *)
  val compare : num * num -> order

  (* `isFinite x` is `true` when `x` is a finite value (always `true` for exact fields). *)
  val isFinite : num -> bool

  (* `isZero x` is `true` when `x` is zero (exact for rationals, within epsilon for floats). *)
  val isZero : num -> bool

  (* `isInt x` is `true` when `x` represents an integer value. *)
  val isInt : num -> bool

  (* `floor x` is the greatest integer less than or equal to `x`. *)
  val floor : num -> IntInf.int

  (* `ceil x` is the least integer greater than or equal to `x`. *)
  val ceil : num -> IntInf.int
end
