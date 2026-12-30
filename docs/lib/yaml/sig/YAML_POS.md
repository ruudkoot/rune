# signature YAML_POS

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_pos\_sig.sml](../../../../lib/yaml/yaml_pos_sig.sml) |

## Synopsis

```sml
signature YAML_POS
structure YamlPos :> YAML_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlPos`](../str/YamlPos.md) |  | [lib/yaml/yaml\_pos.sml](../../../../lib/yaml/yaml_pos.sml) |

Source positions, spans, and structured diagnostics for YAML lexing,
parsing, schema resolution, path lookup, lossless editing, and emission.

Byte offsets use [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) via [`SourcePos.pos`](../../source/sig/SOURCE_POS.md#type-pos) so streaming multi-gigabyte
YAML streams works without overflow. Line and column numbers are 1-based,
with columns counted in Unicode scalar values.

## Interface

<pre>
signature YAML_POS =
sig
  type <a href="#type-pos">pos</a> = SourcePos.pos
  type <a href="#type-span">span</a> = SourcePos.span
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-lexical">Lexical</a>
    | <a href="#con-syntax">Syntax</a>
    | <a href="#con-directive">Directive</a>
    | <a href="#con-tag">Tag</a>
    | <a href="#con-anchor">Anchor</a>
    | <a href="#con-alias">Alias</a>
    | <a href="#con-cyclicalias">CyclicAlias</a>
    | <a href="#con-duplicatekey">DuplicateKey</a>
    | <a href="#con-schema">Schema</a>
    | <a href="#con-encoding">Encoding</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-path">Path</a>
    | <a href="#con-patch">Patch</a>
    | <a href="#con-serialization">Serialization</a>
    | <a href="#con-io">Io</a>
  type <a href="#type-error">error</a> = error_category SourcePos.diagnostic
  exception <a href="#exn-yamlerror">YamlError</a> of error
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

A point in a YAML input stream: 0-based [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) byte offset, 0 bit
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
  | Directive
  | Tag
  | Anchor
  | Alias
  | CyclicAlias
  | DuplicateKey
  | Schema
  | Encoding
  | Limit
  | Path
  | Patch
  | Serialization
  | Io
```

Classification of a YAML error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lexical"></a>`Lexical` |  |  |
| <a name="con-syntax"></a>`Syntax` |  |  |
| <a name="con-directive"></a>`Directive` |  |  |
| <a name="con-tag"></a>`Tag` |  |  |
| <a name="con-anchor"></a>`Anchor` |  |  |
| <a name="con-alias"></a>`Alias` |  |  |
| <a name="con-cyclicalias"></a>`CyclicAlias` |  |  |
| <a name="con-duplicatekey"></a>`DuplicateKey` |  |  |
| <a name="con-schema"></a>`Schema` |  |  |
| <a name="con-encoding"></a>`Encoding` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-path"></a>`Path` |  |  |
| <a name="con-patch"></a>`Patch` |  |  |
| <a name="con-serialization"></a>`Serialization` |  |  |
| <a name="con-io"></a>`Io` |  |  |

### <a name="type-error"></a>`error`

```sml
type error = error_category SourcePos.diagnostic
```

A structured YAML error carrying category, short machine code, human
message, source span, and optional context note.

### <a name="exn-yamlerror"></a>`YamlError`

```sml
exception YamlError of error
```

Raised by YAML parsers, schema resolvers, editors, combinators, and
emitters.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, line 1, column 1.

**Example** `#line YamlPos.start = 1 andalso #column YamlPos.start = 1`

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

**Example** `YamlPos.formatPos YamlPos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `YamlPos.formatError {category = YamlPos.Syntax, code = "E001", message = "bad indent", span = {source = SOME "a.yaml", startPos = YamlPos.start, endPos = YamlPos.start}, context = NONE} = "a.yaml:1:1: [Syntax/E001] bad indent"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, e)` formats `e` followed by the offending
source line and a caret underline pointing at [`span`](#type-span).

---

<sub>Generated by runedoc from lib/yaml/yaml\_pos\_sig.sml; do not edit.</sub>
