# signature UNIT_FORMAT

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/units/unit\_format\_sig.sml](../../../../lib/units/unit_format_sig.sml) |

## Synopsis

```sml
signature UNIT_FORMAT
structure UnitFormat :> UNIT_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitFormat`](../str/UnitFormat.md) | Human / Pint / SI expression parser and multi-style formatter supporting ASCII, Unicode superscripts and symbols, `lib/pretty` documents, LaTeX math, LaTeX `siunitx` (`\qty{...}{...}`), UCUM, UDUNITS-2, mixed compound quantities (`5 ft 11 in`), and metrological uncertainty notation. | [lib/units/unit\_format.sml](../../../../lib/units/unit_format.sml) |

Human / Pint / SI expression parser and multi-style formatter supporting
ASCII, Unicode superscripts and symbols, `lib/pretty` documents, LaTeX
math, LaTeX `siunitx` (`\qty{...}{...}`), UCUM, UDUNITS-2, mixed compound
quantities (`5 ft 11 in`), and metrological uncertainty notation.

## Contents

[Parsing (Human / Pint / Unicode / Mixed Units)](#parsing-human--pint--unicode--mixed-units) &middot;
[Formatting](#formatting)

## Interface

<pre>
signature UNIT_FORMAT =
sig
  datatype <a href="#type-style">style</a> =
      <a href="#con-styleascii">StyleAscii</a>
    | <a href="#con-styleunicode">StyleUnicode</a>
    | <a href="#con-stylelatex">StyleLatex</a>
    | <a href="#con-stylesiunitx">StyleSiunitx</a>
    | <a href="#con-styleucum">StyleUcum</a>
    | <a href="#con-styleudunits">StyleUdunits</a>
  datatype <a href="#type-unc_style">unc_style</a> =
      <a href="#con-uncparen">UncParen</a>
    | <a href="#con-uncplusminus">UncPlusMinus</a>
    | <a href="#con-uncplusminusascii">UncPlusMinusAscii</a>
  type <a href="#type-fmt_config">fmt_config</a> = {
    <a href="#fld-fmt_config.style">style</a> : style,
    <a href="#fld-fmt_config.sigdigits">sigDigits</a> : int option,
    <a href="#fld-fmt_config.uncstyle">uncStyle</a> : unc_style,
    <a href="#fld-fmt_config.uncdigits">uncDigits</a> : int,
    <a href="#fld-fmt_config.useslash">useSlash</a> : bool,
    <a href="#fld-fmt_config.showkind">showKind</a> : bool
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : fmt_config
  val <a href="#val-unicodeconfig">unicodeConfig</a> : fmt_config
  val <a href="#val-siunitxconfig">siunitxConfig</a> : fmt_config
  val <a href="#val-parseunit">parseUnit</a> : string -&gt; Unit.t
  val <a href="#val-parseunitwith">parseUnitWith</a> : {<a href="#fld-parseunitwith.registry">registry</a> : UnitRegistry.t, <a href="#fld-parseunitwith.limits">limits</a> : UnitLimits.t} -&gt; string -&gt; Unit.t
  val <a href="#val-parsequantity">parseQuantity</a> : string -&gt; Quantity.t
  val <a href="#val-parsequantitywith">parseQuantityWith</a> : {<a href="#fld-parsequantitywith.registry">registry</a> : UnitRegistry.t, <a href="#fld-parsequantitywith.limits">limits</a> : UnitLimits.t} -&gt; string -&gt; Quantity.t
  val <a href="#val-parsepoint">parsePoint</a> : string -&gt; Quantity.point
  val <a href="#val-parseexact">parseExact</a> : string -&gt; ExactQuantity.t
  val <a href="#val-parseuncertain">parseUncertain</a> : string -&gt; UncertainQuantity.t
  val <a href="#val-parsemixed">parseMixed</a> : string -&gt; Quantity.t list
  val <a href="#val-formatunit">formatUnit</a> : fmt_config -&gt; Unit.t -&gt; string
  val <a href="#val-formatdimension">formatDimension</a> : fmt_config -&gt; Dimension.t -&gt; string
  val <a href="#val-formatquantity">formatQuantity</a> : fmt_config -&gt; Quantity.t -&gt; string
  val <a href="#val-formatpoint">formatPoint</a> : fmt_config -&gt; Quantity.point -&gt; string
  val <a href="#val-formatexact">formatExact</a> : fmt_config -&gt; ExactQuantity.t -&gt; string
  val <a href="#val-formatuncertain">formatUncertain</a> : fmt_config -&gt; UncertainQuantity.t -&gt; string
  val <a href="#val-formatmixed">formatMixed</a> : fmt_config -&gt; Quantity.t list -&gt; string
  val <a href="#val-prettyunit">prettyUnit</a> : fmt_config -&gt; Unit.t -&gt; unit Pretty.doc
  val <a href="#val-prettyquantity">prettyQuantity</a> : fmt_config -&gt; Quantity.t -&gt; unit Pretty.doc
  val <a href="#val-prettyuncertain">prettyUncertain</a> : fmt_config -&gt; UncertainQuantity.t -&gt; unit Pretty.doc
end
</pre>

### <a name="type-style"></a>`style`

```sml
datatype style =
    StyleAscii
  | StyleUnicode
  | StyleLatex
  | StyleSiunitx
  | StyleUcum
  | StyleUdunits
```

Output notation style for units and quantities.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-styleascii"></a>`StyleAscii` |  | 7-bit ASCII notation (`"m/s^2"`, `"degC"`, `"um"`, `"ohm"`). |
| <a name="con-styleunicode"></a>`StyleUnicode` |  | Rich UTF-8 notation (`m*s^-2` with middle dot, superscripts, degree/mu/ohm). |
| <a name="con-stylelatex"></a>`StyleLatex` |  | LaTeX math mode (`"\\mathrm{m\\cdot s^{-2}}"`). |
| <a name="con-stylesiunitx"></a>`StyleSiunitx` |  | LaTeX `siunitx` macros (`"\\qty{9.81}{\\metre\\per\\second\\squared}"`). |
| <a name="con-styleucum"></a>`StyleUcum` |  | Canonical UCUM v2.1 case-sensitive notation (`"m.s-2"`). |
| <a name="con-styleudunits"></a>`StyleUdunits` |  | Canonical UDUNITS-2 notation (`"m s-2"`). |

### <a name="type-unc_style"></a>`unc_style`

```sml
datatype unc_style =
    UncParen
  | UncPlusMinus
  | UncPlusMinusAscii
```

Display style for [`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t) values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uncparen"></a>`UncParen` |  | Concise PDG/CODATA parenthesis notation (`"1.234(56) m/s"`). |
| <a name="con-uncplusminus"></a>`UncPlusMinus` |  | UTF-8 plus-minus notation. |
| <a name="con-uncplusminusascii"></a>`UncPlusMinusAscii` |  | 7-bit ASCII `"+/-"` notation (`"1.234 +/- 0.056 m/s"`). |

### <a name="type-fmt_config"></a>`fmt_config`

```sml
type fmt_config = {
  style : style,
  sigDigits : int option,
  uncStyle : unc_style,
  uncDigits : int,
  useSlash : bool,
  showKind : bool
}
```

Formatting options for units, dimensions, and quantities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fmt_config.style"></a>`style` | `style` | Target output notation style. |
| <a name="fld-fmt_config.sigdigits"></a>`sigDigits` | `int option` | Optional significant-digit count (`NONE` uses shortest round-trip). |
| <a name="fld-fmt_config.uncstyle"></a>`uncStyle` | `unc_style` | Uncertainty formatting convention. |
| <a name="fld-fmt_config.uncdigits"></a>`uncDigits` | `int` | Significant uncertainty digits for [`UncParen`](#con-uncparen) (`1` or `2`). |
| <a name="fld-fmt_config.useslash"></a>`useSlash` | `bool` | Render negative powers with `/` (`"m/s"`) instead of `"m*s^-1"`. |
| <a name="fld-fmt_config.showkind"></a>`showKind` | `bool` | Append ISO 80000 kind annotation when non-plain. |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : fmt_config
```

Default ASCII-safe configuration ([`StyleAscii`](#con-styleascii), `useSlash = true`, `uncDigits = 2`, `showKind = false`).

### <a name="val-unicodeconfig"></a>`unicodeConfig`

```sml
val unicodeConfig : fmt_config
```

Default Unicode publication configuration ([`StyleUnicode`](#con-styleunicode), [`UncPlusMinus`](#con-uncplusminus)).

### <a name="val-siunitxconfig"></a>`siunitxConfig`

```sml
val siunitxConfig : fmt_config
```

Default LaTeX `siunitx` configuration ([`StyleSiunitx`](#con-stylesiunitx)).

## Parsing (Human / Pint / Unicode / Mixed Units)

### <a name="val-parseunit"></a>`parseUnit`

```sml
val parseUnit : string -> Unit.t
```

`parseUnit text` parses a human/Pint/SI unit expression against [`UnitRegistry.default`](../sig/UNIT_REGISTRY.md#val-default) (accepting ASCII and UTF-8 superscripts/symbols).

### <a name="val-parseunitwith"></a>`parseUnitWith`

```sml
val parseUnitWith : {registry : UnitRegistry.t, limits : UnitLimits.t} -> string -> Unit.t
```

`parseUnitWith {registry, limits} text` parses a unit expression against `registry` under DoS `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseunitwith.registry"></a>`registry` | `UnitRegistry.t` |  |
| <a name="fld-parseunitwith.limits"></a>`limits` | `UnitLimits.t` |  |

### <a name="val-parsequantity"></a>`parseQuantity`

```sml
val parseQuantity : string -> Quantity.t
```

`parseQuantity text` parses `"value unit"` (e.g., `"9.80665 m/s^2"`, `"60 mph"`, `"25 degC"` rejected for affine) into [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-parsequantitywith"></a>`parseQuantityWith`

```sml
val parseQuantityWith : {registry : UnitRegistry.t, limits : UnitLimits.t} -> string -> Quantity.t
```

`parseQuantityWith {registry, limits} text` parses a linear quantity against `registry` under `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsequantitywith.registry"></a>`registry` | `UnitRegistry.t` |  |
| <a name="fld-parsequantitywith.limits"></a>`limits` | `UnitLimits.t` |  |

### <a name="val-parsepoint"></a>`parsePoint`

```sml
val parsePoint : string -> Quantity.point
```

`parsePoint text` parses an affine or linear absolute quantity such as `"25 degC"` or `"68 degF"` into [`Quantity.point`](../sig/QUANTITY_POLY.md#val-point).

### <a name="val-parseexact"></a>`parseExact`

```sml
val parseExact : string -> ExactQuantity.t
```

`parseExact text` parses an exact decimal or rational quantity `"p/q unit"` into [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-parseuncertain"></a>`parseUncertain`

```sml
val parseUncertain : string -> UncertainQuantity.t
```

`parseUncertain text` parses `"1.234(56) m/s"` or `"1.234 +/- 0.056 m/s"` into [`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t).

### <a name="val-parsemixed"></a>`parseMixed`

```sml
val parseMixed : string -> Quantity.t list
```

`parseMixed text` parses a compound mixed-unit string such as `"5 ft 11.5 in"` or `"2 h 30 min 15 s"` into a list of [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) terms.

## Formatting

### <a name="val-formatunit"></a>`formatUnit`

```sml
val formatUnit : fmt_config -> Unit.t -> string
```

`formatUnit cfg u` renders `u` according to `cfg`.

### <a name="val-formatdimension"></a>`formatDimension`

```sml
val formatDimension : fmt_config -> Dimension.t -> string
```

`formatDimension cfg d` renders `d` according to `cfg`.

### <a name="val-formatquantity"></a>`formatQuantity`

```sml
val formatQuantity : fmt_config -> Quantity.t -> string
```

`formatQuantity cfg q` renders `q` according to `cfg`.

### <a name="val-formatpoint"></a>`formatPoint`

```sml
val formatPoint : fmt_config -> Quantity.point -> string
```

`formatPoint cfg p` renders affine point `p` according to `cfg`.

### <a name="val-formatexact"></a>`formatExact`

```sml
val formatExact : fmt_config -> ExactQuantity.t -> string
```

`formatExact cfg q` renders exact rational quantity `q` according to `cfg`.

### <a name="val-formatuncertain"></a>`formatUncertain`

```sml
val formatUncertain : fmt_config -> UncertainQuantity.t -> string
```

`formatUncertain cfg q` renders uncertain quantity `q` according to `cfg`.

### <a name="val-formatmixed"></a>`formatMixed`

```sml
val formatMixed : fmt_config -> Quantity.t list -> string
```

`formatMixed cfg parts` renders a mixed-unit decomposition such as `"5 ft 11.65 in"`.

### <a name="val-prettyunit"></a>`prettyUnit`

```sml
val prettyUnit : fmt_config -> Unit.t -> unit Pretty.doc
```

`prettyUnit cfg u` builds a Wadler-Lindig `unit Pretty.doc` for `u`.

### <a name="val-prettyquantity"></a>`prettyQuantity`

```sml
val prettyQuantity : fmt_config -> Quantity.t -> unit Pretty.doc
```

`prettyQuantity cfg q` builds a `unit Pretty.doc` for `q`.

### <a name="val-prettyuncertain"></a>`prettyUncertain`

```sml
val prettyUncertain : fmt_config -> UncertainQuantity.t -> unit Pretty.doc
```

`prettyUncertain cfg q` builds a `unit Pretty.doc` for `q`.

---

<sub>Generated by runedoc from lib/units/unit\_format\_sig.sml; do not edit.</sub>
