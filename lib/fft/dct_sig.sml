(* Discrete Cosine and Sine Transforms (DCT I-IV, DST I-IV) in 1-D, 2-D,
   and N-D over `F64` and `F32` tensors, plus 50%-overlap TDAC Modified Discrete
   Cosine Transform (`mdct`, `imdct`, `mdctFrames`, `imdctFrames`).

   Equivalents: `scipy.fft.{dct,idct,dst,idst}`, FFTW `fftw_plan_r2r`
   (`REDFT00/10/01/11`, `RODFT00/10/01/11`), and Rust `rustdct`.

   Area: Numerical computing and statistics *)
signature DCT =
sig
  (* Trigonometric transform family type selector (Types I through IV). *)
  datatype kind =
      Type1 (* Type-I DCT/DST (even/odd symmetry around endpoints; DCT-I requires `n >= 2`). *)
    | Type2 (* Type-II DCT/DST (standard half-sample symmetric/antisymmetric transform). *)
    | Type3 (* Type-III DCT/DST (exact transpose/inverse of Type-II). *)
    | Type4 (* Type-IV DCT/DST (half-sample shifted, self-inverse under `Ortho`). *)

  (* Normalization convention shared with `FftPlan.norm`. *)
  datatype norm = datatype FftPlan.norm

  (* Analysis/synthesis window selector for 50%-overlap TDAC MDCT/IMDCT. *)
  datatype mdct_window =
      MdctSine                 (* Sine Princen-Bradley window `sin(pi * (n + 0.5) / (2*M))`. *)
    | MdctKbd of real          (* Kaiser-Bessel-Derived window with Kaiser shape parameter `beta >= 0`. *)
    | MdctVorbis               (* Vorbis window `sin(pi/2 * sin^2(pi * (n + 0.5) / (2*M)))`. *)
    | MdctCustom of Tensor.f64 (* Caller-supplied 1-D window tensor of length `2 * M`. *)

  (* Options for 1-D DCT/DST transforms specifying `kind`, optional length `n`, `axis`, `norm`, and `limits`. *)
  type opts1d = {
    kind : kind,
    n : int option,
    axis : int,
    norm : norm,
    limits : FftError.limits
  }

  (* Options for N-D DCT/DST transforms specifying `kind`, optional lengths `s`, `axes`, `norm`, and `limits`. *)
  type optsNd = {
    kind : kind,
    s : int list option,
    axes : int list option,
    norm : norm,
    limits : FftError.limits
  }

  (* Default 1-D transform options (`kind = Type2`, `n = NONE`, `axis = ~1`, `norm = Backward`, `limits = FftError.defaultLimits`).

     Example: `#kind defaultOpts1d = Type2` *)
  val defaultOpts1d : opts1d

  (* Default N-D transform options (`kind = Type2`, `s = NONE`, `axes = NONE`, `norm = Backward`, `limits = FftError.defaultLimits`).

     Example: `#norm defaultOptsNd = Backward` *)
  val defaultOptsNd : optsNd

  (* ---- Discrete Cosine Transforms (`F64` and `F32`) ---- *)

  (* `dct x` computes the 1-D Type-II forward DCT along the last axis of `x` with `Backward` normalization.

     Equivalents: `scipy.fft.dct`, FFTW `FFTW_REDFT10`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (dct (Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]))) = [4]` *)
  val dct : Tensor.f64 -> Tensor.f64

  (* `idct x` computes the 1-D Type-II inverse DCT along the last axis of `x` with `Backward` normalization.

     Equivalents: `scipy.fft.idct`, FFTW `FFTW_REDFT01`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idct : Tensor.f64 -> Tensor.f64

  (* `dctOpts opts x` computes the 1-D forward DCT (Types I-IV) of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dctOpts : opts1d -> Tensor.f64 -> Tensor.f64

  (* `idctOpts opts x` computes the 1-D inverse DCT (Types I-IV) of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idctOpts : opts1d -> Tensor.f64 -> Tensor.f64

  (* `dct2 x` computes the 2-D Type-II forward DCT over the last two axes of `x`.

     Equivalents: `scipy.fft.dctn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dct2 : Tensor.f64 -> Tensor.f64

  (* `idct2 x` computes the 2-D Type-II inverse DCT over the last two axes of `x`.

     Equivalents: `scipy.fft.idctn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idct2 : Tensor.f64 -> Tensor.f64

  (* `dctn opts x` computes the N-D forward DCT of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `scipy.fft.dctn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dctn : optsNd -> Tensor.f64 -> Tensor.f64

  (* `idctn opts x` computes the N-D inverse DCT of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `scipy.fft.idctn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idctn : optsNd -> Tensor.f64 -> Tensor.f64

  (* `dctF32 x` computes the 1-D Type-II forward DCT of single-precision tensor `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dctF32 : Tensor.f32 -> Tensor.f32

  (* `idctF32 x` computes the 1-D Type-II inverse DCT of single-precision tensor `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idctF32 : Tensor.f32 -> Tensor.f32

  (* `dctOptsF32 opts x` computes the 1-D forward DCT of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dctOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32

  (* `idctOptsF32 opts x` computes the 1-D inverse DCT of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idctOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32

  (* `dctnF32 opts x` computes the N-D forward DCT of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dctnF32 : optsNd -> Tensor.f32 -> Tensor.f32

  (* `idctnF32 opts x` computes the N-D inverse DCT of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idctnF32 : optsNd -> Tensor.f32 -> Tensor.f32

  (* ---- Discrete Sine Transforms (`F64` and `F32`) ---- *)

  (* `dst x` computes the 1-D Type-II forward DST along the last axis of `x` with `Backward` normalization.

     Equivalents: `scipy.fft.dst`, FFTW `FFTW_RODFT10`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (dst (Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]))) = [4]` *)
  val dst : Tensor.f64 -> Tensor.f64

  (* `idst x` computes the 1-D Type-II inverse DST along the last axis of `x` with `Backward` normalization.

     Equivalents: `scipy.fft.idst`, FFTW `FFTW_RODFT01`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idst : Tensor.f64 -> Tensor.f64

  (* `dstOpts opts x` computes the 1-D forward DST (Types I-IV) of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dstOpts : opts1d -> Tensor.f64 -> Tensor.f64

  (* `idstOpts opts x` computes the 1-D inverse DST (Types I-IV) of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idstOpts : opts1d -> Tensor.f64 -> Tensor.f64

  (* `dst2 x` computes the 2-D Type-II forward DST over the last two axes of `x`.

     Equivalents: `scipy.fft.dstn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dst2 : Tensor.f64 -> Tensor.f64

  (* `idst2 x` computes the 2-D Type-II inverse DST over the last two axes of `x`.

     Equivalents: `scipy.fft.idstn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idst2 : Tensor.f64 -> Tensor.f64

  (* `dstn opts x` computes the N-D forward DST of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `scipy.fft.dstn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dstn : optsNd -> Tensor.f64 -> Tensor.f64

  (* `idstn opts x` computes the N-D inverse DST of `x` over `axes` and target sizes `s` in `opts`.

     Equivalents: `scipy.fft.idstn`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idstn : optsNd -> Tensor.f64 -> Tensor.f64

  (* `dstF32 x` computes the 1-D Type-II forward DST of single-precision tensor `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dstF32 : Tensor.f32 -> Tensor.f32

  (* `idstF32 x` computes the 1-D Type-II inverse DST of single-precision tensor `x` along its last axis.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idstF32 : Tensor.f32 -> Tensor.f32

  (* `dstOptsF32 opts x` computes the 1-D forward DST of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dstOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32

  (* `idstOptsF32 opts x` computes the 1-D inverse DST of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idstOptsF32 : opts1d -> Tensor.f32 -> Tensor.f32

  (* `dstnF32 opts x` computes the N-D forward DST of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dstnF32 : optsNd -> Tensor.f32 -> Tensor.f32

  (* `idstnF32 opts x` computes the N-D inverse DST of single-precision tensor `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idstnF32 : optsNd -> Tensor.f32 -> Tensor.f32

  (* ---- Modified Discrete Cosine Transform (`MDCT` / `IMDCT`, 50%-Overlap TDAC) ---- *)

  (* `mdct win x` applies window `win` and computes the MDCT along the last axis (`2 * M -> M`) via Malvar DCT-IV folding.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.ShapeMismatch`). *)
  val mdct : mdct_window -> Tensor.f64 -> Tensor.f64

  (* `imdct win coeffs` computes the IMDCT along the last axis (`M -> 2 * M`) and applies synthesis window `win`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.ShapeMismatch`). *)
  val imdct : mdct_window -> Tensor.f64 -> Tensor.f64

  (* `mdctFrames (win, frameLen) x` pads `x` and computes 50%-overlapping MDCT frames of size `frameLen = 2 * M` (`(..., L) -> (..., numFrames, M)`).

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val mdctFrames : mdct_window * int -> Tensor.f64 -> Tensor.f64

  (* `imdctFrames (win, frameLen) frames` overlap-adds 50%-overlapping IMDCT frames (`(..., numFrames, M) -> (..., (numFrames - 1) * M)`) with exact TDAC.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val imdctFrames : mdct_window * int -> Tensor.f64 -> Tensor.f64
end
