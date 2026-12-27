# signature BIO_LIMITS

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_limits\_sig.sml](../../../../lib/bio/bio_limits_sig.sml) |

## Synopsis

```sml
signature BIO_LIMITS
structure BioLimits :> BIO_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioLimits`](../str/BioLimits.md) | Pre-allocation and streaming resource caps for lib/bio parsers and engines. | [lib/bio/bio\_limits.sml](../../../../lib/bio/bio_limits.sml) |

Pre-allocation and streaming resource caps guarding every `lib/bio` parser,
decompressor, alignment matrix, and tree reader against adversarial inputs.

**Equivalents** HTSlib `hts_open` / `samtools` buffer caps; Biopython `SeqIO`
bounded stream readers.

## Contents

[Types](#types) &middot;
[Presets &amp; Validation](#presets--validation)

## Interface

<pre>
signature BIO_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxsequencebytes">maxSequenceBytes</a> : IntInf.int option,
    <a href="#fld-limits.maxrecordbytes">maxRecordBytes</a> : IntInf.int option,
    <a href="#fld-limits.maxlinebytes">maxLineBytes</a> : int option,
    <a href="#fld-limits.maxheaderbytes">maxHeaderBytes</a> : IntInf.int option,
    <a href="#fld-limits.maxbgzfdecompressedbytes">maxBgzfDecompressedBytes</a> : IntInf.int option,
    <a href="#fld-limits.maxcramslicerecords">maxCramSliceRecords</a> : int option,
    <a href="#fld-limits.maxindexbins">maxIndexBins</a> : int option,
    <a href="#fld-limits.maxtreedepth">maxTreeDepth</a> : int option,
    <a href="#fld-limits.maxalignmentcells">maxAlignmentCells</a> : IntInf.int option,
    <a href="#fld-limits.maxbigwigzoomlevels">maxBigWigZoomLevels</a> : int option,
    <a href="#fld-limits.maxauxtags">maxAuxTags</a> : int option
  }
  type <a href="#type-t">t</a> = limits
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-default">default</a> : t
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-strict">strict</a> : t
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-validate">validate</a> : limits -&gt; unit
end
</pre>

## Types

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxSequenceBytes : IntInf.int option,
  maxRecordBytes : IntInf.int option,
  maxLineBytes : int option,
  maxHeaderBytes : IntInf.int option,
  maxBgzfDecompressedBytes : IntInf.int option,
  maxCramSliceRecords : int option,
  maxIndexBins : int option,
  maxTreeDepth : int option,
  maxAlignmentCells : IntInf.int option,
  maxBigWigZoomLevels : int option,
  maxAuxTags : int option
}
```

Resource-cap configuration checked before allocations and during streaming.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxsequencebytes"></a>`maxSequenceBytes` | `IntInf.int option` | Maximum single sequence length in bytes. |
| <a name="fld-limits.maxrecordbytes"></a>`maxRecordBytes` | `IntInf.int option` | Maximum uncompressed size of one record. |
| <a name="fld-limits.maxlinebytes"></a>`maxLineBytes` | `int option` | Maximum single text line length in bytes. |
| <a name="fld-limits.maxheaderbytes"></a>`maxHeaderBytes` | `IntInf.int option` | Maximum total header size in bytes. |
| <a name="fld-limits.maxbgzfdecompressedbytes"></a>`maxBgzfDecompressedBytes` | `IntInf.int option` | Cumulative BGZF/GZIP decompressed cap across a stream. |
| <a name="fld-limits.maxcramslicerecords"></a>`maxCramSliceRecords` | `int option` | Maximum records per CRAM slice. |
| <a name="fld-limits.maxindexbins"></a>`maxIndexBins` | `int option` | Maximum bins or chunks decoded from an index file. |
| <a name="fld-limits.maxtreedepth"></a>`maxTreeDepth` | `int option` | Maximum nesting depth for Newick, NEXUS, PhyloXML, or GFF3 hierarchies. |
| <a name="fld-limits.maxalignmentcells"></a>`maxAlignmentCells` | `IntInf.int option` | Maximum DP cell budget `m * n` for dense pairwise alignment. |
| <a name="fld-limits.maxbigwigzoomlevels"></a>`maxBigWigZoomLevels` | `int option` | Maximum zoom levels permitted in a BigWig/BigBed header. |
| <a name="fld-limits.maxauxtags"></a>`maxAuxTags` | `int option` | Maximum auxiliary tags per SAM/BAM/CRAM/PAF/GFA record. |

### <a name="type-t"></a>`t`

```sml
type t = limits
```

Canonical D12 alias for [`limits`](#type-limits).

## Presets &amp; Validation

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Balanced default limits suitable for production genomics workloads while stopping bomb payloads.

### <a name="val-default"></a>`default`

```sml
val default : t
```

Canonical D12 alias for [`defaultLimits`](#val-defaultlimits).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Tighter limits intended for untrusted network or user-submitted inputs.

### <a name="val-strict"></a>`strict`

```sml
val strict : t
```

Canonical D12 alias for [`strictLimits`](#val-strictlimits).

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Uncapped limits (`NONE` everywhere) for trusted local corpora where callers accept full allocation.

### <a name="val-validate"></a>`validate`

```sml
val validate : limits -> unit
```

`validate lim` verifies that every configured cap in `lim` is strictly positive.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if any limit is zero or negative.

## See also

[`BIO_ERROR`](../sig/BIO_ERROR.md)

---

<sub>Generated by runedoc from lib/bio/bio\_limits\_sig.sml; do not edit.</sub>
