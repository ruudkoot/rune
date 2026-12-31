# signature WAVELET

[Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **WAVELET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 64 of 64 entries documented |
| Tests | not listed |
| Source | [lib/fft/wavelet\_sig.sml](../../../../lib/fft/wavelet_sig.sml) |

## Synopsis

```sml
signature WAVELET
structure Wavelet :> WAVELET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Wavelet`](../str/Wavelet.md) | 1-D and 2-D discrete, stationary, packet, and FFT-accelerated continuous wavelet transforms, shrinkage denoising, and Torrence-Compo Cone-of-Influence. | [lib/fft/wavelet.sml](../../../../lib/fft/wavelet.sml) |

1-D, 2-D, and 3-D discrete, stationary, MODWT, packet, Sweldens lifting,
and FFT-accelerated continuous wavelet transforms, shrinkage denoising, and
Torrence-Compo Cone-of-Influence.

Supports exact PyWavelets (`pywt`) and NAG `C09` filter banks for Haar,
Daubechies (`db1`..`db20`), Symlets (`sym2`..`sym20`), Coiflets
(`coif1`..`coif5`), Discrete Meyer (`dmey`), Beylkin (`beylkin`, 18-tap),
all 15 Biorthogonal / Reverse-Biorthogonal spline pairs, custom banks, and
all 7 boundary extension modes.

**Equivalents** NAG Mark 31.1 `C09` (`c09aa`\-`c09fd`), `PyWavelets` (`pywt`),
Julia `Wavelets.jl` / `ContinuousWavelets.jl`, MATLAB Wavelet Toolbox, and
R `wavelets`.

## Contents

