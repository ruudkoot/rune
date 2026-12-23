# signature UNIT_ERROR

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/units/unit\_error\_sig.sml](../../../../lib/units/unit_error_sig.sml) |

## Synopsis

```sml
signature UNIT_ERROR
structure UnitError :> UNIT_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitError`](../str/UnitError.md) | Structured diagnostic error taxonomy, source spans, and caret-underlined formatting shared across `lib/units` and all sibling bridge libraries. | [lib/units/unit\_error.sml](../../../../lib/units/unit_error.sml) |

Structured diagnostic error taxonomy, source spans, and caret-underlined
formatting shared across `lib/units` and all sibling bridge libraries.

## Interface

<pre>
signature UNIT_ERROR =
sig
  datatype <a href="#type-code">code</a> =
      <a href="#con-dimensionmismatch">DimensionMismatch</a>
    | <a href="#con-kindmismatch">KindMismatch</a>
    | <a href="#con-affinescaleerror">AffineScaleError</a>
    | <a href="#con-logscaleerror">LogScaleError</a>
    | <a href="#con-unknownunit">UnknownUnit</a>
    | <a href="#con-parseerror">ParseError</a>
    | <a href="#con-cyclicdefinition">CyclicDefinition</a>
    | <a href="#con-nonexactconversion">NonExactConversion</a>
    | <a href="#con-singularsystem">SingularSystem</a>
    | <a href="#con-overflow">Overflow</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-invalidargument">InvalidArgument</a>
  type <a href="#type-detail">detail</a> = {
    <a href="#fld-detail.code">code</a> : code,
    <a href="#fld-detail.message">message</a> : string,
    <a href="#fld-detail.span">span</a> : SourcePos.span option,
    <a href="#fld-detail.context">context</a> : string option
  }
  exception <a href="#exn-error">Error</a> of detail
  val <a href="#val-codetostring">codeToString</a> : code -&gt; string
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.code">code</a> : code,
    <a href="#fld-make.message">message</a> : string,
    <a href="#fld-make.span">span</a> : SourcePos.span option,
    <a href="#fld-make.context">context</a> : string option
  } -&gt; detail
  val <a href="#val-fail">fail</a> : code * string -&gt; 'a
  val <a href="#val-failat">failAt</a> : code * SourcePos.span * string -&gt; 'a
  val <a href="#val-format">format</a> : detail -&gt; string
  val <a href="#val-formatwithsource">formatWithSource</a> : string * detail -&gt; string
  val <a href="#val-tosourcediagnostic">toSourceDiagnostic</a> : detail -&gt; code SourcePos.diagnostic
end
</pre>

### <a name="type-code"></a>`code`

```sml
datatype code =
    DimensionMismatch
  | KindMismatch
  | AffineScaleError
  | LogScaleError
  | UnknownUnit
  | ParseError
  | CyclicDefinition
  | NonExactConversion
  | SingularSystem
  | Overflow
  | LimitExceeded
  | InvalidArgument
```

Machine-readable classification of unit, dimensional, parser, and resource errors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dimensionmismatch"></a>`DimensionMismatch` |  | Incompatible physical dimensions in addition, comparison, or conversion. |
| <a name="con-kindmismatch"></a>`KindMismatch` |  | Incompatible ISO 80000 quantity kinds (e.g., Torque vs Energy, Gy vs Sv). |
| <a name="con-affinescaleerror"></a>`AffineScaleError` |  | Disallowed affine operation such as adding two temperature points or scaling a point. |
| <a name="con-logscaleerror"></a>`LogScaleError` |  | Invalid logarithmic or non-linear scale operation or non-positive domain input. |
| <a name="con-unknownunit"></a>`UnknownUnit` |  | Unrecognized unit symbol, alias, prefix, or constant identifier. |
| <a name="con-parseerror"></a>`ParseError` |  | Syntax error in UCUM, UDUNITS-2, human unit expression, or registry DSL. |
| <a name="con-cyclicdefinition"></a>`CyclicDefinition` |  | Circular unit or alias definition detected while loading a registry. |
| <a name="con-nonexactconversion"></a>`NonExactConversion` |  | Exact rational operation attempted on an empirical or irrational conversion factor. |
| <a name="con-singularsystem"></a>`SingularSystem` |  | Inconsistent or degenerate dimensional-analysis system. |
| <a name="con-overflow"></a>`Overflow` |  | Numeric overflow, non-finite IEEE-754 result, or division by zero. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation or parse resource cap in [`UnitLimits.t`](../sig/UNIT_LIMITS.md#type-t) exceeded. |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Out-of-range parameter, empty sequence, or mismatched vector/tensor length. |

### <a name="type-detail"></a>`detail`

```sml
type detail = {
  code : code,
  message : string,
  span : SourcePos.span option,
  context : string option
}
```

Structured diagnostic payload carried by [`Error`](#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detail.code"></a>`code` | `code` |  |
| <a name="fld-detail.message"></a>`message` | `string` |  |
| <a name="fld-detail.span"></a>`span` | `SourcePos.span option` |  |
| <a name="fld-detail.context"></a>`context` | `string option` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of detail
```

Unified exception raised across `lib/units` and `lib/units/*`.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : code -> string
```

`codeToString c` renders `c` as a stable ASCII error code identifier.

### <a name="val-make"></a>`make`

```sml
val make : {
  code : code,
  message : string,
  span : SourcePos.span option,
  context : string option
} -> detail
```

`make {code, message, span, context}` constructs a [`detail`](#type-detail) record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.code"></a>`code` | `code` |  |
| <a name="fld-make.message"></a>`message` | `string` |  |
| <a name="fld-make.span"></a>`span` | `SourcePos.span option` |  |
| <a name="fld-make.context"></a>`context` | `string option` |  |

### <a name="val-fail"></a>`fail`

```sml
val fail : code * string -> 'a
```

`fail (code, message)` raises [`Error`](#exn-error) with `span = NONE` and `context = NONE`.

### <a name="val-failat"></a>`failAt`

```sml
val failAt : code * SourcePos.span * string -> 'a
```

`failAt (code, span, message)` raises [`Error`](#exn-error) annotated with source `span`.

### <a name="val-format"></a>`format`

```sml
val format : detail -> string
```

`format d` renders `d` as a single human-readable diagnostic line.

### <a name="val-formatwithsource"></a>`formatWithSource`

```sml
val formatWithSource : string * detail -> string
```

`formatWithSource (src, d)` renders `d` with the offending source line and caret underline when `#span d` is present.

### <a name="val-tosourcediagnostic"></a>`toSourceDiagnostic`

```sml
val toSourceDiagnostic : detail -> code SourcePos.diagnostic
```

`toSourceDiagnostic d` converts `d` to a `code SourcePos.diagnostic` using [`SourcePos.emptySpan`](../../source/sig/SOURCE_POS.md#val-emptyspan) when `#span d` is `NONE`.

---

<sub>Generated by runedoc from lib/units/unit\_error\_sig.sml; do not edit.</sub>
