(* Certified arbitrary-precision ball linear algebra bridge between
   `lib/tensor` and `lib/math/realinf` (`RealBall.t`, `ComplexBall.t`,
   and `BallLinAlg`).

   Area: Numerical computing and statistics

   Equivalents: Arb `arb_mat_t` / `acb_mat_t` matrix wrappers; `mpmath` arbitrary-precision matrices. *)
signature TENSOR_REALINF =
sig
  (* `realBallDtype prec` constructs a `RealBall.t` field witness operating at `prec` bits.

     Raises: `TensorError` with `InvalidShape` if `prec <= 0` or `LimitExceeded` if `prec > BigFloat.maxPrecBits`. *)
  val realBallDtype : int -> RealBall.t TensorDtype.dtype

  (* `complexBallDtype prec` constructs a `ComplexBall.t` field witness operating at `prec` bits.

     Raises: `TensorError` with `InvalidShape` if `prec <= 0` or `LimitExceeded` if `prec > BigFloat.maxPrecBits`. *)
  val complexBallDtype : int -> ComplexBall.t TensorDtype.dtype

  (* `toBallMat t` converts a non-empty 2-D `RealBall.t` tensor to `BallLinAlg.real_mat`.

     Raises: `TensorError` with `ShapeMismatch` or `LimitExceeded`. *)
  val toBallMat : RealBall.t Tensor.t -> BallLinAlg.real_mat

  (* `fromBallMat prec m` converts `BallLinAlg.real_mat` `m` into a 2-D tensor at precision `prec`. *)
  val fromBallMat : int -> BallLinAlg.real_mat -> RealBall.t Tensor.t

  (* `toComplexBallMat t` converts a non-empty 2-D `ComplexBall.t` tensor to `BallLinAlg.complex_mat`.

     Raises: `TensorError` with `ShapeMismatch` or `LimitExceeded`. *)
  val toComplexBallMat : ComplexBall.t Tensor.t -> BallLinAlg.complex_mat

  (* `fromComplexBallMat prec m` converts `BallLinAlg.complex_mat` `m` into a 2-D tensor at precision `prec`. *)
  val fromComplexBallMat : int -> BallLinAlg.complex_mat -> ComplexBall.t Tensor.t
end
