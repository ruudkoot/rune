(* Differentiable dense linear algebra primitives over `Lapack` with exact
   first- and higher-order reverse-mode adjoints and degeneracy broadening.

   External equivalents: PyTorch torch.linalg, JAX jax.numpy.linalg,
   Giles (2008), Murray (2016), Townsend (2016).

   Area: Mathematics, time, and finance *)
signature GRAD_LAPACK =
sig
  (* `solve (a, b)` solves linear system `A @ X = B` with exact LU adjoints.

     Raises: `AutogradError` on unsupported dtypes, incompatible shapes, or singular matrices. *)
  val solve : 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `inv a` computes the matrix inverse `A^-1` with exact adjoint `-Y^T dY Y^T`.

     Raises: `AutogradError` on unsupported dtypes, non-square shapes, or singular matrices. *)
  val inv : 'a Autograd.var -> 'a Autograd.var

  (* `slogdet a` returns `{sign, logabsdet}` of `det A` with differentiable `logabsdet`.

     Raises: `AutogradError` on unsupported dtypes or non-square matrices. *)
  val slogdet : 'a Autograd.var -> {sign : 'a Tensor.t, logabsdet : 'a Autograd.var}

  (* `det a` computes the determinant of square or batched matrices `a`, including singular cofactors.

     Raises: `AutogradError` on unsupported dtypes or non-square matrices. *)
  val det : 'a Autograd.var -> 'a Autograd.var

  (* `cholesky {uplo} a` computes the Cholesky factor (`L` with `A = L @ L^T` for `Lapack.Lower`, or `U` with `A = U^T @ U` for `Lapack.Upper`) with Murray's adjoint.

     Raises: `AutogradError` on unsupported dtypes, non-square shapes, or non-SPD matrices. *)
  val cholesky : {uplo : Lapack.uplo} -> 'a Autograd.var -> 'a Autograd.var

  (* `solveTriangular opts (a, b)` solves `op(A) @ X = B` with triangular gradient masking.

     Raises: `AutogradError` on unsupported dtypes, shape mismatches, or zero diagonals. *)
  val solveTriangular :
    {uplo : Lapack.uplo, trans : Blas.trans, unitDiag : bool}
    -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `eigh {broadening} a` returns `(values, vectors)` of symmetric `a` with optional Lorentzian guard.

     Raises: `AutogradError` on unsupported dtypes or non-square matrices. *)
  val eigh : {broadening : real option} -> 'a Autograd.var -> 'a Autograd.var * 'a Autograd.var

  (* `svd {mode, broadening} a` returns `(u, s, vh)` with rectangular and degeneracy terms.

     Raises: `AutogradError` on unsupported dtypes or rank below 2. *)
  val svd :
    {mode : Lapack.svd_mode, broadening : real option}
    -> 'a Autograd.var -> 'a Autograd.var * 'a Autograd.var * 'a Autograd.var
end
