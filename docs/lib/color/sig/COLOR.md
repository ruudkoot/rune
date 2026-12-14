# signature COLOR

[Color](../README.md) &rsaquo; Graphics &rsaquo; **COLOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/color/color\_sig.sml](../../../../lib/color/color_sig.sml) |

## Synopsis

```sml
signature COLOR
structure Color :> COLOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Color`](../str/Color.md) |  | [lib/color/color.sml](../../../../lib/color/color.sml) |

CSS Color Level 3 and Level 4 color spaces, conversions, lexical parsing,
profile-aware formatting, and WCAG 2.1 contrast metrics.

Values of type [`t`](#type-t) are immutable colors stored in extended sRGB with an
alpha channel clamped to `[0, 1]`, preserving wide-gamut conversions across
`LinearRGB`, `CIE XYZ D65`, `CIE Lab` and `LCH` (D50), `Oklab`, and `Oklch`.
All formatters emit ASCII `-` rather than SML `~` for negative numbers.

## Contents

[Types](#types) &middot;
[Comparison](#comparison) &middot;
[Constructors](#constructors) &middot;
[Conversions](#conversions) &middot;
[Alpha](#alpha) &middot;
[Named colors](#named-colors) &middot;
[Parsing and formatting](#parsing-and-formatting) &middot;
[WCAG 2.1 accessibility](#wcag-21-accessibility) &middot;
[Common constants](#common-constants)

## Interface

<pre>
signature COLOR =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-srgb">srgb</a> = {<a href="#fld-srgb.r">r</a> : real, <a href="#fld-srgb.g">g</a> : real, <a href="#fld-srgb.b">b</a> : real, <a href="#fld-srgb.a">a</a> : real}
  type <a href="#type-srgb8">srgb8</a> = {<a href="#fld-srgb8.r">r</a> : Word8.word, <a href="#fld-srgb8.g">g</a> : Word8.word, <a href="#fld-srgb8.b">b</a> : Word8.word, <a href="#fld-srgb8.a">a</a> : Word8.word}
  type <a href="#type-linear_rgb">linear_rgb</a> = {<a href="#fld-linear_rgb.r">r</a> : real, <a href="#fld-linear_rgb.g">g</a> : real, <a href="#fld-linear_rgb.b">b</a> : real, <a href="#fld-linear_rgb.a">a</a> : real}
  type <a href="#type-hsl">hsl</a> = {<a href="#fld-hsl.h">h</a> : real, <a href="#fld-hsl.s">s</a> : real, <a href="#fld-hsl.l">l</a> : real, <a href="#fld-hsl.a">a</a> : real}
  type <a href="#type-hwb">hwb</a> = {<a href="#fld-hwb.h">h</a> : real, <a href="#fld-hwb.w">w</a> : real, <a href="#fld-hwb.b">b</a> : real, <a href="#fld-hwb.a">a</a> : real}
  type <a href="#type-xyz_d65">xyz_d65</a> = {<a href="#fld-xyz_d65.x">x</a> : real, <a href="#fld-xyz_d65.y">y</a> : real, <a href="#fld-xyz_d65.z">z</a> : real, <a href="#fld-xyz_d65.a">a</a> : real}
  type <a href="#type-lab">lab</a> = {<a href="#fld-lab.l">l</a> : real, <a href="#fld-lab.a">a</a> : real, <a href="#fld-lab.b">b</a> : real, <a href="#fld-lab.alpha">alpha</a> : real}
  type <a href="#type-lch">lch</a> = {<a href="#fld-lch.l">l</a> : real, <a href="#fld-lch.c">c</a> : real, <a href="#fld-lch.h">h</a> : real, <a href="#fld-lch.a">a</a> : real}
  type <a href="#type-oklab">oklab</a> = {<a href="#fld-oklab.l">l</a> : real, <a href="#fld-oklab.a">a</a> : real, <a href="#fld-oklab.b">b</a> : real, <a href="#fld-oklab.alpha">alpha</a> : real}
  type <a href="#type-oklch">oklch</a> = {<a href="#fld-oklch.l">l</a> : real, <a href="#fld-oklch.c">c</a> : real, <a href="#fld-oklch.h">h</a> : real, <a href="#fld-oklch.a">a</a> : real}
  type <a href="#type-cmyk">cmyk</a> = {<a href="#fld-cmyk.c">c</a> : real, <a href="#fld-cmyk.m">m</a> : real, <a href="#fld-cmyk.y">y</a> : real, <a href="#fld-cmyk.k">k</a> : real, <a href="#fld-cmyk.a">a</a> : real}
  val <a href="#val-approxequal">approxEqual</a> : real -&gt; t * t -&gt; bool
  val <a href="#val-fromsrgb">fromSrgb</a> : srgb -&gt; t
  val <a href="#val-fromrgb8">fromRgb8</a> : int * int * int -&gt; t
  val <a href="#val-fromrgba8">fromRgba8</a> : int * int * int * real -&gt; t
  val <a href="#val-fromlinearrgb">fromLinearRgb</a> : linear_rgb -&gt; t
  val <a href="#val-fromhsl">fromHsl</a> : hsl -&gt; t
  val <a href="#val-fromhwb">fromHwb</a> : hwb -&gt; t
  val <a href="#val-fromxyzd65">fromXyzD65</a> : xyz_d65 -&gt; t
  val <a href="#val-fromlab">fromLab</a> : lab -&gt; t
  val <a href="#val-fromlch">fromLch</a> : lch -&gt; t
  val <a href="#val-fromoklab">fromOklab</a> : oklab -&gt; t
  val <a href="#val-fromoklch">fromOklch</a> : oklch -&gt; t
  val <a href="#val-fromcmyk">fromCmyk</a> : cmyk -&gt; t
  val <a href="#val-tosrgb">toSrgb</a> : t -&gt; srgb
  val <a href="#val-tosrgb8">toSrgb8</a> : t -&gt; srgb8
  val <a href="#val-tolinearrgb">toLinearRgb</a> : t -&gt; linear_rgb
  val <a href="#val-tohsl">toHsl</a> : t -&gt; hsl
  val <a href="#val-tohwb">toHwb</a> : t -&gt; hwb
  val <a href="#val-toxyzd65">toXyzD65</a> : t -&gt; xyz_d65
  val <a href="#val-tolab">toLab</a> : t -&gt; lab
  val <a href="#val-tolch">toLch</a> : t -&gt; lch
  val <a href="#val-tooklab">toOklab</a> : t -&gt; oklab
  val <a href="#val-tooklch">toOklch</a> : t -&gt; oklch
  val <a href="#val-tocmyk">toCmyk</a> : t -&gt; cmyk
  val <a href="#val-alpha">alpha</a> : t -&gt; real
  val <a href="#val-withalpha">withAlpha</a> : real -&gt; t -&gt; t
  val <a href="#val-named">named</a> : string -&gt; t option
  val <a href="#val-namedlist">namedList</a> : (string * t) list
  val <a href="#val-fromhex">fromHex</a> : string -&gt; t option
  val <a href="#val-parse">parse</a> : string -&gt; t option
  val <a href="#val-tohex">toHex</a> : t -&gt; string
  val <a href="#val-tohex6">toHex6</a> : t -&gt; string
  val <a href="#val-tocss3">toCss3</a> : t -&gt; string
  val <a href="#val-tocss4">toCss4</a> : t -&gt; string
  val <a href="#val-tooklchcss">toOklchCss</a> : t -&gt; string
  val <a href="#val-tosvg1_1">toSvg1_1</a> : t -&gt; {<a href="#fld-tosvg1_1.color">color</a> : string, <a href="#fld-tosvg1_1.opacity">opacity</a> : real option}
  val <a href="#val-luminance">luminance</a> : t -&gt; real
  val <a href="#val-contrastratio">contrastRatio</a> : t * t -&gt; real
  val <a href="#val-besttextcolor">bestTextColor</a> : t -&gt; t
  val <a href="#val-black">black</a> : t
  val <a href="#val-white">white</a> : t
  val <a href="#val-transparent">transparent</a> : t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable color stored canonically in extended sRGB with alpha.

### <a name="type-srgb"></a>`srgb`

```sml
type srgb = {r : real, g : real, b : real, a : real}
```

Gamma-encoded sRGB channels (`r`, `g`, `b` nominally in `[0, 1]`, extended
for wide-gamut round-trips) and alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-srgb.r"></a>`r` | `real` |  |
| <a name="fld-srgb.g"></a>`g` | `real` |  |
| <a name="fld-srgb.b"></a>`b` | `real` |  |
| <a name="fld-srgb.a"></a>`a` | `real` |  |

### <a name="type-srgb8"></a>`srgb8`

```sml
type srgb8 = {r : Word8.word, g : Word8.word, b : Word8.word, a : Word8.word}
```

Clamped 8-bit unsigned sRGB channels and alpha (`0w0`..`0w255`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-srgb8.r"></a>`r` | `Word8.word` |  |
| <a name="fld-srgb8.g"></a>`g` | `Word8.word` |  |
| <a name="fld-srgb8.b"></a>`b` | `Word8.word` |  |
| <a name="fld-srgb8.a"></a>`a` | `Word8.word` |  |

### <a name="type-linear_rgb"></a>`linear_rgb`

```sml
type linear_rgb = {r : real, g : real, b : real, a : real}
```

Linear-light sRGB channels under the IEC 61966-2-1 transfer function and
alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear_rgb.r"></a>`r` | `real` |  |
| <a name="fld-linear_rgb.g"></a>`g` | `real` |  |
| <a name="fld-linear_rgb.b"></a>`b` | `real` |  |
| <a name="fld-linear_rgb.a"></a>`a` | `real` |  |

### <a name="type-hsl"></a>`hsl`

```sml
type hsl = {h : real, s : real, l : real, a : real}
```

Cylindrical HSL coordinates: hue `h` in `[0, 360)` degrees, saturation `s`
and lightness `l` in `[0, 1]`, and alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hsl.h"></a>`h` | `real` |  |
| <a name="fld-hsl.s"></a>`s` | `real` |  |
| <a name="fld-hsl.l"></a>`l` | `real` |  |
| <a name="fld-hsl.a"></a>`a` | `real` |  |

### <a name="type-hwb"></a>`hwb`

```sml
type hwb = {h : real, w : real, b : real, a : real}
```

Cylindrical HWB coordinates: hue `h` in `[0, 360)` degrees, whiteness `w`
and blackness `b` in `[0, 1]`, and alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hwb.h"></a>`h` | `real` |  |
| <a name="fld-hwb.w"></a>`w` | `real` |  |
| <a name="fld-hwb.b"></a>`b` | `real` |  |
| <a name="fld-hwb.a"></a>`a` | `real` |  |

### <a name="type-xyz_d65"></a>`xyz_d65`

```sml
type xyz_d65 = {x : real, y : real, z : real, a : real}
```

CIE 1931 XYZ tristimulus coordinates relative to the D65 white point
(`Y = 1` for white) and alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xyz_d65.x"></a>`x` | `real` |  |
| <a name="fld-xyz_d65.y"></a>`y` | `real` |  |
| <a name="fld-xyz_d65.z"></a>`z` | `real` |  |
| <a name="fld-xyz_d65.a"></a>`a` | `real` |  |

### <a name="type-lab"></a>`lab`

```sml
type lab = {l : real, a : real, b : real, alpha : real}
```

CIE L\*a\*b\* coordinates (D50 adapted per CSS Color 4): `l` in `[0, 100]`,
opponent axes `a` and `b`, and [`alpha`](#val-alpha) in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lab.l"></a>`l` | `real` |  |
| <a name="fld-lab.a"></a>`a` | `real` |  |
| <a name="fld-lab.b"></a>`b` | `real` |  |
| <a name="fld-lab.alpha"></a>`alpha` | `real` |  |

### <a name="type-lch"></a>`lch`

```sml
type lch = {l : real, c : real, h : real, a : real}
```

Polar CIE LCH coordinates (D50): lightness `l` in `[0, 100]`, chroma
`c >= 0`, hue `h` in `[0, 360)` degrees, and alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lch.l"></a>`l` | `real` |  |
| <a name="fld-lch.c"></a>`c` | `real` |  |
| <a name="fld-lch.h"></a>`h` | `real` |  |
| <a name="fld-lch.a"></a>`a` | `real` |  |

### <a name="type-oklab"></a>`oklab`

```sml
type oklab = {l : real, a : real, b : real, alpha : real}
```

Bjorn Ottosson's perceptual Oklab coordinates: lightness `l` in `[0, 1]`,
opponent axes `a` and `b`, and [`alpha`](#val-alpha) in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-oklab.l"></a>`l` | `real` |  |
| <a name="fld-oklab.a"></a>`a` | `real` |  |
| <a name="fld-oklab.b"></a>`b` | `real` |  |
| <a name="fld-oklab.alpha"></a>`alpha` | `real` |  |

### <a name="type-oklch"></a>`oklch`

```sml
type oklch = {l : real, c : real, h : real, a : real}
```

Polar Oklch coordinates: lightness `l` in `[0, 1]`, chroma `c >= 0`, hue
`h` in `[0, 360)` degrees, and alpha `a` in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-oklch.l"></a>`l` | `real` |  |
| <a name="fld-oklch.c"></a>`c` | `real` |  |
| <a name="fld-oklch.h"></a>`h` | `real` |  |
| <a name="fld-oklch.a"></a>`a` | `real` |  |

### <a name="type-cmyk"></a>`cmyk`

```sml
type cmyk = {c : real, m : real, y : real, k : real, a : real}
```

Device CMYK channels `c`, `m`, `y`, `k` in `[0, 1]` and alpha `a` in
`[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cmyk.c"></a>`c` | `real` |  |
| <a name="fld-cmyk.m"></a>`m` | `real` |  |
| <a name="fld-cmyk.y"></a>`y` | `real` |  |
| <a name="fld-cmyk.k"></a>`k` | `real` |  |
| <a name="fld-cmyk.a"></a>`a` | `real` |  |

## Comparison

### <a name="val-approxequal"></a>`approxEqual`

```sml
val approxEqual : real -> t * t -> bool
```

`approxEqual eps (c1, c2)` is whether every sRGB and alpha channel of `c1`
and `c2` differs by at most `eps`.

**Example** `approxEqual 1e~6 (black, fromRgb8 (0, 0, 0))`

## Constructors

### <a name="val-fromsrgb"></a>`fromSrgb`

```sml
val fromSrgb : srgb -> t
```

`fromSrgb c` builds a color from extended sRGB coordinates and alpha.

**Example** `toHex (fromSrgb {r = 1.0, g = 0.0, b = 0.5, a = 1.0}) = "#ff0080"`

### <a name="val-fromrgb8"></a>`fromRgb8`

```sml
val fromRgb8 : int * int * int -> t
```

`fromRgb8 (r, g, b)` builds an opaque color from integer sRGB bytes
clamped to `0..255`.

**Example** `toHex (fromRgb8 (102, 51, 153)) = "#663399"`

### <a name="val-fromrgba8"></a>`fromRgba8`

```sml
val fromRgba8 : int * int * int * real -> t
```

`fromRgba8 (r, g, b, a)` builds a color from integer sRGB bytes clamped to
`0..255` and alpha clamped to `[0, 1]`.

**Example** `toHex (fromRgba8 (255, 0, 0, 0.0)) = "#ff000000"`

### <a name="val-fromlinearrgb"></a>`fromLinearRgb`

```sml
val fromLinearRgb : linear_rgb -> t
```

`fromLinearRgb c` converts linear-light sRGB coordinates to a color via
the IEC 61966-2-1 transfer function.

**Example** `approxEqual 1e~6 (fromLinearRgb {r = 1.0, g = 1.0, b = 1.0, a = 1.0}, white)`

### <a name="val-fromhsl"></a>`fromHsl`

```sml
val fromHsl : hsl -> t
```

`fromHsl c` converts cylindrical HSL coordinates to a color.

**Example** `toHex (fromHsl {h = 120.0, s = 1.0, l = 0.5, a = 1.0}) = "#00ff00"`

### <a name="val-fromhwb"></a>`fromHwb`

```sml
val fromHwb : hwb -> t
```

`fromHwb c` converts cylindrical HWB coordinates to a color.

**Example** `toHex (fromHwb {h = 240.0, w = 0.0, b = 0.0, a = 1.0}) = "#0000ff"`

### <a name="val-fromxyzd65"></a>`fromXyzD65`

```sml
val fromXyzD65 : xyz_d65 -> t
```

`fromXyzD65 c` converts CIE 1931 XYZ (D65) tristimulus coordinates to a
color using the CSS Color 4 matrix.

### <a name="val-fromlab"></a>`fromLab`

```sml
val fromLab : lab -> t
```

`fromLab c` converts CIE Lab (D50) coordinates to a color via Bradford
chromatic adaptation to D65.

**Example** `approxEqual 1e~4 (fromLab {l = 100.0, a = 0.0, b = 0.0, alpha = 1.0}, white)`

### <a name="val-fromlch"></a>`fromLch`

```sml
val fromLch : lch -> t
```

`fromLch c` converts polar CIE LCH (D50) coordinates to a color.

### <a name="val-fromoklab"></a>`fromOklab`

```sml
val fromOklab : oklab -> t
```

`fromOklab c` converts Oklab coordinates to a color.

**Example** `approxEqual 1e~5 (fromOklab {l = 0.0, a = 0.0, b = 0.0, alpha = 1.0}, black)`

### <a name="val-fromoklch"></a>`fromOklch`

```sml
val fromOklch : oklch -> t
```

`fromOklch c` converts polar Oklch coordinates to a color.

**Example** `approxEqual 1e~4 (fromOklch {l = 1.0, c = 0.0, h = 0.0, a = 1.0}, white)`

### <a name="val-fromcmyk"></a>`fromCmyk`

```sml
val fromCmyk : cmyk -> t
```

`fromCmyk c` converts device CMYK coordinates to a color.

**Example** `toHex (fromCmyk {c = 1.0, m = 0.0, y = 0.0, k = 0.0, a = 1.0}) = "#00ffff"`

## Conversions

### <a name="val-tosrgb"></a>`toSrgb`

```sml
val toSrgb : t -> srgb
```

`toSrgb c` returns the extended sRGB coordinates and alpha of `c`.

### <a name="val-tosrgb8"></a>`toSrgb8`

```sml
val toSrgb8 : t -> srgb8
```

`toSrgb8 c` clamps `c` to `[0, 1]` and rounds each channel to an 8-bit
unsigned byte.

**Example** `#r (toSrgb8 white) = 0w255`

### <a name="val-tolinearrgb"></a>`toLinearRgb`

```sml
val toLinearRgb : t -> linear_rgb
```

`toLinearRgb c` converts `c` to linear-light sRGB using the IEC 61966-2-1
threshold `0.04045`.

### <a name="val-tohsl"></a>`toHsl`

```sml
val toHsl : t -> hsl
```

`toHsl c` converts `c` (clamped to the sRGB gamut) to HSL.

### <a name="val-tohwb"></a>`toHwb`

```sml
val toHwb : t -> hwb
```

`toHwb c` converts `c` (clamped to the sRGB gamut) to HWB.

### <a name="val-toxyzd65"></a>`toXyzD65`

```sml
val toXyzD65 : t -> xyz_d65
```

`toXyzD65 c` converts `c` to CIE 1931 XYZ under the D65 white point.

### <a name="val-tolab"></a>`toLab`

```sml
val toLab : t -> lab
```

`toLab c` converts `c` to CIE Lab (D50) using CSS Color 4 matrices.

### <a name="val-tolch"></a>`toLch`

```sml
val toLch : t -> lch
```

`toLch c` converts `c` to polar CIE LCH (D50) with hue in `[0, 360)`.

### <a name="val-tooklab"></a>`toOklab`

```sml
val toOklab : t -> oklab
```

`toOklab c` converts `c` to Bjorn Ottosson's Oklab space.

### <a name="val-tooklch"></a>`toOklch`

```sml
val toOklch : t -> oklch
```

`toOklch c` converts `c` to polar Oklch with hue in `[0, 360)`.

### <a name="val-tocmyk"></a>`toCmyk`

```sml
val toCmyk : t -> cmyk
```

`toCmyk c` converts `c` (clamped to the sRGB gamut) to device CMYK.

## Alpha

### <a name="val-alpha"></a>`alpha`

```sml
val alpha : t -> real
```

`alpha c` returns the alpha channel of `c` in `[0, 1]`.

**Example** `Real.== (alpha transparent, 0.0)`

### <a name="val-withalpha"></a>`withAlpha`

```sml
val withAlpha : real -> t -> t
```

`withAlpha a c` returns `c` with its alpha replaced by `a` clamped to
`[0, 1]`.

**Example** `Real.== (alpha (withAlpha 0.25 black), 0.25)`

## Named colors

### <a name="val-named"></a>`named`

```sml
val named : string -> t option
```

`named name` looks up a CSS Color 4 / SVG 1.1 named color (all 148 named
colors plus `"transparent"`), case-insensitively in ASCII.

**Example** `Option.map toHex (named "RebeccaPurple") = SOME "#663399"`

### <a name="val-namedlist"></a>`namedList`

```sml
val namedList : (string * t) list
```

All 148 CSS Color 4 / SVG 1.1 named colors (`"aliceblue"` through
`"yellowgreen"`, including `"rebeccapurple"`), sorted alphabetically.

**Example** `List.length namedList = 148`

## Parsing and formatting

### <a name="val-fromhex"></a>`fromHex`

```sml
val fromHex : string -> t option
```

`fromHex s` parses a CSS hexadecimal color `#rgb`, `#rgba`, `#rrggbb`, or
`#rrggbbaa` (case-insensitive, surrounding ASCII whitespace ignored).

**Example** `Option.map toHex (fromHex "#f08") = SOME "#ff0088"`

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t option
```

`parse s` parses a CSS Color Level 3 or Level 4 color string.

Accepts hexadecimal colors, named colors and `"transparent"`, legacy
comma-separated `rgb`/`rgba`/[`hsl`](#type-hsl)/`hsla`, and modern CSS Color 4
space-separated `rgb`/`rgba`/[`hsl`](#type-hsl)/`hsla`/[`hwb`](#type-hwb)/[`lab`](#type-lab)/[`lch`](#type-lch)/[`oklab`](#type-oklab)/
[`oklch`](#type-oklch)/`color(...)` forms with optional `/ alpha` and angle units.

**Example** `Option.map toHex (parse "rgb(255 0 128 / 50%)") = SOME "#ff008080"`

### <a name="val-tohex"></a>`toHex`

```sml
val toHex : t -> string
```

`toHex c` formats `c` as lowercase `#rrggbb` when opaque or `#rrggbbaa`
when translucent.

**Example** `toHex black = "#000000" andalso toHex transparent = "#00000000"`

### <a name="val-tohex6"></a>`toHex6`

```sml
val toHex6 : t -> string
```

`toHex6 c` formats the clamped sRGB channels of `c` as lowercase `#rrggbb`,
ignoring alpha.

**Example** `toHex6 (withAlpha 0.2 white) = "#ffffff"`

### <a name="val-tocss3"></a>`toCss3`

```sml
val toCss3 : t -> string
```

`toCss3 c` formats `c` as CSS Color Level 3 (`#rrggbb` when opaque,
otherwise `rgba(r, g, b, a)`).

**Example** `toCss3 (withAlpha 0.5 (fromRgb8 (255, 0, 0))) = "rgba(255, 0, 0, 0.5)"`

### <a name="val-tocss4"></a>`toCss4`

```sml
val toCss4 : t -> string
```

`toCss4 c` formats `c` in a compact modern CSS Color Level 4 syntax that
round-trips accurately through [`parse`](#val-parse).

Uses `#rgb`, `#rrggbb`, `#rgba`, `#rrggbbaa`, or `rgb(r g b / a)` for
exact 8-bit sRGB colors, and `color(srgb r g b)` (with optional `/ a`) for
high-precision or wide-gamut values.

**Example** `toCss4 white = "#fff" andalso toCss4 transparent = "#0000"`

### <a name="val-tooklchcss"></a>`toOklchCss`

```sml
val toOklchCss : t -> string
```

`toOklchCss c` formats `c` as a CSS Color 4 `oklch(L C H)` or
`oklch(L C H / a)` expression using ASCII `-` for negative signs.

**Example** `toOklchCss black = "oklch(0 0 0)"`

### <a name="val-tosvg1_1"></a>`toSvg1_1`

```sml
val toSvg1_1 : t -> {color : string, opacity : real option}
```

`toSvg1_1 c` splits `c` into a strict SVG 1.1 `#rrggbb` paint string and an
optional opacity (`NONE` when `alpha c >= 1.0 - 1e~9`).

**Example** `#color (toSvg1_1 (withAlpha 0.5 white)) = "#ffffff"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tosvg1_1.color"></a>`color` | `string` |  |
| <a name="fld-tosvg1_1.opacity"></a>`opacity` | `real option` |  |

## WCAG 2.1 accessibility

### <a name="val-luminance"></a>`luminance`

```sml
val luminance : t -> real
```

`luminance c` returns the WCAG 2.1 relative luminance of `c` in `[0, 1]`.

**Example** `Real.== (luminance black, 0.0) andalso Real.== (luminance white, 1.0)`

### <a name="val-contrastratio"></a>`contrastRatio`

```sml
val contrastRatio : t * t -> real
```

`contrastRatio (c1, c2)` returns the symmetric WCAG 2.1 contrast ratio of
`c1` and `c2` in `[1, 21]`.

**Example** `Real.== (contrastRatio (black, white), 21.0)`

### <a name="val-besttextcolor"></a>`bestTextColor`

```sml
val bestTextColor : t -> t
```

`bestTextColor bg` returns [`black`](#val-black) or [`white`](#val-white), whichever yields the higher
WCAG 2.1 contrast ratio against `bg`.

**Example** `toHex (bestTextColor black) = "#ffffff" andalso toHex (bestTextColor white) = "#000000"`

## Common constants

### <a name="val-black"></a>`black`

```sml
val black : t
```

Opaque black (`#000000`).

### <a name="val-white"></a>`white`

```sml
val white : t
```

Opaque white (`#ffffff`).

### <a name="val-transparent"></a>`transparent`

```sml
val transparent : t
```

Fully transparent black (`rgba(0, 0, 0, 0)`).

---

<sub>Generated by runedoc from lib/color/color\_sig.sml; do not edit.</sub>
