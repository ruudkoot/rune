(* NAG Mark 31.1 Chapter `C06` FFT, DCT/DST, circular convolution/correlation,
   and Fast Gauss Transform (`c06sa`) compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C06` (`c06pa`, `c06pb`, `c06pc`, `c06pe`,
   `c06pf`, `c06pq`, `c06pu`, `c06pv`, `c06fk`, `c06fl`, `c06ha`, `c06hb`,
   `c06hc`, `c06hd`, `c06sa`, `c06sb`); `Fft`, `Dct`, `FftConv`, `Fgt`. *)
signature NAG_C06 =
sig
  (* 1-D FFT options (`Fft.opts1d`). *)
  type opts1d = Fft.opts1d

  (* N-D FFT options (`Fft.optsNd`). *)
  type optsNd = Fft.optsNd

  (* DCT/DST 1-D options (`Dct.opts1d`). *)
  type dct_opts1d = Dct.opts1d

  (* Fast Gauss Transform options (`Fgt.options`). *)
  type fgt_options = Fgt.options

  (* ---- 1-D, 2-D, and N-D Real & Complex FFTs ---- *)

  (* `c06pa x` computes the 1-D forward real-to-complex FFT of `x`.

     Equivalents: NAG `c06pa` (`nag_fft_real_1d`); `Fft.rfft`. *)
  val c06pa : Tensor.f64 -> Tensor.c128

  (* `nag_fft_real_1d x` computes 1-D forward real FFT (`c06pa`). *)
  val nag_fft_real_1d : Tensor.f64 -> Tensor.c128

  (* `c06pb nOpt z` computes the 1-D inverse Hermitian complex-to-real FFT of `z`.

     Equivalents: NAG `c06pb` (`nag_ifft_hermitian_1d`); `Fft.irfft`. *)
  val c06pb : int option -> Tensor.c128 -> Tensor.f64

  (* `nag_ifft_hermitian_1d nOpt z` computes 1-D inverse Hermitian FFT (`c06pb`). *)
  val nag_ifft_hermitian_1d : int option -> Tensor.c128 -> Tensor.f64

  (* `c06pc {forward} z` computes the 1-D complex FFT (forward when `forward = true`, else inverse).

     Equivalents: NAG `c06pc` (`nag_fft_complex_1d`); `Fft.fft` / `Fft.ifft`. *)
  val c06pc : {forward : bool} -> Tensor.c128 -> Tensor.c128

  (* `nag_fft_complex_1d {forward} z` computes 1-D complex FFT (`c06pc`). *)
  val nag_fft_complex_1d : {forward : bool} -> Tensor.c128 -> Tensor.c128

  (* `c06pe opts x` computes batched 1-D real-to-complex FFTs with options `opts`.

     Equivalents: NAG `c06pe` (`nag_fft_real_multi_1d`); `Fft.rfftOpts`. *)
  val c06pe : opts1d -> Tensor.f64 -> Tensor.c128

  (* `nag_fft_real_multi_1d opts x` computes batched 1-D real FFTs (`c06pe`). *)
  val nag_fft_real_multi_1d : opts1d -> Tensor.f64 -> Tensor.c128

  (* `c06pf {forward, opts} z` computes batched 1-D complex FFTs with options `opts`.

     Equivalents: NAG `c06pf` (`nag_fft_complex_multi_1d`); `Fft.fftOpts` / `Fft.ifftOpts`. *)
  val c06pf : {forward : bool, opts : opts1d} -> Tensor.c128 -> Tensor.c128

  (* `nag_fft_complex_multi_1d {forward, opts} z` computes batched 1-D complex FFTs (`c06pf`). *)
  val nag_fft_complex_multi_1d : {forward : bool, opts : opts1d} -> Tensor.c128 -> Tensor.c128

  (* `c06pq {forward} z` computes the 2-D complex FFT over the last two axes of `z`.

     Equivalents: NAG `c06pq` (`nag_fft_complex_2d`); `Fft.fft2` / `Fft.ifft2`. *)
  val c06pq : {forward : bool} -> Tensor.c128 -> Tensor.c128

  (* `nag_fft_complex_2d {forward} z` computes 2-D complex FFT (`c06pq`). *)
  val nag_fft_complex_2d : {forward : bool} -> Tensor.c128 -> Tensor.c128

  (* `c06pu {forward, opts} z` computes the N-D complex FFT of `z`.

     Equivalents: NAG `c06pu` (`nag_fft_complex_nd`); `Fft.fftn` / `Fft.ifftn`. *)
  val c06pu : {forward : bool, opts : optsNd} -> Tensor.c128 -> Tensor.c128

  (* `nag_fft_complex_nd {forward, opts} z` computes N-D complex FFT (`c06pu`). *)
  val nag_fft_complex_nd : {forward : bool, opts : optsNd} -> Tensor.c128 -> Tensor.c128

  (* `c06pv opts x` computes the N-D real-to-complex forward FFT of `x`.

     Equivalents: NAG `c06pv` (`nag_fft_real_nd`); `Fft.rfftn`. *)
  val c06pv : optsNd -> Tensor.f64 -> Tensor.c128

  (* `nag_fft_real_nd opts x` computes N-D real-to-complex FFT (`c06pv`). *)
  val nag_fft_real_nd : optsNd -> Tensor.f64 -> Tensor.c128

  (* `c06pw opts z` computes the N-D complex-to-real inverse FFT of `z`.

     Equivalents: NAG `c06pw` (`nag_ifft_real_nd`); `Fft.irfftn`. *)
  val c06pw : optsNd -> Tensor.c128 -> Tensor.f64

  (* `nag_ifft_real_nd opts z` computes N-D inverse real FFT (`c06pw`). *)
  val nag_ifft_real_nd : optsNd -> Tensor.c128 -> Tensor.f64

  (* ---- Circular Convolution, Correlation & Trigonometric Transforms ---- *)

  (* `c06fk (a, b)` computes the circular convolution of equal-length real tensors `a` and `b`.

     Equivalents: NAG `c06fk` (`nag_circular_convolution`); `FftConv.convolve`. *)
  val c06fk : Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `nag_circular_convolution (a, b)` computes circular convolution (`c06fk`). *)
  val nag_circular_convolution : Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `c06fl (a, b)` computes the circular cross-correlation of equal-length real tensors `a` and `b`.

     Equivalents: NAG `c06fl` (`nag_circular_correlation`); `FftConv.correlate`. *)
  val c06fl : Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `nag_circular_correlation (a, b)` computes circular correlation (`c06fl`). *)
  val nag_circular_correlation : Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `c06ha opts x` computes the 1-D Discrete Sine Transform of `x` with options `opts`.

     Equivalents: NAG `c06ha` (`nag_dst_1d`); `Dct.dstOpts`. *)
  val c06ha : dct_opts1d -> Tensor.f64 -> Tensor.f64

  (* `nag_dst_1d opts x` computes 1-D DST (`c06ha`). *)
  val nag_dst_1d : dct_opts1d -> Tensor.f64 -> Tensor.f64

  (* `c06hb opts x` computes the 1-D Discrete Cosine Transform of `x` with options `opts`.

     Equivalents: NAG `c06hb` (`nag_dct_1d`); `Dct.dctOpts`. *)
  val c06hb : dct_opts1d -> Tensor.f64 -> Tensor.f64

  (* `nag_dct_1d opts x` computes 1-D DCT (`c06hb`). *)
  val nag_dct_1d : dct_opts1d -> Tensor.f64 -> Tensor.f64

  (* `c06hc x` computes the quarter-wave Type-IV Discrete Sine Transform of `x`.

     Equivalents: NAG `c06hc` (`nag_qwave_dst`); `Dct.dstOpts` (`Dct.Type4`). *)
  val c06hc : Tensor.f64 -> Tensor.f64

  (* `nag_qwave_dst x` computes quarter-wave Type-IV DST (`c06hc`). *)
  val nag_qwave_dst : Tensor.f64 -> Tensor.f64

  (* `c06hd x` computes the quarter-wave Type-IV Discrete Cosine Transform of `x`.

     Equivalents: NAG `c06hd` (`nag_qwave_dct`); `Dct.dctOpts` (`Dct.Type4`). *)
  val c06hd : Tensor.f64 -> Tensor.f64

  (* `nag_qwave_dct x` computes quarter-wave Type-IV DCT (`c06hd`). *)
  val nag_qwave_dct : Tensor.f64 -> Tensor.f64

  (* ---- Fast Gauss Transform (`c06sa`) ---- *)

  (* `c06sa opts args` evaluates the Fast Gauss Transform `sum_i q_i exp(-||y_j - x_i||^2 / h^2)`.

     Equivalents: NAG `c06sa` (`nag_fast_gauss_transform`); `Fgt.evaluate`. *)
  val c06sa : fgt_options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64

  (* `nag_fast_gauss_transform opts args` evaluates the Fast Gauss Transform (`c06sa`). *)
  val nag_fast_gauss_transform : fgt_options -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64

  (* `c06sb opts args` evaluates the exact `DotAcc`-compensated direct Gauss transform.

     Equivalents: `Fgt.evaluateDirect`. *)
  val c06sb : {h : real, limits : FftError.limits} -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64

  (* `nag_fast_gauss_transform_direct opts args` evaluates direct Gauss transform (`c06sb`). *)
  val nag_fast_gauss_transform_direct : {h : real, limits : FftError.limits} -> {sources : Tensor.f64, weights : Tensor.f64, targets : Tensor.f64} -> Tensor.f64
end
