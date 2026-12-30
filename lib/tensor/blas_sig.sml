(* Pure-SML BLAS Levels 1-3 across `F64`, `F32`, `F16`, `BF16`, `C128`, `C64`, and generic rings.

   Provides batched 3D+ `matmul`/`bmm`, in-place `*Into` entry points, `F16`/`BF16` mixed-precision `F64` accumulation with single-step RNE rounding, and pluggable `BLAS_BACKEND` hooks for future native FFI accelerators (OpenBLAS/BLIS/Accelerate/MKL).

   Equivalents: Netlib/OpenBLAS/BLIS CBLAS (`dgemm`, `sgemm`, `zgemm`,
   `cgemm`, `dtrsm`, `dsyrk`, ...), NumPy `matmul`/`dot`, Julia LinearAlgebra.BLAS.

   Area: Numerical computing and statistics *)
signature BLAS =
sig
  (* Matrix transpose or conjugate-transpose selector for BLAS Level 2 and 3. *)
  datatype trans =
      NoTrans   (* Use matrix without transposition (`A`). *)
    | Trans     (* Transpose matrix (`A^T`). *)
    | ConjTrans (* Conjugate-transpose matrix (`A^H`; equals `A^T` on real matrices). *)

  (* Triangle selector for symmetric, Hermitian, and triangular matrices. *)
  datatype uplo =
      Upper (* Use the upper triangular part of the matrix. *)
    | Lower (* Use the lower triangular part of the matrix. *)

  (* Side selector for `symm`, `hemm`, `trmm`, and `trsm`. *)
  datatype side =
      Left  (* Triangular/symmetric matrix multiplies from the left (`A * B`). *)
    | Right (* Triangular/symmetric matrix multiplies from the right (`B * A`). *)

  (* Diagonal unit assumption for triangular matrices. *)
  datatype diag =
      NonUnit  (* Use the explicit diagonal entries of the matrix. *)
    | UnitDiag (* Assume all diagonal entries equal `1` without reading them. *)

  (* Row-major contiguous `F64` GEMM descriptor passed to pluggable native backends. *)
  type f64_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : real, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : real, c : RealArray.array, cOff : int, ldc : int
  }

  (* Row-major contiguous `C128` GEMM descriptor (offsets/strides in complex elements). *)
  type c128_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : TensorDtype.complex128, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : TensorDtype.complex128, c : RealArray.array, cOff : int, ldc : int
  }

  (* Row-major contiguous `F32` GEMM descriptor (offsets/strides in `float32` elements). *)
  type f32_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : Real32.real, a : Word8Vector.vector, aOff : int, lda : int,
    b : Word8Vector.vector, bOff : int, ldb : int,
    beta : Real32.real, c : Word8Array.array, cOff : int, ldc : int
  }

  (* Row-major contiguous `C64` GEMM descriptor (offsets/strides in `complex64` elements). *)
  type c64_gemm_args = {
    transA : trans, transB : trans,
    m : int, n : int, k : int,
    alpha : TensorDtype.complex64, a : Word8Vector.vector, aOff : int, lda : int,
    b : Word8Vector.vector, bOff : int, ldb : int,
    beta : TensorDtype.complex64, c : Word8Array.array, cOff : int, ldc : int
  }

  (* Pluggable accelerator interface: `NONE` fields fall back to pure-SML kernels. *)
  type backend = {
    name : string,
    minFlops : IntInf.int,
    dgemm : (f64_gemm_args -> unit) option,
    sgemm : (f32_gemm_args -> unit) option,
    zgemm : (c128_gemm_args -> unit) option,
    cgemm : (c64_gemm_args -> unit) option
  }

  (* Built-in pure-SML cache-blocked BLAS backend. *)
  val pureBackend : backend

  (* `currentBackend ()` returns the currently active BLAS backend. *)
  val currentBackend : unit -> backend

  (* `registerBackend b` sets the global active BLAS backend to `b`. *)
  val registerBackend : backend -> unit

  (* `withBackend b f` runs `f ()` with backend `b` and restores the prior backend on return or raise. *)
  val withBackend : backend -> (unit -> 'a) -> 'a

  (* ---- High-Level Polymorphic / Batched Matrix Multiplication ---- *)

  (* `matmul (a, b)` computes NumPy-style `@` matrix multiplication with batch broadcasting (`F16`/`BF16` accumulated in `F64`). *)
  val matmul : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `bmm (a, b)` multiplies strict 3-D batches `[B, M, K]` and `[B, K, N]` into `[B, M, N]` (`F16`/`BF16` accumulated in `F64`). *)
  val bmm : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `mv (a, x)` multiplies batch/2-D matrices `[..., M, K]` by vectors `[..., K]`. *)
  val mv : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `dot (x, y)` computes the unconjugated 1-D inner product `sum_i x_i * y_i` (`F16`/`BF16` accumulated in `F64`). *)
  val dot : 'a Tensor.t * 'a Tensor.t -> 'a

  (* `vdot (x, y)` computes the conjugated inner product `sum_i conj(x_i) * y_i`. *)
  val vdot : 'a Tensor.t * 'a Tensor.t -> 'a

  (* ---- BLAS Level 1 ---- *)

  (* `axpy {alpha, x, y}` returns `alpha * x + y`. *)
  val axpy : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t

  (* `axpyInto {alpha, x, y}` updates mutable `y` in place with `alpha * x + y`. *)
  val axpyInto : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.Mut.t} -> unit

  (* `scal (alpha, x)` returns `alpha * x`. *)
  val scal : 'a * 'a Tensor.t -> 'a Tensor.t

  (* `nrm2 x` computes the overflow-safe Euclidean 2-norm `||x||_2`. *)
  val nrm2 : 'a Tensor.t -> real

  (* `asum x` computes the BLAS 1-norm (`sum |x_i|`, or `sum (|re| + |im|)` for complex). *)
  val asum : 'a Tensor.t -> real

  (* `iamax x` returns the 0-based index of the element with maximum `|re| + |im|` magnitude. *)
  val iamax : 'a Tensor.t -> int

  (* `rotg (a, b)` constructs a Givens plane rotation `{c, s, r, z}` eliminating `b`. *)
  val rotg : real * real -> {c : real, s : real, r : real, z : real}

  (* `rot {c, s, x, y}` applies Givens rotation `(c, s)` returning `(c*x + s*y, c*y - s*x)`. *)
  val rot : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* ---- BLAS Level 2 ---- *)

  (* `gemv {trans, alpha, a, x, beta, y}` computes `alpha * op(A) * x + beta * y`. *)
  val gemv : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `symv {uplo, alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for symmetric `A`. *)
  val symv : {uplo : uplo, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `hemv {uplo, alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for Hermitian `A`. *)
  val hemv : {uplo : uplo, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `trmv {uplo, trans, diag} (a, x)` computes `op(A) * x` for triangular `A`. *)
  val trmv : {uplo : uplo, trans : trans, diag : diag} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `trsv {uplo, trans, diag} (a, x)` solves `op(A) * y = x` for triangular `A`. *)
  val trsv : {uplo : uplo, trans : trans, diag : diag} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `ger {alpha, x, y, a}` computes unconjugated rank-1 update `alpha * x * y^T + A`. *)
  val ger : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} -> 'a Tensor.t

  (* `gerc {alpha, x, y, a}` computes conjugated rank-1 update `alpha * x * y^H + A`. *)
  val gerc : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t option} -> 'a Tensor.t

  (* `syr {uplo, alpha, x, a}` updates triangle `uplo` of `a` with `alpha * x * x^T + A`. *)
  val syr : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* `her {uplo, alpha, x, a}` updates triangle `uplo` of Hermitian `a` with `alpha * x * x^H + A`. *)
  val her : {uplo : uplo, alpha : real, x : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* `syr2 {uplo, alpha, x, y, a}` updates triangle `uplo` with `alpha * (x * y^T + y * x^T) + A`. *)
  val syr2 : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* `her2 {uplo, alpha, x, y, a}` updates triangle `uplo` with `alpha * x * y^H + conj(alpha) * y * x^H + A`. *)
  val her2 : {uplo : uplo, alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* ---- BLAS Level 3 ---- *)

  (* `gemm {transA, transB, alpha, a, b, beta, c}` computes `alpha * op(A) * op(B) + beta * C` (`F16`/`BF16` accumulated in `F64`). *)
  val gemm : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `gemmInto {transA, transB, alpha, a, b, beta, c}` writes `alpha * op(A) * op(B) + beta * C` into `c` (`F16`/`BF16` via `F64`). *)
  val gemmInto : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.Mut.t} -> unit

  (* `symm {side, uplo, alpha, a, b, beta, c}` multiplies symmetric `A` and general `B`. *)
  val symm : {side : side, uplo : uplo, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `hemm {side, uplo, alpha, a, b, beta, c}` multiplies Hermitian `A` and general `B`. *)
  val hemm : {side : side, uplo : uplo, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `syrk {uplo, trans, alpha, a, beta, c}` computes symmetric rank-k update on `uplo` triangle. *)
  val syrk : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `herk {uplo, trans, alpha, a, beta, c}` computes Hermitian rank-k update on `uplo` triangle. *)
  val herk : {uplo : uplo, trans : trans, alpha : real, a : 'a Tensor.t, beta : real, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `syr2k {uplo, trans, alpha, a, b, beta, c}` computes symmetric rank-2k update on `uplo` triangle. *)
  val syr2k : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `her2k {uplo, trans, alpha, a, b, beta, c}` computes Hermitian rank-2k update on `uplo` triangle. *)
  val her2k : {uplo : uplo, trans : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : real, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `trmm {side, uplo, trans, diag, alpha} (a, b)` multiplies `B` by triangular `op(A)` scaled by `alpha`. *)
  val trmm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `trsm {side, uplo, trans, diag, alpha} (a, b)` solves `op(A) * X = alpha * B` or `X * op(A) = alpha * B`. *)
  val trsm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* ---- Modified Givens Rotations (`F06`) ---- *)

  (* Representation flag of a Gentleman modified Givens matrix `H`. *)
  datatype rotm_flag =
      RotmFull     (* Full 2x2 matrix `[[h11, h12], [h21, h22]]`. *)
    | RotmOffDiag  (* Unit diagonal matrix `[[1, h12], [h21, 1]]`. *)
    | RotmDiag     (* Skew off-diagonal matrix `[[h11, 1], [~1, h22]]`. *)
    | RotmIdentity (* Identity transformation `I`. *)

  (* Parameters of a modified Givens plane rotation returned by `rotmg`. *)
  type rotm_params = {
    flag : rotm_flag,
    h11 : real,
    h12 : real,
    h21 : real,
    h22 : real
  }

  (* `rotmg {d1, d2, x1, y1}` constructs a modified Givens rotation eliminating `y1`. *)
  val rotmg : {d1 : real, d2 : real, x1 : real, y1 : real} -> {
    d1 : real,
    d2 : real,
    x1 : real,
    params : rotm_params
  }

  (* `rotm {params, x, y}` applies modified Givens rotation `params` to 1-D vectors `x` and `y`. *)
  val rotm : {params : rotm_params, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* ---- Banded & Packed Storage Types & BLAS Level 2 (`F06`) ---- *)

  (* General `m x n` banded matrix with `kl` subdiagonals and `ku` superdiagonals (`data` shape `[kl + ku + 1, n]`). *)
  type 'a banded = {
    m : int,
    n : int,
    kl : int,
    ku : int,
    data : 'a Tensor.t
  }

  (* Symmetric, Hermitian, or triangular `n x n` banded matrix with bandwidth `k` (`data` shape `[k + 1, n]`). *)
  type 'a sym_banded = {
    uplo : uplo,
    n : int,
    k : int,
    data : 'a Tensor.t
  }

  (* Packed triangular, symmetric, or Hermitian `n x n` matrix (`data` shape `[n * (n + 1) div 2]`). *)
  type 'a packed = {
    uplo : uplo,
    n : int,
    data : 'a Tensor.t
  }

  (* `gbmv {trans, alpha, a, x, beta, y}` computes `alpha * op(A) * x + beta * y` for banded `A`. *)
  val gbmv : {trans : trans, alpha : 'a, a : 'a banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `sbmv {alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for symmetric banded `A`. *)
  val sbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `hbmv {alpha, a, x, beta, y}` computes `alpha * A * x + beta * y` for Hermitian banded `A`. *)
  val hbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `tbmv {trans, diag} (a, x)` computes `op(A) * x` for triangular banded `A`. *)
  val tbmv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `tbsv {trans, diag} (a, x)` solves `op(A) * y = x` for triangular banded `A`. *)
  val tbsv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `spmv {alpha, ap, x, beta, y}` computes `alpha * A * x + beta * y` for packed symmetric `A`. *)
  val spmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `hpmv {alpha, ap, x, beta, y}` computes `alpha * A * x + beta * y` for packed Hermitian `A`. *)
  val hpmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `tpmv {trans, diag} (ap, x)` computes `op(A) * x` for packed triangular `A`. *)
  val tpmv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `tpsv {trans, diag} (ap, x)` solves `op(A) * y = x` for packed triangular `A`. *)
  val tpsv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `spr {alpha, x, ap}` computes packed symmetric rank-1 update `alpha * x * x^T + A`. *)
  val spr : {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `hpr {alpha, x, ap}` computes packed Hermitian rank-1 update `alpha * x * x^H + A`. *)
  val hpr : {alpha : real, x : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `spr2 {alpha, x, y, ap}` computes packed symmetric rank-2 update `alpha * (x * y^T + y * x^T) + A`. *)
  val spr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `hpr2 {alpha, x, y, ap}` computes packed Hermitian rank-2 update `alpha * x * y^H + conj(alpha) * y * x^H + A`. *)
  val hpr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* ---- Extended-Precision BLAS & Support Operations (`F16`) ---- *)

  (* Accumulation precision mode for extended-precision BLAS kernels backed by `DotAcc`. *)
  datatype acc_prec =
      PrecDouble (* Double-double (2-fold) error-compensated accumulation (`DotAcc.dot2`). *)
    | PrecExact  (* Correctly rounded exact expansion accumulation (`DotAcc.dotExact`). *)

  (* Matrix norm kind for `geNorm` (`F16`). *)
  datatype mat_norm_kind =
      MatNormFro (* Overflow-safe Frobenius norm `||A||_F`. *)
    | MatNormOne (* Maximum absolute column sum `||A||_1`. *)
    | MatNormInf (* Maximum absolute row sum `||A||_inf`. *)
    | MatNormMax (* Maximum absolute element `max |A_ij|`. *)

  (* `dotEx {prec} (x, y)` computes the extended-precision real inner product of 1-D `F64` tensors via `DotAcc`. *)
  val dotEx : {prec : acc_prec} -> Tensor.f64 * Tensor.f64 -> real

  (* `dotComplexEx {conj, prec} (x, y)` computes the extended-precision complex inner product of 1-D `C128` tensors. *)
  val dotComplexEx : {conj : bool, prec : acc_prec} -> Tensor.c128 * Tensor.c128 -> TensorDtype.complex128

  (* `gemvEx {trans, alpha, a, x, beta, y, prec}` computes extended-precision `alpha * op(A) * x + beta * y` via `DotAcc`. *)
  val gemvEx : {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64, beta : real, y : Tensor.f64 option, prec : acc_prec} -> Tensor.f64

  (* `gemvComplexEx {trans, alpha, a, x, beta, y, prec}` computes extended-precision complex `alpha * op(A) * x + beta * y`. *)
  val gemvComplexEx : {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128, beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} -> Tensor.c128

  (* `geNorm kind a` computes matrix norm `kind` (`Fro`, `One`, `Inf`, or `Max`) of 2-D matrix `a`. *)
  val geNorm : mat_norm_kind -> 'a Tensor.t -> real

  (* `geScale {alpha, beta, a, b}` computes `alpha * A + beta * B` (or `alpha * A` when `b` is `NONE`). *)
  val geScale : {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} -> 'a Tensor.t

  (* `geScaleDiag {side, d, a}` scales rows (`Left`) or columns (`Right`) of 2-D `a` by 1-D vector `d`. *)
  val geScaleDiag : {side : side, d : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* `intSum x` computes the exact `Int64.int` sum of elements of 1-D `i64` tensor `x`. *)
  val intSum : Tensor.i64 -> Int64.int

  (* `intAsum x` computes the sum of absolute values of 1-D `i64` tensor `x`. *)
  val intAsum : Tensor.i64 -> Int64.int

  (* `intMaxVal x` returns the 0-based index and value of the maximum element in non-empty 1-D `i64` tensor `x`. *)
  val intMaxVal : Tensor.i64 -> {index : int, value : Int64.int}

  (* `intMinVal x` returns the 0-based index and value of the minimum element in non-empty 1-D `i64` tensor `x`. *)
  val intMinVal : Tensor.i64 -> {index : int, value : Int64.int}

  (* `intIamax x` returns the 0-based index of the element with maximum absolute value in 1-D `i64` tensor `x`. *)
  val intIamax : Tensor.i64 -> int

  (* `intDot (x, y)` computes the `Int64.int` inner product of 1-D `i64` tensors `x` and `y`. *)
  val intDot : Tensor.i64 * Tensor.i64 -> Int64.int

  (* `intAxpy {alpha, x, y}` computes `alpha * x + y` on 1-D `i64` tensors. *)
  val intAxpy : {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} -> Tensor.i64

  (* `intScal (alpha, x)` computes `alpha * x` on a 1-D `i64` tensor. *)
  val intScal : Int64.int * Tensor.i64 -> Tensor.i64
end
