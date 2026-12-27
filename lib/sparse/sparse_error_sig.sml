(* Structured diagnostic error codes and exception shared across
   `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.sparse` exceptions (`SparseEfficiencyWarning`,
   `LinAlgError`, `ValueError`); SuiteSparse status codes; `TensorError`. *)
signature SPARSE_ERROR =
sig
  (* Diagnostic error classification for sparse operations, solvers, and codecs. *)
  datatype error_code =
      DimensionMismatch    (* Matrix or vector dimensions are incompatible for the operation. *)
    | IndexOutOfBounds     (* Row, column, coordinate, or permutation index is out of bounds. *)
    | InvalidFormat        (* Malformed sparse layout, invalid pointer array, or mismatched format. *)
    | InvalidDtype         (* Unsupported or mismatched scalar dtype witness for the operation. *)
    | InvalidOption        (* Invalid solver tolerance, block size, iteration count, or parameter. *)
    | NonFiniteInput       (* Input matrix, vector, or tolerance contains `NaN` or `+/-Inf`. *)
    | SingularMatrix       (* Matrix is structurally or numerically singular or rank-deficient. *)
    | NotPositiveDefinite  (* Matrix failed Cholesky positive-definiteness check. *)
    | NotSymmetric         (* Matrix failed symmetry check where symmetry is required. *)
    | NotHermitian         (* Matrix failed Hermitian check where Hermitian symmetry is required. *)
    | NotSquare            (* Operation requires a square matrix. *)
    | Breakdown            (* Iterative solver or factorization encountered a numerical breakdown. *)
    | ConvergenceFailure   (* Iterative solver or eigensolver failed to converge within iteration limit. *)
    | PatternMismatch      (* Numeric refactorization input does not match symbolic sparsity pattern. *)
    | LimitExceeded        (* Pre-allocation dimension, nnz, byte, block, or rank resource limit exceeded. *)
    | FillLimitExceeded    (* Symbolic or numeric factorization fill-in exceeded `maxFactorNnz`. *)
    | UnsupportedOperation (* Operation is not supported for the given combination of arguments. *)

  (* Structured error payload carried by `Error` and `SparseError`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all sparse domain, dimension, format, limit, and solver errors. *)
  exception Error of info

  (* Backwards-compatible alias for `Error`. *)
  exception SparseError of info

  (* `codeToString c` returns the canonical human-readable name of error code `c`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
