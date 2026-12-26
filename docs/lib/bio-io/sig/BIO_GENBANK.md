# signature BIO_GENBANK

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_GENBANK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_genbank\_sig.sml](../../../../lib/bio/io/bio_genbank_sig.sml) |

## Synopsis

```sml
signature BIO_GENBANK
structure BioGenBank :> BIO_GENBANK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioGenBank`](../str/BioGenBank.md) |  | [lib/bio/io/bio\_genbank.sml](../../../../lib/bio/io/bio_genbank.sml) |

Pure-SML GenBank (`.gb`/`.gbk`) and EMBL (`.embl`) flat-file reader/writer
supporting the full INSDC Feature Table location grammar (`complement`,
`join`, [`order`](../../basis/sig/GENERAL.md#type-order), fuzzy `<`/`>` endpoints, between-base [`^`](../../basis/sig/STRING.md#val-op-caret) sites, and remote
accessions), qualifiers, bibliographic references, and GFF3/coordinate bridges.

## Contents

[Types](#types) &middot;
[Default Config &amp; Location Grammar](#default-config--location-grammar) &middot;
[Parsing, Formatting &amp; GFF3 Conversion](#parsing-formatting--gff3-conversion)

## Interface

<pre>
signature BIO_GENBANK =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-genbank">GenBank</a>
    | <a href="#con-embl">Embl</a>
  datatype <a href="#type-topology">topology</a> =
      <a href="#con-linear">Linear</a>
    | <a href="#con-circular">Circular</a>
  datatype <a href="#type-endpoint">endpoint</a> =
      <a href="#con-exact">Exact</a> of Int64.int
    | <a href="#con-before">Before</a> of Int64.int
    | <a href="#con-after">After</a> of Int64.int
  datatype <a href="#type-location">location</a> =
      <a href="#con-span">Span</a> of {
        <a href="#fld-span.accession">accession</a> : string option,
        <a href="#fld-span.start">start</a> : endpoint,
        <a href="#fld-span.stop">stop</a> : endpoint,
        <a href="#fld-span.betweenbases">betweenBases</a> : bool
      }
    | <a href="#con-complement">Complement</a> of location
    | <a href="#con-join">Join</a> of location list
    | <a href="#con-order">Order</a> of location list
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.key">key</a> : string,
    <a href="#fld-feature.location">location</a> : location,
    <a href="#fld-feature.qualifiers">qualifiers</a> : (string * string option) list
  }
  type <a href="#type-reference">reference</a> = {
    <a href="#fld-reference.number">number</a> : int,
    <a href="#fld-reference.span">span</a> : string option,
    <a href="#fld-reference.authors">authors</a> : string option,
    <a href="#fld-reference.title">title</a> : string option,
    <a href="#fld-reference.journal">journal</a> : string option,
    <a href="#fld-reference.pubmed">pubmed</a> : string option
  }
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.locus">locus</a> : string,
    <a href="#fld-record.moleculetype">moleculeType</a> : string,
    <a href="#fld-record.topology">topology</a> : topology,
    <a href="#fld-record.division">division</a> : string,
    <a href="#fld-record.date">date</a> : string option,
    <a href="#fld-record.definition">definition</a> : string,
    <a href="#fld-record.accession">accession</a> : string,
    <a href="#fld-record.version">version</a> : string option,
    <a href="#fld-record.keywords">keywords</a> : string list,
    <a href="#fld-record.organism">organism</a> : string option,
    <a href="#fld-record.taxonomy">taxonomy</a> : string list,
    <a href="#fld-record.references">references</a> : reference list,
    <a href="#fld-record.comments">comments</a> : string list,
    <a href="#fld-record.features">features</a> : feature list,
    <a href="#fld-record.seq">seq</a> : BioSeq.seq
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-parselocation">parseLocation</a> : string -&gt; location
  val <a href="#val-formatlocation">formatLocation</a> : location -&gt; string
  val <a href="#val-locationspans">locationSpans</a> : location -&gt; (BioCoord.span * BioCoord.strand) list
  val <a href="#val-extractfeatureseq">extractFeatureSeq</a> : record * feature -&gt; BioSeq.seq
  val <a href="#val-parse">parse</a> : read_config -&gt; format -&gt; string -&gt; record list
  val <a href="#val-formatrecords">formatRecords</a> : format -&gt; record list -&gt; string
  val <a href="#val-togff3">toGff3</a> : record -&gt; BioGff.record list
end
</pre>

## Types

### <a name="type-format"></a>`format`

```sml
datatype format =
    GenBank
  | Embl
```

Flat-file dialect.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-genbank"></a>`GenBank` |  |  |
| <a name="con-embl"></a>`Embl` |  |  |

### <a name="type-topology"></a>`topology`

```sml
datatype topology =
    Linear
  | Circular
```

Molecular topology declared on the LOCUS / ID line.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linear"></a>`Linear` |  |  |
| <a name="con-circular"></a>`Circular` |  |  |

### <a name="type-endpoint"></a>`endpoint`

```sml
datatype endpoint =
    Exact of Int64.int
  | Before of Int64.int
  | After of Int64.int
```

INSDC endpoint with optional fuzzy/partial `<` or `>` marker (stored 0-based internally).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exact"></a>`Exact` | `Int64.int` |  |
| <a name="con-before"></a>`Before` | `Int64.int` |  |
| <a name="con-after"></a>`After` | `Int64.int` |  |

### <a name="type-location"></a>`location`

```sml
datatype location =
    Span of {
      accession : string option,
      start : endpoint,
      stop : endpoint,
      betweenBases : bool
    }
  | Complement of location
  | Join of location list
  | Order of location list
```

Full recursive INSDC Feature Table location AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-span"></a>`Span` | `{ accession : string option, start : endpoint, stop : endpoint, betweenBases : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-span.accession"></a>`accession` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-span.start"></a>`start` | `endpoint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-span.stop"></a>`stop` | `endpoint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-span.betweenbases"></a>`betweenBases` | `bool` | `true` for INSDC `p^q` insertion-site syntax. |
| <a name="con-complement"></a>`Complement` | `location` |  |
| <a name="con-join"></a>`Join` | `location list` |  |
| <a name="con-order"></a>`Order` | `location list` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  key : string,
  location : location,
  qualifiers : (string * string option) list
}
```

Single INSDC feature entry (`gene`, `CDS`, `mRNA`, `tRNA`, `misc_feature`, etc.).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.key"></a>`key` | `string` |  |
| <a name="fld-feature.location"></a>`location` | `location` |  |
| <a name="fld-feature.qualifiers"></a>`qualifiers` | `(string * string option) list` |  |

### <a name="type-reference"></a>`reference`

```sml
type reference = {
  number : int,
  span : string option,
  authors : string option,
  title : string option,
  journal : string option,
  pubmed : string option
}
```

Bibliographic reference block (`REFERENCE` / `RN`..`RL`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reference.number"></a>`number` | `int` |  |
| <a name="fld-reference.span"></a>`span` | `string option` |  |
| <a name="fld-reference.authors"></a>`authors` | `string option` |  |
| <a name="fld-reference.title"></a>`title` | `string option` |  |
| <a name="fld-reference.journal"></a>`journal` | `string option` |  |
| <a name="fld-reference.pubmed"></a>`pubmed` | `string option` |  |

### <a name="type-record"></a>`record`

```sml
type record = {
  locus : string,
  moleculeType : string,
  topology : topology,
  division : string,
  date : string option,
  definition : string,
  accession : string,
  version : string option,
  keywords : string list,
  organism : string option,
  taxonomy : string list,
  references : reference list,
  comments : string list,
  features : feature list,
  seq : BioSeq.seq
}
```

Complete GenBank or EMBL annotated sequence record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.locus"></a>`locus` | `string` |  |
| <a name="fld-record.moleculetype"></a>`moleculeType` | `string` |  |
| <a name="fld-record.topology"></a>`topology` | `topology` |  |
| <a name="fld-record.division"></a>`division` | `string` |  |
| <a name="fld-record.date"></a>`date` | `string option` |  |
| <a name="fld-record.definition"></a>`definition` | `string` |  |
| <a name="fld-record.accession"></a>`accession` | `string` |  |
| <a name="fld-record.version"></a>`version` | `string option` |  |
| <a name="fld-record.keywords"></a>`keywords` | `string list` |  |
| <a name="fld-record.organism"></a>`organism` | `string option` |  |
| <a name="fld-record.taxonomy"></a>`taxonomy` | `string list` |  |
| <a name="fld-record.references"></a>`references` | `reference list` |  |
| <a name="fld-record.comments"></a>`comments` | `string list` |  |
| <a name="fld-record.features"></a>`features` | `feature list` |  |
| <a name="fld-record.seq"></a>`seq` | `BioSeq.seq` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for GenBank / EMBL parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

## Default Config &amp; Location Grammar

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-parselocation"></a>`parseLocation`

```sml
val parseLocation : string -> location
```

`parseLocation s` parses an INSDC location expression (`"complement(join(1..100,200..300))"`).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` or `Coordinate` on malformed syntax.

### <a name="val-formatlocation"></a>`formatLocation`

```sml
val formatLocation : location -> string
```

`formatLocation loc` serializes `loc` into canonical 1-based INSDC Feature Table location syntax.

### <a name="val-locationspans"></a>`locationSpans`

```sml
val locationSpans : location -> (BioCoord.span * BioCoord.strand) list
```

`locationSpans loc` flattens local intervals of `loc` into ordered `(BioCoord.span * BioCoord.strand)` parts.

### <a name="val-extractfeatureseq"></a>`extractFeatureSeq`

```sml
val extractFeatureSeq : record * feature -> BioSeq.seq
```

`extractFeatureSeq (entry, feat)` extracts and splices the sequence of `feat` from `entry`, reverse-complementing [`Complement`](#con-complement) parts.

## Parsing, Formatting &amp; GFF3 Conversion

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> format -> string -> record list
```

`parse cfg fmt text` parses all GenBank or EMBL records separated by `//` in `text`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on malformed headers, locations, sequences, or exceeded limits.

### <a name="val-formatrecords"></a>`formatRecords`

```sml
val formatRecords : format -> record list -> string
```

`formatRecords fmt recs` serializes `recs` in canonical GenBank or EMBL flat-file format.

### <a name="val-togff3"></a>`toGff3`

```sml
val toGff3 : record -> BioGff.record list
```

`toGff3 entry` projects all features of `entry` into [`BioGff.record`](../sig/BIO_GFF.md#type-record) entries on contig `#accession entry`.

---

<sub>Generated by runedoc from lib/bio/io/bio\_genbank\_sig.sml; do not edit.</sub>
