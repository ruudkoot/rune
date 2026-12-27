(* RationalSimplex: exact Simplex linear constraint solver over rationals.

   Uses arbitrary-precision exact rational arithmetic with zero rounding error.

   Implements: SIMPLEX where type F.num = Rational.t *)
structure RationalSimplex :> SIMPLEX where type F.num = Rational.t =
  SimplexFn (
    struct
      type num = Rational.t
      val zero = Rational.zero
      val one = Rational.one
      val add = Rational.+
      val sub = Rational.-
      val mul = Rational.*
      val op div = Rational./
      val neg = Rational.~
      val abs = Rational.abs
      val compare = Rational.compare
      fun isFinite (_ : Rational.t) : bool = true
      val isZero = Rational.isZero
      val isInt = Rational.isInt
      val floor = Rational.floor
      val ceil = Rational.ceil
    end)
