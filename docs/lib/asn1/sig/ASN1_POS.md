# signature ASN1_POS

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_POS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_pos\_sig.sml](../../../../lib/asn1/asn1_pos_sig.sml) |

## Synopsis

```sml
signature ASN1_POS
structure Asn1Pos :> ASN1_POS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Pos`](../str/Asn1Pos.md) |  | [lib/asn1/asn1\_pos.sml](../../../../lib/asn1/asn1_pos.sml) |

Source positions, byte/bit spans, and structured diagnostics for binary
BER/DER/CER/OER/PER streams, PEM bundles, Value Notation, and .asn schemas.

Text line and column numbers are 1-based; binary offsets are 0-based byte
offsets with optional 0..7 intra-byte bit offsets for PER diagnostics.

## Interface

<pre>
signature ASN1_POS =
sig
  type <a href="#type-pos">pos</a> = {
    <a href="#fld-pos.byteoffset">byteOffset</a> : int,
    <a href="#fld-pos.bitoffset">bitOffset</a> : int,
    <a href="#fld-pos.line">line</a> : int,
    <a href="#fld-pos.column">column</a> : int
  }
  type <a href="#type-span">span</a> = {
    <a href="#fld-span.source">source</a> : string option,
    <a href="#fld-span.startpos">startPos</a> : pos,
    <a href="#fld-span.endpos">endPos</a> : pos
  }
  datatype <a href="#type-error_category">error_category</a> =
      <a href="#con-lexical">Lexical</a>
    | <a href="#con-tag">Tag</a>
    | <a href="#con-length">Length</a>
    | <a href="#con-content">Content</a>
    | <a href="#con-canonical">Canonical</a>
    | <a href="#con-indefinite">Indefinite</a>
    | <a href="#con-pem">Pem</a>
    | <a href="#con-schema">Schema</a>
    | <a href="#con-constraint">Constraint</a>
    | <a href="#con-per">Per</a>
    | <a href="#con-oer">Oer</a>
    | <a href="#con-xer">Xer</a>
    | <a href="#con-jer">Jer</a>
    | <a href="#con-path">Path</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-serialization">Serialization</a>
    | <a href="#con-io">Io</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : error_category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : span,
    <a href="#fld-error.context">context</a> : string option
  }
  exception <a href="#exn-asn1error">Asn1Error</a> of error
  val <a href="#val-start">start</a> : pos
  val <a href="#val-emptyspan">emptySpan</a> : span
  val <a href="#val-bytespan">byteSpan</a> : string option * int * int -&gt; span
  val <a href="#val-bitspan">bitSpan</a> : string option * int * int -&gt; span
  val <a href="#val-formatpos">formatPos</a> : pos -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-formaterrorwithsource">formatErrorWithSource</a> : string * error -&gt; string
  val <a href="#val-formathexdump">formatHexDump</a> : Word8Vector.vector * error -&gt; string
end
</pre>

### <a name="type-pos"></a>`pos`

```sml
type pos = {
  byteOffset : int,
  bitOffset : int,
  line : int,
  column : int
}
```

A position in a binary or textual ASN.1 input stream.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pos.byteoffset"></a>`byteOffset` | `int` |  |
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

A source range between `startPos` and `endPos`, optionally tagged with
a file, PEM label, or module name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.source"></a>`source` | `string option` |  |
| <a name="fld-span.startpos"></a>`startPos` | `pos` |  |
| <a name="fld-span.endpos"></a>`endPos` | `pos` |  |

### <a name="type-error_category"></a>`error_category`

```sml
datatype error_category =
    Lexical
  | Tag
  | Length
  | Content
  | Canonical
  | Indefinite
  | Pem
  | Schema
  | Constraint
  | Per
  | Oer
  | Xer
  | Jer
  | Path
  | Limit
  | Serialization
  | Io
```

Classification of an ASN.1 error.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lexical"></a>`Lexical` |  |  |
| <a name="con-tag"></a>`Tag` |  |  |
| <a name="con-length"></a>`Length` |  |  |
| <a name="con-content"></a>`Content` |  |  |
| <a name="con-canonical"></a>`Canonical` |  |  |
| <a name="con-indefinite"></a>`Indefinite` |  |  |
| <a name="con-pem"></a>`Pem` |  |  |
| <a name="con-schema"></a>`Schema` |  |  |
| <a name="con-constraint"></a>`Constraint` |  |  |
| <a name="con-per"></a>`Per` |  |  |
| <a name="con-oer"></a>`Oer` |  |  |
| <a name="con-xer"></a>`Xer` |  |  |
| <a name="con-jer"></a>`Jer` |  |  |
| <a name="con-path"></a>`Path` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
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

A structured ASN.1 error carrying category, short machine code, human
message, source span, and optional context note.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `error_category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `span` |  |
| <a name="fld-error.context"></a>`context` | `string option` |  |

### <a name="exn-asn1error"></a>`Asn1Error`

```sml
exception Asn1Error of error
```

Raised by ASN.1 decoders, encoders, schema compilers, validators, and editors.

### <a name="val-start"></a>`start`

```sml
val start : pos
```

The initial position at byte offset 0, bit offset 0, line 1, column 1.

**Example** `#byteOffset Asn1Pos.start = 0 andalso #line Asn1Pos.start = 1`

### <a name="val-emptyspan"></a>`emptySpan`

```sml
val emptySpan : span
```

A synthetic empty span at [`start`](#val-start) with no source name.

### <a name="val-bytespan"></a>`byteSpan`

```sml
val byteSpan : string option * int * int -> span
```

`byteSpan (src, offset, len)` builds a binary span covering `[offset, offset + len)`.

### <a name="val-bitspan"></a>`bitSpan`

```sml
val bitSpan : string option * int * int -> span
```

`bitSpan (src, byteOff, bitOff)` builds a single-bit span for PER diagnostics.

### <a name="val-formatpos"></a>`formatPos`

```sml
val formatPos : pos -> string
```

`formatPos p` formats text positions as `"line:column"` or binary offsets
as `"@0xHEX"` (with `":bit"` when `bitOffset > 0`).

**Example** `Asn1Pos.formatPos Asn1Pos.start = "1:1"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a single human-readable diagnostic line.

**Example** `Asn1Pos.formatError {category = Asn1Pos.Tag, code = "E_TAG", message = "bad tag", span = Asn1Pos.emptySpan, context = NONE} = "1:1: [Tag/E_TAG] bad tag"`

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, e)` formats `e` followed by the offending
source line and a caret underline for textual `.asn`/PEM/Value Notation errors.

### <a name="val-formathexdump"></a>`formatHexDump`

```sml
val formatHexDump : Word8Vector.vector * error -> string
```

`formatHexDump (bytes, e)` formats `e` followed by a 16-byte-wide hex/ASCII
window around `#byteOffset (#startPos (#span e))` with an offset caret.

---

<sub>Generated by runedoc from lib/asn1/asn1\_pos\_sig.sml; do not edit.</sub>
