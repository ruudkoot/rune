# signature SVG_STYLE

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG_STYLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_style\_sig.sml](../../../../lib/svg/svg_style_sig.sml) |

## Synopsis

```sml
signature SVG_STYLE
structure SvgStyle : SVG_STYLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgStyle`](../str/SvgStyle.md) |  | [lib/svg/svg\_style.sml](../../../../lib/svg/svg_style.sml) |

W3C SVG 1.1 and SVG 2 presentation properties, paint servers, and CSS
declaration codecs.

Models typed SVG paint values (`none`, `currentColor`, CSS Color 3/4
colors, `url(...)` paint servers with optional fallback, and SVG 2
`context-fill`/`context-stroke`), stroke, compositing, masking, filter,
marker, and typography properties, plus lossless preservation of custom and
unrecognized CSS declarations and automatic SVG 1.1 color/opacity
downgrading.

## Contents

[Paint and presentation enumerations](#paint-and-presentation-enumerations) &middot;
[Presentation property set](#presentation-property-set) &middot;
[Construction and merging](#construction-and-merging) &middot;
[Paint and declaration codecs](#paint-and-declaration-codecs)

## Interface

<pre>
signature SVG_STYLE =
sig
  datatype <a href="#type-paint">paint</a> =
      <a href="#con-paintnone">PaintNone</a>
    | <a href="#con-paintcurrentcolor">PaintCurrentColor</a>
    | <a href="#con-paintcolor">PaintColor</a> of Color.t
    | <a href="#con-paintserver">PaintServer</a> of {<a href="#fld-paintserver.iri">iri</a> : string, <a href="#fld-paintserver.fallback">fallback</a> : paint option}
    | <a href="#con-contextfill">ContextFill</a>
    | <a href="#con-contextstroke">ContextStroke</a>
  datatype <a href="#type-fill_rule">fill_rule</a> = <a href="#con-nonzero">NonZero</a> | <a href="#con-evenodd">EvenOdd</a>
  datatype <a href="#type-linecap">linecap</a> = <a href="#con-butt">Butt</a> | <a href="#con-roundcap">RoundCap</a> | <a href="#con-squarecap">SquareCap</a>
  datatype <a href="#type-linejoin">linejoin</a> = <a href="#con-miter">Miter</a> | <a href="#con-miterclip">MiterClip</a> | <a href="#con-roundjoin">RoundJoin</a> | <a href="#con-bevel">Bevel</a> | <a href="#con-arcsjoin">ArcsJoin</a>
  datatype <a href="#type-paint_step">paint_step</a> = <a href="#con-stepfill">StepFill</a> | <a href="#con-stepstroke">StepStroke</a> | <a href="#con-stepmarkers">StepMarkers</a>
  datatype <a href="#type-vector_effect">vector_effect</a> = <a href="#con-vectoreffectnone">VectorEffectNone</a> | <a href="#con-nonscalingstroke">NonScalingStroke</a>
  datatype <a href="#type-text_anchor">text_anchor</a> = <a href="#con-anchorstart">AnchorStart</a> | <a href="#con-anchormiddle">AnchorMiddle</a> | <a href="#con-anchorend">AnchorEnd</a>
  datatype <a href="#type-dominant_baseline">dominant_baseline</a> =
      <a href="#con-baselineauto">BaselineAuto</a> | <a href="#con-baselinecentral">BaselineCentral</a> | <a href="#con-baselinemiddle">BaselineMiddle</a>
    | <a href="#con-baselinehanging">BaselineHanging</a> | <a href="#con-baselinealphabetic">BaselineAlphabetic</a> | <a href="#con-baselineideographic">BaselineIdeographic</a>
    | <a href="#con-baselinetextbeforeedge">BaselineTextBeforeEdge</a> | <a href="#con-baselinetextafteredge">BaselineTextAfterEdge</a>
  datatype <a href="#type-visibility">visibility</a> = <a href="#con-visible">Visible</a> | <a href="#con-hidden">Hidden</a> | <a href="#con-collapse">Collapse</a>
  datatype <a href="#type-color_interp">color_interp</a> = <a href="#con-interpauto">InterpAuto</a> | <a href="#con-interpsrgb">InterpSRgb</a> | <a href="#con-interplinearrgb">InterpLinearRgb</a>
  type <a href="#type-props">props</a> = {
    <a href="#fld-props.fill">fill</a> : paint option,
    <a href="#fld-props.fillrule">fillRule</a> : fill_rule option,
    <a href="#fld-props.fillopacity">fillOpacity</a> : real option,
    <a href="#fld-props.stroke">stroke</a> : paint option,
    <a href="#fld-props.strokewidth">strokeWidth</a> : CssValue.length option,
    <a href="#fld-props.strokeopacity">strokeOpacity</a> : real option,
    <a href="#fld-props.strokelinecap">strokeLinecap</a> : linecap option,
    <a href="#fld-props.strokelinejoin">strokeLinejoin</a> : linejoin option,
    <a href="#fld-props.strokemiterlimit">strokeMiterlimit</a> : real option,
    <a href="#fld-props.strokedasharray">strokeDasharray</a> : CssValue.length list option,
    <a href="#fld-props.strokedashoffset">strokeDashoffset</a> : CssValue.length option,
    <a href="#fld-props.opacity">opacity</a> : real option,
    <a href="#fld-props.paintorder">paintOrder</a> : paint_step list option,
    <a href="#fld-props.vectoreffect">vectorEffect</a> : vector_effect option,
    <a href="#fld-props.markerstart">markerStart</a> : string option,
    <a href="#fld-props.markermid">markerMid</a> : string option,
    <a href="#fld-props.markerend">markerEnd</a> : string option,
    <a href="#fld-props.clippath">clipPath</a> : string option,
    <a href="#fld-props.cliprule">clipRule</a> : fill_rule option,
    <a href="#fld-props.mask">mask</a> : string option,
    <a href="#fld-props.filter">filter</a> : string option,
    <a href="#fld-props.color">color</a> : Color.t option,
    <a href="#fld-props.colorinterpolation">colorInterpolation</a> : color_interp option,
    <a href="#fld-props.colorinterpolationfilters">colorInterpolationFilters</a> : color_interp option,
    <a href="#fld-props.display">display</a> : string option,
    <a href="#fld-props.visibility">visibility</a> : visibility option,
    <a href="#fld-props.overflow">overflow</a> : string option,
    <a href="#fld-props.mixblendmode">mixBlendMode</a> : string option,
    <a href="#fld-props.isolation">isolation</a> : string option,
    <a href="#fld-props.fontfamily">fontFamily</a> : string option,
    <a href="#fld-props.fontsize">fontSize</a> : CssValue.length option,
    <a href="#fld-props.fontweight">fontWeight</a> : string option,
    <a href="#fld-props.fontstyle">fontStyle</a> : string option,
    <a href="#fld-props.textanchor">textAnchor</a> : text_anchor option,
    <a href="#fld-props.dominantbaseline">dominantBaseline</a> : dominant_baseline option,
    <a href="#fld-props.letterspacing">letterSpacing</a> : CssValue.length option,
    <a href="#fld-props.whitespace">whiteSpace</a> : string option,
    <a href="#fld-props.customdecls">customDecls</a> : CssSyntax.declaration list
  }
  val <a href="#val-empty">empty</a> : props
  val <a href="#val-merge">merge</a> : props * props -&gt; props
  val <a href="#val-parsepaint">parsePaint</a> : string -&gt; paint option
  val <a href="#val-formatpaint">formatPaint</a> : {<a href="#fld-formatpaint.svg1_1">svg1_1</a> : bool} -&gt; paint -&gt; {value : string, extraOpacity : real option}
  val <a href="#val-fromdeclarations">fromDeclarations</a> : CssSyntax.declaration list -&gt; props
  val <a href="#val-todeclarations">toDeclarations</a> : {<a href="#fld-todeclarations.svg1_1">svg1_1</a> : bool, <a href="#fld-todeclarations.precision">precision</a> : int} -&gt; props -&gt; CssSyntax.declaration list
end
</pre>

## Paint and presentation enumerations

### <a name="type-paint"></a>`paint`

```sml
datatype paint =
    PaintNone
  | PaintCurrentColor
  | PaintColor of Color.t
  | PaintServer of {iri : string, fallback : paint option}
  | ContextFill
  | ContextStroke
```

An SVG `<paint>` value for `fill` or `stroke`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-paintnone"></a>`PaintNone` |  | No paint (`none`). |
| <a name="con-paintcurrentcolor"></a>`PaintCurrentColor` |  | Inherit the element's `color` property (`currentColor`). |
| <a name="con-paintcolor"></a>`PaintColor` | `Color.t` | A solid CSS Color 3/4 color value. |
| <a name="con-paintserver"></a>`PaintServer` | `{iri : string, fallback : paint option}` | Paint server IRI reference `url(iri)` with optional fallback paint. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paintserver.iri"></a>`iri` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paintserver.fallback"></a>`fallback` | `paint option` |  |
| <a name="con-contextfill"></a>`ContextFill` |  | SVG 2 marker/use context fill paint (`context-fill`). |
| <a name="con-contextstroke"></a>`ContextStroke` |  | SVG 2 marker/use context stroke paint (`context-stroke`). |

### <a name="type-fill_rule"></a>`fill_rule`

```sml
datatype fill_rule = NonZero | EvenOdd
```

Polygon and path interior winding rule (`fill-rule` / `clip-rule`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nonzero"></a>`NonZero` |  |  |
| <a name="con-evenodd"></a>`EvenOdd` |  |  |

### <a name="type-linecap"></a>`linecap`

```sml
datatype linecap = Butt | RoundCap | SquareCap
```

Stroke open-subpath end cap style (`stroke-linecap`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-butt"></a>`Butt` |  |  |
| <a name="con-roundcap"></a>`RoundCap` |  |  |
| <a name="con-squarecap"></a>`SquareCap` |  |  |

### <a name="type-linejoin"></a>`linejoin`

```sml
datatype linejoin = Miter | MiterClip | RoundJoin | Bevel | ArcsJoin
```

Stroke corner join style (`stroke-linejoin`), including SVG 2 `miter-clip` and `arcs`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-miter"></a>`Miter` |  |  |
| <a name="con-miterclip"></a>`MiterClip` |  |  |
| <a name="con-roundjoin"></a>`RoundJoin` |  |  |
| <a name="con-bevel"></a>`Bevel` |  |  |
| <a name="con-arcsjoin"></a>`ArcsJoin` |  |  |

### <a name="type-paint_step"></a>`paint_step`

```sml
datatype paint_step = StepFill | StepStroke | StepMarkers
```

A single rendering layer in SVG 2 `paint-order`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stepfill"></a>`StepFill` |  |  |
| <a name="con-stepstroke"></a>`StepStroke` |  |  |
| <a name="con-stepmarkers"></a>`StepMarkers` |  |  |

### <a name="type-vector_effect"></a>`vector_effect`

```sml
datatype vector_effect = VectorEffectNone | NonScalingStroke
```

SVG 2 `vector-effect` mode controlling stroke scaling under transforms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vectoreffectnone"></a>`VectorEffectNone` |  |  |
| <a name="con-nonscalingstroke"></a>`NonScalingStroke` |  |  |

### <a name="type-text_anchor"></a>`text_anchor`

```sml
datatype text_anchor = AnchorStart | AnchorMiddle | AnchorEnd
```

Horizontal alignment of SVG `<text>` relative to its anchor point (`text-anchor`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-anchorstart"></a>`AnchorStart` |  |  |
| <a name="con-anchormiddle"></a>`AnchorMiddle` |  |  |
| <a name="con-anchorend"></a>`AnchorEnd` |  |  |

### <a name="type-dominant_baseline"></a>`dominant_baseline`

```sml
datatype dominant_baseline =
    BaselineAuto | BaselineCentral | BaselineMiddle
  | BaselineHanging | BaselineAlphabetic | BaselineIdeographic
  | BaselineTextBeforeEdge | BaselineTextAfterEdge
```

Vertical baseline alignment for SVG text (`dominant-baseline`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-baselineauto"></a>`BaselineAuto` |  |  |
| <a name="con-baselinecentral"></a>`BaselineCentral` |  |  |
| <a name="con-baselinemiddle"></a>`BaselineMiddle` |  |  |
| <a name="con-baselinehanging"></a>`BaselineHanging` |  |  |
| <a name="con-baselinealphabetic"></a>`BaselineAlphabetic` |  |  |
| <a name="con-baselineideographic"></a>`BaselineIdeographic` |  |  |
| <a name="con-baselinetextbeforeedge"></a>`BaselineTextBeforeEdge` |  |  |
| <a name="con-baselinetextafteredge"></a>`BaselineTextAfterEdge` |  |  |

### <a name="type-visibility"></a>`visibility`

```sml
datatype visibility = Visible | Hidden | Collapse
```

Element visibility state ([`visibility`](#type-visibility)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-visible"></a>`Visible` |  |  |
| <a name="con-hidden"></a>`Hidden` |  |  |
| <a name="con-collapse"></a>`Collapse` |  |  |

### <a name="type-color_interp"></a>`color_interp`

```sml
datatype color_interp = InterpAuto | InterpSRgb | InterpLinearRgb
```

Color space used for gradient, animation, and filter interpolation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interpauto"></a>`InterpAuto` |  |  |
| <a name="con-interpsrgb"></a>`InterpSRgb` |  |  |
| <a name="con-interplinearrgb"></a>`InterpLinearRgb` |  |  |

## Presentation property set

### <a name="type-props"></a>`props`

```sml
type props = {
  fill : paint option,
  fillRule : fill_rule option,
  fillOpacity : real option,
  stroke : paint option,
  strokeWidth : CssValue.length option,
  strokeOpacity : real option,
  strokeLinecap : linecap option,
  strokeLinejoin : linejoin option,
  strokeMiterlimit : real option,
  strokeDasharray : CssValue.length list option,
  strokeDashoffset : CssValue.length option,
  opacity : real option,
  paintOrder : paint_step list option,
  vectorEffect : vector_effect option,
  markerStart : string option,
  markerMid : string option,
  markerEnd : string option,
  clipPath : string option,
  clipRule : fill_rule option,
  mask : string option,
  filter : string option,
  color : Color.t option,
  colorInterpolation : color_interp option,
  colorInterpolationFilters : color_interp option,
  display : string option,
  visibility : visibility option,
  overflow : string option,
  mixBlendMode : string option,
  isolation : string option,
  fontFamily : string option,
  fontSize : CssValue.length option,
  fontWeight : string option,
  fontStyle : string option,
  textAnchor : text_anchor option,
  dominantBaseline : dominant_baseline option,
  letterSpacing : CssValue.length option,
  whiteSpace : string option,
  customDecls : CssSyntax.declaration list
}
```

Typed SVG 1.1 and SVG 2 presentation properties with lossless `customDecls` fallback.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-props.fill"></a>`fill` | `paint option` |  |
| <a name="fld-props.fillrule"></a>`fillRule` | `fill_rule option` |  |
| <a name="fld-props.fillopacity"></a>`fillOpacity` | `real option` |  |
| <a name="fld-props.stroke"></a>`stroke` | `paint option` |  |
| <a name="fld-props.strokewidth"></a>`strokeWidth` | `CssValue.length option` |  |
| <a name="fld-props.strokeopacity"></a>`strokeOpacity` | `real option` |  |
| <a name="fld-props.strokelinecap"></a>`strokeLinecap` | `linecap option` |  |
| <a name="fld-props.strokelinejoin"></a>`strokeLinejoin` | `linejoin option` |  |
| <a name="fld-props.strokemiterlimit"></a>`strokeMiterlimit` | `real option` |  |
| <a name="fld-props.strokedasharray"></a>`strokeDasharray` | `CssValue.length list option` |  |
| <a name="fld-props.strokedashoffset"></a>`strokeDashoffset` | `CssValue.length option` |  |
| <a name="fld-props.opacity"></a>`opacity` | `real option` |  |
| <a name="fld-props.paintorder"></a>`paintOrder` | `paint_step list option` |  |
| <a name="fld-props.vectoreffect"></a>`vectorEffect` | `vector_effect option` |  |
| <a name="fld-props.markerstart"></a>`markerStart` | `string option` |  |
| <a name="fld-props.markermid"></a>`markerMid` | `string option` |  |
| <a name="fld-props.markerend"></a>`markerEnd` | `string option` |  |
| <a name="fld-props.clippath"></a>`clipPath` | `string option` |  |
| <a name="fld-props.cliprule"></a>`clipRule` | `fill_rule option` |  |
| <a name="fld-props.mask"></a>`mask` | `string option` |  |
| <a name="fld-props.filter"></a>`filter` | `string option` |  |
| <a name="fld-props.color"></a>`color` | `Color.t option` |  |
| <a name="fld-props.colorinterpolation"></a>`colorInterpolation` | `color_interp option` |  |
| <a name="fld-props.colorinterpolationfilters"></a>`colorInterpolationFilters` | `color_interp option` |  |
| <a name="fld-props.display"></a>`display` | `string option` |  |
| <a name="fld-props.visibility"></a>`visibility` | `visibility option` |  |
| <a name="fld-props.overflow"></a>`overflow` | `string option` |  |
| <a name="fld-props.mixblendmode"></a>`mixBlendMode` | `string option` |  |
| <a name="fld-props.isolation"></a>`isolation` | `string option` |  |
| <a name="fld-props.fontfamily"></a>`fontFamily` | `string option` |  |
| <a name="fld-props.fontsize"></a>`fontSize` | `CssValue.length option` |  |
| <a name="fld-props.fontweight"></a>`fontWeight` | `string option` |  |
| <a name="fld-props.fontstyle"></a>`fontStyle` | `string option` |  |
| <a name="fld-props.textanchor"></a>`textAnchor` | `text_anchor option` |  |
| <a name="fld-props.dominantbaseline"></a>`dominantBaseline` | `dominant_baseline option` |  |
| <a name="fld-props.letterspacing"></a>`letterSpacing` | `CssValue.length option` |  |
| <a name="fld-props.whitespace"></a>`whiteSpace` | `string option` |  |
| <a name="fld-props.customdecls"></a>`customDecls` | `CssSyntax.declaration list` |  |

## Construction and merging

### <a name="val-empty"></a>`empty`

```sml
val empty : props
```

Empty presentation property record with every optional field set to `NONE` and no custom declarations.

**Example** `not (isSome (#fill empty)) andalso List.null (#customDecls empty)`

### <a name="val-merge"></a>`merge`

```sml
val merge : props * props -> props
```

`merge (base, over)` overlays `over` onto `base`, preferring `SOME` fields from `over`.

Custom declarations in `over` replace any declaration of the same property
name in `base` while preserving declaration order.

**Example** `case #fillRule (merge (fromDeclarations (CssSyntax.parseDeclarations "fill-rule: nonzero"), fromDeclarations (CssSyntax.parseDeclarations "fill-rule: evenodd"))) of SOME EvenOdd => true | _ => false`

## Paint and declaration codecs

### <a name="val-parsepaint"></a>`parsePaint`

```sml
val parsePaint : string -> paint option
```

`parsePaint s` parses an SVG 1.1 or SVG 2 `<paint>` string `s`, returning `NONE` if invalid.

Accepts `none`, `currentColor` (case-insensitive), `context-fill`,
`context-stroke`, `url(...)` paint servers with optional fallback paint,
and any CSS Color 3/4 color via [`Color.parse`](../../color/sig/COLOR.md#val-parse).

**Example** `case parsePaint "url(#grad) #ff0000" of SOME (PaintServer {iri = "#grad", fallback = SOME (PaintColor _)}) => true | _ => false`

### <a name="val-formatpaint"></a>`formatPaint`

```sml
val formatPaint : {svg1_1 : bool} -> paint -> {value : string, extraOpacity : real option}
```

`formatPaint {svg1_1} p` serializes paint `p`, splitting alpha into `extraOpacity` when `svg1_1` is `true`.

When `svg1_1 = true`, `PaintColor c` and [`PaintServer`](#con-paintserver) fallback colors are
downgraded through [`Color.toSvg1_1`](../../color/sig/COLOR.md#val-tosvg1_1) into `#rrggbb` plus optional opacity.

**Example** `let val r = formatPaint {svg1_1 = true} (PaintColor (Color.fromRgba8 (255, 0, 0, 0.5))) in #value r = "#ff0000" andalso isSome (#extraOpacity r) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatpaint.svg1_1"></a>`svg1_1` | `bool` |  |

### <a name="val-fromdeclarations"></a>`fromDeclarations`

```sml
val fromDeclarations : CssSyntax.declaration list -> props
```

`fromDeclarations decls` maps CSS declarations `decls` into typed [`props`](#type-props), expanding `marker` shorthands.

Unrecognized properties, `--*` custom properties, and values using
`var(...)` or untyped keywords are retained verbatim in `customDecls`.

**Example** `let val p = fromDeclarations (CssSyntax.parseDeclarations "marker: url(#dot); --brand: #123456") in #markerStart p = SOME "url(#dot)" andalso #markerEnd p = SOME "url(#dot)" andalso List.length (#customDecls p) = 1 end`

### <a name="val-todeclarations"></a>`toDeclarations`

```sml
val toDeclarations : {svg1_1 : bool, precision : int} -> props -> CssSyntax.declaration list
```

`toDeclarations {svg1_1, precision} p` converts typed [`props`](#type-props) back into CSS declarations at `precision`.

When `svg1_1 = true`, paint alpha channels from [`formatPaint`](#val-formatpaint) combine
multiplicatively with `fillOpacity` and `strokeOpacity`.

**Raises** [`SvgNum.SvgNumberError`](../sig/SVG_NUM.md#exn-svgnumbererror) if any numeric property in `p` is non-finite.

**Example** `CssSyntax.formatDeclarations (toDeclarations {svg1_1 = true, precision = 4} (fromDeclarations (CssSyntax.parseDeclarations "fill: rgba(255, 0, 0, 0.5); fill-opacity: 0.5"))) = "fill: #ff0000; fill-opacity: 0.25"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-todeclarations.svg1_1"></a>`svg1_1` | `bool` |  |
| <a name="fld-todeclarations.precision"></a>`precision` | `int` |  |

---

<sub>Generated by runedoc from lib/svg/svg\_style\_sig.sml; do not edit.</sub>
