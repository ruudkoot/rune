# signature COLOR_SPACE

[Color](../README.md) &rsaquo; Graphics &rsaquo; **COLOR_SPACE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/color/color\_space\_sig.sml](../../../../lib/color/color_space_sig.sml) |

## Synopsis

```sml
signature COLOR_SPACE
structure ColorSpace :> COLOR_SPACE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ColorSpace`](../str/ColorSpace.md) |  | [lib/color/color\_space.sml](../../../../lib/color/color_space.sml) |

Low-level scalar and 3x3 color-science transforms shared by `color`, `icc`, `image`, `font`, and `draw`.

Explicitly separates CSS Color 4 D50 ([`d50Css`](#val-d50css)) from ICC.1:2022-05
s15Fixed16 D50 ([`d50Icc`](#val-d50icc)) so both W3C and Little CMS bit-exact tests hold.

## Interface

<pre>
signature COLOR_SPACE =
sig
  type <a href="#type-xyz">xyz</a> = real * real * real
  type <a href="#type-mat3">mat3</a> = (real * real * real) * (real * real * real) * (real * real * real)
  val <a href="#val-d50css">d50Css</a> : xyz
  val <a href="#val-d50icc">d50Icc</a> : xyz
  val <a href="#val-d65">d65</a> : xyz
  val <a href="#val-mat3mulvec">mat3MulVec</a> : mat3 * xyz -&gt; xyz
  val <a href="#val-mat3mulmat">mat3MulMat</a> : mat3 * mat3 -&gt; mat3
  val <a href="#val-mat3invert">mat3Invert</a> : mat3 -&gt; mat3 option
  val <a href="#val-bradfordmatrix">bradfordMatrix</a> : xyz * xyz -&gt; mat3
  val <a href="#val-xytoxyz">xyToXyz</a> : real * real -&gt; xyz
  val <a href="#val-rgbprimariestod50">rgbPrimariesToD50</a> : {
    <a href="#fld-rgbprimariestod50.red">red</a> : real * real,
    <a href="#fld-rgbprimariestod50.green">green</a> : real * real,
    <a href="#fld-rgbprimariestod50.blue">blue</a> : real * real,
    <a href="#fld-rgbprimariestod50.white">white</a> : real * real,
    <a href="#fld-rgbprimariestod50.d50">d50</a> : xyz
  } -&gt; mat3
  val <a href="#val-xyztolab">xyzToLab</a> : xyz -&gt; xyz -&gt; real * real * real
  val <a href="#val-labtoxyz">labToXyz</a> : xyz -&gt; real * real * real -&gt; xyz
  val <a href="#val-srgbtolinear">srgbToLinear</a> : real -&gt; real
  val <a href="#val-lineartosrgb">linearToSrgb</a> : real -&gt; real
  val <a href="#val-srgb8tolinear">srgb8ToLinear</a> : int -&gt; real
  val <a href="#val-lineartosrgb8fast">linearToSrgb8Fast</a> : real -&gt; int
  val <a href="#val-linsrgbtooklab">linSrgbToOklab</a> : real * real * real -&gt; real * real * real
  val <a href="#val-oklabtolinsrgb">oklabToLinSrgb</a> : real * real * real -&gt; real * real * real
  val <a href="#val-devicecmyktosrgb">deviceCmykToSrgb</a> : real * real * real * real -&gt; real * real * real
  val <a href="#val-srgbtodevicecmyk">srgbToDeviceCmyk</a> : real * real * real -&gt; real * real * real * real
end
</pre>

### <a name="type-xyz"></a>`xyz`

```sml
type xyz = real * real * real
```

A 3D tristimulus vector or white point `(x, y, z)`.

### <a name="type-mat3"></a>`mat3`

```sml
type mat3 = (real * real * real) * (real * real * real) * (real * real * real)
```

A row-major 3x3 linear color matrix `((r0), (r1), (r2))`.

### <a name="val-d50css"></a>`d50Css`

```sml
val d50Css : xyz
```

CSS Color 4 D50 white point (`0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585`).

### <a name="val-d50icc"></a>`d50Icc`

```sml
val d50Icc : xyz
```

ICC.1:2022-05 D50 PCS white point (`0.96420288, 1.0, 0.82490540`).

### <a name="val-d65"></a>`d65`

```sml
val d65 : xyz
```

CIE standard illuminant D65 white point (`0.95047, 1.0, 1.08883`).

### <a name="val-mat3mulvec"></a>`mat3MulVec`

```sml
val mat3MulVec : mat3 * xyz -> xyz
```

`mat3MulVec (m, v)` multiplies 3x3 matrix `m` by 3-vector `v`.

### <a name="val-mat3mulmat"></a>`mat3MulMat`

```sml
val mat3MulMat : mat3 * mat3 -> mat3
```

`mat3MulMat (a, b)` multiplies 3x3 matrices `a` and `b`.

### <a name="val-mat3invert"></a>`mat3Invert`

```sml
val mat3Invert : mat3 -> mat3 option
```

`mat3Invert m` inverts 3x3 matrix `m`, or returns `NONE` if singular.

### <a name="val-bradfordmatrix"></a>`bradfordMatrix`

```sml
val bradfordMatrix : xyz * xyz -> mat3
```

`bradfordMatrix (srcWhite, dstWhite)` computes the Bradford chromatic adaptation matrix from `srcWhite` to `dstWhite`.

### <a name="val-xytoxyz"></a>`xyToXyz`

```sml
val xyToXyz : real * real -> xyz
```

`xyToXyz (x, y)` converts CIE xy chromaticity to XYZ with `Y = 1`.

### <a name="val-rgbprimariestod50"></a>`rgbPrimariesToD50`

```sml
val rgbPrimariesToD50 : {
  red : real * real,
  green : real * real,
  blue : real * real,
  white : real * real,
  d50 : xyz
} -> mat3
```

`rgbPrimariesToD50 spec` computes the 3x3 linear-RGB-to-XYZ-D50 matrix adapted via Bradford from `white` to `d50`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rgbprimariestod50.red"></a>`red` | `real * real` |  |
| <a name="fld-rgbprimariestod50.green"></a>`green` | `real * real` |  |
| <a name="fld-rgbprimariestod50.blue"></a>`blue` | `real * real` |  |
| <a name="fld-rgbprimariestod50.white"></a>`white` | `real * real` |  |
| <a name="fld-rgbprimariestod50.d50"></a>`d50` | `xyz` |  |

### <a name="val-xyztolab"></a>`xyzToLab`

```sml
val xyzToLab : xyz -> xyz -> real * real * real
```

`xyzToLab white (x, y, z)` converts CIE XYZ to CIE L\*a\*b\* relative to `white`.

### <a name="val-labtoxyz"></a>`labToXyz`

```sml
val labToXyz : xyz -> real * real * real -> xyz
```

`labToXyz white (l, a, b)` converts CIE L\*a\*b\* relative to `white` back to CIE XYZ.

### <a name="val-srgbtolinear"></a>`srgbToLinear`

```sml
val srgbToLinear : real -> real
```

`srgbToLinear c` applies the IEC 61966-2-1 extended sRGB EOTF (sign-preserving).

**Example** `Real.abs (ColorSpace.srgbToLinear 1.0 - 1.0) < 1.0e~12`

### <a name="val-lineartosrgb"></a>`linearToSrgb`

```sml
val linearToSrgb : real -> real
```

`linearToSrgb c` applies the IEC 61966-2-1 extended sRGB OETF (sign-preserving).

### <a name="val-srgb8tolinear"></a>`srgb8ToLinear`

```sml
val srgb8ToLinear : int -> real
```

`srgb8ToLinear b` converts an 8-bit sRGB channel `0..255` to linear light via a 256-entry LUT.

### <a name="val-lineartosrgb8fast"></a>`linearToSrgb8Fast`

```sml
val linearToSrgb8Fast : real -> int
```

`linearToSrgb8Fast c` converts linear light `c` in `[0, 1]` to 8-bit sRGB `0..255` via a fast LUT without [`Math.pow`](../../basis/sig/MATH.md#val-pow).

### <a name="val-linsrgbtooklab"></a>`linSrgbToOklab`

```sml
val linSrgbToOklab : real * real * real -> real * real * real
```

`linSrgbToOklab (r, g, b)` converts linear sRGB to Bjorn Ottosson's Oklab `(L, a, b)`.

### <a name="val-oklabtolinsrgb"></a>`oklabToLinSrgb`

```sml
val oklabToLinSrgb : real * real * real -> real * real * real
```

`oklabToLinSrgb (l, a, b)` converts Oklab `(L, a, b)` to linear sRGB `(r, g, b)`.

### <a name="val-devicecmyktosrgb"></a>`deviceCmykToSrgb`

```sml
val deviceCmykToSrgb : real * real * real * real -> real * real * real
```

`deviceCmykToSrgb (c, m, y, k)` converts naive device CMYK channels to sRGB `(r, g, b)`.

### <a name="val-srgbtodevicecmyk"></a>`srgbToDeviceCmyk`

```sml
val srgbToDeviceCmyk : real * real * real -> real * real * real * real
```

`srgbToDeviceCmyk (r, g, b)` converts sRGB channels to naive device CMYK `(c, m, y, k)`.

---

<sub>Generated by runedoc from lib/color/color\_space\_sig.sml; do not edit.</sub>
