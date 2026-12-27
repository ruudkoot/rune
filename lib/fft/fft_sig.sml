(* High-level N-dimensional Fourier transforms (`fft`, `ifft`, `fft2`, `fftn`,
   `rfft`, `irfft`, `hfft`, `ihfft`), frequency grids, and spectrum shifts over
   `F64`/`C128` and `F32`/`C64` tensors.

   Equivalents: `numpy.fft`, `scipy.fft`, PyTorch `torch.fft`, FFTW
   `fftw_plan_dft` / `fftw_plan_dft_r2c`, and Julia `AbstractFFTs.jl`.

   Area: Numerical computing and statistics *)
signature FFT =
sig
  (* Normalization convention shared with `FftPlan.norm`. *)
  datatype norm = datatype FftPlan.norm

  (* Options for 1-D transforms specifying optional length `n`, `axis`, `norm`, and `limits`. *)
  type opts1d = {
    n : int option,
    axis : int,
    norm : norm,
    limits : FftError.limits
  }

  (* Options for N-D transforms specifying optional lengths `s`, `axes`, `norm`, and `limits`. *)
  type optsNd = {
    s : int list option,
    axes : int list option,
    norm : norm,
    limits : FftError.limits
  }

  (* Default 1-D transform options (`n = NONE`, `axis = ~1`, `norm = Backward`, `limits = FftError.defaultLimits`).

     Example: `#axis defaultOpts1d = ~1` *)
  val defaultOpts1d : opts1d

  (* Default N-D transform options (`s = NONE`, `axes = NONE`, `norm = Backward`, `limits = FftError.defaultLimits`).

     Example: `#norm defaultOptsNd = Backward` *)
  val defaultOptsNd : optsNd

  (* ---- Complex-to-Complex (`C128` and `C64`) ---- *)

  (* `fft x` computes the 1-D forward DFT along the last axis of `x` with `Backward` normalization.

     Equivalents: `numpy.fft.fft`, `scipy.fft.fft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fft : Tensor.c128 -> Tensor.c128

  (* `ifft x` computes the 1-D inverse DFT along the last axis of `x` with `Backward` normalization.

     Equivalents: `numpy.fft.ifft`, `scipy.fft.ifft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifft : Tensor.c128 -> Tensor.c128

  (* `fftOpts opts x` computes the 1-D forward DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fftOpts : opts1d -> Tensor.c128 -> Tensor.c128

  (* `ifftOpts opts x` computes the 1-D inverse DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifftOpts : opts1d -> Tensor.c128 -> Tensor.c128

  (* `fft2 x` computes the 2-D forward DFT over the last two axes of `x`.

     Equivalents: `numpy.fft.fft2`, `scipy.fft.fft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fft2 : Tensor.c128 -> Tensor.c128

  (* `ifft2 x` computes the 2-D inverse DFT over the last two axes of `x`.

     Equivalents: `numpy.fft.ifft2`, `scipy.fft.ifft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifft2 : Tensor.c128 -> Tensor.c128

  (* `fftn opts x` computes the N-D forward DFT of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `numpy.fft.fftn`, `scipy.fft.fftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val fftn : optsNd -> Tensor.c128 -> Tensor.c128

  (* `ifftn opts x` computes the N-D inverse DFT of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `numpy.fft.ifftn`, `scipy.fft.ifftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val ifftn : optsNd -> Tensor.c128 -> Tensor.c128

  (* `fftC64 x` computes the 1-D forward DFT of single-precision complex tensor `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fftC64 : Tensor.c64 -> Tensor.c64

  (* `ifftC64 x` computes the 1-D inverse DFT of single-precision complex tensor `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifftC64 : Tensor.c64 -> Tensor.c64

  (* `fftOptsC64 opts x` computes the 1-D forward DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fftOptsC64 : opts1d -> Tensor.c64 -> Tensor.c64

  (* `ifftOptsC64 opts x` computes the 1-D inverse DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifftOptsC64 : opts1d -> Tensor.c64 -> Tensor.c64

  (* `fftnC64 opts x` computes the N-D forward DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val fftnC64 : optsNd -> Tensor.c64 -> Tensor.c64

  (* `ifftnC64 opts x` computes the N-D inverse DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val ifftnC64 : optsNd -> Tensor.c64 -> Tensor.c64

  (* ---- Real-to-Complex & Complex-to-Real (`F64 <-> C128` and `F32 <-> C64`) ---- *)

  (* `rfft x` computes the 1-D real-to-complex forward DFT along the last axis of `x`.

     Equivalents: `numpy.fft.rfft`, `scipy.fft.rfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfft : Tensor.f64 -> Tensor.c128

  (* `irfft nOpt z` computes the 1-D complex-to-real inverse DFT along the last axis, defaulting to length `2 * (m - 1)`.

     Equivalents: `numpy.fft.irfft`, `scipy.fft.irfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfft : int option -> Tensor.c128 -> Tensor.f64

  (* `rfftOpts opts x` computes the 1-D real-to-complex DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfftOpts : opts1d -> Tensor.f64 -> Tensor.c128

  (* `irfftOpts opts z` computes the 1-D complex-to-real inverse DFT of `z` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfftOpts : opts1d -> Tensor.c128 -> Tensor.f64

  (* `rfft2 x` computes the 2-D real-to-complex DFT over the last two axes of `x`.

     Equivalents: `numpy.fft.rfft2`, `scipy.fft.rfft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfft2 : Tensor.f64 -> Tensor.c128

  (* `irfft2 sOpt z` computes the 2-D complex-to-real inverse DFT over the last two axes of `z`.

     Equivalents: `numpy.fft.irfft2`, `scipy.fft.irfft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfft2 : (int * int) option -> Tensor.c128 -> Tensor.f64

  (* `rfftn opts x` computes the N-D real-to-complex DFT of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `numpy.fft.rfftn`, `scipy.fft.rfftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val rfftn : optsNd -> Tensor.f64 -> Tensor.c128

  (* `irfftn opts z` computes the N-D complex-to-real inverse DFT of `z` over `axes` and target sizes `s` in `opts`.

     Equivalents: `numpy.fft.irfftn`, `scipy.fft.irfftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val irfftn : optsNd -> Tensor.c128 -> Tensor.f64

  (* `rfftF32 x` computes the 1-D real-to-complex forward DFT of single-precision tensor `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfftF32 : Tensor.f32 -> Tensor.c64

  (* `irfftF32 nOpt z` computes the 1-D complex-to-real inverse DFT of `z` returning `Tensor.f32`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfftF32 : int option -> Tensor.c64 -> Tensor.f32

  (* `rfftOptsF32 opts x` computes the 1-D real-to-complex DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfftOptsF32 : opts1d -> Tensor.f32 -> Tensor.c64

  (* `irfftOptsF32 opts z` computes the 1-D complex-to-real inverse DFT of `z` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfftOptsF32 : opts1d -> Tensor.c64 -> Tensor.f32

  (* `rfftnF32 opts x` computes the N-D real-to-complex DFT of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val rfftnF32 : optsNd -> Tensor.f32 -> Tensor.c64

  (* `irfftnF32 opts z` computes the N-D complex-to-real inverse DFT of `z` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val irfftnF32 : optsNd -> Tensor.c64 -> Tensor.f32

  (* ---- Hermitian-Symmetric Transforms ---- *)

  (* `hfft opts z` computes the real DFT of a Hermitian-symmetric complex spectrum `z`.

     Equivalents: `numpy.fft.hfft`, `scipy.fft.hfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val hfft : opts1d -> Tensor.c128 -> Tensor.f64

  (* `ihfft opts x` computes the inverse transform of `hfft` returning a Hermitian-symmetric spectrum.

     Equivalents: `numpy.fft.ihfft`, `scipy.fft.ihfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ihfft : opts1d -> Tensor.f64 -> Tensor.c128

  (* `hfftC64 opts z` computes the single-precision real DFT of Hermitian-symmetric spectrum `z`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val hfftC64 : opts1d -> Tensor.c64 -> Tensor.f32

  (* `ihfftF32 opts x` computes the single-precision inverse of `hfftC64` returning `Tensor.c64`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ihfftF32 : opts1d -> Tensor.f32 -> Tensor.c64

  (* ---- Frequency Grids, Shifts & Fast Lengths ---- *)

  (* `fftfreq {n, d}` returns the 1-D DFT sample frequencies of length `n` and sample spacing `d`.

     Equivalents: `numpy.fft.fftfreq`, `scipy.fft.fftfreq`

     Raises: `FftError.FftError` (`FftError.InvalidLength` if `n <= 0`, `FftError.InvalidArgument` if `d = 0.0` or non-finite).

     Example: `Tensor.shape (fftfreq {n = 4, d = 1.0}) = [4]` *)
  val fftfreq : {n : int, d : real} -> Tensor.f64

  (* `rfftfreq {n, d}` returns the 1-D non-negative `rfft` sample frequencies of length `n div 2 + 1`.

     Equivalents: `numpy.fft.rfftfreq`, `scipy.fft.rfftfreq`

     Raises: `FftError.FftError` (`FftError.InvalidLength` if `n <= 0`, `FftError.InvalidArgument` if `d = 0.0` or non-finite).

     Example: `Tensor.shape (rfftfreq {n = 4, d = 1.0}) = [3]` *)
  val rfftfreq : {n : int, d : real} -> Tensor.f64

  (* `fftshift axesOpt x` shifts zero-frequency components to the center along `axesOpt` (or all axes if `NONE`).

     Equivalents: `numpy.fft.fftshift`, `scipy.fft.fftshift`

     Raises: `FftError.FftError` (`FftError.InvalidAxis`).

     Example: `Tensor.toList (fftshift NONE (Tensor.fromList TensorDtype.i64 ([4], [0, 1, 2, 3]))) = [2, 3, 0, 1]` *)
  val fftshift : int list option -> 'a Tensor.t -> 'a Tensor.t

  (* `ifftshift axesOpt x` inverts `fftshift` along `axesOpt` (or all axes if `NONE`).

     Equivalents: `numpy.fft.ifftshift`, `scipy.fft.ifftshift`

     Raises: `FftError.FftError` (`FftError.InvalidAxis`).

     Example: `Tensor.toList (ifftshift NONE (Tensor.fromList TensorDtype.i64 ([5], [3, 4, 0, 1, 2]))) = [0, 1, 2, 3, 4]` *)
  val ifftshift : int list option -> 'a Tensor.t -> 'a Tensor.t

  (* `nextFastLen n` returns the smallest 5-smooth integer `>= n` for efficient FFT padding.

     Equivalents: `scipy.fft.next_fast_len`

     Raises: `FftError.FftError` (`FftError.InvalidLength`) if `n < 0`.

     Example: `nextFastLen 7 = 8` *)
  val nextFastLen : int -> int

  (* `prevFastLen n` returns the largest 5-smooth integer `<= n`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`) if `n <= 0`.

     Example: `prevFastLen 7 = 6` *)
  val prevFastLen : int -> int
end
