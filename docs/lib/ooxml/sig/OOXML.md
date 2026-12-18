# signature OOXML

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_sig.sml](../../../../lib/ooxml/ooxml_sig.sml) |

## Synopsis

```sml
signature OOXML
structure Ooxml :> OOXML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ooxml`](../str/Ooxml.md) | Unified high-level OOXML facade (docs/plans/lib/ooxml.md, M10). | [lib/ooxml/ooxml.sml](../../../../lib/ooxml/ooxml.sml) |

Unified high-level facade over `lib/opc` and `lib/ooxml` for auto-detecting,
inspecting, extracting text from, converting conformance classes, and
pretty-printing `.docx`, `.xlsx`, `.pptx`, macro-enabled, template, and
Flat OPC packages.

## Interface

<pre>
signature OOXML =
sig
  datatype <a href="#type-doc_kind">doc_kind</a> =
      <a href="#con-worddocument">WordDocument</a>
    | <a href="#con-wordmacrodocument">WordMacroDocument</a>
    | <a href="#con-wordtemplate">WordTemplate</a>
    | <a href="#con-wordmacrotemplate">WordMacroTemplate</a>
    | <a href="#con-excelworkbook">ExcelWorkbook</a>
    | <a href="#con-excelmacroworkbook">ExcelMacroWorkbook</a>
    | <a href="#con-exceltemplate">ExcelTemplate</a>
    | <a href="#con-excelmacrotemplate">ExcelMacroTemplate</a>
    | <a href="#con-powerpointpresentation">PowerPointPresentation</a>
    | <a href="#con-powerpointmacropresentation">PowerPointMacroPresentation</a>
    | <a href="#con-powerpointtemplate">PowerPointTemplate</a>
    | <a href="#con-powerpointslideshow">PowerPointSlideshow</a>
    | <a href="#con-otheropc">OtherOpc</a> of string
  type <a href="#type-summary">summary</a> = {
    <a href="#fld-summary.kind">kind</a> : doc_kind,
    <a href="#fld-summary.conformance">conformance</a> : OoxmlNs.conformance,
    <a href="#fld-summary.hasmacros">hasMacros</a> : bool,
    <a href="#fld-summary.signed">signed</a> : bool,
    <a href="#fld-summary.partcount">partCount</a> : int,
    <a href="#fld-summary.coreproperties">coreProperties</a> : OpcProps.core_properties option,
    <a href="#fld-summary.appproperties">appProperties</a> : OpcProps.app_properties option
  }
  val <a href="#val-detectkind">detectKind</a> : Opc.package -&gt; doc_kind
  val <a href="#val-kindname">kindName</a> : doc_kind -&gt; string
  val <a href="#val-summarize">summarize</a> : Opc.package -&gt; summary
  val <a href="#val-extracttext">extractText</a> : Opc.package -&gt; string
  val <a href="#val-convertconformance">convertConformance</a> : OoxmlNs.conformance -&gt; Opc.package -&gt; Word8Vector.vector
  val <a href="#val-topretty">toPretty</a> : Opc.package -&gt; unit Pretty.doc
end
</pre>

### <a name="type-doc_kind"></a>`doc_kind`

```sml
datatype doc_kind =
    WordDocument
  | WordMacroDocument
  | WordTemplate
  | WordMacroTemplate
  | ExcelWorkbook
  | ExcelMacroWorkbook
  | ExcelTemplate
  | ExcelMacroTemplate
  | PowerPointPresentation
  | PowerPointMacroPresentation
  | PowerPointTemplate
  | PowerPointSlideshow
  | OtherOpc of string
```

Detected OOXML document family and macro/template kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-worddocument"></a>`WordDocument` |  |  |
| <a name="con-wordmacrodocument"></a>`WordMacroDocument` |  |  |
| <a name="con-wordtemplate"></a>`WordTemplate` |  |  |
| <a name="con-wordmacrotemplate"></a>`WordMacroTemplate` |  |  |
| <a name="con-excelworkbook"></a>`ExcelWorkbook` |  |  |
| <a name="con-excelmacroworkbook"></a>`ExcelMacroWorkbook` |  |  |
| <a name="con-exceltemplate"></a>`ExcelTemplate` |  |  |
| <a name="con-excelmacrotemplate"></a>`ExcelMacroTemplate` |  |  |
| <a name="con-powerpointpresentation"></a>`PowerPointPresentation` |  |  |
| <a name="con-powerpointmacropresentation"></a>`PowerPointMacroPresentation` |  |  |
| <a name="con-powerpointtemplate"></a>`PowerPointTemplate` |  |  |
| <a name="con-powerpointslideshow"></a>`PowerPointSlideshow` |  |  |
| <a name="con-otheropc"></a>`OtherOpc` | `string` |  |

### <a name="type-summary"></a>`summary`

```sml
type summary = {
  kind : doc_kind,
  conformance : OoxmlNs.conformance,
  hasMacros : bool,
  signed : bool,
  partCount : int,
  coreProperties : OpcProps.core_properties option,
  appProperties : OpcProps.app_properties option
}
```

High-level package summary returned by [`summarize`](#val-summarize).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.kind"></a>`kind` | `doc_kind` |  |
| <a name="fld-summary.conformance"></a>`conformance` | `OoxmlNs.conformance` |  |
| <a name="fld-summary.hasmacros"></a>`hasMacros` | `bool` |  |
| <a name="fld-summary.signed"></a>`signed` | `bool` |  |
| <a name="fld-summary.partcount"></a>`partCount` | `int` |  |
| <a name="fld-summary.coreproperties"></a>`coreProperties` | `OpcProps.core_properties option` |  |
| <a name="fld-summary.appproperties"></a>`appProperties` | `OpcProps.app_properties option` |  |

### <a name="val-detectkind"></a>`detectKind`

```sml
val detectKind : Opc.package -> doc_kind
```

`detectKind pkg` inspects the main document part's Content Type to classify `pkg`.

### <a name="val-kindname"></a>`kindName`

```sml
val kindName : doc_kind -> string
```

`kindName k` returns a readable label for `k`.

### <a name="val-summarize"></a>`summarize`

```sml
val summarize : Opc.package -> summary
```

`summarize pkg` returns a structured overview of `pkg`.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : Opc.package -> string
```

`extractText pkg` extracts readable plain text from any `.docx`, `.xlsx`, or `.pptx` package.

### <a name="val-convertconformance"></a>`convertConformance`

```sml
val convertConformance : OoxmlNs.conformance -> Opc.package -> Word8Vector.vector
```

`convertConformance target pkg` converts `pkg` between Strict and Transitional conformance.

Rewrites all OOXML namespace and relationship URIs to `target` and returns the new ZIP bytes.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : Opc.package -> unit Pretty.doc
```

`toPretty pkg` renders a readable summary and content overview as a `unit Pretty.doc`.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_sig.sml; do not edit.</sub>
