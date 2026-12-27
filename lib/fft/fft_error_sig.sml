(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/fft`, `lib/fft/autograd`, and `lib/fft/plot`.

   Equivalents: `scipy.fft` / `numpy.fft` `ValueError` checks, FFTW plan
   validation, and `TensorError` resource bounds.

   Area: Numerical computing and statistics *)
signature FFT_ERROR =
sig
  (* Diagnostic error classification for spectral, harmonic, and wavelet operations. *)
  datatype error_code =
      InvalidLength      (* Transform length is non-positive or violates a parity/size constraint. *)
    | InvalidAxis        (* Axis index is out of range or duplicated in an axis list. *)
    | InvalidShape       (* Input shape or rank is invalid for the requested transform. *)
    | InvalidDtype       (* Operand element dtype is incompatible with the operation. *)
    | InvalidArgument    (* Scalar parameter, tolerance, window argument, or option is invalid. *)
    | ShapeMismatch      (* Buffer, kernel, or operand shapes do not match the plan or partner array. *)
    | NonFiniteInput     (* Input contains `NaN` or `Inf` where finite values are required. *)
    | LimitExceeded      (* Pre-allocation element, byte, rank, grid, segment, or wavelet-level cap exceeded. *)
    | SingularModulus    (* NTT modulus is non-prime, too small, or lacks a valid primitive root. *)
    | UnsupportedWavelet (* Requested wavelet family or order is unknown or unsupported. *)
    | BackendError       (* Registered external `FftBackend` callback reported a failure. *)

  (* Structured error payload carried by `Error` and `FftError`. *)
  type info = {code : error_code, context : string, message : string}

  (* Uniform structured exception raised on all `lib/fft` domain, shape, limit, and backend errors. *)
  exception Error of info

  (* Backwards-compatible alias for `Error`. *)
  exception FftError of info

  (* Pre-allocation resource bounds enforced before allocating large plans or grids. *)
  type limits = {
    maxElements : IntInf.int,
    maxPlanBytes : IntInf.int,
    maxRank : int,
    maxNufftGrid : IntInf.int,
    maxSegments : int,
    maxWaveletLevel : int
  }

  (* Production resource bounds permitting large transforms while blocking overflow bombs. *)
  val defaultLimits : limits

  (* Tight resource bounds suitable for untrusted inputs and bounded-heap tests. *)
  val strictLimits : limits

  (* Effectively unbounded resource limits for trusted large-scale scientific workloads. *)
  val unlimited : limits

  (* `codeToString code` returns the canonical human-readable identifier for `code`.

     Example: `codeToString LimitExceeded = "LimitExceeded"` *)
  val codeToString : error_code -> string

  (* `format info` formats `{code, context, message}` as a single diagnostic line.

     Example: `format {code = InvalidLength, context = "FftPlan.planC128", message = "n <= 0"} = "[InvalidLength] FftPlan.planC128: n <= 0"` *)
  val format : {code : error_code, context : string, message : string} -> string

  (* `fail (code, context, msg)` raises `FftError {code = code, context = context, message = msg}`.

     Raises: `FftError` unconditionally. *)
  val fail : error_code * string * string -> 'a
end
