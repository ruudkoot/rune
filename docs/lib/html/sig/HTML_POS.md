# signature HTML_POS

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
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

Source positions, spans, and structured WHATWG HTML5 diagnostics
(delegating to [`SourcePos`](../../source/str/SourcePos.md)).

Used across HTML5 tokenization, tree building, validation, and
serialization. Byte offsets use [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) for large-stream safety on
both 31-bit and 63-bit hosts. Line and column numbers are 1-based, with
columns counted in Unicode scalar values.

## Interface

<pre>
signature HTML_POS =
sig
  type <a href="#type-pos">pos</a> = SourcePos.pos
  type <a href="#type-span">span</a> = SourcePos.span
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-tokenize">Tokenize</a>
    | <a href="#con-treebuild">TreeBuild</a>
    | <a href="#con-encoding">Encoding</a>
    | <a href="#con-validation">Validation</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-serialization">Serialization</a>
  type <a href="#type-error">error</a> = error_category SourcePos.diagnostic
  exception <a href="#exn-htmlerror">HtmlError</a> of error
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

A point in an HTML input stream: 0-based byte offset and 1-based line
and column (delegating to [`SourcePos`](../../source/str/SourcePos.md)).

### <a name="type-span"></a>`span`

```sml
type span = SourcePos.span
```

A source range between `startPos` and `endPos`, optionally tagged with
a document URL or file name.

### <a name="type-error_category"></a>`error_category`

```sml
datatype error_category =
    Tokenize
  | TreeBuild
  | Encoding
  | Validation
  | Limit
  | Serialization
```

Classification of an HTML diagnostic.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tokenize"></a>`Tokenize` |  |  |
| <a name="con-treebuild"></a>`TreeBuild` |  |  |
| <a name="con-encoding"></a>`Encoding` |  |  |
| <a name="con-validation"></a>`Validation` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-serialization"></a>`Serialization` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = error_category SourcePos.diagnostic
```

A structured diagnostic carrying its category, canonical WHATWG section 13.2.2
kebab-case code, message, source span, and optional context.

### <a name="exn-htmlerror"></a>`HtmlError`

```sml
exception HtmlError of error
```

Raised on strict parse errors, resource limit violations, or strict
XML interop/serialization failures.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial source position at byte 0, bit 0, line 1, column 1.

**Example** `#line HtmlPos.start = 1 andalso #column HtmlPos.start = 1`

### <a name="val-emptyspan"></a>`emptySpan`

```sml
val emptySpan : span
```

A synthetic empty span at [`start`](#val-start) with no source name.

**Example** `#source HtmlPos.emptySpan = NONE`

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

**Example** `HtmlPos.formatPos HtmlPos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single diagnostic line.

**Example** `HtmlPos.formatError {category = HtmlPos.Tokenize, code = "eof-in-tag", message = "unexpected EOF", span = {source = SOME "test.html", startPos = HtmlPos.start, endPos = HtmlPos.start}, context = NONE} = "test.html:1:1: [Tokenize/eof-in-tag] unexpected EOF"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, e)` formats `e` followed by the offending
source line and caret underline.

---

<sub>Generated by runedoc from lib/html/html\_pos\_sig.sml; do not edit.</sub>
