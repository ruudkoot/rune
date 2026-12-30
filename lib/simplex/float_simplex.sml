(* FloatSimplex: Simplex linear constraint solver over IEEE-754 `real` with
   tolerance `1e~9`.

   Treats values within `1e~9` of zero as zero and values within `1e~9` of an
   integer as integral, keeping `isInt`, `floor`, and `ceil` mutually
   consistent for branch-and-bound.

   Implements: SIMPLEX where type F.num = real *)
structure FloatSimplex :> SIMPLEX where type F.num = real =
  SimplexFn (
    struct
      type num = real
      val eps : real = 1.0E~9
      val relEps : real = 1.0E~12
      val zero : real = 0.0
      val one : real = 1.0
      val add : real * real -> real = Real.+
      val sub : real * real -> real = Real.-
      val mul : real * real -> real = Real.*
      val op div : real * real -> real = Real./
      val neg : real -> real = Real.~
      val abs : real -> real = Real.abs
      val isFinite : real -> bool = Real.isFinite
      fun isZero (x : real) : bool = Real.isFinite x andalso Real.<= (Real.abs x, eps)
      fun compare (x : real, y : real) : order =
        if not (Real.isFinite x) orelse not (Real.isFinite y) then raise Domain
        else
          let
            val d = Real.- (x, y)
            val scale = Real.max (Real.abs x, Real.abs y)
            val tol = Real.max (eps, Real.* (relEps, scale))
          in
            if Real.<= (Real.abs d, tol) then EQUAL
            else if Real.< (d, 0.0) then LESS
            else GREATER
          end
      fun isInt (x : real) : bool =
        Real.isFinite x andalso Real.<= (Real.abs (Real.- (x, Real.realRound x)), eps)
      fun floor (x : real) : IntInf.int =
        if not (Real.isFinite x) then raise Domain
        else if isInt x then Real.toLargeInt IEEEReal.TO_NEAREST x
        else Real.toLargeInt IEEEReal.TO_NEGINF x
      fun ceil (x : real) : IntInf.int =
        if not (Real.isFinite x) then raise Domain
        else if isInt x then Real.toLargeInt IEEEReal.TO_NEAREST x
        else Real.toLargeInt IEEEReal.TO_POSINF x
    end)