[Filter Banks &amp; Level Helpers](#filter-banks--level-helpers) &middot;
[1-D Discrete, Multilevel &amp; Stationary Wavelet Transforms](#1-d-discrete-multilevel--stationary-wavelet-transforms) &middot;
[1-D Wavelet Packets](#1-d-wavelet-packets) &middot;
[2-D Discrete, Multilevel &amp; Stationary Wavelet Transforms](#2-d-discrete-multilevel--stationary-wavelet-transforms) &middot;
[Thresholding &amp; Shrinkage Denoising](#thresholding--shrinkage-denoising) &middot;
[FFT-Accelerated Continuous Wavelet Transform &amp; Cone of Influence](#fft-accelerated-continuous-wavelet-transform--cone-of-influence) &middot;
[3-D Discrete &amp; Multilevel Wavelet Transforms (\`C09\` \`c09fa\`-\`c09fd\`)](#3-d-discrete--multilevel-wavelet-transforms-c09-c09fa-c09fd) &middot;
[2-D Quadtree Wavelet Packets](#2-d-quadtree-wavelet-packets) &middot;
[Sweldens Integer-to-Integer &amp; Real Lifting Wavelets](#sweldens-integer-to-integer--real-lifting-wavelets) &middot;
[Maximal Overlap Discrete Wavelet Transform (\`MODWT\`, NAG \`c09da\`/\`c09ea\`)](#maximal-overlap-discrete-wavelet-transform-modwt-nag-c09dac09ea)

## Interface

<pre>
signature WAVELET =
sig
  datatype <a href="#type-family">family</a> =
      <a href="#con-haar">Haar</a>
    | <a href="#con-db">Db</a> of int
    | <a href="#con-sym">Sym</a> of int
    | <a href="#con-coif">Coif</a> of int
    | <a href="#con-bior">Bior</a> of int * int
    | <a href="#con-rbio">Rbio</a> of int * int
    | <a href="#con-dmey">Dmey</a>
    | <a href="#con-beylkin">Beylkin</a>
    | <a href="#con-custombank">CustomBank</a> of {<a href="#fld-custombank.name">name</a> : string, <a href="#fld-custombank.declo">decLo</a> : real vector,
                     <a href="#fld-custombank.dechi">decHi</a> : real vector, <a href="#fld-custombank.reclo">recLo</a> : real vector,
                     <a href="#fld-custombank.rechi">recHi</a> : real vector}
  datatype <a href="#type-border_mode">border_mode</a> =
      <a href="#con-zero">Zero</a>
    | <a href="#con-constant">Constant</a>
    | <a href="#con-symmetric">Symmetric</a>
    | <a href="#con-reflect">Reflect</a>
    | <a href="#con-periodic">Periodic</a>
    | <a href="#con-periodization">Periodization</a>
    | <a href="#con-smooth">Smooth</a>
  datatype <a href="#type-cwt_wavelet">cwt_wavelet</a> =
      <a href="#con-morlet">Morlet</a> of real
    | <a href="#con-complexmorlet">ComplexMorlet</a> of {<a href="#fld-complexmorlet.bw">bw</a> : real, <a href="#fld-complexmorlet.centerfreq">centerFreq</a> : real}
    | <a href="#con-ricker">Ricker</a>
    | <a href="#con-paul">Paul</a> of int
    | <a href="#con-dog">Dog</a> of int
    | <a href="#con-shannon">Shannon</a> of {<a href="#fld-shannon.bw">bw</a> : real, <a href="#fld-shannon.centerfreq">centerFreq</a> : real}
  datatype <a href="#type-coeff_part">coeff_part</a> =
      <a href="#con-approx">Approx</a>
    | <a href="#con-detail">Detail</a>
  datatype <a href="#type-entropy_kind">entropy_kind</a> =
      <a href="#con-shannonentropy">ShannonEntropy</a>
    | <a href="#con-logenergyentropy">LogEnergyEntropy</a>
    | <a href="#con-thresholdentropy">ThresholdEntropy</a> of real
    | <a href="#con-normentropy">NormEntropy</a> of real
  datatype <a href="#type-threshold_mode">threshold_mode</a> =
      <a href="#con-soft">Soft</a>
    | <a href="#con-hard">Hard</a>
  datatype <a href="#type-threshold_rule">threshold_rule</a> =
      <a href="#con-visushrink">VisuShrink</a>
    | <a href="#con-bayesshrink">BayesShrink</a>
    | <a href="#con-sureshrink">SureShrink</a>
    | <a href="#con-fixedthreshold">FixedThreshold</a> of real
  type <a href="#type-filter_bank">filter_bank</a> = {
    <a href="#fld-filter_bank.name">name</a> : string,
    <a href="#fld-filter_bank.declo">decLo</a> : real vector,
    <a href="#fld-filter_bank.dechi">decHi</a> : real vector,
    <a href="#fld-filter_bank.reclo">recLo</a> : real vector,
    <a href="#fld-filter_bank.rechi">recHi</a> : real vector
  }
  type <a href="#type-dwt2_coeffs">dwt2_coeffs</a> = {
    <a href="#fld-dwt2_coeffs.ca">cA</a> : Tensor.f64,
    <a href="#fld-dwt2_coeffs.ch">cH</a> : Tensor.f64,
    <a href="#fld-dwt2_coeffs.cv">cV</a> : Tensor.f64,
    <a href="#fld-dwt2_coeffs.cd">cD</a> : Tensor.f64
  }
  type <a href="#type-detail2">detail2</a> = {
    <a href="#fld-detail2.ch">cH</a> : Tensor.f64,
    <a href="#fld-detail2.cv">cV</a> : Tensor.f64,
    <a href="#fld-detail2.cd">cD</a> : Tensor.f64
  }
  type <a href="#type-wp_tree">wp_tree</a>
  type <a href="#type-wp2_tree">wp2_tree</a>
  type 'a <a href="#type-dwt3_coeffs">dwt3_coeffs</a> = {
    <a href="#fld-dwt3_coeffs.aaa">aaa</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.aad">aad</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.ada">ada</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.add">add</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.daa">daa</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.dad">dad</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.dda">dda</a> : 'a Tensor.t,
    <a href="#fld-dwt3_coeffs.ddd">ddd</a> : 'a Tensor.t
  }
  type 'a <a href="#type-detail3">detail3</a> = {
    <a href="#fld-detail3.aad">aad</a> : 'a Tensor.t,
    <a href="#fld-detail3.ada">ada</a> : 'a Tensor.t,
    <a href="#fld-detail3.add">add</a> : 'a Tensor.t,
    <a href="#fld-detail3.daa">daa</a> : 'a Tensor.t,
    <a href="#fld-detail3.dad">dad</a> : 'a Tensor.t,
    <a href="#fld-detail3.dda">dda</a> : 'a Tensor.t,
    <a href="#fld-detail3.ddd">ddd</a> : 'a Tensor.t
  }
  val <a href="#val-filters">filters</a> : family -&gt; filter_bank
  val <a href="#val-filterlength">filterLength</a> : family -&gt; int
  val <a href="#val-dwtmaxlevel">dwtMaxLevel</a> : {<a href="#fld-dwtmaxlevel.datalen">dataLen</a> : int, <a href="#fld-dwtmaxlevel.wavelet">wavelet</a> : family} -&gt; int
  val <a href="#val-dwt">dwt</a> : {<a href="#fld-dwt.wavelet">wavelet</a> : family, <a href="#fld-dwt.mode">mode</a> : border_mode, <a href="#fld-dwt.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, cD : Tensor.f64}
  val <a href="#val-idwt">idwt</a> : {<a href="#fld-idwt.wavelet">wavelet</a> : family, <a href="#fld-idwt.mode">mode</a> : border_mode, <a href="#fld-idwt.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64 option, cD : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-wavedec">wavedec</a> : {<a href="#fld-wavedec.wavelet">wavelet</a> : family, <a href="#fld-wavedec.mode">mode</a> : border_mode, <a href="#fld-wavedec.level">level</a> : int option, <a href="#fld-wavedec.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64 list
  val <a href="#val-waverec">waverec</a> : {<a href="#fld-waverec.wavelet">wavelet</a> : family, <a href="#fld-waverec.mode">mode</a> : border_mode, <a href="#fld-waverec.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 list -&gt; Tensor.f64
  val <a href="#val-upcoef">upcoef</a> : {<a href="#fld-upcoef.part">part</a> : coeff_part, <a href="#fld-upcoef.wavelet">wavelet</a> : family, <a href="#fld-upcoef.level">level</a> : int, <a href="#fld-upcoef.take">take</a> : int option, <a href="#fld-upcoef.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-swt">swt</a> : {<a href="#fld-swt.wavelet">wavelet</a> : family, <a href="#fld-swt.level">level</a> : int option, <a href="#fld-swt.startlevel">startLevel</a> : int, <a href="#fld-swt.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, cD : Tensor.f64} list
  val <a href="#val-iswt">iswt</a> : {<a href="#fld-iswt.wavelet">wavelet</a> : family, <a href="#fld-iswt.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, cD : Tensor.f64} list -&gt; Tensor.f64
  val <a href="#val-wpdec">wpdec</a> : {<a href="#fld-wpdec.wavelet">wavelet</a> : family, <a href="#fld-wpdec.mode">mode</a> : border_mode, <a href="#fld-wpdec.maxlevel">maxLevel</a> : int option, <a href="#fld-wpdec.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; wp_tree
  val <a href="#val-wprec">wprec</a> : wp_tree -&gt; Tensor.f64
  val <a href="#val-wplevel">wpLevel</a> : wp_tree -&gt; int
  val <a href="#val-wpnode">wpNode</a> : wp_tree -&gt; string -&gt; Tensor.f64
  val <a href="#val-wppaths">wpPaths</a> : wp_tree -&gt; int -&gt; string list
  val <a href="#val-wpbestbasis">wpBestBasis</a> : wp_tree -&gt; entropy_kind -&gt; string list
  val <a href="#val-wpreconstructfrom">wpReconstructFrom</a> : wp_tree -&gt; (string * Tensor.f64) list -&gt; Tensor.f64
  val <a href="#val-dwt2">dwt2</a> : {<a href="#fld-dwt2.wavelet">wavelet</a> : family, <a href="#fld-dwt2.mode">mode</a> : border_mode, <a href="#fld-dwt2.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; dwt2_coeffs
  val <a href="#val-idwt2">idwt2</a> : {<a href="#fld-idwt2.wavelet">wavelet</a> : family, <a href="#fld-idwt2.mode">mode</a> : border_mode, <a href="#fld-idwt2.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-wavedec2">wavedec2</a> : {<a href="#fld-wavedec2.wavelet">wavelet</a> : family, <a href="#fld-wavedec2.mode">mode</a> : border_mode, <a href="#fld-wavedec2.level">level</a> : int option, <a href="#fld-wavedec2.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : detail2 list}
  val <a href="#val-waverec2">waverec2</a> : {<a href="#fld-waverec2.wavelet">wavelet</a> : family, <a href="#fld-waverec2.mode">mode</a> : border_mode, <a href="#fld-waverec2.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : detail2 list} -&gt; Tensor.f64
  val <a href="#val-swt2">swt2</a> : {<a href="#fld-swt2.wavelet">wavelet</a> : family, <a href="#fld-swt2.level">level</a> : int option, <a href="#fld-swt2.startlevel">startLevel</a> : int, <a href="#fld-swt2.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; dwt2_coeffs list
  val <a href="#val-iswt2">iswt2</a> : {<a href="#fld-iswt2.wavelet">wavelet</a> : family, <a href="#fld-iswt2.limits">limits</a> : FftError.limits} -&gt; dwt2_coeffs list -&gt; Tensor.f64
  val <a href="#val-threshold">threshold</a> : threshold_mode -&gt; real -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-denoise1d">denoise1d</a> : {<a href="#fld-denoise1d.wavelet">wavelet</a> : family, <a href="#fld-denoise1d.mode">mode</a> : border_mode, <a href="#fld-denoise1d.level">level</a> : int option, <a href="#fld-denoise1d.rule">rule</a> : threshold_rule, <a href="#fld-denoise1d.threshmode">threshMode</a> : threshold_mode, <a href="#fld-denoise1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-denoise2d">denoise2d</a> : {<a href="#fld-denoise2d.wavelet">wavelet</a> : family, <a href="#fld-denoise2d.mode">mode</a> : border_mode, <a href="#fld-denoise2d.level">level</a> : int option, <a href="#fld-denoise2d.rule">rule</a> : threshold_rule, <a href="#fld-denoise2d.threshmode">threshMode</a> : threshold_mode, <a href="#fld-denoise2d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-cwt">cwt</a> : {<a href="#fld-cwt.wavelet">wavelet</a> : cwt_wavelet, <a href="#fld-cwt.scales">scales</a> : Tensor.f64, <a href="#fld-cwt.dt">dt</a> : real, <a href="#fld-cwt.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}
  val <a href="#val-scaletofrequency">scaleToFrequency</a> : {<a href="#fld-scaletofrequency.wavelet">wavelet</a> : cwt_wavelet, <a href="#fld-scaletofrequency.scales">scales</a> : Tensor.f64, <a href="#fld-scaletofrequency.dt">dt</a> : real} -&gt; Tensor.f64
  val <a href="#val-coi">coi</a> : {<a href="#fld-coi.wavelet">wavelet</a> : cwt_wavelet, <a href="#fld-coi.n">n</a> : int, <a href="#fld-coi.dt">dt</a> : real} -&gt; Tensor.f64
  val <a href="#val-dwt3d">dwt3d</a> : {<a href="#fld-dwt3d.wavelet">wavelet</a> : family, <a href="#fld-dwt3d.mode">mode</a> : border_mode, <a href="#fld-dwt3d.limits">limits</a> : FftError.limits} -&gt; 'a Tensor.t -&gt; 'a dwt3_coeffs
  val <a href="#val-idwt3d">idwt3d</a> : {<a href="#fld-idwt3d.wavelet">wavelet</a> : family, <a href="#fld-idwt3d.mode">mode</a> : border_mode, <a href="#fld-idwt3d.limits">limits</a> : FftError.limits} -&gt; {
    aaa : 'a Tensor.t option,
    aad : 'a Tensor.t option,
    ada : 'a Tensor.t option,
    add : 'a Tensor.t option,
    daa : 'a Tensor.t option,
    dad : 'a Tensor.t option,
    dda : 'a Tensor.t option,
    ddd : 'a Tensor.t option
  } -&gt; 'a Tensor.t
  val <a href="#val-wavedec3">wavedec3</a> : {<a href="#fld-wavedec3.wavelet">wavelet</a> : family, <a href="#fld-wavedec3.mode">mode</a> : border_mode, <a href="#fld-wavedec3.level">level</a> : int option, <a href="#fld-wavedec3.limits">limits</a> : FftError.limits} -&gt; 'a Tensor.t -&gt; {aaa : 'a Tensor.t, details : 'a detail3 list}
  val <a href="#val-waverec3">waverec3</a> : {<a href="#fld-waverec3.wavelet">wavelet</a> : family, <a href="#fld-waverec3.mode">mode</a> : border_mode, <a href="#fld-waverec3.limits">limits</a> : FftError.limits} -&gt; {aaa : 'a Tensor.t, details : 'a detail3 list} -&gt; 'a Tensor.t
  val <a href="#val-wpdec2">wpdec2</a> : {<a href="#fld-wpdec2.wavelet">wavelet</a> : family, <a href="#fld-wpdec2.mode">mode</a> : border_mode, <a href="#fld-wpdec2.maxlevel">maxLevel</a> : int option, <a href="#fld-wpdec2.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; wp2_tree
  val <a href="#val-wprec2">wprec2</a> : wp2_tree -&gt; Tensor.f64
  val <a href="#val-wplevel2">wpLevel2</a> : wp2_tree -&gt; int
  val <a href="#val-wpnode2">wpNode2</a> : wp2_tree -&gt; string -&gt; Tensor.f64
  val <a href="#val-wppaths2">wpPaths2</a> : wp2_tree -&gt; int -&gt; string list
  val <a href="#val-wpbestbasis2">wpBestBasis2</a> : wp2_tree -&gt; entropy_kind -&gt; string list
  val <a href="#val-wpreconstructfrom2">wpReconstructFrom2</a> : wp2_tree -&gt; (string * Tensor.f64) list -&gt; Tensor.f64
  val <a href="#val-liftingforward53">liftingForward53</a> : Tensor.i64 -&gt; {<a href="#fld-liftingforward53.approx">approx</a> : Tensor.i64, <a href="#fld-liftingforward53.detail">detail</a> : Tensor.i64}
  val <a href="#val-liftinginverse53">liftingInverse53</a> : {<a href="#fld-liftinginverse53.approx">approx</a> : Tensor.i64, <a href="#fld-liftinginverse53.detail">detail</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-liftingforward97">liftingForward97</a> : Tensor.i64 -&gt; {<a href="#fld-liftingforward97.approx">approx</a> : Tensor.i64, <a href="#fld-liftingforward97.detail">detail</a> : Tensor.i64}
  val <a href="#val-liftinginverse97">liftingInverse97</a> : {<a href="#fld-liftinginverse97.approx">approx</a> : Tensor.i64, <a href="#fld-liftinginverse97.detail">detail</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-liftingforward97f64">liftingForward97F64</a> : Tensor.f64 -&gt; {<a href="#fld-liftingforward97f64.approx">approx</a> : Tensor.f64, <a href="#fld-liftingforward97f64.detail">detail</a> : Tensor.f64}
  val <a href="#val-liftinginverse97f64">liftingInverse97F64</a> : {<a href="#fld-liftinginverse97f64.approx">approx</a> : Tensor.f64, <a href="#fld-liftinginverse97f64.detail">detail</a> : Tensor.f64} -&gt; Tensor.f64
  val <a href="#val-modwt1d">modwt1d</a> : {<a href="#fld-modwt1d.wavelet">wavelet</a> : family, <a href="#fld-modwt1d.level">level</a> : int option, <a href="#fld-modwt1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : Tensor.f64 list}
  val <a href="#val-imodwt1d">imodwt1d</a> : {<a href="#fld-imodwt1d.wavelet">wavelet</a> : family, <a href="#fld-imodwt1d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : Tensor.f64 list} -&gt; Tensor.f64
  val <a href="#val-modwt2d">modwt2d</a> : {<a href="#fld-modwt2d.wavelet">wavelet</a> : family, <a href="#fld-modwt2d.level">level</a> : int option, <a href="#fld-modwt2d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : detail2 list}
  val <a href="#val-imodwt2d">imodwt2d</a> : {<a href="#fld-imodwt2d.wavelet">wavelet</a> : family, <a href="#fld-imodwt2d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : detail2 list} -&gt; Tensor.f64
end
</pre>

### <a name="type-family"></a>`family`

```sml
datatype family =
    Haar
  | Db of int
  | Sym of int
  | Coif of int
  | Bior of int * int
  | Rbio of int * int
  | Dmey
  | Beylkin
  | CustomBank of {name : string, decLo : real vector,
                   decHi : real vector, recLo : real vector,
                   recHi : real vector}
```

Discrete wavelet family and order selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-haar"></a>`Haar` |  | Haar orthogonal wavelet (`db1`, length 2). |
| <a name="con-db"></a>`Db` | `int` | Daubechies extremal-phase orthogonal wavelet (`1..20`, length `2 * p`). |
| <a name="con-sym"></a>`Sym` | `int` | Daubechies least-asymmetric Symlet orthogonal wavelet (`2..20`, length `2 * p`). |
| <a name="con-coif"></a>`Coif` | `int` | Coiflet near-symmetric orthogonal wavelet (`1..5`, length `6 * p`). |
| <a name="con-bior"></a>`Bior` | `int * int` | Biorthogonal spline wavelet (`(1,1)..(6,8)` matching PyWavelets). |
| <a name="con-rbio"></a>`Rbio` | `int * int` | Reverse-biorthogonal spline wavelet swapping decomposition and reconstruction. |
| <a name="con-dmey"></a>`Dmey` |  | 62-tap FIR discrete approximation of the Meyer wavelet. |
| <a name="con-beylkin"></a>`Beylkin` |  | 18-tap Beylkin orthonormal wavelet (`c09aa`). |
| <a name="con-custombank"></a>`CustomBank` | `{name : string, decLo : real vector, decHi : real vector, recLo : real vector, recHi : real vector}` | User-supplied even-length 4-filter QMF or biorthogonal filter bank. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-custombank.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-custombank.declo"></a>`decLo` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-custombank.dechi"></a>`decHi` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-custombank.reclo"></a>`recLo` | `real vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-custombank.rechi"></a>`recHi` | `real vector` |  |

### <a name="type-border_mode"></a>`border_mode`

```sml
datatype border_mode =
    Zero
  | Constant
  | Symmetric
  | Reflect
  | Periodic
  | Periodization
  | Smooth
```

Signal boundary extension policy matching PyWavelets (pywt.Modes).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zero"></a>`Zero` |  | Zero-padding outside the signal domain (`0, 0 \| x0 .. xn \| 0, 0`). |
| <a name="con-constant"></a>`Constant` |  | Replicating boundary values (`x0, x0 \| x0 .. xn \| xn, xn`). |
| <a name="con-symmetric"></a>`Symmetric` |  | Whole-sample symmetric mirroring (`x1, x0 \| x0 .. xn \| xn, x_{n-1}`). |
| <a name="con-reflect"></a>`Reflect` |  | Half-sample reflect mirroring (`x2, x1 \| x0 .. xn \| x_{n-1}, x_{n-2}`). |
| <a name="con-periodic"></a>`Periodic` |  | Circular wrap-around extension with standard output length `(N + F - 1) div 2`. |
| <a name="con-periodization"></a>`Periodization` |  | Even-padded circular extension producing minimal `ceil(N / 2)` coefficients. |
| <a name="con-smooth"></a>`Smooth` |  | Linear first-order derivative extrapolation at both boundaries. |

### <a name="type-cwt_wavelet"></a>`cwt_wavelet`

```sml
datatype cwt_wavelet =
    Morlet of real
  | ComplexMorlet of {bw : real, centerFreq : real}
  | Ricker
  | Paul of int
  | Dog of int
  | Shannon of {bw : real, centerFreq : real}
```

Continuous wavelet family selector for FFT-accelerated [`cwt`](#val-cwt), [`scaleToFrequency`](#val-scaletofrequency), and [`coi`](#val-coi).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-morlet"></a>`Morlet` | `real` | Analytic Torrence-Compo Morlet wavelet with carrier frequency `w0 > 0`. |
| <a name="con-complexmorlet"></a>`ComplexMorlet` | `{bw : real, centerFreq : real}` | Complex Morlet (`cmorB-C`) with bandwidth `bw > 0` and center frequency `centerFreq > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complexmorlet.bw"></a>`bw` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-complexmorlet.centerfreq"></a>`centerFreq` | `real` |  |
| <a name="con-ricker"></a>`Ricker` |  | Normalized Mexican-hat (second derivative of Gaussian) wavelet. |
| <a name="con-paul"></a>`Paul` | `int` | Analytic Paul wavelet of integer order `m >= 1`. |
| <a name="con-dog"></a>`Dog` | `int` | Real-valued `m`\-th derivative of Gaussian wavelet (`m >= 1`). |
| <a name="con-shannon"></a>`Shannon` | `{bw : real, centerFreq : real}` | Complex Shannon sinc wavelet (`shanB-C`) with `bw > 0` and `centerFreq > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shannon.bw"></a>`bw` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shannon.centerfreq"></a>`centerFreq` | `real` |  |

### <a name="type-coeff_part"></a>`coeff_part`

```sml
datatype coeff_part =
    Approx
  | Detail
```

Subband selector for single-branch reconstruction via [`upcoef`](#val-upcoef).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-approx"></a>`Approx` |  | Reconstruct from approximation (low-pass) coefficients. |
| <a name="con-detail"></a>`Detail` |  | Reconstruct from detail (high-pass) coefficients. |

### <a name="type-entropy_kind"></a>`entropy_kind`

```sml
datatype entropy_kind =
    ShannonEntropy
  | LogEnergyEntropy
  | ThresholdEntropy of real
  | NormEntropy of real
```

Additive cost functional used by [`wpBestBasis`](#val-wpbestbasis) for Coifman-Wickerhauser pruning.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shannonentropy"></a>`ShannonEntropy` |  | Unnormalized Shannon entropy `-sum(e_i * ln e_i)` for `e_i = x_i^2`. |
| <a name="con-logenergyentropy"></a>`LogEnergyEntropy` |  | Log-energy entropy `sum(ln(x_i^2))` ignoring zeros. |
| <a name="con-thresholdentropy"></a>`ThresholdEntropy` | `real` | Count of coefficients with `\|x_i\| > eps`. |
| <a name="con-normentropy"></a>`NormEntropy` | `real` | `l^p`\-norm cost `sum(\|x_i\|^p)` for `p >= 1`. |

### <a name="type-threshold_mode"></a>`threshold_mode`

```sml
datatype threshold_mode =
    Soft
  | Hard
```

Coefficient shrinkage rule applied by [`threshold`](#val-threshold), [`denoise1d`](#val-denoise1d), and [`denoise2d`](#val-denoise2d).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-soft"></a>`Soft` |  | Shrink magnitudes toward zero by threshold `t`: `sgn(x) * max(0, \|x\| - t)`. |
| <a name="con-hard"></a>`Hard` |  | Keep coefficients with `\|x\| > t` unchanged and zero all others. |

### <a name="type-threshold_rule"></a>`threshold_rule`

```sml
datatype threshold_rule =
    VisuShrink
  | BayesShrink
  | SureShrink
  | FixedThreshold of real
```

Automatic threshold selection strategy for [`denoise1d`](#val-denoise1d) and [`denoise2d`](#val-denoise2d).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-visushrink"></a>`VisuShrink` |  | Donoho-Johnstone universal threshold `sigma * sqrt(2 * ln N)`. |
| <a name="con-bayesshrink"></a>`BayesShrink` |  | Subband-adaptive Bayesian MAP threshold `sigma^2 / sigma_x`. |
| <a name="con-sureshrink"></a>`SureShrink` |  | Level-dependent Stein's Unbiased Risk Estimate (`SURE`) threshold. |
| <a name="con-fixedthreshold"></a>`FixedThreshold` | `real` | Explicit user-supplied non-negative threshold applied across detail subbands. |

### <a name="type-filter_bank"></a>`filter_bank`

```sml
type filter_bank = {
  name : string,
  decLo : real vector,
  decHi : real vector,
  recLo : real vector,
  recHi : real vector
}
```

Resolved 4-filter analysis/synthesis bank returned by [`filters`](#val-filters).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-filter_bank.name"></a>`name` | `string` |  |
| <a name="fld-filter_bank.declo"></a>`decLo` | `real vector` |  |
| <a name="fld-filter_bank.dechi"></a>`decHi` | `real vector` |  |
| <a name="fld-filter_bank.reclo"></a>`recLo` | `real vector` |  |
| <a name="fld-filter_bank.rechi"></a>`recHi` | `real vector` |  |

### <a name="type-dwt2_coeffs"></a>`dwt2_coeffs`

```sml
type dwt2_coeffs = {
  cA : Tensor.f64,
  cH : Tensor.f64,
  cV : Tensor.f64,
  cD : Tensor.f64
}
```

Single-level 2-D DWT or SWT subbands `(LL, LH, HL, HH)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwt2_coeffs.ca"></a>`cA` | `Tensor.f64` |  |
| <a name="fld-dwt2_coeffs.ch"></a>`cH` | `Tensor.f64` |  |
| <a name="fld-dwt2_coeffs.cv"></a>`cV` | `Tensor.f64` |  |
| <a name="fld-dwt2_coeffs.cd"></a>`cD` | `Tensor.f64` |  |

### <a name="type-detail2"></a>`detail2`

```sml
type detail2 = {
  cH : Tensor.f64,
  cV : Tensor.f64,
  cD : Tensor.f64
}
```

Detail triple `(LH, HL, HH)` for one level of [`wavedec2`](#val-wavedec2) / [`waverec2`](#val-waverec2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detail2.ch"></a>`cH` | `Tensor.f64` |  |
| <a name="fld-detail2.cv"></a>`cV` | `Tensor.f64` |  |
| <a name="fld-detail2.cd"></a>`cD` | `Tensor.f64` |  |

### <a name="type-wp_tree"></a>`wp_tree`

```sml
type wp_tree
```

Opaque 1-D wavelet packet decomposition tree produced by [`wpdec`](#val-wpdec).

### <a name="type-wp2_tree"></a>`wp2_tree`

```sml
type wp2_tree
```

Opaque 2-D quadtree wavelet packet decomposition tree produced by [`wpdec2`](#val-wpdec2).

### <a name="type-dwt3_coeffs"></a>`dwt3_coeffs`

```sml
type 'a dwt3_coeffs = {
  aaa : 'a Tensor.t,
  aad : 'a Tensor.t,
  ada : 'a Tensor.t,
  add : 'a Tensor.t,
  daa : 'a Tensor.t,
  dad : 'a Tensor.t,
  dda : 'a Tensor.t,
  ddd : 'a Tensor.t
}
```

Single-level 3-D separable DWT subbands over the last three axes (`F64` or `F32`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwt3_coeffs.aaa"></a>`aaa` | `'a Tensor.t` | Low-Low-Low approximation subband. |
| <a name="fld-dwt3_coeffs.aad"></a>`aad` | `'a Tensor.t` | Low-Low-High detail subband. |
| <a name="fld-dwt3_coeffs.ada"></a>`ada` | `'a Tensor.t` | Low-High-Low detail subband. |
| <a name="fld-dwt3_coeffs.add"></a>`add` | `'a Tensor.t` | Low-High-High detail subband. |
| <a name="fld-dwt3_coeffs.daa"></a>`daa` | `'a Tensor.t` | High-Low-Low detail subband. |
| <a name="fld-dwt3_coeffs.dad"></a>`dad` | `'a Tensor.t` | High-Low-High detail subband. |
| <a name="fld-dwt3_coeffs.dda"></a>`dda` | `'a Tensor.t` | High-High-Low detail subband. |
| <a name="fld-dwt3_coeffs.ddd"></a>`ddd` | `'a Tensor.t` | High-High-High detail subband. |

### <a name="type-detail3"></a>`detail3`

```sml
type 'a detail3 = {
  aad : 'a Tensor.t,
  ada : 'a Tensor.t,
  add : 'a Tensor.t,
  daa : 'a Tensor.t,
  dad : 'a Tensor.t,
  dda : 'a Tensor.t,
  ddd : 'a Tensor.t
}
```

Seven 3-D detail subbands for one decomposition level of [`wavedec3`](#val-wavedec3) / [`waverec3`](#val-waverec3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detail3.aad"></a>`aad` | `'a Tensor.t` | Low-Low-High detail subband. |
| <a name="fld-detail3.ada"></a>`ada` | `'a Tensor.t` | Low-High-Low detail subband. |
| <a name="fld-detail3.add"></a>`add` | `'a Tensor.t` | Low-High-High detail subband. |
| <a name="fld-detail3.daa"></a>`daa` | `'a Tensor.t` | High-Low-Low detail subband. |
| <a name="fld-detail3.dad"></a>`dad` | `'a Tensor.t` | High-Low-High detail subband. |
| <a name="fld-detail3.dda"></a>`dda` | `'a Tensor.t` | High-High-Low detail subband. |
| <a name="fld-detail3.ddd"></a>`ddd` | `'a Tensor.t` | High-High-High detail subband. |

## Filter Banks &amp; Level Helpers

### <a name="val-filters"></a>`filters`

```sml
val filters : family -> filter_bank
```

`filters fam` validates `fam` and returns its exact 4-vector decomposition and reconstruction bank.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Vector.length (#decLo (filters (Db 4))) = 8`

### <a name="val-filterlength"></a>`filterLength`

```sml
val filterLength : family -> int
```

`filterLength fam` returns the tap count of wavelet `fam`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet) or invalid custom bank error).

**Example** `filterLength (Coif 2) = 12`

### <a name="val-dwtmaxlevel"></a>`dwtMaxLevel`

```sml
val dwtMaxLevel : {dataLen : int, wavelet : family} -> int
```

`dwtMaxLevel {dataLen, wavelet}` returns the maximum useful decomposition level `floor(log2(dataLen / (F - 1)))`.

**Equivalents** `pywt.dwt_max_level`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) if `dataLen < 0`, [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet) if `wavelet` is invalid).

**Example** `dwtMaxLevel {dataLen = 100, wavelet = Db 4} = 3`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwtmaxlevel.datalen"></a>`dataLen` | `int` |  |
| <a name="fld-dwtmaxlevel.wavelet"></a>`wavelet` | `family` |  |

## 1-D Discrete, Multilevel &amp; Stationary Wavelet Transforms

### <a name="val-dwt"></a>`dwt`

```sml
val dwt : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}
```

`dwt opts x` computes the single-level 1-D DWT along the last axis of `x`, returning `{cA, cD}`.

**Equivalents** `pywt.dwt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwt.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-dwt.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-dwt.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-idwt"></a>`idwt`

```sml
val idwt : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64
```

`idwt opts {cA, cD}` reconstructs a 1-D (or batched) tensor from approximation `cA` and detail `cD`.

**Equivalents** `pywt.idwt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idwt.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-idwt.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-idwt.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-wavedec"></a>`wavedec`

```sml
val wavedec : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64 list
```

`wavedec opts x` computes the multilevel 1-D DWT returning `[cA_n, cD_n, ..., cD_1]`.

**Equivalents** `pywt.wavedec`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wavedec.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-wavedec.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-wavedec.level"></a>`level` | `int option` |  |
| <a name="fld-wavedec.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-waverec"></a>`waverec`

```sml
val waverec : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 list -> Tensor.f64
```

`waverec opts coeffs` reconstructs a 1-D (or batched) signal from `[cA_n, cD_n, ..., cD_1]`.

**Equivalents** `pywt.waverec`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waverec.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-waverec.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-waverec.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-upcoef"></a>`upcoef`

```sml
val upcoef : {part : coeff_part, wavelet : family, level : int, take : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`upcoef opts coeffs` projects single-branch [`Approx`](#con-approx) or [`Detail`](#con-detail) coefficients up `level` synthesis stages.

**Equivalents** `pywt.upcoef`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upcoef.part"></a>`part` | `coeff_part` |  |
| <a name="fld-upcoef.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-upcoef.level"></a>`level` | `int` |  |
| <a name="fld-upcoef.take"></a>`take` | `int option` |  |
| <a name="fld-upcoef.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-swt"></a>`swt`

```sml
val swt : {wavelet : family, level : int option, startLevel : int, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64} list
```

`swt opts x` computes the translation-invariant 1-D Stationary Wavelet Transform returning `[(cA_n, cD_n), ..., (cA_1, cD_1)]`.

**Equivalents** `pywt.swt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swt.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-swt.level"></a>`level` | `int option` |  |
| <a name="fld-swt.startlevel"></a>`startLevel` | `int` |  |
| <a name="fld-swt.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-iswt"></a>`iswt`

```sml
val iswt : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, cD : Tensor.f64} list -> Tensor.f64
```

`iswt opts coeffs` inverts a 1-D Stationary Wavelet Transform coefficient list via dual-sublattice averaging.

**Equivalents** `pywt.iswt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iswt.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-iswt.limits"></a>`limits` | `FftError.limits` |  |

## 1-D Wavelet Packets

### <a name="val-wpdec"></a>`wpdec`

```sml
val wpdec : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp_tree
```

`wpdec opts x` builds a full binary 1-D wavelet packet tree up to `maxLevel`.

**Equivalents** `pywt.WaveletPacket`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wpdec.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-wpdec.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-wpdec.maxlevel"></a>`maxLevel` | `int option` |  |
| <a name="fld-wpdec.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-wprec"></a>`wprec`

```sml
val wprec : wp_tree -> Tensor.f64
```

`wprec tree` reconstructs the full 1-D signal from the leaves of `tree`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-wplevel"></a>`wpLevel`

```sml
val wpLevel : wp_tree -> int
```

`wpLevel tree` returns the maximum decomposition depth of `tree`.

### <a name="val-wpnode"></a>`wpNode`

```sml
val wpNode : wp_tree -> string -> Tensor.f64
```

`wpNode tree path` returns the 1-D coefficient tensor at packet path `path` (composed of `#"a"` and `#"d"`).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)) if `path` is malformed or absent from `tree`.

### <a name="val-wppaths"></a>`wpPaths`

```sml
val wpPaths : wp_tree -> int -> string list
```

`wpPaths tree level` lists all valid packet paths at depth `level` in frequency-ordered sequence.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)) if `level < 0` or `level > wpLevel tree`.

### <a name="val-wpbestbasis"></a>`wpBestBasis`

```sml
val wpBestBasis : wp_tree -> entropy_kind -> string list
```

`wpBestBasis tree entropy` selects the minimum-cost orthogonal packet cover via Coifman-Wickerhauser pruning.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)) on invalid `entropy` parameters.

### <a name="val-wpreconstructfrom"></a>`wpReconstructFrom`

```sml
val wpReconstructFrom : wp_tree -> (string * Tensor.f64) list -> Tensor.f64
```

`wpReconstructFrom tree overrides` reconstructs a 1-D signal after substituting coefficient tensors at paths in `overrides`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

## 2-D Discrete, Multilevel &amp; Stationary Wavelet Transforms

### <a name="val-dwt2"></a>`dwt2`

```sml
val dwt2 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs
```

`dwt2 opts x` computes the single-level 2-D separable DWT over the last two axes returning `{cA, cH, cV, cD}`.

**Equivalents** `pywt.dwt2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwt2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-dwt2.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-dwt2.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-idwt2"></a>`idwt2`

```sml
val idwt2 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64
```

`idwt2 opts coeffs` reconstructs a 2-D (or batched) tensor from optional `{cA, cH, cV, cD}` subbands.

**Equivalents** `pywt.idwt2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idwt2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-idwt2.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-idwt2.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-wavedec2"></a>`wavedec2`

```sml
val wavedec2 : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}
```

`wavedec2 opts x` computes the multilevel 2-D DWT returning `{cA, details = [lvl_n, ..., lvl_1]}`.

**Equivalents** `pywt.wavedec2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wavedec2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-wavedec2.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-wavedec2.level"></a>`level` | `int option` |  |
| <a name="fld-wavedec2.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-waverec2"></a>`waverec2`

```sml
val waverec2 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64
```

`waverec2 opts coeffs` reconstructs a 2-D (or batched) tensor from `{cA, details}` produced by [`wavedec2`](#val-wavedec2).

**Equivalents** `pywt.waverec2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waverec2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-waverec2.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-waverec2.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-swt2"></a>`swt2`

```sml
val swt2 : {wavelet : family, level : int option, startLevel : int, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs list
```

`swt2 opts x` computes the translation-invariant 2-D Stationary Wavelet Transform returning `[lvl_n, ..., lvl_1]`.

**Equivalents** `pywt.swt2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swt2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-swt2.level"></a>`level` | `int option` |  |
| <a name="fld-swt2.startlevel"></a>`startLevel` | `int` |  |
| <a name="fld-swt2.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-iswt2"></a>`iswt2`

```sml
val iswt2 : {wavelet : family, limits : FftError.limits} -> dwt2_coeffs list -> Tensor.f64
```

`iswt2 opts coeffs` inverts a 2-D Stationary Wavelet Transform subband list.

**Equivalents** `pywt.iswt2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iswt2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-iswt2.limits"></a>`limits` | `FftError.limits` |  |

## Thresholding &amp; Shrinkage Denoising

### <a name="val-threshold"></a>`threshold`

```sml
val threshold : threshold_mode -> real -> Tensor.f64 -> Tensor.f64
```

`threshold mode t x` applies [`Soft`](#con-soft) or [`Hard`](#con-hard) shrinkage with threshold `t >= 0.0` elementwise to `x`.

**Equivalents** `pywt.threshold`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (Tensor.get (threshold Soft 1.0 (Tensor.fromList TensorDtype.f64 ([3], [~2.5, 0.5, 3.0])), [0]) + 1.5) < 1.0e~12`

### <a name="val-denoise1d"></a>`denoise1d`

```sml
val denoise1d : {wavelet : family, mode : border_mode, level : int option, rule : threshold_rule, threshMode : threshold_mode, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`denoise1d opts x` denoises a 1-D (or batched) signal using wavelet shrinkage under [`VisuShrink`](#con-visushrink), [`BayesShrink`](#con-bayesshrink), [`SureShrink`](#con-sureshrink), or [`FixedThreshold`](#con-fixedthreshold).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-denoise1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-denoise1d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-denoise1d.level"></a>`level` | `int option` |  |
| <a name="fld-denoise1d.rule"></a>`rule` | `threshold_rule` |  |
| <a name="fld-denoise1d.threshmode"></a>`threshMode` | `threshold_mode` |  |
| <a name="fld-denoise1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-denoise2d"></a>`denoise2d`

```sml
val denoise2d : {wavelet : family, mode : border_mode, level : int option, rule : threshold_rule, threshMode : threshold_mode, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64
```

`denoise2d opts x` denoises a 2-D (or batched) image using 2-D wavelet shrinkage under [`VisuShrink`](#con-visushrink), [`BayesShrink`](#con-bayesshrink), [`SureShrink`](#con-sureshrink), or [`FixedThreshold`](#con-fixedthreshold).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-denoise2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-denoise2d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-denoise2d.level"></a>`level` | `int option` |  |
| <a name="fld-denoise2d.rule"></a>`rule` | `threshold_rule` |  |
| <a name="fld-denoise2d.threshmode"></a>`threshMode` | `threshold_mode` |  |
| <a name="fld-denoise2d.limits"></a>`limits` | `FftError.limits` |  |

## FFT-Accelerated Continuous Wavelet Transform &amp; Cone of Influence

### <a name="val-cwt"></a>`cwt`

```sml
val cwt : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits} -> Tensor.f64 -> {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}
```

`cwt opts x` computes the FFT-accelerated CWT `[nScales, nSamples]` of 1-D `x`, returning `{coeffs, frequencies, coi}`.

**Equivalents** `pywt.cwt`, `ContinuousWavelets.jl`, Torrence &amp; Compo (1998)

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cwt.wavelet"></a>`wavelet` | `cwt_wavelet` |  |
| <a name="fld-cwt.scales"></a>`scales` | `Tensor.f64` |  |
| <a name="fld-cwt.dt"></a>`dt` | `real` |  |
| <a name="fld-cwt.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-scaletofrequency"></a>`scaleToFrequency`

```sml
val scaleToFrequency : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real} -> Tensor.f64
```

`scaleToFrequency {wavelet, scales, dt}` converts positive CWT `scales` into pseudo-frequencies in Hz for sampling period `dt > 0.0`.

**Equivalents** `pywt.scale2frequency`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Real.abs (Tensor.get (scaleToFrequency {wavelet = ComplexMorlet {bw = 1.5, centerFreq = 1.0}, scales = Tensor.fromList TensorDtype.f64 ([1], [4.0]), dt = 0.01}, [0]) - 25.0) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scaletofrequency.wavelet"></a>`wavelet` | `cwt_wavelet` |  |
| <a name="fld-scaletofrequency.scales"></a>`scales` | `Tensor.f64` |  |
| <a name="fld-scaletofrequency.dt"></a>`dt` | `real` |  |

### <a name="val-coi"></a>`coi`

```sml
val coi : {wavelet : cwt_wavelet, n : int, dt : real} -> Tensor.f64
```

`coi {wavelet, n, dt}` computes the Torrence-Compo Cone-of-Influence minimum reliable frequency in Hz at each sample `0 .. n-1`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

**Example** `Tensor.shape (coi {wavelet = Morlet 6.0, n = 64, dt = 0.01}) = [64]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coi.wavelet"></a>`wavelet` | `cwt_wavelet` |  |
| <a name="fld-coi.n"></a>`n` | `int` |  |
| <a name="fld-coi.dt"></a>`dt` | `real` |  |

## 3-D Discrete &amp; Multilevel Wavelet Transforms (\`C09\` \`c09fa\`-\`c09fd\`)

### <a name="val-dwt3d"></a>`dwt3d`

```sml
val dwt3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> 'a Tensor.t -> 'a dwt3_coeffs
```

`dwt3d opts x` computes the single-level 3-D separable DWT over the last three axes of `F64` or `F32` tensor `x`.

Returns all eight subbands `{aaa, aad, ada, add, daa, dad, dda, ddd}` matching PyWavelets dwtn.

**Equivalents** NAG `c09fa`, `pywt.dwtn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwt3d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-dwt3d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-dwt3d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-idwt3d"></a>`idwt3d`

```sml
val idwt3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {
  aaa : 'a Tensor.t option,
  aad : 'a Tensor.t option,
  ada : 'a Tensor.t option,
  add : 'a Tensor.t option,
  daa : 'a Tensor.t option,
  dad : 'a Tensor.t option,
  dda : 'a Tensor.t option,
  ddd : 'a Tensor.t option
} -> 'a Tensor.t
```

`idwt3d opts coeffs` reconstructs a 3-D (or batched) `F64` or `F32` tensor from optional subbands.

**Equivalents** NAG `c09fb`, `pywt.idwtn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idwt3d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-idwt3d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-idwt3d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-wavedec3"></a>`wavedec3`

```sml
val wavedec3 : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}
```

`wavedec3 opts x` computes the multilevel 3-D separable DWT returning `{aaa, details = [lvl_n, ..., lvl_1]}`.

Supports `F64` and `F32` tensors of rank `>= 3` across all seven border modes.

**Equivalents** NAG `c09fc`, `pywt.wavedecn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wavedec3.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-wavedec3.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-wavedec3.level"></a>`level` | `int option` |  |
| <a name="fld-wavedec3.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-waverec3"></a>`waverec3`

```sml
val waverec3 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t
```

`waverec3 opts coeffs` reconstructs a 3-D (or batched) `F64` or `F32` tensor from [`wavedec3`](#val-wavedec3) output.

**Equivalents** NAG `c09fd`, `pywt.waverecn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidDtype`](../sig/FFT_ERROR.md#con-invaliddtype), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waverec3.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-waverec3.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-waverec3.limits"></a>`limits` | `FftError.limits` |  |

## 2-D Quadtree Wavelet Packets

### <a name="val-wpdec2"></a>`wpdec2`

```sml
val wpdec2 : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp2_tree
```

`wpdec2 opts x` builds a full quadtree 2-D wavelet packet tree up to `maxLevel`.

Child paths use `"a"` (LL), `"h"` (LH), `"v"` (HL), and `"d"` (HH).

**Equivalents** `pywt.WaveletPacket2D`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wpdec2.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-wpdec2.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-wpdec2.maxlevel"></a>`maxLevel` | `int option` |  |
| <a name="fld-wpdec2.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-wprec2"></a>`wprec2`

```sml
val wprec2 : wp2_tree -> Tensor.f64
```

`wprec2 tree` reconstructs the full 2-D tensor from the leaves of quadtree `tree`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-wplevel2"></a>`wpLevel2`

```sml
val wpLevel2 : wp2_tree -> int
```

`wpLevel2 tree` returns the maximum decomposition depth of 2-D packet `tree`.

### <a name="val-wpnode2"></a>`wpNode2`

```sml
val wpNode2 : wp2_tree -> string -> Tensor.f64
```

`wpNode2 tree path` returns the 2-D coefficient tensor at quadtree path `path` over `#"a"`, `#"h"`, `#"v"`, `#"d"`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)) if `path` is malformed or absent.

### <a name="val-wppaths2"></a>`wpPaths2`

```sml
val wpPaths2 : wp2_tree -> int -> string list
```

`wpPaths2 tree level` returns all `4^level` packet paths at depth `level`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)) if `level < 0` or `level > wpLevel2 tree`.

### <a name="val-wpbestbasis2"></a>`wpBestBasis2`

```sml
val wpBestBasis2 : wp2_tree -> entropy_kind -> string list
```

`wpBestBasis2 tree entropy` selects the minimum-cost orthogonal 2-D packet cover via Coifman-Wickerhauser pruning.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)) on invalid `entropy` parameters.

### <a name="val-wpreconstructfrom2"></a>`wpReconstructFrom2`

```sml
val wpReconstructFrom2 : wp2_tree -> (string * Tensor.f64) list -> Tensor.f64
```

`wpReconstructFrom2 tree overrides` reconstructs the 2-D tensor after substituting subbands at `overrides`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

## Sweldens Integer-to-Integer &amp; Real Lifting Wavelets

### <a name="val-liftingforward53"></a>`liftingForward53`

```sml
val liftingForward53 : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}
```

`liftingForward53 x` computes the lossless integer-to-integer CDF 5/3 lifting transform of 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape) or [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftingforward53.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-liftingforward53.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-liftinginverse53"></a>`liftingInverse53`

```sml
val liftingInverse53 : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
```

`liftingInverse53 {approx, detail}` exactly inverts [`liftingForward53`](#val-liftingforward53) bit-for-bit over [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftinginverse53.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-liftinginverse53.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-liftingforward97"></a>`liftingForward97`

```sml
val liftingForward97 : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}
```

`liftingForward97 x` computes the lossless integer-to-integer rounded CDF 9/7 Sweldens lifting transform of 1-D `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape) or [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftingforward97.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-liftingforward97.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-liftinginverse97"></a>`liftingInverse97`

```sml
val liftingInverse97 : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
```

`liftingInverse97 {approx, detail}` exactly inverts [`liftingForward97`](#val-liftingforward97) bit-for-bit over [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftinginverse97.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-liftinginverse97.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-liftingforward97f64"></a>`liftingForward97F64`

```sml
val liftingForward97F64 : Tensor.f64 -> {approx : Tensor.f64, detail : Tensor.f64}
```

`liftingForward97F64 x` computes the floating-point CDF 9/7 Sweldens lifting transform with exact scaling `K`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftingforward97f64.approx"></a>`approx` | `Tensor.f64` |  |
| <a name="fld-liftingforward97f64.detail"></a>`detail` | `Tensor.f64` |  |

### <a name="val-liftinginverse97f64"></a>`liftingInverse97F64`

```sml
val liftingInverse97F64 : {approx : Tensor.f64, detail : Tensor.f64} -> Tensor.f64
```

`liftingInverse97F64 {approx, detail}` inverts [`liftingForward97F64`](#val-liftingforward97f64) over [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftinginverse97f64.approx"></a>`approx` | `Tensor.f64` |  |
| <a name="fld-liftinginverse97f64.detail"></a>`detail` | `Tensor.f64` |  |

## Maximal Overlap Discrete Wavelet Transform (\`MODWT\`, NAG \`c09da\`/\`c09ea\`)

### <a name="val-modwt1d"></a>`modwt1d`

```sml
val modwt1d : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : Tensor.f64 list}
```

`modwt1d opts x` computes the 1-D Maximal Overlap DWT returning `{cA, details = [W_J, ..., W_1]}`.

Supports arbitrary positive lengths (including odd and prime lengths) with
exact circular shift alignment and Parseval energy conservation for orthogonal banks.

**Equivalents** NAG `c09da`, Percival &amp; Walden (2000) MODWT

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modwt1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-modwt1d.level"></a>`level` | `int option` |  |
| <a name="fld-modwt1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-imodwt1d"></a>`imodwt1d`

```sml
val imodwt1d : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : Tensor.f64 list} -> Tensor.f64
```

`imodwt1d opts coeffs` exactly inverts a 1-D MODWT decomposition `{cA, details}`.

**Equivalents** NAG `c09db`, Percival &amp; Walden (2000) IMODWT

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-imodwt1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-imodwt1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-modwt2d"></a>`modwt2d`

```sml
val modwt2d : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}
```

`modwt2d opts x` computes the 2-D Maximal Overlap DWT returning `{cA, details = [lvl_J, ..., lvl_1]}`.

Supports arbitrary positive 2-D dimensions with exact circular shift alignment
and Parseval energy conservation for orthogonal wavelets.

**Equivalents** NAG `c09ea`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modwt2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-modwt2d.level"></a>`level` | `int option` |  |
| <a name="fld-modwt2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-imodwt2d"></a>`imodwt2d`

```sml
val imodwt2d : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64
```

`imodwt2d opts coeffs` exactly inverts a 2-D MODWT decomposition `{cA, details}`.

**Equivalents** NAG `c09eb`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-imodwt2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-imodwt2d.limits"></a>`limits` | `FftError.limits` |  |

---

<sub>Generated by runedoc from lib/fft/wavelet\_sig.sml; do not edit.</sub>
