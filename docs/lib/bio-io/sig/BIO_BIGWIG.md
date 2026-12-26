# signature BIO_BIGWIG

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_BIGWIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bigwig\_sig.sml](../../../../lib/bio/io/bio_bigwig_sig.sml) |

## Synopsis

```sml
signature BIO_BIGWIG
structure BioBigWig :> BIO_BIGWIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioBigWig`](../str/BioBigWig.md) |  | [lib/bio/io/bio\_bigwig.sml](../../../../lib/bio/io/bio_bigwig.sml) |

Pure-SML UCSC Binary Indexed (`bbi`) BigWig (`.bw`) and BigBed (`.bb`)
reader and writer supporting little- and big-endian files, B+-tree
chromosome dictionaries, R-tree 2D spatial indexes, multi-resolution zoom
levels, and ZLIB-compressed data blocks over [`ByteSource`](../../io/str/ByteSource.md) / [`ByteSink`](../../io/str/ByteSink.md).

## Contents

[Types](#types) &middot;
[Default Config &amp; Reader API](#default-config--reader-api) &middot;
[Writers](#writers)

## Interface

<pre>
signature BIO_BIGWIG =
sig
  datatype <a href="#type-file_kind">file_kind</a> =
      <a href="#con-bigwig">BigWig</a>
    | <a href="#con-bigbed">BigBed</a>
  type <a href="#type-chrom_info">chrom_info</a> = {
    <a href="#fld-chrom_info.name">name</a> : string,
    <a href="#fld-chrom_info.id">id</a> : int,
    <a href="#fld-chrom_info.size">size</a> : Int64.int
  }
  type <a href="#type-zoom_level">zoom_level</a> = {
    <a href="#fld-zoom_level.reductionlevel">reductionLevel</a> : int,
    <a href="#fld-zoom_level.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-zoom_level.indexoffset">indexOffset</a> : IntInf.int
  }
  type <a href="#type-summary">summary</a> = {
    <a href="#fld-summary.region">region</a> : BioCoord.region,
    <a href="#fld-summary.validcount">validCount</a> : Int64.int,
    <a href="#fld-summary.minval">minVal</a> : real,
    <a href="#fld-summary.maxval">maxVal</a> : real,
    <a href="#fld-summary.sumdata">sumData</a> : real,
    <a href="#fld-summary.sumsquares">sumSquares</a> : real,
    <a href="#fld-summary.mean">mean</a> : real
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.kind">kind</a> : file_kind,
    <a href="#fld-header.version">version</a> : int,
    <a href="#fld-header.chroms">chroms</a> : chrom_info vector,
    <a href="#fld-header.zoomlevels">zoomLevels</a> : zoom_level vector,
    <a href="#fld-header.definedfieldcount">definedFieldCount</a> : int,
    <a href="#fld-header.fieldcount">fieldCount</a> : int,
    <a href="#fld-header.autosql">autoSql</a> : string option,
    <a href="#fld-header.totalsummary">totalSummary</a> : {
      basesCovered : Int64.int,
      minVal : real,
      maxVal : real,
      sumData : real,
      sumSquares : real
    }
  }
  type <a href="#type-wig_interval">wig_interval</a> = {
    <a href="#fld-wig_interval.region">region</a> : BioCoord.region,
    <a href="#fld-wig_interval.value">value</a> : real
  }
  type <a href="#type-bigbed_record">bigbed_record</a> = {
    <a href="#fld-bigbed_record.region">region</a> : BioCoord.region,
    <a href="#fld-bigbed_record.rest">rest</a> : string
  }
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.chromsizes">chromSizes</a> : BioInterval.genome_sizes,
    <a href="#fld-write_config.blocksize">blockSize</a> : int,
    <a href="#fld-write_config.itemsperslot">itemsPerSlot</a> : int,
    <a href="#fld-write_config.zoomlevels">zoomLevels</a> : int list,
    <a href="#fld-write_config.compress">compress</a> : bool,
    <a href="#fld-write_config.autosql">autoSql</a> : string option
  }
  type <a href="#type-reader">reader</a>
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : BioInterval.genome_sizes -&gt; write_config
  val <a href="#val-openreader">openReader</a> : BioLimits.limits -&gt; ByteSource.source -&gt; reader
  val <a href="#val-headerof">headerOf</a> : reader -&gt; header
  val <a href="#val-querywig">queryWig</a> : reader * BioCoord.region -&gt; wig_interval list
  val <a href="#val-querywigbins">queryWigBins</a> : {<a href="#fld-querywigbins.region">region</a> : BioCoord.region, <a href="#fld-querywigbins.bins">bins</a> : int} -&gt; reader -&gt; summary vector
  val <a href="#val-querybigbed">queryBigBed</a> : reader * BioCoord.region -&gt; bigbed_record list
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-writebigwig">writeBigWig</a> : write_config -&gt; wig_interval list * ByteSink.sink -&gt; unit
  val <a href="#val-writebigbed">writeBigBed</a> : write_config -&gt; {
    <a href="#fld-writebigbed.definedfieldcount">definedFieldCount</a> : int,
    <a href="#fld-writebigbed.fieldcount">fieldCount</a> : int,
    <a href="#fld-writebigbed.records">records</a> : bigbed_record list,
    <a href="#fld-writebigbed.sink">sink</a> : ByteSink.sink
  } -&gt; unit
end
</pre>

## Types

### <a name="type-file_kind"></a>`file_kind`

```sml
datatype file_kind =
    BigWig
  | BigBed
```

BBI file kind identified by magic number (`0x888FFC26` BigWig, `0x8789F2EB` BigBed).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bigwig"></a>`BigWig` |  |  |
| <a name="con-bigbed"></a>`BigBed` |  |  |

### <a name="type-chrom_info"></a>`chrom_info`

```sml
type chrom_info = {
  name : string,
  id : int,
  size : Int64.int
}
```

Chromosome entry stored in the BBI B+-tree dictionary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chrom_info.name"></a>`name` | `string` |  |
| <a name="fld-chrom_info.id"></a>`id` | `int` |  |
| <a name="fld-chrom_info.size"></a>`size` | `Int64.int` |  |

### <a name="type-zoom_level"></a>`zoom_level`

```sml
type zoom_level = {
  reductionLevel : int,
  dataOffset : IntInf.int,
  indexOffset : IntInf.int
}
```

Precomputed multi-resolution zoom-level descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zoom_level.reductionlevel"></a>`reductionLevel` | `int` |  |
| <a name="fld-zoom_level.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-zoom_level.indexoffset"></a>`indexOffset` | `IntInf.int` |  |

### <a name="type-summary"></a>`summary`

```sml
type summary = {
  region : BioCoord.region,
  validCount : Int64.int,
  minVal : real,
  maxVal : real,
  sumData : real,
  sumSquares : real,
  mean : real
}
```

Aggregate summary statistics for a genomic window or zoom bin.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-summary.validcount"></a>`validCount` | `Int64.int` |  |
| <a name="fld-summary.minval"></a>`minVal` | `real` |  |
| <a name="fld-summary.maxval"></a>`maxVal` | `real` |  |
| <a name="fld-summary.sumdata"></a>`sumData` | `real` |  |
| <a name="fld-summary.sumsquares"></a>`sumSquares` | `real` |  |
| <a name="fld-summary.mean"></a>`mean` | `real` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  kind : file_kind,
  version : int,
  chroms : chrom_info vector,
  zoomLevels : zoom_level vector,
  definedFieldCount : int,
  fieldCount : int,
  autoSql : string option,
  totalSummary : {
    basesCovered : Int64.int,
    minVal : real,
    maxVal : real,
    sumData : real,
    sumSquares : real
  }
}
```

Parsed BBI header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.kind"></a>`kind` | `file_kind` |  |
| <a name="fld-header.version"></a>`version` | `int` |  |
| <a name="fld-header.chroms"></a>`chroms` | `chrom_info vector` |  |
| <a name="fld-header.zoomlevels"></a>`zoomLevels` | `zoom_level vector` |  |
| <a name="fld-header.definedfieldcount"></a>`definedFieldCount` | `int` | BigBed BED column count (`3..12`); `0` for BigWig. |
| <a name="fld-header.fieldcount"></a>`fieldCount` | `int` | BigBed total field count including extra columns. |
| <a name="fld-header.autosql"></a>`autoSql` | `string option` | Optional AutoSQL schema text stored in BigBed. |
| <a name="fld-header.totalsummary"></a>`totalSummary` | `{ basesCovered : Int64.int, minVal : real, maxVal : real, sumData : real, sumSquares : real }` |  |

### <a name="type-wig_interval"></a>`wig_interval`

```sml
type wig_interval = {
  region : BioCoord.region,
  value : real
}
```

One quantitative signal interval decoded from a BigWig file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wig_interval.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-wig_interval.value"></a>`value` | `real` |  |

### <a name="type-bigbed_record"></a>`bigbed_record`

```sml
type bigbed_record = {
  region : BioCoord.region,
  rest : string
}
```

One interval record decoded from a BigBed file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bigbed_record.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-bigbed_record.rest"></a>`rest` | `string` | Tab-separated columns 4..N. |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  chromSizes : BioInterval.genome_sizes,
  blockSize : int,
  itemsPerSlot : int,
  zoomLevels : int list,
  compress : bool,
  autoSql : string option
}
```

Configuration for writing BigWig or BigBed files.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.chromsizes"></a>`chromSizes` | `BioInterval.genome_sizes` |  |
| <a name="fld-write_config.blocksize"></a>`blockSize` | `int` | Items per R-tree leaf block (default `256`). |
| <a name="fld-write_config.itemsperslot"></a>`itemsPerSlot` | `int` | Items per data block (default `1024`). |
| <a name="fld-write_config.zoomlevels"></a>`zoomLevels` | `int list` | Reduction factors; empty computes automatic powers of 4. |
| <a name="fld-write_config.compress"></a>`compress` | `bool` |  |
| <a name="fld-write_config.autosql"></a>`autoSql` | `string option` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Random-access BigWig / BigBed reader handle over a seekable [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

## Default Config &amp; Reader API

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : BioInterval.genome_sizes -> write_config
```

`defaultWriteConfig chromSizes` returns default BigWig/BigBed write settings for `chromSizes`.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : BioLimits.limits -> ByteSource.source -> reader
```

`openReader lim src` reads and validates the BBI header, B+-tree, and R-tree root from `src`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Codec`, or `LimitExceeded`.

### <a name="val-headerof"></a>`headerOf`

```sml
val headerOf : reader -> header
```

`headerOf r` returns the parsed BBI header metadata of `r`.

### <a name="val-querywig"></a>`queryWig`

```sml
val queryWig : reader * BioCoord.region -> wig_interval list
```

`queryWig (r, region)` returns all BigWig signal intervals overlapping `region`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` if `r` is a BigBed file.

### <a name="val-querywigbins"></a>`queryWigBins`

```sml
val queryWigBins : {region : BioCoord.region, bins : int} -> reader -> summary vector
```

`queryWigBins {region, bins} r` summarizes BigWig signal over `region` into `bins` equal-width bins using zoom levels when available.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `bins <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querywigbins.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-querywigbins.bins"></a>`bins` | `int` |  |

### <a name="val-querybigbed"></a>`queryBigBed`

```sml
val queryBigBed : reader * BioCoord.region -> bigbed_record list
```

`queryBigBed (r, region)` returns all BigBed records overlapping `region`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` if `r` is a BigWig file.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

## Writers

### <a name="val-writebigwig"></a>`writeBigWig`

```sml
val writeBigWig : write_config -> wig_interval list * ByteSink.sink -> unit
```

`writeBigWig cfg (intervals, sink)` writes a valid indexed BigWig file (with B+-tree, R-tree, and zoom levels) to seekable `sink`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on unsorted/overlapping intervals or unknown chromosomes.

### <a name="val-writebigbed"></a>`writeBigBed`

```sml
val writeBigBed : write_config -> {
  definedFieldCount : int,
  fieldCount : int,
  records : bigbed_record list,
  sink : ByteSink.sink
} -> unit
```

`writeBigBed cfg {definedFieldCount, fieldCount, records, sink}` writes a valid indexed BigBed file to seekable `sink`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writebigbed.definedfieldcount"></a>`definedFieldCount` | `int` |  |
| <a name="fld-writebigbed.fieldcount"></a>`fieldCount` | `int` |  |
| <a name="fld-writebigbed.records"></a>`records` | `bigbed_record list` |  |
| <a name="fld-writebigbed.sink"></a>`sink` | `ByteSink.sink` |  |

---

<sub>Generated by runedoc from lib/bio/io/bio\_bigwig\_sig.sml; do not edit.</sub>
