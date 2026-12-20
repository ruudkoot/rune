# signature HS_SOURCE

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **HS_SOURCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/source\_sig.sml](../../../../../lib/language/haskell/source_sig.sml) |

## Synopsis

```sml
signature HS_SOURCE
structure HsSource :> HS_SOURCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HsSource`](../str/HsSource.md) |  | [lib/language/haskell/source.sml](../../../../../lib/language/haskell/source.sml) |

Haskell source text: spans, positions and the errors of the front end.

A position is a byte offset of the file everywhere inside the front end,
as it is inside Rune's compiler (docs/diagnostics.md, Columns), and a
span is the compiler's span, as lib/compiler's Source has it, so that a
driver can show a diagnostic of `lib/language/haskell` as it shows its own. A line and a
column are worked out only where a diagnostic is shown.

## Interface

<pre>
signature HS_SOURCE =
sig
  type <a href="#type-span">span</a> = {<a href="#fld-span.file">file</a> : string, <a href="#fld-span.start">start</a> : int, <a href="#fld-span.stop">stop</a> : int}
  val <a href="#val-nospan">noSpan</a> : span
  val <a href="#val-join">join</a> : span * span -&gt; span
  type <a href="#type-text">text</a>
  val <a href="#val-text">text</a> : {<a href="#fld-text.file">file</a> : string, <a href="#fld-text.bytes">bytes</a> : string} -&gt; text
  val <a href="#val-preprocessed">preprocessed</a> : {<a href="#fld-preprocessed.file">file</a> : string, <a href="#fld-preprocessed.bytes">bytes</a> : string, <a href="#fld-preprocessed.lines">lines</a> : int vector} -&gt; text
  val <a href="#val-file">file</a> : text -&gt; string
  val <a href="#val-bytes">bytes</a> : text -&gt; string
  val <a href="#val-position">position</a> : text * int -&gt; {<a href="#fld-position.line">line</a> : int, <a href="#fld-position.column">column</a> : int}
  exception <a href="#exn-error">Error</a> of span * string
  val <a href="#val-message">message</a> : text * span * string -&gt; string
end
</pre>

### <a name="type-span"></a>`span`

```sml
type span = {file : string, start : int, stop : int}
```

The bytes from `start` up to `stop` of the file named [`file`](#val-file).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.file"></a>`file` | `string` |  |
| <a name="fld-span.start"></a>`start` | `int` |  |
| <a name="fld-span.stop"></a>`stop` | `int` |  |

### <a name="val-nospan"></a>`noSpan`

```sml
val noSpan : span
```

The span of no text, for a node that a tool made rather than the
parser read.

### <a name="val-join"></a>`join`

```sml
val join : span * span -> span
```

`join (a, b)` is the span from the first byte of either to the last
of either; the file is `a`'s.

### <a name="type-text"></a>`text`

```sml
type text
```

A file's name and bytes, with where each of its lines begins.

### <a name="val-text"></a>`text`

```sml
val text : {file : string, bytes : string} -> text
```

`text {file, bytes}` is the text of a file, with its table of lines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text.file"></a>`file` | `string` |  |
| <a name="fld-text.bytes"></a>`bytes` | `string` |  |

### <a name="val-preprocessed"></a>`preprocessed`

```sml
val preprocessed : {file : string, bytes : string, lines : int vector} -> text
```

`preprocessed {file, bytes, lines}` is the text `bytes` a
preprocessor made of the file `file`, its lines numbered by `lines`.

Its line k, from 0, is said to be the file's line
`Vector.sub (lines, k)` (one past them all, the last's; where `lines`
is empty, line k + 1, as [`text`](#val-text) has it), so that a position in it is
said where it was written: CPP's text of a module (HsCpp.program), a
line an `#include` inserts said at the `#include`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-preprocessed.file"></a>`file` | `string` |  |
| <a name="fld-preprocessed.bytes"></a>`bytes` | `string` |  |
| <a name="fld-preprocessed.lines"></a>`lines` | `int vector` |  |

### <a name="val-file"></a>`file`

```sml
val file : text -> string
```

`file t` is the name `t` was made with.

### <a name="val-bytes"></a>`bytes`

```sml
val bytes : text -> string
```

`bytes t` is the bytes `t` was made with.

### <a name="val-position"></a>`position`

```sml
val position : text * int -> {line : int, column : int}
```

`position (t, offset)` is the line of the byte `offset`, from 1, and
its column, from 1, counting the characters before it on its line.

A preprocessed text's line is the one its `lines` say. A code point
of UTF-8 counts one, and so does a byte that is not UTF-8. A tab
counts one, as rustc and Emacs count (docs/diagnostics.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-position.line"></a>`line` | `int` |  |
| <a name="fld-position.column"></a>`column` | `int` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of span * string
```

An error of the front end: where, and what, in a message that starts
lowercase and names the construct.

### <a name="val-message"></a>`message`

```sml
val message : text * span * string -> string
```

`message (t, span, msg)` is the first line of a diagnostic, as Rune's
compiler prints it.

It is `FILE:LINE:COL: error: MESSAGE`, where `FILE` has its control
characters escaped as `\u{1B}`.

---

<sub>Generated by runedoc from lib/language/haskell/source\_sig.sml; do not edit.</sub>
