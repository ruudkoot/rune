# signature PL_SOURCE

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_SOURCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/syntax/source\_sig.sml](../../../../../lib/language/prolog/syntax/source_sig.sml) |

## Synopsis

```sml
signature PL_SOURCE
structure PlSource :> PL_SOURCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlSource`](../str/PlSource.md) |  | [lib/language/prolog/syntax/source.sml](../../../../../lib/language/prolog/syntax/source.sml) |

Prolog source text: spans, line/column lookup, and syntax errors.

Every token and AST node carries a [`span`](#type-span) recording its file name, byte
offsets `[start, stop)`, and 1-based starting line and column. Syntax
errors carry both a span and an ISO `syntax_error` culprit tag.

## Interface

<pre>
signature PL_SOURCE =
sig
  type <a href="#type-span">span</a> = {<a href="#fld-span.file">file</a> : string, <a href="#fld-span.start">start</a> : int, <a href="#fld-span.stop">stop</a> : int, <a href="#fld-span.line">line</a> : int, <a href="#fld-span.column">column</a> : int}
  val <a href="#val-nospan">noSpan</a> : span
  val <a href="#val-make">make</a> : {<a href="#fld-make.file">file</a> : string, <a href="#fld-make.start">start</a> : int, <a href="#fld-make.stop">stop</a> : int, <a href="#fld-make.line">line</a> : int, <a href="#fld-make.column">column</a> : int} -&gt; span
  val <a href="#val-join">join</a> : span * span -&gt; span
  type <a href="#type-text">text</a>
  val <a href="#val-text">text</a> : {<a href="#fld-text.file">file</a> : string, <a href="#fld-text.bytes">bytes</a> : string} -&gt; text
  val <a href="#val-file">file</a> : text -&gt; string
  val <a href="#val-bytes">bytes</a> : text -&gt; string
  val <a href="#val-position">position</a> : text * int -&gt; {<a href="#fld-position.line">line</a> : int, <a href="#fld-position.column">column</a> : int}
  val <a href="#val-spanof">spanOf</a> : text * int * int -&gt; span
  val <a href="#val-formatspan">formatSpan</a> : span -&gt; string
  exception <a href="#exn-syntaxerror">SyntaxError</a> of {<a href="#fld-syntaxerror.span">span</a> : span, <a href="#fld-syntaxerror.kind">kind</a> : string, <a href="#fld-syntaxerror.message">message</a> : string}
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : span, <a href="#fld-formaterror.kind">kind</a> : string, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
end
</pre>

### <a name="type-span"></a>`span`

```sml
type span = {file : string, start : int, stop : int, line : int, column : int}
```

A half-open byte range `[start, stop)` in [`file`](#val-file) with 1-based `line` and
`column` at `start`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.file"></a>`file` | `string` |  |
| <a name="fld-span.start"></a>`start` | `int` |  |
| <a name="fld-span.stop"></a>`stop` | `int` |  |
| <a name="fld-span.line"></a>`line` | `int` |  |
| <a name="fld-span.column"></a>`column` | `int` |  |

### <a name="val-nospan"></a>`noSpan`

```sml
val noSpan : span
```

The empty synthetic span used for nodes not read from source text.

### <a name="val-make"></a>`make`

```sml
val make : {file : string, start : int, stop : int, line : int, column : int} -> span
```

`make {file, start, stop, line, column}` constructs a span from its fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.file"></a>`file` | `string` |  |
| <a name="fld-make.start"></a>`start` | `int` |  |
| <a name="fld-make.stop"></a>`stop` | `int` |  |
| <a name="fld-make.line"></a>`line` | `int` |  |
| <a name="fld-make.column"></a>`column` | `int` |  |

### <a name="val-join"></a>`join`

```sml
val join : span * span -> span
```

`join (a, b)` is the minimal span covering both `a` and `b`.

When either span is [`noSpan`](#val-nospan), the other is returned. Otherwise the earlier
start determines [`file`](#val-file), `start`, `line`, and `column`, and `stop` is the
maximum of both end offsets.

### <a name="type-text"></a>`text`

```sml
type text
```

A source file buffer with precomputed line-start byte offsets.

### <a name="val-text"></a>`text`

```sml
val text : {file : string, bytes : string} -> text
```

`text {file, bytes}` indexes the line starts of UTF-8 source `bytes` for
file name `file`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text.file"></a>`file` | `string` |  |
| <a name="fld-text.bytes"></a>`bytes` | `string` |  |

### <a name="val-file"></a>`file`

```sml
val file : text -> string
```

`file t` is the file name associated with `t`.

### <a name="val-bytes"></a>`bytes`

```sml
val bytes : text -> string
```

`bytes t` is the raw UTF-8 byte content of `t`.

### <a name="val-position"></a>`position`

```sml
val position : text * int -> {line : int, column : int}
```

`position (t, offset)` is the 1-based `{line, column}` of byte `offset` in
`t`, counting UTF-8 code points along the line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-position.line"></a>`line` | `int` |  |
| <a name="fld-position.column"></a>`column` | `int` |  |

### <a name="val-spanof"></a>`spanOf`

```sml
val spanOf : text * int * int -> span
```

`spanOf (t, start, stop)` builds a [`span`](#type-span) covering bytes `[start, stop)`
in `t` with its computed 1-based starting line and column.

### <a name="val-formatspan"></a>`formatSpan`

```sml
val formatSpan : span -> string
```

`formatSpan sp` formats `sp` as `FILE:LINE:COLUMN`, escaping control
characters in the file name.

### <a name="exn-syntaxerror"></a>`SyntaxError`

```sml
exception SyntaxError of {span : span, kind : string, message : string}
```

Raised on any ISO Prolog lexical or syntactic error, carrying its source
span, ISO `syntax_error` culprit atom `kind`, and diagnostic `message`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syntaxerror.span"></a>`span` | `span` |  |
| <a name="fld-syntaxerror.kind"></a>`kind` | `string` |  |
| <a name="fld-syntaxerror.message"></a>`message` | `string` |  |

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : span, kind : string, message : string} -> string
```

`formatError {span, kind, message}` formats a syntax error diagnostic line
as `FILE:LINE:COLUMN: syntax_error(KIND): MESSAGE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `string` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

---

<sub>Generated by runedoc from lib/language/prolog/syntax/source\_sig.sml; do not edit.</sub>
