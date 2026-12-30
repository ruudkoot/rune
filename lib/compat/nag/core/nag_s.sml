(* NAG Mark 31.1 Chapter S (S01-S22) special functions compatibility facade.

   Implements: NAG_S *)
structure NagS :> NAG_S =
struct
  type complex = Complex.t

  datatype scale_mode =
      Unscaled
    | Scaled

  datatype hankel_kind =
      FirstKind
    | SecondKind

  val nan = 0.0 / 0.0

  (* ---- S01-S11 ---- *)

  val s01ba = Special.log1p
  val nag_specfun_log1p = Special.log1p
  val s01ea = Complex.exp
  val nag_specfun_complex_exp = Complex.exp
  val s07aa = Math.tan
  val nag_specfun_tan = Math.tan
  val s09aa = Math.asin
  val nag_specfun_arcsin = Math.asin
  val s09ab = Math.acos
  val nag_specfun_arccos = Math.acos
  val s10aa = Math.tanh
  val nag_specfun_tanh = Math.tanh
  val s10ab = Math.sinh
  val nag_specfun_sinh = Math.sinh
  val s10ac = Math.cosh
  val nag_specfun_cosh = Math.cosh

  fun s11aa (x : real) : real =
    if Real.isNan x orelse Real.abs x > 1.0 then nan
    else #re (Complex.atanh (Complex.fromReal x))
  val nag_specfun_arctanh = s11aa

  fun s11ab (x : real) : real =
    #re (Complex.asinh (Complex.fromReal x))
  val nag_specfun_arcsinh = s11ab

  fun s11ac (x : real) : real =
    if Real.isNan x orelse x < 1.0 then nan
    else #re (Complex.acosh (Complex.fromReal x))
  val nag_specfun_arccosh = s11ac

  val nag_specfun_expm1 = Special.expm1
  val nag_specfun_cbrt = Special.cbrt
  val nag_specfun_sin_pi = Special.sinPi
  val nag_specfun_cos_pi = Special.cosPi
  val nag_specfun_sinc = Special.sinc
  val nag_specfun_sinc_pi = Special.sincPi
  val nag_specfun_hypot = Special.hypot
  val nag_specfun_log1mexp = Special.log1mexp
  val nag_specfun_log1pexp = Special.log1pexp
  val nag_specfun_logit = Special.logit
  val nag_specfun_expit = Special.expit

  (* ---- S13 ---- *)

  val s13aa = Special.expIntE1
  val nag_specfun_exp_integral_e1 = Special.expIntE1
  val s13ab = Special.expIntEi
  val nag_specfun_exp_integral_ei = Special.expIntEi
  val s13ac = Special.cosIntCi
  val nag_specfun_cos_integral = Special.cosIntCi
  val s13ad = Special.sinIntSi
  val nag_specfun_sin_integral = Special.sinIntSi
  val nag_specfun_exp_integral_en = Special.expIntEn
  val nag_specfun_log_integral = Special.logIntLi
  val nag_specfun_sinh_integral = Special.sinhIntShi
  val nag_specfun_cosh_integral = Special.coshIntChi

  (* ---- S14 ---- *)

  val s14aa = Special.gamma
  val nag_specfun_gamma = Special.gamma
  val s14ab = Special.lgamma
  val nag_specfun_lgamma = Special.lgamma
  val s14ad = Special.polygamma
  val nag_specfun_polygamma = Special.polygamma
  val s14ae = Special.digamma
  val nag_specfun_digamma = Special.digamma
  val s14af = Special.trigamma
  val nag_specfun_trigamma = Special.trigamma
  val s14ag = Special.clgamma
  val nag_specfun_complex_lgamma = Special.clgamma
  val s14ah = Complex.gamma
  val nag_specfun_complex_gamma = Complex.gamma

  fun s14ba (a : real, x : real) : {p : real, q : real} =
    {p = Special.regGammaP (a, x), q = Special.regGammaQ (a, x)}
  val nag_specfun_gamma_incomplete = s14ba

  val nag_specfun_beta = Special.beta
  val nag_specfun_lbeta = Special.lbeta
  val nag_specfun_gamma_inc_p = Special.regGammaP
  val nag_specfun_gamma_inc_q = Special.regGammaQ
  val nag_specfun_gamma_inc_p_inv = Special.regGammaPInv
  val nag_specfun_gamma_inc_q_inv = Special.regGammaQInv
  val nag_specfun_beta_inc = Special.regBetaI
  val nag_specfun_beta_inc_inv = Special.regBetaIInv

  (* ---- S15 ---- *)

  fun s15ab (x : real) : real =
    0.5 * Special.erfc (~x / FloatConst.sqrt2)
  val nag_specfun_cdf_normal = s15ab

  fun s15ac (x : real) : real =
    0.5 * Special.erfc (x / FloatConst.sqrt2)
  val nag_specfun_cdf_normal_comp = s15ac

  val s15ad = Special.erfc
  val nag_specfun_erfc = Special.erfc
  val s15ae = Special.erf
  val nag_specfun_erf = Special.erf
  val s15af = Special.dawson
  val nag_specfun_dawson = Special.dawson
  val s15ag = Special.erfcx
  val nag_specfun_erfcx = Special.erfcx
  val s15dd = Special.faddeeva
  val nag_specfun_faddeeva = Special.faddeeva
  val s15df = Special.erfi
  val nag_specfun_erfi = Special.erfi
  val nag_specfun_erfinv = Special.erfinv
  val nag_specfun_erfcinv = Special.erfcinv
  val nag_specfun_log_ndtr = Special.logNdtr
  val nag_specfun_owens_t = Special.owensT

  (* ---- S17 ---- *)

  val s17ac = Special.besselY0
  val nag_specfun_bessel_y0 = Special.besselY0
  val s17ad = Special.besselY1
  val nag_specfun_bessel_y1 = Special.besselY1
  val s17ae = Special.besselJ0
  val nag_specfun_bessel_j0 = Special.besselJ0
  val s17af = Special.besselJ1
  val nag_specfun_bessel_j1 = Special.besselJ1
  val s17ag = Special.airyAi
  val nag_specfun_airy_ai = Special.airyAi
  val s17ah = Special.airyBi
  val nag_specfun_airy_bi = Special.airyBi
  val s17aj = Special.airyAiPrime
  val nag_specfun_airy_ai_deriv = Special.airyAiPrime
  val s17ak = Special.airyBiPrime
  val nag_specfun_airy_bi_deriv = Special.airyBiPrime

  fun s17dc {nu, z, scale = Unscaled} = Special.cBesselY (nu, z)
    | s17dc {nu, z, scale = Scaled} = Special.cBesselYe (nu, z)
  val nag_specfun_bessel_y_complex = s17dc

  fun s17de {nu, z, scale = Unscaled} = Special.cBesselJ (nu, z)
    | s17de {nu, z, scale = Scaled} = Special.cBesselJe (nu, z)
  val nag_specfun_bessel_j_complex = s17de

  fun s17dg {deriv = false, z, scale = Unscaled} = Special.cAiryAi z
    | s17dg {deriv = false, z, scale = Scaled} = Special.cAiryAie z
    | s17dg {deriv = true, z, scale = Unscaled} = Special.cAiryAiPrime z
    | s17dg {deriv = true, z, scale = Scaled} = Special.cAiryAiPrimeE z
  val nag_specfun_airy_ai_complex = s17dg

  fun s17dh {deriv = false, z, scale = Unscaled} = Special.cAiryBi z
    | s17dh {deriv = false, z, scale = Scaled} = Special.cAiryBie z
    | s17dh {deriv = true, z, scale = Unscaled} = Special.cAiryBiPrime z
    | s17dh {deriv = true, z, scale = Scaled} = Special.cAiryBiPrimeE z
  val nag_specfun_airy_bi_complex = s17dh

  fun s17dl {kind = FirstKind, nu, z, scale = Unscaled} = Special.hankelH1 (nu, z)
    | s17dl {kind = FirstKind, nu, z, scale = Scaled} = Special.hankelH1e (nu, z)
    | s17dl {kind = SecondKind, nu, z, scale = Unscaled} = Special.hankelH2 (nu, z)
    | s17dl {kind = SecondKind, nu, z, scale = Scaled} = Special.hankelH2e (nu, z)
  val nag_specfun_hankel_complex = s17dl

  val nag_specfun_bessel_jn = Special.besselJn
  val nag_specfun_bessel_yn = Special.besselYn
  val nag_specfun_bessel_j = Special.besselJ
  val nag_specfun_bessel_y = Special.besselY
  val nag_specfun_bessel_je = Special.besselJe
  val nag_specfun_bessel_ye = Special.besselYe
  val nag_specfun_airy_ai_scaled = Special.airyAie
  val nag_specfun_airy_bi_scaled = Special.airyBie
  val nag_specfun_airy_ai_deriv_scaled = Special.airyAiPrimeE
  val nag_specfun_airy_bi_deriv_scaled = Special.airyBiPrimeE
  val nag_specfun_sph_bessel_j = Special.sphBesselJ
  val nag_specfun_sph_bessel_y = Special.sphBesselY
  val nag_specfun_bessel_j_zero = Special.besselJZero
  val nag_specfun_bessel_y_zero = Special.besselYZero

  (* ---- S18 ---- *)

  fun s18ac x = Special.besselK (0.0, x)
  val nag_specfun_bessel_k0 = s18ac
  fun s18ad x = Special.besselK (1.0, x)
  val nag_specfun_bessel_k1 = s18ad
  val s18ae = Special.besselI0
  val nag_specfun_bessel_i0 = Special.besselI0
  fun s18af x = Special.besselI (1.0, x)
  val nag_specfun_bessel_i1 = s18af
  fun s18cc x = Special.besselKe (0.0, x)
  val nag_specfun_bessel_k0_scaled = s18cc
  fun s18cd x = Special.besselKe (1.0, x)
  val nag_specfun_bessel_k1_scaled = s18cd
  fun s18ce x = Special.besselIe (0.0, x)
  val nag_specfun_bessel_i0_scaled = s18ce
  fun s18cf x = Special.besselIe (1.0, x)
  val nag_specfun_bessel_i1_scaled = s18cf

  fun s18dc {nu, z, scale = Unscaled} = Special.cBesselK (nu, z)
    | s18dc {nu, z, scale = Scaled} = Special.cBesselKe (nu, z)
  val nag_specfun_bessel_k_complex = s18dc

  fun s18de {nu, z, scale = Unscaled} = Special.cBesselI (nu, z)
    | s18de {nu, z, scale = Scaled} = Special.cBesselIe (nu, z)
  val nag_specfun_bessel_i_complex = s18de

  val s18ek = Special.besselI
  val nag_specfun_bessel_i_real = Special.besselI
  val s18gk = Special.besselK
  val nag_specfun_bessel_k_real = Special.besselK
  val nag_specfun_bessel_ie = Special.besselIe
  val nag_specfun_bessel_ke = Special.besselKe
  val nag_specfun_sph_bessel_i = Special.sphBesselI
  val nag_specfun_sph_bessel_k = Special.sphBesselK

  (* ---- S19 ---- *)

  val s19aa = Special.kelvinBer
  val nag_specfun_kelvin_ber = Special.kelvinBer
  val s19ab = Special.kelvinBei
  val nag_specfun_kelvin_bei = Special.kelvinBei
  val s19ac = Special.kelvinKer
  val nag_specfun_kelvin_ker = Special.kelvinKer
  val s19ad = Special.kelvinKei
  val nag_specfun_kelvin_kei = Special.kelvinKei
  val nag_specfun_struve_h = Special.struveH
  val nag_specfun_struve_l = Special.struveL

  (* ---- S20 ---- *)

  val s20ac = Special.fresnelS
  val nag_specfun_fresnel_s = Special.fresnelS
  val s20ad = Special.fresnelC
  val nag_specfun_fresnel_c = Special.fresnelC

  (* ---- S21 ---- *)

  val s21ba = Special.carlsonRc
  val nag_specfun_ellipint_rc = Special.carlsonRc
  val s21bb = Special.carlsonRf
  val nag_specfun_ellipint_rf = Special.carlsonRf
  val s21bc = Special.carlsonRd
  val nag_specfun_ellipint_rd = Special.carlsonRd
  val s21bd = Special.carlsonRj
  val nag_specfun_ellipint_rj = Special.carlsonRj
  val s21be = Special.ellipF
  val nag_specfun_ellipint_f = Special.ellipF
  val s21bf = Special.ellipEInc
  val nag_specfun_ellipint_e_inc = Special.ellipEInc
  val s21bg = Special.ellipPi
  val nag_specfun_ellipint_pi = Special.ellipPi
  val s21bh = Special.ellipK
  val nag_specfun_ellipint_k = Special.ellipK
  val s21bj = Special.ellipE
  val nag_specfun_ellipint_e = Special.ellipE
  val s21ca = Special.jacobiEllip
  val nag_specfun_jacobian_ellip = Special.jacobiEllip

  (* ---- S22 ---- *)

  val s22aa = Special.assocLegendreP
  val nag_specfun_legendre_p = Special.assocLegendreP
  val nag_specfun_legendre_poly = Special.legendreP
  val s22ba = Special.hyp1f1
  val nag_specfun_hyperg_1f1 = Special.hyp1f1
  val s22bb = Special.hypU
  val nag_specfun_hyperg_u = Special.hypU
  val s22be = Special.hyp2f1
  val nag_specfun_hyperg_2f1 = Special.hyp2f1
  val s22bf = Special.cHyp2f1
  val nag_specfun_hyperg_2f1_complex = Special.cHyp2f1
  val s22za = Special.mathieuA
  val nag_specfun_mathieu_a = Special.mathieuA
  val s22zb = Special.mathieuB
  val nag_specfun_mathieu_b = Special.mathieuB
  val nag_specfun_mathieu_ce = Special.mathieuCe
  val nag_specfun_mathieu_se = Special.mathieuSe
  val nag_specfun_mathieu_mc = Special.mathieuMc
  val nag_specfun_mathieu_ms = Special.mathieuMs
  val nag_specfun_chebyshev_t = Special.chebyshevT
  val nag_specfun_chebyshev_u = Special.chebyshevU
  val nag_specfun_spherical_harmonic = Special.sphericalHarmonic
  val nag_specfun_hermite_h = Special.hermiteH
  val nag_specfun_laguerre_l = Special.laguerreL
  val nag_specfun_jacobi_p = Special.jacobiP
  val nag_specfun_riemann_zeta = Special.riemannZeta
  val nag_specfun_complex_zeta = Complex.zeta
  val nag_specfun_hurwitz_zeta = Special.hurwitzZeta
  val nag_specfun_dilog = Special.dilog
end
