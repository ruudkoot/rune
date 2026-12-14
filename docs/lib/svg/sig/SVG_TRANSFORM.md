# signature SVG_TRANSFORM

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG_TRANSFORM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_transform\_sig.sml](../../../../lib/svg/svg_transform_sig.sml) |

## Synopsis

```sml
signature SVG_TRANSFORM
structure SvgTransform : SVG_TRANSFORM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgTransform`](../str/SvgTransform.md) |  | [lib/svg/svg\_transform.sml](../../../../lib/svg/svg_transform.sml) |

W3C SVG 1.1 and CSS Transforms 1 transform list parsing, serialization, and
2D affine matrix composition.

Parses both unitless SVG 1.1 transform lists (`matrix`, `translate`, `scale`,
`rotate`, `skewX`, `skewY`) and CSS Transforms 1 unit syntax (`px`, `deg`,
`grad`, `rad`, `turn`), composes transform lists left-to-right per SVG 1.1
section 7.6, and formats SVG 1.1-compatible unitless output.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Parsing, serialization, and composition](#parsing-serialization-and-composition)

## Interface

<pre>
signature SVG_TRANSFORM =
sig
  datatype <a href="#type-transform">transform</a> =
      <a href="#con-matrix">Matrix</a> of Geom2d.matrix
    | <a href="#con-translate">Translate</a> of real * real option
    | <a href="#con-scale">Scale</a> of real * real option
    | <a href="#con-rotate">Rotate</a> of {<a href="#fld-rotate.angledeg">angleDeg</a> : real, <a href="#fld-rotate.center">center</a> : (real * real) option}
    | <a href="#con-skewx">SkewX</a> of real
    | <a href="#con-skewy">SkewY</a> of real
  type <a href="#type-t">t</a> = transform list
  exception <a href="#exn-transformerror">TransformError</a> of {<a href="#fld-transformerror.offset">offset</a> : int, <a href="#fld-transformerror.message">message</a> : string}
  val <a href="#val-parse">parse</a> : string -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : int -&gt; t -&gt; string
  val <a href="#val-tomatrix">toMatrix</a> : t -&gt; Geom2d.matrix
end
</pre>

## Types and exceptions

### <a name="type-transform"></a>`transform`

```sml
datatype transform =
    Matrix of Geom2d.matrix
  | Translate of real * real option
  | Scale of real * real option
  | Rotate of {angleDeg : real, center : (real * real) option}
  | SkewX of real
  | SkewY of real
```

A single 2D SVG transform function.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-matrix"></a>`Matrix` | `Geom2d.matrix` | Explicit 2D affine transformation matrix `matrix(a b c d e f)`. |
| <a name="con-translate"></a>`Translate` | `real * real option` | Translation by `tx` and optional `ty` (defaulting to `0.0`). |
| <a name="con-scale"></a>`Scale` | `real * real option` | Scaling by `sx` and optional `sy` (defaulting to `sx`). |
| <a name="con-rotate"></a>`Rotate` | `{angleDeg : real, center : (real * real) option}` | Rotation by `angleDeg` degrees around optional pivot `(cx, cy)` (defaulting to origin). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rotate.angledeg"></a>`angleDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rotate.center"></a>`center` | `(real * real) option` |  |
| <a name="con-skewx"></a>`SkewX` | `real` | Horizontal skew along the X axis by angle in degrees. |
| <a name="con-skewy"></a>`SkewY` | `real` | Vertical skew along the Y axis by angle in degrees. |

### <a name="type-t"></a>`t`

```sml
type t = transform list
```

An ordered list of SVG 2D transforms composed left-to-right.

### <a name="exn-transformerror"></a>`TransformError`

```sml
exception TransformError of {offset : int, message : string}
```

Raised by [`parse`](#val-parse) on invalid transform syntax, unknown functions, wrong arities, or unsupported units.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformerror.offset"></a>`offset` | `int` |  |
| <a name="fld-transformerror.message"></a>`message` | `string` |  |

## Parsing, serialization, and composition

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse s` parses an SVG 1.1 or CSS Transforms 1 transform list from `s`.

Accepts unitless SVG 1.1 arguments as well as `px` lengths on `translate`
and `rotate` pivots, and `deg`, `grad`, `rad`, or `turn` angles on
`rotate`, `skewX`, and `skewY`.

**Raises** [`TransformError`](#exn-transformerror) on syntax errors, invalid units, or wrong argument counts.

**Example** `case parse "translate(10px, -20px) rotate(0.25turn)" of [Translate (tx, SOME ty), Rotate {angleDeg, center = NONE}] => Real.== (tx, 10.0) andalso Real.== (ty, ~20.0) andalso Real.== (angleDeg, 90.0) | _ => false`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString ts` formats transform list `ts` as SVG 1.1 unitless syntax at default precision.

**Raises** [`SvgNum.SvgNumberError`](../sig/SVG_NUM.md#exn-svgnumbererror) if any numeric parameter is non-finite.

**Example** `toString [Translate (10.0, SOME (~5.0)), Rotate {angleDeg = 45.0, center = SOME (50.0, 50.0)}] = "translate(10 -5) rotate(45 50 50)"`

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : int -> t -> string
```

`toStringWith prec ts` formats transform list `ts` as SVG 1.1 unitless syntax at precision `prec`.

**Raises** [`SvgNum.SvgNumberError`](../sig/SVG_NUM.md#exn-svgnumbererror) if any numeric parameter is non-finite.

**Example** `toStringWith 2 [Scale (1.234, NONE), SkewX (~30.0)] = "scale(1.23) skewX(-30)"`

### <a name="val-tomatrix"></a>`toMatrix`

```sml
val toMatrix : t -> Geom2d.matrix
```

`toMatrix ts` composes `ts` left-to-right into a single [`Geom2d.matrix`](../../geom2d/sig/GEOM2D.md#type-matrix) per SVG 1.1 section 7.6.

`toMatrix [t1, t2, ..., tn]` computes `M1 * M2 * ... * Mn`, returning
[`Geom2d.identity`](../../geom2d/sig/GEOM2D.md#val-identity) for `[]`.

**Example** `Real.== (#x (Geom2d.applyPoint (toMatrix (parse "translate(10 0) scale(2)"), Geom2d.pt (3.0, 0.0))), 16.0)`

---

<sub>Generated by runedoc from lib/svg/svg\_transform\_sig.sml; do not edit.</sub>
