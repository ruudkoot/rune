# signature UCUM

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UCUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/units/ucum\_sig.sml](../../../../lib/units/ucum_sig.sml) |

## Synopsis

```sml
signature UCUM
structure Ucum :> UCUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ucum`](../str/Ucum.md) | Unified Code for Units of Measure (UCUM v2.1, Regenstrief Institute / ISO 11240\) parser, validator, formatter, canonicalizer, and non-linear special unit evaluator over the demand-loaded `UcumData` table. | [lib/units/ucum.sml](../../../../lib/units/ucum.sml) |

Unified Code for Units of Measure (UCUM v2.1, Regenstrief Institute / ISO
11240\) parser, validator, formatter, canonicalizer, and non-linear special
unit evaluator over the demand-loaded `ucum-essence.xml` table.

## Interface

<pre>
signature UCUM =
sig
  datatype <a href="#type-code_mode">code_mode</a> =
      <a href="#con-casesensitive">CaseSensitive</a>
    | <a href="#con-caseinsensitive">CaseInsensitive</a>
  type <a href="#type-annotation">annotation</a> = {
    <a href="#fld-annotation.text">text</a> : string,
    <a href="#fld-annotation.position">position</a> : int
  }
  type <a href="#type-parsed">parsed</a> = {
    <a href="#fld-parsed.unit">unit</a> : Unit.t,
    <a href="#fld-parsed.annotations">annotations</a> : annotation list,
    <a href="#fld-parsed.arbitrary">arbitrary</a> : string option,
    <a href="#fld-parsed.canonicalcode">canonicalCode</a> : string
  }
  val <a href="#val-ucumversion">ucumVersion</a> : string
  val <a href="#val-parse">parse</a> : string -&gt; parsed
  val <a href="#val-parsewith">parseWith</a> : {<a href="#fld-parsewith.mode">mode</a> : code_mode, <a href="#fld-parsewith.limits">limits</a> : UnitLimits.t} -&gt; string -&gt; parsed
  val <a href="#val-parsequantity">parseQuantity</a> : string -&gt; Quantity.t
  val <a href="#val-validate">validate</a> : {<a href="#fld-validate.mode">mode</a> : code_mode} -&gt; string -&gt; UnitError.detail option
  val <a href="#val-format">format</a> : {<a href="#fld-format.mode">mode</a> : code_mode} -&gt; Unit.t -&gt; string
  val <a href="#val-formatcanonical">formatCanonical</a> : Unit.t -&gt; {<a href="#fld-formatcanonical.factor">factor</a> : real, <a href="#fld-formatcanonical.code">code</a> : string}
  val <a href="#val-iscommensurable">isCommensurable</a> : string * string -&gt; bool
  val <a href="#val-convert">convert</a> : {<a href="#fld-convert.value">value</a> : real, <a href="#fld-convert.fromcode">fromCode</a> : string, <a href="#fld-convert.tocode">toCode</a> : string} -&gt; real
  val <a href="#val-isspecialcode">isSpecialCode</a> : string -&gt; bool
  val <a href="#val-specialunitids">specialUnitIds</a> : unit -&gt; string list
end
</pre>

### <a name="type-code_mode"></a>`code_mode`

```sml
datatype code_mode =
    CaseSensitive
  | CaseInsensitive
```

UCUM code sensitivity mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-casesensitive"></a>`CaseSensitive` |  | Official UCUM `c/s` case-sensitive syntax (recommended default). |
| <a name="con-caseinsensitive"></a>`CaseInsensitive` |  | Official UCUM `c/i` case-insensitive syntax. |

### <a name="type-annotation"></a>`annotation`

```sml
type annotation = {
  text : string,
  position : int
}
```

