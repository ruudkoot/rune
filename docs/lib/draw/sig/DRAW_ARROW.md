# signature DRAW_ARROW

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW_ARROW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw\_arrow\_sig.sml](../../../../lib/draw/draw_arrow_sig.sml) |

## Synopsis

```sml
signature DRAW_ARROW
structure DrawArrow :> DRAW_ARROW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DrawArrow`](../str/DrawArrow.md) |  | [lib/draw/draw\_arrow.sml](../../../../lib/draw/draw_arrow.sml) |

Catalog of Graphviz, TikZ, UML, and Entity-Relationship arrowheads,
compound Graphviz arrowhead specification parsing, and geometric tip placement
with exact shaft trim distances.

## Contents

[Types](#types) &middot;
[Parsing and placement](#parsing-and-placement)

## Interface

<pre>
signature DRAW_ARROW =
sig
  datatype <a href="#type-primitive">primitive</a> =
      <a href="#con-arrownormal">ArrowNormal</a>
    | <a href="#con-arrowinv">ArrowInv</a>
    | <a href="#con-arrowdot">ArrowDot</a>
    | <a href="#con-arrowbox">ArrowBox</a>
    | <a href="#con-arrowcrow">ArrowCrow</a>
    | <a href="#con-arrowdiamond">ArrowDiamond</a>
    | <a href="#con-arrowtee">ArrowTee</a>
    | <a href="#con-arrowvee">ArrowVee</a>
    | <a href="#con-arrowcurve">ArrowCurve</a>
    | <a href="#con-arrowicurve">ArrowIcurve</a>
    | <a href="#con-arrownone">ArrowNone</a>
    | <a href="#con-tikzstealth">TikzStealth</a>
    | <a href="#con-tikzlatex">TikzLatex</a>
    | <a href="#con-tikzbarbed">TikzBarbed</a>
    | <a href="#con-tikzto">TikzTo</a>
    | <a href="#con-umlgeneralization">UmlGeneralization</a>
    | <a href="#con-umlcomposition">UmlComposition</a>
    | <a href="#con-umlaggregation">UmlAggregation</a>
    | <a href="#con-erone">ErOne</a>
    | <a href="#con-ermany">ErMany</a>
    | <a href="#con-erzeroorone">ErZeroOrOne</a>
    | <a href="#con-erzeroormany">ErZeroOrMany</a>
  datatype <a href="#type-side">side</a> =
      <a href="#con-sideboth">SideBoth</a>
    | <a href="#con-sideleft">SideLeft</a>
    | <a href="#con-sideright">SideRight</a>
  datatype <a href="#type-fill_mode">fill_mode</a> =
      <a href="#con-filled">Filled</a>
    | <a href="#con-open">Open</a>
  type <a href="#type-head_part">head_part</a> = {
    <a href="#fld-head_part.prim">prim</a> : primitive,
    <a href="#fld-head_part.side">side</a> : side,
    <a href="#fld-head_part.fill">fill</a> : fill_mode
  }
  type <a href="#type-spec">spec</a> = head_part list
  val <a href="#val-parsegraphvizspec">parseGraphvizSpec</a> : string -&gt; spec
  val <a href="#val-placearrow">placeArrow</a> : {
    <a href="#fld-placearrow.spec">spec</a> : spec,
    <a href="#fld-placearrow.tip">tip</a> : Geom2d.point,
    <a href="#fld-placearrow.tangentanglerad">tangentAngleRad</a> : real,
    <a href="#fld-placearrow.sizept">sizePt</a> : real,
    <a href="#fld-placearrow.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-placearrow.color">color</a> : Color.t
  } -&gt; {
    node : Draw.node,
    trimDistPt : real
  }
end
</pre>

## Types

### <a name="type-primitive"></a>`primitive`

```sml
datatype primitive =
    ArrowNormal
  | ArrowInv
  | ArrowDot
  | ArrowBox
  | ArrowCrow
  | ArrowDiamond
  | ArrowTee
  | ArrowVee
  | ArrowCurve
  | ArrowIcurve
  | ArrowNone
  | TikzStealth
  | TikzLatex
  | TikzBarbed
  | TikzTo
  | UmlGeneralization
  | UmlComposition
  | UmlAggregation
  | ErOne
  | ErMany
  | ErZeroOrOne
  | ErZeroOrMany
```

Supported arrowhead shapes covering Graphviz, TikZ, UML, and ER notations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arrownormal"></a>`ArrowNormal` |  | Graphviz filled/open forward triangle. |
| <a name="con-arrowinv"></a>`ArrowInv` |  | Graphviz inverted backward triangle. |
| <a name="con-arrowdot"></a>`ArrowDot` |  | Graphviz circular dot head. |
| <a name="con-arrowbox"></a>`ArrowBox` |  | Graphviz square box head. |
| <a name="con-arrowcrow"></a>`ArrowCrow` |  | Graphviz crow's-foot pronged head. |
| <a name="con-arrowdiamond"></a>`ArrowDiamond` |  | Graphviz diamond head. |
| <a name="con-arrowtee"></a>`ArrowTee` |  | Graphviz perpendicular tee bar. |
| <a name="con-arrowvee"></a>`ArrowVee` |  | Graphviz notched chevron vee head. |
| <a name="con-arrowcurve"></a>`ArrowCurve` |  | Graphviz forward concave arc cup. |
| <a name="con-arrowicurve"></a>`ArrowIcurve` |  | Graphviz inverted convex arc cup. |
| <a name="con-arrownone"></a>`ArrowNone` |  | Empty spacer head producing no geometry. |
| <a name="con-tikzstealth"></a>`TikzStealth` |  | TikZ swept stealth dart head. |
| <a name="con-tikzlatex"></a>`TikzLatex` |  | TikZ concave-sided LaTeX dart head. |
| <a name="con-tikzbarbed"></a>`TikzBarbed` |  | TikZ curved barbed chevron head. |
| <a name="con-tikzto"></a>`TikzTo` |  | TikZ curved two-wing arrow head. |
| <a name="con-umlgeneralization"></a>`UmlGeneralization` |  | UML hollow generalization triangle. |
| <a name="con-umlcomposition"></a>`UmlComposition` |  | UML filled composition diamond. |
| <a name="con-umlaggregation"></a>`UmlAggregation` |  | UML hollow aggregation diamond. |
| <a name="con-erone"></a>`ErOne` |  | ER single perpendicular one-bar marker. |
| <a name="con-ermany"></a>`ErMany` |  | ER three-pronged many crow's foot. |
| <a name="con-erzeroorone"></a>`ErZeroOrOne` |  | ER circle plus perpendicular one-bar marker. |
| <a name="con-erzeroormany"></a>`ErZeroOrMany` |  | ER circle plus three-pronged many crow's foot. |

### <a name="type-side"></a>`side`

```sml
datatype side =
    SideBoth
  | SideLeft
  | SideRight
```

Half-plane clipping modifier matching Graphviz `l` and `r` arrow prefixes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sideboth"></a>`SideBoth` |  | Symmetric full arrowhead across both sides of the shaft. |
| <a name="con-sideleft"></a>`SideLeft` |  | Clipped to the left half-plane along the incoming shaft. |
| <a name="con-sideright"></a>`SideRight` |  | Clipped to the right half-plane along the incoming shaft. |

### <a name="type-fill_mode"></a>`fill_mode`

```sml
datatype fill_mode =
    Filled
  | Open
```

Interior fill modifier matching Graphviz [`o`](../../basis/sig/GENERAL.md#val-o) open prefix.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-filled"></a>`Filled` |  | Solid filled arrowhead interior. |
| <a name="con-open"></a>`Open` |  | Hollow stroked outline arrowhead interior. |

### <a name="type-head_part"></a>`head_part`

```sml
type head_part = {
  prim : primitive,
  side : side,
  fill : fill_mode
}
```

One arrowhead component combining primitive shape, side clipping, and fill mode.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-head_part.prim"></a>`prim` | `primitive` |  |
| <a name="fld-head_part.side"></a>`side` | `side` |  |
| <a name="fld-head_part.fill"></a>`fill` | `fill_mode` |  |

### <a name="type-spec"></a>`spec`

```sml
type spec = head_part list
```

Compound arrowhead specification stacked tip-to-tail (up to 4 parts).

## Parsing and placement

### <a name="val-parsegraphvizspec"></a>`parseGraphvizSpec`

```sml
val parseGraphvizSpec : string -> spec
```

`parseGraphvizSpec s` parses a Graphviz `arrowhead` grammar string `s` into up to 4 stacked [`head_part`](#type-head_part) items.

Supports `[o][l|r]` modifiers (and `[l|r][o]`), all 11 Graphviz primitives, and `empty`/`invempty`/`open` aliases.

**Example** `parseGraphvizSpec "odiamondnormal" = [{prim = ArrowDiamond, side = SideBoth, fill = Open}, {prim = ArrowNormal, side = SideBoth, fill = Filled}]`

### <a name="val-placearrow"></a>`placeArrow`

```sml
val placeArrow : {
  spec : spec,
  tip : Geom2d.point,
  tangentAngleRad : real,
  sizePt : real,
  strokeWidthPt : real,
  color : Color.t
} -> {
  node : Draw.node,
  trimDistPt : real
}
```

`placeArrow cfg` renders arrowhead [`spec`](#type-spec) anchored at `tip` pointing along `tangentAngleRad` in radians.

Returns the positioned [`Draw.node`](../sig/DRAW.md#type-node) and `trimDistPt` by which the incoming edge shaft should be shortened before `tip`.

**Example** `let val r = placeArrow {spec = [{prim = ArrowNormal, side = SideBoth, fill = Filled}], tip = Geom2d.pt (50.0, 20.0), tangentAngleRad = 0.0, sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black} in #trimDistPt r > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placearrow.spec"></a>`spec` | `spec` |  |
| <a name="fld-placearrow.tip"></a>`tip` | `Geom2d.point` |  |
| <a name="fld-placearrow.tangentanglerad"></a>`tangentAngleRad` | `real` |  |
| <a name="fld-placearrow.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-placearrow.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-placearrow.color"></a>`color` | `Color.t` |  |

---

<sub>Generated by runedoc from lib/draw/draw\_arrow\_sig.sml; do not edit.</sub>
