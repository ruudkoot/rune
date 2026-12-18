# signature SOURCE_POS

[Source Positions](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **SOURCE_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/source/source\_pos\_sig.sml](../../../../lib/source/source_pos_sig.sml) |

## Synopsis

```sml
signature SOURCE_POS
structure SourcePos :> SOURCE_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SourcePos`](../str/SourcePos.md) |  | [lib/source/source\_pos.sml](../../../../lib/source/source_pos.sml) |

Portable source positions, byte/bit spans, and caret-underlined diagnostic
rendering shared across parsers, validators, and lossless CST editors.

Byte offsets use [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) for large-stream safety on both 31-bit and
63-bit hosts (`bitOffset` is `0` for byte-oriented formats and `0..7` for
bit-oriented formats such as ASN.1 PER). Line and column numbers are
1-based, with columns counted in Unicode scalar values.

## Interface

<pre>
signature SOURCE_POS =
sig
  type <a href="#type-pos">pos</a> = {
    <a href="#fld-pos.byteoffset">byteOffset</a> : IntInf.int,
    <a href="#fld-pos.bitoffset">bitOffset</a> : int,
    <a href="#fld-pos.line">line</a> : int,
    <a href="#fld-pos.column">column</a> : int
  }
  type <a href="#type-span">span</a> = {
    <a href="#fld-span.source">source</a> : string option,
    <a href="#fld-span.startpos">startPos</a> : pos,
    <a href="#fld-span.endpos">endPos</a> : pos
  }
  type 'cat <a href="#type-diagnostic">diagnostic</a> = {
    <a href="#fld-diagnostic.category">category</a> : 'cat,
    <a href="#fld-diagnostic.code">code</a> : string,
    <a href="#fld-diagnostic.message">message</a> : string,
    <a href="#fld-diagnostic.span">span</a> : span,
    <a href="#fld-diagnostic.context">context</a> : string option
  }
  val <a href="#val-start">start</a> : pos
  val <a href="#val-emptyspan">emptySpan</a> : span
  val <a href="#val-atbyte">atByte</a> : string option * IntInf.int -&gt; span
  val <a href="#val-byterange">byteRange</a> : string option * IntInf.int * IntInf.int -&gt; span
  val <a href="#val-spanat">spanAt</a> : string option * pos -&gt; span
  val <a href="#val-spanbetween">spanBetween</a> : span * span -&gt; span
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formatspan">formatSpan</a> : span -&gt; string
  val <a href="#val-extractline">extractLine</a> : string * int -&gt; string option
  val <a href="#val-formatdiagnostic">formatDiagnostic</a> : ('cat -&gt; string) -&gt; 'cat diagnostic -&gt; string
  val <a href="#val-formatdiagnosticwithsource">formatDiagnosticWithSource</a> : ('cat -&gt; string) -&gt; string * 'cat diagnostic -&gt; string
  val <a href="#val-formathexdump">formatHexDump</a> : Word8Vector.vector * IntInf.int * int -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {
  byteOffset : IntInf.int,
  bitOffset : int,
  line : int,
  column : int
}
```

A point in a text or binary stream.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.byteoffset"></a>`byteOffset` | `IntInf.int` |  |
| <a name="fld-pos.bitoffset"></a>`bitOffset` | `int` |  |
| <a name="fld-pos.line"></a>`line` | `int` |  |
| <a name="fld-pos.column"></a>`column` | `int` |  |

### <a name="type-span"></a>`span`

```sml
type span = {
  source : string option,
  startPos : pos,
  endPos : pos
}
```

A source range between `startPos` and `endPos`, optionally tagged with a
file, stream, or entity name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.source"></a>`source` | `string option` |  |
| <a name="fld-span.startpos"></a>`startPos` | `pos` |  |
| <a name="fld-span.endpos"></a>`endPos` | `pos` |  |

### <a name="type-diagnostic"></a>`diagnostic`

```sml
type 'cat diagnostic = {
  category : 'cat,
  code : string,
  message : string,
  span : span,
  context : string option
}
```

Generic diagnostic record parameterized by domain error category `'cat`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagnostic.category"></a>`category` | `'cat` |  |
| <a name="fld-diagnostic.code"></a>`code` | `string` |  |
| <a name="fld-diagnostic.message"></a>`message` | `string` |  |
| <a name="fld-diagnostic.span"></a>`span` | `span` |  |
| <a name="fld-diagnostic.context"></a>`context` | `string option` |  |

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte 0, bit 0, line 1, column 1.

**Example** `#line SourcePos.start = 1 andalso #column SourcePos.start = 1`

### <a name="val-emptyspan"></a>`emptySpan`

```sml
val emptySpan : span
```

A synthetic empty span at [`start`](#val-start) with no source name.

**Example** `#source SourcePos.emptySpan = NONE`

### <a name="val-atbyte"></a>`atByte`

```sml
val atByte : string option * IntInf.int -> span
```

`atByte (source, offset)` constructs a zero-width binary span at `offset`.

### <a name="val-byterange"></a>`byteRange`

```sml
val byteRange : string option * IntInf.int * IntInf.int -> span
```

`byteRange (source, lo, hi)` constructs a binary span from `lo` to `hi`.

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

`formatPos p` formats `p` as `"line:column"` (or `"byte N"` when `line = 0`).

**Example** `SourcePos.formatPos SourcePos.start = "1:1"`

### <a name="val-formatspan"></a>`formatSpan`

```sml
val formatSpan : span -> string
```

`formatSpan sp` formats `sp` with its source name if present.

**Example** `SourcePos.formatSpan {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start} = "a.json:1:1"`

### <a name="val-extractline"></a>`extractLine`

```sml
val extractLine : string * int -> string option
```

`extractLine (src, lineNum)` returns 1-based line `lineNum` of `src` without its trailing newline, or `NONE`.

**Example** `SourcePos.extractLine ("a\nb\nc", 2) = SOME "b"`

### <a name="val-formatdiagnostic"></a>`formatDiagnostic`

```sml
val formatDiagnostic : ('cat -> string) -> 'cat diagnostic -> string
```

`formatDiagnostic categoryToString d` formats `d` as a single diagnostic line.

**Example** `SourcePos.formatDiagnostic (fn s => s) {category = "Syntax", code = "E001", message = "bad", span = {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start}, context = NONE} = "a.json:1:1: [Syntax/E001] bad"`

### <a name="val-formatdiagnosticwithsource"></a>`formatDiagnosticWithSource`

```sml
val formatDiagnosticWithSource : ('cat -> string) -> string * 'cat diagnostic -> string
```

`formatDiagnosticWithSource categoryToString (src, d)` formats `d` followed by the offending line and caret underline.

### <a name="val-formathexdump"></a>`formatHexDump`

```sml
val formatHexDump : Word8Vector.vector * IntInf.int * int -> string
```

`formatHexDump (bytes, offset, window)` formats a hex-and-ASCII excerpt around byte `offset` for binary diagnostics.

---

<sub>Generated by runedoc from lib/source/source\_pos\_sig.sml; do not edit.</sub>
