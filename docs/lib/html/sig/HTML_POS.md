# signature HTML_POS

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_pos\_sig.sml](../../../../lib/html/html_pos_sig.sml) |

## Synopsis

```sml
signature HTML_POS
structure HtmlPos :> HTML_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlPos`](../str/HtmlPos.md) |  | [lib/html/html\_pos.sml](../../../../lib/html/html_pos.sml) |

Source positions, spans, error categories, and canonical WHATWG §13.2.2
parse error codes for HTML syntax processing.

## Interface

<pre>
signature HTML_POS =
sig
  type <a href="#type-pos">pos</a> = {<a href="#fld-pos.byteoffset">byteOffset</a> : int, <a href="#fld-pos.line">line</a> : int, <a href="#fld-pos.column">column</a> : int}
  type <a href="#type-span">span</a> = {<a href="#fld-span.source">source</a> : string option, <a href="#fld-span.startpos">startPos</a> : pos, <a href="#fld-span.endpos">endPos</a> : pos}
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-tokenize">Tokenize</a>
    | <a href="#con-treebuild">TreeBuild</a>
    | <a href="#con-encoding">Encoding</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-serialization">Serialization</a>
    | <a href="#con-validation">Validation</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : error_category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : span
  }
  exception <a href="#exn-htmlerror">HtmlError</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {byteOffset : int, line : int, column : int}
```

A point in an HTML input stream: 0-based byte offset and 1-based line
and column numbers.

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
a file or resource name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.source"></a>`source` | `string option` |  |
| <a name="fld-span.startpos"></a>`startPos` | `pos` |  |
| <a name="fld-span.endpos"></a>`endPos` | `pos` |  |

### <a name="type-error_category"></a>`error_category`

```sml
datatype error_category =
    Tokenize
  | TreeBuild
  | Encoding
  | Limit
  | Serialization
  | Validation
```

Classification of an HTML processing diagnostic or error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tokenize"></a>`Tokenize` |  |  |
| <a name="con-treebuild"></a>`TreeBuild` |  |  |
| <a name="con-encoding"></a>`Encoding` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-serialization"></a>`Serialization` |  |  |
| <a name="con-validation"></a>`Validation` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = {
  category : error_category,
  code : string,
  message : string,
  span : span
}
```

A structured HTML error carrying classification, canonical WHATWG code,
human message, and source span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `error_category` |  |
| <a name="fld-error.code"></a>`code` | `string` | canonical WHATWG §13.2.2 kebab-case code when applicable |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `span` |  |

### <a name="exn-htmlerror"></a>`HtmlError`

```sml
exception HtmlError of error
```

Raised by HTML parsers, validators, combinators, and serializers when
configured in strict mode or encountering fatal limit violations.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, line 1, column 1.

**Example** `#line HtmlPos.start = 1 andalso #column HtmlPos.start = 1 andalso #byteOffset HtmlPos.start = 0`

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats `p` as `"line:column"`.

**Example** `HtmlPos.formatPos HtmlPos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `HtmlPos.formatError {category = HtmlPos.Tokenize, code = "eof-in-tag", message = "unexpected EOF", span = {source = SOME "test.html", startPos = HtmlPos.start, endPos = HtmlPos.start}} = "test.html:1:1: [Tokenize/eof-in-tag] unexpected EOF"`

---

<sub>Generated by runedoc from lib/html/html\_pos\_sig.sml; do not edit.</sub>
