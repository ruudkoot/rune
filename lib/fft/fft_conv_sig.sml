(* 1-D, 2-D, and N-D FFT convolution, cross-correlation, autocorrelation,
   Overlap-Add (`oaConvolve`), Overlap-Save (`osConvolve`), O(1)-memory
   streaming uniformly partitioned convolution (`PartitionedConv`), and
   frequency-domain Wiener and Tikhonov deconvolution.

   Equivalents: `scipy.signal.fftconvolve`, `scipy.signal.oaconvolve`,
   `scipy.signal.correlate`, `zita-convolver`, `MATLAB.deconvwnr`.

   Area: Numerical computing and statistics *)
signature FFT_CONV =
sig
  (* Output extent and boundary convention for FFT convolution and correlation. *)
  datatype conv_mode =
      Full     (* Full linear output of length `n1 + n2 - 1` along each transformed axis. *)
    | Same     (* Centered slice of `Full` matching the first input's dimensions along transformed axes. *)
    | Valid    (* Unpadded overlap region where one input is at least as large as the other on every axis. *)
    | Circular (* Periodic circular convolution or correlation requiring equal lengths on transformed axes. *)

  (* ---- 1-D, 2-D, and N-D FFT Convolution (`F64`, `C128`, `F32`, `C64`) ---- *)

  (* `convolve mode (a, b)` computes the N-D FFT convolution of `a` and `b` under `mode`.

     Equivalents: `scipy.signal.fftconvolve`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`).

     Example: `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (convolve Full (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]), Tensor.fromList TensorDtype.f64 ([2], [4.0, 5.0])), Tensor.fromList TensorDtype.f64 ([4], [4.0, 13.0, 22.0, 15.0]))` *)
  val convolve : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `convolve2d mode (a, b)` computes the 2-D FFT convolution of matrices `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolve2d : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `convolveNd opts (a, b)` computes the N-D FFT convolution of `a` and `b` along `axes` under `mode` and `limits`.

     Non-transformed batch axes are broadcast using NumPy broadcasting rules when `axes` is specified.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveNd : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `convolveC128 mode (a, b)` computes the N-D complex FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `convolve2dC128 mode (a, b)` computes the 2-D complex FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolve2dC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `convolveNdC128 opts (a, b)` computes the N-D complex FFT convolution of `a` and `b` along `axes` under `mode` and `limits`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveNdC128 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `convolveF32 mode (a, b)` computes the N-D single-precision FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveF32 : conv_mode -> Tensor.f32 * Tensor.f32 -> Tensor.f32

  (* `convolve2dF32 mode (a, b)` computes the 2-D single-precision FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolve2dF32 : conv_mode -> Tensor.f32 * Tensor.f32 -> Tensor.f32

  (* `convolveNdF32 opts (a, b)` computes the N-D single-precision FFT convolution of `a` and `b` along `axes`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveNdF32 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.f32 * Tensor.f32 -> Tensor.f32

  (* `convolveC64 mode (a, b)` computes the N-D single-precision complex FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveC64 : conv_mode -> Tensor.c64 * Tensor.c64 -> Tensor.c64

  (* `convolve2dC64 mode (a, b)` computes the 2-D single-precision complex FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolve2dC64 : conv_mode -> Tensor.c64 * Tensor.c64 -> Tensor.c64

  (* `convolveNdC64 opts (a, b)` computes the N-D single-precision complex FFT convolution of `a` and `b` along `axes`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val convolveNdC64 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.c64 * Tensor.c64 -> Tensor.c64

  (* ---- Cross-Correlation & Autocorrelation ---- *)

  (* `correlate mode (a, b)` computes the N-D cross-correlation of `a` and `b` under `mode`.

     Equivalents: `scipy.signal.correlate`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`).

     Example: `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (correlate Full (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]), Tensor.fromList TensorDtype.f64 ([2], [4.0, 5.0])), Tensor.fromList TensorDtype.f64 ([4], [5.0, 14.0, 23.0, 12.0]))` *)
  val correlate : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `correlate2d mode (a, b)` computes the 2-D cross-correlation of matrices `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlate2d : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `correlateNd opts (a, b)` computes the N-D cross-correlation of `a` and `b` along `axes` under `mode` and `limits`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlateNd : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `correlateC128 mode (a, b)` computes the N-D complex cross-correlation of `a` and `b`, conjugating `b`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlateC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `correlate2dC128 mode (a, b)` computes the 2-D complex cross-correlation of `a` and `b`, conjugating `b`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlate2dC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `correlateNdC128 opts (a, b)` computes the N-D complex cross-correlation of `a` and `b` along `axes`, conjugating `b`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlateNdC128 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `correlateF32 mode (a, b)` computes the N-D single-precision cross-correlation of `a` and `b`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlateF32 : conv_mode -> Tensor.f32 * Tensor.f32 -> Tensor.f32

  (* `correlateC64 mode (a, b)` computes the N-D single-precision complex cross-correlation of `a` and `b`, conjugating `b`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val correlateC64 : conv_mode -> Tensor.c64 * Tensor.c64 -> Tensor.c64

  (* `autocorr opts x` computes the 1-D autocorrelation of `x` for non-negative lags `0 .. maxLag`.

     When `unbiased` is `true`, divides lag `k` by `n - k` instead of `1` (or `n` when normalized); when `normalize` is `true`, scales so lag `0` equals `1.0` for non-zero signals.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`).

     Example: `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (autocorr {maxLag = SOME 1, unbiased = false, normalize = true} (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 1.0])), Tensor.fromList TensorDtype.f64 ([2], [1.0, 4.0 / 6.0]))` *)
  val autocorr : {maxLag : int option, unbiased : bool, normalize : bool} -> Tensor.f64 -> Tensor.f64

  (* `xcorr opts (x, y)` computes the 1-D cross-correlation of `x` and `y` across symmetric lags `-maxLag .. +maxLag`.

     Returns `{lags, values}` matching MATLAB `xcorr` lag convention; when `normalize` is `true`, divides by `||x||_2 * ||y||_2`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val xcorr : {maxLag : int option, normalize : bool} -> Tensor.f64 * Tensor.f64 -> {lags : Tensor.i64, values : Tensor.f64}

  (* ---- Overlap-Add & Overlap-Save Block Convolution ---- *)

  (* `oaConvolve mode (a, b)` computes N-D convolution using the Overlap-Add blocked FFT method.

     Equivalents: `scipy.signal.oaconvolve`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val oaConvolve : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `oaConvolveOpts opts (a, b)` computes N-D Overlap-Add convolution with explicit `axes`, `blockSize`, and `limits`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val oaConvolveOpts : {mode : conv_mode, axes : int list option, blockSize : int option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `oaConvolveC128 mode (a, b)` computes N-D complex convolution using the Overlap-Add blocked FFT method.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val oaConvolveC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* `osConvolve mode (a, b)` computes N-D convolution using the Overlap-Save blocked FFT method.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val osConvolve : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `osConvolveOpts opts (a, b)` computes N-D Overlap-Save convolution with explicit `axes`, `blockSize`, and `limits`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val osConvolveOpts : {mode : conv_mode, axes : int list option, blockSize : int option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `osConvolveC128 mode (a, b)` computes N-D complex convolution using the Overlap-Save blocked FFT method.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val osConvolveC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128

  (* ---- O(1)-Memory Streaming Uniformly Partitioned Convolution ---- *)

  (* Stateful uniformly partitioned Frequency-Domain Delay Line (FDL) streaming convolver.

     Splits an impulse response of length `L` into `ceil(L / B)` partitions of FFT size `2 * B` with fixed preallocated circular buffers for O(1) per-block heap growth.

     Equivalents: `zita-convolver` *)
  structure PartitionedConv :
  sig
    (* Opaque mutable state holding preallocated FDL ring buffers, plans, and scratch workspaces. *)
    type state

    (* `init {ir, blockSize, limits}` preallocates a partitioned convolver for 1-D impulse response `ir` and block size `blockSize`.

       Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
    val init : {ir : Tensor.f64, blockSize : int, limits : FftError.limits} -> state

    (* `processBlock st block` filters 1-D input chunk `block` and returns an output tensor of equal length.

       Raises: `FftError.FftError` (`FftError.InvalidShape`). *)
    val processBlock : state -> Tensor.f64 -> Tensor.f64

    (* `flush st` drains the remaining `L - 1` linear-convolution tail samples and resets `st`. *)
    val flush : state -> Tensor.f64

    (* `reset st` zeros the FDL delay line and internal buffers so `st` can process a fresh stream. *)
    val reset : state -> unit
  end

  (* ---- Frequency-Domain Wiener & Tikhonov Deconvolution ---- *)

  (* `wienerDeconvolve {signal, psf, nsr}` performs 1-D FFT Wiener deconvolution with noise-to-signal ratio `nsr`.

     Centers `psf` when strictly shorter than `signal` (matching `Same` blur) and keeps index-0 alignment when lengths match (`Circular`).

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val wienerDeconvolve : {signal : Tensor.f64, psf : Tensor.f64, nsr : real} -> Tensor.f64

  (* `wienerDeconvolve2d {image, psf, nsr}` performs 2-D FFT Wiener deconvolution of `image` with `psf` and noise-to-signal ratio `nsr`.

     Equivalents: `MATLAB.deconvwnr`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val wienerDeconvolve2d : {image : Tensor.f64, psf : Tensor.f64, nsr : real} -> Tensor.f64

  (* `tikhonovDeconvolve {signal, psf, lambda}` performs N-D FFT Tikhonov regularized deconvolution with penalty `lambda`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val tikhonovDeconvolve : {signal : Tensor.f64, psf : Tensor.f64, lambda : real} -> Tensor.f64
end
