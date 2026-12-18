# signature MATHML_OP_DICT

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_OP_DICT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/mathml/mathml\_op\_dict\_sig.sml](../../../../lib/mathml/mathml_op_dict_sig.sml) |

## Synopsis

```sml
signature MATHML_OP_DICT
structure MathmlOpDict :> MATHML_OP_DICT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlOpDict`](../str/MathmlOpDict.md) | MathmlOpDict: W3C MathML 3.0 / MathML Core Operator Dictionary, namedspace resolution, and complete Unicode Mathematical Alphanumeric &amp; Arabic mathvariant transforms (docs/plans/lib/mathml.md, M2). | [lib/mathml/mathml\_op\_dict.sml](../../../../lib/mathml/mathml_op_dict.sml) |

W3C MathML 3.0 Appendix C and MathML Core Operator Dictionary, named
mathspace resolution, and Unicode Mathematical Alphanumeric / Arabic
`mathvariant` character transforms.

## Interface

<pre>
signature MATHML_OP_DICT =
sig
  datatype <a href="#type-form">form</a> = <a href="#con-prefix">Prefix</a> | <a href="#con-infix">Infix</a> | <a href="#con-postfix">Postfix</a>
  datatype <a href="#type-math_variant">math_variant</a> =
      <a href="#con-normal">Normal</a>
    | <a href="#con-bold">Bold</a>
    | <a href="#con-italic">Italic</a>
    | <a href="#con-bolditalic">BoldItalic</a>
    | <a href="#con-doublestruck">DoubleStruck</a>
    | <a href="#con-boldfraktur">BoldFraktur</a>
    | <a href="#con-script">Script</a>
    | <a href="#con-boldscript">BoldScript</a>
    | <a href="#con-fraktur">Fraktur</a>
    | <a href="#con-sansserif">SansSerif</a>
    | <a href="#con-boldsansserif">BoldSansSerif</a>
    | <a href="#con-sansserifitalic">SansSerifItalic</a>
    | <a href="#con-sansserifbolditalic">SansSerifBoldItalic</a>
    | <a href="#con-monospace">Monospace</a>
    | <a href="#con-initial">Initial</a>
    | <a href="#con-tailed">Tailed</a>
    | <a href="#con-looped">Looped</a>
    | <a href="#con-stretched">Stretched</a>
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.operator">operator</a> : string,
    <a href="#fld-entry.form">form</a> : form,
    <a href="#fld-entry.lspace">lspace</a> : int,
    <a href="#fld-entry.rspace">rspace</a> : int,
    <a href="#fld-entry.stretchy">stretchy</a> : bool,
    <a href="#fld-entry.symmetric">symmetric</a> : bool,
    <a href="#fld-entry.largeop">largeop</a> : bool,
    <a href="#fld-entry.movablelimits">movablelimits</a> : bool,
    <a href="#fld-entry.accent">accent</a> : bool,
    <a href="#fld-entry.fence">fence</a> : bool,
    <a href="#fld-entry.separator">separator</a> : bool
  }
  val <a href="#val-lookup">lookup</a> : string * form -&gt; entry option
  val <a href="#val-lookupany">lookupAny</a> : string -&gt; entry list
  val <a href="#val-resolve">resolve</a> : string * form -&gt; entry
  val <a href="#val-inferform">inferForm</a> : {<a href="#fld-inferform.index">index</a> : int, <a href="#fld-inferform.count">count</a> : int} -&gt; form
  val <a href="#val-mathspaceem">mathspaceEm</a> : int -&gt; real
  val <a href="#val-namedspaceem">namedSpaceEm</a> : string -&gt; real option
  val <a href="#val-parsevariant">parseVariant</a> : string -&gt; math_variant option
  val <a href="#val-varianttostring">variantToString</a> : math_variant -&gt; string
  val <a href="#val-transformcodepoint">transformCodePoint</a> : math_variant * int -&gt; int
  val <a href="#val-applyvariant">applyVariant</a> : math_variant * string -&gt; string
end
</pre>

### <a name="type-form"></a>`form`

```sml
datatype form = Prefix | Infix | Postfix
```

Syntactic operator form (MathML 3.0 section 3.2.5.7).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prefix"></a>`Prefix` |  |  |
| <a name="con-infix"></a>`Infix` |  |  |
| <a name="con-postfix"></a>`Postfix` |  |  |

### <a name="type-math_variant"></a>`math_variant`

```sml
datatype math_variant =
    Normal
  | Bold
  | Italic
  | BoldItalic
  | DoubleStruck
  | BoldFraktur
  | Script
  | BoldScript
  | Fraktur
  | SansSerif
  | BoldSansSerif
  | SansSerifItalic
  | SansSerifBoldItalic
  | Monospace
  | Initial
  | Tailed
  | Looped
  | Stretched
```

