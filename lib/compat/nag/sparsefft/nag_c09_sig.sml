(* NAG Mark 31.1 Chapter `C09` 1-D, 2-D, and 3-D wavelet transforms, MODWT,
   CWT, 2-D wavelet packets, and Sweldens lifting compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C09` (`c09aa`, `c09ba`, `c09ca`-`c09cd`,
   `c09da`-`c09db`, `c09ea`-`c09ef`, `c09fa`-`c09fd`); `Wavelet`. *)
signature NAG_C09 =
sig
  (* Discrete wavelet family (`Wavelet.family`, including `Wavelet.Beylkin`). *)
  type family = Wavelet.family

  (* Signal boundary extension mode (`Wavelet.border_mode`). *)
  type border_mode = Wavelet.border_mode

  (* Continuous wavelet family (`Wavelet.cwt_wavelet`). *)
  type cwt_wavelet = Wavelet.cwt_wavelet

  (* Resolved 4-filter analysis/synthesis bank (`Wavelet.filter_bank`). *)
  type filter_bank = Wavelet.filter_bank

  (* 2-D DWT subbands (`Wavelet.dwt2_coeffs`). *)
  type dwt2_coeffs = Wavelet.dwt2_coeffs

  (* 2-D detail subbands (`Wavelet.detail2`). *)
  type detail2 = Wavelet.detail2

  (* 3-D DWT subbands (`'a Wavelet.dwt3_coeffs`). *)
  type 'a dwt3_coeffs = 'a Wavelet.dwt3_coeffs

  (* 3-D detail subbands (`'a Wavelet.detail3`). *)
  type 'a detail3 = 'a Wavelet.detail3

  (* 2-D quadtree wavelet packet handle (`Wavelet.wp2_tree`). *)
  type wp2_tree = Wavelet.wp2_tree

  (* Packet cost entropy selector (`Wavelet.entropy_kind`). *)
  type entropy_kind = Wavelet.entropy_kind

  (* ---- Filter Banks & Continuous Wavelet Transform ---- *)

  (* `c09aa fam` returns the 4-filter decomposition/reconstruction bank for `fam` (including `Beylkin`).

     Equivalents: NAG `c09aa` (`nag_wavelet_filters`); `Wavelet.filters`. *)
  val c09aa : family -> filter_bank

  (* `nag_wavelet_filters fam` returns wavelet filter bank (`c09aa`). *)
  val nag_wavelet_filters : family -> filter_bank

  (* `c09ba opts x` computes the 1-D FFT-accelerated Continuous Wavelet Transform of `x`.

     Equivalents: NAG `c09ba` (`nag_cwt_1d`); `Wavelet.cwt`. *)
  val c09ba : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits} -> Tensor.f64 -> {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}

  (* `nag_cwt_1d opts x` computes 1-D CWT (`c09ba`). *)
  val nag_cwt_1d : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits} -> Tensor.f64 -> {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}

  (* ---- 1-D DWT, Multilevel DWT & MODWT ---- *)

  (* `c09ca opts x` computes the single-level 1-D DWT of `x`.

     Equivalents: NAG `c09ca` (`nag_dwt_1d`); `Wavelet.dwt`. *)
  val c09ca : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}

  (* `nag_dwt_1d opts x` computes single-level 1-D DWT (`c09ca`). *)
  val nag_dwt_1d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}

  (* `c09cb opts coeffs` computes the single-level 1-D inverse DWT.

     Equivalents: NAG `c09cb` (`nag_idwt_1d`); `Wavelet.idwt`. *)
  val c09cb : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64

  (* `nag_idwt_1d opts coeffs` computes single-level 1-D inverse DWT (`c09cb`). *)
  val nag_idwt_1d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64

  (* `c09cc opts x` computes the multilevel 1-D DWT of `x`.

     Equivalents: NAG `c09cc` (`nag_wavedec_1d`); `Wavelet.wavedec`. *)
  val c09cc : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64 list

  (* `nag_wavedec_1d opts x` computes multilevel 1-D DWT (`c09cc`). *)
  val nag_wavedec_1d : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64 list

  (* `c09cd opts coeffs` reconstructs a 1-D signal from multilevel DWT coefficients.

     Equivalents: NAG `c09cd` (`nag_waverec_1d`); `Wavelet.waverec`. *)
  val c09cd : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 list -> Tensor.f64

  (* `nag_waverec_1d opts coeffs` reconstructs multilevel 1-D DWT (`c09cd`). *)
  val nag_waverec_1d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 list -> Tensor.f64

  (* `c09da opts x` computes the 1-D Maximal Overlap DWT (`MODWT`) of `x`.

     Equivalents: NAG `c09da` (`nag_modwt_1d`); `Wavelet.modwt1d`. *)
  val c09da : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : Tensor.f64 list}

  (* `nag_modwt_1d opts x` computes 1-D MODWT (`c09da`). *)
  val nag_modwt_1d : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : Tensor.f64 list}

  (* `c09db opts coeffs` inverts a 1-D MODWT decomposition.

     Equivalents: NAG `c09db` (`nag_imodwt_1d`); `Wavelet.imodwt1d`. *)
  val c09db : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : Tensor.f64 list} -> Tensor.f64

  (* `nag_imodwt_1d opts coeffs` inverts 1-D MODWT (`c09db`). *)
  val nag_imodwt_1d : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : Tensor.f64 list} -> Tensor.f64

  (* ---- 2-D DWT, Multilevel DWT & MODWT ---- *)

  (* `c09ea opts x` computes the single-level 2-D separable DWT of `x`.

     Equivalents: NAG `c09ea` (`nag_dwt_2d`); `Wavelet.dwt2`. *)
  val c09ea : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs

  (* `nag_dwt_2d opts x` computes single-level 2-D DWT (`c09ea`). *)
  val nag_dwt_2d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs

  (* `c09eb opts coeffs` computes the single-level 2-D inverse DWT.

     Equivalents: NAG `c09eb` (`nag_idwt_2d`); `Wavelet.idwt2`. *)
  val c09eb : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64

  (* `nag_idwt_2d opts coeffs` computes single-level 2-D inverse DWT (`c09eb`). *)
  val nag_idwt_2d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64

  (* `c09ec opts x` computes the multilevel 2-D DWT of `x`.

     Equivalents: NAG `c09ec` (`nag_wavedec_2d`); `Wavelet.wavedec2`. *)
  val c09ec : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}

  (* `nag_wavedec_2d opts x` computes multilevel 2-D DWT (`c09ec`). *)
  val nag_wavedec_2d : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}

  (* `c09ed opts coeffs` reconstructs a 2-D image from multilevel DWT coefficients.

     Equivalents: NAG `c09ed` (`nag_waverec_2d`); `Wavelet.waverec2`. *)
  val c09ed : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64

  (* `nag_waverec_2d opts coeffs` reconstructs multilevel 2-D DWT (`c09ed`). *)
  val nag_waverec_2d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64

  (* `c09ee opts x` computes the 2-D Maximal Overlap DWT (`MODWT`) of `x`.

     Equivalents: NAG `c09ee` (`nag_modwt_2d`); `Wavelet.modwt2d`. *)
  val c09ee : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}

  (* `nag_modwt_2d opts x` computes 2-D MODWT (`c09ee`). *)
  val nag_modwt_2d : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}

  (* `c09ef opts coeffs` inverts a 2-D MODWT decomposition.

     Equivalents: NAG `c09ef` (`nag_imodwt_2d`); `Wavelet.imodwt2d`. *)
  val c09ef : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64

  (* `nag_imodwt_2d opts coeffs` inverts 2-D MODWT (`c09ef`). *)
  val nag_imodwt_2d : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64

  (* ---- 3-D DWT & Multilevel DWT (`c09fa`-`c09fd`) ---- *)

  (* `c09fa opts x` computes the single-level 3-D separable DWT of `F64` or `F32` tensor `x`.

     Equivalents: NAG `c09fa` (`nag_dwt_3d`); `Wavelet.dwt3d`. *)
  val c09fa : {wavelet : family, mode : border_mode, limits : FftError.limits} -> 'a Tensor.t -> 'a dwt3_coeffs

  (* `nag_dwt_3d opts x` computes single-level 3-D DWT (`c09fa`). *)
  val nag_dwt_3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> 'a Tensor.t -> 'a dwt3_coeffs

  (* `c09fb opts coeffs` computes the single-level 3-D inverse DWT.

     Equivalents: NAG `c09fb` (`nag_idwt_3d`); `Wavelet.idwt3d`. *)
  val c09fb : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {
    aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option,
    daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option
  } -> 'a Tensor.t

  (* `nag_idwt_3d opts coeffs` computes single-level 3-D inverse DWT (`c09fb`). *)
  val nag_idwt_3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {
    aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option,
    daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option
  } -> 'a Tensor.t

  (* `c09fc opts x` computes the multilevel 3-D DWT of `F64` or `F32` tensor `x`.

     Equivalents: NAG `c09fc` (`nag_wavedec_3d`); `Wavelet.wavedec3`. *)
  val c09fc : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}

  (* `nag_wavedec_3d opts x` computes multilevel 3-D DWT (`c09fc`). *)
  val nag_wavedec_3d : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}

  (* `c09fd opts coeffs` reconstructs a 3-D tensor from multilevel DWT coefficients.

     Equivalents: NAG `c09fd` (`nag_waverec_3d`); `Wavelet.waverec3`. *)
  val c09fd : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t

  (* `nag_waverec_3d opts coeffs` reconstructs multilevel 3-D DWT (`c09fd`). *)
  val nag_waverec_3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t

  (* ---- 2-D Quadtree Wavelet Packets & Sweldens Integer Lifting ---- *)

  (* `c09ga opts x` builds a 2-D quadtree wavelet packet decomposition of `x`.

     Equivalents: `Wavelet.wpdec2`. *)
  val c09ga : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp2_tree

  (* `nag_wpdec_2d opts x` computes 2-D wavelet packet tree (`c09ga`). *)
  val nag_wpdec_2d : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp2_tree

  (* `c09gb tree` reconstructs the 2-D image from quadtree `tree`.

     Equivalents: `Wavelet.wprec2`. *)
  val c09gb : wp2_tree -> Tensor.f64

  (* `nag_wprec_2d tree` reconstructs 2-D wavelet packet tree (`c09gb`). *)
  val nag_wprec_2d : wp2_tree -> Tensor.f64

  (* `c09gc tree ent` selects the optimal 2-D packet basis under entropy `ent`.

     Equivalents: `Wavelet.wpBestBasis2`. *)
  val c09gc : wp2_tree -> entropy_kind -> string list

  (* `nag_wp_best_basis_2d tree ent` selects best 2-D packet basis (`c09gc`). *)
  val nag_wp_best_basis_2d : wp2_tree -> entropy_kind -> string list

  (* `c09ha x` computes the lossless integer-to-integer CDF 5/3 lifting transform of `x`.

     Equivalents: `Wavelet.liftingForward53`. *)
  val c09ha : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}

  (* `nag_lifting_forward_53 x` computes integer CDF 5/3 lifting (`c09ha`). *)
  val nag_lifting_forward_53 : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}

  (* `c09hb pair` inverts the lossless integer CDF 5/3 lifting transform.

     Equivalents: `Wavelet.liftingInverse53`. *)
  val c09hb : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64

  (* `nag_lifting_inverse_53 pair` inverts integer CDF 5/3 lifting (`c09hb`). *)
  val nag_lifting_inverse_53 : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64

  (* `c09hc x` computes the lossless integer-to-integer CDF 9/7 lifting transform of `x`.

     Equivalents: `Wavelet.liftingForward97`. *)
  val c09hc : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}

  (* `nag_lifting_forward_97 x` computes integer CDF 9/7 lifting (`c09hc`). *)
  val nag_lifting_forward_97 : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}

  (* `c09hd pair` inverts the lossless integer CDF 9/7 lifting transform.

     Equivalents: `Wavelet.liftingInverse97`. *)
  val c09hd : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64

  (* `nag_lifting_inverse_97 pair` inverts integer CDF 9/7 lifting (`c09hd`). *)
  val nag_lifting_inverse_97 : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
end
