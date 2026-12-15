# signature YAML_POS

[YAML](../README.md) &rsaquo; YAML &rsaquo; **YAML_POS**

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

Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte YAML
streams works without overflow or heap allocation. Line and column numbers
are 1-based, with columns counted in Unicode scalar values.

## Interface

<pre>
signature YAML_POS =
sig
  type <a href="#type-pos">pos</a> = {<a href="#fld-pos.byteoffset">byteOffset</a> : int, <a href="#fld-pos.line">line</a> : int, <a href="#fld-pos.column">column</a> : int}
  type <a href="#type-span">span</a> = {<a href="#fld-span.source">source</a> : string option, <a href="#fld-span.startpos">startPos</a> : pos, <a href="#fld-span.endpos">endPos</a> : pos}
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
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : error_category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : span,
    <a href="#fld-error.context">context</a> : string option
  }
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
type pos = {byteOffset : int, line : int, column : int}
```

A point in a YAML input stream: 0-based byte offset and 1-based line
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
a file or stream name.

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
type error = {
  category : error_category,
  code : string,
  message : string,
  span : span,
  context : string option
}
```

A structured YAML error carrying category, short machine code, human
message, source span, and optional context note.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `error_category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `span` |  |
| <a name="fld-error.context"></a>`context` | `string option` |  |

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
