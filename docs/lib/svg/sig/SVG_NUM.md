# signature SVG_NUM

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG_NUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_num\_sig.sml](../../../../lib/svg/svg_num_sig.sml) |

## Synopsis

```sml
signature SVG_NUM
structure SvgNum : SVG_NUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgNum`](../str/SvgNum.md) |  | [lib/svg/svg\_num.sml](../../../../lib/svg/svg_num.sml) |

Finite ASCII numeric formatting and SVG/CSS number and point-list parsing.

All formatters emit ASCII `-` rather than Standard ML `~`, canonicalize
negative zero to `"0"`, trim redundant trailing fractional zeros, and reject
non-finite reals (`NaN`, `+inf`, `-inf`) by raising [`SvgNumberError`](#exn-svgnumbererror).

## Contents

[Exceptions and defaults](#exceptions-and-defaults) &middot;
[Formatting](#formatting) &middot;
[Parsing](#parsing)

## Interface

<pre>
signature SVG_NUM =
sig
  exception <a href="#exn-svgnumbererror">SvgNumberError</a> of string
  val <a href="#val-defaultprecision">defaultPrecision</a> : int
  val <a href="#val-format">format</a> : real -&gt; string
  val <a href="#val-formatwith">formatWith</a> : int -&gt; real -&gt; string
  val <a href="#val-formatint">formatInt</a> : int -&gt; string
  val <a href="#val-parse">parse</a> : string -&gt; real option
  val <a href="#val-parselist">parseList</a> : string -&gt; real list option
  val <a href="#val-parsepointlist">parsePointList</a> : string -&gt; Geom2d.point list option
  val <a href="#val-formatpointlist">formatPointList</a> : int -&gt; Geom2d.point list -&gt; string
end
</pre>

## Exceptions and defaults

### <a name="exn-svgnumbererror"></a>`SvgNumberError`

```sml
exception SvgNumberError of string
```

Raised when a non-finite real (`NaN` or infinity) is passed to a formatter.

### <a name="val-defaultprecision"></a>`defaultPrecision`

```sml
val defaultPrecision : int
```

Default fractional digit precision used by [`format`](#val-format) (6 fractional digits).

**Example** `defaultPrecision = 6`

## Formatting

### <a name="val-format"></a>`format`

```sml
val format : real -> string
```

`format x` formats finite real `x` at [`defaultPrecision`](#val-defaultprecision) with ASCII `-`, trimming trailing zeros.

Normalizes `~0.0` to `"0"` and switches large magnitudes (`|x| >= 1e15`)
to compact scientific notation without `~`.

**Raises** [`SvgNumberError`](#exn-svgnumbererror) if `x` is `NaN` or infinite.

**Example** `format (~12.5) = "-12.5"`

**Example** `format (~0.0) = "0"`

### <a name="val-formatwith"></a>`formatWith`

```sml
val formatWith : int -> real -> string
```

`formatWith prec x` formats finite real `x` with `prec` fractional digits and ASCII `-`.

Precision `prec` is clamped to `[0, 17]`. Trailing fractional zeros and
any trailing decimal point are stripped, and negative zero becomes `"0"`.

**Raises** [`SvgNumberError`](#exn-svgnumbererror) if `x` is `NaN` or infinite.

**Example** `formatWith 2 3.14159 = "3.14"`

**Example** `formatWith 0 (~7.6) = "-8"`

### <a name="val-formatint"></a>`formatInt`

```sml
val formatInt : int -> string
```

`formatInt n` formats integer `n` in base 10 using ASCII `-` for negative values.

**Example** `formatInt (~42) = "-42"`

**Example** `formatInt 0 = "0"`

## Parsing

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> real option
```

`parse s` parses a single SVG/CSS number from `s`, returning `NONE` on syntax errors or overflow.

Accepts `[+-]?([0-9]+(\.[0-9]+)?|[0-9]+\.|\.[0-9]+)([eE][+-]?[0-9]+)?` with optional
surrounding whitespace, rejecting SML `~`, trailing garbage, and non-finite
values.

**Example** `case parse " -3.5e2 " of SOME x => Real.== (x, ~350.0) | NONE => false`

**Example** `not (isSome (parse "~1.5"))`

### <a name="val-parselist"></a>`parseList`

```sml
val parseList : string -> real list option
```

`parseList s` parses an SVG whitespace- or comma-separated list of numbers from `s`.

Handles packed negative signs (`"10-20"`) and chained decimals (`".5.3"`),
while rejecting leading, trailing, or doubled commas.

**Example** `case parseList "10-20.5.3" of SOME [a, b, c] => Real.== (a, 10.0) andalso Real.== (b, ~20.5) andalso Real.== (c, 0.3) | _ => false`

### <a name="val-parsepointlist"></a>`parsePointList`

```sml
val parsePointList : string -> Geom2d.point list option
```

`parsePointList s` parses an SVG `points` coordinate pair list into [`Geom2d.point`](../../geom2d/sig/GEOM2D.md#type-point) values.

Returns `NONE` on invalid syntax or an odd number of coordinates.

**Example** `case parsePointList "1,2 3-4" of SOME [p1, p2] => Real.== (#x p1, 1.0) andalso Real.== (#y p2, ~4.0) | _ => false`

**Example** `not (isSome (parsePointList "1 2 3"))`

### <a name="val-formatpointlist"></a>`formatPointList`

```sml
val formatPointList : int -> Geom2d.point list -> string
```

`formatPointList prec pts` formats `pts` as space-separated `"x,y"` pairs at precision `prec`.

**Raises** [`SvgNumberError`](#exn-svgnumbererror) if any coordinate in `pts` is non-finite.

**Example** `formatPointList 2 [Geom2d.pt (1.0, ~2.5), Geom2d.pt (3.25, 0.0)] = "1,-2.5 3.25,0"`

---

<sub>Generated by runedoc from lib/svg/svg\_num\_sig.sml; do not edit.</sub>
