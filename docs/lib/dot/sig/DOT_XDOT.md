# signature DOT_XDOT

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_XDOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_xdot\_sig.sml](../../../../lib/dot/dot_xdot_sig.sml) |

## Synopsis

```sml
signature DOT_XDOT
structure DotXdot :> DOT_XDOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotXdot`](../str/DotXdot.md) | Parser and emitter for Graphviz `xdot` drawing operation streams. | [lib/dot/dot\_xdot.sml](../../../../lib/dot/dot_xdot.sml) |

Parser and emitter for Graphviz `xdot` drawing operation streams
(`E`, `e`, `P`, `p`, `L`, `B`, `b`, `T`, `t`, `C`, `c`, `F`, `S`, `I`, `H`).

## Interface

<pre>
signature DOT_XDOT =
sig
  datatype <a href="#type-text_align">text_align</a> =
      <a href="#con-textleft">TextLeft</a>
    | <a href="#con-textcenter">TextCenter</a>
    | <a href="#con-textright">TextRight</a>
  datatype <a href="#type-op_item">op_item</a> =
      <a href="#con-filledellipse">FilledEllipse</a> of {<a href="#fld-filledellipse.x">x</a> : real, <a href="#fld-filledellipse.y">y</a> : real, <a href="#fld-filledellipse.w">w</a> : real, <a href="#fld-filledellipse.h">h</a> : real}
    | <a href="#con-unfilledellipse">UnfilledEllipse</a> of {<a href="#fld-unfilledellipse.x">x</a> : real, <a href="#fld-unfilledellipse.y">y</a> : real, <a href="#fld-unfilledellipse.w">w</a> : real, <a href="#fld-unfilledellipse.h">h</a> : real}
    | <a href="#con-filledpolygon">FilledPolygon</a> of DotAttr.point2 list
    | <a href="#con-unfilledpolygon">UnfilledPolygon</a> of DotAttr.point2 list
    | <a href="#con-polyline">Polyline</a> of DotAttr.point2 list
    | <a href="#con-unfilledbezier">UnfilledBezier</a> of DotAttr.point2 list
    | <a href="#con-filledbezier">FilledBezier</a> of DotAttr.point2 list
    | <a href="#con-text">Text</a> of {<a href="#fld-text.x">x</a> : real, <a href="#fld-text.y">y</a> : real, <a href="#fld-text.align">align</a> : text_align, <a href="#fld-text.width">width</a> : real, <a href="#fld-text.text">text</a> : string}
    | <a href="#con-fontchar">FontChar</a> of int
    | <a href="#con-fillcolor">FillColor</a> of string
    | <a href="#con-pencolor">PenColor</a> of string
    | <a href="#con-font">Font</a> of {<a href="#fld-font.size">size</a> : real, <a href="#fld-font.name">name</a> : string}
    | <a href="#con-style">Style</a> of string
    | <a href="#con-image">Image</a> of {<a href="#fld-image.x">x</a> : real, <a href="#fld-image.y">y</a> : real, <a href="#fld-image.w">w</a> : real, <a href="#fld-image.h">h</a> : real, <a href="#fld-image.path">path</a> : string}
    | <a href="#con-hyperlink">Hyperlink</a> of {<a href="#fld-hyperlink.rect">rect</a> : (real * real * real * real) option, <a href="#fld-hyperlink.url">url</a> : string}
  val <a href="#val-parse">parse</a> : string -&gt; op_item list
  val <a href="#val-parsewithlimits">parseWithLimits</a> : DotLimits.limits -&gt; string -&gt; op_item list
  val <a href="#val-tostring">toString</a> : op_item list -&gt; string
end
</pre>

### <a name="type-text_align"></a>`text_align`

```sml
datatype text_align =
    TextLeft
  | TextCenter
  | TextRight
```

Horizontal text justification in `xdot` `T` operations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textleft"></a>`TextLeft` |  | `-1`: left-justified at `(x, y)`. |
| <a name="con-textcenter"></a>`TextCenter` |  | `0`: centered at `(x, y)`. |
| <a name="con-textright"></a>`TextRight` |  | `1`: right-justified at `(x, y)`. |

