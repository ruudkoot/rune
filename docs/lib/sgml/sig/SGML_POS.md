# signature SGML_POS

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_pos\_sig.sml](../../../../lib/sgml/sgml_pos_sig.sml) |

## Synopsis

```sml
signature SGML_POS
structure SgmlPos :> SGML_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlPos`](../str/SgmlPos.md) | Source positions, spans, and structured diagnostics for lib/sgml. | [lib/sgml/sgml\_pos.sml](../../../../lib/sgml/sgml_pos.sml) |

Source positions, spans, and structured diagnostics for ISO 8879 SGML.

Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte SGML
documents works without overflow or heap allocation. Line and column
numbers are 1-based, with columns counted in Unicode scalar values.

## Interface

<pre>
signature SGML_POS =
sig
  type <a href="#type-pos">pos</a> = {<a href="#fld-pos.byteoffset">byteOffset</a> : int, <a href="#fld-pos.line">line</a> : int, <a href="#fld-pos.column">column</a> : int}
  type <a href="#type-span">span</a> = {<a href="#fld-span.source">source</a> : string option, <a href="#fld-span.startpos">startPos</a> : pos, <a href="#fld-span.endpos">endPos</a> : pos}
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-lexical">Lexical</a>
    | <a href="#con-syntax">Syntax</a>
    | <a href="#con-declaration">Declaration</a>
    | <a href="#con-dtd">Dtd</a>
    | <a href="#con-validity">Validity</a>
    | <a href="#con-entity">Entity</a>
    | <a href="#con-catalog">Catalog</a>
    | <a href="#con-link">Link</a>
    | <a href="#con-concur">Concur</a>
    | <a href="#con-encoding">Encoding</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-entityboundary">EntityBoundary</a>
    | <a href="#con-serialization">Serialization</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : error_category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : span,
    <a href="#fld-error.entitystack">entityStack</a> : string list
  }
  exception <a href="#exn-sgmlerror">SgmlError</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-spanat">spanAt</a> : string option * pos -&gt; span
  val <a href="#val-spanbetween">spanBetween</a> : span * span -&gt; span
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-formaterrorwithsource">formatErrorWithSource</a> : string -&gt; error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {byteOffset : int, line : int, column : int}
```

A point in an SGML input stream: 0-based byte offset and 1-based line
and column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.byteoffset"></a>`byteOffset` | `int` |  |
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
  | Syntax
  | Declaration
  | Dtd
  | Validity
  | Entity
  | Catalog
  | Link
  | Concur
  | Encoding
  | Limit
  | EntityBoundary
  | Serialization
```

Classification of an SGML error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lexical"></a>`Lexical` |  |  |
| <a name="con-syntax"></a>`Syntax` |  |  |
| <a name="con-declaration"></a>`Declaration` |  |  |
| <a name="con-dtd"></a>`Dtd` |  |  |
| <a name="con-validity"></a>`Validity` |  |  |
| <a name="con-entity"></a>`Entity` |  |  |
| <a name="con-catalog"></a>`Catalog` |  |  |
| <a name="con-link"></a>`Link` |  |  |
| <a name="con-concur"></a>`Concur` |  |  |
| <a name="con-encoding"></a>`Encoding` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-entityboundary"></a>`EntityBoundary` |  |  |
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

A structured SGML diagnostic carrying category, machine code, human
message, source span, and active entity expansion stack.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `error_category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `span` |  |
| <a name="fld-error.entitystack"></a>`entityStack` | `string list` |  |

### <a name="exn-sgmlerror"></a>`SgmlError`

```sml
exception SgmlError of error
```

Raised by SGML parsers, validators, builders, CST updaters, and writers.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, line 1, column 1.

**Example** `#byteOffset SgmlPos.start = 0 andalso #line SgmlPos.start = 1 andalso #column SgmlPos.start = 1`

### <a name="val-spanat"></a>`spanAt`

```sml
val spanAt : string option * pos -> span
```

`spanAt (source, p)` builds a zero-width span at `p`.

### <a name="val-spanbetween"></a>`spanBetween`

```sml
val spanBetween : span * span -> span
```

`spanBetween (s1, s2)` builds the span from `#startPos s1` to `#endPos s2`.

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats `p` as `"line:column"`.

**Example** `SgmlPos.formatPos SgmlPos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a concise single-line diagnostic.

**Example** `SgmlPos.formatError {category = SgmlPos.Syntax, code = "SYN", message = "bad", span = SgmlPos.spanAt (SOME "a.sgm", SgmlPos.start), entityStack = []} = "a.sgm:1:1: [Syntax/SYN] bad"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string -> error -> string
```

`formatErrorWithSource src e` formats `e` with a caret snippet from `src`.

---

<sub>Generated by runedoc from lib/sgml/sgml\_pos\_sig.sml; do not edit.</sub>
