(* Compensated and exact-rounding extended-precision summation and inner products.

   Implements Ogita-Rump-Oishi (2005) K-fold error-free transformations
   (`TwoSum`, `TwoProd` via Dekker splitting) and Shewchuk adaptive exact
   accumulation over unboxed `RealVector.vector` and `Complex.t vector` with
   zero `lib/tensor` or `lib/math/realinf` dependencies.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X03` (`x03aa`, `x03ab`); XBLAS `BLAS_ddot_x`;
   Python `math.fsum` / `math.sumprod`. *)
signature DOT_ACC =
sig
  (* ---- Error-free scalar building blocks ---- *)

  (* `twoSum (a, b)` returns `(s, e)` with `s = fl(a + b)` and exact error `a + b = s + e`. *)
  val twoSum : real * real -> real * real

  (* `twoProd (a, b)` returns `(p, e)` with `p = fl(a * b)` and exact error `a * b = p + e` via Dekker splitting. *)
  val twoProd : real * real -> real * real

  (* ---- Real summation and inner products (`X03`) ---- *)

  (* `sum2 xs` computes the sum of `xs` with double-double (2-fold) error compensation.

     Equivalents: Ogita-Rump-Oishi `Sum2`. *)
  val sum2 : RealVector.vector -> real

  (* `sumK (k, xs)` computes the sum of `xs` with `k`-fold error compensation (`k >= 1`).

     Raises: `MathError.Error` with `MathError.Domain` if `k < 1`.

     Equivalents: Ogita-Rump-Oishi `SumK`. *)
  val sumK : int * RealVector.vector -> real

  (* `sumExact xs` computes the correctly rounded sum of all finite elements of `xs` via Shewchuk expansion arithmetic.

     Equivalents: Python `math.fsum`; Shewchuk (1997) `Grow-Expansion`. *)
  val sumExact : RealVector.vector -> real

  (* `dot2 (xs, ys)` computes `sum_i xs[i] * ys[i]` with double-double (2-fold) error compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod`); Ogita-Rump-Oishi `Dot2`. *)
  val dot2 : RealVector.vector * RealVector.vector -> real

  (* `dotAdd2 (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` with 2-fold error compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if `xs` and `ys` lengths differ.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod` with initial accumulator). *)
  val dotAdd2 : real * RealVector.vector * RealVector.vector -> real

  (* `dotK (k, xs, ys)` computes `sum_i xs[i] * ys[i]` with `k`-fold error compensation (`k >= 1`).

     Raises: `MathError.Error` with `MathError.Domain` if `k < 1`.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ. *)
  val dotK : int * RealVector.vector * RealVector.vector -> real

  (* `dotExact (xs, ys)` computes the correctly rounded inner product of `xs` and `ys` via Dekker `twoProd` and Shewchuk expansion summation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: Python `math.sumprod`; NAG `x03aa` exact-rounding mode. *)
  val dotExact : RealVector.vector * RealVector.vector -> real

  (* ---- Complex summation and inner products (`X03`) ---- *)

  (* `complexSum2 zs` computes the complex sum of `zs` using 2-fold compensation on real and imaginary parts. *)
  val complexSum2 : Complex.t vector -> Complex.t

  (* `complexDot2 (zs, ws)` computes the unconjugated complex inner product `sum_i zs[i] * ws[i]` with 2-fold compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: NAG `x03ab` (`nag_complex_inner_prod`). *)
  val complexDot2 : Complex.t vector * Complex.t vector -> Complex.t

  (* `complexDotConj2 (zs, ws)` computes the Hermitian inner product `sum_i conj(zs[i]) * ws[i]` with 2-fold compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ. *)
  val complexDotConj2 : Complex.t vector * Complex.t vector -> Complex.t

  (* `complexDotExact (zs, ws)` computes the correctly rounded unconjugated complex inner product of `zs` and `ws`.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: NAG `x03ab` exact-rounding mode. *)
  val complexDotExact : Complex.t vector * Complex.t vector -> Complex.t
end
