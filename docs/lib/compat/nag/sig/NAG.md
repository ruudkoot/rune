# signature NAG

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **NAG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 160 of 160 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/nag\_sig.sml](../../../../../lib/compat/nag/nag_sig.sml) |

## Synopsis

```sml
signature NAG
structure Nag : NAG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Nag`](../str/Nag.md) | Unified NAG Mark 31.1 compatibility facade ([`Nag`](../str/Nag.md)) re-exporting all 48 chapter sub-structures across all ten domain slices, the mechanical 51-chapter Mark 31.1 completeness ledger, and flagship short-name and descriptive long-name aliases with zero algorithmic logic. | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

Unified NAG Mark 31.1 compatibility facade ([`NAG`](NAG.md)) unifying all ten
chapter-scoped slices, all 48 chapter modules, and the 51-chapter ledger.

Exposes the complete NAG Mark 31.1 chapter ledger (`44` active mathematical
chapters, `2` mapped utility chapters, and `5` excluded platform chapters),
every chapter sub-structure under `Nag.<Chapter>`, and flagship short-name
and descriptive long-name convenience re-exports across all ten slices with
zero algorithmic logic in the compatibility layer.

**Equivalents** NAG Library Mark 31.1 ([`A02`](#str-a02), [`C02`](#str-c02), [`C05`](#str-c05), [`C06`](#str-c06), [`C09`](#str-c09),
[`D01`](#str-d01)\-[`D06`](#str-d06), [`E01`](#str-e01), [`E02`](#str-e02), [`E04`](#str-e04), [`E05`](#str-e05), [`F01`](#str-f01)\-[`F08`](#str-f08), [`F10`](#str-f10), [`F11`](#str-f11), [`F12`](#str-f12),
[`F16`](#str-f16), [`G01`](#str-g01)\-[`G05`](#str-g05), [`G07`](#str-g07), [`G08`](#str-g08), [`G10`](#str-g10)\-[`G13`](#str-g13), [`G22`](#str-g22), [`H`](#str-h), [`M01`](#str-m01), [`S`](#str-s),
[`S30`](#str-s30), [`X01`](#str-x01)\-[`X03`](#str-x03), [`X05`](#str-x05)).

## Contents

[Mark 31.1 51-chapter completeness ledger](#mark-311-51-chapter-completeness-ledger) &middot;
[Chapter sub-structures (all 10 slices, 48 modules)](#chapter-sub-structures-all-10-slices-48-modules) &middot;
[Flagship aliases: base utilities (\`compat/nag/base\`)](#flagship-aliases-base-utilities-compatnagbase) &middot;
[Flagship aliases: special functions, roots, series, diff &amp; quadrature (\`compat/nag/core\`)](#flagship-aliases-special-functions-roots-series-diff--quadrature-compatnagcore) &middot;
[Flagship aliases: dense linear algebra &amp; RNLA (\`compat/nag/linalg\`)](#flagship-aliases-dense-linear-algebra--rnla-compatnaglinalg) &middot;
[Flagship aliases: sparse linear algebra, FFT &amp; wavelets (\`compat/nag/sparsefft\`)](#flagship-aliases-sparse-linear-algebra-fft--wavelets-compatnagsparsefft) &middot;
[Flagship aliases: interpolation &amp; curve/surface fitting (\`compat/nag/interp\`)](#flagship-aliases-interpolation--curvesurface-fitting-compatnaginterp) &middot;
[Flagship aliases: ODEs, DAEs, BVPs &amp; integral equations (\`compat/nag/diffeq\`)](#flagship-aliases-odes-daes-bvps--integral-equations-compatnagdiffeq) &middot;
[Flagship aliases: PDEs &amp; 2D mesh generation (\`compat/nag/pde\`)](#flagship-aliases-pdes--2d-mesh-generation-compatnagpde) &middot;
[Flagship aliases: local/global optimization &amp; OR (\`compat/nag/opt\`)](#flagship-aliases-localglobal-optimization--or-compatnagopt) &middot;
[Flagship aliases: statistics, simulation &amp; formulas (\`compat/nag/stats\`)](#flagship-aliases-statistics-simulation--formulas-compatnagstats) &middot;
[Flagship aliases: financial option pricing (\`compat/nag/finance\`)](#flagship-aliases-financial-option-pricing-compatnagfinance)

## Interface

<pre>
signature NAG =
sig
  val <a href="#val-markversion">markVersion</a> : string
  datatype <a href="#type-chapter_status">chapter_status</a> =
      <a href="#con-inscopemath">InScopeMath</a>
    | <a href="#con-mappedexisting">MappedExisting</a>
    | <a href="#con-excludedplatform">ExcludedPlatform</a>
  type <a href="#type-chapter_info">chapter_info</a> = {
    <a href="#fld-chapter_info.chapter">chapter</a> : string,
    <a href="#fld-chapter_info.title">title</a> : string,
    <a href="#fld-chapter_info.status">status</a> : chapter_status,
    <a href="#fld-chapter_info.slice">slice</a> : string,
    <a href="#fld-chapter_info.modulename">moduleName</a> : string,
    <a href="#fld-chapter_info.nativelibs">nativeLibs</a> : string list,
    <a href="#fld-chapter_info.note">note</a> : string
  }
  val <a href="#val-chapters">chapters</a> : chapter_info list
  val <a href="#val-chapterinfo">chapterInfo</a> : string -&gt; chapter_info option
  val <a href="#val-inscopechapters">inScopeChapters</a> : chapter_info list
  val <a href="#val-mappedexistingchapters">mappedExistingChapters</a> : chapter_info list
  val <a href="#val-excludedplatformchapters">excludedPlatformChapters</a> : chapter_info list
  structure <a href="#str-a02">A02</a> : NAG_A02
  structure <a href="#str-c02">C02</a> : NAG_C02
  structure <a href="#str-c05">C05</a> : NAG_C05
  structure <a href="#str-c06series">C06Series</a> : NAG_C06_SERIES
  structure <a href="#str-c06">C06</a> : NAG_C06
  structure <a href="#str-c09">C09</a> : NAG_C09
  structure <a href="#str-d01">D01</a> : NAG_D01
  structure <a href="#str-d02">D02</a> : NAG_D02
  structure <a href="#str-d03">D03</a> : NAG_D03
  structure <a href="#str-d04">D04</a> : NAG_D04
  structure <a href="#str-d05">D05</a> : NAG_D05
  structure <a href="#str-d06">D06</a> : NAG_D06
  structure <a href="#str-e01">E01</a> : NAG_E01
  structure <a href="#str-e02">E02</a> : NAG_E02
  structure <a href="#str-e04">E04</a> : NAG_E04
  structure <a href="#str-e05">E05</a> : NAG_E05
  structure <a href="#str-f01">F01</a> : NAG_F01
  structure <a href="#str-f02">F02</a> : NAG_F02
  structure <a href="#str-f03">F03</a> : NAG_F03
  structure <a href="#str-f04">F04</a> : NAG_F04
  structure <a href="#str-f05">F05</a> : NAG_F05
  structure <a href="#str-f06">F06</a> : NAG_F06
  structure <a href="#str-f07">F07</a> : NAG_F07
  structure <a href="#str-f08">F08</a> : NAG_F08
  structure <a href="#str-f10">F10</a> : NAG_F10
  structure <a href="#str-f11">F11</a> : NAG_F11
  structure <a href="#str-f12">F12</a> : NAG_F12
  structure <a href="#str-f16">F16</a> : NAG_F16
  structure <a href="#str-g01">G01</a> : NAG_G01
  structure <a href="#str-g02">G02</a> : NAG_G02
  structure <a href="#str-g03">G03</a> : NAG_G03
  structure <a href="#str-g04">G04</a> : NAG_G04
  structure <a href="#str-g05">G05</a> : NAG_G05
  structure <a href="#str-g07">G07</a> : NAG_G07
  structure <a href="#str-g08">G08</a> : NAG_G08
  structure <a href="#str-g10">G10</a> : NAG_G10
  structure <a href="#str-g11">G11</a> : NAG_G11
  structure <a href="#str-g12">G12</a> : NAG_G12
  structure <a href="#str-g13">G13</a> : NAG_G13
  structure <a href="#str-g22">G22</a> : NAG_G22
  structure <a href="#str-h">H</a> : NAG_H
  structure <a href="#str-m01">M01</a> : NAG_M01
  structure <a href="#str-s">S</a> : NAG_S
  structure <a href="#str-s30">S30</a> : NAG_S30
  structure <a href="#str-x01">X01</a> : NAG_X01
  structure <a href="#str-x02">X02</a> : NAG_X02
  structure <a href="#str-x03">X03</a> : NAG_X03
  structure <a href="#str-x05">X05</a> : NAG_X05
  val <a href="#val-x01aa">x01aa</a> : real
  val <a href="#val-nag_pi">nag_pi</a> : real
  val <a href="#val-x01ab">x01ab</a> : real
  val <a href="#val-nag_euler">nag_euler</a> : real
  val <a href="#val-x02aj">x02aj</a> : real
  val <a href="#val-nag_machine_precision">nag_machine_precision</a> : real
  val <a href="#val-x03aa">x03aa</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_real_inner_prod">nag_real_inner_prod</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-a02aa">a02aa</a> : A02.complex -&gt; A02.complex
  val <a href="#val-nag_complex_sqrt">nag_complex_sqrt</a> : A02.complex -&gt; A02.complex
  val <a href="#val-a02ab">a02ab</a> : A02.complex -&gt; real
  val <a href="#val-nag_complex_abs">nag_complex_abs</a> : A02.complex -&gt; real
  val <a href="#val-m01ca">m01ca</a> : M01.sort_order -&gt; real vector -&gt; real vector
  val <a href="#val-nag_real_sort">nag_real_sort</a> : M01.sort_order -&gt; real vector -&gt; real vector
  val <a href="#val-x05aa">x05aa</a> : unit -&gt; X05.date_time
  val <a href="#val-nag_date_time">nag_date_time</a> : unit -&gt; X05.date_time
  val <a href="#val-c02af">c02af</a> : C02.complex vector -&gt; C02.complex vector
  val <a href="#val-nag_zeros_poly_complex">nag_zeros_poly_complex</a> : C02.complex vector -&gt; C02.complex vector
  val <a href="#val-c02ag">c02ag</a> : RealVector.vector -&gt; C02.complex vector
  val <a href="#val-nag_zeros_poly_real">nag_zeros_poly_real</a> : RealVector.vector -&gt; C02.complex vector
  val <a href="#val-c05ay">c05ay</a> : {
    <a href="#fld-c05ay.f">f</a> : real -&gt; real,
    <a href="#fld-c05ay.a">a</a> : real,
    <a href="#fld-c05ay.b">b</a> : real,
    <a href="#fld-c05ay.tol">tol</a> : real,
    <a href="#fld-c05ay.maxiter">maxIter</a> : int
  } -&gt; C05.root_result
  val <a href="#val-nag_zero_cont_func_bd_1">nag_zero_cont_func_bd_1</a> : {
    <a href="#fld-nag_zero_cont_func_bd_1.f">f</a> : real -&gt; real,
    <a href="#fld-nag_zero_cont_func_bd_1.a">a</a> : real,
    <a href="#fld-nag_zero_cont_func_bd_1.b">b</a> : real,
    <a href="#fld-nag_zero_cont_func_bd_1.tol">tol</a> : real,
    <a href="#fld-nag_zero_cont_func_bd_1.maxiter">maxIter</a> : int
  } -&gt; C05.root_result
  val <a href="#val-c06ba">c06ba</a> : RealVector.vector -&gt; C06Series.accel_result
  val <a href="#val-nag_sum_accelerate_levin">nag_sum_accelerate_levin</a> : RealVector.vector -&gt; C06Series.accel_result
  val <a href="#val-d01aj">d01aj</a> : D01.quad_opts -&gt; (real -&gt; real) * real * real -&gt; D01.quad_result
  val <a href="#val-nag_quad_1d_fin_gen">nag_quad_1d_fin_gen</a> : D01.quad_opts -&gt; (real -&gt; real) * real * real -&gt; D01.quad_result
  val <a href="#val-d04aa">d04aa</a> : {
    <a href="#fld-d04aa.f">f</a> : real -&gt; real,
    <a href="#fld-d04aa.x">x</a> : real,
    <a href="#fld-d04aa.maxorder">maxOrder</a> : int,
    <a href="#fld-d04aa.step">step</a> : real
  } -&gt; D04.deriv_result
  val <a href="#val-nag_numdiff_1d_high_order">nag_numdiff_1d_high_order</a> : {
    <a href="#fld-nag_numdiff_1d_high_order.f">f</a> : real -&gt; real,
    <a href="#fld-nag_numdiff_1d_high_order.x">x</a> : real,
    <a href="#fld-nag_numdiff_1d_high_order.maxorder">maxOrder</a> : int,
    <a href="#fld-nag_numdiff_1d_high_order.step">step</a> : real
  } -&gt; D04.deriv_result
  val <a href="#val-s15ae">s15ae</a> : real -&gt; real
  val <a href="#val-nag_specfun_erf">nag_specfun_erf</a> : real -&gt; real
  val <a href="#val-s17ae">s17ae</a> : real -&gt; real
  val <a href="#val-nag_specfun_bessel_j0">nag_specfun_bessel_j0</a> : real -&gt; real
  val <a href="#val-f01ec">f01ec</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_real_mat_exp">nag_real_mat_exp</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f02fa">f02fa</a> : {<a href="#fld-f02fa.uplo">uplo</a> : F02.uplo} -&gt; Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-nag_real_symm_all_eigenvalues">nag_real_symm_all_eigenvalues</a> : {<a href="#fld-nag_real_symm_all_eigenvalues.uplo">uplo</a> : F02.uplo} -&gt; Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-f03ba">f03ba</a> : 'a Tensor.t -&gt; {<a href="#fld-f03ba.sign">sign</a> : 'a Tensor.t, <a href="#fld-f03ba.logabsdet">logabsdet</a> : Tensor.f64}
  val <a href="#val-nag_real_gen_slogdet">nag_real_gen_slogdet</a> : 'a Tensor.t -&gt; {<a href="#fld-nag_real_gen_slogdet.sign">sign</a> : 'a Tensor.t, <a href="#fld-nag_real_gen_slogdet.logabsdet">logabsdet</a> : Tensor.f64}
  val <a href="#val-f04ba">f04ba</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_real_lin_eqn">nag_real_lin_eqn</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07ad">f07ad</a> : 'a Tensor.t -&gt; {<a href="#fld-f07ad.p">p</a> : Tensor.i64, <a href="#fld-f07ad.l">l</a> : 'a Tensor.t, <a href="#fld-f07ad.u">u</a> : 'a Tensor.t}
  val <a href="#val-nag_dgetrf">nag_dgetrf</a> : 'a Tensor.t -&gt; {<a href="#fld-nag_dgetrf.p">p</a> : Tensor.i64, <a href="#fld-nag_dgetrf.l">l</a> : 'a Tensor.t, <a href="#fld-nag_dgetrf.u">u</a> : 'a Tensor.t}
  val <a href="#val-f08fa">f08fa</a> : {<a href="#fld-f08fa.uplo">uplo</a> : F08.uplo} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-nag_dsyev">nag_dsyev</a> : {<a href="#fld-nag_dsyev.uplo">uplo</a> : F08.uplo} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-f10ca">f10ca</a> : {<a href="#fld-f10ca.rank">rank</a> : int, <a href="#fld-f10ca.oversample">oversample</a> : int, <a href="#fld-f10ca.poweriter">powerIter</a> : int, <a href="#fld-f10ca.sketch">sketch</a> : F10.sketch_kind} -&gt;
              Tensor.f64 -&gt; Random.gen -&gt;
              {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
  val <a href="#val-nag_rand_svd">nag_rand_svd</a> : {<a href="#fld-nag_rand_svd.rank">rank</a> : int, <a href="#fld-nag_rand_svd.oversample">oversample</a> : int, <a href="#fld-nag_rand_svd.poweriter">powerIter</a> : int, <a href="#fld-nag_rand_svd.sketch">sketch</a> : F10.sketch_kind} -&gt;
                     Tensor.f64 -&gt; Random.gen -&gt;
                     {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
  val <a href="#val-f16ea">f16ea</a> : {<a href="#fld-f16ea.prec">prec</a> : F16.acc_prec} -&gt; Tensor.f64 * Tensor.f64 -&gt; real
  val <a href="#val-nag_ddot_ex">nag_ddot_ex</a> : {<a href="#fld-nag_ddot_ex.prec">prec</a> : F16.acc_prec} -&gt; Tensor.f64 * Tensor.f64 -&gt; real
  val <a href="#val-c06pa">c06pa</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_fft_real_1d">nag_fft_real_1d</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-c06pc">c06pc</a> : {<a href="#fld-c06pc.forward">forward</a> : bool} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_fft_complex_1d">nag_fft_complex_1d</a> : {<a href="#fld-nag_fft_complex_1d.forward">forward</a> : bool} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-c09ca">c09ca</a> : {<a href="#fld-c09ca.wavelet">wavelet</a> : C09.family, <a href="#fld-c09ca.mode">mode</a> : C09.border_mode, <a href="#fld-c09ca.limits">limits</a> : FftError.limits} -&gt;
              Tensor.f64 -&gt; {cA : Tensor.f64, cD : Tensor.f64}
  val <a href="#val-nag_dwt_1d">nag_dwt_1d</a> : {<a href="#fld-nag_dwt_1d.wavelet">wavelet</a> : C09.family, <a href="#fld-nag_dwt_1d.mode">mode</a> : C09.border_mode, <a href="#fld-nag_dwt_1d.limits">limits</a> : FftError.limits} -&gt;
                   Tensor.f64 -&gt; {cA : Tensor.f64, cD : Tensor.f64}
  val <a href="#val-f11ja">f11ja</a> : F11.chol_options -&gt; 'a SparseMat.t -&gt; 'a F11.chol_factor
  val <a href="#val-nag_sparse_chol_factor">nag_sparse_chol_factor</a> : F11.chol_options -&gt; 'a SparseMat.t -&gt; 'a F11.chol_factor
  val <a href="#val-f11md">f11md</a> : F11.lu_options -&gt; 'a SparseMat.t -&gt; 'a F11.lu_factor
  val <a href="#val-nag_sparse_lu_factor">nag_sparse_lu_factor</a> : F11.lu_options -&gt; 'a SparseMat.t -&gt; 'a F11.lu_factor
  val <a href="#val-f12ja">f12ja</a> : F12.feast_options
  val <a href="#val-nag_feast_default_opts">nag_feast_default_opts</a> : F12.feast_options
  val <a href="#val-f12jb">f12jb</a> : F12.feast_options -&gt; {<a href="#fld-f12jb.a">a</a> : 'a SparseMat.t, <a href="#fld-f12jb.emin">emin</a> : real, <a href="#fld-f12jb.emax">emax</a> : real} -&gt; 'a F12.feast_hermitian_result
  val <a href="#val-nag_feast_hermitian">nag_feast_hermitian</a> : F12.feast_options -&gt; {<a href="#fld-nag_feast_hermitian.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_feast_hermitian.emin">emin</a> : real, <a href="#fld-nag_feast_hermitian.emax">emax</a> : real} -&gt; 'a F12.feast_hermitian_result
  val <a href="#val-e01be">e01be</a> : RealVector.vector * RealVector.vector -&gt; Spline.t
  val <a href="#val-nag_1d_monotonic_interpolant">nag_1d_monotonic_interpolant</a> : RealVector.vector * RealVector.vector -&gt; Spline.t
  val <a href="#val-e01bf">e01bf</a> : Spline.t * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-nag_1d_monotonic_eval">nag_1d_monotonic_eval</a> : Spline.t * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-e02ba">e02ba</a> : {
    <a href="#fld-e02ba.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02ba.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02ba.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02ba.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-e02ba.degree">degree</a> : int
  } -&gt; BSplineFit.curve
  val <a href="#val-nag_1d_spline_fit_knots">nag_1d_spline_fit_knots</a> : {
    <a href="#fld-nag_1d_spline_fit_knots.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit_knots.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit_knots.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_1d_spline_fit_knots.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit_knots.degree">degree</a> : int
  } -&gt; BSplineFit.curve
  val <a href="#val-e02ad">e02ad</a> : {
    <a href="#fld-e02ad.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02ad.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02ad.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02ad.degree">degree</a> : int,
    <a href="#fld-e02ad.domain">domain</a> : (real * real) option
  } -&gt; ChebFit.fit1d_result
  val <a href="#val-nag_1d_cheb_fit">nag_1d_cheb_fit</a> : {
    <a href="#fld-nag_1d_cheb_fit.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_1d_cheb_fit.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_1d_cheb_fit.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_1d_cheb_fit.degree">degree</a> : int,
    <a href="#fld-nag_1d_cheb_fit.domain">domain</a> : (real * real) option
  } -&gt; ChebFit.fit1d_result
  val <a href="#val-d02cj">d02cj</a> : {
    <a href="#fld-d02cj.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-d02cj.t0">t0</a> : real,
    <a href="#fld-d02cj.t1">t1</a> : real,
    <a href="#fld-d02cj.y0">y0</a> : RealVector.vector,
    <a href="#fld-d02cj.tol">tol</a> : real,
    <a href="#fld-d02cj.event">event</a> : (real * RealVector.vector -&gt; real) option
  } -&gt; Ivp.solution
  val <a href="#val-nag_ode_ivp_adams_roots">nag_ode_ivp_adams_roots</a> : {
    <a href="#fld-nag_ode_ivp_adams_roots.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_ode_ivp_adams_roots.t0">t0</a> : real,
    <a href="#fld-nag_ode_ivp_adams_roots.t1">t1</a> : real,
    <a href="#fld-nag_ode_ivp_adams_roots.y0">y0</a> : RealVector.vector,
    <a href="#fld-nag_ode_ivp_adams_roots.tol">tol</a> : real,
    <a href="#fld-nag_ode_ivp_adams_roots.event">event</a> : (real * RealVector.vector -&gt; real) option
  } -&gt; Ivp.solution
  val <a href="#val-d05aa">d05aa</a> : {
    <a href="#fld-d05aa.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-d05aa.g">g</a> : real -&gt; real,
    <a href="#fld-d05aa.lambda">lambda</a> : real,
    <a href="#fld-d05aa.a">a</a> : real,
    <a href="#fld-d05aa.b">b</a> : real,
    <a href="#fld-d05aa.nodes">nodes</a> : int,
    <a href="#fld-d05aa.tol">tol</a> : real
  } -&gt; IntEq.solution
  val <a href="#val-nag_inteq_fredholm2_smooth">nag_inteq_fredholm2_smooth</a> : {
    <a href="#fld-nag_inteq_fredholm2_smooth.kernel">kernel</a> : real * real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_smooth.g">g</a> : real -&gt; real,
    <a href="#fld-nag_inteq_fredholm2_smooth.lambda">lambda</a> : real,
    <a href="#fld-nag_inteq_fredholm2_smooth.a">a</a> : real,
    <a href="#fld-nag_inteq_fredholm2_smooth.b">b</a> : real,
    <a href="#fld-nag_inteq_fredholm2_smooth.nodes">nodes</a> : int,
    <a href="#fld-nag_inteq_fredholm2_smooth.tol">tol</a> : real
  } -&gt; IntEq.solution
  val <a href="#val-d03pc">d03pc</a> : Pde1dMol.fd_options -&gt; {
    <a href="#fld-d03pc.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-d03pc.xs">xs</a> : RealVector.vector,
    <a href="#fld-d03pc.t0">t0</a> : real,
    <a href="#fld-d03pc.t1">t1</a> : real,
    <a href="#fld-d03pc.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-nag_pde_1d_parab_fd">nag_pde_1d_parab_fd</a> : Pde1dMol.fd_options -&gt; {
    <a href="#fld-nag_pde_1d_parab_fd.pde">pde</a> : Pde1dMol.flux_pde,
    <a href="#fld-nag_pde_1d_parab_fd.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_pde_1d_parab_fd.t0">t0</a> : real,
    <a href="#fld-nag_pde_1d_parab_fd.t1">t1</a> : real,
    <a href="#fld-nag_pde_1d_parab_fd.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; Pde1dMol.solution
  val <a href="#val-d06aa">d06aa</a> : Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_inc">nag_mesh2d_inc</a> : Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-e04ra">e04ra</a> : int -&gt; E04.noms_handle
  val <a href="#val-nag_opt_handle_init">nag_opt_handle_init</a> : int -&gt; E04.noms_handle
  val <a href="#val-e04mt">e04mt</a> : E04.noms_handle -&gt; OptModel.solution
  val <a href="#val-nag_opt_handle_solve_lp_ipm">nag_opt_handle_solve_lp_ipm</a> : E04.noms_handle -&gt; OptModel.solution
  val <a href="#val-e05jb">e05jb</a> : OptGlobal.mcs_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-nag_glopt_bnd_mcs_solve">nag_glopt_bnd_mcs_solve</a> : OptGlobal.mcs_options -&gt; OptGlobal.box_problem -&gt; OptGlobal.solution
  val <a href="#val-h02bk">h02bk</a> : OptMilp.options -&gt; OptMilp.problem -&gt; OptMilp.solution
  val <a href="#val-nag_mip_ilp_sparse">nag_mip_ilp_sparse</a> : OptMilp.options -&gt; OptMilp.problem -&gt; OptMilp.solution
  val <a href="#val-g01aa">g01aa</a> : real vector -&gt; Stats.summary
  val <a href="#val-nag_summary_stats_1var">nag_summary_stats_1var</a> : real vector -&gt; Stats.summary
  val <a href="#val-g01ea">g01ea</a> : real -&gt; real
  val <a href="#val-nag_prob_normal">nag_prob_normal</a> : real -&gt; real
  val <a href="#val-g02aa">g02aa</a> : {<a href="#fld-g02aa.limits">limits</a> : StatsLimits.t, <a href="#fld-g02aa.matrix">matrix</a> : Tensor.f64, <a href="#fld-g02aa.tol">tol</a> : real, <a href="#fld-g02aa.maxiter">maxIter</a> : int} -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-nag_correg_corrmat_nearest">nag_correg_corrmat_nearest</a> : {<a href="#fld-nag_correg_corrmat_nearest.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_correg_corrmat_nearest.matrix">matrix</a> : Tensor.f64, <a href="#fld-nag_correg_corrmat_nearest.tol">tol</a> : real, <a href="#fld-nag_correg_corrmat_nearest.maxiter">maxIter</a> : int} -&gt; StatsMultivar.nearest_corr_result
  val <a href="#val-g03aa">g03aa</a> : {<a href="#fld-g03aa.limits">limits</a> : StatsLimits.t, <a href="#fld-g03aa.data">data</a> : Tensor.f64, <a href="#fld-g03aa.ncomponents">nComponents</a> : int option, <a href="#fld-g03aa.standardize">standardize</a> : bool} -&gt; StatsMultivar.pca_result
  val <a href="#val-nag_mv_prin_comp">nag_mv_prin_comp</a> : {<a href="#fld-nag_mv_prin_comp.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_mv_prin_comp.data">data</a> : Tensor.f64, <a href="#fld-nag_mv_prin_comp.ncomponents">nComponents</a> : int option, <a href="#fld-nag_mv_prin_comp.standardize">standardize</a> : bool} -&gt; StatsMultivar.pca_result
  val <a href="#val-g05kf">g05kf</a> : RandomEngine.engine * Word64.word -&gt; G05.rng_state
  val <a href="#val-nag_rand_init_repeat">nag_rand_init_repeat</a> : RandomEngine.engine * Word64.word -&gt; G05.rng_state
  val <a href="#val-g13na">g13na</a> : {
    <a href="#fld-g13na.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g13na.cost">cost</a> : Changepoint.cost_model,
    <a href="#fld-g13na.penalty">penalty</a> : Changepoint.penalty,
    <a href="#fld-g13na.minseglen">minSegLen</a> : int
  } -&gt; RealVector.vector -&gt; Changepoint.changepoint_result
  val <a href="#val-nag_tsa_cp_pelt">nag_tsa_cp_pelt</a> : {
    <a href="#fld-nag_tsa_cp_pelt.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_tsa_cp_pelt.cost">cost</a> : Changepoint.cost_model,
    <a href="#fld-nag_tsa_cp_pelt.penalty">penalty</a> : Changepoint.penalty,
    <a href="#fld-nag_tsa_cp_pelt.minseglen">minSegLen</a> : int
  } -&gt; RealVector.vector -&gt; Changepoint.changepoint_result
  val <a href="#val-g22ya">g22ya</a> : {
    <a href="#fld-g22ya.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g22ya.vars">vars</a> : StatsFormula.var_spec vector,
    <a href="#fld-g22ya.formula">formula</a> : string
  } -&gt; G22.formula_handle
  val <a href="#val-nag_lm_formula_init">nag_lm_formula_init</a> : {
    <a href="#fld-nag_lm_formula_init.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_lm_formula_init.vars">vars</a> : StatsFormula.var_spec vector,
    <a href="#fld-nag_lm_formula_init.formula">formula</a> : string
  } -&gt; G22.formula_handle
  val <a href="#val-s30aa">s30aa</a> : {
    <a href="#fld-s30aa.kind">kind</a> : S30.call_put,
    <a href="#fld-s30aa.spot">spot</a> : real,
    <a href="#fld-s30aa.strike">strike</a> : real,
    <a href="#fld-s30aa.rate">rate</a> : real,
    <a href="#fld-s30aa.divyield">divYield</a> : real,
    <a href="#fld-s30aa.vol">vol</a> : real,
    <a href="#fld-s30aa.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-nag_opt_bsm_price">nag_opt_bsm_price</a> : {
    <a href="#fld-nag_opt_bsm_price.kind">kind</a> : S30.call_put,
    <a href="#fld-nag_opt_bsm_price.spot">spot</a> : real,
    <a href="#fld-nag_opt_bsm_price.strike">strike</a> : real,
    <a href="#fld-nag_opt_bsm_price.rate">rate</a> : real,
    <a href="#fld-nag_opt_bsm_price.divyield">divYield</a> : real,
    <a href="#fld-nag_opt_bsm_price.vol">vol</a> : real,
    <a href="#fld-nag_opt_bsm_price.expiry">expiry</a> : real
  } -&gt; real
  val <a href="#val-s30ab">s30ab</a> : {
    <a href="#fld-s30ab.kind">kind</a> : S30.call_put,
    <a href="#fld-s30ab.spot">spot</a> : real,
    <a href="#fld-s30ab.strike">strike</a> : real,
    <a href="#fld-s30ab.rate">rate</a> : real,
    <a href="#fld-s30ab.divyield">divYield</a> : real,
    <a href="#fld-s30ab.vol">vol</a> : real,
    <a href="#fld-s30ab.expiry">expiry</a> : real
  } -&gt; S30.greeks
  val <a href="#val-nag_opt_bsm_greeks">nag_opt_bsm_greeks</a> : {
    <a href="#fld-nag_opt_bsm_greeks.kind">kind</a> : S30.call_put,
    <a href="#fld-nag_opt_bsm_greeks.spot">spot</a> : real,
    <a href="#fld-nag_opt_bsm_greeks.strike">strike</a> : real,
    <a href="#fld-nag_opt_bsm_greeks.rate">rate</a> : real,
    <a href="#fld-nag_opt_bsm_greeks.divyield">divYield</a> : real,
    <a href="#fld-nag_opt_bsm_greeks.vol">vol</a> : real,
    <a href="#fld-nag_opt_bsm_greeks.expiry">expiry</a> : real
  } -&gt; S30.greeks
end
</pre>

## Mark 31.1 51-chapter completeness ledger

### <a name="val-markversion"></a>`markVersion`

```sml
val markVersion : string
```

NAG Library manual release string (`"Mark 31.1"`).

### <a name="type-chapter_status"></a>`chapter_status`

```sml
datatype chapter_status =
    InScopeMath
  | MappedExisting
  | ExcludedPlatform
```

Mechanical disposition of a NAG Mark 31.1 chapter in Rune.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inscopemath"></a>`InScopeMath` |  | Active mathematical or statistical chapter implemented in Layer 1 and exposed via a NAG slice. |
| <a name="con-mappedexisting"></a>`MappedExisting` |  | Utility chapter mapped onto existing Rune libraries ([`M01`](#str-m01) and [`X05`](#str-x05)). |
| <a name="con-excludedplatform"></a>`ExcludedPlatform` |  | Non-math platform, license, Fortran I/O, OpenMP, or hardware-flag chapter (`A00`, `P01`, `X04`, `X06`, `X07`). |

### <a name="type-chapter_info"></a>`chapter_info`

```sml
type chapter_info = {
  chapter : string,
  title : string,
  status : chapter_status,
  slice : string,
  moduleName : string,
  nativeLibs : string list,
  note : string
}
```

Ledger record accounting for one canonical NAG Mark 31.1 chapter.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chapter_info.chapter"></a>`chapter` | `string` | Canonical NAG chapter code (for example `"A02"`, `"F07"`, `"H"`, `"S"`). |
| <a name="fld-chapter_info.title"></a>`title` | `string` | Official NAG Mark 31.1 chapter title. |
| <a name="fld-chapter_info.status"></a>`status` | `chapter_status` | Coverage status ([`InScopeMath`](#con-inscopemath), [`MappedExisting`](#con-mappedexisting), or [`ExcludedPlatform`](#con-excludedplatform)). |
| <a name="fld-chapter_info.slice"></a>`slice` | `string` | Owning `compat/nag/*` library slice path(s), or `""` when excluded. |
| <a name="fld-chapter_info.modulename"></a>`moduleName` | `string` | Public chapter facade module name(s), or `""` when excluded. |
| <a name="fld-chapter_info.nativelibs"></a>`nativeLibs` | `string list` | Backing Layer 1 Rune library names, or `[]` when excluded. |
| <a name="fld-chapter_info.note"></a>`note` | `string` | Scope summary or exclusion rationale. |

### <a name="val-chapters"></a>`chapters`

```sml
val chapters : chapter_info list
```

All 51 NAG Mark 31.1 FL chapters (50 CL chapters; `P01` is FL-only) in canonical order.

### <a name="val-chapterinfo"></a>`chapterInfo`

```sml
val chapterInfo : string -> chapter_info option
```

`chapterInfo code` looks up a Mark 31.1 chapter case-insensitively.

Sub-chapter codes under Chapter [`S`](#str-s) (`"S01"`\-`"S22"` and `"S30"`) resolve
to the canonical `"S"` chapter record. Returns `NONE` for unknown codes.

### <a name="val-inscopechapters"></a>`inScopeChapters`

```sml
val inScopeChapters : chapter_info list
```

The 44 active mathematical and statistical chapters (`status = InScopeMath`).

### <a name="val-mappedexistingchapters"></a>`mappedExistingChapters`

```sml
val mappedExistingChapters : chapter_info list
```

The 2 utility chapters mapped to existing Rune libraries ([`M01`](#str-m01) and [`X05`](#str-x05)).

### <a name="val-excludedplatformchapters"></a>`excludedPlatformChapters`

```sml
val excludedPlatformChapters : chapter_info list
```

The 5 excluded platform/non-math chapters (`A00`, `P01`, `X04`, `X06`, `X07`).

## Chapter sub-structures (all 10 slices, 48 modules)

### <a name="str-a02"></a>`A02`

```sml
structure A02 : NAG_A02
```

Chapter [`A02`](#str-a02) complex arithmetic ([`NagA02`](../../nag-base/str/NagA02.md) in `compat/nag/base`).

### <a name="str-c02"></a>`C02`

```sml
structure C02 : NAG_C02
```

Chapter [`C02`](#str-c02) polynomial roots ([`NagC02`](../../nag-core/str/NagC02.md) in `compat/nag/core`).

### <a name="str-c05"></a>`C05`

```sml
structure C05 : NAG_C05
```

Chapter [`C05`](#str-c05) transcendental roots and nonlinear systems ([`NagC05`](../../nag-core/str/NagC05.md) in `compat/nag/core`).

### <a name="str-c06series"></a>`C06Series`

```sml
structure C06Series : NAG_C06_SERIES
```

Chapter [`C06`](#str-c06) series acceleration and inverse Laplace ([`NagC06Series`](../../nag-core/str/NagC06Series.md) in `compat/nag/core`).

### <a name="str-c06"></a>`C06`

```sml
structure C06 : NAG_C06
```

Chapter [`C06`](#str-c06) FFT, DCT/DST, and Fast Gauss Transform ([`NagC06`](../../nag-sparsefft/str/NagC06.md) in `compat/nag/sparsefft`).

### <a name="str-c09"></a>`C09`

```sml
structure C09 : NAG_C09
```

Chapter [`C09`](#str-c09) 1D/2D/3D wavelet transforms ([`NagC09`](../../nag-sparsefft/str/NagC09.md) in `compat/nag/sparsefft`).

### <a name="str-d01"></a>`D01`

```sml
structure D01 : NAG_D01
```

Chapter [`D01`](#str-d01) 1D and multidimensional quadrature ([`NagD01`](../../nag-core/str/NagD01.md) in `compat/nag/core`).

### <a name="str-d02"></a>`D02`

```sml
structure D02 : NAG_D02
```

Chapter [`D02`](#str-d02) ODE IVP, DAE, BVP, and Sturm-Liouville ([`NagD02`](../../nag-diffeq/str/NagD02.md) in `compat/nag/diffeq`).

### <a name="str-d03"></a>`D03`

```sml
structure D03 : NAG_D03
```

Chapter [`D03`](#str-d03) parabolic, hyperbolic, elliptic, and FEM PDEs ([`NagD03`](../../nag-pde/str/NagD03.md) in `compat/nag/pde`).

### <a name="str-d04"></a>`D04`

```sml
structure D04 : NAG_D04
```

Chapter [`D04`](#str-d04) numerical differentiation ([`NagD04`](../../nag-core/str/NagD04.md) in `compat/nag/core`).

### <a name="str-d05"></a>`D05`

```sml
structure D05 : NAG_D05
```

Chapter [`D05`](#str-d05) Fredholm, Volterra, and Abel integral equations ([`NagD05`](../../nag-diffeq/str/NagD05.md) in `compat/nag/diffeq`).

### <a name="str-d06"></a>`D06`

```sml
structure D06 : NAG_D06
```

Chapter [`D06`](#str-d06) 2D boundary discretization and quality meshing ([`NagD06`](../../nag-pde/str/NagD06.md) in `compat/nag/pde`).

### <a name="str-e01"></a>`E01`

```sml
structure E01 : NAG_E01
```

Chapter [`E01`](#str-e01) 1D, gridded, and scattered interpolation ([`NagE01`](../../nag-interp/str/NagE01.md) in `compat/nag/interp`).

### <a name="str-e02"></a>`E02`

```sml
structure E02 : NAG_E02
```

Chapter [`E02`](#str-e02) B-spline, Chebyshev, minimax, and rational fitting ([`NagE02`](../../nag-interp/str/NagE02.md) in `compat/nag/interp`).

### <a name="str-e04"></a>`E04`

```sml
structure E04 : NAG_E04
```

Chapter [`E04`](#str-e04) NOMS handle-based and direct local optimization ([`NagE04`](../../nag-opt/str/NagE04.md) in `compat/nag/opt`).

### <a name="str-e05"></a>`E05`

```sml
structure E05 : NAG_E05
```

Chapter [`E05`](#str-e05) global optimization ([`NagE05`](../../nag-opt/str/NagE05.md) in `compat/nag/opt`).

### <a name="str-f01"></a>`F01`

```sml
structure F01 : NAG_F01
```

Chapter [`F01`](#str-f01) matrix operations, matrix functions, and Riccati ([`NagF01`](../../nag-linalg/str/NagF01.md) in `compat/nag/linalg`).

### <a name="str-f02"></a>`F02`

```sml
structure F02 : NAG_F02
```

Chapter [`F02`](#str-f02) dense eigenvalues, eigenvectors, and QEP/PEP ([`NagF02`](../../nag-linalg/str/NagF02.md) in `compat/nag/linalg`).

### <a name="str-f03"></a>`F03`

```sml
structure F03 : NAG_F03
```

Chapter [`F03`](#str-f03) general, SPD, and banded determinants ([`NagF03`](../../nag-linalg/str/NagF03.md) in `compat/nag/linalg`).

### <a name="str-f04"></a>`F04`

```sml
structure F04 : NAG_F04
```

Chapter [`F04`](#str-f04) simultaneous linear equations and Toeplitz ([`NagF04`](../../nag-linalg/str/NagF04.md) in `compat/nag/linalg`).

### <a name="str-f05"></a>`F05`

```sml
structure F05 : NAG_F05
```

Chapter [`F05`](#str-f05) matrix orthogonalization ([`NagF05`](../../nag-linalg/str/NagF05.md) in `compat/nag/linalg`).

### <a name="str-f06"></a>`F06`

```sml
structure F06 : NAG_F06
```

Chapter [`F06`](#str-f06) BLAS linear algebra support ([`NagF06`](../../nag-linalg/str/NagF06.md) in `compat/nag/linalg`).

### <a name="str-f07"></a>`F07`

```sml
structure F07 : NAG_F07
```

Chapter [`F07`](#str-f07) LAPACK linear equations ([`NagF07`](../../nag-linalg/str/NagF07.md) in `compat/nag/linalg`).

### <a name="str-f08"></a>`F08`

```sml
structure F08 : NAG_F08
```

Chapter [`F08`](#str-f08) LAPACK least squares and eigenvalues ([`NagF08`](../../nag-linalg/str/NagF08.md) in `compat/nag/linalg`).

### <a name="str-f10"></a>`F10`

```sml
structure F10 : NAG_F10
```

Chapter [`F10`](#str-f10) randomized numerical linear algebra ([`NagF10`](../../nag-linalg/str/NagF10.md) in `compat/nag/linalg`).

### <a name="str-f11"></a>`F11`

```sml
structure F11 : NAG_F11
```

Chapter [`F11`](#str-f11) large-scale sparse linear systems ([`NagF11`](../../nag-sparsefft/str/NagF11.md) in `compat/nag/sparsefft`).

### <a name="str-f12"></a>`F12`

```sml
structure F12 : NAG_F12
```

Chapter [`F12`](#str-f12) large-scale sparse eigenproblems and FEAST ([`NagF12`](../../nag-sparsefft/str/NagF12.md) in `compat/nag/sparsefft`).

### <a name="str-f16"></a>`F16`

```sml
structure F16 : NAG_F16
```

Chapter [`F16`](#str-f16) extended-precision BLAS, norms, and integer vectors ([`NagF16`](../../nag-linalg/str/NagF16.md) in `compat/nag/linalg`).

### <a name="str-g01"></a>`G01`

```sml
structure G01 : NAG_G01
```

Chapter [`G01`](#str-g01) descriptive statistics and probability distributions ([`NagG01`](../../nag-stats/str/NagG01.md) in `compat/nag/stats`).

### <a name="str-g02"></a>`G02`

```sml
structure G02 : NAG_G02
```

Chapter [`G02`](#str-g02) correlation, nearest correlation, and regression ([`NagG02`](../../nag-stats/str/NagG02.md) in `compat/nag/stats`).

### <a name="str-g03"></a>`G03`

```sml
structure G03 : NAG_G03
```

Chapter [`G03`](#str-g03) multivariate methods ([`NagG03`](../../nag-stats/str/NagG03.md) in `compat/nag/stats`).

### <a name="str-g04"></a>`G04`

```sml
structure G04 : NAG_G04
```

Chapter [`G04`](#str-g04) analysis of variance and design of experiments ([`NagG04`](../../nag-stats/str/NagG04.md) in `compat/nag/stats`).

### <a name="str-g05"></a>`G05`

```sml
structure G05 : NAG_G05
```

Chapter [`G05`](#str-g05) random number generators, QMC, and stochastic processes ([`NagG05`](../../nag-stats/str/NagG05.md) in `compat/nag/stats`).

### <a name="str-g07"></a>`G07`

```sml
structure G07 : NAG_G07
```

Chapter [`G07`](#str-g07) univariate estimation and robust statistics ([`NagG07`](../../nag-stats/str/NagG07.md) in `compat/nag/stats`).

### <a name="str-g08"></a>`G08`

```sml
structure G08 : NAG_G08
```

Chapter [`G08`](#str-g08) nonparametric hypothesis tests ([`NagG08`](../../nag-stats/str/NagG08.md) in `compat/nag/stats`).

### <a name="str-g10"></a>`G10`

```sml
structure G10 : NAG_G10
```

Chapter [`G10`](#str-g10) statistical smoothing splines, KDE, and isotonic regression ([`NagG10`](../../nag-stats/str/NagG10.md) in `compat/nag/stats`).

### <a name="str-g11"></a>`G11`

```sml
structure G11 : NAG_G11
```

Chapter [`G11`](#str-g11) contingency tables and log-linear/probit models ([`NagG11`](../../nag-stats/str/NagG11.md) in `compat/nag/stats`).

### <a name="str-g12"></a>`G12`

```sml
structure G12 : NAG_G12
```

Chapter [`G12`](#str-g12) survival analysis and life tables ([`NagG12`](../../nag-stats/str/NagG12.md) in `compat/nag/stats`).

### <a name="str-g13"></a>`G13`

```sml
structure G13 : NAG_G13
```

Chapter [`G13`](#str-g13) time series, state space, GARCH, and changepoints ([`NagG13`](../../nag-stats/str/NagG13.md) in `compat/nag/stats`).

### <a name="str-g22"></a>`G22`

```sml
structure G22 : NAG_G22
```

Chapter [`G22`](#str-g22) linear model formula specification ([`NagG22`](../../nag-stats/str/NagG22.md) in `compat/nag/stats`).

### <a name="str-h"></a>`H`

```sml
structure H : NAG_H
```

Chapter [`H`](#str-h) operations research: MILP, MINLP, transport, TSP, subsets ([`NagH`](../../nag-opt/str/NagH.md) in `compat/nag/opt`).

### <a name="str-m01"></a>`M01`

```sml
structure M01 : NAG_M01
```

Chapter [`M01`](#str-m01) sorting, ranking, and searching ([`NagM01`](../../nag-base/str/NagM01.md) in `compat/nag/base`).

### <a name="str-s"></a>`S`

```sml
structure S : NAG_S
```

Chapter [`S`](#str-s) (`S01`\-`S22`) approximations of special functions ([`NagS`](../../nag-core/str/NagS.md) in `compat/nag/core`).

### <a name="str-s30"></a>`S30`

```sml
structure S30 : NAG_S30
```

Chapter [`S30`](#str-s30) financial option pricing, Greeks, and implied volatility ([`NagS30`](../../nag-finance/str/NagS30.md) in `compat/nag/finance`).

### <a name="str-x01"></a>`X01`

```sml
structure X01 : NAG_X01
```

Chapter [`X01`](#str-x01) mathematical constants ([`NagX01`](../../nag-base/str/NagX01.md) in `compat/nag/base`).

### <a name="str-x02"></a>`X02`

```sml
structure X02 : NAG_X02
```

Chapter [`X02`](#str-x02) IEEE-754 machine constants ([`NagX02`](../../nag-base/str/NagX02.md) in `compat/nag/base`).

### <a name="str-x03"></a>`X03`

```sml
structure X03 : NAG_X03
```

Chapter [`X03`](#str-x03) extended-precision inner products ([`NagX03`](../../nag-base/str/NagX03.md) in `compat/nag/base`).

### <a name="str-x05"></a>`X05`

```sml
structure X05 : NAG_X05
```

Chapter [`X05`](#str-x05) date and time utilities ([`NagX05`](../../nag-base/str/NagX05.md) in `compat/nag/base`).

## Flagship aliases: base utilities (\`compat/nag/base\`)

### <a name="val-x01aa"></a>`x01aa`

```sml
val x01aa : real
```

Ratio of a circle's circumference to its diameter ([`NagX01.x01aa`](../../nag-base/sig/NAG_X01.md#val-x01aa)).

**Equivalents** NAG [`x01aa`](#val-x01aa) ([`nag_pi`](#val-nag_pi)).

### <a name="val-nag_pi"></a>`nag_pi`

```sml
val nag_pi : real
```

Ratio of a circle's circumference to its diameter ([`x01aa`](#val-x01aa)).

### <a name="val-x01ab"></a>`x01ab`

```sml
val x01ab : real
```

Euler-Mascheroni constant `gamma` ([`NagX01.x01ab`](../../nag-base/sig/NAG_X01.md#val-x01ab)).

**Equivalents** NAG [`x01ab`](#val-x01ab) ([`nag_euler`](#val-nag_euler)).

### <a name="val-nag_euler"></a>`nag_euler`

```sml
val nag_euler : real
```

Euler-Mascheroni constant `gamma` ([`x01ab`](#val-x01ab)).

### <a name="val-x02aj"></a>`x02aj`

```sml
val x02aj : real
```

Unit roundoff `2^-53` ([`NagX02.x02aj`](../../nag-base/sig/NAG_X02.md#val-x02aj)).

**Equivalents** NAG [`x02aj`](#val-x02aj) ([`nag_machine_precision`](#val-nag_machine_precision)).

### <a name="val-nag_machine_precision"></a>`nag_machine_precision`

```sml
val nag_machine_precision : real
```

Unit roundoff `2^-53` ([`x02aj`](#val-x02aj)).

### <a name="val-x03aa"></a>`x03aa`

```sml
val x03aa : RealVector.vector * RealVector.vector -> real
```

`x03aa (x, y)` computes the compensated extended-precision real inner product ([`NagX03.x03aa`](../../nag-base/sig/NAG_X03.md#val-x03aa)).

**Equivalents** NAG [`x03aa`](#val-x03aa) ([`nag_real_inner_prod`](#val-nag_real_inner_prod)).

### <a name="val-nag_real_inner_prod"></a>`nag_real_inner_prod`

```sml
val nag_real_inner_prod : RealVector.vector * RealVector.vector -> real
```

`nag_real_inner_prod (x, y)` computes the compensated real inner product ([`x03aa`](#val-x03aa)).

### <a name="val-a02aa"></a>`a02aa`

```sml
val a02aa : A02.complex -> A02.complex
```

`a02aa z` computes the principal complex square root ([`NagA02.a02aa`](../../nag-base/sig/NAG_A02.md#val-a02aa)).

**Equivalents** NAG [`a02aa`](#val-a02aa) ([`nag_complex_sqrt`](#val-nag_complex_sqrt)).

### <a name="val-nag_complex_sqrt"></a>`nag_complex_sqrt`

```sml
val nag_complex_sqrt : A02.complex -> A02.complex
```

`nag_complex_sqrt z` computes the principal complex square root ([`a02aa`](#val-a02aa)).

### <a name="val-a02ab"></a>`a02ab`

```sml
val a02ab : A02.complex -> real
```

`a02ab z` computes the overflow-safe complex modulus `|z|` ([`NagA02.a02ab`](../../nag-base/sig/NAG_A02.md#val-a02ab)).

**Equivalents** NAG [`a02ab`](#val-a02ab) ([`nag_complex_abs`](#val-nag_complex_abs)).

### <a name="val-nag_complex_abs"></a>`nag_complex_abs`

```sml
val nag_complex_abs : A02.complex -> real
```

`nag_complex_abs z` computes the overflow-safe complex modulus `|z|` ([`a02ab`](#val-a02ab)).

### <a name="val-m01ca"></a>`m01ca`

```sml
val m01ca : M01.sort_order -> real vector -> real vector
```

`m01ca ord v` returns a sorted copy of real vector `v` in order `ord` ([`NagM01.m01ca`](../../nag-base/sig/NAG_M01.md#val-m01ca)).

**Equivalents** NAG [`m01ca`](#val-m01ca) ([`nag_real_sort`](#val-nag_real_sort)).

### <a name="val-nag_real_sort"></a>`nag_real_sort`

```sml
val nag_real_sort : M01.sort_order -> real vector -> real vector
```

`nag_real_sort ord v` returns a sorted copy of real vector `v` ([`m01ca`](#val-m01ca)).

### <a name="val-x05aa"></a>`x05aa`

```sml
val x05aa : unit -> X05.date_time
```

`x05aa ()` returns the current UTC calendar date and time ([`NagX05.x05aa`](../../nag-base/sig/NAG_X05.md#val-x05aa)).

**Equivalents** NAG [`x05aa`](#val-x05aa) ([`nag_date_time`](#val-nag_date_time)).

### <a name="val-nag_date_time"></a>`nag_date_time`

```sml
val nag_date_time : unit -> X05.date_time
```

`nag_date_time ()` returns the current UTC calendar date and time ([`x05aa`](#val-x05aa)).

## Flagship aliases: special functions, roots, series, diff &amp; quadrature (\`compat/nag/core\`)

### <a name="val-c02af"></a>`c02af`

```sml
val c02af : C02.complex vector -> C02.complex vector
```

`c02af coeffs` computes all roots of a complex polynomial in descending-degree order ([`NagC02.c02af`](../../nag-core/sig/NAG_C02.md#val-c02af)).

**Equivalents** NAG [`c02af`](#val-c02af) ([`nag_zeros_poly_complex`](#val-nag_zeros_poly_complex)).

### <a name="val-nag_zeros_poly_complex"></a>`nag_zeros_poly_complex`

```sml
val nag_zeros_poly_complex : C02.complex vector -> C02.complex vector
```

`nag_zeros_poly_complex coeffs` computes all roots of a complex polynomial ([`c02af`](#val-c02af)).

### <a name="val-c02ag"></a>`c02ag`

```sml
val c02ag : RealVector.vector -> C02.complex vector
```

`c02ag coeffs` computes all complex roots of a real polynomial ([`NagC02.c02ag`](../../nag-core/sig/NAG_C02.md#val-c02ag)).

**Equivalents** NAG [`c02ag`](#val-c02ag) ([`nag_zeros_poly_real`](#val-nag_zeros_poly_real)).

### <a name="val-nag_zeros_poly_real"></a>`nag_zeros_poly_real`

```sml
val nag_zeros_poly_real : RealVector.vector -> C02.complex vector
```

`nag_zeros_poly_real coeffs` computes all complex roots of a real polynomial ([`c02ag`](#val-c02ag)).

### <a name="val-c05ay"></a>`c05ay`

```sml
val c05ay : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> C05.root_result
```

`c05ay spec` locates a simple root of a continuous 1D function on `[a, b]` ([`NagC05.c05ay`](../../nag-core/sig/NAG_C05.md#val-c05ay)).

**Equivalents** NAG [`c05ay`](#val-c05ay) ([`nag_zero_cont_func_bd_1`](#val-nag_zero_cont_func_bd_1)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c05ay.f"></a>`f` | `real -> real` |  |
| <a name="fld-c05ay.a"></a>`a` | `real` |  |
| <a name="fld-c05ay.b"></a>`b` | `real` |  |
| <a name="fld-c05ay.tol"></a>`tol` | `real` |  |
| <a name="fld-c05ay.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_zero_cont_func_bd_1"></a>`nag_zero_cont_func_bd_1`

```sml
val nag_zero_cont_func_bd_1 : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> C05.root_result
```

`nag_zero_cont_func_bd_1 spec` locates a bracketed 1D root ([`c05ay`](#val-c05ay)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_zero_cont_func_bd_1.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.a"></a>`a` | `real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.b"></a>`b` | `real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_zero_cont_func_bd_1.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-c06ba"></a>`c06ba`

```sml
val c06ba : RealVector.vector -> C06Series.accel_result
```

`c06ba terms` accelerates convergence of a real series via Levin's u-transform ([`NagC06Series.c06ba`](../../nag-core/sig/NAG_C06_SERIES.md#val-c06ba)).

**Equivalents** NAG [`c06ba`](#val-c06ba) ([`nag_sum_accelerate_levin`](#val-nag_sum_accelerate_levin)).

### <a name="val-nag_sum_accelerate_levin"></a>`nag_sum_accelerate_levin`

```sml
val nag_sum_accelerate_levin : RealVector.vector -> C06Series.accel_result
```

`nag_sum_accelerate_levin terms` accelerates a real series ([`c06ba`](#val-c06ba)).

### <a name="val-d01aj"></a>`d01aj`

```sml
val d01aj : D01.quad_opts -> (real -> real) * real * real -> D01.quad_result
```

`d01aj opts (f, a, b)` evaluates a finite-interval 1D integral via adaptive QAGS ([`NagD01.d01aj`](../../nag-core/sig/NAG_D01.md#val-d01aj)).

**Equivalents** NAG [`d01aj`](#val-d01aj) ([`nag_quad_1d_fin_gen`](#val-nag_quad_1d_fin_gen)).

### <a name="val-nag_quad_1d_fin_gen"></a>`nag_quad_1d_fin_gen`

```sml
val nag_quad_1d_fin_gen : D01.quad_opts -> (real -> real) * real * real -> D01.quad_result
```

`nag_quad_1d_fin_gen opts (f, a, b)` evaluates a finite 1D integral ([`d01aj`](#val-d01aj)).

### <a name="val-d04aa"></a>`d04aa`

```sml
val d04aa : {
  f : real -> real,
  x : real,
  maxOrder : int,
  step : real
} -> D04.deriv_result
```

`d04aa spec` estimates derivatives of a smooth 1D function via Neville extrapolation ([`NagD04.d04aa`](../../nag-core/sig/NAG_D04.md#val-d04aa)).

**Equivalents** NAG [`d04aa`](#val-d04aa) ([`nag_numdiff_1d_high_order`](#val-nag_numdiff_1d_high_order)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d04aa.f"></a>`f` | `real -> real` |  |
| <a name="fld-d04aa.x"></a>`x` | `real` |  |
| <a name="fld-d04aa.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-d04aa.step"></a>`step` | `real` |  |

### <a name="val-nag_numdiff_1d_high_order"></a>`nag_numdiff_1d_high_order`

```sml
val nag_numdiff_1d_high_order : {
  f : real -> real,
  x : real,
  maxOrder : int,
  step : real
} -> D04.deriv_result
```

`nag_numdiff_1d_high_order spec` estimates high-order 1D derivatives ([`d04aa`](#val-d04aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_1d_high_order.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_numdiff_1d_high_order.x"></a>`x` | `real` |  |
| <a name="fld-nag_numdiff_1d_high_order.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-nag_numdiff_1d_high_order.step"></a>`step` | `real` |  |

### <a name="val-s15ae"></a>`s15ae`

```sml
val s15ae : real -> real
```

`s15ae x` computes the error function `erf(x)` ([`NagS.s15ae`](../../nag-core/sig/NAG_S.md#val-s15ae)).

**Equivalents** NAG [`s15ae`](#val-s15ae) ([`nag_specfun_erf`](#val-nag_specfun_erf)).

### <a name="val-nag_specfun_erf"></a>`nag_specfun_erf`

```sml
val nag_specfun_erf : real -> real
```

`nag_specfun_erf x` computes the error function `erf(x)` ([`s15ae`](#val-s15ae)).

### <a name="val-s17ae"></a>`s17ae`

```sml
val s17ae : real -> real
```

`s17ae x` computes the Bessel function of the first kind `J_0(x)` ([`NagS.s17ae`](../../nag-core/sig/NAG_S.md#val-s17ae)).

**Equivalents** NAG [`s17ae`](#val-s17ae) ([`nag_specfun_bessel_j0`](#val-nag_specfun_bessel_j0)).

### <a name="val-nag_specfun_bessel_j0"></a>`nag_specfun_bessel_j0`

```sml
val nag_specfun_bessel_j0 : real -> real
```

`nag_specfun_bessel_j0 x` computes `J_0(x)` ([`s17ae`](#val-s17ae)).

## Flagship aliases: dense linear algebra &amp; RNLA (\`compat/nag/linalg\`)

### <a name="val-f01ec"></a>`f01ec`

```sml
val f01ec : Tensor.f64 -> Tensor.f64
```

`f01ec a` computes the matrix exponential `exp(A)` of real square matrix `a` ([`NagF01.f01ec`](../../nag-linalg/sig/NAG_F01.md#val-f01ec)).

**Equivalents** NAG [`f01ec`](#val-f01ec) ([`nag_real_mat_exp`](#val-nag_real_mat_exp)).

### <a name="val-nag_real_mat_exp"></a>`nag_real_mat_exp`

```sml
val nag_real_mat_exp : Tensor.f64 -> Tensor.f64
```

`nag_real_mat_exp a` computes `exp(A)` ([`f01ec`](#val-f01ec)).

### <a name="val-f02fa"></a>`f02fa`

```sml
val f02fa : {uplo : F02.uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}
```

`f02fa {uplo} a` computes all eigenvalues and eigenvectors of real symmetric `a` ([`NagF02.f02fa`](../../nag-linalg/sig/NAG_F02.md#val-f02fa)).

**Equivalents** NAG [`f02fa`](#val-f02fa) ([`nag_real_symm_all_eigenvalues`](#val-nag_real_symm_all_eigenvalues)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02fa.uplo"></a>`uplo` | `F02.uplo` |  |

### <a name="val-nag_real_symm_all_eigenvalues"></a>`nag_real_symm_all_eigenvalues`

```sml
val nag_real_symm_all_eigenvalues : {uplo : F02.uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}
```

`nag_real_symm_all_eigenvalues {uplo} a` computes symmetric eigendecomposition ([`f02fa`](#val-f02fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_symm_all_eigenvalues.uplo"></a>`uplo` | `F02.uplo` |  |

### <a name="val-f03ba"></a>`f03ba`

```sml
val f03ba : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}
```

`f03ba a` computes overflow-safe `{sign, logabsdet}` of square matrix `a` ([`NagF03.f03ba`](../../nag-linalg/sig/NAG_F03.md#val-f03ba)).

**Equivalents** NAG [`f03ba`](#val-f03ba) ([`nag_real_gen_slogdet`](#val-nag_real_gen_slogdet)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f03ba.sign"></a>`sign` | `'a Tensor.t` |  |
| <a name="fld-f03ba.logabsdet"></a>`logabsdet` | `Tensor.f64` |  |

### <a name="val-nag_real_gen_slogdet"></a>`nag_real_gen_slogdet`

```sml
val nag_real_gen_slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}
```

`nag_real_gen_slogdet a` computes `{sign, logabsdet}` of `a` ([`f03ba`](#val-f03ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_gen_slogdet.sign"></a>`sign` | `'a Tensor.t` |  |
| <a name="fld-nag_real_gen_slogdet.logabsdet"></a>`logabsdet` | `Tensor.f64` |  |

### <a name="val-f04ba"></a>`f04ba`

```sml
val f04ba : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f04ba (a, b)` solves linear system `A X = B` via partial-pivoted LU ([`NagF04.f04ba`](../../nag-linalg/sig/NAG_F04.md#val-f04ba)).

**Equivalents** NAG [`f04ba`](#val-f04ba) ([`nag_real_lin_eqn`](#val-nag_real_lin_eqn)).

### <a name="val-nag_real_lin_eqn"></a>`nag_real_lin_eqn`

```sml
val nag_real_lin_eqn : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_real_lin_eqn (a, b)` solves `A X = B` ([`f04ba`](#val-f04ba)).

### <a name="val-f07ad"></a>`f07ad`

```sml
val f07ad : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}
```

`f07ad a` computes the partial-pivoted LU factorization `P A = L U` ([`NagF07.f07ad`](../../nag-linalg/sig/NAG_F07.md#val-f07ad)).

**Equivalents** NAG [`f07ad`](#val-f07ad) ([`nag_dgetrf`](#val-nag_dgetrf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07ad.p"></a>`p` | `Tensor.i64` |  |
| <a name="fld-f07ad.l"></a>`l` | `'a Tensor.t` |  |
| <a name="fld-f07ad.u"></a>`u` | `'a Tensor.t` |  |

### <a name="val-nag_dgetrf"></a>`nag_dgetrf`

```sml
val nag_dgetrf : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}
```

`nag_dgetrf a` computes LU factorization `P A = L U` ([`f07ad`](#val-f07ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgetrf.p"></a>`p` | `Tensor.i64` |  |
| <a name="fld-nag_dgetrf.l"></a>`l` | `'a Tensor.t` |  |
| <a name="fld-nag_dgetrf.u"></a>`u` | `'a Tensor.t` |  |

### <a name="val-f08fa"></a>`f08fa`

```sml
val f08fa : {uplo : F08.uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`f08fa {uplo} a` computes all eigenvalues and eigenvectors of symmetric/Hermitian `a` ([`NagF08.f08fa`](../../nag-linalg/sig/NAG_F08.md#val-f08fa)).

**Equivalents** NAG [`f08fa`](#val-f08fa) ([`nag_dsyev`](#val-nag_dsyev)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08fa.uplo"></a>`uplo` | `F08.uplo` |  |

### <a name="val-nag_dsyev"></a>`nag_dsyev`

```sml
val nag_dsyev : {uplo : F08.uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`nag_dsyev {uplo} a` computes symmetric/Hermitian eigendecomposition ([`f08fa`](#val-f08fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsyev.uplo"></a>`uplo` | `F08.uplo` |  |

### <a name="val-f10ca"></a>`f10ca`

```sml
val f10ca : {rank : int, oversample : int, powerIter : int, sketch : F10.sketch_kind} ->
            Tensor.f64 -> Random.gen ->
            {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
```

`f10ca opts a gen` computes a deterministic truncated randomized SVD of `a` ([`NagF10.f10ca`](../../nag-linalg/sig/NAG_F10.md#val-f10ca)).

**Equivalents** NAG [`f10ca`](#val-f10ca) ([`nag_rand_svd`](#val-nag_rand_svd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f10ca.rank"></a>`rank` | `int` |  |
| <a name="fld-f10ca.oversample"></a>`oversample` | `int` |  |
| <a name="fld-f10ca.poweriter"></a>`powerIter` | `int` |  |
| <a name="fld-f10ca.sketch"></a>`sketch` | `F10.sketch_kind` |  |

### <a name="val-nag_rand_svd"></a>`nag_rand_svd`

```sml
val nag_rand_svd : {rank : int, oversample : int, powerIter : int, sketch : F10.sketch_kind} ->
                   Tensor.f64 -> Random.gen ->
                   {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen
```

`nag_rand_svd opts a gen` computes truncated randomized SVD ([`f10ca`](#val-f10ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rand_svd.rank"></a>`rank` | `int` |  |
| <a name="fld-nag_rand_svd.oversample"></a>`oversample` | `int` |  |
| <a name="fld-nag_rand_svd.poweriter"></a>`powerIter` | `int` |  |
| <a name="fld-nag_rand_svd.sketch"></a>`sketch` | `F10.sketch_kind` |  |

### <a name="val-f16ea"></a>`f16ea`

```sml
val f16ea : {prec : F16.acc_prec} -> Tensor.f64 * Tensor.f64 -> real
```

`f16ea {prec} (x, y)` computes extended-precision real dot product ([`NagF16.f16ea`](../../nag-linalg/sig/NAG_F16.md#val-f16ea)).

**Equivalents** NAG [`f16ea`](#val-f16ea) ([`nag_ddot_ex`](#val-nag_ddot_ex)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f16ea.prec"></a>`prec` | `F16.acc_prec` |  |

### <a name="val-nag_ddot_ex"></a>`nag_ddot_ex`

```sml
val nag_ddot_ex : {prec : F16.acc_prec} -> Tensor.f64 * Tensor.f64 -> real
```

`nag_ddot_ex {prec} (x, y)` computes extended-precision real dot product ([`f16ea`](#val-f16ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ddot_ex.prec"></a>`prec` | `F16.acc_prec` |  |

## Flagship aliases: sparse linear algebra, FFT &amp; wavelets (\`compat/nag/sparsefft\`)

### <a name="val-c06pa"></a>`c06pa`

```sml
val c06pa : Tensor.f64 -> Tensor.c128
```

`c06pa x` computes the 1D real-to-Hermitian forward FFT ([`NagC06.c06pa`](../../nag-sparsefft/sig/NAG_C06.md#val-c06pa)).

**Equivalents** NAG [`c06pa`](#val-c06pa) ([`nag_fft_real_1d`](#val-nag_fft_real_1d)).

### <a name="val-nag_fft_real_1d"></a>`nag_fft_real_1d`

```sml
val nag_fft_real_1d : Tensor.f64 -> Tensor.c128
```

`nag_fft_real_1d x` computes the 1D real-to-Hermitian forward FFT ([`c06pa`](#val-c06pa)).

### <a name="val-c06pc"></a>`c06pc`

```sml
val c06pc : {forward : bool} -> Tensor.c128 -> Tensor.c128
```

`c06pc {forward} x` computes the 1D complex-to-complex FFT or inverse FFT ([`NagC06.c06pc`](../../nag-sparsefft/sig/NAG_C06.md#val-c06pc)).

**Equivalents** NAG [`c06pc`](#val-c06pc) ([`nag_fft_complex_1d`](#val-nag_fft_complex_1d)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06pc.forward"></a>`forward` | `bool` |  |

### <a name="val-nag_fft_complex_1d"></a>`nag_fft_complex_1d`

```sml
val nag_fft_complex_1d : {forward : bool} -> Tensor.c128 -> Tensor.c128
```

`nag_fft_complex_1d {forward} x` computes the 1D complex FFT ([`c06pc`](#val-c06pc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_fft_complex_1d.forward"></a>`forward` | `bool` |  |

### <a name="val-c09ca"></a>`c09ca`

```sml
val c09ca : {wavelet : C09.family, mode : C09.border_mode, limits : FftError.limits} ->
            Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}
```

`c09ca opts x` computes a single-level 1D discrete wavelet transform ([`NagC09.c09ca`](../../nag-sparsefft/sig/NAG_C09.md#val-c09ca)).

**Equivalents** NAG [`c09ca`](#val-c09ca) ([`nag_dwt_1d`](#val-nag_dwt_1d)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ca.wavelet"></a>`wavelet` | `C09.family` |  |
| <a name="fld-c09ca.mode"></a>`mode` | `C09.border_mode` |  |
| <a name="fld-c09ca.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_dwt_1d"></a>`nag_dwt_1d`

```sml
val nag_dwt_1d : {wavelet : C09.family, mode : C09.border_mode, limits : FftError.limits} ->
                 Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}
```

`nag_dwt_1d opts x` computes a single-level 1D DWT ([`c09ca`](#val-c09ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dwt_1d.wavelet"></a>`wavelet` | `C09.family` |  |
| <a name="fld-nag_dwt_1d.mode"></a>`mode` | `C09.border_mode` |  |
| <a name="fld-nag_dwt_1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-f11ja"></a>`f11ja`

```sml
val f11ja : F11.chol_options -> 'a SparseMat.t -> 'a F11.chol_factor
```

`f11ja opts a` computes sparse Cholesky factorization of SPD/HPD matrix `a` ([`NagF11.f11ja`](../../nag-sparsefft/sig/NAG_F11.md#val-f11ja)).

**Equivalents** NAG [`f11ja`](#val-f11ja) ([`nag_sparse_chol_factor`](#val-nag_sparse_chol_factor)).

### <a name="val-nag_sparse_chol_factor"></a>`nag_sparse_chol_factor`

```sml
val nag_sparse_chol_factor : F11.chol_options -> 'a SparseMat.t -> 'a F11.chol_factor
```

`nag_sparse_chol_factor opts a` computes sparse Cholesky factorization ([`f11ja`](#val-f11ja)).

### <a name="val-f11md"></a>`f11md`

```sml
val f11md : F11.lu_options -> 'a SparseMat.t -> 'a F11.lu_factor
```

`f11md opts a` computes sparse LU factorization of general matrix `a` ([`NagF11.f11md`](../../nag-sparsefft/sig/NAG_F11.md#val-f11md)).

**Equivalents** NAG [`f11md`](#val-f11md) ([`nag_sparse_lu_factor`](#val-nag_sparse_lu_factor)).

### <a name="val-nag_sparse_lu_factor"></a>`nag_sparse_lu_factor`

```sml
val nag_sparse_lu_factor : F11.lu_options -> 'a SparseMat.t -> 'a F11.lu_factor
```

`nag_sparse_lu_factor opts a` computes sparse LU factorization ([`f11md`](#val-f11md)).

### <a name="val-f12ja"></a>`f12ja`

```sml
val f12ja : F12.feast_options
```

Default FEAST contour-integration subspace eigensolver options ([`NagF12.f12ja`](../../nag-sparsefft/sig/NAG_F12.md#val-f12ja)).

**Equivalents** NAG [`f12ja`](#val-f12ja) ([`nag_feast_default_opts`](#val-nag_feast_default_opts)).

### <a name="val-nag_feast_default_opts"></a>`nag_feast_default_opts`

```sml
val nag_feast_default_opts : F12.feast_options
```

Default FEAST eigensolver options ([`f12ja`](#val-f12ja)).

### <a name="val-f12jb"></a>`f12jb`

```sml
val f12jb : F12.feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a F12.feast_hermitian_result
```

`f12jb opts spec` finds all Hermitian eigenvalues in `[emin, emax]` via FEAST ([`NagF12.f12jb`](../../nag-sparsefft/sig/NAG_F12.md#val-f12jb)).

**Equivalents** NAG [`f12jb`](#val-f12jb) ([`nag_feast_hermitian`](#val-nag_feast_hermitian)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12jb.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12jb.emin"></a>`emin` | `real` |  |
| <a name="fld-f12jb.emax"></a>`emax` | `real` |  |

### <a name="val-nag_feast_hermitian"></a>`nag_feast_hermitian`

```sml
val nag_feast_hermitian : F12.feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a F12.feast_hermitian_result
```

`nag_feast_hermitian opts spec` finds interior Hermitian eigenpairs via FEAST ([`f12jb`](#val-f12jb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_feast_hermitian.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_hermitian.emin"></a>`emin` | `real` |  |
| <a name="fld-nag_feast_hermitian.emax"></a>`emax` | `real` |  |

## Flagship aliases: interpolation &amp; curve/surface fitting (\`compat/nag/interp\`)

### <a name="val-e01be"></a>`e01be`

```sml
val e01be : RealVector.vector * RealVector.vector -> Spline.t
```

`e01be (x, f)` builds a monotonicity-preserving piecewise cubic Hermite interpolant ([`NagE01.e01be`](../../nag-interp/sig/NAG_E01.md#val-e01be)).

**Equivalents** NAG [`e01be`](#val-e01be) ([`nag_1d_monotonic_interpolant`](#val-nag_1d_monotonic_interpolant)).

### <a name="val-nag_1d_monotonic_interpolant"></a>`nag_1d_monotonic_interpolant`

```sml
val nag_1d_monotonic_interpolant : RealVector.vector * RealVector.vector -> Spline.t
```

`nag_1d_monotonic_interpolant (x, f)` builds a monotonic PCHIP interpolant ([`e01be`](#val-e01be)).

### <a name="val-e01bf"></a>`e01bf`

```sml
val e01bf : Spline.t * RealVector.vector -> RealVector.vector
```

`e01bf (s, px)` evaluates a monotonic cubic Hermite interpolant at points `px` ([`NagE01.e01bf`](../../nag-interp/sig/NAG_E01.md#val-e01bf)).

**Equivalents** NAG [`e01bf`](#val-e01bf) ([`nag_1d_monotonic_eval`](#val-nag_1d_monotonic_eval)).

### <a name="val-nag_1d_monotonic_eval"></a>`nag_1d_monotonic_eval`

```sml
val nag_1d_monotonic_eval : Spline.t * RealVector.vector -> RealVector.vector
```

`nag_1d_monotonic_eval (s, px)` evaluates a monotonic interpolant ([`e01bf`](#val-e01bf)).

### <a name="val-e02ba"></a>`e02ba`

```sml
val e02ba : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnots : RealVector.vector,
  degree : int
} -> BSplineFit.curve
```

`e02ba spec` fits a weighted least-squares B-spline curve with given interior knots ([`NagE02.e02ba`](../../nag-interp/sig/NAG_E02.md#val-e02ba)).

**Equivalents** NAG [`e02ba`](#val-e02ba) ([`nag_1d_spline_fit_knots`](#val-nag_1d_spline_fit_knots)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ba.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02ba.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02ba.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02ba.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-e02ba.degree"></a>`degree` | `int` |  |

### <a name="val-nag_1d_spline_fit_knots"></a>`nag_1d_spline_fit_knots`

```sml
val nag_1d_spline_fit_knots : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnots : RealVector.vector,
  degree : int
} -> BSplineFit.curve
```

`nag_1d_spline_fit_knots spec` fits a weighted least-squares B-spline curve ([`e02ba`](#val-e02ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_spline_fit_knots.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit_knots.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit_knots.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_1d_spline_fit_knots.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit_knots.degree"></a>`degree` | `int` |  |

### <a name="val-e02ad"></a>`e02ad`

```sml
val e02ad : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  domain : (real * real) option
} -> ChebFit.fit1d_result
```

`e02ad spec` computes weighted least-squares 1D Chebyshev series fits ([`NagE02.e02ad`](../../nag-interp/sig/NAG_E02.md#val-e02ad)).

**Equivalents** NAG [`e02ad`](#val-e02ad) ([`nag_1d_cheb_fit`](#val-nag_1d_cheb_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ad.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02ad.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02ad.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02ad.degree"></a>`degree` | `int` |  |
| <a name="fld-e02ad.domain"></a>`domain` | `(real * real) option` |  |

### <a name="val-nag_1d_cheb_fit"></a>`nag_1d_cheb_fit`

```sml
val nag_1d_cheb_fit : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  domain : (real * real) option
} -> ChebFit.fit1d_result
```

`nag_1d_cheb_fit spec` computes a 1D Chebyshev series fit ([`e02ad`](#val-e02ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_cheb_fit.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_1d_cheb_fit.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_1d_cheb_fit.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_1d_cheb_fit.degree"></a>`degree` | `int` |  |
| <a name="fld-nag_1d_cheb_fit.domain"></a>`domain` | `(real * real) option` |  |

## Flagship aliases: ODEs, DAEs, BVPs &amp; integral equations (\`compat/nag/diffeq\`)

### <a name="val-d02cj"></a>`d02cj`

```sml
val d02cj : {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  tol : real,
  event : (real * RealVector.vector -> real) option
} -> Ivp.solution
```

`d02cj spec` integrates a non-stiff ODE IVP via Adams-Bashforth-Moulton ([`NagD02.d02cj`](../../nag-diffeq/sig/NAG_D02.md#val-d02cj)).

**Equivalents** NAG [`d02cj`](#val-d02cj) ([`nag_ode_ivp_adams_roots`](#val-nag_ode_ivp_adams_roots)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d02cj.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-d02cj.t0"></a>`t0` | `real` |  |
| <a name="fld-d02cj.t1"></a>`t1` | `real` |  |
| <a name="fld-d02cj.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-d02cj.tol"></a>`tol` | `real` |  |
| <a name="fld-d02cj.event"></a>`event` | `(real * RealVector.vector -> real) option` |  |

### <a name="val-nag_ode_ivp_adams_roots"></a>`nag_ode_ivp_adams_roots`

```sml
val nag_ode_ivp_adams_roots : {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  tol : real,
  event : (real * RealVector.vector -> real) option
} -> Ivp.solution
```

`nag_ode_ivp_adams_roots spec` integrates an ODE IVP with Adams method ([`d02cj`](#val-d02cj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ode_ivp_adams_roots.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_adams_roots.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_roots.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_roots.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-nag_ode_ivp_adams_roots.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_ode_ivp_adams_roots.event"></a>`event` | `(real * RealVector.vector -> real) option` |  |

### <a name="val-d05aa"></a>`d05aa`

```sml
val d05aa : {
  kernel : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real,
  nodes : int,
  tol : real
} -> IntEq.solution
```

`d05aa spec` solves a smooth linear Fredholm integral equation of the second kind ([`NagD05.d05aa`](../../nag-diffeq/sig/NAG_D05.md#val-d05aa)).

**Equivalents** NAG [`d05aa`](#val-d05aa) ([`nag_inteq_fredholm2_smooth`](#val-nag_inteq_fredholm2_smooth)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d05aa.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-d05aa.g"></a>`g` | `real -> real` |  |
| <a name="fld-d05aa.lambda"></a>`lambda` | `real` |  |
| <a name="fld-d05aa.a"></a>`a` | `real` |  |
| <a name="fld-d05aa.b"></a>`b` | `real` |  |
| <a name="fld-d05aa.nodes"></a>`nodes` | `int` |  |
| <a name="fld-d05aa.tol"></a>`tol` | `real` |  |

### <a name="val-nag_inteq_fredholm2_smooth"></a>`nag_inteq_fredholm2_smooth`

```sml
val nag_inteq_fredholm2_smooth : {
  kernel : real * real -> real,
  g : real -> real,
  lambda : real,
  a : real,
  b : real,
  nodes : int,
  tol : real
} -> IntEq.solution
```

`nag_inteq_fredholm2_smooth spec` solves a Fredholm 2nd-kind equation ([`d05aa`](#val-d05aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_inteq_fredholm2_smooth.kernel"></a>`kernel` | `real * real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.g"></a>`g` | `real -> real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.lambda"></a>`lambda` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.a"></a>`a` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.b"></a>`b` | `real` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.nodes"></a>`nodes` | `int` |  |
| <a name="fld-nag_inteq_fredholm2_smooth.tol"></a>`tol` | `real` |  |

## Flagship aliases: PDEs &amp; 2D mesh generation (\`compat/nag/pde\`)

### <a name="val-d03pc"></a>`d03pc`

```sml
val d03pc : Pde1dMol.fd_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`d03pc opts spec` solves a 1D parabolic PDE system via Method of Lines FD ([`NagD03.d03pc`](../../nag-pde/sig/NAG_D03.md#val-d03pc)).

**Equivalents** NAG [`d03pc`](#val-d03pc) ([`nag_pde_1d_parab_fd`](#val-nag_pde_1d_parab_fd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d03pc.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-d03pc.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-d03pc.t0"></a>`t0` | `real` |  |
| <a name="fld-d03pc.t1"></a>`t1` | `real` |  |
| <a name="fld-d03pc.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-nag_pde_1d_parab_fd"></a>`nag_pde_1d_parab_fd`

```sml
val nag_pde_1d_parab_fd : Pde1dMol.fd_options -> {
  pde : Pde1dMol.flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> Pde1dMol.solution
```

`nag_pde_1d_parab_fd opts spec` solves a 1D parabolic PDE via MOL FD ([`d03pc`](#val-d03pc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pde_1d_parab_fd.pde"></a>`pde` | `Pde1dMol.flux_pde` |  |
| <a name="fld-nag_pde_1d_parab_fd.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_pde_1d_parab_fd.t0"></a>`t0` | `real` |  |
| <a name="fld-nag_pde_1d_parab_fd.t1"></a>`t1` | `real` |  |
| <a name="fld-nag_pde_1d_parab_fd.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-d06aa"></a>`d06aa`

```sml
val d06aa : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`d06aa pslg` builds a 2D constrained Delaunay triangulation of a PSLG ([`NagD06.d06aa`](../../nag-pde/sig/NAG_D06.md#val-d06aa)).

**Equivalents** NAG [`d06aa`](#val-d06aa) ([`nag_mesh2d_inc`](#val-nag_mesh2d_inc)).

### <a name="val-nag_mesh2d_inc"></a>`nag_mesh2d_inc`

```sml
val nag_mesh2d_inc : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_inc pslg` builds a 2D incremental CDT mesh ([`d06aa`](#val-d06aa)).

## Flagship aliases: local/global optimization &amp; OR (\`compat/nag/opt\`)

### <a name="val-e04ra"></a>`e04ra`

```sml
val e04ra : int -> E04.noms_handle
```

`e04ra nvar` initializes an immutable NOMS optimization handle with `nvar` variables ([`NagE04.e04ra`](../../nag-opt/sig/NAG_E04.md#val-e04ra)).

**Equivalents** NAG [`e04ra`](#val-e04ra) ([`nag_opt_handle_init`](#val-nag_opt_handle_init)).

### <a name="val-nag_opt_handle_init"></a>`nag_opt_handle_init`

```sml
val nag_opt_handle_init : int -> E04.noms_handle
```

`nag_opt_handle_init nvar` initializes a NOMS handle ([`e04ra`](#val-e04ra)).

### <a name="val-e04mt"></a>`e04mt`

```sml
val e04mt : E04.noms_handle -> OptModel.solution
```

`e04mt h` solves an LP model in NOMS handle `h` via Mehrotra interior-point method ([`NagE04.e04mt`](../../nag-opt/sig/NAG_E04.md#val-e04mt)).

**Equivalents** NAG [`e04mt`](#val-e04mt) ([`nag_opt_handle_solve_lp_ipm`](#val-nag_opt_handle_solve_lp_ipm)).

### <a name="val-nag_opt_handle_solve_lp_ipm"></a>`nag_opt_handle_solve_lp_ipm`

```sml
val nag_opt_handle_solve_lp_ipm : E04.noms_handle -> OptModel.solution
```

`nag_opt_handle_solve_lp_ipm h` solves a NOMS LP via IPM ([`e04mt`](#val-e04mt)).

### <a name="val-e05jb"></a>`e05jb`

```sml
val e05jb : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`e05jb opts prob` performs box-constrained global optimization via MCS ([`NagE05.e05jb`](../../nag-opt/sig/NAG_E05.md#val-e05jb)).

**Equivalents** NAG [`e05jb`](#val-e05jb) ([`nag_glopt_bnd_mcs_solve`](#val-nag_glopt_bnd_mcs_solve)).

### <a name="val-nag_glopt_bnd_mcs_solve"></a>`nag_glopt_bnd_mcs_solve`

```sml
val nag_glopt_bnd_mcs_solve : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution
```

`nag_glopt_bnd_mcs_solve opts prob` runs multilevel coordinate search ([`e05jb`](#val-e05jb)).

### <a name="val-h02bk"></a>`h02bk`

```sml
val h02bk : OptMilp.options -> OptMilp.problem -> OptMilp.solution
```

`h02bk opts prob` solves a sparse Mixed-Integer Linear Program via branch-and-cut ([`NagH.h02bk`](../../nag-opt/sig/NAG_H.md#val-h02bk)).

**Equivalents** NAG [`h02bk`](#val-h02bk) ([`nag_mip_ilp_sparse`](#val-nag_mip_ilp_sparse)).

### <a name="val-nag_mip_ilp_sparse"></a>`nag_mip_ilp_sparse`

```sml
val nag_mip_ilp_sparse : OptMilp.options -> OptMilp.problem -> OptMilp.solution
```

`nag_mip_ilp_sparse opts prob` solves a sparse MILP ([`h02bk`](#val-h02bk)).

## Flagship aliases: statistics, simulation &amp; formulas (\`compat/nag/stats\`)

### <a name="val-g01aa"></a>`g01aa`

```sml
val g01aa : real vector -> Stats.summary
```

`g01aa x` computes one-variable summary statistics of sample `x` ([`NagG01.g01aa`](../../nag-stats/sig/NAG_G01.md#val-g01aa)).

**Equivalents** NAG [`g01aa`](#val-g01aa) ([`nag_summary_stats_1var`](#val-nag_summary_stats_1var)).

### <a name="val-nag_summary_stats_1var"></a>`nag_summary_stats_1var`

```sml
val nag_summary_stats_1var : real vector -> Stats.summary
```

`nag_summary_stats_1var x` computes 1-variable summary statistics ([`g01aa`](#val-g01aa)).

### <a name="val-g01ea"></a>`g01ea`

```sml
val g01ea : real -> real
```

`g01ea x` computes the lower-tail standard Normal CDF `Phi(x)` ([`NagG01.g01ea`](../../nag-stats/sig/NAG_G01.md#val-g01ea)).

**Equivalents** NAG [`g01ea`](#val-g01ea) ([`nag_prob_normal`](#val-nag_prob_normal)).

### <a name="val-nag_prob_normal"></a>`nag_prob_normal`

```sml
val nag_prob_normal : real -> real
```

`nag_prob_normal x` computes the standard Normal CDF `Phi(x)` ([`g01ea`](#val-g01ea)).

### <a name="val-g02aa"></a>`g02aa`

```sml
val g02aa : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result
```

`g02aa args` computes the nearest correlation matrix in Frobenius norm ([`NagG02.g02aa`](../../nag-stats/sig/NAG_G02.md#val-g02aa)).

**Equivalents** NAG [`g02aa`](#val-g02aa) ([`nag_correg_corrmat_nearest`](#val-nag_correg_corrmat_nearest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g02aa.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g02aa.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-g02aa.tol"></a>`tol` | `real` |  |
| <a name="fld-g02aa.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-nag_correg_corrmat_nearest"></a>`nag_correg_corrmat_nearest`

```sml
val nag_correg_corrmat_nearest : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result
```

`nag_correg_corrmat_nearest args` computes the nearest correlation matrix ([`g02aa`](#val-g02aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_correg_corrmat_nearest.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_correg_corrmat_nearest.matrix"></a>`matrix` | `Tensor.f64` |  |
| <a name="fld-nag_correg_corrmat_nearest.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_correg_corrmat_nearest.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-g03aa"></a>`g03aa`

```sml
val g03aa : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result
```

`g03aa args` performs principal component analysis on data matrix `data` ([`NagG03.g03aa`](../../nag-stats/sig/NAG_G03.md#val-g03aa)).

**Equivalents** NAG [`g03aa`](#val-g03aa) ([`nag_mv_prin_comp`](#val-nag_mv_prin_comp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g03aa.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g03aa.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-g03aa.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-g03aa.standardize"></a>`standardize` | `bool` |  |

### <a name="val-nag_mv_prin_comp"></a>`nag_mv_prin_comp`

```sml
val nag_mv_prin_comp : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result
```

`nag_mv_prin_comp args` performs principal component analysis ([`g03aa`](#val-g03aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mv_prin_comp.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_mv_prin_comp.data"></a>`data` | `Tensor.f64` |  |
| <a name="fld-nag_mv_prin_comp.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-nag_mv_prin_comp.standardize"></a>`standardize` | `bool` |  |

### <a name="val-g05kf"></a>`g05kf`

```sml
val g05kf : RandomEngine.engine * Word64.word -> G05.rng_state
```

`g05kf (engine, seed)` initializes a repeatable immutable PRNG state ([`NagG05.g05kf`](../../nag-stats/sig/NAG_G05.md#val-g05kf)).

**Equivalents** NAG [`g05kf`](#val-g05kf) ([`nag_rand_init_repeat`](#val-nag_rand_init_repeat)).

### <a name="val-nag_rand_init_repeat"></a>`nag_rand_init_repeat`

```sml
val nag_rand_init_repeat : RandomEngine.engine * Word64.word -> G05.rng_state
```

`nag_rand_init_repeat (engine, seed)` initializes a repeatable PRNG state ([`g05kf`](#val-g05kf)).

### <a name="val-g13na"></a>`g13na`

```sml
val g13na : {
  limits : StatsLimits.t,
  cost : Changepoint.cost_model,
  penalty : Changepoint.penalty,
  minSegLen : int
} -> RealVector.vector -> Changepoint.changepoint_result
```

`g13na opts x` detects exact optimal multiple changepoints via PELT ([`NagG13.g13na`](../../nag-stats/sig/NAG_G13.md#val-g13na)).

**Equivalents** NAG [`g13na`](#val-g13na) ([`nag_tsa_cp_pelt`](#val-nag_tsa_cp_pelt)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g13na.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g13na.cost"></a>`cost` | `Changepoint.cost_model` |  |
| <a name="fld-g13na.penalty"></a>`penalty` | `Changepoint.penalty` |  |
| <a name="fld-g13na.minseglen"></a>`minSegLen` | `int` |  |

### <a name="val-nag_tsa_cp_pelt"></a>`nag_tsa_cp_pelt`

```sml
val nag_tsa_cp_pelt : {
  limits : StatsLimits.t,
  cost : Changepoint.cost_model,
  penalty : Changepoint.penalty,
  minSegLen : int
} -> RealVector.vector -> Changepoint.changepoint_result
```

`nag_tsa_cp_pelt opts x` detects multiple changepoints via PELT ([`g13na`](#val-g13na)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_tsa_cp_pelt.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_tsa_cp_pelt.cost"></a>`cost` | `Changepoint.cost_model` |  |
| <a name="fld-nag_tsa_cp_pelt.penalty"></a>`penalty` | `Changepoint.penalty` |  |
| <a name="fld-nag_tsa_cp_pelt.minseglen"></a>`minSegLen` | `int` |  |

### <a name="val-g22ya"></a>`g22ya`

```sml
val g22ya : {
  limits : StatsLimits.t,
  vars : StatsFormula.var_spec vector,
  formula : string
} -> G22.formula_handle
```

`g22ya args` initializes an immutable Wilkinson linear-model formula handle ([`NagG22.g22ya`](../../nag-stats/sig/NAG_G22.md#val-g22ya)).

**Equivalents** NAG [`g22ya`](#val-g22ya) ([`nag_lm_formula_init`](#val-nag_lm_formula_init)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g22ya.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g22ya.vars"></a>`vars` | `StatsFormula.var_spec vector` |  |
| <a name="fld-g22ya.formula"></a>`formula` | `string` |  |

### <a name="val-nag_lm_formula_init"></a>`nag_lm_formula_init`

```sml
val nag_lm_formula_init : {
  limits : StatsLimits.t,
  vars : StatsFormula.var_spec vector,
  formula : string
} -> G22.formula_handle
```

`nag_lm_formula_init args` initializes a Wilkinson formula handle ([`g22ya`](#val-g22ya)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lm_formula_init.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_lm_formula_init.vars"></a>`vars` | `StatsFormula.var_spec vector` |  |
| <a name="fld-nag_lm_formula_init.formula"></a>`formula` | `string` |  |

## Flagship aliases: financial option pricing (\`compat/nag/finance\`)

### <a name="val-s30aa"></a>`s30aa`

```sml
val s30aa : {
  kind : S30.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`s30aa spec` computes the Black-Scholes-Merton European option price ([`NagS30.s30aa`](../../nag-finance/sig/NAG_S30.md#val-s30aa)).

**Equivalents** NAG [`s30aa`](#val-s30aa) ([`nag_opt_bsm_price`](#val-nag_opt_bsm_price)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30aa.kind"></a>`kind` | `S30.call_put` |  |
| <a name="fld-s30aa.spot"></a>`spot` | `real` |  |
| <a name="fld-s30aa.strike"></a>`strike` | `real` |  |
| <a name="fld-s30aa.rate"></a>`rate` | `real` |  |
| <a name="fld-s30aa.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30aa.vol"></a>`vol` | `real` |  |
| <a name="fld-s30aa.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_bsm_price"></a>`nag_opt_bsm_price`

```sml
val nag_opt_bsm_price : {
  kind : S30.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> real
```

`nag_opt_bsm_price spec` computes the BSM European option price ([`s30aa`](#val-s30aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bsm_price.kind"></a>`kind` | `S30.call_put` |  |
| <a name="fld-nag_opt_bsm_price.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bsm_price.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_bsm_price.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bsm_price.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bsm_price.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_bsm_price.expiry"></a>`expiry` | `real` |  |

### <a name="val-s30ab"></a>`s30ab`

```sml
val s30ab : {
  kind : S30.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> S30.greeks
```

`s30ab spec` computes the BSM European option price and analytical Greeks ([`NagS30.s30ab`](../../nag-finance/sig/NAG_S30.md#val-s30ab)).

**Equivalents** NAG [`s30ab`](#val-s30ab) ([`nag_opt_bsm_greeks`](#val-nag_opt_bsm_greeks)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s30ab.kind"></a>`kind` | `S30.call_put` |  |
| <a name="fld-s30ab.spot"></a>`spot` | `real` |  |
| <a name="fld-s30ab.strike"></a>`strike` | `real` |  |
| <a name="fld-s30ab.rate"></a>`rate` | `real` |  |
| <a name="fld-s30ab.divyield"></a>`divYield` | `real` |  |
| <a name="fld-s30ab.vol"></a>`vol` | `real` |  |
| <a name="fld-s30ab.expiry"></a>`expiry` | `real` |  |

### <a name="val-nag_opt_bsm_greeks"></a>`nag_opt_bsm_greeks`

```sml
val nag_opt_bsm_greeks : {
  kind : S30.call_put,
  spot : real,
  strike : real,
  rate : real,
  divYield : real,
  vol : real,
  expiry : real
} -> S30.greeks
```

`nag_opt_bsm_greeks spec` computes BSM price and analytical Greeks ([`s30ab`](#val-s30ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_opt_bsm_greeks.kind"></a>`kind` | `S30.call_put` |  |
| <a name="fld-nag_opt_bsm_greeks.spot"></a>`spot` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.strike"></a>`strike` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.rate"></a>`rate` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.divyield"></a>`divYield` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.vol"></a>`vol` | `real` |  |
| <a name="fld-nag_opt_bsm_greeks.expiry"></a>`expiry` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/nag\_sig.sml; do not edit.</sub>
