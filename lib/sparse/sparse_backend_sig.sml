(* Pluggable sparse accelerator backend hook registry with pure-SML fallback.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.sparse.linalg` accelerator backends; SuiteSparse /
   MKL Sparse BLAS; `FftBackend` and `Blas.backend`. *)
signature SPARSE_BACKEND =
sig
  (* Contiguous CSR descriptor for `F64` matrices passed to native sparse backend hooks. *)
  type csr_f64_desc = {
    nrows : int,                         (* Number of matrix rows. *)
    ncols : int,                         (* Number of matrix columns. *)
    rowPtr : int vector,                 (* CSR row pointer array of length `nrows + 1`. *)
    colIdx : int vector,                 (* Sorted column indices of length `nnz`. *)
    values : RealVector.vector           (* Unboxed `float64` non-zero values of length `nnz`. *)
  }

  (* Contiguous CSR descriptor for `C128` matrices passed to native sparse backend hooks. *)
  type csr_c128_desc = {
    nrows : int,                         (* Number of matrix rows. *)
    ncols : int,                         (* Number of matrix columns. *)
    rowPtr : int vector,                 (* CSR row pointer array of length `nrows + 1`. *)
    colIdx : int vector,                 (* Sorted column indices of length `nnz`. *)
    values : RealVector.vector           (* Interleaved `[re, im, ...]` `float64` values of length `2 * nnz`. *)
  }

  (* Pluggable accelerator interface; returning `NONE` falls back cleanly to pure-SML kernels. *)
  type backend = {
    (* Human-readable backend name (e.g. `"pure-sml"`). *)
    name : string,
    (* Minimum `nnz` required before dispatching hooks. *)
    minNnz : int,
    (* Minimum estimated flops required before dispatching SpMM/SpGEMM hooks. *)
    minFlops : IntInf.int,
    (* Optional `F64` SpMV hook `y = A * x`. *)
    spmvF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    (* Optional `F64` SpMM hook `Y = A * X`. *)
    spmmF64 : csr_f64_desc * Tensor.f64 -> Tensor.f64 option,
    (* Optional `F64` SpGEMM hook `C = A * B`. *)
    spgemmF64 : csr_f64_desc * csr_f64_desc -> csr_f64_desc option,
    (* Optional `F64` sparse Cholesky solve hook. *)
    cholSolveF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    (* Optional `F64` sparse LU solve hook. *)
    luSolveF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    (* Optional `F64` sparse QR solve hook. *)
    qrSolveF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    (* Optional `F64` symmetric eigensolver hook. *)
    eigshF64 : {mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : RealVector.vector, vectors : Tensor.f64} option,
    (* Optional `F64` general eigensolver hook. *)
    eigsF64 : {mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : Tensor.c128, vectors : Tensor.c128} option
  }

  (* Built-in 100% pure-SML sparse backend with all hooks returning `NONE`. *)
  val pureBackend : backend

  (* `currentBackend ()` returns the currently active sparse backend. *)
  val currentBackend : unit -> backend

  (* `registerBackend b` sets the global active sparse backend to `b`. *)
  val registerBackend : backend -> unit

  (* `withBackend b f` runs `f ()` with backend `b` and restores the previous backend on return or raise. *)
  val withBackend : backend -> (unit -> 'a) -> 'a
end
