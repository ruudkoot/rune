# signature XML_POS

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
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
validation and serialization (delegating to [`SourcePos`](../../source/str/SourcePos.md)).

Byte offsets use [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) for large-stream safety on both 31-bit and
63-bit hosts. Line and column numbers are 1-based, with columns counted in
Unicode scalar values.

## Interface

<pre>
signature XML_POS =
sig
  type <a href="#type-pos">pos</a> = SourcePos.pos
  type <a href="#type-span">span</a> = SourcePos.span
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
  type <a href="#type-error">error</a> = error_category SourcePos.diagnostic
  exception <a href="#exn-xmlerror">XmlError</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-emptyspan">emptySpan</a> : span
  val <a href="#val-spanat">spanAt</a> : string option * pos -&gt; span
  val <a href="#val-spanbetween">spanBetween</a> : span * span -&gt; span
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-formaterrorwithsource">formatErrorWithSource</a> : string * error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = SourcePos.pos
```

A point in an XML input stream: 0-based byte offset and 1-based line
and column (delegating to [`SourcePos`](../../source/str/SourcePos.md)).

### <a name="type-span"></a>`span`

```sml
type span = SourcePos.span
```

A source range between `startPos` and `endPos`, optionally tagged with
an entity or file name.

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
type error = error_category SourcePos.diagnostic
```

A structured XML error carrying category, short machine code, human
message, source span and optional context (e.g. active entity stack).

### <a name="exn-xmlerror"></a>`XmlError`

```sml
exception XmlError of error
```

Raised by XML parsers, validators, combinators and serializers.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, bit 0, line 1, column 1.

**Example** `#line XmlPos.start = 1 andalso #column XmlPos.start = 1`

### <a name="val-emptyspan"></a>`emptySpan`

```sml
val emptySpan : span
```

A synthetic empty span at [`start`](#val-start) with no source name.

**Example** `#source XmlPos.emptySpan = NONE`

### <a name="val-spanat"></a>`spanAt`

```sml
val spanAt : string option * pos -> span
```

`spanAt (source, p)` constructs a zero-width span at position `p`.

### <a name="val-spanbetween"></a>`spanBetween`

```sml
val spanBetween : span * span -> span
```

`spanBetween (a, b)` merges spans `a` and `b` from `#startPos a` to `#endPos b`.

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats `p` as `"line:column"`.

**Example** `XmlPos.formatPos XmlPos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `XmlPos.formatError {category = XmlPos.WellFormedness, code = "WFC", message = "bad", span = {source = SOME "a.xml", startPos = XmlPos.start, endPos = XmlPos.start}, context = NONE} = "a.xml:1:1: [WellFormedness/WFC] bad"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, e)` formats `e` followed by the offending line
and caret underline from `src`.

---

<sub>Generated by runedoc from lib/xml/xml\_pos\_sig.sml; do not edit.</sub>
