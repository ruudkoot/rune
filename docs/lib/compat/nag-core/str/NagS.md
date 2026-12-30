# structure NagS

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagS**

|  |  |
| --- | --- |
| Signature | [`NAG_S`](../sig/NAG_S.md) |
| Status | required |
| Members | 223 |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_s.sml](../../../../../lib/compat/nag/core/nag_s.sml) |

## Synopsis

```sml
structure NagS :> NAG_S
```

NAG Mark 31.1 Chapter S (S01-S22) special functions compatibility facade.

## Members

What each means is on [`NAG_S`](../sig/NAG_S.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`complex`](../sig/NAG_S.md#type-complex) | `{im : real, re : real}` |
| datatype | [`hankel_kind`](../sig/NAG_S.md#type-hankel_kind) | `FirstKind` &#124; `SecondKind` |
| datatype | [`scale_mode`](../sig/NAG_S.md#type-scale_mode) | `Unscaled` &#124; `Scaled` |
| val | [`nag_specfun_airy_ai`](../sig/NAG_S.md#val-nag_specfun_airy_ai) | `real -> real` |
| val | [`nag_specfun_airy_ai_complex`](../sig/NAG_S.md#val-nag_specfun_airy_ai_complex) | `{deriv : bool, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_airy_ai_deriv`](../sig/NAG_S.md#val-nag_specfun_airy_ai_deriv) | `real -> real` |
| val | [`nag_specfun_airy_ai_deriv_scaled`](../sig/NAG_S.md#val-nag_specfun_airy_ai_deriv_scaled) | `real -> real` |
| val | [`nag_specfun_airy_ai_scaled`](../sig/NAG_S.md#val-nag_specfun_airy_ai_scaled) | `real -> real` |
| val | [`nag_specfun_airy_bi`](../sig/NAG_S.md#val-nag_specfun_airy_bi) | `real -> real` |
| val | [`nag_specfun_airy_bi_complex`](../sig/NAG_S.md#val-nag_specfun_airy_bi_complex) | `{deriv : bool, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_airy_bi_deriv`](../sig/NAG_S.md#val-nag_specfun_airy_bi_deriv) | `real -> real` |
| val | [`nag_specfun_airy_bi_deriv_scaled`](../sig/NAG_S.md#val-nag_specfun_airy_bi_deriv_scaled) | `real -> real` |
| val | [`nag_specfun_airy_bi_scaled`](../sig/NAG_S.md#val-nag_specfun_airy_bi_scaled) | `real -> real` |
| val | [`nag_specfun_arccos`](../sig/NAG_S.md#val-nag_specfun_arccos) | `real -> real` |
| val | [`nag_specfun_arccosh`](../sig/NAG_S.md#val-nag_specfun_arccosh) | `real -> real` |
| val | [`nag_specfun_arcsin`](../sig/NAG_S.md#val-nag_specfun_arcsin) | `real -> real` |
| val | [`nag_specfun_arcsinh`](../sig/NAG_S.md#val-nag_specfun_arcsinh) | `real -> real` |
| val | [`nag_specfun_arctanh`](../sig/NAG_S.md#val-nag_specfun_arctanh) | `real -> real` |
| val | [`nag_specfun_bessel_i0`](../sig/NAG_S.md#val-nag_specfun_bessel_i0) | `real -> real` |
| val | [`nag_specfun_bessel_i0_scaled`](../sig/NAG_S.md#val-nag_specfun_bessel_i0_scaled) | `real -> real` |
| val | [`nag_specfun_bessel_i1`](../sig/NAG_S.md#val-nag_specfun_bessel_i1) | `real -> real` |
| val | [`nag_specfun_bessel_i1_scaled`](../sig/NAG_S.md#val-nag_specfun_bessel_i1_scaled) | `real -> real` |
| val | [`nag_specfun_bessel_i_complex`](../sig/NAG_S.md#val-nag_specfun_bessel_i_complex) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_bessel_i_real`](../sig/NAG_S.md#val-nag_specfun_bessel_i_real) | `real * real -> real` |
| val | [`nag_specfun_bessel_ie`](../sig/NAG_S.md#val-nag_specfun_bessel_ie) | `real * real -> real` |
| val | [`nag_specfun_bessel_j`](../sig/NAG_S.md#val-nag_specfun_bessel_j) | `real * real -> real` |
| val | [`nag_specfun_bessel_j0`](../sig/NAG_S.md#val-nag_specfun_bessel_j0) | `real -> real` |
| val | [`nag_specfun_bessel_j1`](../sig/NAG_S.md#val-nag_specfun_bessel_j1) | `real -> real` |
| val | [`nag_specfun_bessel_j_complex`](../sig/NAG_S.md#val-nag_specfun_bessel_j_complex) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_bessel_j_zero`](../sig/NAG_S.md#val-nag_specfun_bessel_j_zero) | `real * int -> real` |
| val | [`nag_specfun_bessel_je`](../sig/NAG_S.md#val-nag_specfun_bessel_je) | `real * real -> real` |
| val | [`nag_specfun_bessel_jn`](../sig/NAG_S.md#val-nag_specfun_bessel_jn) | `int * real -> real` |
| val | [`nag_specfun_bessel_k0`](../sig/NAG_S.md#val-nag_specfun_bessel_k0) | `real -> real` |
| val | [`nag_specfun_bessel_k0_scaled`](../sig/NAG_S.md#val-nag_specfun_bessel_k0_scaled) | `real -> real` |
| val | [`nag_specfun_bessel_k1`](../sig/NAG_S.md#val-nag_specfun_bessel_k1) | `real -> real` |
| val | [`nag_specfun_bessel_k1_scaled`](../sig/NAG_S.md#val-nag_specfun_bessel_k1_scaled) | `real -> real` |
| val | [`nag_specfun_bessel_k_complex`](../sig/NAG_S.md#val-nag_specfun_bessel_k_complex) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_bessel_k_real`](../sig/NAG_S.md#val-nag_specfun_bessel_k_real) | `real * real -> real` |
| val | [`nag_specfun_bessel_ke`](../sig/NAG_S.md#val-nag_specfun_bessel_ke) | `real * real -> real` |
| val | [`nag_specfun_bessel_y`](../sig/NAG_S.md#val-nag_specfun_bessel_y) | `real * real -> real` |
| val | [`nag_specfun_bessel_y0`](../sig/NAG_S.md#val-nag_specfun_bessel_y0) | `real -> real` |
| val | [`nag_specfun_bessel_y1`](../sig/NAG_S.md#val-nag_specfun_bessel_y1) | `real -> real` |
| val | [`nag_specfun_bessel_y_complex`](../sig/NAG_S.md#val-nag_specfun_bessel_y_complex) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_bessel_y_zero`](../sig/NAG_S.md#val-nag_specfun_bessel_y_zero) | `real * int -> real` |
| val | [`nag_specfun_bessel_ye`](../sig/NAG_S.md#val-nag_specfun_bessel_ye) | `real * real -> real` |
| val | [`nag_specfun_bessel_yn`](../sig/NAG_S.md#val-nag_specfun_bessel_yn) | `int * real -> real` |
| val | [`nag_specfun_beta`](../sig/NAG_S.md#val-nag_specfun_beta) | `real * real -> real` |
| val | [`nag_specfun_beta_inc`](../sig/NAG_S.md#val-nag_specfun_beta_inc) | `real * real * real -> real` |
| val | [`nag_specfun_beta_inc_inv`](../sig/NAG_S.md#val-nag_specfun_beta_inc_inv) | `real * real * real -> real` |
| val | [`nag_specfun_cbrt`](../sig/NAG_S.md#val-nag_specfun_cbrt) | `real -> real` |
| val | [`nag_specfun_cdf_normal`](../sig/NAG_S.md#val-nag_specfun_cdf_normal) | `real -> real` |
| val | [`nag_specfun_cdf_normal_comp`](../sig/NAG_S.md#val-nag_specfun_cdf_normal_comp) | `real -> real` |
| val | [`nag_specfun_chebyshev_t`](../sig/NAG_S.md#val-nag_specfun_chebyshev_t) | `int * real -> real` |
| val | [`nag_specfun_chebyshev_u`](../sig/NAG_S.md#val-nag_specfun_chebyshev_u) | `int * real -> real` |
| val | [`nag_specfun_complex_exp`](../sig/NAG_S.md#val-nag_specfun_complex_exp) | `complex -> complex` |
| val | [`nag_specfun_complex_gamma`](../sig/NAG_S.md#val-nag_specfun_complex_gamma) | `complex -> complex` |
| val | [`nag_specfun_complex_lgamma`](../sig/NAG_S.md#val-nag_specfun_complex_lgamma) | `complex -> complex` |
| val | [`nag_specfun_complex_zeta`](../sig/NAG_S.md#val-nag_specfun_complex_zeta) | `complex -> complex` |
| val | [`nag_specfun_cos_integral`](../sig/NAG_S.md#val-nag_specfun_cos_integral) | `real -> real` |
| val | [`nag_specfun_cos_pi`](../sig/NAG_S.md#val-nag_specfun_cos_pi) | `real -> real` |
| val | [`nag_specfun_cosh`](../sig/NAG_S.md#val-nag_specfun_cosh) | `real -> real` |
| val | [`nag_specfun_cosh_integral`](../sig/NAG_S.md#val-nag_specfun_cosh_integral) | `real -> real` |
| val | [`nag_specfun_dawson`](../sig/NAG_S.md#val-nag_specfun_dawson) | `real -> real` |
| val | [`nag_specfun_digamma`](../sig/NAG_S.md#val-nag_specfun_digamma) | `real -> real` |
| val | [`nag_specfun_dilog`](../sig/NAG_S.md#val-nag_specfun_dilog) | `real -> real` |
| val | [`nag_specfun_ellipint_e`](../sig/NAG_S.md#val-nag_specfun_ellipint_e) | `real -> real` |
| val | [`nag_specfun_ellipint_e_inc`](../sig/NAG_S.md#val-nag_specfun_ellipint_e_inc) | `real * real -> real` |
| val | [`nag_specfun_ellipint_f`](../sig/NAG_S.md#val-nag_specfun_ellipint_f) | `real * real -> real` |
| val | [`nag_specfun_ellipint_k`](../sig/NAG_S.md#val-nag_specfun_ellipint_k) | `real -> real` |
| val | [`nag_specfun_ellipint_pi`](../sig/NAG_S.md#val-nag_specfun_ellipint_pi) | `real * real * real -> real` |
| val | [`nag_specfun_ellipint_rc`](../sig/NAG_S.md#val-nag_specfun_ellipint_rc) | `real * real -> real` |
| val | [`nag_specfun_ellipint_rd`](../sig/NAG_S.md#val-nag_specfun_ellipint_rd) | `real * real * real -> real` |
| val | [`nag_specfun_ellipint_rf`](../sig/NAG_S.md#val-nag_specfun_ellipint_rf) | `real * real * real -> real` |
| val | [`nag_specfun_ellipint_rj`](../sig/NAG_S.md#val-nag_specfun_ellipint_rj) | `real * real * real * real -> real` |
| val | [`nag_specfun_erf`](../sig/NAG_S.md#val-nag_specfun_erf) | `real -> real` |
| val | [`nag_specfun_erfc`](../sig/NAG_S.md#val-nag_specfun_erfc) | `real -> real` |
| val | [`nag_specfun_erfcinv`](../sig/NAG_S.md#val-nag_specfun_erfcinv) | `real -> real` |
| val | [`nag_specfun_erfcx`](../sig/NAG_S.md#val-nag_specfun_erfcx) | `real -> real` |
| val | [`nag_specfun_erfi`](../sig/NAG_S.md#val-nag_specfun_erfi) | `real -> real` |
| val | [`nag_specfun_erfinv`](../sig/NAG_S.md#val-nag_specfun_erfinv) | `real -> real` |
| val | [`nag_specfun_exp_integral_e1`](../sig/NAG_S.md#val-nag_specfun_exp_integral_e1) | `real -> real` |
| val | [`nag_specfun_exp_integral_ei`](../sig/NAG_S.md#val-nag_specfun_exp_integral_ei) | `real -> real` |
| val | [`nag_specfun_exp_integral_en`](../sig/NAG_S.md#val-nag_specfun_exp_integral_en) | `int * real -> real` |
| val | [`nag_specfun_expit`](../sig/NAG_S.md#val-nag_specfun_expit) | `real -> real` |
| val | [`nag_specfun_expm1`](../sig/NAG_S.md#val-nag_specfun_expm1) | `real -> real` |
| val | [`nag_specfun_faddeeva`](../sig/NAG_S.md#val-nag_specfun_faddeeva) | `complex -> complex` |
| val | [`nag_specfun_fresnel_c`](../sig/NAG_S.md#val-nag_specfun_fresnel_c) | `real -> real` |
| val | [`nag_specfun_fresnel_s`](../sig/NAG_S.md#val-nag_specfun_fresnel_s) | `real -> real` |
| val | [`nag_specfun_gamma`](../sig/NAG_S.md#val-nag_specfun_gamma) | `real -> real` |
| val | [`nag_specfun_gamma_inc_p`](../sig/NAG_S.md#val-nag_specfun_gamma_inc_p) | `real * real -> real` |
| val | [`nag_specfun_gamma_inc_p_inv`](../sig/NAG_S.md#val-nag_specfun_gamma_inc_p_inv) | `real * real -> real` |
| val | [`nag_specfun_gamma_inc_q`](../sig/NAG_S.md#val-nag_specfun_gamma_inc_q) | `real * real -> real` |
| val | [`nag_specfun_gamma_inc_q_inv`](../sig/NAG_S.md#val-nag_specfun_gamma_inc_q_inv) | `real * real -> real` |
| val | [`nag_specfun_gamma_incomplete`](../sig/NAG_S.md#val-nag_specfun_gamma_incomplete) | `real * real -> {p : real, q : real}` |
| val | [`nag_specfun_hankel_complex`](../sig/NAG_S.md#val-nag_specfun_hankel_complex) | `{kind : hankel_kind, nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`nag_specfun_hermite_h`](../sig/NAG_S.md#val-nag_specfun_hermite_h) | `int * real -> real` |
| val | [`nag_specfun_hurwitz_zeta`](../sig/NAG_S.md#val-nag_specfun_hurwitz_zeta) | `real * real -> real` |
| val | [`nag_specfun_hyperg_1f1`](../sig/NAG_S.md#val-nag_specfun_hyperg_1f1) | `real * real * real -> real` |
| val | [`nag_specfun_hyperg_2f1`](../sig/NAG_S.md#val-nag_specfun_hyperg_2f1) | `real * real * real * real -> real` |
| val | [`nag_specfun_hyperg_2f1_complex`](../sig/NAG_S.md#val-nag_specfun_hyperg_2f1_complex) | `complex * complex * complex * complex -> complex` |
| val | [`nag_specfun_hyperg_u`](../sig/NAG_S.md#val-nag_specfun_hyperg_u) | `real * real * real -> real` |
| val | [`nag_specfun_hypot`](../sig/NAG_S.md#val-nag_specfun_hypot) | `real * real -> real` |
| val | [`nag_specfun_jacobi_p`](../sig/NAG_S.md#val-nag_specfun_jacobi_p) | `int * real * real * real -> real` |
| val | [`nag_specfun_jacobian_ellip`](../sig/NAG_S.md#val-nag_specfun_jacobian_ellip) | `real * real -> {cn : real, dn : real, ph : real, sn : real}` |
| val | [`nag_specfun_kelvin_bei`](../sig/NAG_S.md#val-nag_specfun_kelvin_bei) | `real -> real` |
| val | [`nag_specfun_kelvin_ber`](../sig/NAG_S.md#val-nag_specfun_kelvin_ber) | `real -> real` |
| val | [`nag_specfun_kelvin_kei`](../sig/NAG_S.md#val-nag_specfun_kelvin_kei) | `real -> real` |
| val | [`nag_specfun_kelvin_ker`](../sig/NAG_S.md#val-nag_specfun_kelvin_ker) | `real -> real` |
| val | [`nag_specfun_laguerre_l`](../sig/NAG_S.md#val-nag_specfun_laguerre_l) | `int * real * real -> real` |
| val | [`nag_specfun_lbeta`](../sig/NAG_S.md#val-nag_specfun_lbeta) | `real * real -> real` |
| val | [`nag_specfun_legendre_p`](../sig/NAG_S.md#val-nag_specfun_legendre_p) | `int * int * real -> real` |
| val | [`nag_specfun_legendre_poly`](../sig/NAG_S.md#val-nag_specfun_legendre_poly) | `int * real -> real` |
| val | [`nag_specfun_lgamma`](../sig/NAG_S.md#val-nag_specfun_lgamma) | `real -> real` |
| val | [`nag_specfun_log1mexp`](../sig/NAG_S.md#val-nag_specfun_log1mexp) | `real -> real` |
| val | [`nag_specfun_log1p`](../sig/NAG_S.md#val-nag_specfun_log1p) | `real -> real` |
| val | [`nag_specfun_log1pexp`](../sig/NAG_S.md#val-nag_specfun_log1pexp) | `real -> real` |
| val | [`nag_specfun_log_integral`](../sig/NAG_S.md#val-nag_specfun_log_integral) | `real -> real` |
| val | [`nag_specfun_log_ndtr`](../sig/NAG_S.md#val-nag_specfun_log_ndtr) | `real -> real` |
| val | [`nag_specfun_logit`](../sig/NAG_S.md#val-nag_specfun_logit) | `real -> real` |
| val | [`nag_specfun_mathieu_a`](../sig/NAG_S.md#val-nag_specfun_mathieu_a) | `int * real -> real` |
| val | [`nag_specfun_mathieu_b`](../sig/NAG_S.md#val-nag_specfun_mathieu_b) | `int * real -> real` |
| val | [`nag_specfun_mathieu_ce`](../sig/NAG_S.md#val-nag_specfun_mathieu_ce) | `int * real * real -> real` |
| val | [`nag_specfun_mathieu_mc`](../sig/NAG_S.md#val-nag_specfun_mathieu_mc) | `int * int * real * real -> real` |
| val | [`nag_specfun_mathieu_ms`](../sig/NAG_S.md#val-nag_specfun_mathieu_ms) | `int * int * real * real -> real` |
| val | [`nag_specfun_mathieu_se`](../sig/NAG_S.md#val-nag_specfun_mathieu_se) | `int * real * real -> real` |
| val | [`nag_specfun_owens_t`](../sig/NAG_S.md#val-nag_specfun_owens_t) | `real * real -> real` |
| val | [`nag_specfun_polygamma`](../sig/NAG_S.md#val-nag_specfun_polygamma) | `int * real -> real` |
| val | [`nag_specfun_riemann_zeta`](../sig/NAG_S.md#val-nag_specfun_riemann_zeta) | `real -> real` |
| val | [`nag_specfun_sin_integral`](../sig/NAG_S.md#val-nag_specfun_sin_integral) | `real -> real` |
| val | [`nag_specfun_sin_pi`](../sig/NAG_S.md#val-nag_specfun_sin_pi) | `real -> real` |
| val | [`nag_specfun_sinc`](../sig/NAG_S.md#val-nag_specfun_sinc) | `real -> real` |
| val | [`nag_specfun_sinc_pi`](../sig/NAG_S.md#val-nag_specfun_sinc_pi) | `real -> real` |
| val | [`nag_specfun_sinh`](../sig/NAG_S.md#val-nag_specfun_sinh) | `real -> real` |
| val | [`nag_specfun_sinh_integral`](../sig/NAG_S.md#val-nag_specfun_sinh_integral) | `real -> real` |
| val | [`nag_specfun_sph_bessel_i`](../sig/NAG_S.md#val-nag_specfun_sph_bessel_i) | `int * real -> real` |
| val | [`nag_specfun_sph_bessel_j`](../sig/NAG_S.md#val-nag_specfun_sph_bessel_j) | `int * real -> real` |
| val | [`nag_specfun_sph_bessel_k`](../sig/NAG_S.md#val-nag_specfun_sph_bessel_k) | `int * real -> real` |
| val | [`nag_specfun_sph_bessel_y`](../sig/NAG_S.md#val-nag_specfun_sph_bessel_y) | `int * real -> real` |
| val | [`nag_specfun_spherical_harmonic`](../sig/NAG_S.md#val-nag_specfun_spherical_harmonic) | `int * int * real * real -> complex` |
| val | [`nag_specfun_struve_h`](../sig/NAG_S.md#val-nag_specfun_struve_h) | `real * real -> real` |
| val | [`nag_specfun_struve_l`](../sig/NAG_S.md#val-nag_specfun_struve_l) | `real * real -> real` |
| val | [`nag_specfun_tan`](../sig/NAG_S.md#val-nag_specfun_tan) | `real -> real` |
| val | [`nag_specfun_tanh`](../sig/NAG_S.md#val-nag_specfun_tanh) | `real -> real` |
| val | [`nag_specfun_trigamma`](../sig/NAG_S.md#val-nag_specfun_trigamma) | `real -> real` |
| val | [`s01ba`](../sig/NAG_S.md#val-s01ba) | `real -> real` |
| val | [`s01ea`](../sig/NAG_S.md#val-s01ea) | `complex -> complex` |
| val | [`s07aa`](../sig/NAG_S.md#val-s07aa) | `real -> real` |
| val | [`s09aa`](../sig/NAG_S.md#val-s09aa) | `real -> real` |
| val | [`s09ab`](../sig/NAG_S.md#val-s09ab) | `real -> real` |
| val | [`s10aa`](../sig/NAG_S.md#val-s10aa) | `real -> real` |
| val | [`s10ab`](../sig/NAG_S.md#val-s10ab) | `real -> real` |
| val | [`s10ac`](../sig/NAG_S.md#val-s10ac) | `real -> real` |
| val | [`s11aa`](../sig/NAG_S.md#val-s11aa) | `real -> real` |
| val | [`s11ab`](../sig/NAG_S.md#val-s11ab) | `real -> real` |
| val | [`s11ac`](../sig/NAG_S.md#val-s11ac) | `real -> real` |
| val | [`s13aa`](../sig/NAG_S.md#val-s13aa) | `real -> real` |
| val | [`s13ab`](../sig/NAG_S.md#val-s13ab) | `real -> real` |
| val | [`s13ac`](../sig/NAG_S.md#val-s13ac) | `real -> real` |
| val | [`s13ad`](../sig/NAG_S.md#val-s13ad) | `real -> real` |
| val | [`s14aa`](../sig/NAG_S.md#val-s14aa) | `real -> real` |
| val | [`s14ab`](../sig/NAG_S.md#val-s14ab) | `real -> real` |
| val | [`s14ad`](../sig/NAG_S.md#val-s14ad) | `int * real -> real` |
| val | [`s14ae`](../sig/NAG_S.md#val-s14ae) | `real -> real` |
| val | [`s14af`](../sig/NAG_S.md#val-s14af) | `real -> real` |
| val | [`s14ag`](../sig/NAG_S.md#val-s14ag) | `complex -> complex` |
| val | [`s14ah`](../sig/NAG_S.md#val-s14ah) | `complex -> complex` |
| val | [`s14ba`](../sig/NAG_S.md#val-s14ba) | `real * real -> {p : real, q : real}` |
| val | [`s15ab`](../sig/NAG_S.md#val-s15ab) | `real -> real` |
| val | [`s15ac`](../sig/NAG_S.md#val-s15ac) | `real -> real` |
| val | [`s15ad`](../sig/NAG_S.md#val-s15ad) | `real -> real` |
| val | [`s15ae`](../sig/NAG_S.md#val-s15ae) | `real -> real` |
| val | [`s15af`](../sig/NAG_S.md#val-s15af) | `real -> real` |
| val | [`s15ag`](../sig/NAG_S.md#val-s15ag) | `real -> real` |
| val | [`s15dd`](../sig/NAG_S.md#val-s15dd) | `complex -> complex` |
| val | [`s15df`](../sig/NAG_S.md#val-s15df) | `real -> real` |
| val | [`s17ac`](../sig/NAG_S.md#val-s17ac) | `real -> real` |
| val | [`s17ad`](../sig/NAG_S.md#val-s17ad) | `real -> real` |
| val | [`s17ae`](../sig/NAG_S.md#val-s17ae) | `real -> real` |
| val | [`s17af`](../sig/NAG_S.md#val-s17af) | `real -> real` |
| val | [`s17ag`](../sig/NAG_S.md#val-s17ag) | `real -> real` |
| val | [`s17ah`](../sig/NAG_S.md#val-s17ah) | `real -> real` |
| val | [`s17aj`](../sig/NAG_S.md#val-s17aj) | `real -> real` |
| val | [`s17ak`](../sig/NAG_S.md#val-s17ak) | `real -> real` |
| val | [`s17dc`](../sig/NAG_S.md#val-s17dc) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`s17de`](../sig/NAG_S.md#val-s17de) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`s17dg`](../sig/NAG_S.md#val-s17dg) | `{deriv : bool, scale : scale_mode, z : complex} -> complex` |
| val | [`s17dh`](../sig/NAG_S.md#val-s17dh) | `{deriv : bool, scale : scale_mode, z : complex} -> complex` |
| val | [`s17dl`](../sig/NAG_S.md#val-s17dl) | `{kind : hankel_kind, nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`s18ac`](../sig/NAG_S.md#val-s18ac) | `real -> real` |
| val | [`s18ad`](../sig/NAG_S.md#val-s18ad) | `real -> real` |
| val | [`s18ae`](../sig/NAG_S.md#val-s18ae) | `real -> real` |
| val | [`s18af`](../sig/NAG_S.md#val-s18af) | `real -> real` |
| val | [`s18cc`](../sig/NAG_S.md#val-s18cc) | `real -> real` |
| val | [`s18cd`](../sig/NAG_S.md#val-s18cd) | `real -> real` |
| val | [`s18ce`](../sig/NAG_S.md#val-s18ce) | `real -> real` |
| val | [`s18cf`](../sig/NAG_S.md#val-s18cf) | `real -> real` |
| val | [`s18dc`](../sig/NAG_S.md#val-s18dc) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`s18de`](../sig/NAG_S.md#val-s18de) | `{nu : real, scale : scale_mode, z : complex} -> complex` |
| val | [`s18ek`](../sig/NAG_S.md#val-s18ek) | `real * real -> real` |
| val | [`s18gk`](../sig/NAG_S.md#val-s18gk) | `real * real -> real` |
| val | [`s19aa`](../sig/NAG_S.md#val-s19aa) | `real -> real` |
| val | [`s19ab`](../sig/NAG_S.md#val-s19ab) | `real -> real` |
| val | [`s19ac`](../sig/NAG_S.md#val-s19ac) | `real -> real` |
| val | [`s19ad`](../sig/NAG_S.md#val-s19ad) | `real -> real` |
| val | [`s20ac`](../sig/NAG_S.md#val-s20ac) | `real -> real` |
| val | [`s20ad`](../sig/NAG_S.md#val-s20ad) | `real -> real` |
| val | [`s21ba`](../sig/NAG_S.md#val-s21ba) | `real * real -> real` |
| val | [`s21bb`](../sig/NAG_S.md#val-s21bb) | `real * real * real -> real` |
| val | [`s21bc`](../sig/NAG_S.md#val-s21bc) | `real * real * real -> real` |
| val | [`s21bd`](../sig/NAG_S.md#val-s21bd) | `real * real * real * real -> real` |
| val | [`s21be`](../sig/NAG_S.md#val-s21be) | `real * real -> real` |
| val | [`s21bf`](../sig/NAG_S.md#val-s21bf) | `real * real -> real` |
| val | [`s21bg`](../sig/NAG_S.md#val-s21bg) | `real * real * real -> real` |
| val | [`s21bh`](../sig/NAG_S.md#val-s21bh) | `real -> real` |
| val | [`s21bj`](../sig/NAG_S.md#val-s21bj) | `real -> real` |
| val | [`s21ca`](../sig/NAG_S.md#val-s21ca) | `real * real -> {cn : real, dn : real, ph : real, sn : real}` |
| val | [`s22aa`](../sig/NAG_S.md#val-s22aa) | `int * int * real -> real` |
| val | [`s22ba`](../sig/NAG_S.md#val-s22ba) | `real * real * real -> real` |
| val | [`s22bb`](../sig/NAG_S.md#val-s22bb) | `real * real * real -> real` |
| val | [`s22be`](../sig/NAG_S.md#val-s22be) | `real * real * real * real -> real` |
| val | [`s22bf`](../sig/NAG_S.md#val-s22bf) | `complex * complex * complex * complex -> complex` |
| val | [`s22za`](../sig/NAG_S.md#val-s22za) | `int * real -> real` |
| val | [`s22zb`](../sig/NAG_S.md#val-s22zb) | `int * real -> real` |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_s.sml; do not edit.</sub>
