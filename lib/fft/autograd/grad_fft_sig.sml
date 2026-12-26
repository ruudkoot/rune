(* Differentiable Fourier, trigonometric, STFT, Mel, FFT convolution, and
   wavelet primitives over native complex and real `lib/autograd` variables.

   Supports both first-order and higher-order (`withCreateGraph true`, `hvp`,
   `hessian`) conjugate-Wirtinger reverse-mode differentiation via
   `Autograd.customVjpHigherOrder`.

   Equivalents: `torch.fft`, `jax.numpy.fft`, `ChainRules.jl`

   Area: Numerical computing and statistics *)
signature GRAD_FFT =
sig
  (* Configuration for `logMelSpectrogram` specifying Mel spectrogram options, reference power, floor, and dynamic-range clamp. *)
  type log_mel_opts = {
    mel : Stft.mel_spectrogram_opts,
    refVal : real,
    amin : real,
    topDb : real option
  }

  (* Default `logMelSpectrogram` options (`refVal = 1.0`, `amin = 1.0e~10`, `topDb = SOME 80.0`).

     Example: `#amin defaultLogMelOpts > 0.0` *)
  val defaultLogMelOpts : log_mel_opts

  (* ---- Complex-to-Complex Differentiable FFTs (`C128` and `C64`) ---- *)

  (* `fft x` computes the differentiable 1-D forward DFT along the last axis of `x` (`Backward` norm).

     Equivalents: `torch.fft.fft`, `jax.numpy.fft.fft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (Autograd.primal (fft (Autograd.const (Tensor.zeros TensorDtype.c128 [4])))) = [4]` *)
  val fft : Autograd.c128 -> Autograd.c128

  (* `ifft x` computes the differentiable 1-D inverse DFT along the last axis of `x` (`Backward` norm).

     Equivalents: `torch.fft.ifft`, `jax.numpy.fft.ifft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifft : Autograd.c128 -> Autograd.c128

  (* `fftOpts opts x` computes the differentiable 1-D forward DFT of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fftOpts : Fft.opts1d -> Autograd.c128 -> Autograd.c128

  (* `ifftOpts opts x` computes the differentiable 1-D inverse DFT of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifftOpts : Fft.opts1d -> Autograd.c128 -> Autograd.c128

  (* `fft2 x` computes the differentiable 2-D forward DFT over the last two axes of `x`.

     Equivalents: `torch.fft.fft2`, `jax.numpy.fft.fft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fft2 : Autograd.c128 -> Autograd.c128

  (* `ifft2 x` computes the differentiable 2-D inverse DFT over the last two axes of `x`.

     Equivalents: `torch.fft.ifft2`, `jax.numpy.fft.ifft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifft2 : Autograd.c128 -> Autograd.c128

  (* `fftn opts x` computes the differentiable N-D forward DFT of `x` over `axes` and `s` in `opts`.

     Equivalents: `torch.fft.fftn`, `jax.numpy.fft.fftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val fftn : Fft.optsNd -> Autograd.c128 -> Autograd.c128

  (* `ifftn opts x` computes the differentiable N-D inverse DFT of `x` over `axes` and `s` in `opts`.

     Equivalents: `torch.fft.ifftn`, `jax.numpy.fft.ifftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val ifftn : Fft.optsNd -> Autograd.c128 -> Autograd.c128

  (* `fftC64 x` computes the differentiable 1-D forward DFT of `c64` variable `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fftC64 : Autograd.c64 -> Autograd.c64

  (* `ifftC64 x` computes the differentiable 1-D inverse DFT of `c64` variable `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifftC64 : Autograd.c64 -> Autograd.c64

  (* `fftOptsC64 opts x` computes the differentiable 1-D forward DFT of `c64` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fftOptsC64 : Fft.opts1d -> Autograd.c64 -> Autograd.c64

  (* `ifftOptsC64 opts x` computes the differentiable 1-D inverse DFT of `c64` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifftOptsC64 : Fft.opts1d -> Autograd.c64 -> Autograd.c64

  (* `fftnC64 opts x` computes the differentiable N-D forward DFT of `c64` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val fftnC64 : Fft.optsNd -> Autograd.c64 -> Autograd.c64

  (* `ifftnC64 opts x` computes the differentiable N-D inverse DFT of `c64` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val ifftnC64 : Fft.optsNd -> Autograd.c64 -> Autograd.c64

  (* ---- Real-to-Complex & Complex-to-Real Differentiable FFTs ---- *)

  (* `rfft x` computes the differentiable 1-D real-to-complex forward DFT along the last axis of `x`.

     Equivalents: `torch.fft.rfft`, `jax.numpy.fft.rfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (Autograd.primal (rfft (Autograd.const (Tensor.zeros TensorDtype.f64 [6])))) = [4]` *)
  val rfft : Autograd.f64 -> Autograd.c128

  (* `irfft nOpt z` computes the differentiable 1-D complex-to-real inverse DFT along the last axis of `z`.

     Equivalents: `torch.fft.irfft`, `jax.numpy.fft.irfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfft : int option -> Autograd.c128 -> Autograd.f64

  (* `rfftOpts opts x` computes the differentiable 1-D real-to-complex DFT of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfftOpts : Fft.opts1d -> Autograd.f64 -> Autograd.c128

  (* `irfftOpts opts z` computes the differentiable 1-D complex-to-real inverse DFT of `z` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfftOpts : Fft.opts1d -> Autograd.c128 -> Autograd.f64

  (* `rfft2 x` computes the differentiable 2-D real-to-complex DFT over the last two axes of `x`.

     Equivalents: `torch.fft.rfft2`, `jax.numpy.fft.rfft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfft2 : Autograd.f64 -> Autograd.c128

  (* `irfft2 sOpt z` computes the differentiable 2-D complex-to-real inverse DFT over the last two axes of `z`.

     Equivalents: `torch.fft.irfft2`, `jax.numpy.fft.irfft2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfft2 : (int * int) option -> Autograd.c128 -> Autograd.f64

  (* `rfftn opts x` computes the differentiable N-D real-to-complex DFT of `x` using `opts`.

     Equivalents: `torch.fft.rfftn`, `jax.numpy.fft.rfftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val rfftn : Fft.optsNd -> Autograd.f64 -> Autograd.c128

  (* `irfftn opts z` computes the differentiable N-D complex-to-real inverse DFT of `z` using `opts`.

     Equivalents: `torch.fft.irfftn`, `jax.numpy.fft.irfftn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val irfftn : Fft.optsNd -> Autograd.c128 -> Autograd.f64

  (* `rfftF32 x` computes the differentiable 1-D real-to-complex DFT of `f32` variable `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfftF32 : Autograd.f32 -> Autograd.c64

  (* `irfftF32 nOpt z` computes the differentiable 1-D complex-to-real inverse DFT of `c64` variable `z`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfftF32 : int option -> Autograd.c64 -> Autograd.f32

  (* `rfftOptsF32 opts x` computes the differentiable 1-D real-to-complex DFT of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val rfftOptsF32 : Fft.opts1d -> Autograd.f32 -> Autograd.c64

  (* `irfftOptsF32 opts z` computes the differentiable 1-D complex-to-real inverse DFT of `c64` variable `z` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val irfftOptsF32 : Fft.opts1d -> Autograd.c64 -> Autograd.f32

  (* `rfftnF32 opts x` computes the differentiable N-D real-to-complex DFT of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val rfftnF32 : Fft.optsNd -> Autograd.f32 -> Autograd.c64

  (* `irfftnF32 opts z` computes the differentiable N-D complex-to-real inverse DFT of `c64` variable `z` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val irfftnF32 : Fft.optsNd -> Autograd.c64 -> Autograd.f32

  (* ---- Differentiable Hermitian-Symmetric Transforms ---- *)

  (* `hfft opts z` computes the differentiable real DFT of Hermitian-symmetric `c128` spectrum `z`.

     Equivalents: `torch.fft.hfft`, `jax.numpy.fft.hfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val hfft : Fft.opts1d -> Autograd.c128 -> Autograd.f64

  (* `ihfft opts x` computes the differentiable inverse of `hfft` returning a Hermitian-symmetric spectrum.

     Equivalents: `torch.fft.ihfft`, `jax.numpy.fft.ihfft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ihfft : Fft.opts1d -> Autograd.f64 -> Autograd.c128

  (* `hfftC64 opts z` computes the differentiable single-precision real DFT of Hermitian-symmetric `c64` spectrum `z`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val hfftC64 : Fft.opts1d -> Autograd.c64 -> Autograd.f32

  (* `ihfftF32 opts x` computes the differentiable single-precision inverse of `hfftC64`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ihfftF32 : Fft.opts1d -> Autograd.f32 -> Autograd.c64

  (* ---- Differentiable Discrete Cosine & Sine Transforms (`F64` and `F32`) ---- *)

  (* `dct x` computes the differentiable 1-D Type-II forward DCT along the last axis of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (Autograd.primal (dct (Autograd.const (Tensor.ones TensorDtype.f64 [4])))) = [4]` *)
  val dct : Autograd.f64 -> Autograd.f64

  (* `idct x` computes the differentiable 1-D Type-II inverse DCT along the last axis of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idct : Autograd.f64 -> Autograd.f64

  (* `dctOpts opts x` computes the differentiable 1-D forward DCT (Types I-IV) of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dctOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64

  (* `idctOpts opts x` computes the differentiable 1-D inverse DCT (Types I-IV) of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idctOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64

  (* `dct2 x` computes the differentiable 2-D Type-II forward DCT over the last two axes of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dct2 : Autograd.f64 -> Autograd.f64

  (* `idct2 x` computes the differentiable 2-D Type-II inverse DCT over the last two axes of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idct2 : Autograd.f64 -> Autograd.f64

  (* `dctn opts x` computes the differentiable N-D forward DCT of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dctn : Dct.optsNd -> Autograd.f64 -> Autograd.f64

  (* `idctn opts x` computes the differentiable N-D inverse DCT of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idctn : Dct.optsNd -> Autograd.f64 -> Autograd.f64

  (* `dctF32 x` computes the differentiable 1-D Type-II forward DCT of `f32` variable `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dctF32 : Autograd.f32 -> Autograd.f32

  (* `idctF32 x` computes the differentiable 1-D Type-II inverse DCT of `f32` variable `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idctF32 : Autograd.f32 -> Autograd.f32

  (* `dctOptsF32 opts x` computes the differentiable 1-D forward DCT of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dctOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32

  (* `idctOptsF32 opts x` computes the differentiable 1-D inverse DCT of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idctOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32

  (* `dctnF32 opts x` computes the differentiable N-D forward DCT of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dctnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32

  (* `idctnF32 opts x` computes the differentiable N-D inverse DCT of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idctnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32

  (* `dst x` computes the differentiable 1-D Type-II forward DST along the last axis of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (Autograd.primal (dst (Autograd.const (Tensor.ones TensorDtype.f64 [4])))) = [4]` *)
  val dst : Autograd.f64 -> Autograd.f64

  (* `idst x` computes the differentiable 1-D Type-II inverse DST along the last axis of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idst : Autograd.f64 -> Autograd.f64

  (* `dstOpts opts x` computes the differentiable 1-D forward DST (Types I-IV) of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dstOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64

  (* `idstOpts opts x` computes the differentiable 1-D inverse DST (Types I-IV) of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idstOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64

  (* `dst2 x` computes the differentiable 2-D Type-II forward DST over the last two axes of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dst2 : Autograd.f64 -> Autograd.f64

  (* `idst2 x` computes the differentiable 2-D Type-II inverse DST over the last two axes of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idst2 : Autograd.f64 -> Autograd.f64

  (* `dstn opts x` computes the differentiable N-D forward DST of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dstn : Dct.optsNd -> Autograd.f64 -> Autograd.f64

  (* `idstn opts x` computes the differentiable N-D inverse DST of `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idstn : Dct.optsNd -> Autograd.f64 -> Autograd.f64

  (* `dstF32 x` computes the differentiable 1-D Type-II forward DST of `f32` variable `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dstF32 : Autograd.f32 -> Autograd.f32

  (* `idstF32 x` computes the differentiable 1-D Type-II inverse DST of `f32` variable `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idstF32 : Autograd.f32 -> Autograd.f32

  (* `dstOptsF32 opts x` computes the differentiable 1-D forward DST of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dstOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32

  (* `idstOptsF32 opts x` computes the differentiable 1-D inverse DST of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idstOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32

  (* `dstnF32 opts x` computes the differentiable N-D forward DST of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dstnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32

  (* `idstnF32 opts x` computes the differentiable N-D inverse DST of `f32` variable `x` using `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idstnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32

  (* ---- Differentiable STFT, ISTFT & Mel Spectrograms ---- *)

  (* `stft opts x` computes the differentiable Short-Time Fourier Transform of `x` (`[..., L] -> [..., nBins, numFrames]`).

     Equivalents: `torch.stft`, `jax.scipy.signal.stft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val stft : Stft.stft_opts -> Autograd.f64 -> Autograd.c128

  (* `istft opts z` computes the differentiable inverse Short-Time Fourier Transform of `z` (`[..., nBins, numFrames] -> [..., L]`).

     Equivalents: `torch.istft`, `jax.scipy.signal.istft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val istft : Stft.istft_opts -> Autograd.c128 -> Autograd.f64

  (* `melSpectrogram opts x` computes the differentiable Mel spectrogram `[..., nMels, numFrames]` of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val melSpectrogram : Stft.mel_spectrogram_opts -> Autograd.f64 -> Autograd.f64

  (* `logMelSpectrogram opts x` computes the differentiable log-decibel Mel spectrogram `[..., nMels, numFrames]` of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val logMelSpectrogram : log_mel_opts -> Autograd.f64 -> Autograd.f64

  (* ---- Differentiable FFT Convolution ---- *)

  (* `fftConvolve mode (a, b)` computes the differentiable N-D FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (Autograd.primal (fftConvolve FftConv.Full (Autograd.const (Tensor.ones TensorDtype.f64 [3]), Autograd.const (Tensor.ones TensorDtype.f64 [2])))) = [4]` *)
  val fftConvolve : FftConv.conv_mode -> Autograd.f64 * Autograd.f64 -> Autograd.f64

  (* `fftConvolve2d mode (a, b)` computes the differentiable 2-D FFT convolution of `a` and `b` under `mode`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val fftConvolve2d : FftConv.conv_mode -> Autograd.f64 * Autograd.f64 -> Autograd.f64

  (* ---- Differentiable Discrete Wavelet Transforms ---- *)

  (* `dwt opts x` computes the differentiable single-level 1-D DWT along the last axis of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val dwt : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits}
            -> Autograd.f64 -> {cA : Autograd.f64, cD : Autograd.f64}

  (* `idwt opts {cA, cD}` computes the differentiable single-level 1-D inverse DWT from `cA` and `cD`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val idwt : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits}
             -> {cA : Autograd.f64 option, cD : Autograd.f64 option} -> Autograd.f64

  (* `wavedec opts x` computes the differentiable multilevel 1-D DWT returning `[cA_n, cD_n, ..., cD_1]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val wavedec : {wavelet : Wavelet.family, mode : Wavelet.border_mode, level : int option, limits : FftError.limits}
                -> Autograd.f64 -> Autograd.f64 list

  (* `waverec opts coeffs` computes the differentiable multilevel 1-D inverse DWT from `[cA_n, cD_n, ..., cD_1]`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val waverec : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits}
                -> Autograd.f64 list -> Autograd.f64
end
