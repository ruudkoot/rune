(* Unified direct sparse solver dispatcher selecting among Supernodal Cholesky
   (`SparseChol`), indefinite Bunch-Kaufman LDL^H (`SparseLdlt`), Gilbert-Peierls
   and KLU BTF-LU (`SparseLu`), and sparse Householder QR (`SparseQr`), with
   optional `SparseBackend` F64 solve hooks and 1-norm condition estimation.

   External equivalents: SciPy scipy.sparse.linalg.spsolve, MATLAB mldivide,
   Julia LinearAlgebra backslash on SparseMatrixCSC.

   Area: Mathematics, time, and finance *)
signature SPARSE_DIRECT =
sig
  (* Direct factorization method selection strategy. *)
  datatype method =
      Auto  (* Automatically choose QR (rectangular), Chol with LDL^H fallback (HPD), or LU. *)
    | Chol  (* Symmetric/Hermitian positive-definite sparse Cholesky (`SparseChol`). *)
    | Ldlt  (* Symmetric/Hermitian indefinite Bunch-Kaufman LDL^H (`SparseLdlt`). *)
    | Lu    (* Unsymmetric Gilbert-Peierls / KLU BTF-LU (`SparseLu`). *)
    | Qr    (* Left-looking sparse Householder QR (`SparseQr`). *)

  (* Opaque direct factorization handle wrapping the selected solver's factor. *)
  type 'a factor

  (* Configuration options controlling method dispatch, ordering, BTF, scaling, pivoting, and limits. *)
  type options = {
    method : method,                 (* Factorization method (`Auto`, `Chol`, `Ldlt`, `Lu`, or `Qr`). *)
    ordering : SparseOrder.ordering, (* Fill-reducing permutation ordering (`SparseOrder.Amd` default). *)
    btf : bool,                      (* Enable Dulmage-Mendelsohn BTF blocks when using `SparseLu`. *)
    equilibrate : bool,              (* Enable MC64/Ruiz scaling when using `SparseLu`. *)
    pivTol : real,                   (* Pivoting threshold in `[0.0, 1.0]` for `SparseLdlt` and `SparseLu`. *)
    refineSteps : int,               (* Number of iterative refinement sweeps (`>= 0`). *)
    limits : SparseError.limits      (* Resource and factor fill-in limits (`maxFactorNnz`). *)
  }

  (* Default direct solver options (`Auto`, `Amd`, `btf = true`, `equilibrate = true`, `pivTol = 0.1`, `refineSteps = 1`). *)
  val defaultOptions : options

  (* `factorize opts a` chooses or applies the configured direct factorization to `a`.

     In `Auto` mode, rectangular matrices (`rows <> cols`) use `Qr`, square
     symmetric/Hermitian matrices with strictly positive diagonal try `Chol`
     and fall back to `Ldlt` on `NotPositiveDefinite`, and remaining square
     matrices use `Lu`.

     Raises: `SparseError.SparseError` on invalid options, unsupported dtype,
     non-finite inputs, resource limits, structural mismatches, or singularity. *)
  val factorize : options -> 'a SparseMat.t -> 'a factor

  (* `solveWith (fac, b)` solves `A x = b` or least-squares using existing factor `fac`.

     Accepts 1-D `[m]` or 2-D `[m, nrhs]` dense `Tensor.t` right-hand side `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`,
     `NonFiniteInput`, or `SingularMatrix`). *)
  val solveWith : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solve opts (a, b)` solves `A x = b` directly, consulting `SparseBackend` F64 hooks first.

     Checks `cholSolveF64`, `luSolveF64`, or `qrSolveF64` from
     `SparseBackend.currentBackend ()` for 1-D `F64` systems meeting `minNnz`
     and `minFlops`, falling back to `solveWith (factorize opts a, b)`.

     Raises: `SparseError.SparseError` on invalid inputs, limits, or singularity. *)
  val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `condest a` estimates the 1-norm condition number `kappa_1(A)` via `SparseLu` and `LinearOp.onenormest`.

     Returns `0.0` for `0 x 0` matrices and `Real.posInf` for singular or zero matrices.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, or `NonFiniteInput`). *)
  val condest : 'a SparseMat.t -> real
end
