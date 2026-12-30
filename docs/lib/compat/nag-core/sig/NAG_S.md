# signature NAG_S

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_S**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 223 of 223 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_s\_sig.sml](../../../../../lib/compat/nag/core/nag_s_sig.sml) |

## Synopsis

```sml
signature NAG_S
structure NagS :> NAG_S
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagS`](../str/NagS.md) | NAG Mark 31.1 Chapter S (S01-S22) special functions compatibility facade. | [lib/compat/nag/core/nag\_s.sml](../../../../../lib/compat/nag/core/nag_s.sml) |

NAG Mark 31.1 Chapter `S` (`S01`\-`S22`) special functions compatibility facade.

Shallow delegation over [`Special`](../../../math/float/str/Special.md), [`Complex`](../../../math/float/str/Complex.md), and [`Math`](../../../basis/str/Real.Math.md) exposing canonical
NAG short names ([`s01ba`](#val-s01ba)\-[`s22zb`](#val-s22zb)) and descriptive `nag_specfun_*` aliases.

**Equivalents** NAG Mark 31.1 `S01`\-`S22` ([`s01ba`](#val-s01ba), [`s01ea`](#val-s01ea), [`s07aa`](#val-s07aa), [`s09aa`](#val-s09aa),
[`s09ab`](#val-s09ab), [`s10aa`](#val-s10aa)\-[`s10ac`](#val-s10ac), [`s11aa`](#val-s11aa)\-[`s11ac`](#val-s11ac), [`s13aa`](#val-s13aa)\-[`s13ad`](#val-s13ad), [`s14aa`](#val-s14aa)\-[`s14ba`](#val-s14ba),
[`s15ab`](#val-s15ab)\-[`s15df`](#val-s15df), [`s17ac`](#val-s17ac)\-[`s17dl`](#val-s17dl), [`s18ac`](#val-s18ac)\-[`s18gk`](#val-s18gk), [`s19aa`](#val-s19aa)\-[`s19ad`](#val-s19ad),
[`s20ac`](#val-s20ac), [`s20ad`](#val-s20ad), [`s21ba`](#val-s21ba)\-[`s21ca`](#val-s21ca), [`s22aa`](#val-s22aa)\-[`s22zb`](#val-s22zb)); [`Special`](../../../math/float/str/Special.md); [`Complex`](../../../math/float/str/Complex.md).

## Contents

[Shared types and selectors](#shared-types-and-selectors) &middot;
[S01-S11: Elementary and complex functions](#s01-s11-elementary-and-complex-functions) &middot;
[S13: Exponential, trigonometric, hyperbolic, and logarithmic integrals](#s13-exponential-trigonometric-hyperbolic-and-logarithmic-integrals) &middot;
[S14: Gamma, log-Gamma, polygamma, Beta, and incomplete functions](#s14-gamma-log-gamma-polygamma-beta-and-incomplete-functions) &middot;
[S15: Error, Normal CDF, Dawson, and Faddeeva functions](#s15-error-normal-cdf-dawson-and-faddeeva-functions) &middot;
[S17: Airy, Bessel J/Y, Hankel, spherical Bessel, and zeros](#s17-airy-bessel-jy-hankel-spherical-bessel-and-zeros) &middot;
[S18: Modified Bessel I and K functions](#s18-modified-bessel-i-and-k-functions) &middot;
[S19: Kelvin and Struve functions](#s19-kelvin-and-struve-functions) &middot;
[S20: Fresnel integrals](#s20-fresnel-integrals) &middot;
[S21: Carlson and Legendre elliptic integrals and Jacobian elliptic functions](#s21-carlson-and-legendre-elliptic-integrals-and-jacobian-elliptic-functions) &middot;
[S22: Hypergeometric, Mathieu, orthogonal polynomials, harmonics, zeta, dilog](#s22-hypergeometric-mathieu-orthogonal-polynomials-harmonics-zeta-dilog)

## Interface

<pre>
signature NAG_S =
sig
  type <a href="#type-complex">complex</a> = Complex.t
  datatype <a href="#type-scale_mode">scale_mode</a> =
      <a href="#con-unscaled">Unscaled</a>
    | <a href="#con-scaled">Scaled</a>
  datatype <a href="#type-hankel_kind">hankel_kind</a> =
      <a href="#con-firstkind">FirstKind</a>
    | <a href="#con-secondkind">SecondKind</a>
  val <a href="#val-s01ba">s01ba</a> : real -&gt; real
  val <a href="#val-nag_specfun_log1p">nag_specfun_log1p</a> : real -&gt; real
  val <a href="#val-s01ea">s01ea</a> : complex -&gt; complex
  val <a href="#val-nag_specfun_complex_exp">nag_specfun_complex_exp</a> : complex -&gt; complex
  val <a href="#val-s07aa">s07aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_tan">nag_specfun_tan</a> : real -&gt; real
  val <a href="#val-s09aa">s09aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_arcsin">nag_specfun_arcsin</a> : real -&gt; real
  val <a href="#val-s09ab">s09ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_arccos">nag_specfun_arccos</a> : real -&gt; real
  val <a href="#val-s10aa">s10aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_tanh">nag_specfun_tanh</a> : real -&gt; real
  val <a href="#val-s10ab">s10ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_sinh">nag_specfun_sinh</a> : real -&gt; real
  val <a href="#val-s10ac">s10ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_cosh">nag_specfun_cosh</a> : real -&gt; real
  val <a href="#val-s11aa">s11aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_arctanh">nag_specfun_arctanh</a> : real -&gt; real
  val <a href="#val-s11ab">s11ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_arcsinh">nag_specfun_arcsinh</a> : real -&gt; real
  val <a href="#val-s11ac">s11ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_arccosh">nag_specfun_arccosh</a> : real -&gt; real
  val <a href="#val-nag_specfun_expm1">nag_specfun_expm1</a> : real -&gt; real
  val <a href="#val-nag_specfun_cbrt">nag_specfun_cbrt</a> : real -&gt; real
  val <a href="#val-nag_specfun_sin_pi">nag_specfun_sin_pi</a> : real -&gt; real
  val <a href="#val-nag_specfun_cos_pi">nag_specfun_cos_pi</a> : real -&gt; real
  val <a href="#val-nag_specfun_sinc">nag_specfun_sinc</a> : real -&gt; real
  val <a href="#val-nag_specfun_sinc_pi">nag_specfun_sinc_pi</a> : real -&gt; real
  val <a href="#val-nag_specfun_hypot">nag_specfun_hypot</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_log1mexp">nag_specfun_log1mexp</a> : real -&gt; real
  val <a href="#val-nag_specfun_log1pexp">nag_specfun_log1pexp</a> : real -&gt; real
  val <a href="#val-nag_specfun_logit">nag_specfun_logit</a> : real -&gt; real
  val <a href="#val-nag_specfun_expit">nag_specfun_expit</a> : real -&gt; real
  val <a href="#val-s13aa">s13aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_exp_integral_e1">nag_specfun_exp_integral_e1</a> : real -&gt; real
  val <a href="#val-s13ab">s13ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_exp_integral_ei">nag_specfun_exp_integral_ei</a> : real -&gt; real
  val <a href="#val-s13ac">s13ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_cos_integral">nag_specfun_cos_integral</a> : real -&gt; real
  val <a href="#val-s13ad">s13ad</a> : real -&gt; real
  val <a href="#val-nag_specfun_sin_integral">nag_specfun_sin_integral</a> : real -&gt; real
  val <a href="#val-nag_specfun_exp_integral_en">nag_specfun_exp_integral_en</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_log_integral">nag_specfun_log_integral</a> : real -&gt; real
  val <a href="#val-nag_specfun_sinh_integral">nag_specfun_sinh_integral</a> : real -&gt; real
  val <a href="#val-nag_specfun_cosh_integral">nag_specfun_cosh_integral</a> : real -&gt; real
  val <a href="#val-s14aa">s14aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_gamma">nag_specfun_gamma</a> : real -&gt; real
  val <a href="#val-s14ab">s14ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_lgamma">nag_specfun_lgamma</a> : real -&gt; real
  val <a href="#val-s14ad">s14ad</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_polygamma">nag_specfun_polygamma</a> : int * real -&gt; real
  val <a href="#val-s14ae">s14ae</a> : real -&gt; real
  val <a href="#val-nag_specfun_digamma">nag_specfun_digamma</a> : real -&gt; real
  val <a href="#val-s14af">s14af</a> : real -&gt; real
  val <a href="#val-nag_specfun_trigamma">nag_specfun_trigamma</a> : real -&gt; real
  val <a href="#val-s14ag">s14ag</a> : complex -&gt; complex
  val <a href="#val-nag_specfun_complex_lgamma">nag_specfun_complex_lgamma</a> : complex -&gt; complex
  val <a href="#val-s14ah">s14ah</a> : complex -&gt; complex
  val <a href="#val-nag_specfun_complex_gamma">nag_specfun_complex_gamma</a> : complex -&gt; complex
  val <a href="#val-s14ba">s14ba</a> : real * real -&gt; {<a href="#fld-s14ba.p">p</a> : real, <a href="#fld-s14ba.q">q</a> : real}
  val <a href="#val-nag_specfun_gamma_incomplete">nag_specfun_gamma_incomplete</a> : real * real -&gt; {<a href="#fld-nag_specfun_gamma_incomplete.p">p</a> : real, <a href="#fld-nag_specfun_gamma_incomplete.q">q</a> : real}
  val <a href="#val-nag_specfun_beta">nag_specfun_beta</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_lbeta">nag_specfun_lbeta</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_gamma_inc_p">nag_specfun_gamma_inc_p</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_gamma_inc_q">nag_specfun_gamma_inc_q</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_gamma_inc_p_inv">nag_specfun_gamma_inc_p_inv</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_gamma_inc_q_inv">nag_specfun_gamma_inc_q_inv</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_beta_inc">nag_specfun_beta_inc</a> : real * real * real -&gt; real
  val <a href="#val-nag_specfun_beta_inc_inv">nag_specfun_beta_inc_inv</a> : real * real * real -&gt; real
  val <a href="#val-s15ab">s15ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_cdf_normal">nag_specfun_cdf_normal</a> : real -&gt; real
  val <a href="#val-s15ac">s15ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_cdf_normal_comp">nag_specfun_cdf_normal_comp</a> : real -&gt; real
  val <a href="#val-s15ad">s15ad</a> : real -&gt; real
  val <a href="#val-nag_specfun_erfc">nag_specfun_erfc</a> : real -&gt; real
  val <a href="#val-s15ae">s15ae</a> : real -&gt; real
  val <a href="#val-nag_specfun_erf">nag_specfun_erf</a> : real -&gt; real
  val <a href="#val-s15af">s15af</a> : real -&gt; real
  val <a href="#val-nag_specfun_dawson">nag_specfun_dawson</a> : real -&gt; real
  val <a href="#val-s15ag">s15ag</a> : real -&gt; real
  val <a href="#val-nag_specfun_erfcx">nag_specfun_erfcx</a> : real -&gt; real
  val <a href="#val-s15dd">s15dd</a> : complex -&gt; complex
  val <a href="#val-nag_specfun_faddeeva">nag_specfun_faddeeva</a> : complex -&gt; complex
  val <a href="#val-s15df">s15df</a> : real -&gt; real
  val <a href="#val-nag_specfun_erfi">nag_specfun_erfi</a> : real -&gt; real
  val <a href="#val-nag_specfun_erfinv">nag_specfun_erfinv</a> : real -&gt; real
  val <a href="#val-nag_specfun_erfcinv">nag_specfun_erfcinv</a> : real -&gt; real
  val <a href="#val-nag_specfun_log_ndtr">nag_specfun_log_ndtr</a> : real -&gt; real
  val <a href="#val-nag_specfun_owens_t">nag_specfun_owens_t</a> : real * real -&gt; real
  val <a href="#val-s17ac">s17ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_y0">nag_specfun_bessel_y0</a> : real -&gt; real
  val <a href="#val-s17ad">s17ad</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_y1">nag_specfun_bessel_y1</a> : real -&gt; real
  val <a href="#val-s17ae">s17ae</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_j0">nag_specfun_bessel_j0</a> : real -&gt; real
  val <a href="#val-s17af">s17af</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_j1">nag_specfun_bessel_j1</a> : real -&gt; real
  val <a href="#val-s17ag">s17ag</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_ai">nag_specfun_airy_ai</a> : real -&gt; real
  val <a href="#val-s17ah">s17ah</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_bi">nag_specfun_airy_bi</a> : real -&gt; real
  val <a href="#val-s17aj">s17aj</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_ai_deriv">nag_specfun_airy_ai_deriv</a> : real -&gt; real
  val <a href="#val-s17ak">s17ak</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_bi_deriv">nag_specfun_airy_bi_deriv</a> : real -&gt; real
  val <a href="#val-s17dc">s17dc</a> : {<a href="#fld-s17dc.nu">nu</a> : real, <a href="#fld-s17dc.z">z</a> : complex, <a href="#fld-s17dc.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_bessel_y_complex">nag_specfun_bessel_y_complex</a> : {<a href="#fld-nag_specfun_bessel_y_complex.nu">nu</a> : real, <a href="#fld-nag_specfun_bessel_y_complex.z">z</a> : complex, <a href="#fld-nag_specfun_bessel_y_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-s17de">s17de</a> : {<a href="#fld-s17de.nu">nu</a> : real, <a href="#fld-s17de.z">z</a> : complex, <a href="#fld-s17de.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_bessel_j_complex">nag_specfun_bessel_j_complex</a> : {<a href="#fld-nag_specfun_bessel_j_complex.nu">nu</a> : real, <a href="#fld-nag_specfun_bessel_j_complex.z">z</a> : complex, <a href="#fld-nag_specfun_bessel_j_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-s17dg">s17dg</a> : {<a href="#fld-s17dg.deriv">deriv</a> : bool, <a href="#fld-s17dg.z">z</a> : complex, <a href="#fld-s17dg.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_airy_ai_complex">nag_specfun_airy_ai_complex</a> : {<a href="#fld-nag_specfun_airy_ai_complex.deriv">deriv</a> : bool, <a href="#fld-nag_specfun_airy_ai_complex.z">z</a> : complex, <a href="#fld-nag_specfun_airy_ai_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-s17dh">s17dh</a> : {<a href="#fld-s17dh.deriv">deriv</a> : bool, <a href="#fld-s17dh.z">z</a> : complex, <a href="#fld-s17dh.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_airy_bi_complex">nag_specfun_airy_bi_complex</a> : {<a href="#fld-nag_specfun_airy_bi_complex.deriv">deriv</a> : bool, <a href="#fld-nag_specfun_airy_bi_complex.z">z</a> : complex, <a href="#fld-nag_specfun_airy_bi_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-s17dl">s17dl</a> : {<a href="#fld-s17dl.kind">kind</a> : hankel_kind, <a href="#fld-s17dl.nu">nu</a> : real, <a href="#fld-s17dl.z">z</a> : complex, <a href="#fld-s17dl.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_hankel_complex">nag_specfun_hankel_complex</a> : {<a href="#fld-nag_specfun_hankel_complex.kind">kind</a> : hankel_kind, <a href="#fld-nag_specfun_hankel_complex.nu">nu</a> : real, <a href="#fld-nag_specfun_hankel_complex.z">z</a> : complex, <a href="#fld-nag_specfun_hankel_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_bessel_jn">nag_specfun_bessel_jn</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_bessel_yn">nag_specfun_bessel_yn</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_bessel_j">nag_specfun_bessel_j</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_y">nag_specfun_bessel_y</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_je">nag_specfun_bessel_je</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_ye">nag_specfun_bessel_ye</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_airy_ai_scaled">nag_specfun_airy_ai_scaled</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_bi_scaled">nag_specfun_airy_bi_scaled</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_ai_deriv_scaled">nag_specfun_airy_ai_deriv_scaled</a> : real -&gt; real
  val <a href="#val-nag_specfun_airy_bi_deriv_scaled">nag_specfun_airy_bi_deriv_scaled</a> : real -&gt; real
  val <a href="#val-nag_specfun_sph_bessel_j">nag_specfun_sph_bessel_j</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_sph_bessel_y">nag_specfun_sph_bessel_y</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_bessel_j_zero">nag_specfun_bessel_j_zero</a> : real * int -&gt; real
  val <a href="#val-nag_specfun_bessel_y_zero">nag_specfun_bessel_y_zero</a> : real * int -&gt; real
  val <a href="#val-s18ac">s18ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_k0">nag_specfun_bessel_k0</a> : real -&gt; real
  val <a href="#val-s18ad">s18ad</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_k1">nag_specfun_bessel_k1</a> : real -&gt; real
  val <a href="#val-s18ae">s18ae</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_i0">nag_specfun_bessel_i0</a> : real -&gt; real
  val <a href="#val-s18af">s18af</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_i1">nag_specfun_bessel_i1</a> : real -&gt; real
  val <a href="#val-s18cc">s18cc</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_k0_scaled">nag_specfun_bessel_k0_scaled</a> : real -&gt; real
  val <a href="#val-s18cd">s18cd</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_k1_scaled">nag_specfun_bessel_k1_scaled</a> : real -&gt; real
  val <a href="#val-s18ce">s18ce</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_i0_scaled">nag_specfun_bessel_i0_scaled</a> : real -&gt; real
  val <a href="#val-s18cf">s18cf</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_i1_scaled">nag_specfun_bessel_i1_scaled</a> : real -&gt; real
  val <a href="#val-s18dc">s18dc</a> : {<a href="#fld-s18dc.nu">nu</a> : real, <a href="#fld-s18dc.z">z</a> : complex, <a href="#fld-s18dc.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_bessel_k_complex">nag_specfun_bessel_k_complex</a> : {<a href="#fld-nag_specfun_bessel_k_complex.nu">nu</a> : real, <a href="#fld-nag_specfun_bessel_k_complex.z">z</a> : complex, <a href="#fld-nag_specfun_bessel_k_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-s18de">s18de</a> : {<a href="#fld-s18de.nu">nu</a> : real, <a href="#fld-s18de.z">z</a> : complex, <a href="#fld-s18de.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-nag_specfun_bessel_i_complex">nag_specfun_bessel_i_complex</a> : {<a href="#fld-nag_specfun_bessel_i_complex.nu">nu</a> : real, <a href="#fld-nag_specfun_bessel_i_complex.z">z</a> : complex, <a href="#fld-nag_specfun_bessel_i_complex.scale">scale</a> : scale_mode} -&gt; complex
  val <a href="#val-s18ek">s18ek</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_i_real">nag_specfun_bessel_i_real</a> : real * real -&gt; real
  val <a href="#val-s18gk">s18gk</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_k_real">nag_specfun_bessel_k_real</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_ie">nag_specfun_bessel_ie</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_bessel_ke">nag_specfun_bessel_ke</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_sph_bessel_i">nag_specfun_sph_bessel_i</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_sph_bessel_k">nag_specfun_sph_bessel_k</a> : int * real -&gt; real
  val <a href="#val-s19aa">s19aa</a> : real -&gt; real
  val <a href="#val-nag_specfun_kelvin_ber">nag_specfun_kelvin_ber</a> : real -&gt; real
  val <a href="#val-s19ab">s19ab</a> : real -&gt; real
  val <a href="#val-nag_specfun_kelvin_bei">nag_specfun_kelvin_bei</a> : real -&gt; real
  val <a href="#val-s19ac">s19ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_kelvin_ker">nag_specfun_kelvin_ker</a> : real -&gt; real
  val <a href="#val-s19ad">s19ad</a> : real -&gt; real
  val <a href="#val-nag_specfun_kelvin_kei">nag_specfun_kelvin_kei</a> : real -&gt; real
  val <a href="#val-nag_specfun_struve_h">nag_specfun_struve_h</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_struve_l">nag_specfun_struve_l</a> : real * real -&gt; real
  val <a href="#val-s20ac">s20ac</a> : real -&gt; real
  val <a href="#val-nag_specfun_fresnel_s">nag_specfun_fresnel_s</a> : real -&gt; real
  val <a href="#val-s20ad">s20ad</a> : real -&gt; real
  val <a href="#val-nag_specfun_fresnel_c">nag_specfun_fresnel_c</a> : real -&gt; real
  val <a href="#val-s21ba">s21ba</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_rc">nag_specfun_ellipint_rc</a> : real * real -&gt; real
  val <a href="#val-s21bb">s21bb</a> : real * real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_rf">nag_specfun_ellipint_rf</a> : real * real * real -&gt; real
  val <a href="#val-s21bc">s21bc</a> : real * real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_rd">nag_specfun_ellipint_rd</a> : real * real * real -&gt; real
  val <a href="#val-s21bd">s21bd</a> : real * real * real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_rj">nag_specfun_ellipint_rj</a> : real * real * real * real -&gt; real
  val <a href="#val-s21be">s21be</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_f">nag_specfun_ellipint_f</a> : real * real -&gt; real
  val <a href="#val-s21bf">s21bf</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_e_inc">nag_specfun_ellipint_e_inc</a> : real * real -&gt; real
  val <a href="#val-s21bg">s21bg</a> : real * real * real -&gt; real
  val <a href="#val-nag_specfun_ellipint_pi">nag_specfun_ellipint_pi</a> : real * real * real -&gt; real
  val <a href="#val-s21bh">s21bh</a> : real -&gt; real
  val <a href="#val-nag_specfun_ellipint_k">nag_specfun_ellipint_k</a> : real -&gt; real
  val <a href="#val-s21bj">s21bj</a> : real -&gt; real
  val <a href="#val-nag_specfun_ellipint_e">nag_specfun_ellipint_e</a> : real -&gt; real
  val <a href="#val-s21ca">s21ca</a> : real * real -&gt; {<a href="#fld-s21ca.sn">sn</a> : real, <a href="#fld-s21ca.cn">cn</a> : real, <a href="#fld-s21ca.dn">dn</a> : real, <a href="#fld-s21ca.ph">ph</a> : real}
  val <a href="#val-nag_specfun_jacobian_ellip">nag_specfun_jacobian_ellip</a> : real * real -&gt; {<a href="#fld-nag_specfun_jacobian_ellip.sn">sn</a> : real, <a href="#fld-nag_specfun_jacobian_ellip.cn">cn</a> : real, <a href="#fld-nag_specfun_jacobian_ellip.dn">dn</a> : real, <a href="#fld-nag_specfun_jacobian_ellip.ph">ph</a> : real}
  val <a href="#val-s22aa">s22aa</a> : int * int * real -&gt; real
  val <a href="#val-nag_specfun_legendre_p">nag_specfun_legendre_p</a> : int * int * real -&gt; real
  val <a href="#val-nag_specfun_legendre_poly">nag_specfun_legendre_poly</a> : int * real -&gt; real
  val <a href="#val-s22ba">s22ba</a> : real * real * real -&gt; real
  val <a href="#val-nag_specfun_hyperg_1f1">nag_specfun_hyperg_1f1</a> : real * real * real -&gt; real
  val <a href="#val-s22bb">s22bb</a> : real * real * real -&gt; real
  val <a href="#val-nag_specfun_hyperg_u">nag_specfun_hyperg_u</a> : real * real * real -&gt; real
  val <a href="#val-s22be">s22be</a> : real * real * real * real -&gt; real
  val <a href="#val-nag_specfun_hyperg_2f1">nag_specfun_hyperg_2f1</a> : real * real * real * real -&gt; real
  val <a href="#val-s22bf">s22bf</a> : complex * complex * complex * complex -&gt; complex
  val <a href="#val-nag_specfun_hyperg_2f1_complex">nag_specfun_hyperg_2f1_complex</a> : complex * complex * complex * complex -&gt; complex
  val <a href="#val-s22za">s22za</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_mathieu_a">nag_specfun_mathieu_a</a> : int * real -&gt; real
  val <a href="#val-s22zb">s22zb</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_mathieu_b">nag_specfun_mathieu_b</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_mathieu_ce">nag_specfun_mathieu_ce</a> : int * real * real -&gt; real
  val <a href="#val-nag_specfun_mathieu_se">nag_specfun_mathieu_se</a> : int * real * real -&gt; real
  val <a href="#val-nag_specfun_mathieu_mc">nag_specfun_mathieu_mc</a> : int * int * real * real -&gt; real
  val <a href="#val-nag_specfun_mathieu_ms">nag_specfun_mathieu_ms</a> : int * int * real * real -&gt; real
  val <a href="#val-nag_specfun_chebyshev_t">nag_specfun_chebyshev_t</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_chebyshev_u">nag_specfun_chebyshev_u</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_spherical_harmonic">nag_specfun_spherical_harmonic</a> : int * int * real * real -&gt; complex
  val <a href="#val-nag_specfun_hermite_h">nag_specfun_hermite_h</a> : int * real -&gt; real
  val <a href="#val-nag_specfun_laguerre_l">nag_specfun_laguerre_l</a> : int * real * real -&gt; real
  val <a href="#val-nag_specfun_jacobi_p">nag_specfun_jacobi_p</a> : int * real * real * real -&gt; real
  val <a href="#val-nag_specfun_riemann_zeta">nag_specfun_riemann_zeta</a> : real -&gt; real
  val <a href="#val-nag_specfun_complex_zeta">nag_specfun_complex_zeta</a> : complex -&gt; complex
  val <a href="#val-nag_specfun_hurwitz_zeta">nag_specfun_hurwitz_zeta</a> : real * real -&gt; real
  val <a href="#val-nag_specfun_dilog">nag_specfun_dilog</a> : real -&gt; real
end
</pre>

## Shared types and selectors

### <a name="type-complex"></a>`complex`

```sml
type complex = Complex.t
```

Complex number in rectangular Cartesian form ([`Complex.t`](../../../math/float/sig/COMPLEX.md#type-t)).

### <a name="type-scale_mode"></a>`scale_mode`

```sml
datatype scale_mode =
    Unscaled
  | Scaled
```

Scaling mode for complex Airy, Bessel, and Hankel evaluations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unscaled"></a>`Unscaled` |  | Return unscaled special function value. |
| <a name="con-scaled"></a>`Scaled` |  | Return exponentially scaled special function value. |

### <a name="type-hankel_kind"></a>`hankel_kind`

```sml
datatype hankel_kind =
    FirstKind
  | SecondKind
```

Kind selector for Hankel functions ([`s17dl`](#val-s17dl)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-firstkind"></a>`FirstKind` |  | Hankel function of the first kind `H_nu^(1)(z)`. |
| <a name="con-secondkind"></a>`SecondKind` |  | Hankel function of the second kind `H_nu^(2)(z)`. |

## S01-S11: Elementary and complex functions

### <a name="val-s01ba"></a>`s01ba`

```sml
val s01ba : real -> real
```

`s01ba x` evaluates `ln(1 + x)` without cancellation near zero.

**Equivalents** NAG [`s01ba`](#val-s01ba) ([`nag_specfun_log1p`](#val-nag_specfun_log1p)); [`Special.log1p`](../../../math/float/sig/SPECIAL.md#val-log1p).

### <a name="val-nag_specfun_log1p"></a>`nag_specfun_log1p`

```sml
val nag_specfun_log1p : real -> real
```

`nag_specfun_log1p x` evaluates `ln(1 + x)` ([`s01ba`](#val-s01ba)).

### <a name="val-s01ea"></a>`s01ea`

```sml
val s01ea : complex -> complex
```

`s01ea z` evaluates the complex exponential `exp(z)`.

**Equivalents** NAG [`s01ea`](#val-s01ea) ([`nag_specfun_complex_exp`](#val-nag_specfun_complex_exp)); [`Complex.exp`](../../../math/float/sig/COMPLEX.md#val-exp).

### <a name="val-nag_specfun_complex_exp"></a>`nag_specfun_complex_exp`

```sml
val nag_specfun_complex_exp : complex -> complex
```

`nag_specfun_complex_exp z` evaluates the complex exponential `exp(z)` ([`s01ea`](#val-s01ea)).

### <a name="val-s07aa"></a>`s07aa`

```sml
val s07aa : real -> real
```

`s07aa x` evaluates the real tangent `tan(x)`.

**Equivalents** NAG [`s07aa`](#val-s07aa) ([`nag_specfun_tan`](#val-nag_specfun_tan)); [`Math.tan`](../../../basis/sig/MATH.md#val-tan).

### <a name="val-nag_specfun_tan"></a>`nag_specfun_tan`

```sml
val nag_specfun_tan : real -> real
```

`nag_specfun_tan x` evaluates `tan(x)` ([`s07aa`](#val-s07aa)).

### <a name="val-s09aa"></a>`s09aa`

```sml
val s09aa : real -> real
```

`s09aa x` evaluates the real inverse sine `arcsin(x)` on `[~1, 1]`.

**Equivalents** NAG [`s09aa`](#val-s09aa) ([`nag_specfun_arcsin`](#val-nag_specfun_arcsin)); [`Math.asin`](../../../basis/sig/MATH.md#val-asin).

### <a name="val-nag_specfun_arcsin"></a>`nag_specfun_arcsin`

```sml
val nag_specfun_arcsin : real -> real
```

`nag_specfun_arcsin x` evaluates `arcsin(x)` ([`s09aa`](#val-s09aa)).

### <a name="val-s09ab"></a>`s09ab`

```sml
val s09ab : real -> real
```

`s09ab x` evaluates the real inverse cosine `arccos(x)` on `[~1, 1]`.

**Equivalents** NAG [`s09ab`](#val-s09ab) ([`nag_specfun_arccos`](#val-nag_specfun_arccos)); [`Math.acos`](../../../basis/sig/MATH.md#val-acos).

### <a name="val-nag_specfun_arccos"></a>`nag_specfun_arccos`

```sml
val nag_specfun_arccos : real -> real
```

`nag_specfun_arccos x` evaluates `arccos(x)` ([`s09ab`](#val-s09ab)).

### <a name="val-s10aa"></a>`s10aa`

```sml
val s10aa : real -> real
```

`s10aa x` evaluates the real hyperbolic tangent `tanh(x)`.

**Equivalents** NAG [`s10aa`](#val-s10aa) ([`nag_specfun_tanh`](#val-nag_specfun_tanh)); [`Math.tanh`](../../../basis/sig/MATH.md#val-tanh).

### <a name="val-nag_specfun_tanh"></a>`nag_specfun_tanh`

```sml
val nag_specfun_tanh : real -> real
```

`nag_specfun_tanh x` evaluates `tanh(x)` ([`s10aa`](#val-s10aa)).

### <a name="val-s10ab"></a>`s10ab`

```sml
val s10ab : real -> real
```

`s10ab x` evaluates the real hyperbolic sine `sinh(x)`.

**Equivalents** NAG [`s10ab`](#val-s10ab) ([`nag_specfun_sinh`](#val-nag_specfun_sinh)); [`Math.sinh`](../../../basis/sig/MATH.md#val-sinh).

### <a name="val-nag_specfun_sinh"></a>`nag_specfun_sinh`

```sml
val nag_specfun_sinh : real -> real
```

`nag_specfun_sinh x` evaluates `sinh(x)` ([`s10ab`](#val-s10ab)).

### <a name="val-s10ac"></a>`s10ac`

```sml
val s10ac : real -> real
```

`s10ac x` evaluates the real hyperbolic cosine `cosh(x)`.

**Equivalents** NAG [`s10ac`](#val-s10ac) ([`nag_specfun_cosh`](#val-nag_specfun_cosh)); [`Math.cosh`](../../../basis/sig/MATH.md#val-cosh).

### <a name="val-nag_specfun_cosh"></a>`nag_specfun_cosh`

```sml
val nag_specfun_cosh : real -> real
```

`nag_specfun_cosh x` evaluates `cosh(x)` ([`s10ac`](#val-s10ac)).

### <a name="val-s11aa"></a>`s11aa`

```sml
val s11aa : real -> real
```

`s11aa x` evaluates the real inverse hyperbolic tangent `arctanh(x)` on `(~1, 1)`.

**Equivalents** NAG [`s11aa`](#val-s11aa) ([`nag_specfun_arctanh`](#val-nag_specfun_arctanh)); [`Complex.atanh`](../../../math/float/sig/COMPLEX.md#val-atanh).

### <a name="val-nag_specfun_arctanh"></a>`nag_specfun_arctanh`

```sml
val nag_specfun_arctanh : real -> real
```

`nag_specfun_arctanh x` evaluates `arctanh(x)` ([`s11aa`](#val-s11aa)).

### <a name="val-s11ab"></a>`s11ab`

```sml
val s11ab : real -> real
```

`s11ab x` evaluates the real inverse hyperbolic sine `arcsinh(x)`.

**Equivalents** NAG [`s11ab`](#val-s11ab) ([`nag_specfun_arcsinh`](#val-nag_specfun_arcsinh)); [`Complex.asinh`](../../../math/float/sig/COMPLEX.md#val-asinh).

### <a name="val-nag_specfun_arcsinh"></a>`nag_specfun_arcsinh`

```sml
val nag_specfun_arcsinh : real -> real
```

`nag_specfun_arcsinh x` evaluates `arcsinh(x)` ([`s11ab`](#val-s11ab)).

### <a name="val-s11ac"></a>`s11ac`

```sml
val s11ac : real -> real
```

`s11ac x` evaluates the real inverse hyperbolic cosine `arccosh(x)` for `x >= 1`.

**Equivalents** NAG [`s11ac`](#val-s11ac) ([`nag_specfun_arccosh`](#val-nag_specfun_arccosh)); [`Complex.acosh`](../../../math/float/sig/COMPLEX.md#val-acosh).

### <a name="val-nag_specfun_arccosh"></a>`nag_specfun_arccosh`

```sml
val nag_specfun_arccosh : real -> real
```

`nag_specfun_arccosh x` evaluates `arccosh(x)` ([`s11ac`](#val-s11ac)).

### <a name="val-nag_specfun_expm1"></a>`nag_specfun_expm1`

```sml
val nag_specfun_expm1 : real -> real
```

`nag_specfun_expm1 x` evaluates `exp(x) - 1` without cancellation near zero.

### <a name="val-nag_specfun_cbrt"></a>`nag_specfun_cbrt`

```sml
val nag_specfun_cbrt : real -> real
```

`nag_specfun_cbrt x` evaluates the real cube root `x^(1/3)`.

### <a name="val-nag_specfun_sin_pi"></a>`nag_specfun_sin_pi`

```sml
val nag_specfun_sin_pi : real -> real
```

`nag_specfun_sin_pi x` evaluates `sin(pi * x)` accurately.

### <a name="val-nag_specfun_cos_pi"></a>`nag_specfun_cos_pi`

```sml
val nag_specfun_cos_pi : real -> real
```

`nag_specfun_cos_pi x` evaluates `cos(pi * x)` accurately.

### <a name="val-nag_specfun_sinc"></a>`nag_specfun_sinc`

```sml
val nag_specfun_sinc : real -> real
```

`nag_specfun_sinc x` evaluates `sin(x) / x` with `sinc 0.0 = 1.0`.

### <a name="val-nag_specfun_sinc_pi"></a>`nag_specfun_sinc_pi`

```sml
val nag_specfun_sinc_pi : real -> real
```

`nag_specfun_sinc_pi x` evaluates `sin(pi * x) / (pi * x)` with `sincPi 0.0 = 1.0`.

### <a name="val-nag_specfun_hypot"></a>`nag_specfun_hypot`

```sml
val nag_specfun_hypot : real * real -> real
```

`nag_specfun_hypot (x, y)` evaluates `sqrt(x^2 + y^2)` without spurious overflow.

### <a name="val-nag_specfun_log1mexp"></a>`nag_specfun_log1mexp`

```sml
val nag_specfun_log1mexp : real -> real
```

`nag_specfun_log1mexp x` evaluates `ln(1 - exp(~x))` for `x >= 0`.

### <a name="val-nag_specfun_log1pexp"></a>`nag_specfun_log1pexp`

```sml
val nag_specfun_log1pexp : real -> real
```

`nag_specfun_log1pexp x` evaluates `ln(1 + exp x)` without overflow.

### <a name="val-nag_specfun_logit"></a>`nag_specfun_logit`

```sml
val nag_specfun_logit : real -> real
```

`nag_specfun_logit p` evaluates `ln(p / (1 - p))` on `[0, 1]`.

### <a name="val-nag_specfun_expit"></a>`nag_specfun_expit`

```sml
val nag_specfun_expit : real -> real
```

`nag_specfun_expit x` evaluates `1 / (1 + exp(~x))`.

## S13: Exponential, trigonometric, hyperbolic, and logarithmic integrals

### <a name="val-s13aa"></a>`s13aa`

```sml
val s13aa : real -> real
```

`s13aa x` evaluates the exponential integral `E_1(x)` for `x > 0`.

**Equivalents** NAG [`s13aa`](#val-s13aa) ([`nag_specfun_exp_integral_e1`](#val-nag_specfun_exp_integral_e1)); [`Special.expIntE1`](../../../math/float/sig/SPECIAL.md#val-expinte1).

### <a name="val-nag_specfun_exp_integral_e1"></a>`nag_specfun_exp_integral_e1`

```sml
val nag_specfun_exp_integral_e1 : real -> real
```

`nag_specfun_exp_integral_e1 x` evaluates `E_1(x)` ([`s13aa`](#val-s13aa)).

### <a name="val-s13ab"></a>`s13ab`

```sml
val s13ab : real -> real
```

`s13ab x` evaluates the Cauchy principal value exponential integral `Ei(x)`.

**Equivalents** NAG [`s13aa`](#val-s13aa) ([`nag_specfun_exp_integral_ei`](#val-nag_specfun_exp_integral_ei)); [`Special.expIntEi`](../../../math/float/sig/SPECIAL.md#val-expintei).

### <a name="val-nag_specfun_exp_integral_ei"></a>`nag_specfun_exp_integral_ei`

```sml
val nag_specfun_exp_integral_ei : real -> real
```

`nag_specfun_exp_integral_ei x` evaluates `Ei(x)` ([`s13ab`](#val-s13ab)).

### <a name="val-s13ac"></a>`s13ac`

```sml
val s13ac : real -> real
```

`s13ac x` evaluates the cosine integral `Ci(x)` for `x > 0`.

**Equivalents** NAG [`s13ac`](#val-s13ac) ([`nag_specfun_cos_integral`](#val-nag_specfun_cos_integral)); [`Special.cosIntCi`](../../../math/float/sig/SPECIAL.md#val-cosintci).

### <a name="val-nag_specfun_cos_integral"></a>`nag_specfun_cos_integral`

```sml
val nag_specfun_cos_integral : real -> real
```

`nag_specfun_cos_integral x` evaluates `Ci(x)` ([`s13ac`](#val-s13ac)).

### <a name="val-s13ad"></a>`s13ad`

```sml
val s13ad : real -> real
```

`s13ad x` evaluates the sine integral `Si(x)`.

**Equivalents** NAG [`s13ad`](#val-s13ad) ([`nag_specfun_sin_integral`](#val-nag_specfun_sin_integral)); [`Special.sinIntSi`](../../../math/float/sig/SPECIAL.md#val-sinintsi).

### <a name="val-nag_specfun_sin_integral"></a>`nag_specfun_sin_integral`

```sml
val nag_specfun_sin_integral : real -> real
```

`nag_specfun_sin_integral x` evaluates `Si(x)` ([`s13ad`](#val-s13ad)).

### <a name="val-nag_specfun_exp_integral_en"></a>`nag_specfun_exp_integral_en`

```sml
val nag_specfun_exp_integral_en : int * real -> real
```

`nag_specfun_exp_integral_en (n, x)` evaluates `E_n(x)` for `n >= 0` and `x >= 0`.

### <a name="val-nag_specfun_log_integral"></a>`nag_specfun_log_integral`

```sml
val nag_specfun_log_integral : real -> real
```

`nag_specfun_log_integral x` evaluates the logarithmic integral `li(x)` for `x >= 0`.

### <a name="val-nag_specfun_sinh_integral"></a>`nag_specfun_sinh_integral`

```sml
val nag_specfun_sinh_integral : real -> real
```

`nag_specfun_sinh_integral x` evaluates the hyperbolic sine integral `Shi(x)`.

### <a name="val-nag_specfun_cosh_integral"></a>`nag_specfun_cosh_integral`

```sml
val nag_specfun_cosh_integral : real -> real
```

`nag_specfun_cosh_integral x` evaluates the hyperbolic cosine integral `Chi(x)` for `x > 0`.

## S14: Gamma, log-Gamma, polygamma, Beta, and incomplete functions

### <a name="val-s14aa"></a>`s14aa`

```sml
val s14aa : real -> real
```

`s14aa x` evaluates the real Euler Gamma function `Gamma(x)`.

**Equivalents** NAG [`s14aa`](#val-s14aa) ([`nag_specfun_gamma`](#val-nag_specfun_gamma)); [`Special.gamma`](../../../math/float/sig/SPECIAL.md#val-gamma).

### <a name="val-nag_specfun_gamma"></a>`nag_specfun_gamma`

```sml
val nag_specfun_gamma : real -> real
```

`nag_specfun_gamma x` evaluates `Gamma(x)` ([`s14aa`](#val-s14aa)).

### <a name="val-s14ab"></a>`s14ab`

```sml
val s14ab : real -> real
```

`s14ab x` evaluates `ln |Gamma(x)|` accurately for large arguments.

**Equivalents** NAG [`s14ab`](#val-s14ab) ([`nag_specfun_lgamma`](#val-nag_specfun_lgamma)); [`Special.lgamma`](../../../math/float/sig/SPECIAL.md#val-lgamma).

### <a name="val-nag_specfun_lgamma"></a>`nag_specfun_lgamma`

```sml
val nag_specfun_lgamma : real -> real
```

`nag_specfun_lgamma x` evaluates `ln |Gamma(x)|` ([`s14ab`](#val-s14ab)).

### <a name="val-s14ad"></a>`s14ad`

```sml
val s14ad : int * real -> real
```

`s14ad (n, x)` evaluates the polygamma function `psi^(n)(x)`.

**Equivalents** NAG [`s14ad`](#val-s14ad) ([`nag_specfun_polygamma`](#val-nag_specfun_polygamma)); [`Special.polygamma`](../../../math/float/sig/SPECIAL.md#val-polygamma).

### <a name="val-nag_specfun_polygamma"></a>`nag_specfun_polygamma`

```sml
val nag_specfun_polygamma : int * real -> real
```

`nag_specfun_polygamma (n, x)` evaluates `psi^(n)(x)` ([`s14ad`](#val-s14ad)).

### <a name="val-s14ae"></a>`s14ae`

```sml
val s14ae : real -> real
```

`s14ae x` evaluates the digamma function `psi(x)`.

**Equivalents** NAG [`s14ad`](#val-s14ad) (`n = 0`); [`Special.digamma`](../../../math/float/sig/SPECIAL.md#val-digamma).

### <a name="val-nag_specfun_digamma"></a>`nag_specfun_digamma`

```sml
val nag_specfun_digamma : real -> real
```

`nag_specfun_digamma x` evaluates `psi(x)` ([`s14ae`](#val-s14ae)).

### <a name="val-s14af"></a>`s14af`

```sml
val s14af : real -> real
```

`s14af x` evaluates the trigamma function `psi'(x)`.

**Equivalents** NAG [`s14ad`](#val-s14ad) (`n = 1`); [`Special.trigamma`](../../../math/float/sig/SPECIAL.md#val-trigamma).

### <a name="val-nag_specfun_trigamma"></a>`nag_specfun_trigamma`

```sml
val nag_specfun_trigamma : real -> real
```

`nag_specfun_trigamma x` evaluates `psi'(x)` ([`s14af`](#val-s14af)).

### <a name="val-s14ag"></a>`s14ag`

```sml
val s14ag : complex -> complex
```

`s14ag z` evaluates the principal complex log-gamma function `ln Gamma(z)`.

**Equivalents** NAG [`s14ag`](#val-s14ag) ([`nag_specfun_complex_lgamma`](#val-nag_specfun_complex_lgamma)); [`Special.clgamma`](../../../math/float/sig/SPECIAL.md#val-clgamma).

### <a name="val-nag_specfun_complex_lgamma"></a>`nag_specfun_complex_lgamma`

```sml
val nag_specfun_complex_lgamma : complex -> complex
```

`nag_specfun_complex_lgamma z` evaluates `ln Gamma(z)` ([`s14ag`](#val-s14ag)).

### <a name="val-s14ah"></a>`s14ah`

```sml
val s14ah : complex -> complex
```

`s14ah z` evaluates the complex Euler Gamma function `Gamma(z)`.

**Equivalents** NAG [`s14ag`](#val-s14ag); [`Complex.gamma`](../../../math/float/sig/COMPLEX.md#val-gamma).

### <a name="val-nag_specfun_complex_gamma"></a>`nag_specfun_complex_gamma`

```sml
val nag_specfun_complex_gamma : complex -> complex
```

`nag_specfun_complex_gamma z` evaluates `Gamma(z)` ([`s14ah`](#val-s14ah)).

### <a name="val-s14ba"></a>`s14ba`

```sml
val s14ba : real * real -> {p : real, q : real}
```

`s14ba (a, x)` evaluates regularized lower and upper incomplete gamma `{p = P(a, x), q = Q(a, x)}`.

**Equivalents** NAG [`s14ba`](#val-s14ba) ([`nag_specfun_gamma_incomplete`](#val-nag_specfun_gamma_incomplete)); [`Special.regGammaP`](../../../math/float/sig/SPECIAL.md#val-reggammap), [`Special.regGammaQ`](../../../math/float/sig/SPECIAL.md#val-reggammaq).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s14ba.p"></a>`p` | `real` |  |
| <a name="fld-s14ba.q"></a>`q` | `real` |  |

### <a name="val-nag_specfun_gamma_incomplete"></a>`nag_specfun_gamma_incomplete`

```sml
val nag_specfun_gamma_incomplete : real * real -> {p : real, q : real}
```

`nag_specfun_gamma_incomplete (a, x)` evaluates `{p = P(a, x), q = Q(a, x)}` ([`s14ba`](#val-s14ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_gamma_incomplete.p"></a>`p` | `real` |  |
| <a name="fld-nag_specfun_gamma_incomplete.q"></a>`q` | `real` |  |

### <a name="val-nag_specfun_beta"></a>`nag_specfun_beta`

```sml
val nag_specfun_beta : real * real -> real
```

`nag_specfun_beta (a, b)` evaluates the Euler Beta function `B(a, b)`.

### <a name="val-nag_specfun_lbeta"></a>`nag_specfun_lbeta`

```sml
val nag_specfun_lbeta : real * real -> real
```

`nag_specfun_lbeta (a, b)` evaluates `ln B(a, b)`.

### <a name="val-nag_specfun_gamma_inc_p"></a>`nag_specfun_gamma_inc_p`

```sml
val nag_specfun_gamma_inc_p : real * real -> real
```

`nag_specfun_gamma_inc_p (a, x)` evaluates the lower incomplete gamma `P(a, x)`.

### <a name="val-nag_specfun_gamma_inc_q"></a>`nag_specfun_gamma_inc_q`

```sml
val nag_specfun_gamma_inc_q : real * real -> real
```

`nag_specfun_gamma_inc_q (a, x)` evaluates the upper incomplete gamma `Q(a, x)`.

### <a name="val-nag_specfun_gamma_inc_p_inv"></a>`nag_specfun_gamma_inc_p_inv`

```sml
val nag_specfun_gamma_inc_p_inv : real * real -> real
```

`nag_specfun_gamma_inc_p_inv (a, p)` solves `P(a, x) = p` for `x >= 0`.

### <a name="val-nag_specfun_gamma_inc_q_inv"></a>`nag_specfun_gamma_inc_q_inv`

```sml
val nag_specfun_gamma_inc_q_inv : real * real -> real
```

`nag_specfun_gamma_inc_q_inv (a, q)` solves `Q(a, x) = q` for `x >= 0`.

### <a name="val-nag_specfun_beta_inc"></a>`nag_specfun_beta_inc`

```sml
val nag_specfun_beta_inc : real * real * real -> real
```

`nag_specfun_beta_inc (a, b, x)` evaluates the regularized incomplete beta `I_x(a, b)`.

### <a name="val-nag_specfun_beta_inc_inv"></a>`nag_specfun_beta_inc_inv`

```sml
val nag_specfun_beta_inc_inv : real * real * real -> real
```

`nag_specfun_beta_inc_inv (a, b, p)` solves `I_x(a, b) = p` for `x in [0, 1]`.

## S15: Error, Normal CDF, Dawson, and Faddeeva functions

### <a name="val-s15ab"></a>`s15ab`

```sml
val s15ab : real -> real
```

`s15ab x` evaluates the standard Normal cumulative distribution `Phi(x)`.

**Equivalents** NAG [`s15ab`](#val-s15ab) ([`nag_specfun_cdf_normal`](#val-nag_specfun_cdf_normal)); [`Special.erfc`](../../../math/float/sig/SPECIAL.md#val-erfc).

### <a name="val-nag_specfun_cdf_normal"></a>`nag_specfun_cdf_normal`

```sml
val nag_specfun_cdf_normal : real -> real
```

`nag_specfun_cdf_normal x` evaluates `Phi(x)` ([`s15ab`](#val-s15ab)).

### <a name="val-s15ac"></a>`s15ac`

```sml
val s15ac : real -> real
```

`s15ac x` evaluates the complementary standard Normal distribution `1 - Phi(x)`.

**Equivalents** NAG [`s15ac`](#val-s15ac) ([`nag_specfun_cdf_normal_comp`](#val-nag_specfun_cdf_normal_comp)); [`Special.erfc`](../../../math/float/sig/SPECIAL.md#val-erfc).

### <a name="val-nag_specfun_cdf_normal_comp"></a>`nag_specfun_cdf_normal_comp`

```sml
val nag_specfun_cdf_normal_comp : real -> real
```

`nag_specfun_cdf_normal_comp x` evaluates `1 - Phi(x)` ([`s15ac`](#val-s15ac)).

### <a name="val-s15ad"></a>`s15ad`

```sml
val s15ad : real -> real
```

`s15ad x` evaluates the complementary error function `erfc(x)`.

**Equivalents** NAG [`s15ad`](#val-s15ad) ([`nag_specfun_erfc`](#val-nag_specfun_erfc)); [`Special.erfc`](../../../math/float/sig/SPECIAL.md#val-erfc).

### <a name="val-nag_specfun_erfc"></a>`nag_specfun_erfc`

```sml
val nag_specfun_erfc : real -> real
```

`nag_specfun_erfc x` evaluates `erfc(x)` ([`s15ad`](#val-s15ad)).

### <a name="val-s15ae"></a>`s15ae`

```sml
val s15ae : real -> real
```

`s15ae x` evaluates the Gauss error function `erf(x)`.

**Equivalents** NAG [`s15ae`](#val-s15ae) ([`nag_specfun_erf`](#val-nag_specfun_erf)); [`Special.erf`](../../../math/float/sig/SPECIAL.md#val-erf).

### <a name="val-nag_specfun_erf"></a>`nag_specfun_erf`

```sml
val nag_specfun_erf : real -> real
```

`nag_specfun_erf x` evaluates `erf(x)` ([`s15ae`](#val-s15ae)).

### <a name="val-s15af"></a>`s15af`

```sml
val s15af : real -> real
```

`s15af x` evaluates Dawson's integral `D(x)`.

**Equivalents** NAG [`s15af`](#val-s15af) ([`nag_specfun_dawson`](#val-nag_specfun_dawson)); [`Special.dawson`](../../../math/float/sig/SPECIAL.md#val-dawson).

### <a name="val-nag_specfun_dawson"></a>`nag_specfun_dawson`

```sml
val nag_specfun_dawson : real -> real
```

`nag_specfun_dawson x` evaluates Dawson's integral `D(x)` ([`s15af`](#val-s15af)).

### <a name="val-s15ag"></a>`s15ag`

```sml
val s15ag : real -> real
```

`s15ag x` evaluates the scaled complementary error function `erfcx(x)`.

**Equivalents** NAG [`s15ag`](#val-s15ag) ([`nag_specfun_erfcx`](#val-nag_specfun_erfcx)); [`Special.erfcx`](../../../math/float/sig/SPECIAL.md#val-erfcx).

### <a name="val-nag_specfun_erfcx"></a>`nag_specfun_erfcx`

```sml
val nag_specfun_erfcx : real -> real
```

`nag_specfun_erfcx x` evaluates `erfcx(x)` ([`s15ag`](#val-s15ag)).

### <a name="val-s15dd"></a>`s15dd`

```sml
val s15dd : complex -> complex
```

`s15dd z` evaluates the complex Faddeeva function `w(z) = exp(-z^2) * erfc(-i * z)`.

**Equivalents** NAG [`s15dd`](#val-s15dd) ([`nag_specfun_faddeeva`](#val-nag_specfun_faddeeva)); [`Special.faddeeva`](../../../math/float/sig/SPECIAL.md#val-faddeeva).

### <a name="val-nag_specfun_faddeeva"></a>`nag_specfun_faddeeva`

```sml
val nag_specfun_faddeeva : complex -> complex
```

`nag_specfun_faddeeva z` evaluates the complex Faddeeva function `w(z)` ([`s15dd`](#val-s15dd)).

### <a name="val-s15df"></a>`s15df`

```sml
val s15df : real -> real
```

`s15df x` evaluates the imaginary error function `erfi(x)`.

**Equivalents** NAG [`s15df`](#val-s15df) ([`nag_specfun_erfi`](#val-nag_specfun_erfi)); [`Special.erfi`](../../../math/float/sig/SPECIAL.md#val-erfi).

### <a name="val-nag_specfun_erfi"></a>`nag_specfun_erfi`

```sml
val nag_specfun_erfi : real -> real
```

`nag_specfun_erfi x` evaluates `erfi(x)` ([`s15df`](#val-s15df)).

### <a name="val-nag_specfun_erfinv"></a>`nag_specfun_erfinv`

```sml
val nag_specfun_erfinv : real -> real
```

`nag_specfun_erfinv y` evaluates the inverse error function on `(~1, 1)`.

### <a name="val-nag_specfun_erfcinv"></a>`nag_specfun_erfcinv`

```sml
val nag_specfun_erfcinv : real -> real
```

`nag_specfun_erfcinv y` evaluates the inverse complementary error function on `[0, 2]`.

### <a name="val-nag_specfun_log_ndtr"></a>`nag_specfun_log_ndtr`

```sml
val nag_specfun_log_ndtr : real -> real
```

`nag_specfun_log_ndtr x` evaluates `ln Phi(x)` accurately in deep tails.

### <a name="val-nag_specfun_owens_t"></a>`nag_specfun_owens_t`

```sml
val nag_specfun_owens_t : real * real -> real
```

`nag_specfun_owens_t (h, a)` evaluates Owen's T function `T(h, a)`.

## S17: Airy, Bessel J/Y, Hankel, spherical Bessel, and zeros

### <a name="val-s17ac"></a>`s17ac`

```sml
val s17ac : real -> real
```

`s17ac x` evaluates `Y_0(x)` for `x > 0`.

**Equivalents** NAG [`s17ac`](#val-s17ac) ([`nag_specfun_bessel_y0`](#val-nag_specfun_bessel_y0)); [`Special.besselY0`](../../../math/float/sig/SPECIAL.md#val-bessely0).

### <a name="val-nag_specfun_bessel_y0"></a>`nag_specfun_bessel_y0`

```sml
val nag_specfun_bessel_y0 : real -> real
```

`nag_specfun_bessel_y0 x` evaluates `Y_0(x)` ([`s17ac`](#val-s17ac)).

### <a name="val-s17ad"></a>`s17ad`

```sml
val s17ad : real -> real
```

`s17ad x` evaluates `Y_1(x)` for `x > 0`.

**Equivalents** NAG [`s17ad`](#val-s17ad) ([`nag_specfun_bessel_y1`](#val-nag_specfun_bessel_y1)); [`Special.besselY1`](../../../math/float/sig/SPECIAL.md#val-bessely1).

### <a name="val-nag_specfun_bessel_y1"></a>`nag_specfun_bessel_y1`

```sml
val nag_specfun_bessel_y1 : real -> real
```

`nag_specfun_bessel_y1 x` evaluates `Y_1(x)` ([`s17ad`](#val-s17ad)).

### <a name="val-s17ae"></a>`s17ae`

```sml
val s17ae : real -> real
```

`s17ae x` evaluates `J_0(x)`.

**Equivalents** NAG [`s17ae`](#val-s17ae) ([`nag_specfun_bessel_j0`](#val-nag_specfun_bessel_j0)); [`Special.besselJ0`](../../../math/float/sig/SPECIAL.md#val-besselj0).

### <a name="val-nag_specfun_bessel_j0"></a>`nag_specfun_bessel_j0`

```sml
val nag_specfun_bessel_j0 : real -> real
```

`nag_specfun_bessel_j0 x` evaluates `J_0(x)` ([`s17ae`](#val-s17ae)).

### <a name="val-s17af"></a>`s17af`

```sml
val s17af : real -> real
```

`s17af x` evaluates `J_1(x)`.

**Equivalents** NAG [`s17af`](#val-s17af) ([`nag_specfun_bessel_j1`](#val-nag_specfun_bessel_j1)); [`Special.besselJ1`](../../../math/float/sig/SPECIAL.md#val-besselj1).

### <a name="val-nag_specfun_bessel_j1"></a>`nag_specfun_bessel_j1`

```sml
val nag_specfun_bessel_j1 : real -> real
```

`nag_specfun_bessel_j1 x` evaluates `J_1(x)` ([`s17af`](#val-s17af)).

### <a name="val-s17ag"></a>`s17ag`

```sml
val s17ag : real -> real
```

`s17ag x` evaluates the real Airy function `Ai(x)`.

**Equivalents** NAG [`s17ag`](#val-s17ag) ([`nag_specfun_airy_ai`](#val-nag_specfun_airy_ai)); [`Special.airyAi`](../../../math/float/sig/SPECIAL.md#val-airyai).

### <a name="val-nag_specfun_airy_ai"></a>`nag_specfun_airy_ai`

```sml
val nag_specfun_airy_ai : real -> real
```

`nag_specfun_airy_ai x` evaluates `Ai(x)` ([`s17ag`](#val-s17ag)).

### <a name="val-s17ah"></a>`s17ah`

```sml
val s17ah : real -> real
```

`s17ah x` evaluates the real Airy function `Bi(x)`.

**Equivalents** NAG [`s17ah`](#val-s17ah) ([`nag_specfun_airy_bi`](#val-nag_specfun_airy_bi)); [`Special.airyBi`](../../../math/float/sig/SPECIAL.md#val-airybi).

### <a name="val-nag_specfun_airy_bi"></a>`nag_specfun_airy_bi`

```sml
val nag_specfun_airy_bi : real -> real
```

`nag_specfun_airy_bi x` evaluates `Bi(x)` ([`s17ah`](#val-s17ah)).

### <a name="val-s17aj"></a>`s17aj`

```sml
val s17aj : real -> real
```

`s17aj x` evaluates the real Airy derivative `Ai'(x)`.

**Equivalents** NAG [`s17aj`](#val-s17aj) ([`nag_specfun_airy_ai_deriv`](#val-nag_specfun_airy_ai_deriv)); [`Special.airyAiPrime`](../../../math/float/sig/SPECIAL.md#val-airyaiprime).

### <a name="val-nag_specfun_airy_ai_deriv"></a>`nag_specfun_airy_ai_deriv`

```sml
val nag_specfun_airy_ai_deriv : real -> real
```

`nag_specfun_airy_ai_deriv x` evaluates `Ai'(x)` ([`s17aj`](#val-s17aj)).

### <a name="val-s17ak"></a>`s17ak`

```sml
val s17ak : real -> real
```

`s17ak x` evaluates the real Airy derivative `Bi'(x)`.

**Equivalents** NAG [`s17ak`](#val-s17ak) ([`nag_specfun_airy_bi_deriv`](#val-nag_specfun_airy_bi_deriv)); [`Special.airyBiPrime`](../../../math/float/sig/SPECIAL.md#val-airybiprime).

### <a name="val-nag_specfun_airy_bi_deriv"></a>`nag_specfun_airy_bi_deriv`

```sml
val nag_specfun_airy_bi_deriv : real -> real
```

`nag_specfun_airy_bi_deriv x` evaluates `Bi'(x)` ([`s17ak`](#val-s17ak)).

### <a name="val-s17dc"></a>`s17dc`

```sml
val s17dc : {nu : real, z : complex, scale : scale_mode} -> complex
```

`s17dc spec` evaluates complex unscaled or scaled Bessel `Y_nu(z)`.

**Equivalents** NAG [`s17dc`](#val-s17dc) ([`nag_specfun_bessel_y_complex`](#val-nag_specfun_bessel_y_complex)); [`Special.cBesselY`](../../../math/float/sig/SPECIAL.md#val-cbessely), [`Special.cBesselYe`](../../../math/float/sig/SPECIAL.md#val-cbesselye).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s17dc.nu"></a>`nu` | `real` |  |
| <a name="fld-s17dc.z"></a>`z` | `complex` |  |
| <a name="fld-s17dc.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_bessel_y_complex"></a>`nag_specfun_bessel_y_complex`

```sml
val nag_specfun_bessel_y_complex : {nu : real, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_bessel_y_complex spec` evaluates complex Bessel `Y_nu(z)` ([`s17dc`](#val-s17dc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_bessel_y_complex.nu"></a>`nu` | `real` |  |
| <a name="fld-nag_specfun_bessel_y_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_bessel_y_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-s17de"></a>`s17de`

```sml
val s17de : {nu : real, z : complex, scale : scale_mode} -> complex
```

`s17de spec` evaluates complex unscaled or scaled Bessel `J_nu(z)`.

**Equivalents** NAG [`s17de`](#val-s17de) ([`nag_specfun_bessel_j_complex`](#val-nag_specfun_bessel_j_complex)); [`Special.cBesselJ`](../../../math/float/sig/SPECIAL.md#val-cbesselj), [`Special.cBesselJe`](../../../math/float/sig/SPECIAL.md#val-cbesselje).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s17de.nu"></a>`nu` | `real` |  |
| <a name="fld-s17de.z"></a>`z` | `complex` |  |
| <a name="fld-s17de.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_bessel_j_complex"></a>`nag_specfun_bessel_j_complex`

```sml
val nag_specfun_bessel_j_complex : {nu : real, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_bessel_j_complex spec` evaluates complex Bessel `J_nu(z)` ([`s17de`](#val-s17de)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_bessel_j_complex.nu"></a>`nu` | `real` |  |
| <a name="fld-nag_specfun_bessel_j_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_bessel_j_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-s17dg"></a>`s17dg`

```sml
val s17dg : {deriv : bool, z : complex, scale : scale_mode} -> complex
```

`s17dg spec` evaluates complex unscaled or scaled Airy `Ai(z)` or `Ai'(z)`.

**Equivalents** NAG [`s17dg`](#val-s17dg) ([`nag_specfun_airy_ai_complex`](#val-nag_specfun_airy_ai_complex)); [`Special.cAiryAi`](../../../math/float/sig/SPECIAL.md#val-cairyai).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s17dg.deriv"></a>`deriv` | `bool` |  |
| <a name="fld-s17dg.z"></a>`z` | `complex` |  |
| <a name="fld-s17dg.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_airy_ai_complex"></a>`nag_specfun_airy_ai_complex`

```sml
val nag_specfun_airy_ai_complex : {deriv : bool, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_airy_ai_complex spec` evaluates complex Airy `Ai(z)` or `Ai'(z)` ([`s17dg`](#val-s17dg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_airy_ai_complex.deriv"></a>`deriv` | `bool` |  |
| <a name="fld-nag_specfun_airy_ai_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_airy_ai_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-s17dh"></a>`s17dh`

```sml
val s17dh : {deriv : bool, z : complex, scale : scale_mode} -> complex
```

`s17dh spec` evaluates complex unscaled or scaled Airy `Bi(z)` or `Bi'(z)`.

**Equivalents** NAG [`s17dh`](#val-s17dh) ([`nag_specfun_airy_bi_complex`](#val-nag_specfun_airy_bi_complex)); [`Special.cAiryBi`](../../../math/float/sig/SPECIAL.md#val-cairybi).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s17dh.deriv"></a>`deriv` | `bool` |  |
| <a name="fld-s17dh.z"></a>`z` | `complex` |  |
| <a name="fld-s17dh.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_airy_bi_complex"></a>`nag_specfun_airy_bi_complex`

```sml
val nag_specfun_airy_bi_complex : {deriv : bool, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_airy_bi_complex spec` evaluates complex Airy `Bi(z)` or `Bi'(z)` ([`s17dh`](#val-s17dh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_airy_bi_complex.deriv"></a>`deriv` | `bool` |  |
| <a name="fld-nag_specfun_airy_bi_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_airy_bi_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-s17dl"></a>`s17dl`

```sml
val s17dl : {kind : hankel_kind, nu : real, z : complex, scale : scale_mode} -> complex
```

`s17dl spec` evaluates complex unscaled or scaled Hankel `H_nu^(1)(z)` or `H_nu^(2)(z)`.

**Equivalents** NAG [`s17dl`](#val-s17dl) ([`nag_specfun_hankel_complex`](#val-nag_specfun_hankel_complex)); [`Special.hankelH1`](../../../math/float/sig/SPECIAL.md#val-hankelh1), [`Special.hankelH2`](../../../math/float/sig/SPECIAL.md#val-hankelh2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s17dl.kind"></a>`kind` | `hankel_kind` |  |
| <a name="fld-s17dl.nu"></a>`nu` | `real` |  |
| <a name="fld-s17dl.z"></a>`z` | `complex` |  |
| <a name="fld-s17dl.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_hankel_complex"></a>`nag_specfun_hankel_complex`

```sml
val nag_specfun_hankel_complex : {kind : hankel_kind, nu : real, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_hankel_complex spec` evaluates complex Hankel `H_nu^(1,2)(z)` ([`s17dl`](#val-s17dl)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_hankel_complex.kind"></a>`kind` | `hankel_kind` |  |
| <a name="fld-nag_specfun_hankel_complex.nu"></a>`nu` | `real` |  |
| <a name="fld-nag_specfun_hankel_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_hankel_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_bessel_jn"></a>`nag_specfun_bessel_jn`

```sml
val nag_specfun_bessel_jn : int * real -> real
```

`nag_specfun_bessel_jn (n, x)` evaluates integer-order `J_n(x)`.

### <a name="val-nag_specfun_bessel_yn"></a>`nag_specfun_bessel_yn`

```sml
val nag_specfun_bessel_yn : int * real -> real
```

`nag_specfun_bessel_yn (n, x)` evaluates integer-order `Y_n(x)` for `x > 0`.

### <a name="val-nag_specfun_bessel_j"></a>`nag_specfun_bessel_j`

```sml
val nag_specfun_bessel_j : real * real -> real
```

`nag_specfun_bessel_j (nu, x)` evaluates real-order `J_nu(x)`.

### <a name="val-nag_specfun_bessel_y"></a>`nag_specfun_bessel_y`

```sml
val nag_specfun_bessel_y : real * real -> real
```

`nag_specfun_bessel_y (nu, x)` evaluates real-order `Y_nu(x)` for `x > 0`.

### <a name="val-nag_specfun_bessel_je"></a>`nag_specfun_bessel_je`

```sml
val nag_specfun_bessel_je : real * real -> real
```

`nag_specfun_bessel_je (nu, x)` evaluates scaled real-order `J_nu(x)`.

### <a name="val-nag_specfun_bessel_ye"></a>`nag_specfun_bessel_ye`

```sml
val nag_specfun_bessel_ye : real * real -> real
```

`nag_specfun_bessel_ye (nu, x)` evaluates scaled real-order `Y_nu(x)` for `x > 0`.

### <a name="val-nag_specfun_airy_ai_scaled"></a>`nag_specfun_airy_ai_scaled`

```sml
val nag_specfun_airy_ai_scaled : real -> real
```

`nag_specfun_airy_ai_scaled x` evaluates scaled real `Ai(x)`.

### <a name="val-nag_specfun_airy_bi_scaled"></a>`nag_specfun_airy_bi_scaled`

```sml
val nag_specfun_airy_bi_scaled : real -> real
```

`nag_specfun_airy_bi_scaled x` evaluates scaled real `Bi(x)`.

### <a name="val-nag_specfun_airy_ai_deriv_scaled"></a>`nag_specfun_airy_ai_deriv_scaled`

```sml
val nag_specfun_airy_ai_deriv_scaled : real -> real
```

`nag_specfun_airy_ai_deriv_scaled x` evaluates scaled real `Ai'(x)`.

### <a name="val-nag_specfun_airy_bi_deriv_scaled"></a>`nag_specfun_airy_bi_deriv_scaled`

```sml
val nag_specfun_airy_bi_deriv_scaled : real -> real
```

`nag_specfun_airy_bi_deriv_scaled x` evaluates scaled real `Bi'(x)`.

### <a name="val-nag_specfun_sph_bessel_j"></a>`nag_specfun_sph_bessel_j`

```sml
val nag_specfun_sph_bessel_j : int * real -> real
```

`nag_specfun_sph_bessel_j (n, x)` evaluates spherical Bessel `j_n(x)`.

### <a name="val-nag_specfun_sph_bessel_y"></a>`nag_specfun_sph_bessel_y`

```sml
val nag_specfun_sph_bessel_y : int * real -> real
```

`nag_specfun_sph_bessel_y (n, x)` evaluates spherical Bessel `y_n(x)`.

### <a name="val-nag_specfun_bessel_j_zero"></a>`nag_specfun_bessel_j_zero`

```sml
val nag_specfun_bessel_j_zero : real * int -> real
```

`nag_specfun_bessel_j_zero (nu, k)` evaluates the `k`\-th positive zero of `J_nu`.

### <a name="val-nag_specfun_bessel_y_zero"></a>`nag_specfun_bessel_y_zero`

```sml
val nag_specfun_bessel_y_zero : real * int -> real
```

`nag_specfun_bessel_y_zero (nu, k)` evaluates the `k`\-th positive zero of `Y_nu`.

## S18: Modified Bessel I and K functions

### <a name="val-s18ac"></a>`s18ac`

```sml
val s18ac : real -> real
```

`s18ac x` evaluates `K_0(x)` for `x > 0`.

**Equivalents** NAG [`s18ac`](#val-s18ac) ([`nag_specfun_bessel_k0`](#val-nag_specfun_bessel_k0)); [`Special.besselK`](../../../math/float/sig/SPECIAL.md#val-besselk).

### <a name="val-nag_specfun_bessel_k0"></a>`nag_specfun_bessel_k0`

```sml
val nag_specfun_bessel_k0 : real -> real
```

`nag_specfun_bessel_k0 x` evaluates `K_0(x)` ([`s18ac`](#val-s18ac)).

### <a name="val-s18ad"></a>`s18ad`

```sml
val s18ad : real -> real
```

`s18ad x` evaluates `K_1(x)` for `x > 0`.

**Equivalents** NAG [`s18ad`](#val-s18ad) ([`nag_specfun_bessel_k1`](#val-nag_specfun_bessel_k1)); [`Special.besselK`](../../../math/float/sig/SPECIAL.md#val-besselk).

### <a name="val-nag_specfun_bessel_k1"></a>`nag_specfun_bessel_k1`

```sml
val nag_specfun_bessel_k1 : real -> real
```

`nag_specfun_bessel_k1 x` evaluates `K_1(x)` ([`s18ad`](#val-s18ad)).

### <a name="val-s18ae"></a>`s18ae`

```sml
val s18ae : real -> real
```

`s18ae x` evaluates `I_0(x)`.

**Equivalents** NAG [`s18ae`](#val-s18ae) ([`nag_specfun_bessel_i0`](#val-nag_specfun_bessel_i0)); [`Special.besselI0`](../../../math/float/sig/SPECIAL.md#val-besseli0).

### <a name="val-nag_specfun_bessel_i0"></a>`nag_specfun_bessel_i0`

```sml
val nag_specfun_bessel_i0 : real -> real
```

`nag_specfun_bessel_i0 x` evaluates `I_0(x)` ([`s18ae`](#val-s18ae)).

### <a name="val-s18af"></a>`s18af`

```sml
val s18af : real -> real
```

`s18af x` evaluates `I_1(x)`.

**Equivalents** NAG [`s18af`](#val-s18af) ([`nag_specfun_bessel_i1`](#val-nag_specfun_bessel_i1)); [`Special.besselI`](../../../math/float/sig/SPECIAL.md#val-besseli).

### <a name="val-nag_specfun_bessel_i1"></a>`nag_specfun_bessel_i1`

```sml
val nag_specfun_bessel_i1 : real -> real
```

`nag_specfun_bessel_i1 x` evaluates `I_1(x)` ([`s18af`](#val-s18af)).

### <a name="val-s18cc"></a>`s18cc`

```sml
val s18cc : real -> real
```

`s18cc x` evaluates scaled `exp(x) * K_0(x)` for `x > 0`.

**Equivalents** NAG [`s18cc`](#val-s18cc) ([`nag_specfun_bessel_k0_scaled`](#val-nag_specfun_bessel_k0_scaled)); [`Special.besselKe`](../../../math/float/sig/SPECIAL.md#val-besselke).

### <a name="val-nag_specfun_bessel_k0_scaled"></a>`nag_specfun_bessel_k0_scaled`

```sml
val nag_specfun_bessel_k0_scaled : real -> real
```

`nag_specfun_bessel_k0_scaled x` evaluates `exp(x) * K_0(x)` ([`s18cc`](#val-s18cc)).

### <a name="val-s18cd"></a>`s18cd`

```sml
val s18cd : real -> real
```

`s18cd x` evaluates scaled `exp(x) * K_1(x)` for `x > 0`.

**Equivalents** NAG [`s18cd`](#val-s18cd) ([`nag_specfun_bessel_k1_scaled`](#val-nag_specfun_bessel_k1_scaled)); [`Special.besselKe`](../../../math/float/sig/SPECIAL.md#val-besselke).

### <a name="val-nag_specfun_bessel_k1_scaled"></a>`nag_specfun_bessel_k1_scaled`

```sml
val nag_specfun_bessel_k1_scaled : real -> real
```

`nag_specfun_bessel_k1_scaled x` evaluates `exp(x) * K_1(x)` ([`s18cd`](#val-s18cd)).

### <a name="val-s18ce"></a>`s18ce`

```sml
val s18ce : real -> real
```

`s18ce x` evaluates scaled `exp(~|x|) * I_0(x)`.

**Equivalents** NAG [`s18ce`](#val-s18ce) ([`nag_specfun_bessel_i0_scaled`](#val-nag_specfun_bessel_i0_scaled)); [`Special.besselIe`](../../../math/float/sig/SPECIAL.md#val-besselie).

### <a name="val-nag_specfun_bessel_i0_scaled"></a>`nag_specfun_bessel_i0_scaled`

```sml
val nag_specfun_bessel_i0_scaled : real -> real
```

`nag_specfun_bessel_i0_scaled x` evaluates `exp(~|x|) * I_0(x)` ([`s18ce`](#val-s18ce)).

### <a name="val-s18cf"></a>`s18cf`

```sml
val s18cf : real -> real
```

`s18cf x` evaluates scaled `exp(~|x|) * I_1(x)`.

**Equivalents** NAG [`s18cf`](#val-s18cf) ([`nag_specfun_bessel_i1_scaled`](#val-nag_specfun_bessel_i1_scaled)); [`Special.besselIe`](../../../math/float/sig/SPECIAL.md#val-besselie).

### <a name="val-nag_specfun_bessel_i1_scaled"></a>`nag_specfun_bessel_i1_scaled`

```sml
val nag_specfun_bessel_i1_scaled : real -> real
```

`nag_specfun_bessel_i1_scaled x` evaluates `exp(~|x|) * I_1(x)` ([`s18cf`](#val-s18cf)).

### <a name="val-s18dc"></a>`s18dc`

```sml
val s18dc : {nu : real, z : complex, scale : scale_mode} -> complex
```

`s18dc spec` evaluates complex unscaled or scaled modified Bessel `K_nu(z)`.

**Equivalents** NAG [`s18dc`](#val-s18dc) ([`nag_specfun_bessel_k_complex`](#val-nag_specfun_bessel_k_complex)); [`Special.cBesselK`](../../../math/float/sig/SPECIAL.md#val-cbesselk), [`Special.cBesselKe`](../../../math/float/sig/SPECIAL.md#val-cbesselke).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s18dc.nu"></a>`nu` | `real` |  |
| <a name="fld-s18dc.z"></a>`z` | `complex` |  |
| <a name="fld-s18dc.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_bessel_k_complex"></a>`nag_specfun_bessel_k_complex`

```sml
val nag_specfun_bessel_k_complex : {nu : real, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_bessel_k_complex spec` evaluates complex modified Bessel `K_nu(z)` ([`s18dc`](#val-s18dc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_bessel_k_complex.nu"></a>`nu` | `real` |  |
| <a name="fld-nag_specfun_bessel_k_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_bessel_k_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-s18de"></a>`s18de`

```sml
val s18de : {nu : real, z : complex, scale : scale_mode} -> complex
```

`s18de spec` evaluates complex unscaled or scaled modified Bessel `I_nu(z)`.

**Equivalents** NAG [`s18de`](#val-s18de) ([`nag_specfun_bessel_i_complex`](#val-nag_specfun_bessel_i_complex)); [`Special.cBesselI`](../../../math/float/sig/SPECIAL.md#val-cbesseli), [`Special.cBesselIe`](../../../math/float/sig/SPECIAL.md#val-cbesselie).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s18de.nu"></a>`nu` | `real` |  |
| <a name="fld-s18de.z"></a>`z` | `complex` |  |
| <a name="fld-s18de.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-nag_specfun_bessel_i_complex"></a>`nag_specfun_bessel_i_complex`

```sml
val nag_specfun_bessel_i_complex : {nu : real, z : complex, scale : scale_mode} -> complex
```

`nag_specfun_bessel_i_complex spec` evaluates complex modified Bessel `I_nu(z)` ([`s18de`](#val-s18de)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_bessel_i_complex.nu"></a>`nu` | `real` |  |
| <a name="fld-nag_specfun_bessel_i_complex.z"></a>`z` | `complex` |  |
| <a name="fld-nag_specfun_bessel_i_complex.scale"></a>`scale` | `scale_mode` |  |

### <a name="val-s18ek"></a>`s18ek`

```sml
val s18ek : real * real -> real
```

`s18ek (nu, x)` evaluates real-order modified Bessel `I_nu(x)`.

**Equivalents** NAG [`s18ek`](#val-s18ek) ([`nag_specfun_bessel_i_real`](#val-nag_specfun_bessel_i_real)); [`Special.besselI`](../../../math/float/sig/SPECIAL.md#val-besseli).

### <a name="val-nag_specfun_bessel_i_real"></a>`nag_specfun_bessel_i_real`

```sml
val nag_specfun_bessel_i_real : real * real -> real
```

`nag_specfun_bessel_i_real (nu, x)` evaluates real-order `I_nu(x)` ([`s18ek`](#val-s18ek)).

### <a name="val-s18gk"></a>`s18gk`

```sml
val s18gk : real * real -> real
```

`s18gk (nu, x)` evaluates real-order modified Bessel `K_nu(x)` for `x > 0`.

**Equivalents** NAG [`s18gk`](#val-s18gk) ([`nag_specfun_bessel_k_real`](#val-nag_specfun_bessel_k_real)); [`Special.besselK`](../../../math/float/sig/SPECIAL.md#val-besselk).

### <a name="val-nag_specfun_bessel_k_real"></a>`nag_specfun_bessel_k_real`

```sml
val nag_specfun_bessel_k_real : real * real -> real
```

`nag_specfun_bessel_k_real (nu, x)` evaluates real-order `K_nu(x)` ([`s18gk`](#val-s18gk)).

### <a name="val-nag_specfun_bessel_ie"></a>`nag_specfun_bessel_ie`

```sml
val nag_specfun_bessel_ie : real * real -> real
```

`nag_specfun_bessel_ie (nu, x)` evaluates scaled real-order `exp(~|x|) * I_nu(x)`.

### <a name="val-nag_specfun_bessel_ke"></a>`nag_specfun_bessel_ke`

```sml
val nag_specfun_bessel_ke : real * real -> real
```

`nag_specfun_bessel_ke (nu, x)` evaluates scaled real-order `exp(x) * K_nu(x)` for `x > 0`.

### <a name="val-nag_specfun_sph_bessel_i"></a>`nag_specfun_sph_bessel_i`

```sml
val nag_specfun_sph_bessel_i : int * real -> real
```

`nag_specfun_sph_bessel_i (n, x)` evaluates modified spherical Bessel `i_n(x)`.

### <a name="val-nag_specfun_sph_bessel_k"></a>`nag_specfun_sph_bessel_k`

```sml
val nag_specfun_sph_bessel_k : int * real -> real
```

`nag_specfun_sph_bessel_k (n, x)` evaluates modified spherical Bessel `k_n(x)` for `x > 0`.

## S19: Kelvin and Struve functions

### <a name="val-s19aa"></a>`s19aa`

```sml
val s19aa : real -> real
```

`s19aa x` evaluates the Kelvin function `ber(x)`.

**Equivalents** NAG [`s19aa`](#val-s19aa) ([`nag_specfun_kelvin_ber`](#val-nag_specfun_kelvin_ber)); [`Special.kelvinBer`](../../../math/float/sig/SPECIAL.md#val-kelvinber).

### <a name="val-nag_specfun_kelvin_ber"></a>`nag_specfun_kelvin_ber`

```sml
val nag_specfun_kelvin_ber : real -> real
```

`nag_specfun_kelvin_ber x` evaluates `ber(x)` ([`s19aa`](#val-s19aa)).

### <a name="val-s19ab"></a>`s19ab`

```sml
val s19ab : real -> real
```

`s19ab x` evaluates the Kelvin function `bei(x)`.

**Equivalents** NAG [`s19ab`](#val-s19ab) ([`nag_specfun_kelvin_bei`](#val-nag_specfun_kelvin_bei)); [`Special.kelvinBei`](../../../math/float/sig/SPECIAL.md#val-kelvinbei).

### <a name="val-nag_specfun_kelvin_bei"></a>`nag_specfun_kelvin_bei`

```sml
val nag_specfun_kelvin_bei : real -> real
```

`nag_specfun_kelvin_bei x` evaluates `bei(x)` ([`s19ab`](#val-s19ab)).

### <a name="val-s19ac"></a>`s19ac`

```sml
val s19ac : real -> real
```

`s19ac x` evaluates the Kelvin function `ker(x)` for `x > 0`.

**Equivalents** NAG [`s19ac`](#val-s19ac) ([`nag_specfun_kelvin_ker`](#val-nag_specfun_kelvin_ker)); [`Special.kelvinKer`](../../../math/float/sig/SPECIAL.md#val-kelvinker).

### <a name="val-nag_specfun_kelvin_ker"></a>`nag_specfun_kelvin_ker`

```sml
val nag_specfun_kelvin_ker : real -> real
```

`nag_specfun_kelvin_ker x` evaluates `ker(x)` ([`s19ac`](#val-s19ac)).

### <a name="val-s19ad"></a>`s19ad`

```sml
val s19ad : real -> real
```

`s19ad x` evaluates the Kelvin function `kei(x)` for `x >= 0`.

**Equivalents** NAG [`s19ad`](#val-s19ad) ([`nag_specfun_kelvin_kei`](#val-nag_specfun_kelvin_kei)); [`Special.kelvinKei`](../../../math/float/sig/SPECIAL.md#val-kelvinkei).

### <a name="val-nag_specfun_kelvin_kei"></a>`nag_specfun_kelvin_kei`

```sml
val nag_specfun_kelvin_kei : real -> real
```

`nag_specfun_kelvin_kei x` evaluates `kei(x)` ([`s19ad`](#val-s19ad)).

### <a name="val-nag_specfun_struve_h"></a>`nag_specfun_struve_h`

```sml
val nag_specfun_struve_h : real * real -> real
```

`nag_specfun_struve_h (nu, x)` evaluates the Struve function `H_nu(x)`.

### <a name="val-nag_specfun_struve_l"></a>`nag_specfun_struve_l`

```sml
val nag_specfun_struve_l : real * real -> real
```

`nag_specfun_struve_l (nu, x)` evaluates the modified Struve function `L_nu(x)`.

## S20: Fresnel integrals

### <a name="val-s20ac"></a>`s20ac`

```sml
val s20ac : real -> real
```

`s20ac x` evaluates the normalized Fresnel sine integral `S(x)`.

**Equivalents** NAG [`s20ac`](#val-s20ac) ([`nag_specfun_fresnel_s`](#val-nag_specfun_fresnel_s)); [`Special.fresnelS`](../../../math/float/sig/SPECIAL.md#val-fresnels).

### <a name="val-nag_specfun_fresnel_s"></a>`nag_specfun_fresnel_s`

```sml
val nag_specfun_fresnel_s : real -> real
```

`nag_specfun_fresnel_s x` evaluates `S(x)` ([`s20ac`](#val-s20ac)).

### <a name="val-s20ad"></a>`s20ad`

```sml
val s20ad : real -> real
```

`s20ad x` evaluates the normalized Fresnel cosine integral `C(x)`.

**Equivalents** NAG [`s20ad`](#val-s20ad) ([`nag_specfun_fresnel_c`](#val-nag_specfun_fresnel_c)); [`Special.fresnelC`](../../../math/float/sig/SPECIAL.md#val-fresnelc).

### <a name="val-nag_specfun_fresnel_c"></a>`nag_specfun_fresnel_c`

```sml
val nag_specfun_fresnel_c : real -> real
```

`nag_specfun_fresnel_c x` evaluates `C(x)` ([`s20ad`](#val-s20ad)).

## S21: Carlson and Legendre elliptic integrals and Jacobian elliptic functions

### <a name="val-s21ba"></a>`s21ba`

```sml
val s21ba : real * real -> real
```

`s21ba (x, y)` evaluates Carlson's degenerate elliptic integral `R_C(x, y)`.

**Equivalents** NAG [`s21ba`](#val-s21ba) ([`nag_specfun_ellipint_rc`](#val-nag_specfun_ellipint_rc)); [`Special.carlsonRc`](../../../math/float/sig/SPECIAL.md#val-carlsonrc).

### <a name="val-nag_specfun_ellipint_rc"></a>`nag_specfun_ellipint_rc`

```sml
val nag_specfun_ellipint_rc : real * real -> real
```

`nag_specfun_ellipint_rc (x, y)` evaluates `R_C(x, y)` ([`s21ba`](#val-s21ba)).

### <a name="val-s21bb"></a>`s21bb`

```sml
val s21bb : real * real * real -> real
```

`s21bb (x, y, z)` evaluates Carlson's first-kind elliptic integral `R_F(x, y, z)`.

**Equivalents** NAG [`s21bb`](#val-s21bb) ([`nag_specfun_ellipint_rf`](#val-nag_specfun_ellipint_rf)); [`Special.carlsonRf`](../../../math/float/sig/SPECIAL.md#val-carlsonrf).

### <a name="val-nag_specfun_ellipint_rf"></a>`nag_specfun_ellipint_rf`

```sml
val nag_specfun_ellipint_rf : real * real * real -> real
```

`nag_specfun_ellipint_rf (x, y, z)` evaluates `R_F(x, y, z)` ([`s21bb`](#val-s21bb)).

### <a name="val-s21bc"></a>`s21bc`

```sml
val s21bc : real * real * real -> real
```

`s21bc (x, y, z)` evaluates Carlson's second-kind elliptic integral `R_D(x, y, z)`.

**Equivalents** NAG [`s21bc`](#val-s21bc) ([`nag_specfun_ellipint_rd`](#val-nag_specfun_ellipint_rd)); [`Special.carlsonRd`](../../../math/float/sig/SPECIAL.md#val-carlsonrd).

### <a name="val-nag_specfun_ellipint_rd"></a>`nag_specfun_ellipint_rd`

```sml
val nag_specfun_ellipint_rd : real * real * real -> real
```

`nag_specfun_ellipint_rd (x, y, z)` evaluates `R_D(x, y, z)` ([`s21bc`](#val-s21bc)).

### <a name="val-s21bd"></a>`s21bd`

```sml
val s21bd : real * real * real * real -> real
```

`s21bd (x, y, z, p)` evaluates Carlson's third-kind elliptic integral `R_J(x, y, z, p)`.

**Equivalents** NAG [`s21bd`](#val-s21bd) ([`nag_specfun_ellipint_rj`](#val-nag_specfun_ellipint_rj)); [`Special.carlsonRj`](../../../math/float/sig/SPECIAL.md#val-carlsonrj).

### <a name="val-nag_specfun_ellipint_rj"></a>`nag_specfun_ellipint_rj`

```sml
val nag_specfun_ellipint_rj : real * real * real * real -> real
```

`nag_specfun_ellipint_rj (x, y, z, p)` evaluates `R_J(x, y, z, p)` ([`s21bd`](#val-s21bd)).

### <a name="val-s21be"></a>`s21be`

```sml
val s21be : real * real -> real
```

`s21be (phi, m)` evaluates Legendre's incomplete elliptic integral of the first kind `F(phi, m)`.

**Equivalents** NAG [`s21be`](#val-s21be) ([`nag_specfun_ellipint_f`](#val-nag_specfun_ellipint_f)); [`Special.ellipF`](../../../math/float/sig/SPECIAL.md#val-ellipf).

### <a name="val-nag_specfun_ellipint_f"></a>`nag_specfun_ellipint_f`

```sml
val nag_specfun_ellipint_f : real * real -> real
```

`nag_specfun_ellipint_f (phi, m)` evaluates `F(phi, m)` ([`s21be`](#val-s21be)).

### <a name="val-s21bf"></a>`s21bf`

```sml
val s21bf : real * real -> real
```

`s21bf (phi, m)` evaluates Legendre's incomplete elliptic integral of the second kind `E(phi, m)`.

**Equivalents** NAG [`s21bf`](#val-s21bf) ([`nag_specfun_ellipint_e_inc`](#val-nag_specfun_ellipint_e_inc)); [`Special.ellipEInc`](../../../math/float/sig/SPECIAL.md#val-ellipeinc).

### <a name="val-nag_specfun_ellipint_e_inc"></a>`nag_specfun_ellipint_e_inc`

```sml
val nag_specfun_ellipint_e_inc : real * real -> real
```

`nag_specfun_ellipint_e_inc (phi, m)` evaluates `E(phi, m)` ([`s21bf`](#val-s21bf)).

### <a name="val-s21bg"></a>`s21bg`

```sml
val s21bg : real * real * real -> real
```

`s21bg (n, phi, m)` evaluates Legendre's incomplete elliptic integral of the third kind `Pi(n; phi, m)`.

**Equivalents** NAG [`s21bg`](#val-s21bg) ([`nag_specfun_ellipint_pi`](#val-nag_specfun_ellipint_pi)); [`Special.ellipPi`](../../../math/float/sig/SPECIAL.md#val-ellippi).

### <a name="val-nag_specfun_ellipint_pi"></a>`nag_specfun_ellipint_pi`

```sml
val nag_specfun_ellipint_pi : real * real * real -> real
```

`nag_specfun_ellipint_pi (n, phi, m)` evaluates `Pi(n; phi, m)` ([`s21bg`](#val-s21bg)).

### <a name="val-s21bh"></a>`s21bh`

```sml
val s21bh : real -> real
```

`s21bh m` evaluates the complete elliptic integral of the first kind `K(m)`.

**Equivalents** NAG [`s21bh`](#val-s21bh) ([`nag_specfun_ellipint_k`](#val-nag_specfun_ellipint_k)); [`Special.ellipK`](../../../math/float/sig/SPECIAL.md#val-ellipk).

### <a name="val-nag_specfun_ellipint_k"></a>`nag_specfun_ellipint_k`

```sml
val nag_specfun_ellipint_k : real -> real
```

`nag_specfun_ellipint_k m` evaluates `K(m)` ([`s21bh`](#val-s21bh)).

### <a name="val-s21bj"></a>`s21bj`

```sml
val s21bj : real -> real
```

`s21bj m` evaluates the complete elliptic integral of the second kind `E(m)`.

**Equivalents** NAG [`s21bj`](#val-s21bj) ([`nag_specfun_ellipint_e`](#val-nag_specfun_ellipint_e)); [`Special.ellipE`](../../../math/float/sig/SPECIAL.md#val-ellipe).

### <a name="val-nag_specfun_ellipint_e"></a>`nag_specfun_ellipint_e`

```sml
val nag_specfun_ellipint_e : real -> real
```

`nag_specfun_ellipint_e m` evaluates `E(m)` ([`s21bj`](#val-s21bj)).

### <a name="val-s21ca"></a>`s21ca`

```sml
val s21ca : real * real -> {sn : real, cn : real, dn : real, ph : real}
```

`s21ca (u, m)` evaluates Jacobian elliptic functions `sn`, `cn`, `dn`, and amplitude `ph`.

**Equivalents** NAG [`s21ca`](#val-s21ca) ([`nag_specfun_jacobian_ellip`](#val-nag_specfun_jacobian_ellip)); [`Special.jacobiEllip`](../../../math/float/sig/SPECIAL.md#val-jacobiellip).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s21ca.sn"></a>`sn` | `real` |  |
| <a name="fld-s21ca.cn"></a>`cn` | `real` |  |
| <a name="fld-s21ca.dn"></a>`dn` | `real` |  |
| <a name="fld-s21ca.ph"></a>`ph` | `real` |  |

### <a name="val-nag_specfun_jacobian_ellip"></a>`nag_specfun_jacobian_ellip`

```sml
val nag_specfun_jacobian_ellip : real * real -> {sn : real, cn : real, dn : real, ph : real}
```

`nag_specfun_jacobian_ellip (u, m)` evaluates Jacobian elliptic functions ([`s21ca`](#val-s21ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_specfun_jacobian_ellip.sn"></a>`sn` | `real` |  |
| <a name="fld-nag_specfun_jacobian_ellip.cn"></a>`cn` | `real` |  |
| <a name="fld-nag_specfun_jacobian_ellip.dn"></a>`dn` | `real` |  |
| <a name="fld-nag_specfun_jacobian_ellip.ph"></a>`ph` | `real` |  |

## S22: Hypergeometric, Mathieu, orthogonal polynomials, harmonics, zeta, dilog

### <a name="val-s22aa"></a>`s22aa`

```sml
val s22aa : int * int * real -> real
```

`s22aa (l, m, x)` evaluates the associated Legendre function `P_l^m(x)`.

**Equivalents** NAG [`s22aa`](#val-s22aa) ([`nag_specfun_legendre_p`](#val-nag_specfun_legendre_p)); [`Special.assocLegendreP`](../../../math/float/sig/SPECIAL.md#val-assoclegendrep).

### <a name="val-nag_specfun_legendre_p"></a>`nag_specfun_legendre_p`

```sml
val nag_specfun_legendre_p : int * int * real -> real
```

`nag_specfun_legendre_p (l, m, x)` evaluates `P_l^m(x)` ([`s22aa`](#val-s22aa)).

### <a name="val-nag_specfun_legendre_poly"></a>`nag_specfun_legendre_poly`

```sml
val nag_specfun_legendre_poly : int * real -> real
```

`nag_specfun_legendre_poly (n, x)` evaluates the Legendre polynomial `P_n(x)`.

### <a name="val-s22ba"></a>`s22ba`

```sml
val s22ba : real * real * real -> real
```

`s22ba (a, b, x)` evaluates Kummer's confluent hypergeometric function `1F1(a; b; x)`.

**Equivalents** NAG [`s22ba`](#val-s22ba) ([`nag_specfun_hyperg_1f1`](#val-nag_specfun_hyperg_1f1)); [`Special.hyp1f1`](../../../math/float/sig/SPECIAL.md#val-hyp1f1).

### <a name="val-nag_specfun_hyperg_1f1"></a>`nag_specfun_hyperg_1f1`

```sml
val nag_specfun_hyperg_1f1 : real * real * real -> real
```

`nag_specfun_hyperg_1f1 (a, b, x)` evaluates `1F1(a; b; x)` ([`s22ba`](#val-s22ba)).

### <a name="val-s22bb"></a>`s22bb`

```sml
val s22bb : real * real * real -> real
```

`s22bb (a, b, x)` evaluates Tricomi's confluent hypergeometric function `U(a, b, x)` for `x > 0`.

**Equivalents** NAG [`s22bb`](#val-s22bb) ([`nag_specfun_hyperg_u`](#val-nag_specfun_hyperg_u)); [`Special.hypU`](../../../math/float/sig/SPECIAL.md#val-hypu).

### <a name="val-nag_specfun_hyperg_u"></a>`nag_specfun_hyperg_u`

```sml
val nag_specfun_hyperg_u : real * real * real -> real
```

`nag_specfun_hyperg_u (a, b, x)` evaluates `U(a, b, x)` ([`s22bb`](#val-s22bb)).

### <a name="val-s22be"></a>`s22be`

```sml
val s22be : real * real * real * real -> real
```

`s22be (a, b, c, x)` evaluates real Gauss hypergeometric `2F1(a, b; c; x)`.

**Equivalents** NAG [`s22be`](#val-s22be) ([`nag_specfun_hyperg_2f1`](#val-nag_specfun_hyperg_2f1)); [`Special.hyp2f1`](../../../math/float/sig/SPECIAL.md#val-hyp2f1).

### <a name="val-nag_specfun_hyperg_2f1"></a>`nag_specfun_hyperg_2f1`

```sml
val nag_specfun_hyperg_2f1 : real * real * real * real -> real
```

`nag_specfun_hyperg_2f1 (a, b, c, x)` evaluates real `2F1(a, b; c; x)` ([`s22be`](#val-s22be)).

### <a name="val-s22bf"></a>`s22bf`

```sml
val s22bf : complex * complex * complex * complex -> complex
```

`s22bf (a, b, c, z)` evaluates complex Gauss hypergeometric `2F1(a, b; c; z)`.

**Equivalents** NAG [`s22be`](#val-s22be) (complex); [`Special.cHyp2f1`](../../../math/float/sig/SPECIAL.md#val-chyp2f1).

### <a name="val-nag_specfun_hyperg_2f1_complex"></a>`nag_specfun_hyperg_2f1_complex`

```sml
val nag_specfun_hyperg_2f1_complex : complex * complex * complex * complex -> complex
```

`nag_specfun_hyperg_2f1_complex (a, b, c, z)` evaluates complex `2F1(a, b; c; z)` ([`s22bf`](#val-s22bf)).

### <a name="val-s22za"></a>`s22za`

```sml
val s22za : int * real -> real
```

`s22za (r, q)` evaluates the even Mathieu characteristic value `a_r(q)`.

**Equivalents** NAG [`s22za`](#val-s22za) ([`nag_specfun_mathieu_a`](#val-nag_specfun_mathieu_a)); [`Special.mathieuA`](../../../math/float/sig/SPECIAL.md#val-mathieua).

### <a name="val-nag_specfun_mathieu_a"></a>`nag_specfun_mathieu_a`

```sml
val nag_specfun_mathieu_a : int * real -> real
```

`nag_specfun_mathieu_a (r, q)` evaluates `a_r(q)` ([`s22za`](#val-s22za)).

### <a name="val-s22zb"></a>`s22zb`

```sml
val s22zb : int * real -> real
```

`s22zb (r, q)` evaluates the odd Mathieu characteristic value `b_r(q)`.

**Equivalents** NAG [`s22za`](#val-s22za) ([`nag_specfun_mathieu_b`](#val-nag_specfun_mathieu_b)); [`Special.mathieuB`](../../../math/float/sig/SPECIAL.md#val-mathieub).

### <a name="val-nag_specfun_mathieu_b"></a>`nag_specfun_mathieu_b`

```sml
val nag_specfun_mathieu_b : int * real -> real
```

`nag_specfun_mathieu_b (r, q)` evaluates `b_r(q)` ([`s22zb`](#val-s22zb)).

### <a name="val-nag_specfun_mathieu_ce"></a>`nag_specfun_mathieu_ce`

```sml
val nag_specfun_mathieu_ce : int * real * real -> real
```

`nag_specfun_mathieu_ce (r, q, x)` evaluates the even periodic Mathieu function `ce_r(x, q)`.

### <a name="val-nag_specfun_mathieu_se"></a>`nag_specfun_mathieu_se`

```sml
val nag_specfun_mathieu_se : int * real * real -> real
```

`nag_specfun_mathieu_se (r, q, x)` evaluates the odd periodic Mathieu function `se_r(x, q)`.

### <a name="val-nag_specfun_mathieu_mc"></a>`nag_specfun_mathieu_mc`

```sml
val nag_specfun_mathieu_mc : int * int * real * real -> real
```

`nag_specfun_mathieu_mc (kind, r, q, x)` evaluates the even radial Mathieu function `Mc_r^(kind)(x, q)`.

### <a name="val-nag_specfun_mathieu_ms"></a>`nag_specfun_mathieu_ms`

```sml
val nag_specfun_mathieu_ms : int * int * real * real -> real
```

`nag_specfun_mathieu_ms (kind, r, q, x)` evaluates the odd radial Mathieu function `Ms_r^(kind)(x, q)`.

### <a name="val-nag_specfun_chebyshev_t"></a>`nag_specfun_chebyshev_t`

```sml
val nag_specfun_chebyshev_t : int * real -> real
```

`nag_specfun_chebyshev_t (n, x)` evaluates the Chebyshev polynomial of the first kind `T_n(x)`.

### <a name="val-nag_specfun_chebyshev_u"></a>`nag_specfun_chebyshev_u`

```sml
val nag_specfun_chebyshev_u : int * real -> real
```

`nag_specfun_chebyshev_u (n, x)` evaluates the Chebyshev polynomial of the second kind `U_n(x)`.

### <a name="val-nag_specfun_spherical_harmonic"></a>`nag_specfun_spherical_harmonic`

```sml
val nag_specfun_spherical_harmonic : int * int * real * real -> complex
```

`nag_specfun_spherical_harmonic (l, m, theta, phi)` evaluates complex `Y_l^m(theta, phi)`.

### <a name="val-nag_specfun_hermite_h"></a>`nag_specfun_hermite_h`

```sml
val nag_specfun_hermite_h : int * real -> real
```

`nag_specfun_hermite_h (n, x)` evaluates the physicist's Hermite polynomial `H_n(x)`.

### <a name="val-nag_specfun_laguerre_l"></a>`nag_specfun_laguerre_l`

```sml
val nag_specfun_laguerre_l : int * real * real -> real
```

`nag_specfun_laguerre_l (n, alpha, x)` evaluates the generalized Laguerre polynomial `L_n^(alpha)(x)`.

### <a name="val-nag_specfun_jacobi_p"></a>`nag_specfun_jacobi_p`

```sml
val nag_specfun_jacobi_p : int * real * real * real -> real
```

`nag_specfun_jacobi_p (n, alpha, beta, x)` evaluates the Jacobi polynomial `P_n^(alpha, beta)(x)`.

### <a name="val-nag_specfun_riemann_zeta"></a>`nag_specfun_riemann_zeta`

```sml
val nag_specfun_riemann_zeta : real -> real
```

`nag_specfun_riemann_zeta x` evaluates the real Riemann zeta function `zeta(x)`.

### <a name="val-nag_specfun_complex_zeta"></a>`nag_specfun_complex_zeta`

```sml
val nag_specfun_complex_zeta : complex -> complex
```

`nag_specfun_complex_zeta s` evaluates the complex Riemann zeta function `zeta(s)`.

### <a name="val-nag_specfun_hurwitz_zeta"></a>`nag_specfun_hurwitz_zeta`

```sml
val nag_specfun_hurwitz_zeta : real * real -> real
```

`nag_specfun_hurwitz_zeta (s, a)` evaluates the real Hurwitz zeta function `zeta(s, a)`.

### <a name="val-nag_specfun_dilog"></a>`nag_specfun_dilog`

```sml
val nag_specfun_dilog : real -> real
```

`nag_specfun_dilog x` evaluates the real dilogarithm `Li_2(x)` for `x <= 1`.

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_s\_sig.sml; do not edit.</sub>
