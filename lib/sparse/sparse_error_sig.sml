(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

   Area: Mathematics, time, and finance *)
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

  (* Structured error payload carried by `SparseError`. *)
  type info = {code : error_code, message : string}

  (* Exception raised on all sparse domain, dimension, format, limit, and solver errors. *)
  exception SparseError of {code : error_code, message : string}

  (* Pre-allocation and factorization resource bounds guarding against adversarial inputs and runaway fill. *)
  type limits = {
    maxDim : int,                (* Maximum allowed matrix or tensor dimension extent. *)
    maxNnz : int,                (* Maximum allowed stored non-zeros in a sparse matrix or tensor. *)
    maxFactorNnz : int,          (* Maximum allowed non-zeros in a direct factorization. *)
    maxDenseBytes : IntInf.int,  (* Maximum dense materialization byte count. *)
    maxFormatBytes : IntInf.int, (* Maximum decompressed or parsed file payload byte count. *)
    maxTensorRank : int,         (* Maximum allowed sparse tensor rank. *)
    maxBlockSize : int           (* Maximum allowed BSR/BSC block dimension. *)
  }

  (* Default resource bounds allowing large scientific problems while rejecting shape/fill bombs. *)
  val defaultLimits : limits

  (* Conservative resource bounds suitable for untrusted file ingestion under tight memory limits. *)
  val strictLimits : limits

  (* `codeName c` returns the canonical human-readable name of error code `c`. *)
  val codeName : error_code -> string

  (* `format info` formats `info` as `"[<codeName>] <message>"`. *)
  val format : {code : error_code, message : string} -> string

  (* `fail code msg` raises `SparseError {code = code, message = msg}`.

     Raises: `SparseError` unconditionally. *)
  val fail : error_code -> string -> 'a
end
