(* NAG Mark 31.1 Chapter C09 compatibility facade.

   Implements: NAG_C09 *)
structure NagC09 :> NAG_C09 =
struct
  type family = Wavelet.family
  type border_mode = Wavelet.border_mode
  type cwt_wavelet = Wavelet.cwt_wavelet
  type filter_bank = Wavelet.filter_bank
  type dwt2_coeffs = Wavelet.dwt2_coeffs
  type detail2 = Wavelet.detail2
  type 'a dwt3_coeffs = 'a Wavelet.dwt3_coeffs
  type 'a detail3 = 'a Wavelet.detail3
  type wp2_tree = Wavelet.wp2_tree
  type entropy_kind = Wavelet.entropy_kind

  val c09aa = Wavelet.filters
  val nag_wavelet_filters = Wavelet.filters

  val c09ba = Wavelet.cwt
  val nag_cwt_1d = Wavelet.cwt

  val c09ca = Wavelet.dwt
  val nag_dwt_1d = Wavelet.dwt

  val c09cb = Wavelet.idwt
  val nag_idwt_1d = Wavelet.idwt

  val c09cc = Wavelet.wavedec
  val nag_wavedec_1d = Wavelet.wavedec

  val c09cd = Wavelet.waverec
  val nag_waverec_1d = Wavelet.waverec

  val c09da = Wavelet.modwt1d
  val nag_modwt_1d = Wavelet.modwt1d

  val c09db = Wavelet.imodwt1d
  val nag_imodwt_1d = Wavelet.imodwt1d

  val c09ea = Wavelet.dwt2
  val nag_dwt_2d = Wavelet.dwt2

  val c09eb = Wavelet.idwt2
  val nag_idwt_2d = Wavelet.idwt2

  val c09ec = Wavelet.wavedec2
  val nag_wavedec_2d = Wavelet.wavedec2

  val c09ed = Wavelet.waverec2
  val nag_waverec_2d = Wavelet.waverec2

  val c09ee = Wavelet.modwt2d
  val nag_modwt_2d = Wavelet.modwt2d

  val c09ef = Wavelet.imodwt2d
  val nag_imodwt_2d = Wavelet.imodwt2d

  fun c09fa opts x = Wavelet.dwt3d opts x
  fun nag_dwt_3d opts x = Wavelet.dwt3d opts x

  fun c09fb opts cs = Wavelet.idwt3d opts cs
  fun nag_idwt_3d opts cs = Wavelet.idwt3d opts cs

  fun c09fc opts x = Wavelet.wavedec3 opts x
  fun nag_wavedec_3d opts x = Wavelet.wavedec3 opts x

  fun c09fd opts cs = Wavelet.waverec3 opts cs
  fun nag_waverec_3d opts cs = Wavelet.waverec3 opts cs

  val c09ga = Wavelet.wpdec2
  val nag_wpdec_2d = Wavelet.wpdec2

  val c09gb = Wavelet.wprec2
  val nag_wprec_2d = Wavelet.wprec2

  val c09gc = Wavelet.wpBestBasis2
  val nag_wp_best_basis_2d = Wavelet.wpBestBasis2

  val c09ha = Wavelet.liftingForward53
  val nag_lifting_forward_53 = Wavelet.liftingForward53

  val c09hb = Wavelet.liftingInverse53
  val nag_lifting_inverse_53 = Wavelet.liftingInverse53

  val c09hc = Wavelet.liftingForward97
  val nag_lifting_forward_97 = Wavelet.liftingForward97

  val c09hd = Wavelet.liftingInverse97
  val nag_lifting_inverse_97 = Wavelet.liftingInverse97
end