### <a name="type-op_item"></a>`op_item`

```sml
datatype op_item =
    FilledEllipse of {x : real, y : real, w : real, h : real}
  | UnfilledEllipse of {x : real, y : real, w : real, h : real}
  | FilledPolygon of DotAttr.point2 list
  | UnfilledPolygon of DotAttr.point2 list
  | Polyline of DotAttr.point2 list
  | UnfilledBezier of DotAttr.point2 list
  | FilledBezier of DotAttr.point2 list
  | Text of {x : real, y : real, align : text_align, width : real, text : string}
  | FontChar of int
  | FillColor of string
  | PenColor of string
  | Font of {size : real, name : string}
  | Style of string
  | Image of {x : real, y : real, w : real, h : real, path : string}
  | Hyperlink of {rect : (real * real * real * real) option, url : string}
```

Single `xdot` drawing instruction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-filledellipse"></a>`FilledEllipse` | `{x : real, y : real, w : real, h : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filledellipse.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filledellipse.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filledellipse.w"></a>`w` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-filledellipse.h"></a>`h` | `real` |  |
| <a name="con-unfilledellipse"></a>`UnfilledEllipse` | `{x : real, y : real, w : real, h : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unfilledellipse.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unfilledellipse.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unfilledellipse.w"></a>`w` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unfilledellipse.h"></a>`h` | `real` |  |
| <a name="con-filledpolygon"></a>`FilledPolygon` | `DotAttr.point2 list` |  |
| <a name="con-unfilledpolygon"></a>`UnfilledPolygon` | `DotAttr.point2 list` |  |
| <a name="con-polyline"></a>`Polyline` | `DotAttr.point2 list` |  |
| <a name="con-unfilledbezier"></a>`UnfilledBezier` | `DotAttr.point2 list` |  |
| <a name="con-filledbezier"></a>`FilledBezier` | `DotAttr.point2 list` |  |
| <a name="con-text"></a>`Text` | `{x : real, y : real, align : text_align, width : real, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.align"></a>`align` | `text_align` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.width"></a>`width` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-text.text"></a>`text` | `string` |  |
| <a name="con-fontchar"></a>`FontChar` | `int` |  |
| <a name="con-fillcolor"></a>`FillColor` | `string` |  |
| <a name="con-pencolor"></a>`PenColor` | `string` |  |
| <a name="con-font"></a>`Font` | `{size : real, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-font.size"></a>`size` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-font.name"></a>`name` | `string` |  |
| <a name="con-style"></a>`Style` | `string` |  |
| <a name="con-image"></a>`Image` | `{x : real, y : real, w : real, h : real, path : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.w"></a>`w` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.h"></a>`h` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-image.path"></a>`path` | `string` |  |
| <a name="con-hyperlink"></a>`Hyperlink` | `{rect : (real * real * real * real) option, url : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hyperlink.rect"></a>`rect` | `(real * real * real * real) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hyperlink.url"></a>`url` | `string` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> op_item list
```

`parse s` parses an `xdot` operation string under [`DotLimits.defaultLimits`](../sig/DOT_LIMITS.md#val-defaultlimits).

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `XdotError` or `LimitExceeded`.

**Example** `length (DotXdot.parse "c 7 -#000000 e 27 18 27 18 ") = 2`

### <a name="val-parsewithlimits"></a>`parseWithLimits`

```sml
val parseWithLimits : DotLimits.limits -> string -> op_item list
```

`parseWithLimits lim s` parses an `xdot` stream while enforcing `lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `XdotError` or `LimitExceeded`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : op_item list -> string
```

`toString ops` serializes `ops` back into canonical Graphviz `xdot` syntax.

**Example** `DotXdot.toString [DotXdot.PenColor "#000000"] = "c 7 -#000000"`

---

<sub>Generated by runedoc from lib/dot/dot\_xdot\_sig.sml; do not edit.</sub>
