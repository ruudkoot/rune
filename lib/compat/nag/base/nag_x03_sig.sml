(* NAG Mark 31.1 Chapter `X03` extended-precision inner products compatibility
   facade.

   Shallow delegation over `DotAcc` exposing canonical NAG `X03` short names,
   long-name aliases, and exact-rounding Shewchuk accumulation modes.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X03` (`x03aa`, `x03ab`); `DotAcc`; Python
   `math.fsum` / `math.sumprod`. *)
signature NAG_X03 =
sig
  (* ---- Real inner products (`x03aa`) ---- *)

  (* `x03aa (xs, ys)` computes the double-double compensated real inner product of `xs` and `ys`.

     Raises: `MathError.Error` if `xs` and `ys` have different lengths.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod`); `DotAcc.dot2`. *)
  val x03aa : RealVector.vector * RealVector.vector -> real

  (* `nag_real_inner_prod (xs, ys)` computes the compensated real inner product of `xs` and `ys` (`x03aa`).

     Raises: `MathError.Error` if `xs` and `ys` have different lengths.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod`). *)
  val nag_real_inner_prod : RealVector.vector * RealVector.vector -> real

  (* `x03aaAdd (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` with 2-fold compensation.

     Raises: `MathError.Error` if `xs` and `ys` have different lengths.

     Equivalents: NAG `x03aa` with initial accumulator; `DotAcc.dotAdd2`. *)
  val x03aaAdd : real * RealVector.vector * RealVector.vector -> real

  (* `nag_real_inner_prod_add (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` (`x03aaAdd`).

     Raises: `MathError.Error` if `xs` and `ys` have different lengths.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod` with initial accumulator). *)
  val nag_real_inner_prod_add : real * RealVector.vector * RealVector.vector -> real

  (* `x03aaExact (xs, ys)` computes the correctly rounded real inner product via exact expansion arithmetic.

     Raises: `MathError.Error` if `xs` and `ys` have different lengths.

     Equivalents: NAG `x03aa` exact mode; `DotAcc.dotExact`; Python `math.sumprod`. *)
  val x03aaExact : RealVector.vector * RealVector.vector -> real

  (* `nag_real_inner_prod_exact (xs, ys)` computes the correctly rounded real inner product (`x03aaExact`).

     Raises: `MathError.Error` if `xs` and `ys` have different lengths.

     Equivalents: NAG `x03aa` exact mode; `DotAcc.dotExact`. *)
  val nag_real_inner_prod_exact : RealVector.vector * RealVector.vector -> real

  (* `x03aaK (k, xs, ys)` computes the `k`-fold compensated real inner product (`k >= 1`).

     Raises: `MathError.Error` if `k < 1` or lengths differ.

     Equivalents: `DotAcc.dotK`. *)
  val x03aaK : int * RealVector.vector * RealVector.vector -> real

  (* `nag_real_sum_exact xs` computes the correctly rounded sum of finite elements in `xs`.

     Equivalents: `DotAcc.sumExact`; Python `math.fsum`. *)
  val nag_real_sum_exact : RealVector.vector -> real

  (* ---- Complex inner products (`x03ab`) ---- *)

  (* `x03ab (zs, ws)` computes the compensated unconjugated complex inner product `sum_i zs[i] * ws[i]`.

     Raises: `MathError.Error` if `zs` and `ws` have different lengths.

     Equivalents: NAG `x03ab` (`nag_complex_inner_prod`); `DotAcc.complexDot2`. *)
  val x03ab : Complex.t vector * Complex.t vector -> Complex.t

  (* `nag_complex_inner_prod (zs, ws)` computes the compensated complex inner product (`x03ab`).

     Raises: `MathError.Error` if `zs` and `ws` have different lengths.

     Equivalents: NAG `x03ab` (`nag_complex_inner_prod`). *)
  val nag_complex_inner_prod : Complex.t vector * Complex.t vector -> Complex.t

  (* `x03abConj (zs, ws)` computes the compensated Hermitian inner product `sum_i conj(zs[i]) * ws[i]`.

     Raises: `MathError.Error` if `zs` and `ws` have different lengths.

     Equivalents: `DotAcc.complexDotConj2`. *)
  val x03abConj : Complex.t vector * Complex.t vector -> Complex.t

  (* `nag_complex_inner_prod_conj (zs, ws)` computes the compensated Hermitian inner product (`x03abConj`).

     Raises: `MathError.Error` if `zs` and `ws` have different lengths.

     Equivalents: `DotAcc.complexDotConj2`. *)
  val nag_complex_inner_prod_conj : Complex.t vector * Complex.t vector -> Complex.t

  (* `x03abExact (zs, ws)` computes the correctly rounded unconjugated complex inner product.

     Raises: `MathError.Error` if `zs` and `ws` have different lengths.

     Equivalents: NAG `x03ab` exact mode; `DotAcc.complexDotExact`. *)
  val x03abExact : Complex.t vector * Complex.t vector -> Complex.t

  (* `nag_complex_inner_prod_exact (zs, ws)` computes the correctly rounded complex inner product (`x03abExact`).

     Raises: `MathError.Error` if `zs` and `ws` have different lengths.

     Equivalents: NAG `x03ab` exact mode; `DotAcc.complexDotExact`. *)
  val nag_complex_inner_prod_exact : Complex.t vector * Complex.t vector -> Complex.t
end