All 14 MathML 3.0 Latin/Greek/digit and 4 Arabic `mathvariant` values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normal"></a>`Normal` |  |  |
| <a name="con-bold"></a>`Bold` |  |  |
| <a name="con-italic"></a>`Italic` |  |  |
| <a name="con-bolditalic"></a>`BoldItalic` |  |  |
| <a name="con-doublestruck"></a>`DoubleStruck` |  |  |
| <a name="con-boldfraktur"></a>`BoldFraktur` |  |  |
| <a name="con-script"></a>`Script` |  |  |
| <a name="con-boldscript"></a>`BoldScript` |  |  |
| <a name="con-fraktur"></a>`Fraktur` |  |  |
| <a name="con-sansserif"></a>`SansSerif` |  |  |
| <a name="con-boldsansserif"></a>`BoldSansSerif` |  |  |
| <a name="con-sansserifitalic"></a>`SansSerifItalic` |  |  |
| <a name="con-sansserifbolditalic"></a>`SansSerifBoldItalic` |  |  |
| <a name="con-monospace"></a>`Monospace` |  |  |
| <a name="con-initial"></a>`Initial` |  |  |
| <a name="con-tailed"></a>`Tailed` |  |  |
| <a name="con-looped"></a>`Looped` |  |  |
| <a name="con-stretched"></a>`Stretched` |  |  |

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  operator : string,
  form : form,
  lspace : int,
  rspace : int,
  stretchy : bool,
  symmetric : bool,
  largeop : bool,
  movablelimits : bool,
  accent : bool,
  fence : bool,
  separator : bool
}
```

Resolved Operator Dictionary entry (`lspace`/`rspace` in `1/18 em` units `0..7`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.operator"></a>`operator` | `string` |  |
| <a name="fld-entry.form"></a>`form` | `form` |  |
| <a name="fld-entry.lspace"></a>`lspace` | `int` |  |
| <a name="fld-entry.rspace"></a>`rspace` | `int` |  |
| <a name="fld-entry.stretchy"></a>`stretchy` | `bool` |  |
| <a name="fld-entry.symmetric"></a>`symmetric` | `bool` |  |
| <a name="fld-entry.largeop"></a>`largeop` | `bool` |  |
| <a name="fld-entry.movablelimits"></a>`movablelimits` | `bool` |  |
| <a name="fld-entry.accent"></a>`accent` | `bool` |  |
| <a name="fld-entry.fence"></a>`fence` | `bool` |  |
| <a name="fld-entry.separator"></a>`separator` | `bool` |  |

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : string * form -> entry option
```

`lookup (opText, form)` looks up an exact `(opText, form)` entry in the sorted Operator Dictionary.

**Example** `case MathmlOpDict.lookup ("+", MathmlOpDict.Infix) of SOME e => #lspace e = 4 andalso #rspace e = 4 | NONE => false`

### <a name="val-lookupany"></a>`lookupAny`

```sml
val lookupAny : string -> entry list
```

`lookupAny opText` returns all entries ([`Prefix`](#con-prefix), [`Infix`](#con-infix), [`Postfix`](#con-postfix)) matching `opText`.

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : string * form -> entry
```

`resolve (opText, form)` looks up `(opText, form)`, falling back per MathML Core to any matching form or the default infix entry (`lspace = 5, rspace = 5`).

### <a name="val-inferform"></a>`inferForm`

```sml
val inferForm : {index : int, count : int} -> form
```

`inferForm {index, count}` determines operator form from its 0-based position `index` among `count` non-space-like siblings per MathML 3.0 section 3.2.5.7.

**Example** `MathmlOpDict.inferForm {index = 0, count = 2} = MathmlOpDict.Prefix andalso MathmlOpDict.inferForm {index = 1, count = 3} = MathmlOpDict.Infix`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inferform.index"></a>`index` | `int` |  |
| <a name="fld-inferform.count"></a>`count` | `int` |  |

### <a name="val-mathspaceem"></a>`mathspaceEm`

```sml
val mathspaceEm : int -> real
```

`mathspaceEm n` converts integer mathspace `n` (`0..7`) into `em` units (`real n / 18.0`).

**Example** `Real.== (MathmlOpDict.mathspaceEm 0, 0.0)`

### <a name="val-namedspaceem"></a>`namedSpaceEm`

```sml
val namedSpaceEm : string -> real option
```

`namedSpaceEm name` resolves the 14 MathML 3.0 namedspace keywords (`veryverythinmathspace`..`veryverythickmathspace` and `negative*`) to `em` units.

**Example** `case MathmlOpDict.namedSpaceEm "mediummathspace" of SOME v => Real.abs (v - 4.0 / 18.0) < 1e~6 | NONE => false`

### <a name="val-parsevariant"></a>`parseVariant`

```sml
val parseVariant : string -> math_variant option
```

`parseVariant s` parses a MathML `mathvariant` attribute string.

**Example** `MathmlOpDict.parseVariant "double-struck" = SOME MathmlOpDict.DoubleStruck`

### <a name="val-varianttostring"></a>`variantToString`

```sml
val variantToString : math_variant -> string
```

`variantToString v` formats `v` as its canonical MathML attribute value.

**Example** `MathmlOpDict.variantToString MathmlOpDict.BoldItalic = "bold-italic"`

### <a name="val-transformcodepoint"></a>`transformCodePoint`

```sml
val transformCodePoint : math_variant * int -> int
```

`transformCodePoint (v, cp)` maps Unicode scalar `cp` under `mathvariant` `v`.

Maps Latin, Greek, and digit scalars into Unicode Mathematical Alphanumeric (`U+1D400..U+1D7FF`, respecting BMP holes) or Arabic Mathematical Alphabetic (`U+1EE00..U+1EEFF`) code points.

### <a name="val-applyvariant"></a>`applyVariant`

```sml
val applyVariant : math_variant * string -> string
```

`applyVariant (v, text)` transforms every UTF-8 scalar in `text` under `mathvariant` `v`.

**Example** `MathmlOpDict.applyVariant (MathmlOpDict.DoubleStruck, "R") = Utf8.encode 0x211D`

## See also

[`MATHML_TYPES`](../sig/MATHML_TYPES.md), [`MATHML_LAYOUT`](../sig/MATHML_LAYOUT.md)

---

<sub>Generated by runedoc from lib/mathml/mathml\_op\_dict\_sig.sml; do not edit.</sub>
