# signature BIO_ERROR

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_error\_sig.sml](../../../../lib/bio/bio_error_sig.sml) |

## Synopsis

```sml
signature BIO_ERROR
structure BioError :> BIO_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioError`](../str/BioError.md) | Structured bioinformatics error diagnostics and strict/lenient parsing modes. | [lib/bio/bio\_error.sml](../../../../lib/bio/bio_error.sml) |

Structured bioinformatics error diagnostics and strict/lenient parsing modes
shared across all `lib/bio` codecs, indexes, and analysis engines.

**Equivalents** Biopython `Bio` exceptions; HTSlib `errno` and `samtools`
diagnostic codes.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Constructors &amp; Formatting](#constructors--formatting)

## Interface

<pre>
signature BIO_ERROR =
sig
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-io">Io</a>
    | <a href="#con-format">Format</a>
    | <a href="#con-codec">Codec</a>
    | <a href="#con-checksum">Checksum</a>
    | <a href="#con-coordinate">Coordinate</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-alphabet">Alphabet</a>
    | <a href="#con-index">Index</a>
    | <a href="#con-referencemismatch">ReferenceMismatch</a>
    | <a href="#con-invalidargument">InvalidArgument</a>
    | <a href="#con-unsupported">Unsupported</a>
  type <a href="#type-error_code">error_code</a> = kind
  type <a href="#type-info">info</a> = {
    <a href="#fld-info.kind">kind</a> : kind,
    <a href="#fld-info.code">code</a> : string,
    <a href="#fld-info.message">message</a> : string,
    <a href="#fld-info.source">source</a> : string option,
    <a href="#fld-info.line">line</a> : int option,
    <a href="#fld-info.offset">offset</a> : IntInf.int option
  }
  datatype <a href="#type-parse_mode">parse_mode</a> =
      <a href="#con-strict">Strict</a>
    | <a href="#con-lenient">Lenient</a>
  exception <a href="#exn-bioerror">BioError</a> of info
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.kind">kind</a> : kind,
    <a href="#fld-make.code">code</a> : string,
    <a href="#fld-make.message">message</a> : string,
    <a href="#fld-make.source">source</a> : string option,
    <a href="#fld-make.line">line</a> : int option,
    <a href="#fld-make.offset">offset</a> : IntInf.int option
  } -&gt; info
  val <a href="#val-fail">fail</a> : info -&gt; 'a
  val <a href="#val-kindname">kindName</a> : kind -&gt; string
  val <a href="#val-codetostring">codeToString</a> : kind -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
end
</pre>

## Types &amp; Exceptions

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    Io
  | Format
  | Codec
  | Checksum
  | Coordinate
  | LimitExceeded
  | Alphabet
  | Index
  | ReferenceMismatch
  | InvalidArgument
  | Unsupported
```

Structured failure category identifying why a bioinformatics operation failed.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-io"></a>`Io` |  | Underlying file or stream I/O failure. |
| <a name="con-format"></a>`Format` |  | Malformed syntax, truncated record, or header violation. |
| <a name="con-codec"></a>`Codec` |  | Compression, BGZF, rANS, FQZComp, or binary encoding failure. |
| <a name="con-checksum"></a>`Checksum` |  | CRC-32, MD5, or sequence digest mismatch. |
| <a name="con-coordinate"></a>`Coordinate` |  | Invalid genomic coordinate, negative span, or out-of-bounds offset. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation or streaming DoS resource cap exceeded. |
| <a name="con-alphabet"></a>`Alphabet` |  | Invalid nucleotide, amino acid, IUPAC, or Phred quality symbol. |
| <a name="con-index"></a>`Index` |  | Corrupt or incompatible `.fai`, `.gzi`, `.bai`, `.csi`, `.tbi`, or `.crai` index. |
| <a name="con-referencemismatch"></a>`ReferenceMismatch` |  | External or embedded reference sequence missing or MD5-mismatched. |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Domain error in caller-supplied parameters or matrices. |
| <a name="con-unsupported"></a>`Unsupported` |  | Unsupported format version or optional feature. |

### <a name="type-error_code"></a>`error_code`

```sml
type error_code = kind
```

Canonical D12 alias for [`kind`](#type-kind).

### <a name="type-info"></a>`info`

```sml
type info = {
  kind : kind,
  code : string,
  message : string,
  source : string option,
  line : int option,
  offset : IntInf.int option
}
```

Diagnostic payload attached to [`BioError`](#exn-bioerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.kind"></a>`kind` | `kind` |  |
| <a name="fld-info.code"></a>`code` | `string` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |
| <a name="fld-info.source"></a>`source` | `string option` |  |
| <a name="fld-info.line"></a>`line` | `int option` |  |
| <a name="fld-info.offset"></a>`offset` | `IntInf.int option` |  |

### <a name="type-parse_mode"></a>`parse_mode`

```sml
datatype parse_mode =
    Strict
  | Lenient
```

Strictness policy for text and binary parsers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  | Enforce specification invariants and reject ambiguous or malformed records. |
| <a name="con-lenient"></a>`Lenient` |  | Tolerate benign real-world tool quirks while still enforcing [`BioLimits.limits`](../sig/BIO_LIMITS.md#type-limits). |

### <a name="exn-bioerror"></a>`BioError`

```sml
exception BioError of info
```

Single structured exception raised across all `lib/bio` modules.

## Constructors &amp; Formatting

### <a name="val-make"></a>`make`

```sml
val make : {
  kind : kind,
  code : string,
  message : string,
  source : string option,
  line : int option,
  offset : IntInf.int option
} -> info
```

`make {kind, code, message, source, line, offset}` constructs an error [`info`](#type-info) record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.kind"></a>`kind` | `kind` |  |
| <a name="fld-make.code"></a>`code` | `string` |  |
| <a name="fld-make.message"></a>`message` | `string` |  |
| <a name="fld-make.source"></a>`source` | `string option` |  |
| <a name="fld-make.line"></a>`line` | `int option` |  |
| <a name="fld-make.offset"></a>`offset` | `IntInf.int option` |  |

### <a name="val-fail"></a>`fail`

```sml
val fail : info -> 'a
```

`fail info` raises `BioError info`.

**Raises** [`BioError`](#exn-bioerror) always with `info`.

### <a name="val-kindname"></a>`kindName`

```sml
val kindName : kind -> string
```

`kindName k` returns the canonical uppercase ASCII name of `k`.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : kind -> string
```

`codeToString k` returns the canonical uppercase ASCII name of `k` (alias for [`kindName`](#val-kindname)).

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` formats `info` into a single-line human-readable diagnostic string.

## See also

[`BIO_LIMITS`](../sig/BIO_LIMITS.md)

---

<sub>Generated by runedoc from lib/bio/bio\_error\_sig.sml; do not edit.</sub>
