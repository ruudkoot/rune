(* Piecewise cubic, monotone Fritsch-Carlson PCHIP, and Akima splines with
   first and second derivatives.

   Area: Mathematics, time, and finance *)
signature SPLINE =
sig
  (* A fitted one-dimensional piecewise cubic spline interpolant. *)
  type t

  (* Spline boundary condition and slope-estimation strategy. *)
  datatype kind =
      NaturalCubic                 (* Natural cubic spline with zero second derivatives at both endpoints. *)
    | ClampedCubic of real * real  (* Clamped cubic spline with prescribed endpoint slopes `(dy0, dyn)`. *)
    | NotAKnotCubic                (* Not-a-knot cubic spline with continuous third derivatives at the first and last interior knots. *)
    | MonotonePchip                (* Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant with zero overshoot. *)
    | Akima                        (* Akima local-slope piecewise cubic interpolant resistant to isolated outliers. *)

  (* Raised when knot data or sampling counts are invalid. *)
  exception SplineError of string

  (* `fit kind (xs, ys)` fits a piecewise cubic spline of type `kind` through strictly increasing knots `xs` and values `ys`.

     Raises: `SplineError` if `xs` and `ys` have unequal length, fewer than 2 knots, non-finite values, or non-strictly-increasing `xs`.

     Example: `Real.abs (eval (fit NaturalCubic (Vector.fromList [0.0, 1.0, 2.0], Vector.fromList [0.0, 1.0, 4.0]), 1.0) - 1.0) < 1.0e~14` *)
  val fit : kind -> real vector * real vector -> t

  (* `domain s` returns the endpoint knot interval `(xMin, xMax)` of `s`. *)
  val domain : t -> real * real

  (* `eval (s, x)` evaluates the spline `s` at `x` (extrapolating smoothly using the boundary cubic outside `domain s`). *)
  val eval : t * real -> real

  (* `deriv (s, x)` evaluates the exact first derivative `s'(x)` of `s` at `x`. *)
  val deriv : t * real -> real

  (* `secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` of `s` at `x`. *)
  val secondDeriv : t * real -> real

  (* `sample (s, n)` evaluates `s` at `n` evenly spaced points across `domain s` (inclusive of both endpoints when `n >= 2`).

     Raises: `SplineError` if `n < 1`. *)
  val sample : t * int -> (real * real) vector
end
