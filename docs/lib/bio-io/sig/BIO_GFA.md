# signature BIO_GFA

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_GFA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_gfa\_sig.sml](../../../../lib/bio/io/bio_gfa_sig.sml) |

## Synopsis

```sml
signature BIO_GFA
structure BioGfa :> BIO_GFA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioGfa`](../str/BioGfa.md) |  | [lib/bio/io/bio\_gfa.sml](../../../../lib/bio/io/bio_gfa.sml) |

Pure-SML Graphical Fragment Assembly (GFA 1.0, GFA 1.1 pangenome walks,
and GFA 2.0) reader, writer, validator, and path-sequence reconstructor.

Bridges cleanly to `lib/graph` via `lib/bio/graph` (`BioGraphGfa`) while
keeping core `lib/bio` free of `lib/graph`.

## Contents

[Types](#types) &middot;
[Default Config, Parsing &amp; Validation](#default-config-parsing--validation)

## Interface

<pre>
signature BIO_GFA =
sig
  datatype <a href="#type-version">version</a> =
      <a href="#con-gfa1_0">Gfa1_0</a>
    | <a href="#con-gfa1_1">Gfa1_1</a>
    | <a href="#con-gfa2_0">Gfa2_0</a>
  datatype <a href="#type-orient">orient</a> =
      <a href="#con-fwd">Fwd</a>
    | <a href="#con-rev">Rev</a>
  type <a href="#type-oriented_seg">oriented_seg</a> = string * orient
  type <a href="#type-segment">segment</a> = {
    <a href="#fld-segment.name">name</a> : string,
    <a href="#fld-segment.length">length</a> : Int64.int option,
    <a href="#fld-segment.seq">seq</a> : BioSeq.seq option,
    <a href="#fld-segment.tags">tags</a> : BioSam.aux_tag list
  }
  type <a href="#type-link">link</a> = {
    <a href="#fld-link.fromseg">fromSeg</a> : string,
    <a href="#fld-link.fromorient">fromOrient</a> : orient,
    <a href="#fld-link.toseg">toSeg</a> : string,
    <a href="#fld-link.toorient">toOrient</a> : orient,
    <a href="#fld-link.overlap">overlap</a> : BioSam.cigar_op list,
    <a href="#fld-link.tags">tags</a> : BioSam.aux_tag list
  }
  type <a href="#type-containment">containment</a> = {
    <a href="#fld-containment.container">container</a> : string,
    <a href="#fld-containment.containerorient">containerOrient</a> : orient,
    <a href="#fld-containment.contained">contained</a> : string,
    <a href="#fld-containment.containedorient">containedOrient</a> : orient,
    <a href="#fld-containment.pos">pos</a> : Int64.int,
    <a href="#fld-containment.overlap">overlap</a> : BioSam.cigar_op list,
    <a href="#fld-containment.tags">tags</a> : BioSam.aux_tag list
  }
  type <a href="#type-path">path</a> = {
    <a href="#fld-path.name">name</a> : string,
    <a href="#fld-path.segments">segments</a> : oriented_seg list,
    <a href="#fld-path.overlaps">overlaps</a> : BioSam.cigar_op list list
  }
  type <a href="#type-walk">walk</a> = {
    <a href="#fld-walk.sampleid">sampleId</a> : string,
    <a href="#fld-walk.hapindex">hapIndex</a> : int,
    <a href="#fld-walk.seqid">seqId</a> : string,
    <a href="#fld-walk.seqstart">seqStart</a> : Int64.int option,
    <a href="#fld-walk.seqend">seqEnd</a> : Int64.int option,
    <a href="#fld-walk.steps">steps</a> : oriented_seg list
  }
  type <a href="#type-gfa2_edge">gfa2_edge</a> = {
    <a href="#fld-gfa2_edge.id">id</a> : string option,
    <a href="#fld-gfa2_edge.sid1">sid1</a> : oriented_seg,
    <a href="#fld-gfa2_edge.sid2">sid2</a> : oriented_seg,
    <a href="#fld-gfa2_edge.beg1">beg1</a> : Int64.int,
    <a href="#fld-gfa2_edge.end1">end1</a> : Int64.int,
    <a href="#fld-gfa2_edge.beg2">beg2</a> : Int64.int,
    <a href="#fld-gfa2_edge.end2">end2</a> : Int64.int,
    <a href="#fld-gfa2_edge.alignment">alignment</a> : string,
    <a href="#fld-gfa2_edge.tags">tags</a> : BioSam.aux_tag list
  }
  type <a href="#type-gfa2_gap">gfa2_gap</a> = {
    <a href="#fld-gfa2_gap.id">id</a> : string option,
    <a href="#fld-gfa2_gap.sid1">sid1</a> : oriented_seg,
    <a href="#fld-gfa2_gap.sid2">sid2</a> : oriented_seg,
    <a href="#fld-gfa2_gap.distance">distance</a> : Int64.int,
    <a href="#fld-gfa2_gap.variance">variance</a> : Int64.int option,
    <a href="#fld-gfa2_gap.tags">tags</a> : BioSam.aux_tag list
  }
  type <a href="#type-graph">graph</a> = {
    <a href="#fld-graph.version">version</a> : version,
    <a href="#fld-graph.headertags">headerTags</a> : BioSam.aux_tag list,
    <a href="#fld-graph.segments">segments</a> : segment vector,
    <a href="#fld-graph.links">links</a> : link vector,
    <a href="#fld-graph.containments">containments</a> : containment vector,
    <a href="#fld-graph.paths">paths</a> : path vector,
    <a href="#fld-graph.walks">walks</a> : walk vector,
    <a href="#fld-graph.edges2">edges2</a> : gfa2_edge vector,
    <a href="#fld-graph.gaps2">gaps2</a> : gfa2_gap vector,
    <a href="#fld-graph.comments">comments</a> : string list
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-parse">parse</a> : read_config -&gt; string -&gt; graph
  val <a href="#val-format">format</a> : graph -&gt; string
  val <a href="#val-validate">validate</a> : graph -&gt; unit
  val <a href="#val-findsegment">findSegment</a> : graph * string -&gt; segment option
  val <a href="#val-reconstructpath">reconstructPath</a> : graph * path -&gt; BioSeq.seq
  val <a href="#val-reconstructwalk">reconstructWalk</a> : graph * walk -&gt; BioSeq.seq
end
</pre>

## Types

### <a name="type-version"></a>`version`

```sml
datatype version =
    Gfa1_0
  | Gfa1_1
  | Gfa2_0
```

GFA specification version.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gfa1_0"></a>`Gfa1_0` |  |  |
| <a name="con-gfa1_1"></a>`Gfa1_1` |  |  |
| <a name="con-gfa2_0"></a>`Gfa2_0` |  |  |

### <a name="type-orient"></a>`orient`

```sml
datatype orient =
    Fwd
  | Rev
```

Segment orientation (`+` forward or `-` reverse complement).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fwd"></a>`Fwd` |  |  |
| <a name="con-rev"></a>`Rev` |  |  |

### <a name="type-oriented_seg"></a>`oriented_seg`

```sml
type oriented_seg = string * orient
```

Oriented segment reference `(segmentName, orient)`.

### <a name="type-segment"></a>`segment`

```sml
type segment = {
  name : string,
  length : Int64.int option,
  seq : BioSeq.seq option,
  tags : BioSam.aux_tag list
}
```

GFA segment (`S`) line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment.name"></a>`name` | `string` |  |
| <a name="fld-segment.length"></a>`length` | `Int64.int option` | Explicit length in GFA2 or `LN:i` tag in GFA1. |
| <a name="fld-segment.seq"></a>`seq` | `BioSeq.seq option` | `NONE` when sequence is `*`. |
| <a name="fld-segment.tags"></a>`tags` | `BioSam.aux_tag list` |  |

### <a name="type-link"></a>`link`

```sml
type link = {
  fromSeg : string,
  fromOrient : orient,
  toSeg : string,
  toOrient : orient,
  overlap : BioSam.cigar_op list,
  tags : BioSam.aux_tag list
}
```

GFA1 link (`L`) line between two oriented segments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link.fromseg"></a>`fromSeg` | `string` |  |
| <a name="fld-link.fromorient"></a>`fromOrient` | `orient` |  |
| <a name="fld-link.toseg"></a>`toSeg` | `string` |  |
| <a name="fld-link.toorient"></a>`toOrient` | `orient` |  |
| <a name="fld-link.overlap"></a>`overlap` | `BioSam.cigar_op list` |  |
| <a name="fld-link.tags"></a>`tags` | `BioSam.aux_tag list` |  |

### <a name="type-containment"></a>`containment`

```sml
type containment = {
  container : string,
  containerOrient : orient,
  contained : string,
  containedOrient : orient,
  pos : Int64.int,
  overlap : BioSam.cigar_op list,
  tags : BioSam.aux_tag list
}
```

GFA1 containment (`C`) line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-containment.container"></a>`container` | `string` |  |
| <a name="fld-containment.containerorient"></a>`containerOrient` | `orient` |  |
| <a name="fld-containment.contained"></a>`contained` | `string` |  |
| <a name="fld-containment.containedorient"></a>`containedOrient` | `orient` |  |
| <a name="fld-containment.pos"></a>`pos` | `Int64.int` | 0-based start offset in container. |
| <a name="fld-containment.overlap"></a>`overlap` | `BioSam.cigar_op list` |  |
| <a name="fld-containment.tags"></a>`tags` | `BioSam.aux_tag list` |  |

### <a name="type-path"></a>`path`

```sml
type path = {
  name : string,
  segments : oriented_seg list,
  overlaps : BioSam.cigar_op list list
}
```

GFA1 path (`P`) line traversing oriented segments with overlaps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-path.name"></a>`name` | `string` |  |
| <a name="fld-path.segments"></a>`segments` | `oriented_seg list` |  |
| <a name="fld-path.overlaps"></a>`overlaps` | `BioSam.cigar_op list list` |  |

### <a name="type-walk"></a>`walk`

```sml
type walk = {
  sampleId : string,
  hapIndex : int,
  seqId : string,
  seqStart : Int64.int option,
  seqEnd : Int64.int option,
  steps : oriented_seg list
}
```

GFA 1.1 pangenome haplotype walk (`W`) line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-walk.sampleid"></a>`sampleId` | `string` |  |
| <a name="fld-walk.hapindex"></a>`hapIndex` | `int` |  |
| <a name="fld-walk.seqid"></a>`seqId` | `string` |  |
| <a name="fld-walk.seqstart"></a>`seqStart` | `Int64.int option` |  |
| <a name="fld-walk.seqend"></a>`seqEnd` | `Int64.int option` |  |
| <a name="fld-walk.steps"></a>`steps` | `oriented_seg list` |  |

### <a name="type-gfa2_edge"></a>`gfa2_edge`

```sml
type gfa2_edge = {
  id : string option,
  sid1 : oriented_seg,
  sid2 : oriented_seg,
  beg1 : Int64.int,
  end1 : Int64.int,
  beg2 : Int64.int,
  end2 : Int64.int,
  alignment : string,
  tags : BioSam.aux_tag list
}
```

GFA 2.0 edge (`E`) line with explicit begin/end coordinates and alignment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gfa2_edge.id"></a>`id` | `string option` |  |
| <a name="fld-gfa2_edge.sid1"></a>`sid1` | `oriented_seg` |  |
| <a name="fld-gfa2_edge.sid2"></a>`sid2` | `oriented_seg` |  |
| <a name="fld-gfa2_edge.beg1"></a>`beg1` | `Int64.int` |  |
| <a name="fld-gfa2_edge.end1"></a>`end1` | `Int64.int` |  |
| <a name="fld-gfa2_edge.beg2"></a>`beg2` | `Int64.int` |  |
| <a name="fld-gfa2_edge.end2"></a>`end2` | `Int64.int` |  |
| <a name="fld-gfa2_edge.alignment"></a>`alignment` | `string` |  |
| <a name="fld-gfa2_edge.tags"></a>`tags` | `BioSam.aux_tag list` |  |

### <a name="type-gfa2_gap"></a>`gfa2_gap`

```sml
type gfa2_gap = {
  id : string option,
  sid1 : oriented_seg,
  sid2 : oriented_seg,
  distance : Int64.int,
  variance : Int64.int option,
  tags : BioSam.aux_tag list
}
```

GFA 2.0 gap (`G`) line between oriented segments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gfa2_gap.id"></a>`id` | `string option` |  |
| <a name="fld-gfa2_gap.sid1"></a>`sid1` | `oriented_seg` |  |
| <a name="fld-gfa2_gap.sid2"></a>`sid2` | `oriented_seg` |  |
| <a name="fld-gfa2_gap.distance"></a>`distance` | `Int64.int` |  |
| <a name="fld-gfa2_gap.variance"></a>`variance` | `Int64.int option` |  |
| <a name="fld-gfa2_gap.tags"></a>`tags` | `BioSam.aux_tag list` |  |

### <a name="type-graph"></a>`graph`

```sml
type graph = {
  version : version,
  headerTags : BioSam.aux_tag list,
  segments : segment vector,
  links : link vector,
  containments : containment vector,
  paths : path vector,
  walks : walk vector,
  edges2 : gfa2_edge vector,
  gaps2 : gfa2_gap vector,
  comments : string list
}
```

Complete parsed GFA 1.0 / 1.1 / 2.0 assembly or pangenome graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graph.version"></a>`version` | `version` |  |
| <a name="fld-graph.headertags"></a>`headerTags` | `BioSam.aux_tag list` |  |
| <a name="fld-graph.segments"></a>`segments` | `segment vector` |  |
| <a name="fld-graph.links"></a>`links` | `link vector` |  |
| <a name="fld-graph.containments"></a>`containments` | `containment vector` |  |
| <a name="fld-graph.paths"></a>`paths` | `path vector` |  |
| <a name="fld-graph.walks"></a>`walks` | `walk vector` |  |
| <a name="fld-graph.edges2"></a>`edges2` | `gfa2_edge vector` |  |
| <a name="fld-graph.gaps2"></a>`gaps2` | `gfa2_gap vector` |  |
| <a name="fld-graph.comments"></a>`comments` | `string list` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for GFA parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

## Default Config, Parsing &amp; Validation

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default GFA read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> string -> graph
```

`parse cfg text` parses a GFA 1.0, 1.1, or 2.0 document from `text`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded`.

### <a name="val-format"></a>`format`

```sml
val format : graph -> string
```

`format g` serializes `g` in its declared GFA version syntax.

### <a name="val-validate"></a>`validate`

```sml
val validate : graph -> unit
```

`validate g` verifies referential integrity (all link/path/walk endpoints exist and overlap lengths are valid).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` on dangling segment references or impossible overlaps.

### <a name="val-findsegment"></a>`findSegment`

```sml
val findSegment : graph * string -> segment option
```

`findSegment (g, name)` looks up segment `name` in `g`.

### <a name="val-reconstructpath"></a>`reconstructPath`

```sml
val reconstructPath : graph * path -> BioSeq.seq
```

`reconstructPath (g, p)` reconstructs the stitched sequence along GFA1 path `p` honoring orientations and CIGAR overlaps.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` if any segment sequence is missing (`*`) or references an unknown segment.

### <a name="val-reconstructwalk"></a>`reconstructWalk`

```sml
val reconstructWalk : graph * walk -> BioSeq.seq
```

`reconstructWalk (g, w)` reconstructs the stitched sequence along GFA 1.1 walk `w`.

---

<sub>Generated by runedoc from lib/bio/io/bio\_gfa\_sig.sml; do not edit.</sub>
