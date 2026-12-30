# signature BIO_BCF

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_BCF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bcf\_sig.sml](../../../../lib/bio/io/bio_bcf_sig.sml) |

## Synopsis

```sml
signature BIO_BCF
structure BioBcf :> BIO_BCF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioBcf`](../str/BioBcf.md) |  | [lib/bio/io/bio\_bcf.sml](../../../../lib/bio/io/bio_bcf.sml) |

Pure-SML Binary Call Format (BCF 2.2) reader, writer, `.csi` random-access
query engine, and on-the-fly `.csi` builder over [`BioBgzf`](../str/BioBgzf.md) and [`BioVcf`](../str/BioVcf.md).

Supports BCF typed binary vectors (Int8, Int16, Int32, Float32, Char),
missing and end-of-vector sentinels, header `IDX` dictionary lookup, and
bit-packed phased/unphased genotype (`GT`) vectors.

## Contents

[Types](#types) &middot;
[Default Configs](#default-configs) &middot;
[Streaming &amp; Indexed BCF Reading](#streaming--indexed-bcf-reading) &middot;
[Streaming Writing &amp; Indexing](#streaming-writing--indexing)

## Interface

<pre>
signature BIO_BCF =
sig
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.level">level</a> : Deflate.level,
    <a href="#fld-write_config.buildcsi">buildCsi</a> : {minShift : int, depth : int} option
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-headerof">headerOf</a> : reader -&gt; BioVcf.header
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; BioVcf.record option
  val <a href="#val-currentvoffset">currentVoffset</a> : reader -&gt; BioBgzf.voffset
  val <a href="#val-queryregion">queryRegion</a> : reader * BioIndex.csi * BioCoord.region -&gt; BioVcf.record list
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : write_config -&gt; BioVcf.header * ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * BioVcf.record -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; BioIndex.csi option
  val <a href="#val-buildcsi">buildCsi</a> : read_config -&gt; {<a href="#fld-buildcsi.minshift">minShift</a> : int, <a href="#fld-buildcsi.depth">depth</a> : int} -&gt; ByteSource.source -&gt; BioIndex.csi
end
</pre>

## Types

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for BCF reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  level : Deflate.level,
  buildCsi : {minShift : int, depth : int} option
}
```

Configuration for BCF writing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.level"></a>`level` | `Deflate.level` |  |
| <a name="fld-write_config.buildcsi"></a>`buildCsi` | `{minShift : int, depth : int} option` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming and seekable BCF 2.2 reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming BCF 2.2 writer.

## Default Configs

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default BCF read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

Default BCF write config ([`Deflate.Default`](../../compress/sig/DEFLATE.md#con-default), no index).

## Streaming &amp; Indexed BCF Reading

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` validates BCF magic (`BCF\2\2` or `BCF\2\1`), decodes the header and `IDX` tables, and opens `r`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Codec`, `Checksum`, or `LimitExceeded`.

### <a name="val-headerof"></a>`headerOf`

```sml
val headerOf : reader -> BioVcf.header
```

`headerOf r` returns the parsed [`BioVcf.header`](../sig/BIO_VCF.md#type-header) of `r`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> BioVcf.record option
```

`nextRecord r` decodes the next BCF variant record into [`BioVcf.record`](../sig/BIO_VCF.md#type-record), or `NONE` at EOF.

### <a name="val-currentvoffset"></a>`currentVoffset`

```sml
val currentVoffset : reader -> BioBgzf.voffset
```

`currentVoffset r` returns the BGZF virtual offset of the next BCF record.

### <a name="val-queryregion"></a>`queryRegion`

```sml
val queryRegion : reader * BioIndex.csi * BioCoord.region -> BioVcf.record list
```

`queryRegion (r, csi, reg)` seeks via `csi` and returns all BCF records overlapping `reg`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`BioBgzf.reader`](../sig/BIO_BGZF.md#type-reader).

## Streaming Writing &amp; Indexing

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : write_config -> BioVcf.header * ByteSink.sink -> writer
```

`openWriter cfg (hdr, sink)` writes the BCF 2.2 header and opens a streaming BGZF BCF writer.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * BioVcf.record -> unit
```

`writeRecord (w, item)` encodes `item` into compact binary BCF 2.2 layout and streams it to `w`.

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> BioIndex.csi option
```

`finishWriter w` flushes BGZF with EOF marker, closes `w`, and returns the built `.csi` index if requested.

### <a name="val-buildcsi"></a>`buildCsi`

```sml
val buildCsi : read_config -> {minShift : int, depth : int} -> ByteSource.source -> BioIndex.csi
```

`buildCsi cfg {minShift, depth} src` scans a coordinate-sorted BCF in O(1) memory to build a `.csi` index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildcsi.minshift"></a>`minShift` | `int` |  |
| <a name="fld-buildcsi.depth"></a>`depth` | `int` |  |

---

<sub>Generated by runedoc from lib/bio/io/bio\_bcf\_sig.sml; do not edit.</sub>