Curly-brace annotation preserved alongside a parsed UCUM expression (e.g., `{RBC}`, `{beats}`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-annotation.text"></a>`text` | `string` |  |
| <a name="fld-annotation.position"></a>`position` | `int` |  |

### <a name="type-parsed"></a>`parsed`

```sml
type parsed = {
  unit : Unit.t,
  annotations : annotation list,
  arbitrary : string option,
  canonicalCode : string
}
```

Parsed UCUM expression carrying the resolved [`Unit.t`](../sig/UNIT.md#type-t), any `{annotations}`, and optional `[arbitrary]` unit marker.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsed.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-parsed.annotations"></a>`annotations` | `annotation list` |  |
| <a name="fld-parsed.arbitrary"></a>`arbitrary` | `string option` |  |
| <a name="fld-parsed.canonicalcode"></a>`canonicalCode` | `string` |  |

### <a name="val-ucumversion"></a>`ucumVersion`

```sml
val ucumVersion : string
```

Supported UCUM specification version (`"2.1"`).

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> parsed
```

`parse code` parses a case-sensitive UCUM v2.1 unit expression under [`UnitLimits.default`](../sig/UNIT_LIMITS.md#val-default).

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : {mode : code_mode, limits : UnitLimits.t} -> string -> parsed
```

`parseWith {mode, limits} code` parses a UCUM expression using `mode` and DoS `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsewith.mode"></a>`mode` | `code_mode` |  |
| <a name="fld-parsewith.limits"></a>`limits` | `UnitLimits.t` |  |

### <a name="val-parsequantity"></a>`parseQuantity`

```sml
val parseQuantity : string -> Quantity.t
```

`parseQuantity text` parses `"value ucum_code"` into a [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) (or raises on affine/special non-linear units).

### <a name="val-validate"></a>`validate`

```sml
val validate : {mode : code_mode} -> string -> UnitError.detail option
```

`validate {mode} code` returns `NONE` when `code` is valid UCUM v2.1, or `SOME detail` on syntax/semantic errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validate.mode"></a>`mode` | `code_mode` |  |

### <a name="val-format"></a>`format`

```sml
val format : {mode : code_mode} -> Unit.t -> string
```

`format {mode} u` formats `u` as a UCUM v2.1 expression in `mode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.mode"></a>`mode` | `code_mode` |  |

### <a name="val-formatcanonical"></a>`formatCanonical`

```sml
val formatCanonical : Unit.t -> {factor : real, code : string}
```

`formatCanonical u` formats `u` reduced to the seven UCUM canonical base units (`m`, `g`, `s`, `rad`, `K`, `C`, `cd`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatcanonical.factor"></a>`factor` | `real` |  |
| <a name="fld-formatcanonical.code"></a>`code` | `string` |  |

### <a name="val-iscommensurable"></a>`isCommensurable`

```sml
val isCommensurable : string * string -> bool
```

`isCommensurable (codeA, codeB)` checks official UCUM commensurability between two UCUM expressions (ignoring annotations and ISO kinds).

### <a name="val-convert"></a>`convert`

```sml
val convert : {value : real, fromCode : string, toCode : string} -> real
```

`convert {value, fromCode, toCode}` converts `value` between two commensurable UCUM codes.

Supports all 21 UCUM special non-linear units (`Cel`, `[degF]`, `[degRe]`, `[pH]`, `B`, `B[SPL]`, `B[V]`, `B[W]`, `Np`, `bit_s`, `[p'diop]`, `%[slope]`, `[mesh_i]`, `[Ch]`, etc.).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convert.value"></a>`value` | `real` |  |
| <a name="fld-convert.fromcode"></a>`fromCode` | `string` |  |
| <a name="fld-convert.tocode"></a>`toCode` | `string` |  |

### <a name="val-isspecialcode"></a>`isSpecialCode`

```sml
val isSpecialCode : string -> bool
```

`isSpecialCode code` returns `true` iff `code` denotes a UCUM non-linear special unit.

### <a name="val-specialunitids"></a>`specialUnitIds`

```sml
val specialUnitIds : unit -> string list
```

`specialUnitIds ()` returns the sorted list of all 21 built-in UCUM special unit codes.

---

<sub>Generated by runedoc from lib/units/ucum\_sig.sml; do not edit.</sub>
