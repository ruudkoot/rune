# signature INI_POS

[INI](../README.md) &rsaquo; Data formats &rsaquo; **INI_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_pos\_sig.sml](../../../../lib/ini/ini_pos_sig.sml) |

## Synopsis

```sml
signature INI_POS
structure IniPos :> INI_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniPos`](../str/IniPos.md) |  | [lib/ini/ini\_pos.sml](../../../../lib/ini/ini_pos.sml) |

Source positions, spans, and structured diagnostics for INI parsing,
encoding, interpolation, path lookup, lossless editing, and emission.

Byte offsets use [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) via [`SourcePos.pos`](../../source/sig/SOURCE_POS.md#type-pos) so streaming multi-gigabyte
INI inputs works without overflow. Line and column numbers are 1-based, with
columns counted in Unicode scalar values.

## Interface

<pre>
signature INI_POS =
sig
  type <a href="#type-pos">pos</a> = SourcePos.pos
  type <a href="#type-span">span</a> = SourcePos.span
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-lexical">Lexical</a>
    | <a href="#con-syntax">Syntax</a>
    | <a href="#con-utf8">Utf8</a>
    | <a href="#con-encoding">Encoding</a>
    | <a href="#con-duplicatesection">DuplicateSection</a>
    | <a href="#con-duplicatekey">DuplicateKey</a>
    | <a href="#con-missingsectionheader">MissingSectionHeader</a>
    | <a href="#con-invalidsectionname">InvalidSectionName</a>
    | <a href="#con-invalidkeyname">InvalidKeyName</a>
    | <a href="#con-interpolationcycle">InterpolationCycle</a>
    | <a href="#con-interpolationsyntax">InterpolationSyntax</a>
    | <a href="#con-interpolationmissing">InterpolationMissing</a>
    | <a href="#con-typemismatch">TypeMismatch</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-path">Path</a>
    | <a href="#con-patch">Patch</a>
    | <a href="#con-serialization">Serialization</a>
    | <a href="#con-io">Io</a>
  type <a href="#type-error">error</a> = error_category SourcePos.diagnostic
  exception <a href="#exn-inierror">IniError</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-emptyspan">emptySpan</a> : span
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-formaterrorwithsource">formatErrorWithSource</a> : string * error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = SourcePos.pos
```

A point in an INI input stream: 0-based [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) byte offset, 0 bit
offset, and 1-based line and column.

### <a name="type-span"></a>`span`

```sml
type span = SourcePos.span
```

A source range between `startPos` and `endPos`, optionally tagged with
a file or stream name.

### <a name="type-error_category"></a>`error_category`

```sml
datatype error_category =
    Lexical
  | Syntax
  | Utf8
  | Encoding
  | DuplicateSection
  | DuplicateKey
  | MissingSectionHeader
  | InvalidSectionName
  | InvalidKeyName
  | InterpolationCycle
  | InterpolationSyntax
  | InterpolationMissing
  | TypeMismatch
  | Limit
  | Path
  | Patch
  | Serialization
  | Io
```

Classification of an INI error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lexical"></a>`Lexical` |  |  |
| <a name="con-syntax"></a>`Syntax` |  |  |
| <a name="con-utf8"></a>`Utf8` |  |  |
| <a name="con-encoding"></a>`Encoding` |  |  |
| <a name="con-duplicatesection"></a>`DuplicateSection` |  |  |
| <a name="con-duplicatekey"></a>`DuplicateKey` |  |  |
| <a name="con-missingsectionheader"></a>`MissingSectionHeader` |  |  |
| <a name="con-invalidsectionname"></a>`InvalidSectionName` |  |  |
| <a name="con-invalidkeyname"></a>`InvalidKeyName` |  |  |
| <a name="con-interpolationcycle"></a>`InterpolationCycle` |  |  |
| <a name="con-interpolationsyntax"></a>`InterpolationSyntax` |  |  |
| <a name="con-interpolationmissing"></a>`InterpolationMissing` |  |  |
| <a name="con-typemismatch"></a>`TypeMismatch` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-path"></a>`Path` |  |  |
| <a name="con-patch"></a>`Patch` |  |  |
| <a name="con-serialization"></a>`Serialization` |  |  |
| <a name="con-io"></a>`Io` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = error_category SourcePos.diagnostic
```

A structured INI error carrying category, short machine code, human
message, source span, and optional context note.

### <a name="exn-inierror"></a>`IniError`

```sml
exception IniError of error
```

Raised by INI parsers, interpolators, editors, combinators, and emitters.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, line 1, column 1.

**Example** `#line IniPos.start = 1 andalso #column IniPos.start = 1`

### <a name="val-emptyspan"></a>`emptySpan`

```sml
val emptySpan : span
```

A synthetic empty span at [`start`](#val-start) with no source name.

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats `p` as `"line:column"`.

**Example** `IniPos.formatPos IniPos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `IniPos.formatError {category = IniPos.Syntax, code = "E001", message = "unclosed section header", span = {source = SOME "app.ini", startPos = IniPos.start, endPos = IniPos.start}, context = NONE} = "app.ini:1:1: [Syntax/E001] unclosed section header"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, e)` formats `e` followed by the offending
source line and a caret underline pointing at [`span`](#type-span).

---

<sub>Generated by runedoc from lib/ini/ini\_pos\_sig.sml; do not edit.</sub>
