(* NAG Mark 31.1 Chapter `S` (`S01`-`S22`) special functions compatibility facade.

   Shallow delegation over `Special`, `Complex`, and `Math` exposing canonical
   NAG short names (`s01ba`-`s22zb`) and descriptive `nag_specfun_*` aliases.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `S01`-`S22` (`s01ba`, `s01ea`, `s07aa`, `s09aa`,
   `s09ab`, `s10aa`-`s10ac`, `s11aa`-`s11ac`, `s13aa`-`s13ad`, `s14aa`-`s14ba`,
   `s15ab`-`s15df`, `s17ac`-`s17dl`, `s18ac`-`s18gk`, `s19aa`-`s19ad`,
   `s20ac`, `s20ad`, `s21ba`-`s21ca`, `s22aa`-`s22zb`); `Special`; `Complex`. *)
signature NAG_S =
sig
  (* ---- Shared types and selectors ---- *)

  (* Complex number in rectangular Cartesian form (`Complex.t`). *)
  type complex = Complex.t

  (* Scaling mode for complex Airy, Bessel, and Hankel evaluations. *)
  datatype scale_mode =
      Unscaled (* Return unscaled special function value. *)
    | Scaled   (* Return exponentially scaled special function value. *)

  (* Kind selector for Hankel functions (`s17dl`). *)
  datatype hankel_kind =
      FirstKind  (* Hankel function of the first kind `H_nu^(1)(z)`. *)
    | SecondKind (* Hankel function of the second kind `H_nu^(2)(z)`. *)

  (* ---- S01-S11: Elementary and complex functions ---- *)

  (* `s01ba x` evaluates `ln(1 + x)` without cancellation near zero.

     Equivalents: NAG `s01ba` (`nag_specfun_log1p`); `Special.log1p`. *)
  val s01ba : real -> real

  (* `nag_specfun_log1p x` evaluates `ln(1 + x)` (`s01ba`). *)
  val nag_specfun_log1p : real -> real

  (* `s01ea z` evaluates the complex exponential `exp(z)`.

     Equivalents: NAG `s01ea` (`nag_specfun_complex_exp`); `Complex.exp`. *)
  val s01ea : complex -> complex

  (* `nag_specfun_complex_exp z` evaluates the complex exponential `exp(z)` (`s01ea`). *)
  val nag_specfun_complex_exp : complex -> complex

  (* `s07aa x` evaluates the real tangent `tan(x)`.

     Equivalents: NAG `s07aa` (`nag_specfun_tan`); `Math.tan`. *)
  val s07aa : real -> real

  (* `nag_specfun_tan x` evaluates `tan(x)` (`s07aa`). *)
  val nag_specfun_tan : real -> real

  (* `s09aa x` evaluates the real inverse sine `arcsin(x)` on `[~1, 1]`.

     Equivalents: NAG `s09aa` (`nag_specfun_arcsin`); `Math.asin`. *)
  val s09aa : real -> real

  (* `nag_specfun_arcsin x` evaluates `arcsin(x)` (`s09aa`). *)
  val nag_specfun_arcsin : real -> real

  (* `s09ab x` evaluates the real inverse cosine `arccos(x)` on `[~1, 1]`.

     Equivalents: NAG `s09ab` (`nag_specfun_arccos`); `Math.acos`. *)
  val s09ab : real -> real

  (* `nag_specfun_arccos x` evaluates `arccos(x)` (`s09ab`). *)
  val nag_specfun_arccos : real -> real

  (* `s10aa x` evaluates the real hyperbolic tangent `tanh(x)`.

     Equivalents: NAG `s10aa` (`nag_specfun_tanh`); `Math.tanh`. *)
  val s10aa : real -> real

  (* `nag_specfun_tanh x` evaluates `tanh(x)` (`s10aa`). *)
  val nag_specfun_tanh : real -> real

  (* `s10ab x` evaluates the real hyperbolic sine `sinh(x)`.

     Equivalents: NAG `s10ab` (`nag_specfun_sinh`); `Math.sinh`. *)
  val s10ab : real -> real

  (* `nag_specfun_sinh x` evaluates `sinh(x)` (`s10ab`). *)
  val nag_specfun_sinh : real -> real

  (* `s10ac x` evaluates the real hyperbolic cosine `cosh(x)`.

     Equivalents: NAG `s10ac` (`nag_specfun_cosh`); `Math.cosh`. *)
  val s10ac : real -> real

  (* `nag_specfun_cosh x` evaluates `cosh(x)` (`s10ac`). *)
  val nag_specfun_cosh : real -> real

  (* `s11aa x` evaluates the real inverse hyperbolic tangent `arctanh(x)` on `(~1, 1)`.

     Equivalents: NAG `s11aa` (`nag_specfun_arctanh`); `Complex.atanh`. *)
  val s11aa : real -> real

  (* `nag_specfun_arctanh x` evaluates `arctanh(x)` (`s11aa`). *)
  val nag_specfun_arctanh : real -> real

  (* `s11ab x` evaluates the real inverse hyperbolic sine `arcsinh(x)`.

     Equivalents: NAG `s11ab` (`nag_specfun_arcsinh`); `Complex.asinh`. *)
  val s11ab : real -> real

  (* `nag_specfun_arcsinh x` evaluates `arcsinh(x)` (`s11ab`). *)
  val nag_specfun_arcsinh : real -> real

  (* `s11ac x` evaluates the real inverse hyperbolic cosine `arccosh(x)` for `x >= 1`.

     Equivalents: NAG `s11ac` (`nag_specfun_arccosh`); `Complex.acosh`. *)
  val s11ac : real -> real

  (* `nag_specfun_arccosh x` evaluates `arccosh(x)` (`s11ac`). *)
  val nag_specfun_arccosh : real -> real

  (* `nag_specfun_expm1 x` evaluates `exp(x) - 1` without cancellation near zero. *)
  val nag_specfun_expm1 : real -> real

  (* `nag_specfun_cbrt x` evaluates the real cube root `x^(1/3)`. *)
  val nag_specfun_cbrt : real -> real

  (* `nag_specfun_sin_pi x` evaluates `sin(pi * x)` accurately. *)
  val nag_specfun_sin_pi : real -> real

  (* `nag_specfun_cos_pi x` evaluates `cos(pi * x)` accurately. *)
  val nag_specfun_cos_pi : real -> real

  (* `nag_specfun_sinc x` evaluates `sin(x) / x` with `sinc 0.0 = 1.0`. *)
  val nag_specfun_sinc : real -> real

  (* `nag_specfun_sinc_pi x` evaluates `sin(pi * x) / (pi * x)` with `sincPi 0.0 = 1.0`. *)
  val nag_specfun_sinc_pi : real -> real

  (* `nag_specfun_hypot (x, y)` evaluates `sqrt(x^2 + y^2)` without spurious overflow. *)
  val nag_specfun_hypot : real * real -> real

  (* `nag_specfun_log1mexp x` evaluates `ln(1 - exp(~x))` for `x >= 0`. *)
  val nag_specfun_log1mexp : real -> real

  (* `nag_specfun_log1pexp x` evaluates `ln(1 + exp x)` without overflow. *)
  val nag_specfun_log1pexp : real -> real

  (* `nag_specfun_logit p` evaluates `ln(p / (1 - p))` on `[0, 1]`. *)
  val nag_specfun_logit : real -> real

  (* `nag_specfun_expit x` evaluates `1 / (1 + exp(~x))`. *)
  val nag_specfun_expit : real -> real

  (* ---- S13: Exponential, trigonometric, hyperbolic, and logarithmic integrals ---- *)

  (* `s13aa x` evaluates the exponential integral `E_1(x)` for `x > 0`.

     Equivalents: NAG `s13aa` (`nag_specfun_exp_integral_e1`); `Special.expIntE1`. *)
  val s13aa : real -> real

  (* `nag_specfun_exp_integral_e1 x` evaluates `E_1(x)` (`s13aa`). *)
  val nag_specfun_exp_integral_e1 : real -> real

  (* `s13ab x` evaluates the Cauchy principal value exponential integral `Ei(x)`.

     Equivalents: NAG `s13aa` (`nag_specfun_exp_integral_ei`); `Special.expIntEi`. *)
  val s13ab : real -> real

  (* `nag_specfun_exp_integral_ei x` evaluates `Ei(x)` (`s13ab`). *)
  val nag_specfun_exp_integral_ei : real -> real

  (* `s13ac x` evaluates the cosine integral `Ci(x)` for `x > 0`.

     Equivalents: NAG `s13ac` (`nag_specfun_cos_integral`); `Special.cosIntCi`. *)
  val s13ac : real -> real

  (* `nag_specfun_cos_integral x` evaluates `Ci(x)` (`s13ac`). *)
  val nag_specfun_cos_integral : real -> real

  (* `s13ad x` evaluates the sine integral `Si(x)`.

     Equivalents: NAG `s13ad` (`nag_specfun_sin_integral`); `Special.sinIntSi`. *)
  val s13ad : real -> real

  (* `nag_specfun_sin_integral x` evaluates `Si(x)` (`s13ad`). *)
  val nag_specfun_sin_integral : real -> real

  (* `nag_specfun_exp_integral_en (n, x)` evaluates `E_n(x)` for `n >= 0` and `x >= 0`. *)
  val nag_specfun_exp_integral_en : int * real -> real

  (* `nag_specfun_log_integral x` evaluates the logarithmic integral `li(x)` for `x >= 0`. *)
  val nag_specfun_log_integral : real -> real

  (* `nag_specfun_sinh_integral x` evaluates the hyperbolic sine integral `Shi(x)`. *)
  val nag_specfun_sinh_integral : real -> real

  (* `nag_specfun_cosh_integral x` evaluates the hyperbolic cosine integral `Chi(x)` for `x > 0`. *)
  val nag_specfun_cosh_integral : real -> real

  (* ---- S14: Gamma, log-Gamma, polygamma, Beta, and incomplete functions ---- *)

  (* `s14aa x` evaluates the real Euler Gamma function `Gamma(x)`.

     Equivalents: NAG `s14aa` (`nag_specfun_gamma`); `Special.gamma`. *)
  val s14aa : real -> real

  (* `nag_specfun_gamma x` evaluates `Gamma(x)` (`s14aa`). *)
  val nag_specfun_gamma : real -> real

  (* `s14ab x` evaluates `ln |Gamma(x)|` accurately for large arguments.

     Equivalents: NAG `s14ab` (`nag_specfun_lgamma`); `Special.lgamma`. *)
  val s14ab : real -> real

  (* `nag_specfun_lgamma x` evaluates `ln |Gamma(x)|` (`s14ab`). *)
  val nag_specfun_lgamma : real -> real

  (* `s14ad (n, x)` evaluates the polygamma function `psi^(n)(x)`.

     Equivalents: NAG `s14ad` (`nag_specfun_polygamma`); `Special.polygamma`. *)
  val s14ad : int * real -> real

  (* `nag_specfun_polygamma (n, x)` evaluates `psi^(n)(x)` (`s14ad`). *)
  val nag_specfun_polygamma : int * real -> real

  (* `s14ae x` evaluates the digamma function `psi(x)`.

     Equivalents: NAG `s14ad` (`n = 0`); `Special.digamma`. *)
  val s14ae : real -> real

  (* `nag_specfun_digamma x` evaluates `psi(x)` (`s14ae`). *)
  val nag_specfun_digamma : real -> real

  (* `s14af x` evaluates the trigamma function `psi'(x)`.

     Equivalents: NAG `s14ad` (`n = 1`); `Special.trigamma`. *)
  val s14af : real -> real

  (* `nag_specfun_trigamma x` evaluates `psi'(x)` (`s14af`). *)
  val nag_specfun_trigamma : real -> real

  (* `s14ag z` evaluates the principal complex log-gamma function `ln Gamma(z)`.

     Equivalents: NAG `s14ag` (`nag_specfun_complex_lgamma`); `Special.clgamma`. *)
  val s14ag : complex -> complex

  (* `nag_specfun_complex_lgamma z` evaluates `ln Gamma(z)` (`s14ag`). *)
  val nag_specfun_complex_lgamma : complex -> complex

  (* `s14ah z` evaluates the complex Euler Gamma function `Gamma(z)`.

     Equivalents: NAG `s14ag`; `Complex.gamma`. *)
  val s14ah : complex -> complex

  (* `nag_specfun_complex_gamma z` evaluates `Gamma(z)` (`s14ah`). *)
  val nag_specfun_complex_gamma : complex -> complex

  (* `s14ba (a, x)` evaluates regularized lower and upper incomplete gamma `{p = P(a, x), q = Q(a, x)}`.

     Equivalents: NAG `s14ba` (`nag_specfun_gamma_incomplete`); `Special.regGammaP`, `Special.regGammaQ`. *)
  val s14ba : real * real -> {p : real, q : real}

  (* `nag_specfun_gamma_incomplete (a, x)` evaluates `{p = P(a, x), q = Q(a, x)}` (`s14ba`). *)
  val nag_specfun_gamma_incomplete : real * real -> {p : real, q : real}

  (* `nag_specfun_beta (a, b)` evaluates the Euler Beta function `B(a, b)`. *)
  val nag_specfun_beta : real * real -> real

  (* `nag_specfun_lbeta (a, b)` evaluates `ln B(a, b)`. *)
  val nag_specfun_lbeta : real * real -> real

  (* `nag_specfun_gamma_inc_p (a, x)` evaluates the lower incomplete gamma `P(a, x)`. *)
  val nag_specfun_gamma_inc_p : real * real -> real

  (* `nag_specfun_gamma_inc_q (a, x)` evaluates the upper incomplete gamma `Q(a, x)`. *)
  val nag_specfun_gamma_inc_q : real * real -> real

  (* `nag_specfun_gamma_inc_p_inv (a, p)` solves `P(a, x) = p` for `x >= 0`. *)
  val nag_specfun_gamma_inc_p_inv : real * real -> real

  (* `nag_specfun_gamma_inc_q_inv (a, q)` solves `Q(a, x) = q` for `x >= 0`. *)
  val nag_specfun_gamma_inc_q_inv : real * real -> real

  (* `nag_specfun_beta_inc (a, b, x)` evaluates the regularized incomplete beta `I_x(a, b)`. *)
  val nag_specfun_beta_inc : real * real * real -> real

  (* `nag_specfun_beta_inc_inv (a, b, p)` solves `I_x(a, b) = p` for `x in [0, 1]`. *)
  val nag_specfun_beta_inc_inv : real * real * real -> real

  (* ---- S15: Error, Normal CDF, Dawson, and Faddeeva functions ---- *)

  (* `s15ab x` evaluates the standard Normal cumulative distribution `Phi(x)`.

     Equivalents: NAG `s15ab` (`nag_specfun_cdf_normal`); `Special.erfc`. *)
  val s15ab : real -> real

  (* `nag_specfun_cdf_normal x` evaluates `Phi(x)` (`s15ab`). *)
  val nag_specfun_cdf_normal : real -> real

  (* `s15ac x` evaluates the complementary standard Normal distribution `1 - Phi(x)`.

     Equivalents: NAG `s15ac` (`nag_specfun_cdf_normal_comp`); `Special.erfc`. *)
  val s15ac : real -> real

  (* `nag_specfun_cdf_normal_comp x` evaluates `1 - Phi(x)` (`s15ac`). *)
  val nag_specfun_cdf_normal_comp : real -> real

  (* `s15ad x` evaluates the complementary error function `erfc(x)`.

     Equivalents: NAG `s15ad` (`nag_specfun_erfc`); `Special.erfc`. *)
  val s15ad : real -> real

  (* `nag_specfun_erfc x` evaluates `erfc(x)` (`s15ad`). *)
  val nag_specfun_erfc : real -> real

  (* `s15ae x` evaluates the Gauss error function `erf(x)`.

     Equivalents: NAG `s15ae` (`nag_specfun_erf`); `Special.erf`. *)
  val s15ae : real -> real

  (* `nag_specfun_erf x` evaluates `erf(x)` (`s15ae`). *)
  val nag_specfun_erf : real -> real

  (* `s15af x` evaluates Dawson's integral `D(x)`.

     Equivalents: NAG `s15af` (`nag_specfun_dawson`); `Special.dawson`. *)
  val s15af : real -> real

  (* `nag_specfun_dawson x` evaluates Dawson's integral `D(x)` (`s15af`). *)
  val nag_specfun_dawson : real -> real

  (* `s15ag x` evaluates the scaled complementary error function `erfcx(x)`.

     Equivalents: NAG `s15ag` (`nag_specfun_erfcx`); `Special.erfcx`. *)
  val s15ag : real -> real

  (* `nag_specfun_erfcx x` evaluates `erfcx(x)` (`s15ag`). *)
  val nag_specfun_erfcx : real -> real

  (* `s15dd z` evaluates the complex Faddeeva function `w(z) = exp(-z^2) * erfc(-i * z)`.

     Equivalents: NAG `s15dd` (`nag_specfun_faddeeva`); `Special.faddeeva`. *)
  val s15dd : complex -> complex

  (* `nag_specfun_faddeeva z` evaluates the complex Faddeeva function `w(z)` (`s15dd`). *)
  val nag_specfun_faddeeva : complex -> complex

  (* `s15df x` evaluates the imaginary error function `erfi(x)`.

     Equivalents: NAG `s15df` (`nag_specfun_erfi`); `Special.erfi`. *)
  val s15df : real -> real

  (* `nag_specfun_erfi x` evaluates `erfi(x)` (`s15df`). *)
  val nag_specfun_erfi : real -> real

  (* `nag_specfun_erfinv y` evaluates the inverse error function on `(~1, 1)`. *)
  val nag_specfun_erfinv : real -> real

  (* `nag_specfun_erfcinv y` evaluates the inverse complementary error function on `[0, 2]`. *)
  val nag_specfun_erfcinv : real -> real

  (* `nag_specfun_log_ndtr x` evaluates `ln Phi(x)` accurately in deep tails. *)
  val nag_specfun_log_ndtr : real -> real

  (* `nag_specfun_owens_t (h, a)` evaluates Owen's T function `T(h, a)`. *)
  val nag_specfun_owens_t : real * real -> real

  (* ---- S17: Airy, Bessel J/Y, Hankel, spherical Bessel, and zeros ---- *)

  (* `s17ac x` evaluates `Y_0(x)` for `x > 0`.

     Equivalents: NAG `s17ac` (`nag_specfun_bessel_y0`); `Special.besselY0`. *)
  val s17ac : real -> real

  (* `nag_specfun_bessel_y0 x` evaluates `Y_0(x)` (`s17ac`). *)
  val nag_specfun_bessel_y0 : real -> real

  (* `s17ad x` evaluates `Y_1(x)` for `x > 0`.

     Equivalents: NAG `s17ad` (`nag_specfun_bessel_y1`); `Special.besselY1`. *)
  val s17ad : real -> real

  (* `nag_specfun_bessel_y1 x` evaluates `Y_1(x)` (`s17ad`). *)
  val nag_specfun_bessel_y1 : real -> real

  (* `s17ae x` evaluates `J_0(x)`.

     Equivalents: NAG `s17ae` (`nag_specfun_bessel_j0`); `Special.besselJ0`. *)
  val s17ae : real -> real

  (* `nag_specfun_bessel_j0 x` evaluates `J_0(x)` (`s17ae`). *)
  val nag_specfun_bessel_j0 : real -> real

  (* `s17af x` evaluates `J_1(x)`.

     Equivalents: NAG `s17af` (`nag_specfun_bessel_j1`); `Special.besselJ1`. *)
  val s17af : real -> real

  (* `nag_specfun_bessel_j1 x` evaluates `J_1(x)` (`s17af`). *)
  val nag_specfun_bessel_j1 : real -> real

  (* `s17ag x` evaluates the real Airy function `Ai(x)`.

     Equivalents: NAG `s17ag` (`nag_specfun_airy_ai`); `Special.airyAi`. *)
  val s17ag : real -> real

  (* `nag_specfun_airy_ai x` evaluates `Ai(x)` (`s17ag`). *)
  val nag_specfun_airy_ai : real -> real

  (* `s17ah x` evaluates the real Airy function `Bi(x)`.

     Equivalents: NAG `s17ah` (`nag_specfun_airy_bi`); `Special.airyBi`. *)
  val s17ah : real -> real

  (* `nag_specfun_airy_bi x` evaluates `Bi(x)` (`s17ah`). *)
  val nag_specfun_airy_bi : real -> real

  (* `s17aj x` evaluates the real Airy derivative `Ai'(x)`.

     Equivalents: NAG `s17aj` (`nag_specfun_airy_ai_deriv`); `Special.airyAiPrime`. *)
  val s17aj : real -> real

  (* `nag_specfun_airy_ai_deriv x` evaluates `Ai'(x)` (`s17aj`). *)
  val nag_specfun_airy_ai_deriv : real -> real

  (* `s17ak x` evaluates the real Airy derivative `Bi'(x)`.

     Equivalents: NAG `s17ak` (`nag_specfun_airy_bi_deriv`); `Special.airyBiPrime`. *)
  val s17ak : real -> real

  (* `nag_specfun_airy_bi_deriv x` evaluates `Bi'(x)` (`s17ak`). *)
  val nag_specfun_airy_bi_deriv : real -> real

  (* `s17dc spec` evaluates complex unscaled or scaled Bessel `Y_nu(z)`.

     Equivalents: NAG `s17dc` (`nag_specfun_bessel_y_complex`); `Special.cBesselY`, `Special.cBesselYe`. *)
  val s17dc : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_bessel_y_complex spec` evaluates complex Bessel `Y_nu(z)` (`s17dc`). *)
  val nag_specfun_bessel_y_complex : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `s17de spec` evaluates complex unscaled or scaled Bessel `J_nu(z)`.

     Equivalents: NAG `s17de` (`nag_specfun_bessel_j_complex`); `Special.cBesselJ`, `Special.cBesselJe`. *)
  val s17de : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_bessel_j_complex spec` evaluates complex Bessel `J_nu(z)` (`s17de`). *)
  val nag_specfun_bessel_j_complex : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `s17dg spec` evaluates complex unscaled or scaled Airy `Ai(z)` or `Ai'(z)`.

     Equivalents: NAG `s17dg` (`nag_specfun_airy_ai_complex`); `Special.cAiryAi`. *)
  val s17dg : {deriv : bool, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_airy_ai_complex spec` evaluates complex Airy `Ai(z)` or `Ai'(z)` (`s17dg`). *)
  val nag_specfun_airy_ai_complex : {deriv : bool, z : complex, scale : scale_mode} -> complex

  (* `s17dh spec` evaluates complex unscaled or scaled Airy `Bi(z)` or `Bi'(z)`.

     Equivalents: NAG `s17dh` (`nag_specfun_airy_bi_complex`); `Special.cAiryBi`. *)
  val s17dh : {deriv : bool, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_airy_bi_complex spec` evaluates complex Airy `Bi(z)` or `Bi'(z)` (`s17dh`). *)
  val nag_specfun_airy_bi_complex : {deriv : bool, z : complex, scale : scale_mode} -> complex

  (* `s17dl spec` evaluates complex unscaled or scaled Hankel `H_nu^(1)(z)` or `H_nu^(2)(z)`.

     Equivalents: NAG `s17dl` (`nag_specfun_hankel_complex`); `Special.hankelH1`, `Special.hankelH2`. *)
  val s17dl : {kind : hankel_kind, nu : real, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_hankel_complex spec` evaluates complex Hankel `H_nu^(1,2)(z)` (`s17dl`). *)
  val nag_specfun_hankel_complex : {kind : hankel_kind, nu : real, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_bessel_jn (n, x)` evaluates integer-order `J_n(x)`. *)
  val nag_specfun_bessel_jn : int * real -> real

  (* `nag_specfun_bessel_yn (n, x)` evaluates integer-order `Y_n(x)` for `x > 0`. *)
  val nag_specfun_bessel_yn : int * real -> real

  (* `nag_specfun_bessel_j (nu, x)` evaluates real-order `J_nu(x)`. *)
  val nag_specfun_bessel_j : real * real -> real

  (* `nag_specfun_bessel_y (nu, x)` evaluates real-order `Y_nu(x)` for `x > 0`. *)
  val nag_specfun_bessel_y : real * real -> real

  (* `nag_specfun_bessel_je (nu, x)` evaluates scaled real-order `J_nu(x)`. *)
  val nag_specfun_bessel_je : real * real -> real

  (* `nag_specfun_bessel_ye (nu, x)` evaluates scaled real-order `Y_nu(x)` for `x > 0`. *)
  val nag_specfun_bessel_ye : real * real -> real

  (* `nag_specfun_airy_ai_scaled x` evaluates scaled real `Ai(x)`. *)
  val nag_specfun_airy_ai_scaled : real -> real

  (* `nag_specfun_airy_bi_scaled x` evaluates scaled real `Bi(x)`. *)
  val nag_specfun_airy_bi_scaled : real -> real

  (* `nag_specfun_airy_ai_deriv_scaled x` evaluates scaled real `Ai'(x)`. *)
  val nag_specfun_airy_ai_deriv_scaled : real -> real

  (* `nag_specfun_airy_bi_deriv_scaled x` evaluates scaled real `Bi'(x)`. *)
  val nag_specfun_airy_bi_deriv_scaled : real -> real

  (* `nag_specfun_sph_bessel_j (n, x)` evaluates spherical Bessel `j_n(x)`. *)
  val nag_specfun_sph_bessel_j : int * real -> real

  (* `nag_specfun_sph_bessel_y (n, x)` evaluates spherical Bessel `y_n(x)`. *)
  val nag_specfun_sph_bessel_y : int * real -> real

  (* `nag_specfun_bessel_j_zero (nu, k)` evaluates the `k`-th positive zero of `J_nu`. *)
  val nag_specfun_bessel_j_zero : real * int -> real

  (* `nag_specfun_bessel_y_zero (nu, k)` evaluates the `k`-th positive zero of `Y_nu`. *)
  val nag_specfun_bessel_y_zero : real * int -> real

  (* ---- S18: Modified Bessel I and K functions ---- *)

  (* `s18ac x` evaluates `K_0(x)` for `x > 0`.

     Equivalents: NAG `s18ac` (`nag_specfun_bessel_k0`); `Special.besselK`. *)
  val s18ac : real -> real

  (* `nag_specfun_bessel_k0 x` evaluates `K_0(x)` (`s18ac`). *)
  val nag_specfun_bessel_k0 : real -> real

  (* `s18ad x` evaluates `K_1(x)` for `x > 0`.

     Equivalents: NAG `s18ad` (`nag_specfun_bessel_k1`); `Special.besselK`. *)
  val s18ad : real -> real

  (* `nag_specfun_bessel_k1 x` evaluates `K_1(x)` (`s18ad`). *)
  val nag_specfun_bessel_k1 : real -> real

  (* `s18ae x` evaluates `I_0(x)`.

     Equivalents: NAG `s18ae` (`nag_specfun_bessel_i0`); `Special.besselI0`. *)
  val s18ae : real -> real

  (* `nag_specfun_bessel_i0 x` evaluates `I_0(x)` (`s18ae`). *)
  val nag_specfun_bessel_i0 : real -> real

  (* `s18af x` evaluates `I_1(x)`.

     Equivalents: NAG `s18af` (`nag_specfun_bessel_i1`); `Special.besselI`. *)
  val s18af : real -> real

  (* `nag_specfun_bessel_i1 x` evaluates `I_1(x)` (`s18af`). *)
  val nag_specfun_bessel_i1 : real -> real

  (* `s18cc x` evaluates scaled `exp(x) * K_0(x)` for `x > 0`.

     Equivalents: NAG `s18cc` (`nag_specfun_bessel_k0_scaled`); `Special.besselKe`. *)
  val s18cc : real -> real

  (* `nag_specfun_bessel_k0_scaled x` evaluates `exp(x) * K_0(x)` (`s18cc`). *)
  val nag_specfun_bessel_k0_scaled : real -> real

  (* `s18cd x` evaluates scaled `exp(x) * K_1(x)` for `x > 0`.

     Equivalents: NAG `s18cd` (`nag_specfun_bessel_k1_scaled`); `Special.besselKe`. *)
  val s18cd : real -> real

  (* `nag_specfun_bessel_k1_scaled x` evaluates `exp(x) * K_1(x)` (`s18cd`). *)
  val nag_specfun_bessel_k1_scaled : real -> real

  (* `s18ce x` evaluates scaled `exp(~|x|) * I_0(x)`.

     Equivalents: NAG `s18ce` (`nag_specfun_bessel_i0_scaled`); `Special.besselIe`. *)
  val s18ce : real -> real

  (* `nag_specfun_bessel_i0_scaled x` evaluates `exp(~|x|) * I_0(x)` (`s18ce`). *)
  val nag_specfun_bessel_i0_scaled : real -> real

  (* `s18cf x` evaluates scaled `exp(~|x|) * I_1(x)`.

     Equivalents: NAG `s18cf` (`nag_specfun_bessel_i1_scaled`); `Special.besselIe`. *)
  val s18cf : real -> real

  (* `nag_specfun_bessel_i1_scaled x` evaluates `exp(~|x|) * I_1(x)` (`s18cf`). *)
  val nag_specfun_bessel_i1_scaled : real -> real

  (* `s18dc spec` evaluates complex unscaled or scaled modified Bessel `K_nu(z)`.

     Equivalents: NAG `s18dc` (`nag_specfun_bessel_k_complex`); `Special.cBesselK`, `Special.cBesselKe`. *)
  val s18dc : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_bessel_k_complex spec` evaluates complex modified Bessel `K_nu(z)` (`s18dc`). *)
  val nag_specfun_bessel_k_complex : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `s18de spec` evaluates complex unscaled or scaled modified Bessel `I_nu(z)`.

     Equivalents: NAG `s18de` (`nag_specfun_bessel_i_complex`); `Special.cBesselI`, `Special.cBesselIe`. *)
  val s18de : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `nag_specfun_bessel_i_complex spec` evaluates complex modified Bessel `I_nu(z)` (`s18de`). *)
  val nag_specfun_bessel_i_complex : {nu : real, z : complex, scale : scale_mode} -> complex

  (* `s18ek (nu, x)` evaluates real-order modified Bessel `I_nu(x)`.

     Equivalents: NAG `s18ek` (`nag_specfun_bessel_i_real`); `Special.besselI`. *)
  val s18ek : real * real -> real

  (* `nag_specfun_bessel_i_real (nu, x)` evaluates real-order `I_nu(x)` (`s18ek`). *)
  val nag_specfun_bessel_i_real : real * real -> real

  (* `s18gk (nu, x)` evaluates real-order modified Bessel `K_nu(x)` for `x > 0`.

     Equivalents: NAG `s18gk` (`nag_specfun_bessel_k_real`); `Special.besselK`. *)
  val s18gk : real * real -> real

  (* `nag_specfun_bessel_k_real (nu, x)` evaluates real-order `K_nu(x)` (`s18gk`). *)
  val nag_specfun_bessel_k_real : real * real -> real

  (* `nag_specfun_bessel_ie (nu, x)` evaluates scaled real-order `exp(~|x|) * I_nu(x)`. *)
  val nag_specfun_bessel_ie : real * real -> real

  (* `nag_specfun_bessel_ke (nu, x)` evaluates scaled real-order `exp(x) * K_nu(x)` for `x > 0`. *)
  val nag_specfun_bessel_ke : real * real -> real

  (* `nag_specfun_sph_bessel_i (n, x)` evaluates modified spherical Bessel `i_n(x)`. *)
  val nag_specfun_sph_bessel_i : int * real -> real

  (* `nag_specfun_sph_bessel_k (n, x)` evaluates modified spherical Bessel `k_n(x)` for `x > 0`. *)
  val nag_specfun_sph_bessel_k : int * real -> real

  (* ---- S19: Kelvin and Struve functions ---- *)

  (* `s19aa x` evaluates the Kelvin function `ber(x)`.

     Equivalents: NAG `s19aa` (`nag_specfun_kelvin_ber`); `Special.kelvinBer`. *)
  val s19aa : real -> real

  (* `nag_specfun_kelvin_ber x` evaluates `ber(x)` (`s19aa`). *)
  val nag_specfun_kelvin_ber : real -> real

  (* `s19ab x` evaluates the Kelvin function `bei(x)`.

     Equivalents: NAG `s19ab` (`nag_specfun_kelvin_bei`); `Special.kelvinBei`. *)
  val s19ab : real -> real

  (* `nag_specfun_kelvin_bei x` evaluates `bei(x)` (`s19ab`). *)
  val nag_specfun_kelvin_bei : real -> real

  (* `s19ac x` evaluates the Kelvin function `ker(x)` for `x > 0`.

     Equivalents: NAG `s19ac` (`nag_specfun_kelvin_ker`); `Special.kelvinKer`. *)
  val s19ac : real -> real

  (* `nag_specfun_kelvin_ker x` evaluates `ker(x)` (`s19ac`). *)
  val nag_specfun_kelvin_ker : real -> real

  (* `s19ad x` evaluates the Kelvin function `kei(x)` for `x >= 0`.

     Equivalents: NAG `s19ad` (`nag_specfun_kelvin_kei`); `Special.kelvinKei`. *)
  val s19ad : real -> real

  (* `nag_specfun_kelvin_kei x` evaluates `kei(x)` (`s19ad`). *)
  val nag_specfun_kelvin_kei : real -> real

  (* `nag_specfun_struve_h (nu, x)` evaluates the Struve function `H_nu(x)`. *)
  val nag_specfun_struve_h : real * real -> real

  (* `nag_specfun_struve_l (nu, x)` evaluates the modified Struve function `L_nu(x)`. *)
  val nag_specfun_struve_l : real * real -> real

  (* ---- S20: Fresnel integrals ---- *)

  (* `s20ac x` evaluates the normalized Fresnel sine integral `S(x)`.

     Equivalents: NAG `s20ac` (`nag_specfun_fresnel_s`); `Special.fresnelS`. *)
  val s20ac : real -> real

  (* `nag_specfun_fresnel_s x` evaluates `S(x)` (`s20ac`). *)
  val nag_specfun_fresnel_s : real -> real

  (* `s20ad x` evaluates the normalized Fresnel cosine integral `C(x)`.

     Equivalents: NAG `s20ad` (`nag_specfun_fresnel_c`); `Special.fresnelC`. *)
  val s20ad : real -> real

  (* `nag_specfun_fresnel_c x` evaluates `C(x)` (`s20ad`). *)
  val nag_specfun_fresnel_c : real -> real

  (* ---- S21: Carlson and Legendre elliptic integrals and Jacobian elliptic functions ---- *)

  (* `s21ba (x, y)` evaluates Carlson's degenerate elliptic integral `R_C(x, y)`.

     Equivalents: NAG `s21ba` (`nag_specfun_ellipint_rc`); `Special.carlsonRc`. *)
  val s21ba : real * real -> real

  (* `nag_specfun_ellipint_rc (x, y)` evaluates `R_C(x, y)` (`s21ba`). *)
  val nag_specfun_ellipint_rc : real * real -> real

  (* `s21bb (x, y, z)` evaluates Carlson's first-kind elliptic integral `R_F(x, y, z)`.

     Equivalents: NAG `s21bb` (`nag_specfun_ellipint_rf`); `Special.carlsonRf`. *)
  val s21bb : real * real * real -> real

  (* `nag_specfun_ellipint_rf (x, y, z)` evaluates `R_F(x, y, z)` (`s21bb`). *)
  val nag_specfun_ellipint_rf : real * real * real -> real

  (* `s21bc (x, y, z)` evaluates Carlson's second-kind elliptic integral `R_D(x, y, z)`.

     Equivalents: NAG `s21bc` (`nag_specfun_ellipint_rd`); `Special.carlsonRd`. *)
  val s21bc : real * real * real -> real

  (* `nag_specfun_ellipint_rd (x, y, z)` evaluates `R_D(x, y, z)` (`s21bc`). *)
  val nag_specfun_ellipint_rd : real * real * real -> real

  (* `s21bd (x, y, z, p)` evaluates Carlson's third-kind elliptic integral `R_J(x, y, z, p)`.

     Equivalents: NAG `s21bd` (`nag_specfun_ellipint_rj`); `Special.carlsonRj`. *)
  val s21bd : real * real * real * real -> real

  (* `nag_specfun_ellipint_rj (x, y, z, p)` evaluates `R_J(x, y, z, p)` (`s21bd`). *)
  val nag_specfun_ellipint_rj : real * real * real * real -> real

  (* `s21be (phi, m)` evaluates Legendre's incomplete elliptic integral of the first kind `F(phi, m)`.

     Equivalents: NAG `s21be` (`nag_specfun_ellipint_f`); `Special.ellipF`. *)
  val s21be : real * real -> real

  (* `nag_specfun_ellipint_f (phi, m)` evaluates `F(phi, m)` (`s21be`). *)
  val nag_specfun_ellipint_f : real * real -> real

  (* `s21bf (phi, m)` evaluates Legendre's incomplete elliptic integral of the second kind `E(phi, m)`.

     Equivalents: NAG `s21bf` (`nag_specfun_ellipint_e_inc`); `Special.ellipEInc`. *)
  val s21bf : real * real -> real

  (* `nag_specfun_ellipint_e_inc (phi, m)` evaluates `E(phi, m)` (`s21bf`). *)
  val nag_specfun_ellipint_e_inc : real * real -> real

  (* `s21bg (n, phi, m)` evaluates Legendre's incomplete elliptic integral of the third kind `Pi(n; phi, m)`.

     Equivalents: NAG `s21bg` (`nag_specfun_ellipint_pi`); `Special.ellipPi`. *)
  val s21bg : real * real * real -> real

  (* `nag_specfun_ellipint_pi (n, phi, m)` evaluates `Pi(n; phi, m)` (`s21bg`). *)
  val nag_specfun_ellipint_pi : real * real * real -> real

  (* `s21bh m` evaluates the complete elliptic integral of the first kind `K(m)`.

     Equivalents: NAG `s21bh` (`nag_specfun_ellipint_k`); `Special.ellipK`. *)
  val s21bh : real -> real

  (* `nag_specfun_ellipint_k m` evaluates `K(m)` (`s21bh`). *)
  val nag_specfun_ellipint_k : real -> real

  (* `s21bj m` evaluates the complete elliptic integral of the second kind `E(m)`.

     Equivalents: NAG `s21bj` (`nag_specfun_ellipint_e`); `Special.ellipE`. *)
  val s21bj : real -> real

  (* `nag_specfun_ellipint_e m` evaluates `E(m)` (`s21bj`). *)
  val nag_specfun_ellipint_e : real -> real

  (* `s21ca (u, m)` evaluates Jacobian elliptic functions `sn`, `cn`, `dn`, and amplitude `ph`.

     Equivalents: NAG `s21ca` (`nag_specfun_jacobian_ellip`); `Special.jacobiEllip`. *)
  val s21ca : real * real -> {sn : real, cn : real, dn : real, ph : real}

  (* `nag_specfun_jacobian_ellip (u, m)` evaluates Jacobian elliptic functions (`s21ca`). *)
  val nag_specfun_jacobian_ellip : real * real -> {sn : real, cn : real, dn : real, ph : real}

  (* ---- S22: Hypergeometric, Mathieu, orthogonal polynomials, harmonics, zeta, dilog ---- *)

  (* `s22aa (l, m, x)` evaluates the associated Legendre function `P_l^m(x)`.

     Equivalents: NAG `s22aa` (`nag_specfun_legendre_p`); `Special.assocLegendreP`. *)
  val s22aa : int * int * real -> real

  (* `nag_specfun_legendre_p (l, m, x)` evaluates `P_l^m(x)` (`s22aa`). *)
  val nag_specfun_legendre_p : int * int * real -> real

  (* `nag_specfun_legendre_poly (n, x)` evaluates the Legendre polynomial `P_n(x)`. *)
  val nag_specfun_legendre_poly : int * real -> real

  (* `s22ba (a, b, x)` evaluates Kummer's confluent hypergeometric function `1F1(a; b; x)`.

     Equivalents: NAG `s22ba` (`nag_specfun_hyperg_1f1`); `Special.hyp1f1`. *)
  val s22ba : real * real * real -> real

  (* `nag_specfun_hyperg_1f1 (a, b, x)` evaluates `1F1(a; b; x)` (`s22ba`). *)
  val nag_specfun_hyperg_1f1 : real * real * real -> real

  (* `s22bb (a, b, x)` evaluates Tricomi's confluent hypergeometric function `U(a, b, x)` for `x > 0`.

     Equivalents: NAG `s22bb` (`nag_specfun_hyperg_u`); `Special.hypU`. *)
  val s22bb : real * real * real -> real

  (* `nag_specfun_hyperg_u (a, b, x)` evaluates `U(a, b, x)` (`s22bb`). *)
  val nag_specfun_hyperg_u : real * real * real -> real

  (* `s22be (a, b, c, x)` evaluates real Gauss hypergeometric `2F1(a, b; c; x)`.

     Equivalents: NAG `s22be` (`nag_specfun_hyperg_2f1`); `Special.hyp2f1`. *)
  val s22be : real * real * real * real -> real

  (* `nag_specfun_hyperg_2f1 (a, b, c, x)` evaluates real `2F1(a, b; c; x)` (`s22be`). *)
  val nag_specfun_hyperg_2f1 : real * real * real * real -> real

  (* `s22bf (a, b, c, z)` evaluates complex Gauss hypergeometric `2F1(a, b; c; z)`.

     Equivalents: NAG `s22be` (complex); `Special.cHyp2f1`. *)
  val s22bf : complex * complex * complex * complex -> complex

  (* `nag_specfun_hyperg_2f1_complex (a, b, c, z)` evaluates complex `2F1(a, b; c; z)` (`s22bf`). *)
  val nag_specfun_hyperg_2f1_complex : complex * complex * complex * complex -> complex

  (* `s22za (r, q)` evaluates the even Mathieu characteristic value `a_r(q)`.

     Equivalents: NAG `s22za` (`nag_specfun_mathieu_a`); `Special.mathieuA`. *)
  val s22za : int * real -> real

  (* `nag_specfun_mathieu_a (r, q)` evaluates `a_r(q)` (`s22za`). *)
  val nag_specfun_mathieu_a : int * real -> real

  (* `s22zb (r, q)` evaluates the odd Mathieu characteristic value `b_r(q)`.

     Equivalents: NAG `s22za` (`nag_specfun_mathieu_b`); `Special.mathieuB`. *)
  val s22zb : int * real -> real

  (* `nag_specfun_mathieu_b (r, q)` evaluates `b_r(q)` (`s22zb`). *)
  val nag_specfun_mathieu_b : int * real -> real

  (* `nag_specfun_mathieu_ce (r, q, x)` evaluates the even periodic Mathieu function `ce_r(x, q)`. *)
  val nag_specfun_mathieu_ce : int * real * real -> real

  (* `nag_specfun_mathieu_se (r, q, x)` evaluates the odd periodic Mathieu function `se_r(x, q)`. *)
  val nag_specfun_mathieu_se : int * real * real -> real

  (* `nag_specfun_mathieu_mc (kind, r, q, x)` evaluates the even radial Mathieu function `Mc_r^(kind)(x, q)`. *)
  val nag_specfun_mathieu_mc : int * int * real * real -> real

  (* `nag_specfun_mathieu_ms (kind, r, q, x)` evaluates the odd radial Mathieu function `Ms_r^(kind)(x, q)`. *)
  val nag_specfun_mathieu_ms : int * int * real * real -> real

  (* `nag_specfun_chebyshev_t (n, x)` evaluates the Chebyshev polynomial of the first kind `T_n(x)`. *)
  val nag_specfun_chebyshev_t : int * real -> real

  (* `nag_specfun_chebyshev_u (n, x)` evaluates the Chebyshev polynomial of the second kind `U_n(x)`. *)
  val nag_specfun_chebyshev_u : int * real -> real

  (* `nag_specfun_spherical_harmonic (l, m, theta, phi)` evaluates complex `Y_l^m(theta, phi)`. *)
  val nag_specfun_spherical_harmonic : int * int * real * real -> complex

  (* `nag_specfun_hermite_h (n, x)` evaluates the physicist's Hermite polynomial `H_n(x)`. *)
  val nag_specfun_hermite_h : int * real -> real

  (* `nag_specfun_laguerre_l (n, alpha, x)` evaluates the generalized Laguerre polynomial `L_n^(alpha)(x)`. *)
  val nag_specfun_laguerre_l : int * real * real -> real

  (* `nag_specfun_jacobi_p (n, alpha, beta, x)` evaluates the Jacobi polynomial `P_n^(alpha, beta)(x)`. *)
  val nag_specfun_jacobi_p : int * real * real * real -> real

  (* `nag_specfun_riemann_zeta x` evaluates the real Riemann zeta function `zeta(x)`. *)
  val nag_specfun_riemann_zeta : real -> real

  (* `nag_specfun_complex_zeta s` evaluates the complex Riemann zeta function `zeta(s)`. *)
  val nag_specfun_complex_zeta : complex -> complex

  (* `nag_specfun_hurwitz_zeta (s, a)` evaluates the real Hurwitz zeta function `zeta(s, a)`. *)
  val nag_specfun_hurwitz_zeta : real * real -> real

  (* `nag_specfun_dilog x` evaluates the real dilogarithm `Li_2(x)` for `x <= 1`. *)
  val nag_specfun_dilog : real -> real
end
