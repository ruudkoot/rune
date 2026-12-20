# signature CL_SOURCE

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_SOURCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/syntax/cl\_source\_sig.sml](../../../../../lib/language/lisp/syntax/cl_source_sig.sml) |

## Synopsis

```sml
signature CL_SOURCE
structure ClSource :> CL_SOURCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClSource`](../str/ClSource.md) | Common Lisp source spans and diagnostic formatting. | [lib/language/lisp/syntax/cl\_source.sml](../../../../../lib/language/lisp/syntax/cl_source.sml) |

Common Lisp source spans and diagnostic formatting across UTF-8 source
buffers (docs/plans/language/lisp.md, M4).

Tracks file name and 1-based start/end line and column positions (counting
Unicode code points) for reader datums, error reporting, and downstream
macro expansion.

## Contents

[Source positions and spans](#source-positions-and-spans) &middot;
[Diagnostic formatting and Core conversion](#diagnostic-formatting-and-core-conversion)

## Interface

<pre>
signature CL_SOURCE =
sig
  type <a href="#type-pos">pos</a> = {<a href="#fld-pos.file">file</a> : string, <a href="#fld-pos.line">line</a> : int, <a href="#fld-pos.col">col</a> : int}
  type <a href="#type-span">span</a> = {<a href="#fld-span.file">file</a> : string, <a href="#fld-span.line">line</a> : int, <a href="#fld-span.col">col</a> : int, <a href="#fld-span.endline">endLine</a> : int, <a href="#fld-span.endcol">endCol</a> : int}
  val <a href="#val-nospan">noSpan</a> : span
  val <a href="#val-isnospan">isNoSpan</a> : span -&gt; bool
  val <a href="#val-makespan">makeSpan</a> : {<a href="#fld-makespan.file">file</a> : string, <a href="#fld-makespan.line">line</a> : int, <a href="#fld-makespan.col">col</a> : int, <a href="#fld-makespan.endline">endLine</a> : int, <a href="#fld-makespan.endcol">endCol</a> : int} -&gt; span
  val <a href="#val-frompositions">fromPositions</a> : pos * pos -&gt; span
  val <a href="#val-join">join</a> : span * span -&gt; span
  val <a href="#val-formatspan">formatSpan</a> : span -&gt; string
  val <a href="#val-formatrange">formatRange</a> : span -&gt; string
  val <a href="#val-formatdiagnostic">formatDiagnostic</a> : span * string * string -&gt; string
  val <a href="#val-tocorespan">toCoreSpan</a> : span -&gt; {<a href="#fld-tocorespan.file">file</a> : string, <a href="#fld-tocorespan.line">line</a> : int, <a href="#fld-tocorespan.col">col</a> : int}
end
</pre>

## Source positions and spans

### <a name="type-pos"></a>`pos`

```sml
type pos = {file : string, line : int, col : int}
```

Source position with file name and 1-based `line` and `col`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.file"></a>`file` | `string` |  |
| <a name="fld-pos.line"></a>`line` | `int` |  |
| <a name="fld-pos.col"></a>`col` | `int` |  |

### <a name="type-span"></a>`span`

```sml
type span = {file : string, line : int, col : int, endLine : int, endCol : int}
```

Source range from `(line, col)` inclusive to `(endLine, endCol)` exclusive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.file"></a>`file` | `string` |  |
| <a name="fld-span.line"></a>`line` | `int` |  |
| <a name="fld-span.col"></a>`col` | `int` |  |
| <a name="fld-span.endline"></a>`endLine` | `int` |  |
| <a name="fld-span.endcol"></a>`endCol` | `int` |  |

### <a name="val-nospan"></a>`noSpan`

```sml
val noSpan : span
```

Empty synthetic span used when no source location is available.

### <a name="val-isnospan"></a>`isNoSpan`

```sml
val isNoSpan : span -> bool
```

`isNoSpan sp` returns `true` iff `sp` is the empty synthetic span.

### <a name="val-makespan"></a>`makeSpan`

```sml
val makeSpan : {file : string, line : int, col : int, endLine : int, endCol : int} -> span
```

`makeSpan r` constructs a source span from `{file, line, col, endLine, endCol}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makespan.file"></a>`file` | `string` |  |
| <a name="fld-makespan.line"></a>`line` | `int` |  |
| <a name="fld-makespan.col"></a>`col` | `int` |  |
| <a name="fld-makespan.endline"></a>`endLine` | `int` |  |
| <a name="fld-makespan.endcol"></a>`endCol` | `int` |  |

### <a name="val-frompositions"></a>`fromPositions`

```sml
val fromPositions : pos * pos -> span
```

`fromPositions (start, stop)` builds a span from start and stop positions.

### <a name="val-join"></a>`join`

```sml
val join : span * span -> span
```

`join (a, b)` returns the minimal span covering both `a` and `b`.

## Diagnostic formatting and Core conversion

### <a name="val-formatspan"></a>`formatSpan`

```sml
val formatSpan : span -> string
```

`formatSpan sp` formats `sp` as `FILE:LINE:COL`, or `"<unknown>"` for [`noSpan`](#val-nospan).

### <a name="val-formatrange"></a>`formatRange`

```sml
val formatRange : span -> string
```

`formatRange sp` formats `sp` including its end line and column.

### <a name="val-formatdiagnostic"></a>`formatDiagnostic`

```sml
val formatDiagnostic : span * string * string -> string
```

`formatDiagnostic (sp, kind, msg)` formats `FILE:LINE:COL: KIND: MSG`.

### <a name="val-tocorespan"></a>`toCoreSpan`

```sml
val toCoreSpan : span -> {file : string, line : int, col : int}
```

`toCoreSpan sp` projects `sp` to `{file, line, col}` for [`ClCore`](../str/ClCore.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocorespan.file"></a>`file` | `string` |  |
| <a name="fld-tocorespan.line"></a>`line` | `int` |  |
| <a name="fld-tocorespan.col"></a>`col` | `int` |  |

---

<sub>Generated by runedoc from lib/language/lisp/syntax/cl\_source\_sig.sml; do not edit.</sub>
