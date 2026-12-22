# signature TENSOR_BRIDGE

[Tensor I/O &amp; Bridges](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **TENSOR_BRIDGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/tensor/io/tensor\_bridge\_sig.sml](../../../../lib/tensor/io/tensor_bridge_sig.sml) |

## Synopsis

```sml
signature TENSOR_BRIDGE
structure TensorBridge :> TENSOR_BRIDGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorBridge`](../str/TensorBridge.md) | Lossless cross-library tensor bridges between `lib/tensor` and `Image.t`, `Audio.t`, zero-copy `RelCol.col_data`, and certified `RealBall.t` / `ComplexBall.t` matrices (`BallLinAlg`). | [lib/tensor/io/tensor\_bridge.sml](../../../../lib/tensor/io/tensor_bridge.sml) |

Lossless cross-library tensor bridges between `lib/tensor` and [`Image.t`](../../image/sig/IMAGE.md#type-t),
[`Audio.t`](../../audio/sig/AUDIO.md#type-t), zero-copy [`RelCol.col_data`](../../relation/sig/REL_COL.md#type-col_data), and certified [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) /
[`ComplexBall.t`](../../math/realinf/sig/COMPLEX_BALL.md#type-t) matrices ([`BallLinAlg`](../../math/realinf/str/BallLinAlg.md)).

External equivalents: PIL/Pillow numpy.asarray(img), torchaudio / scipy.io.wavfile,
Pandas/Polars `to_numpy`, Arb/Flint matrix wrappers.

## Contents

[Image Bridges (\`lib/image\`)](#image-bridges-libimage) &middot;
[Audio Bridges (\`lib/audio\`)](#audio-bridges-libaudio) &middot;
[Relational Column Bridges (\`lib/relation\`)](#relational-column-bridges-librelation) &middot;
[Certified Ball Linear Algebra Bridges (\`lib/realinf\`)](#certified-ball-linear-algebra-bridges-librealinf)

## Interface

<pre>
signature TENSOR_BRIDGE =
sig
  datatype <a href="#type-image_axis_order">image_axis_order</a> =
      <a href="#con-hwc">Hwc</a>
    | <a href="#con-chw">Chw</a>
  val <a href="#val-fromimageu8">fromImageU8</a> : image_axis_order -&gt; Image.t -&gt; Tensor.u8
  val <a href="#val-toimageu8">toImageU8</a> : {
    <a href="#fld-toimageu8.order">order</a> : image_axis_order,
    <a href="#fld-toimageu8.colorspace">colorSpace</a> : Image.color_space,
    <a href="#fld-toimageu8.alpha">alpha</a> : Image.alpha_mode
  } -&gt; Tensor.u8 -&gt; Image.t
  val <a href="#val-fromimagef32">fromImageF32</a> : image_axis_order -&gt; Image.t -&gt; Tensor.f32
  val <a href="#val-fromimagef64">fromImageF64</a> : image_axis_order -&gt; Image.t -&gt; Tensor.f64
  val <a href="#val-fromaudiof64">fromAudioF64</a> : Audio.t -&gt; Tensor.f64
  val <a href="#val-fromaudiof32">fromAudioF32</a> : Audio.t -&gt; Tensor.f32
  val <a href="#val-toaudiof64">toAudioF64</a> : {
    <a href="#fld-toaudiof64.samplerate">sampleRate</a> : int,
    <a href="#fld-toaudiof64.layout">layout</a> : Audio.channel_layout,
    <a href="#fld-toaudiof64.packing">packing</a> : Audio.packing
  } -&gt; Tensor.f64 -&gt; Audio.t
  val <a href="#val-fromrelcolf64">fromRelColF64</a> : RelCol.col_data -&gt; Tensor.f64
  val <a href="#val-torelcolf64">toRelColF64</a> : real RelCol.col * Tensor.f64 -&gt; RelCol.col_data
  val <a href="#val-realballdtype">realBallDtype</a> : int -&gt; RealBall.t TensorDtype.dtype
  val <a href="#val-complexballdtype">complexBallDtype</a> : int -&gt; ComplexBall.t TensorDtype.dtype
  val <a href="#val-toballmat">toBallMat</a> : RealBall.t Tensor.t -&gt; BallLinAlg.real_mat
  val <a href="#val-fromballmat">fromBallMat</a> : int -&gt; BallLinAlg.real_mat -&gt; RealBall.t Tensor.t
  val <a href="#val-tocomplexballmat">toComplexBallMat</a> : ComplexBall.t Tensor.t -&gt; BallLinAlg.complex_mat
  val <a href="#val-fromcomplexballmat">fromComplexBallMat</a> : int -&gt; BallLinAlg.complex_mat -&gt; ComplexBall.t Tensor.t
end
</pre>

### <a name="type-image_axis_order"></a>`image_axis_order`

```sml
datatype image_axis_order =
    Hwc
  | Chw
```

Channel axis placement for 3-D image tensors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hwc"></a>`Hwc` |  | Height x Width x Channels (`[H, W, C]`). |
| <a name="con-chw"></a>`Chw` |  | Channels x Height x Width (`[C, H, W]`). |

## Image Bridges (\`lib/image\`)

### <a name="val-fromimageu8"></a>`fromImageU8`

```sml
val fromImageU8 : image_axis_order -> Image.t -> Tensor.u8
```

`fromImageU8 order img` converts an 8-bit [`Image.t`](../../image/sig/IMAGE.md#type-t) to `[H, W, C]` or `[C, H, W]` `u8`.

Resolves `Bgra8` to logical RGBA order and expands `Indexed8` palettes.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `UnsupportedDtype` on 16-bit or floating-point image layouts.

### <a name="val-toimageu8"></a>`toImageU8`

```sml
val toImageU8 : {
  order : image_axis_order,
  colorSpace : Image.color_space,
  alpha : Image.alpha_mode
} -> Tensor.u8 -> Image.t
```

`toImageU8 {order, colorSpace, alpha} t` converts an `[H, W, C]` or `[C, H, W]` `u8` tensor to [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidShape` or `ShapeMismatch` on invalid shape or metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimageu8.order"></a>`order` | `image_axis_order` |  |
| <a name="fld-toimageu8.colorspace"></a>`colorSpace` | `Image.color_space` |  |
| <a name="fld-toimageu8.alpha"></a>`alpha` | `Image.alpha_mode` |  |

### <a name="val-fromimagef32"></a>`fromImageF32`

```sml
val fromImageF32 : image_axis_order -> Image.t -> Tensor.f32
```

`fromImageF32 order img` converts any [`Image.t`](../../image/sig/IMAGE.md#type-t) to normalized `f32` channels.

### <a name="val-fromimagef64"></a>`fromImageF64`

```sml
val fromImageF64 : image_axis_order -> Image.t -> Tensor.f64
```

`fromImageF64 order img` converts any [`Image.t`](../../image/sig/IMAGE.md#type-t) to normalized `f64` channels.

## Audio Bridges (\`lib/audio\`)

### <a name="val-fromaudiof64"></a>`fromAudioF64`

```sml
val fromAudioF64 : Audio.t -> Tensor.f64
```

`fromAudioF64 a` extracts normalized `f64` samples (`[frames, ch]` or `[ch, frames]`).

### <a name="val-fromaudiof32"></a>`fromAudioF32`

```sml
val fromAudioF32 : Audio.t -> Tensor.f32
```

`fromAudioF32 a` extracts normalized `f32` samples (`[frames, ch]` or `[ch, frames]`).

### <a name="val-toaudiof64"></a>`toAudioF64`

```sml
val toAudioF64 : {
  sampleRate : int,
  layout : Audio.channel_layout,
  packing : Audio.packing
} -> Tensor.f64 -> Audio.t
```

`toAudioF64 {sampleRate, layout, packing} t` converts a 2-D `f64` tensor to [`Audio.t`](../../audio/sig/AUDIO.md#type-t).

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `ShapeMismatch` or `InvalidShape` on invalid rank or rate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toaudiof64.samplerate"></a>`sampleRate` | `int` |  |
| <a name="fld-toaudiof64.layout"></a>`layout` | `Audio.channel_layout` |  |
| <a name="fld-toaudiof64.packing"></a>`packing` | `Audio.packing` |  |

## Relational Column Bridges (\`lib/relation\`)

### <a name="val-fromrelcolf64"></a>`fromRelColF64`

```sml
val fromRelColF64 : RelCol.col_data -> Tensor.f64
```

`fromRelColF64 d` wraps a non-null [`RelCol.KReal`](../../relation/sig/REL_COL.md#con-kreal) column as 1-D `f64` in O(1) zero-copy.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `UnsupportedDtype` or `InvalidFormat` if non-real or nullable.

### <a name="val-torelcolf64"></a>`toRelColF64`

```sml
val toRelColF64 : real RelCol.col * Tensor.f64 -> RelCol.col_data
```

`toRelColF64 (col, t)` wraps 1-D `f64` tensor `t` as a [`RelCol.col_data`](../../relation/sig/REL_COL.md#type-col_data) in O(1) if contiguous.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `ShapeMismatch` if `t` is not 1-D.

## Certified Ball Linear Algebra Bridges (\`lib/realinf\`)

### <a name="val-realballdtype"></a>`realBallDtype`

```sml
val realBallDtype : int -> RealBall.t TensorDtype.dtype
```

`realBallDtype prec` constructs a [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) field witness operating at `prec` bits.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidShape` if `prec <= 0`.

### <a name="val-complexballdtype"></a>`complexBallDtype`

```sml
val complexBallDtype : int -> ComplexBall.t TensorDtype.dtype
```

`complexBallDtype prec` constructs a [`ComplexBall.t`](../../math/realinf/sig/COMPLEX_BALL.md#type-t) field witness operating at `prec` bits.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidShape` if `prec <= 0`.

### <a name="val-toballmat"></a>`toBallMat`

```sml
val toBallMat : RealBall.t Tensor.t -> BallLinAlg.real_mat
```

`toBallMat t` converts a non-empty 2-D [`RealBall.t`](../../math/realinf/sig/REAL_BALL.md#type-t) tensor to [`BallLinAlg.real_mat`](../../math/realinf/sig/BALL_LINALG.md#type-real_mat).

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `ShapeMismatch` or `LimitExceeded`.

### <a name="val-fromballmat"></a>`fromBallMat`

```sml
val fromBallMat : int -> BallLinAlg.real_mat -> RealBall.t Tensor.t
```

`fromBallMat prec m` converts [`BallLinAlg.real_mat`](../../math/realinf/sig/BALL_LINALG.md#type-real_mat) `m` into a 2-D tensor at precision `prec`.

### <a name="val-tocomplexballmat"></a>`toComplexBallMat`

```sml
val toComplexBallMat : ComplexBall.t Tensor.t -> BallLinAlg.complex_mat
```

`toComplexBallMat t` converts a non-empty 2-D [`ComplexBall.t`](../../math/realinf/sig/COMPLEX_BALL.md#type-t) tensor to [`BallLinAlg.complex_mat`](../../math/realinf/sig/BALL_LINALG.md#type-complex_mat).

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `ShapeMismatch` or `LimitExceeded`.

### <a name="val-fromcomplexballmat"></a>`fromComplexBallMat`

```sml
val fromComplexBallMat : int -> BallLinAlg.complex_mat -> ComplexBall.t Tensor.t
```

`fromComplexBallMat prec m` converts [`BallLinAlg.complex_mat`](../../math/realinf/sig/BALL_LINALG.md#type-complex_mat) `m` into a 2-D tensor at precision `prec`.

---

<sub>Generated by runedoc from lib/tensor/io/tensor\_bridge\_sig.sml; do not edit.</sub>
