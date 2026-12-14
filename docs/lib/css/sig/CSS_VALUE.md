# signature CSS_VALUE

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; **CSS_VALUE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_value\_sig.sml](../../../../lib/css/css_value_sig.sml) |

## Synopsis

```sml
signature CSS_VALUE
structure CssValue : CSS_VALUE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssValue`](../str/CssValue.md) |  | [lib/css/css\_value.sml](../../../../lib/css/css_value.sml) |

CSS Values and Units Level 3 and Level 4 parsing, dimensional math
evaluation (`calc`, `min`, `max`, `clamp`), formatting, and shorthand
expansion.

Supports all CSS absolute, font-relative, viewport-relative, and percentage
length units (`1in = 96px = 2.54cm = 25.4mm = 72pt = 6pc = 101.6Q`), angles,
times, frequencies, resolutions, URLs, colors (via [`Color`](../../color/str/Color.md)), numeric lists,
and shorthand expansion for SVG and core CSS properties.

## Contents

[Units and CSS-wide keywords](#units-and-css-wide-keywords) &middot;
[Math expressions and lengths](#math-expressions-and-lengths) &middot;
[Parsing, resolution, and formatting](#parsing-resolution-and-formatting) &middot;
[Shorthand expansion](#shorthand-expansion)

## Interface

<pre>
signature CSS_VALUE =
sig
  datatype <a href="#type-length_unit">length_unit</a> =
      <a href="#con-px">Px</a> | <a href="#con-pt">Pt</a> | <a href="#con-pc">Pc</a> | <a href="#con-mm">Mm</a> | <a href="#con-cm">Cm</a> | <a href="#con-in">In</a> | <a href="#con-q">Q</a>
    | <a href="#con-em">Em</a> | <a href="#con-ex">Ex</a> | <a href="#con-ch">Ch</a> | <a href="#con-rem">Rem</a> | <a href="#con-lh">Lh</a>
    | <a href="#con-vw">Vw</a> | <a href="#con-vh">Vh</a> | <a href="#con-vmin">Vmin</a> | <a href="#con-vmax">Vmax</a>
    | <a href="#con-percent">Percent</a>
  datatype <a href="#type-angle_unit">angle_unit</a> = <a href="#con-deg">Deg</a> | <a href="#con-grad">Grad</a> | <a href="#con-rad">Rad</a> | <a href="#con-turn">Turn</a>
  datatype <a href="#type-time_unit">time_unit</a> = <a href="#con-sec">Sec</a> | <a href="#con-ms">Ms</a>
  datatype <a href="#type-freq_unit">freq_unit</a> = <a href="#con-hz">Hz</a> | <a href="#con-khz">KHz</a>
  datatype <a href="#type-res_unit">res_unit</a> = <a href="#con-dpi">Dpi</a> | <a href="#con-dpcm">Dpcm</a> | <a href="#con-dppx">Dppx</a>
  datatype <a href="#type-css_wide">css_wide</a> = <a href="#con-initial">Initial</a> | <a href="#con-inherit">Inherit</a> | <a href="#con-unset">Unset</a> | <a href="#con-revert">Revert</a>
  datatype <a href="#type-calc_expr">calc_expr</a> =
      <a href="#con-calcnum">CalcNum</a> of real
    | <a href="#con-calclen">CalcLen</a> of real * length_unit
    | <a href="#con-calcangle">CalcAngle</a> of real * angle_unit
    | <a href="#con-calcadd">CalcAdd</a> of calc_expr * calc_expr
    | <a href="#con-calcsub">CalcSub</a> of calc_expr * calc_expr
    | <a href="#con-calcmul">CalcMul</a> of calc_expr * calc_expr
    | <a href="#con-calcdiv">CalcDiv</a> of calc_expr * calc_expr
    | <a href="#con-calcmin">CalcMin</a> of calc_expr list
    | <a href="#con-calcmax">CalcMax</a> of calc_expr list
    | <a href="#con-calcclamp">CalcClamp</a> of calc_expr * calc_expr * calc_expr
  datatype <a href="#type-length">length</a> =
      <a href="#con-zerolen">ZeroLen</a>
    | <a href="#con-dimlen">DimLen</a> of real * length_unit
    | <a href="#con-calclength">CalcLength</a> of calc_expr
  type <a href="#type-resolve_env">resolve_env</a> = {
    <a href="#fld-resolve_env.dpi">dpi</a> : real,
    <a href="#fld-resolve_env.fontsizepx">fontSizePx</a> : real,
    <a href="#fld-resolve_env.rootfontsizepx">rootFontSizePx</a> : real,
    <a href="#fld-resolve_env.viewportwidthpx">viewportWidthPx</a> : real,
    <a href="#fld-resolve_env.viewportheightpx">viewportHeightPx</a> : real,
    <a href="#fld-resolve_env.percentbasepx">percentBasePx</a> : real
  }
  val <a href="#val-defaultenv">defaultEnv</a> : resolve_env
  val <a href="#val-parsecsswide">parseCssWide</a> : CssSyntax.component_value list -&gt; css_wide option
  val <a href="#val-parselength">parseLength</a> : CssSyntax.component_value list -&gt; length option
  val <a href="#val-parselengthornumber">parseLengthOrNumber</a> : CssSyntax.component_value list -&gt; length option
  val <a href="#val-resolvelengthpx">resolveLengthPx</a> : resolve_env -&gt; length -&gt; real option
  val <a href="#val-formatlength">formatLength</a> : length -&gt; string
  val <a href="#val-parseangledeg">parseAngleDeg</a> : CssSyntax.component_value list -&gt; real option
  val <a href="#val-parsetimesec">parseTimeSec</a> : CssSyntax.component_value list -&gt; real option
  val <a href="#val-parseresolutiondpi">parseResolutionDpi</a> : CssSyntax.component_value list -&gt; real option
  val <a href="#val-parseurl">parseUrl</a> : CssSyntax.component_value list -&gt; string option
  val <a href="#val-parsecolor">parseColor</a> : CssSyntax.component_value list -&gt; Color.t option
  val <a href="#val-parsenumberlist">parseNumberList</a> : CssSyntax.component_value list -&gt; real list option
  val <a href="#val-expandshorthand">expandShorthand</a> : CssSyntax.declaration -&gt; CssSyntax.declaration list
end
</pre>

## Units and CSS-wide keywords

### <a name="type-length_unit"></a>`length_unit`

```sml
datatype length_unit =
    Px | Pt | Pc | Mm | Cm | In | Q
  | Em | Ex | Ch | Rem | Lh
  | Vw | Vh | Vmin | Vmax
  | Percent
```

CSS absolute, font-relative, viewport-relative, and percentage length
units.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-px"></a>`Px` |  |  |
| <a name="con-pt"></a>`Pt` |  |  |
| <a name="con-pc"></a>`Pc` |  |  |
| <a name="con-mm"></a>`Mm` |  |  |
| <a name="con-cm"></a>`Cm` |  |  |
| <a name="con-in"></a>`In` |  |  |
| <a name="con-q"></a>`Q` |  |  |
| <a name="con-em"></a>`Em` |  |  |
| <a name="con-ex"></a>`Ex` |  |  |
| <a name="con-ch"></a>`Ch` |  |  |
| <a name="con-rem"></a>`Rem` |  |  |
| <a name="con-lh"></a>`Lh` |  |  |
| <a name="con-vw"></a>`Vw` |  |  |
| <a name="con-vh"></a>`Vh` |  |  |
| <a name="con-vmin"></a>`Vmin` |  |  |
| <a name="con-vmax"></a>`Vmax` |  |  |
| <a name="con-percent"></a>`Percent` |  |  |

### <a name="type-angle_unit"></a>`angle_unit`

```sml
datatype angle_unit = Deg | Grad | Rad | Turn
```

CSS angle units (`deg`, `grad`, `rad`, `turn`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deg"></a>`Deg` |  |  |
| <a name="con-grad"></a>`Grad` |  |  |
| <a name="con-rad"></a>`Rad` |  |  |
| <a name="con-turn"></a>`Turn` |  |  |

### <a name="type-time_unit"></a>`time_unit`

```sml
datatype time_unit = Sec | Ms
```

CSS duration units (`s`, `ms`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sec"></a>`Sec` |  |  |
| <a name="con-ms"></a>`Ms` |  |  |

### <a name="type-freq_unit"></a>`freq_unit`

```sml
datatype freq_unit = Hz | KHz
```

CSS frequency units ([`Hz`](#con-hz), `kHz`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hz"></a>`Hz` |  |  |
| <a name="con-khz"></a>`KHz` |  |  |

### <a name="type-res_unit"></a>`res_unit`

```sml
datatype res_unit = Dpi | Dpcm | Dppx
```

CSS resolution units (`dpi`, `dpcm`, `dppx`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dpi"></a>`Dpi` |  |  |
| <a name="con-dpcm"></a>`Dpcm` |  |  |
| <a name="con-dppx"></a>`Dppx` |  |  |

### <a name="type-css_wide"></a>`css_wide`

```sml
datatype css_wide = Initial | Inherit | Unset | Revert
```

CSS-wide property keywords valid on every property.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-initial"></a>`Initial` |  |  |
| <a name="con-inherit"></a>`Inherit` |  |  |
| <a name="con-unset"></a>`Unset` |  |  |
| <a name="con-revert"></a>`Revert` |  |  |

## Math expressions and lengths

### <a name="type-calc_expr"></a>`calc_expr`

```sml
datatype calc_expr =
    CalcNum of real
  | CalcLen of real * length_unit
  | CalcAngle of real * angle_unit
  | CalcAdd of calc_expr * calc_expr
  | CalcSub of calc_expr * calc_expr
  | CalcMul of calc_expr * calc_expr
  | CalcDiv of calc_expr * calc_expr
  | CalcMin of calc_expr list
  | CalcMax of calc_expr list
  | CalcClamp of calc_expr * calc_expr * calc_expr
```

AST of CSS `calc()`, `min()`, `max()`, and `clamp()` math expressions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-calcnum"></a>`CalcNum` | `real` |  |
| <a name="con-calclen"></a>`CalcLen` | `real * length_unit` |  |
| <a name="con-calcangle"></a>`CalcAngle` | `real * angle_unit` |  |
| <a name="con-calcadd"></a>`CalcAdd` | `calc_expr * calc_expr` |  |
| <a name="con-calcsub"></a>`CalcSub` | `calc_expr * calc_expr` |  |
| <a name="con-calcmul"></a>`CalcMul` | `calc_expr * calc_expr` |  |
| <a name="con-calcdiv"></a>`CalcDiv` | `calc_expr * calc_expr` |  |
| <a name="con-calcmin"></a>`CalcMin` | `calc_expr list` |  |
| <a name="con-calcmax"></a>`CalcMax` | `calc_expr list` |  |
| <a name="con-calcclamp"></a>`CalcClamp` | `calc_expr * calc_expr * calc_expr` |  |

### <a name="type-length"></a>`length`

```sml
datatype length =
    ZeroLen
  | DimLen of real * length_unit
  | CalcLength of calc_expr
```

A parsed CSS length, percentage, or math length expression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zerolen"></a>`ZeroLen` |  |  |
| <a name="con-dimlen"></a>`DimLen` | `real * length_unit` |  |
| <a name="con-calclength"></a>`CalcLength` | `calc_expr` |  |

### <a name="type-resolve_env"></a>`resolve_env`

```sml
type resolve_env = {
  dpi : real,
  fontSizePx : real,
  rootFontSizePx : real,
  viewportWidthPx : real,
  viewportHeightPx : real,
  percentBasePx : real
}
```

Context used by [`resolveLengthPx`](#val-resolvelengthpx) to convert relative and physical lengths
into CSS pixels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolve_env.dpi"></a>`dpi` | `real` |  |
| <a name="fld-resolve_env.fontsizepx"></a>`fontSizePx` | `real` |  |
| <a name="fld-resolve_env.rootfontsizepx"></a>`rootFontSizePx` | `real` |  |
| <a name="fld-resolve_env.viewportwidthpx"></a>`viewportWidthPx` | `real` |  |
| <a name="fld-resolve_env.viewportheightpx"></a>`viewportHeightPx` | `real` |  |
| <a name="fld-resolve_env.percentbasepx"></a>`percentBasePx` | `real` |  |

### <a name="val-defaultenv"></a>`defaultEnv`

```sml
val defaultEnv : resolve_env
```

Default resolution context: 96 dpi, 16px font and root font sizes,
800x600px viewport, and 100px percentage base.

**Example** `Real.== (#dpi defaultEnv, 96.0)`

## Parsing, resolution, and formatting

### <a name="val-parsecsswide"></a>`parseCssWide`

```sml
val parseCssWide : CssSyntax.component_value list -> css_wide option
```

`parseCssWide vals` parses a CSS-wide keyword (`initial`, `inherit`,
`unset`, or `revert`), case-insensitively.

**Example** `parseCssWide (CssSyntax.parseComponentValues "INHERIT") = SOME Inherit`

### <a name="val-parselength"></a>`parseLength`

```sml
val parseLength : CssSyntax.component_value list -> length option
```

`parseLength vals` parses a strict CSS length, percentage, `0`, or
`calc`/`min`/`max`/`clamp` expression.

**Example** `case parseLength (CssSyntax.parseComponentValues "1in") of SOME l => Option.map (fn x => Real.== (x, 96.0)) (resolveLengthPx defaultEnv l) = SOME true | NONE => false`

### <a name="val-parselengthornumber"></a>`parseLengthOrNumber`

```sml
val parseLengthOrNumber : CssSyntax.component_value list -> length option
```

`parseLengthOrNumber vals` parses a CSS length as [`parseLength`](#val-parselength) does, and
also accepts a unitless non-zero number as [`Px`](#con-px) for SVG user units.

**Example** `case parseLengthOrNumber (CssSyntax.parseComponentValues "2.5") of SOME l => Option.map (fn x => Real.== (x, 2.5)) (resolveLengthPx defaultEnv l) = SOME true | NONE => false`

### <a name="val-resolvelengthpx"></a>`resolveLengthPx`

```sml
val resolveLengthPx : resolve_env -> length -> real option
```

`resolveLengthPx env len` resolves `len` to CSS pixels under `env`, or
returns `NONE` on dimensional mismatch, division by zero, or non-finite
results.

**Example** `case parseLength (CssSyntax.parseComponentValues "calc(1in + 4px)") of SOME l => Option.map (fn x => Real.== (x, 100.0)) (resolveLengthPx defaultEnv l) = SOME true | NONE => false`

### <a name="val-formatlength"></a>`formatLength`

```sml
val formatLength : length -> string
```

`formatLength len` formats `len` as canonical CSS text using ASCII `-`
for negative numbers.

**Example** `formatLength (DimLen (~12.5, Px)) = "-12.5px"`

### <a name="val-parseangledeg"></a>`parseAngleDeg`

```sml
val parseAngleDeg : CssSyntax.component_value list -> real option
```

`parseAngleDeg vals` parses a CSS angle (`deg`, `grad`, `rad`, `turn`, or
an angle `calc`/`min`/`max`/`clamp` expression) into degrees.

**Example** `case parseAngleDeg (CssSyntax.parseComponentValues "0.5turn") of SOME d => Real.== (d, 180.0) | NONE => false`

### <a name="val-parsetimesec"></a>`parseTimeSec`

```sml
val parseTimeSec : CssSyntax.component_value list -> real option
```

`parseTimeSec vals` parses a CSS duration (`s` or `ms`) into seconds.

**Example** `case parseTimeSec (CssSyntax.parseComponentValues "250ms") of SOME t => Real.== (t, 0.25) | NONE => false`

### <a name="val-parseresolutiondpi"></a>`parseResolutionDpi`

```sml
val parseResolutionDpi : CssSyntax.component_value list -> real option
```

`parseResolutionDpi vals` parses a non-negative CSS resolution (`dpi`,
`dpcm`, `dppx`, or `x`) into dots per inch.

**Example** `case parseResolutionDpi (CssSyntax.parseComponentValues "2dppx") of SOME r => Real.== (r, 192.0) | NONE => false`

### <a name="val-parseurl"></a>`parseUrl`

```sml
val parseUrl : CssSyntax.component_value list -> string option
```

`parseUrl vals` extracts the target string from an unquoted `url(...)`
token or quoted `url("...")` function.

**Example** `parseUrl (CssSyntax.parseComponentValues "url(#grad1)") = SOME "#grad1"`

### <a name="val-parsecolor"></a>`parseColor`

```sml
val parseColor : CssSyntax.component_value list -> Color.t option
```

`parseColor vals` parses a CSS Color Level 3 or Level 4 value by
delegating to [`Color.parse`](../../color/sig/COLOR.md#val-parse).

**Example** `Option.map Color.toHex (parseColor (CssSyntax.parseComponentValues "rebeccapurple")) = SOME "#663399"`

### <a name="val-parsenumberlist"></a>`parseNumberList`

```sml
val parseNumberList : CssSyntax.component_value list -> real list option
```

`parseNumberList vals` parses a whitespace- or comma-separated list of
CSS numbers.

**Example** `Option.map List.length (parseNumberList (CssSyntax.parseComponentValues "1, 2 3.5")) = SOME 3`

## Shorthand expansion

### <a name="val-expandshorthand"></a>`expandShorthand`

```sml
val expandShorthand : CssSyntax.declaration -> CssSyntax.declaration list
```

`expandShorthand decl` expands supported CSS and SVG shorthands into
their constituent longhand declarations, preserving `!important`.

Handles `marker`, `overflow`, `margin`, `padding`, `font`, `border`,
`border-width`, `border-color`, and `border-style`. Declarations
containing `var(...)` or unrecognized properties are returned unchanged.

**Example** `List.length (expandShorthand (hd (CssSyntax.parseDeclarations "marker: url(#dot)"))) = 3`

---

<sub>Generated by runedoc from lib/css/css\_value\_sig.sml; do not edit.</sub>
