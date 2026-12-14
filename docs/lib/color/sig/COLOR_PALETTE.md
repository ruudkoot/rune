# signature COLOR_PALETTE

[Color](../README.md) &rsaquo; Graphics &rsaquo; **COLOR_PALETTE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/color/color\_palette\_sig.sml](../../../../lib/color/color_palette_sig.sml) |

## Synopsis

```sml
signature COLOR_PALETTE
structure ColorPalette : COLOR_PALETTE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ColorPalette`](../str/ColorPalette.md) |  | [lib/color/color\_palette.sml](../../../../lib/color/color_palette.sml) |

Perceptual color interpolation, piecewise multi-stop color ramps, and
curated colorblind-safe and perceptually uniform scientific palettes.

[`mix`](#val-mix), [`ramp`](#val-ramp), and [`sample`](#val-sample) interpolate in [`InterpOklab`](#con-interpoklab), [`InterpOklch`](#con-interpoklch)
(shortest-arc hue with achromatic endpoint handling), [`InterpLinearRgb`](#con-interplinearrgb), or
[`InterpSrgb`](#con-interpsrgb). Categorical palettes ([`okabeIto`](#val-okabeito), [`tableau10`](#val-tableau10)) are vectors;
continuous colormaps ([`viridis`](#val-viridis), [`cividis`](#val-cividis), [`magma`](#val-magma), [`plasma`](#val-plasma), [`coolwarm`](#val-coolwarm))
are normalized `[0, 1]` stop lists.

## Contents

[Interpolation spaces](#interpolation-spaces) &middot;
[Mixing and ramps](#mixing-and-ramps) &middot;
[Curated publication palettes](#curated-publication-palettes)

## Interface

<pre>
signature COLOR_PALETTE =
sig
  datatype <a href="#type-interp_space">interp_space</a> =
      <a href="#con-interpoklab">InterpOklab</a>
    | <a href="#con-interpoklch">InterpOklch</a>
    | <a href="#con-interplinearrgb">InterpLinearRgb</a>
    | <a href="#con-interpsrgb">InterpSrgb</a>
  val <a href="#val-mix">mix</a> : interp_space -&gt; real -&gt; Color.t * Color.t -&gt; Color.t
  val <a href="#val-ramp">ramp</a> : interp_space -&gt; (real * Color.t) list -&gt; real -&gt; Color.t
  val <a href="#val-sample">sample</a> : interp_space -&gt; (real * Color.t) list -&gt; int -&gt; Color.t list
  val <a href="#val-okabeito">okabeIto</a> : Color.t vector
  val <a href="#val-tableau10">tableau10</a> : Color.t vector
  val <a href="#val-viridis">viridis</a> : (real * Color.t) list
  val <a href="#val-cividis">cividis</a> : (real * Color.t) list
  val <a href="#val-magma">magma</a> : (real * Color.t) list
  val <a href="#val-plasma">plasma</a> : (real * Color.t) list
  val <a href="#val-coolwarm">coolwarm</a> : (real * Color.t) list
end
</pre>

## Interpolation spaces

### <a name="type-interp_space"></a>`interp_space`

```sml
datatype interp_space =
    InterpOklab
  | InterpOklch
  | InterpLinearRgb
  | InterpSrgb
```

Color space in which [`mix`](#val-mix), [`ramp`](#val-ramp), and [`sample`](#val-sample) interpolate channels.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interpoklab"></a>`InterpOklab` |  | Cartesian perceptual Oklab space. |
| <a name="con-interpoklch"></a>`InterpOklch` |  | Polar Oklch with shortest-arc hue interpolation. |
| <a name="con-interplinearrgb"></a>`InterpLinearRgb` |  | Linear-light sRGB space (SVG color-interpolation linearRGB). |
| <a name="con-interpsrgb"></a>`InterpSrgb` |  | Gamma-encoded sRGB space. |

## Mixing and ramps

### <a name="val-mix"></a>`mix`

```sml
val mix : interp_space -> real -> Color.t * Color.t -> Color.t
```

`mix space t (c1, c2)` interpolates between `c1` (`t <= 0`) and `c2`
(`t >= 1`) in `space`.

In [`InterpOklch`](#con-interpoklch), hue follows the shortest arc across 0/360 degrees; if
one endpoint is achromatic (`c < 1e~6`), it inherits the other endpoint's
hue.

**Example** `Color.approxEqual 1e~6 (mix InterpOklab 0.0 (Color.black, Color.white), Color.black)`

### <a name="val-ramp"></a>`ramp`

```sml
val ramp : interp_space -> (real * Color.t) list -> real -> Color.t
```

`ramp space stops t` evaluates a piecewise-interpolated color ramp at `t`
using `space`.

Stops are sorted by position ascending; `t` below the first stop returns
the first color, `t` above the last returns the last color, and an empty
stop list returns [`Color.black`](../sig/COLOR.md#val-black).

**Example** `Color.approxEqual 1e~6 (ramp InterpSrgb [(0.0, Color.black), (1.0, Color.white)] 1.0, Color.white)`

### <a name="val-sample"></a>`sample`

```sml
val sample : interp_space -> (real * Color.t) list -> int -> Color.t list
```

`sample space stops n` draws `n` evenly spaced colors along `stops` over
`[0, 1]`.

Returns `[]` when `n <= 0`, `[ramp space stops 0.5]` when `n = 1`, and
positions `i / (n - 1)` for `i = 0 .. n - 1` when `n >= 2`.

**Example** `List.length (sample InterpOklab viridis 5) = 5`

## Curated publication palettes

### <a name="val-okabeito"></a>`okabeIto`

```sml
val okabeIto : Color.t vector
```

Okabe and Ito's 8-color colorblind-safe categorical palette: orange, sky
blue, bluish green, yellow, blue, vermilion, reddish purple, and black.

**Example** `Vector.length okabeIto = 8`

### <a name="val-tableau10"></a>`tableau10`

```sml
val tableau10 : Color.t vector
```

Tableau 10 categorical palette of 10 perceptually distinct series colors.

**Example** `Vector.length tableau10 = 10`

### <a name="val-viridis"></a>`viridis`

```sml
val viridis : (real * Color.t) list
```

Viridis perceptually uniform sequential colormap (dark purple through
teal to bright yellow), 11 normalized stops over `[0, 1]`.

**Example** `List.length viridis = 11`

### <a name="val-cividis"></a>`cividis`

```sml
val cividis : (real * Color.t) list
```

Cividis CVD-safe perceptually uniform sequential colormap (deep blue to
yellow), 11 normalized stops over `[0, 1]`.

**Example** `List.length cividis = 11`

### <a name="val-magma"></a>`magma`

```sml
val magma : (real * Color.t) list
```

Magma perceptually uniform sequential colormap (near-black through purple
and orange to pale yellow), 11 normalized stops over `[0, 1]`.

**Example** `List.length magma = 11`

### <a name="val-plasma"></a>`plasma`

```sml
val plasma : (real * Color.t) list
```

Plasma perceptually uniform sequential colormap (deep indigo through
magenta and orange to yellow), 11 normalized stops over `[0, 1]`.

**Example** `List.length plasma = 11`

### <a name="val-coolwarm"></a>`coolwarm`

```sml
val coolwarm : (real * Color.t) list
```

Moreland's cool-warm perceptually balanced diverging colormap (cool blue
through neutral light gray at `0.5` to warm red), 11 stops over `[0, 1]`.

**Example** `List.length coolwarm = 11`

---

<sub>Generated by runedoc from lib/color/color\_palette\_sig.sml; do not edit.</sub>
