# signature XML_POS

[XML](../README.md) &rsaquo; XML &rsaquo; **XML_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_pos\_sig.sml](../../../../lib/xml/xml_pos_sig.sml) |

## Synopsis

```sml
signature XML_POS
structure XmlPos :> XML_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlPos`](../str/XmlPos.md) |  | [lib/xml/xml\_pos.sml](../../../../lib/xml/xml_pos.sml) |

Source positions, spans and structured diagnostics for XML parsing,
validation and serialization.

Byte offsets use [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) so streaming multi-gigabyte documents works
without overflow even on 31-bit SML hosts. Line and column numbers are
1-based, with columns counted in Unicode scalar values.

## Interface

<pre>
signature XML_POS =
sig
  type <a href="#type-pos">pos</a> = {<a href="#fld-pos.byteoffset">byteOffset</a> : IntInf.int, <a href="#fld-pos.line">line</a> : int, <a href="#fld-pos.column">column</a> : int}
  type <a href="#type-span">span</a> = {<a href="#fld-span.source">source</a> : string option, <a href="#fld-span.startpos">startPos</a> : pos, <a href="#fld-span.endpos">endPos</a> : pos}
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-lexical">Lexical</a>
    | <a href="#con-wellformedness">WellFormedness</a>
    | <a href="#con-namespace">Namespace</a>
    | <a href="#con-validity">Validity</a>
    | <a href="#con-encoding">Encoding</a>
    | <a href="#con-normalization">Normalization</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-externalentity">ExternalEntity</a>
    | <a href="#con-serialization">Serialization</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : error_category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : span,
    <a href="#fld-error.entitystack">entityStack</a> : string list
  }
  exception <a href="#exn-xmlerror">XmlError</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {byteOffset : IntInf.int, line : int, column : int}
```

A point in an XML input stream: 0-based byte offset and 1-based line
and column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.byteoffset"></a>`byteOffset` | `IntInf.int` |  |
| <a name="fld-pos.line"></a>`line` | `int` |  |
| <a name="fld-pos.column"></a>`column` | `int` |  |

### <a name="type-span"></a>`span`

```sml
type span = {source : string option, startPos : pos, endPos : pos}
```

A source range between `startPos` and `endPos`, optionally tagged with
an entity or file name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.source"></a>`source` | `string option` |  |
| <a name="fld-span.startpos"></a>`startPos` | `pos` |  |
| <a name="fld-span.endpos"></a>`endPos` | `pos` |  |

### <a name="type-error_category"></a>`error_category`

```sml
datatype error_category =
    Lexical
  | WellFormedness
  | Namespace
  | Validity
  | Encoding
  | Normalization
  | Limit
  | ExternalEntity
  | Serialization
```

Classification of an XML error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lexical"></a>`Lexical` |  |  |
| <a name="con-wellformedness"></a>`WellFormedness` |  |  |
| <a name="con-namespace"></a>`Namespace` |  |  |
| <a name="con-validity"></a>`Validity` |  |  |
| <a name="con-encoding"></a>`Encoding` |  |  |
| <a name="con-normalization"></a>`Normalization` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-externalentity"></a>`ExternalEntity` |  |  |
| <a name="con-serialization"></a>`Serialization` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = {
  category : error_category,
  code : string,
  message : string,
  span : span,
  entityStack : string list
}
```

A structured XML error carrying category, short machine code, human
message, source span and active entity expansion stack.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `error_category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `span` |  |
| <a name="fld-error.entitystack"></a>`entityStack` | `string list` |  |

### <a name="exn-xmlerror"></a>`XmlError`

```sml
exception XmlError of error
```

Raised by XML parsers, validators, combinators and serializers.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, line 1, column 1.

**Example** `#line start = 1 andalso #column start = 1`

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats `p` as `"line:column"`.

**Example** `formatPos start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `formatError {category = WellFormedness, code = "WFC", message = "bad", span = {source = SOME "a.xml", startPos = start, endPos = start}, entityStack = []} = "a.xml:1:1: [WellFormedness/WFC] bad"`

---

<sub>Generated by runedoc from lib/xml/xml\_pos\_sig.sml; do not edit.</sub>
