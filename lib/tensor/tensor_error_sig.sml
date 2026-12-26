(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/tensor` and `lib/tensor/io`.

   Area: Numerical computing and statistics

   Equivalents: NumPy / PyTorch tensor exception diagnostics (`ValueError`,
   `RuntimeError`, `LinAlgError`); `SparseError` and `StatsError`. *)
signature TENSOR_ERROR =
sig
  (* Diagnostic error classification for tensor operations and codecs. *)
  datatype error_code =
      InvalidShape         (* Negative dimension, excess rank, or invalid shape specification. *)
    | InvalidStride        (* Zero step, negative/overflowing stride, or invalid strided view. *)
    | InvalidAxis          (* Axis index out of range or duplicate axis in permutation/reduction. *)
    | ShapeMismatch        (* Operand shapes are incompatible for an operation. *)
    | BroadcastError       (* Operand shapes cannot be broadcast together under NumPy rules. *)
    | DtypeMismatch        (* Element witnesses or runtime dtypes do not match. *)
    | UnsupportedDtype     (* Operation does not support the given dtype. *)
    | OutOfBounds          (* Tensor index or slice coordinate is out of bounds. *)
    | NonContiguous        (* Operation requires a contiguous tensor layout. *)
    | NonFiniteInput       (* Matrix or array contains `NaN` or `Inf` where finite input is required. *)
    | SingularMatrix       (* Matrix is singular or rank-deficient. *)
    | NotPositiveDefinite  (* Matrix failed Cholesky positive-definiteness check. *)
    | NotSymmetric         (* Matrix failed symmetry or Hermitian check. *)
    | ConvergenceFailure   (* Iterative solver or eigensolver failed to converge within `maxLapackIter`. *)
    | InvalidEinsum        (* Malformed Einstein summation subscript expression or mismatched operands. *)
    | InvalidFormat        (* Corrupted or unsupported `.npy`, `.npz`, or `.safetensors` payload. *)
    | LimitExceeded        (* Pre-allocation size, rank, header, or operand resource limit exceeded. *)
    | BackendFailure       (* Pluggable native BLAS/LAPACK backend reported a failure. *)

  (* Structured error payload carried by `Error` and `TensorError`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all tensor domain, shape, dtype, format, and limit errors. *)
  exception Error of info

  (* Backwards-compatible alias for `Error`. *)
  exception TensorError of info

  (* Pre-allocation resource bounds for untrusted `.npy`/`.npz`/`.safetensors`
     and `asStrided` / `einsum` operations. *)
  type limits = {
    maxRank : int,
    maxElements : IntInf.int,
    maxBytes : IntInf.int,
    maxHeaderBytes : int,
    maxEntries : int,
    maxEinsumOperands : int,
    maxLapackIter : int
  }

  (* Default resource bounds rejecting shape-overflow bombs while allowing large arrays. *)
  val defaultLimits : limits

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `TensorError {code = code, message = msg}`.

     Raises: `TensorError` unconditionally. *)
  val fail : error_code * string -> 'a
end
