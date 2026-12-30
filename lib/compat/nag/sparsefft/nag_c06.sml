(* NAG Mark 31.1 Chapter C06 compatibility facade.

   Implements: NAG_C06 *)
structure NagC06 :> NAG_C06 =
struct
  type opts1d = Fft.opts1d
  type optsNd = Fft.optsNd
  type dct_opts1d = Dct.opts1d
  type fgt_options = Fgt.options

  val c06pa = Fft.rfft
  val nag_fft_real_1d = Fft.rfft

  val c06pb = Fft.irfft
  val nag_ifft_hermitian_1d = Fft.irfft

  fun c06pc {forward} z = if forward then Fft.fft z else Fft.ifft z
  val nag_fft_complex_1d = c06pc

  val c06pe = Fft.rfftOpts
  val nag_fft_real_multi_1d = Fft.rfftOpts

  fun c06pf {forward, opts} z =
    if forward then Fft.fftOpts opts z else Fft.ifftOpts opts z
  val nag_fft_complex_multi_1d = c06pf

  fun c06pq {forward} z = if forward then Fft.fft2 z else Fft.ifft2 z
  val nag_fft_complex_2d = c06pq

  fun c06pu {forward, opts} z =
    if forward then Fft.fftn opts z else Fft.ifftn opts z
  val nag_fft_complex_nd = c06pu

  val c06pv = Fft.rfftn
  val nag_fft_real_nd = Fft.rfftn

  val c06pw = Fft.irfftn
  val nag_ifft_real_nd = Fft.irfftn

  fun c06fk ab = FftConv.convolve FftConv.Circular ab
  val nag_circular_convolution = c06fk

  fun c06fl ab = FftConv.correlate FftConv.Circular ab
  val nag_circular_correlation = c06fl

  val c06ha = Dct.dstOpts
  val nag_dst_1d = Dct.dstOpts

  val c06hb = Dct.dctOpts
  val nag_dct_1d = Dct.dctOpts

  val qwaveOpts : dct_opts1d = {
    kind = Dct.Type4, n = NONE, axis = ~1, norm = FftPlan.Ortho, limits = FftError.defaultLimits
  }

  fun c06hc x = Dct.dstOpts qwaveOpts x
  val nag_qwave_dst = c06hc

  fun c06hd x = Dct.dctOpts qwaveOpts x
  val nag_qwave_dct = c06hd

  val c06sa = Fgt.evaluate
  val nag_fast_gauss_transform = Fgt.evaluate

  val c06sb = Fgt.evaluateDirect
  val nag_fast_gauss_transform_direct = Fgt.evaluateDirect
end
