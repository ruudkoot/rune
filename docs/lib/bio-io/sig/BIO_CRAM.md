# signature BIO_CRAM

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_CRAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_cram\_sig.sml](../../../../lib/bio/io/bio_cram_sig.sml) |

## Synopsis

```sml
signature BIO_CRAM
structure BioCram :> BIO_CRAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioCram`](../str/BioCram.md) | GA4GH CRAM v3.0 &amp; v3.1 streaming and `.crai`\-indexed reader/writer. | [lib/bio/io/bio\_cram.sml](../../../../lib/bio/io/bio_cram.sml) |

Pure-SML GA4GH CRAM v3.0 and v3.1 reader, writer, and `.crai` indexed
random-access query engine over [`BioSam.record`](../sig/BIO_SAM.md#type-record).

Implements CRAM container/compression-header/slice/block framing, ITF8 and
LTF8 varints, reference-based differential feature coding with MD5 checks
(supporting external [`BioFasta.indexed`](../sig/BIO_FASTA.md#type-indexed) and embedded reference slices), and
every CRAM 3.0 + 3.1 block entropy codec: raw, GZIP, BZip2, LZMA (via
`lib/compress`), rANS 4x8 (order-0/1), rANS Nx16 (order-0/1, RLE, bit-pack,
stripe), adaptive arithmetic coder, FQZComp quality codec, and name
tokenizer (`tok3`).

## Contents

[Types](#types) &middot;
[Default Configs](#default-configs) &middot;
[Streaming &amp; Indexed Reading](#streaming--indexed-reading) &middot;
[Streaming Writing &amp; Indexing](#streaming-writing--indexing)

## Interface

<pre>
signature BIO_CRAM =
sig
  datatype <a href="#type-version">version</a> =
      <a href="#con-cram3_0">Cram3_0</a>
    | <a href="#con-cram3_1">Cram3_1</a>
  datatype <a href="#type-ref_source">ref_source</a> =
      <a href="#con-noreference">NoReference</a>
    | <a href="#con-indexedfasta">IndexedFasta</a> of BioFasta.indexed
    | <a href="#con-refresolver">RefResolver</a> of (string * string option -&gt; BioSeq.seq option)
  datatype <a href="#type-profile">profile</a> =
      <a href="#con-profilefast">ProfileFast</a>
    | <a href="#con-profilenormal">ProfileNormal</a>
    | <a href="#con-profilesmall">ProfileSmall</a>
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.reference">reference</a> : ref_source,
    <a href="#fld-read_config.verifyslicemd5">verifySliceMd5</a> : bool,
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.version">version</a> : version,
    <a href="#fld-write_config.profile">profile</a> : profile,
    <a href="#fld-write_config.reference">reference</a> : ref_source,
    <a href="#fld-write_config.embedreference">embedReference</a> : bool,
    <a href="#fld-write_config.recordsperslice">recordsPerSlice</a> : int,
    <a href="#fld-write_config.slicespercontainer">slicesPerContainer</a> : int,
    <a href="#fld-write_config.buildcrai">buildCrai</a> : bool
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : ref_source -&gt; read_config
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : ref_source -&gt; write_config
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-versionof">versionOf</a> : reader -&gt; version
  val <a href="#val-headerof">headerOf</a> : reader -&gt; BioSam.header
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; BioSam.record option
  val <a href="#val-queryregion">queryRegion</a> : reader * BioIndex.crai * BioCoord.region -&gt; BioSam.record list
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : write_config -&gt; BioSam.header * ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * BioSam.record -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; BioIndex.crai option
  val <a href="#val-buildcrai">buildCrai</a> : BioLimits.limits -&gt; ByteSource.source -&gt; BioIndex.crai
end
</pre>

## Types

### <a name="type-version"></a>`version`

```sml
datatype version =
    Cram3_0
  | Cram3_1
```

Supported CRAM format versions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cram3_0"></a>`Cram3_0` |  | CRAM v3.0 (raw, gzip, bzip2, lzma, rANS 4x8). |
| <a name="con-cram3_1"></a>`Cram3_1` |  | CRAM v3.1 (adds rANS Nx16, adaptive arithmetic, FQZComp, tok3). |

### <a name="type-ref_source"></a>`ref_source`

```sml
datatype ref_source =
    NoReference
  | IndexedFasta of BioFasta.indexed
  | RefResolver of (string * string option -> BioSeq.seq option)
```

Reference-sequence resolution strategy for decoding or encoding CRAM slices.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noreference"></a>`NoReference` |  | Reference-free / unmapped or embedded-ref slices only. |
| <a name="con-indexedfasta"></a>`IndexedFasta` | `BioFasta.indexed` | Indexed FASTA reference checked against slice MD5. |
| <a name="con-refresolver"></a>`RefResolver` | `string * string option -> BioSeq.seq option` | Custom `(refName, md5)` callback. |

### <a name="type-profile"></a>`profile`

```sml
datatype profile =
    ProfileFast
  | ProfileNormal
  | ProfileSmall
```

CRAM compression profile controlling which block codecs the writer uses.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-profilefast"></a>`ProfileFast` |  | rANS 4x8 / raw for low CPU overhead. |
| <a name="con-profilenormal"></a>`ProfileNormal` |  | Balanced CRAM 3.0/3.1 codecs (rANS + gzip + tok3/fqzcomp in 3.1). |
| <a name="con-profilesmall"></a>`ProfileSmall` |  | Maximum compression enabling bzip2 / lzma / rANS Nx16 / FQZComp / arithmetic. |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  reference : ref_source,
  verifySliceMd5 : bool,
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for CRAM reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.reference"></a>`reference` | `ref_source` |  |
| <a name="fld-read_config.verifyslicemd5"></a>`verifySliceMd5` | `bool` |  |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  version : version,
  profile : profile,
  reference : ref_source,
  embedReference : bool,
  recordsPerSlice : int,
  slicesPerContainer : int,
  buildCrai : bool
}
```

Configuration for CRAM writing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.version"></a>`version` | `version` |  |
| <a name="fld-write_config.profile"></a>`profile` | `profile` |  |
| <a name="fld-write_config.reference"></a>`reference` | `ref_source` |  |
| <a name="fld-write_config.embedreference"></a>`embedReference` | `bool` |  |
| <a name="fld-write_config.recordsperslice"></a>`recordsPerSlice` | `int` |  |
| <a name="fld-write_config.slicespercontainer"></a>`slicesPerContainer` | `int` |  |
| <a name="fld-write_config.buildcrai"></a>`buildCrai` | `bool` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-container-memory streaming and seekable CRAM reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable streaming CRAM writer.

## Default Configs

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : ref_source -> read_config
```

`defaultReadConfig refSrc` returns strict CRAM read settings with MD5 verification enabled.

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : ref_source -> write_config
```

`defaultWriteConfig refSrc` returns CRAM 3.0 [`ProfileNormal`](#con-profilenormal) write settings (`10000` records/slice).

## Streaming &amp; Indexed Reading

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` validates the 26-byte CRAM file definition, parses the SAM header container, and opens `r`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Codec`, `Unsupported`, or `LimitExceeded`.

### <a name="val-versionof"></a>`versionOf`

```sml
val versionOf : reader -> version
```

`versionOf r` returns the CRAM version ([`Cram3_0`](#con-cram3_0) or [`Cram3_1`](#con-cram3_1)) read from the file definition.

### <a name="val-headerof"></a>`headerOf`

```sml
val headerOf : reader -> BioSam.header
```

`headerOf r` returns the parsed [`BioSam.header`](../sig/BIO_SAM.md#type-header) of `r`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> BioSam.record option
```

`nextRecord r` decodes the next alignment record across containers and slices, or `NONE` at EOF.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Codec`, `Checksum`, `ReferenceMismatch`, or `LimitExceeded`.

### <a name="val-queryregion"></a>`queryRegion`

```sml
val queryRegion : reader * BioIndex.crai * BioCoord.region -> BioSam.record list
```

`queryRegion (r, crai, reg)` seeks only to slices intersecting `reg` via `crai` and returns overlapping records.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

## Streaming Writing &amp; Indexing

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : write_config -> BioSam.header * ByteSink.sink -> writer
```

`openWriter cfg (hdr, sink)` writes the CRAM file definition and SAM header container to `sink`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * BioSam.record -> unit
```

`writeRecord (w, item)` buffers `item` into the active slice, flushing containers automatically.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> BioIndex.crai option
```

`finishWriter w` flushes remaining records, emits the CRAM EOF container, closes `w`, and returns `.crai` if `buildCrai = true`.

### <a name="val-buildcrai"></a>`buildCrai`

```sml
val buildCrai : BioLimits.limits -> ByteSource.source -> BioIndex.crai
```

`buildCrai lim src` scans CRAM container and slice headers without decoding payloads to produce a `.crai` index.

---

<sub>Generated by runedoc from lib/bio/io/bio\_cram\_sig.sml; do not edit.</sub>
