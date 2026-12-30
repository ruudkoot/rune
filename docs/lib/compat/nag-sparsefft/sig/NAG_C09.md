# signature NAG_C09

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_C09**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 60 of 60 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_c09\_sig.sml](../../../../../lib/compat/nag/sparsefft/nag_c09_sig.sml) |

## Synopsis

```sml
signature NAG_C09
structure NagC09 :> NAG_C09
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagC09`](../str/NagC09.md) | NAG Mark 31.1 Chapter C09 compatibility facade. | [lib/compat/nag/sparsefft/nag\_c09.sml](../../../../../lib/compat/nag/sparsefft/nag_c09.sml) |

NAG Mark 31.1 Chapter `C09` 1-D, 2-D, and 3-D wavelet transforms, MODWT,
CWT, 2-D wavelet packets, and Sweldens lifting compatibility facade.

**Equivalents** NAG Mark 31.1 `C09` ([`c09aa`](#val-c09aa), [`c09ba`](#val-c09ba), [`c09ca`](#val-c09ca)\-[`c09cd`](#val-c09cd),
[`c09da`](#val-c09da)\-[`c09db`](#val-c09db), [`c09ea`](#val-c09ea)\-[`c09ef`](#val-c09ef), [`c09fa`](#val-c09fa)\-[`c09fd`](#val-c09fd)); [`Wavelet`](../../../fft/str/Wavelet.md).

## Contents

[Filter Banks &amp; Continuous Wavelet Transform](#filter-banks--continuous-wavelet-transform) &middot;
[1-D DWT, Multilevel DWT &amp; MODWT](#1-d-dwt-multilevel-dwt--modwt) &middot;
[2-D DWT, Multilevel DWT &amp; MODWT](#2-d-dwt-multilevel-dwt--modwt) &middot;
[3-D DWT &amp; Multilevel DWT (\`c09fa\`-\`c09fd\`)](#3-d-dwt--multilevel-dwt-c09fa-c09fd) &middot;
[2-D Quadtree Wavelet Packets &amp; Sweldens Integer Lifting](#2-d-quadtree-wavelet-packets--sweldens-integer-lifting)

## Interface

<pre>
signature NAG_C09 =
sig
  type <a href="#type-family">family</a> = Wavelet.family
  type <a href="#type-border_mode">border_mode</a> = Wavelet.border_mode
  type <a href="#type-cwt_wavelet">cwt_wavelet</a> = Wavelet.cwt_wavelet
  type <a href="#type-filter_bank">filter_bank</a> = Wavelet.filter_bank
  type <a href="#type-dwt2_coeffs">dwt2_coeffs</a> = Wavelet.dwt2_coeffs
  type <a href="#type-detail2">detail2</a> = Wavelet.detail2
  type 'a <a href="#type-dwt3_coeffs">dwt3_coeffs</a> = 'a Wavelet.dwt3_coeffs
  type 'a <a href="#type-detail3">detail3</a> = 'a Wavelet.detail3
  type <a href="#type-wp2_tree">wp2_tree</a> = Wavelet.wp2_tree
  type <a href="#type-entropy_kind">entropy_kind</a> = Wavelet.entropy_kind
  val <a href="#val-c09aa">c09aa</a> : family -&gt; filter_bank
  val <a href="#val-nag_wavelet_filters">nag_wavelet_filters</a> : family -&gt; filter_bank
  val <a href="#val-c09ba">c09ba</a> : {<a href="#fld-c09ba.wavelet">wavelet</a> : cwt_wavelet, <a href="#fld-c09ba.scales">scales</a> : Tensor.f64, <a href="#fld-c09ba.dt">dt</a> : real, <a href="#fld-c09ba.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}
  val <a href="#val-nag_cwt_1d">nag_cwt_1d</a> : {<a href="#fld-nag_cwt_1d.wavelet">wavelet</a> : cwt_wavelet, <a href="#fld-nag_cwt_1d.scales">scales</a> : Tensor.f64, <a href="#fld-nag_cwt_1d.dt">dt</a> : real, <a href="#fld-nag_cwt_1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}
  val <a href="#val-c09ca">c09ca</a> : {<a href="#fld-c09ca.wavelet">wavelet</a> : family, <a href="#fld-c09ca.mode">mode</a> : border_mode, <a href="#fld-c09ca.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, cD : Tensor.f64}
  val <a href="#val-nag_dwt_1d">nag_dwt_1d</a> : {<a href="#fld-nag_dwt_1d.wavelet">wavelet</a> : family, <a href="#fld-nag_dwt_1d.mode">mode</a> : border_mode, <a href="#fld-nag_dwt_1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, cD : Tensor.f64}
  val <a href="#val-c09cb">c09cb</a> : {<a href="#fld-c09cb.wavelet">wavelet</a> : family, <a href="#fld-c09cb.mode">mode</a> : border_mode, <a href="#fld-c09cb.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64 option, cD : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-nag_idwt_1d">nag_idwt_1d</a> : {<a href="#fld-nag_idwt_1d.wavelet">wavelet</a> : family, <a href="#fld-nag_idwt_1d.mode">mode</a> : border_mode, <a href="#fld-nag_idwt_1d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64 option, cD : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-c09cc">c09cc</a> : {<a href="#fld-c09cc.wavelet">wavelet</a> : family, <a href="#fld-c09cc.mode">mode</a> : border_mode, <a href="#fld-c09cc.level">level</a> : int option, <a href="#fld-c09cc.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64 list
  val <a href="#val-nag_wavedec_1d">nag_wavedec_1d</a> : {<a href="#fld-nag_wavedec_1d.wavelet">wavelet</a> : family, <a href="#fld-nag_wavedec_1d.mode">mode</a> : border_mode, <a href="#fld-nag_wavedec_1d.level">level</a> : int option, <a href="#fld-nag_wavedec_1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; Tensor.f64 list
  val <a href="#val-c09cd">c09cd</a> : {<a href="#fld-c09cd.wavelet">wavelet</a> : family, <a href="#fld-c09cd.mode">mode</a> : border_mode, <a href="#fld-c09cd.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 list -&gt; Tensor.f64
  val <a href="#val-nag_waverec_1d">nag_waverec_1d</a> : {<a href="#fld-nag_waverec_1d.wavelet">wavelet</a> : family, <a href="#fld-nag_waverec_1d.mode">mode</a> : border_mode, <a href="#fld-nag_waverec_1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 list -&gt; Tensor.f64
  val <a href="#val-c09da">c09da</a> : {<a href="#fld-c09da.wavelet">wavelet</a> : family, <a href="#fld-c09da.level">level</a> : int option, <a href="#fld-c09da.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : Tensor.f64 list}
  val <a href="#val-nag_modwt_1d">nag_modwt_1d</a> : {<a href="#fld-nag_modwt_1d.wavelet">wavelet</a> : family, <a href="#fld-nag_modwt_1d.level">level</a> : int option, <a href="#fld-nag_modwt_1d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : Tensor.f64 list}
  val <a href="#val-c09db">c09db</a> : {<a href="#fld-c09db.wavelet">wavelet</a> : family, <a href="#fld-c09db.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : Tensor.f64 list} -&gt; Tensor.f64
  val <a href="#val-nag_imodwt_1d">nag_imodwt_1d</a> : {<a href="#fld-nag_imodwt_1d.wavelet">wavelet</a> : family, <a href="#fld-nag_imodwt_1d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : Tensor.f64 list} -&gt; Tensor.f64
  val <a href="#val-c09ea">c09ea</a> : {<a href="#fld-c09ea.wavelet">wavelet</a> : family, <a href="#fld-c09ea.mode">mode</a> : border_mode, <a href="#fld-c09ea.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; dwt2_coeffs
  val <a href="#val-nag_dwt_2d">nag_dwt_2d</a> : {<a href="#fld-nag_dwt_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_dwt_2d.mode">mode</a> : border_mode, <a href="#fld-nag_dwt_2d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; dwt2_coeffs
  val <a href="#val-c09eb">c09eb</a> : {<a href="#fld-c09eb.wavelet">wavelet</a> : family, <a href="#fld-c09eb.mode">mode</a> : border_mode, <a href="#fld-c09eb.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-nag_idwt_2d">nag_idwt_2d</a> : {<a href="#fld-nag_idwt_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_idwt_2d.mode">mode</a> : border_mode, <a href="#fld-nag_idwt_2d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-c09ec">c09ec</a> : {<a href="#fld-c09ec.wavelet">wavelet</a> : family, <a href="#fld-c09ec.mode">mode</a> : border_mode, <a href="#fld-c09ec.level">level</a> : int option, <a href="#fld-c09ec.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : detail2 list}
  val <a href="#val-nag_wavedec_2d">nag_wavedec_2d</a> : {<a href="#fld-nag_wavedec_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_wavedec_2d.mode">mode</a> : border_mode, <a href="#fld-nag_wavedec_2d.level">level</a> : int option, <a href="#fld-nag_wavedec_2d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : detail2 list}
  val <a href="#val-c09ed">c09ed</a> : {<a href="#fld-c09ed.wavelet">wavelet</a> : family, <a href="#fld-c09ed.mode">mode</a> : border_mode, <a href="#fld-c09ed.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : detail2 list} -&gt; Tensor.f64
  val <a href="#val-nag_waverec_2d">nag_waverec_2d</a> : {<a href="#fld-nag_waverec_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_waverec_2d.mode">mode</a> : border_mode, <a href="#fld-nag_waverec_2d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : detail2 list} -&gt; Tensor.f64
  val <a href="#val-c09ee">c09ee</a> : {<a href="#fld-c09ee.wavelet">wavelet</a> : family, <a href="#fld-c09ee.level">level</a> : int option, <a href="#fld-c09ee.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : detail2 list}
  val <a href="#val-nag_modwt_2d">nag_modwt_2d</a> : {<a href="#fld-nag_modwt_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_modwt_2d.level">level</a> : int option, <a href="#fld-nag_modwt_2d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; {cA : Tensor.f64, details : detail2 list}
  val <a href="#val-c09ef">c09ef</a> : {<a href="#fld-c09ef.wavelet">wavelet</a> : family, <a href="#fld-c09ef.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : detail2 list} -&gt; Tensor.f64
  val <a href="#val-nag_imodwt_2d">nag_imodwt_2d</a> : {<a href="#fld-nag_imodwt_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_imodwt_2d.limits">limits</a> : FftError.limits} -&gt; {cA : Tensor.f64, details : detail2 list} -&gt; Tensor.f64
  val <a href="#val-c09fa">c09fa</a> : {<a href="#fld-c09fa.wavelet">wavelet</a> : family, <a href="#fld-c09fa.mode">mode</a> : border_mode, <a href="#fld-c09fa.limits">limits</a> : FftError.limits} -&gt; 'a Tensor.t -&gt; 'a dwt3_coeffs
  val <a href="#val-nag_dwt_3d">nag_dwt_3d</a> : {<a href="#fld-nag_dwt_3d.wavelet">wavelet</a> : family, <a href="#fld-nag_dwt_3d.mode">mode</a> : border_mode, <a href="#fld-nag_dwt_3d.limits">limits</a> : FftError.limits} -&gt; 'a Tensor.t -&gt; 'a dwt3_coeffs
  val <a href="#val-c09fb">c09fb</a> : {<a href="#fld-c09fb.wavelet">wavelet</a> : family, <a href="#fld-c09fb.mode">mode</a> : border_mode, <a href="#fld-c09fb.limits">limits</a> : FftError.limits} -&gt; {
    aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option,
    daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option
  } -&gt; 'a Tensor.t
  val <a href="#val-nag_idwt_3d">nag_idwt_3d</a> : {<a href="#fld-nag_idwt_3d.wavelet">wavelet</a> : family, <a href="#fld-nag_idwt_3d.mode">mode</a> : border_mode, <a href="#fld-nag_idwt_3d.limits">limits</a> : FftError.limits} -&gt; {
    aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option,
    daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option
  } -&gt; 'a Tensor.t
  val <a href="#val-c09fc">c09fc</a> : {<a href="#fld-c09fc.wavelet">wavelet</a> : family, <a href="#fld-c09fc.mode">mode</a> : border_mode, <a href="#fld-c09fc.level">level</a> : int option, <a href="#fld-c09fc.limits">limits</a> : FftError.limits} -&gt; 'a Tensor.t -&gt; {aaa : 'a Tensor.t, details : 'a detail3 list}
  val <a href="#val-nag_wavedec_3d">nag_wavedec_3d</a> : {<a href="#fld-nag_wavedec_3d.wavelet">wavelet</a> : family, <a href="#fld-nag_wavedec_3d.mode">mode</a> : border_mode, <a href="#fld-nag_wavedec_3d.level">level</a> : int option, <a href="#fld-nag_wavedec_3d.limits">limits</a> : FftError.limits} -&gt; 'a Tensor.t -&gt; {aaa : 'a Tensor.t, details : 'a detail3 list}
  val <a href="#val-c09fd">c09fd</a> : {<a href="#fld-c09fd.wavelet">wavelet</a> : family, <a href="#fld-c09fd.mode">mode</a> : border_mode, <a href="#fld-c09fd.limits">limits</a> : FftError.limits} -&gt; {aaa : 'a Tensor.t, details : 'a detail3 list} -&gt; 'a Tensor.t
  val <a href="#val-nag_waverec_3d">nag_waverec_3d</a> : {<a href="#fld-nag_waverec_3d.wavelet">wavelet</a> : family, <a href="#fld-nag_waverec_3d.mode">mode</a> : border_mode, <a href="#fld-nag_waverec_3d.limits">limits</a> : FftError.limits} -&gt; {aaa : 'a Tensor.t, details : 'a detail3 list} -&gt; 'a Tensor.t
  val <a href="#val-c09ga">c09ga</a> : {<a href="#fld-c09ga.wavelet">wavelet</a> : family, <a href="#fld-c09ga.mode">mode</a> : border_mode, <a href="#fld-c09ga.maxlevel">maxLevel</a> : int option, <a href="#fld-c09ga.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; wp2_tree
  val <a href="#val-nag_wpdec_2d">nag_wpdec_2d</a> : {<a href="#fld-nag_wpdec_2d.wavelet">wavelet</a> : family, <a href="#fld-nag_wpdec_2d.mode">mode</a> : border_mode, <a href="#fld-nag_wpdec_2d.maxlevel">maxLevel</a> : int option, <a href="#fld-nag_wpdec_2d.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 -&gt; wp2_tree
  val <a href="#val-c09gb">c09gb</a> : wp2_tree -&gt; Tensor.f64
  val <a href="#val-nag_wprec_2d">nag_wprec_2d</a> : wp2_tree -&gt; Tensor.f64
  val <a href="#val-c09gc">c09gc</a> : wp2_tree -&gt; entropy_kind -&gt; string list
  val <a href="#val-nag_wp_best_basis_2d">nag_wp_best_basis_2d</a> : wp2_tree -&gt; entropy_kind -&gt; string list
  val <a href="#val-c09ha">c09ha</a> : Tensor.i64 -&gt; {<a href="#fld-c09ha.approx">approx</a> : Tensor.i64, <a href="#fld-c09ha.detail">detail</a> : Tensor.i64}
  val <a href="#val-nag_lifting_forward_53">nag_lifting_forward_53</a> : Tensor.i64 -&gt; {<a href="#fld-nag_lifting_forward_53.approx">approx</a> : Tensor.i64, <a href="#fld-nag_lifting_forward_53.detail">detail</a> : Tensor.i64}
  val <a href="#val-c09hb">c09hb</a> : {<a href="#fld-c09hb.approx">approx</a> : Tensor.i64, <a href="#fld-c09hb.detail">detail</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-nag_lifting_inverse_53">nag_lifting_inverse_53</a> : {<a href="#fld-nag_lifting_inverse_53.approx">approx</a> : Tensor.i64, <a href="#fld-nag_lifting_inverse_53.detail">detail</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-c09hc">c09hc</a> : Tensor.i64 -&gt; {<a href="#fld-c09hc.approx">approx</a> : Tensor.i64, <a href="#fld-c09hc.detail">detail</a> : Tensor.i64}
  val <a href="#val-nag_lifting_forward_97">nag_lifting_forward_97</a> : Tensor.i64 -&gt; {<a href="#fld-nag_lifting_forward_97.approx">approx</a> : Tensor.i64, <a href="#fld-nag_lifting_forward_97.detail">detail</a> : Tensor.i64}
  val <a href="#val-c09hd">c09hd</a> : {<a href="#fld-c09hd.approx">approx</a> : Tensor.i64, <a href="#fld-c09hd.detail">detail</a> : Tensor.i64} -&gt; Tensor.i64
  val <a href="#val-nag_lifting_inverse_97">nag_lifting_inverse_97</a> : {<a href="#fld-nag_lifting_inverse_97.approx">approx</a> : Tensor.i64, <a href="#fld-nag_lifting_inverse_97.detail">detail</a> : Tensor.i64} -&gt; Tensor.i64
end
</pre>

### <a name="type-family"></a>`family`

```sml
type family = Wavelet.family
```

Discrete wavelet family ([`Wavelet.family`](../../../fft/sig/WAVELET.md#type-family), including [`Wavelet.Beylkin`](../../../fft/sig/WAVELET.md#con-beylkin)).

### <a name="type-border_mode"></a>`border_mode`

```sml
type border_mode = Wavelet.border_mode
```

Signal boundary extension mode ([`Wavelet.border_mode`](../../../fft/sig/WAVELET.md#type-border_mode)).

### <a name="type-cwt_wavelet"></a>`cwt_wavelet`

```sml
type cwt_wavelet = Wavelet.cwt_wavelet
```

Continuous wavelet family ([`Wavelet.cwt_wavelet`](../../../fft/sig/WAVELET.md#type-cwt_wavelet)).

### <a name="type-filter_bank"></a>`filter_bank`

```sml
type filter_bank = Wavelet.filter_bank
```

Resolved 4-filter analysis/synthesis bank ([`Wavelet.filter_bank`](../../../fft/sig/WAVELET.md#type-filter_bank)).

### <a name="type-dwt2_coeffs"></a>`dwt2_coeffs`

```sml
type dwt2_coeffs = Wavelet.dwt2_coeffs
```

2-D DWT subbands ([`Wavelet.dwt2_coeffs`](../../../fft/sig/WAVELET.md#type-dwt2_coeffs)).

### <a name="type-detail2"></a>`detail2`

```sml
type detail2 = Wavelet.detail2
```

2-D detail subbands ([`Wavelet.detail2`](../../../fft/sig/WAVELET.md#type-detail2)).

### <a name="type-dwt3_coeffs"></a>`dwt3_coeffs`

```sml
type 'a dwt3_coeffs = 'a Wavelet.dwt3_coeffs
```

3-D DWT subbands (`'a Wavelet.dwt3_coeffs`).

### <a name="type-detail3"></a>`detail3`

```sml
type 'a detail3 = 'a Wavelet.detail3
```

3-D detail subbands (`'a Wavelet.detail3`).

### <a name="type-wp2_tree"></a>`wp2_tree`

```sml
type wp2_tree = Wavelet.wp2_tree
```

2-D quadtree wavelet packet handle ([`Wavelet.wp2_tree`](../../../fft/sig/WAVELET.md#type-wp2_tree)).

### <a name="type-entropy_kind"></a>`entropy_kind`

```sml
type entropy_kind = Wavelet.entropy_kind
```

Packet cost entropy selector ([`Wavelet.entropy_kind`](../../../fft/sig/WAVELET.md#type-entropy_kind)).

## Filter Banks &amp; Continuous Wavelet Transform

### <a name="val-c09aa"></a>`c09aa`

```sml
val c09aa : family -> filter_bank
```

`c09aa fam` returns the 4-filter decomposition/reconstruction bank for `fam` (including `Beylkin`).

**Equivalents** NAG [`c09aa`](#val-c09aa) ([`nag_wavelet_filters`](#val-nag_wavelet_filters)); [`Wavelet.filters`](../../../fft/sig/WAVELET.md#val-filters).

### <a name="val-nag_wavelet_filters"></a>`nag_wavelet_filters`

```sml
val nag_wavelet_filters : family -> filter_bank
```

`nag_wavelet_filters fam` returns wavelet filter bank ([`c09aa`](#val-c09aa)).

### <a name="val-c09ba"></a>`c09ba`

```sml
val c09ba : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits} -> Tensor.f64 -> {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}
```

`c09ba opts x` computes the 1-D FFT-accelerated Continuous Wavelet Transform of `x`.

**Equivalents** NAG [`c09ba`](#val-c09ba) ([`nag_cwt_1d`](#val-nag_cwt_1d)); [`Wavelet.cwt`](../../../fft/sig/WAVELET.md#val-cwt).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ba.wavelet"></a>`wavelet` | `cwt_wavelet` |  |
| <a name="fld-c09ba.scales"></a>`scales` | `Tensor.f64` |  |
| <a name="fld-c09ba.dt"></a>`dt` | `real` |  |
| <a name="fld-c09ba.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_cwt_1d"></a>`nag_cwt_1d`

```sml
val nag_cwt_1d : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits} -> Tensor.f64 -> {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}
```

`nag_cwt_1d opts x` computes 1-D CWT ([`c09ba`](#val-c09ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_cwt_1d.wavelet"></a>`wavelet` | `cwt_wavelet` |  |
| <a name="fld-nag_cwt_1d.scales"></a>`scales` | `Tensor.f64` |  |
| <a name="fld-nag_cwt_1d.dt"></a>`dt` | `real` |  |
| <a name="fld-nag_cwt_1d.limits"></a>`limits` | `FftError.limits` |  |

## 1-D DWT, Multilevel DWT &amp; MODWT

### <a name="val-c09ca"></a>`c09ca`

```sml
val c09ca : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}
```

`c09ca opts x` computes the single-level 1-D DWT of `x`.

**Equivalents** NAG [`c09ca`](#val-c09ca) ([`nag_dwt_1d`](#val-nag_dwt_1d)); [`Wavelet.dwt`](../../../fft/sig/WAVELET.md#val-dwt).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ca.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ca.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09ca.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_dwt_1d"></a>`nag_dwt_1d`

```sml
val nag_dwt_1d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}
```

`nag_dwt_1d opts x` computes single-level 1-D DWT ([`c09ca`](#val-c09ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dwt_1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_dwt_1d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_dwt_1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09cb"></a>`c09cb`

```sml
val c09cb : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64
```

`c09cb opts coeffs` computes the single-level 1-D inverse DWT.

**Equivalents** NAG [`c09cb`](#val-c09cb) ([`nag_idwt_1d`](#val-nag_idwt_1d)); [`Wavelet.idwt`](../../../fft/sig/WAVELET.md#val-idwt).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09cb.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09cb.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09cb.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_idwt_1d"></a>`nag_idwt_1d`

```sml
val nag_idwt_1d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64
```

`nag_idwt_1d opts coeffs` computes single-level 1-D inverse DWT ([`c09cb`](#val-c09cb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_idwt_1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_idwt_1d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_idwt_1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09cc"></a>`c09cc`

```sml
val c09cc : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64 list
```

`c09cc opts x` computes the multilevel 1-D DWT of `x`.

**Equivalents** NAG [`c09cc`](#val-c09cc) ([`nag_wavedec_1d`](#val-nag_wavedec_1d)); [`Wavelet.wavedec`](../../../fft/sig/WAVELET.md#val-wavedec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09cc.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09cc.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09cc.level"></a>`level` | `int option` |  |
| <a name="fld-c09cc.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_wavedec_1d"></a>`nag_wavedec_1d`

```sml
val nag_wavedec_1d : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64 list
```

`nag_wavedec_1d opts x` computes multilevel 1-D DWT ([`c09cc`](#val-c09cc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_wavedec_1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_wavedec_1d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_wavedec_1d.level"></a>`level` | `int option` |  |
| <a name="fld-nag_wavedec_1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09cd"></a>`c09cd`

```sml
val c09cd : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 list -> Tensor.f64
```

`c09cd opts coeffs` reconstructs a 1-D signal from multilevel DWT coefficients.

**Equivalents** NAG [`c09cd`](#val-c09cd) ([`nag_waverec_1d`](#val-nag_waverec_1d)); [`Wavelet.waverec`](../../../fft/sig/WAVELET.md#val-waverec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09cd.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09cd.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09cd.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_waverec_1d"></a>`nag_waverec_1d`

```sml
val nag_waverec_1d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 list -> Tensor.f64
```

`nag_waverec_1d opts coeffs` reconstructs multilevel 1-D DWT ([`c09cd`](#val-c09cd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_waverec_1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_waverec_1d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_waverec_1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09da"></a>`c09da`

```sml
val c09da : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : Tensor.f64 list}
```

`c09da opts x` computes the 1-D Maximal Overlap DWT (`MODWT`) of `x`.

**Equivalents** NAG [`c09da`](#val-c09da) ([`nag_modwt_1d`](#val-nag_modwt_1d)); [`Wavelet.modwt1d`](../../../fft/sig/WAVELET.md#val-modwt1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09da.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09da.level"></a>`level` | `int option` |  |
| <a name="fld-c09da.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_modwt_1d"></a>`nag_modwt_1d`

```sml
val nag_modwt_1d : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : Tensor.f64 list}
```

`nag_modwt_1d opts x` computes 1-D MODWT ([`c09da`](#val-c09da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_modwt_1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_modwt_1d.level"></a>`level` | `int option` |  |
| <a name="fld-nag_modwt_1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09db"></a>`c09db`

```sml
val c09db : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : Tensor.f64 list} -> Tensor.f64
```

`c09db opts coeffs` inverts a 1-D MODWT decomposition.

**Equivalents** NAG [`c09db`](#val-c09db) ([`nag_imodwt_1d`](#val-nag_imodwt_1d)); [`Wavelet.imodwt1d`](../../../fft/sig/WAVELET.md#val-imodwt1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09db.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09db.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_imodwt_1d"></a>`nag_imodwt_1d`

```sml
val nag_imodwt_1d : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : Tensor.f64 list} -> Tensor.f64
```

`nag_imodwt_1d opts coeffs` inverts 1-D MODWT ([`c09db`](#val-c09db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_imodwt_1d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_imodwt_1d.limits"></a>`limits` | `FftError.limits` |  |

## 2-D DWT, Multilevel DWT &amp; MODWT

### <a name="val-c09ea"></a>`c09ea`

```sml
val c09ea : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs
```

`c09ea opts x` computes the single-level 2-D separable DWT of `x`.

**Equivalents** NAG [`c09ea`](#val-c09ea) ([`nag_dwt_2d`](#val-nag_dwt_2d)); [`Wavelet.dwt2`](../../../fft/sig/WAVELET.md#val-dwt2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ea.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ea.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09ea.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_dwt_2d"></a>`nag_dwt_2d`

```sml
val nag_dwt_2d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs
```

`nag_dwt_2d opts x` computes single-level 2-D DWT ([`c09ea`](#val-c09ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dwt_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_dwt_2d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_dwt_2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09eb"></a>`c09eb`

```sml
val c09eb : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64
```

`c09eb opts coeffs` computes the single-level 2-D inverse DWT.

**Equivalents** NAG [`c09eb`](#val-c09eb) ([`nag_idwt_2d`](#val-nag_idwt_2d)); [`Wavelet.idwt2`](../../../fft/sig/WAVELET.md#val-idwt2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09eb.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09eb.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09eb.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_idwt_2d"></a>`nag_idwt_2d`

```sml
val nag_idwt_2d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64
```

`nag_idwt_2d opts coeffs` computes single-level 2-D inverse DWT ([`c09eb`](#val-c09eb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_idwt_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_idwt_2d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_idwt_2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09ec"></a>`c09ec`

```sml
val c09ec : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}
```

`c09ec opts x` computes the multilevel 2-D DWT of `x`.

**Equivalents** NAG [`c09ec`](#val-c09ec) ([`nag_wavedec_2d`](#val-nag_wavedec_2d)); [`Wavelet.wavedec2`](../../../fft/sig/WAVELET.md#val-wavedec2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ec.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ec.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09ec.level"></a>`level` | `int option` |  |
| <a name="fld-c09ec.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_wavedec_2d"></a>`nag_wavedec_2d`

```sml
val nag_wavedec_2d : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}
```

`nag_wavedec_2d opts x` computes multilevel 2-D DWT ([`c09ec`](#val-c09ec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_wavedec_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_wavedec_2d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_wavedec_2d.level"></a>`level` | `int option` |  |
| <a name="fld-nag_wavedec_2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09ed"></a>`c09ed`

```sml
val c09ed : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64
```

`c09ed opts coeffs` reconstructs a 2-D image from multilevel DWT coefficients.

**Equivalents** NAG [`c09ed`](#val-c09ed) ([`nag_waverec_2d`](#val-nag_waverec_2d)); [`Wavelet.waverec2`](../../../fft/sig/WAVELET.md#val-waverec2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ed.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ed.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09ed.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_waverec_2d"></a>`nag_waverec_2d`

```sml
val nag_waverec_2d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64
```

`nag_waverec_2d opts coeffs` reconstructs multilevel 2-D DWT ([`c09ed`](#val-c09ed)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_waverec_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_waverec_2d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_waverec_2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09ee"></a>`c09ee`

```sml
val c09ee : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}
```

`c09ee opts x` computes the 2-D Maximal Overlap DWT (`MODWT`) of `x`.

**Equivalents** NAG [`c09ee`](#val-c09ee) ([`nag_modwt_2d`](#val-nag_modwt_2d)); [`Wavelet.modwt2d`](../../../fft/sig/WAVELET.md#val-modwt2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ee.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ee.level"></a>`level` | `int option` |  |
| <a name="fld-c09ee.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_modwt_2d"></a>`nag_modwt_2d`

```sml
val nag_modwt_2d : {wavelet : family, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}
```

`nag_modwt_2d opts x` computes 2-D MODWT ([`c09ee`](#val-c09ee)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_modwt_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_modwt_2d.level"></a>`level` | `int option` |  |
| <a name="fld-nag_modwt_2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09ef"></a>`c09ef`

```sml
val c09ef : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64
```

`c09ef opts coeffs` inverts a 2-D MODWT decomposition.

**Equivalents** NAG [`c09ef`](#val-c09ef) ([`nag_imodwt_2d`](#val-nag_imodwt_2d)); [`Wavelet.imodwt2d`](../../../fft/sig/WAVELET.md#val-imodwt2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ef.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ef.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_imodwt_2d"></a>`nag_imodwt_2d`

```sml
val nag_imodwt_2d : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64
```

`nag_imodwt_2d opts coeffs` inverts 2-D MODWT ([`c09ef`](#val-c09ef)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_imodwt_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_imodwt_2d.limits"></a>`limits` | `FftError.limits` |  |

## 3-D DWT &amp; Multilevel DWT (\`c09fa\`-\`c09fd\`)

### <a name="val-c09fa"></a>`c09fa`

```sml
val c09fa : {wavelet : family, mode : border_mode, limits : FftError.limits} -> 'a Tensor.t -> 'a dwt3_coeffs
```

`c09fa opts x` computes the single-level 3-D separable DWT of `F64` or `F32` tensor `x`.

**Equivalents** NAG [`c09fa`](#val-c09fa) ([`nag_dwt_3d`](#val-nag_dwt_3d)); [`Wavelet.dwt3d`](../../../fft/sig/WAVELET.md#val-dwt3d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09fa.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09fa.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09fa.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_dwt_3d"></a>`nag_dwt_3d`

```sml
val nag_dwt_3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> 'a Tensor.t -> 'a dwt3_coeffs
```

`nag_dwt_3d opts x` computes single-level 3-D DWT ([`c09fa`](#val-c09fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dwt_3d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_dwt_3d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_dwt_3d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09fb"></a>`c09fb`

```sml
val c09fb : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {
  aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option,
  daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option
} -> 'a Tensor.t
```

`c09fb opts coeffs` computes the single-level 3-D inverse DWT.

**Equivalents** NAG [`c09fb`](#val-c09fb) ([`nag_idwt_3d`](#val-nag_idwt_3d)); [`Wavelet.idwt3d`](../../../fft/sig/WAVELET.md#val-idwt3d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09fb.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09fb.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09fb.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_idwt_3d"></a>`nag_idwt_3d`

```sml
val nag_idwt_3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {
  aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option,
  daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option
} -> 'a Tensor.t
```

`nag_idwt_3d opts coeffs` computes single-level 3-D inverse DWT ([`c09fb`](#val-c09fb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_idwt_3d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_idwt_3d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_idwt_3d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09fc"></a>`c09fc`

```sml
val c09fc : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}
```

`c09fc opts x` computes the multilevel 3-D DWT of `F64` or `F32` tensor `x`.

**Equivalents** NAG [`c09fc`](#val-c09fc) ([`nag_wavedec_3d`](#val-nag_wavedec_3d)); [`Wavelet.wavedec3`](../../../fft/sig/WAVELET.md#val-wavedec3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09fc.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09fc.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09fc.level"></a>`level` | `int option` |  |
| <a name="fld-c09fc.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_wavedec_3d"></a>`nag_wavedec_3d`

```sml
val nag_wavedec_3d : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}
```

`nag_wavedec_3d opts x` computes multilevel 3-D DWT ([`c09fc`](#val-c09fc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_wavedec_3d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_wavedec_3d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_wavedec_3d.level"></a>`level` | `int option` |  |
| <a name="fld-nag_wavedec_3d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09fd"></a>`c09fd`

```sml
val c09fd : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t
```

`c09fd opts coeffs` reconstructs a 3-D tensor from multilevel DWT coefficients.

**Equivalents** NAG [`c09fd`](#val-c09fd) ([`nag_waverec_3d`](#val-nag_waverec_3d)); [`Wavelet.waverec3`](../../../fft/sig/WAVELET.md#val-waverec3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09fd.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09fd.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09fd.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_waverec_3d"></a>`nag_waverec_3d`

```sml
val nag_waverec_3d : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t
```

`nag_waverec_3d opts coeffs` reconstructs multilevel 3-D DWT ([`c09fd`](#val-c09fd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_waverec_3d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_waverec_3d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_waverec_3d.limits"></a>`limits` | `FftError.limits` |  |

## 2-D Quadtree Wavelet Packets &amp; Sweldens Integer Lifting

### <a name="val-c09ga"></a>`c09ga`

```sml
val c09ga : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp2_tree
```

`c09ga opts x` builds a 2-D quadtree wavelet packet decomposition of `x`.

**Equivalents** [`Wavelet.wpdec2`](../../../fft/sig/WAVELET.md#val-wpdec2).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ga.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-c09ga.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-c09ga.maxlevel"></a>`maxLevel` | `int option` |  |
| <a name="fld-c09ga.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-nag_wpdec_2d"></a>`nag_wpdec_2d`

```sml
val nag_wpdec_2d : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp2_tree
```

`nag_wpdec_2d opts x` computes 2-D wavelet packet tree ([`c09ga`](#val-c09ga)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_wpdec_2d.wavelet"></a>`wavelet` | `family` |  |
| <a name="fld-nag_wpdec_2d.mode"></a>`mode` | `border_mode` |  |
| <a name="fld-nag_wpdec_2d.maxlevel"></a>`maxLevel` | `int option` |  |
| <a name="fld-nag_wpdec_2d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-c09gb"></a>`c09gb`

```sml
val c09gb : wp2_tree -> Tensor.f64
```

`c09gb tree` reconstructs the 2-D image from quadtree `tree`.

**Equivalents** [`Wavelet.wprec2`](../../../fft/sig/WAVELET.md#val-wprec2).

### <a name="val-nag_wprec_2d"></a>`nag_wprec_2d`

```sml
val nag_wprec_2d : wp2_tree -> Tensor.f64
```

`nag_wprec_2d tree` reconstructs 2-D wavelet packet tree ([`c09gb`](#val-c09gb)).

### <a name="val-c09gc"></a>`c09gc`

```sml
val c09gc : wp2_tree -> entropy_kind -> string list
```

`c09gc tree ent` selects the optimal 2-D packet basis under entropy `ent`.

**Equivalents** [`Wavelet.wpBestBasis2`](../../../fft/sig/WAVELET.md#val-wpbestbasis2).

### <a name="val-nag_wp_best_basis_2d"></a>`nag_wp_best_basis_2d`

```sml
val nag_wp_best_basis_2d : wp2_tree -> entropy_kind -> string list
```

`nag_wp_best_basis_2d tree ent` selects best 2-D packet basis ([`c09gc`](#val-c09gc)).

### <a name="val-c09ha"></a>`c09ha`

```sml
val c09ha : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}
```

`c09ha x` computes the lossless integer-to-integer CDF 5/3 lifting transform of `x`.

**Equivalents** [`Wavelet.liftingForward53`](../../../fft/sig/WAVELET.md#val-liftingforward53).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09ha.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-c09ha.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-nag_lifting_forward_53"></a>`nag_lifting_forward_53`

```sml
val nag_lifting_forward_53 : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}
```

`nag_lifting_forward_53 x` computes integer CDF 5/3 lifting ([`c09ha`](#val-c09ha)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lifting_forward_53.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-nag_lifting_forward_53.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-c09hb"></a>`c09hb`

```sml
val c09hb : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
```

`c09hb pair` inverts the lossless integer CDF 5/3 lifting transform.

**Equivalents** [`Wavelet.liftingInverse53`](../../../fft/sig/WAVELET.md#val-liftinginverse53).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09hb.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-c09hb.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-nag_lifting_inverse_53"></a>`nag_lifting_inverse_53`

```sml
val nag_lifting_inverse_53 : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
```

`nag_lifting_inverse_53 pair` inverts integer CDF 5/3 lifting ([`c09hb`](#val-c09hb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lifting_inverse_53.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-nag_lifting_inverse_53.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-c09hc"></a>`c09hc`

```sml
val c09hc : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}
```

`c09hc x` computes the lossless integer-to-integer CDF 9/7 lifting transform of `x`.

**Equivalents** [`Wavelet.liftingForward97`](../../../fft/sig/WAVELET.md#val-liftingforward97).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09hc.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-c09hc.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-nag_lifting_forward_97"></a>`nag_lifting_forward_97`

```sml
val nag_lifting_forward_97 : Tensor.i64 -> {approx : Tensor.i64, detail : Tensor.i64}
```

`nag_lifting_forward_97 x` computes integer CDF 9/7 lifting ([`c09hc`](#val-c09hc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lifting_forward_97.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-nag_lifting_forward_97.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-c09hd"></a>`c09hd`

```sml
val c09hd : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
```

`c09hd pair` inverts the lossless integer CDF 9/7 lifting transform.

**Equivalents** [`Wavelet.liftingInverse97`](../../../fft/sig/WAVELET.md#val-liftinginverse97).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c09hd.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-c09hd.detail"></a>`detail` | `Tensor.i64` |  |

### <a name="val-nag_lifting_inverse_97"></a>`nag_lifting_inverse_97`

```sml
val nag_lifting_inverse_97 : {approx : Tensor.i64, detail : Tensor.i64} -> Tensor.i64
```

`nag_lifting_inverse_97 pair` inverts integer CDF 9/7 lifting ([`c09hd`](#val-c09hd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lifting_inverse_97.approx"></a>`approx` | `Tensor.i64` |  |
| <a name="fld-nag_lifting_inverse_97.detail"></a>`detail` | `Tensor.i64` |  |

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_c09\_sig.sml; do not edit.</sub>
