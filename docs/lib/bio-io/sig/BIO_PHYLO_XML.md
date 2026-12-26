# signature BIO_PHYLO_XML

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PHYLO_XML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_phylo\_xml\_sig.sml](../../../../lib/bio/io/bio_phylo_xml_sig.sml) |

## Synopsis

```sml
signature BIO_PHYLO_XML
structure BioPhyloXml :> BIO_PHYLO_XML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPhyloXml`](../str/BioPhyloXml.md) |  | [lib/bio/io/bio\_phylo\_xml.sml](../../../../lib/bio/io/bio_phylo_xml.sml) |

Demand-loaded PhyloXML 1.10 codec over `lib/xml`, translating bidirectionally
between [`Xml.document`](../../xml/sig/XML.md#type-document) and [`BioPhylo.tree`](../../bio/sig/BIO_PHYLO.md#type-tree) while preserving taxonomy,
molecular sequences, branch colors, confidence values, and gene-duplication /
speciation events.

## Contents

[Types](#types) &middot;
[Codecs](#codecs)

## Interface

<pre>
signature BIO_PHYLO_XML =
sig
  type <a href="#type-confidence">confidence</a> = {
    <a href="#fld-confidence.kind">kind</a> : string,
    <a href="#fld-confidence.value">value</a> : real
  }
  type <a href="#type-taxonomy">taxonomy</a> = {
    <a href="#fld-taxonomy.id">id</a> : string option,
    <a href="#fld-taxonomy.code">code</a> : string option,
    <a href="#fld-taxonomy.scientificname">scientificName</a> : string option,
    <a href="#fld-taxonomy.commonname">commonName</a> : string option,
    <a href="#fld-taxonomy.rank">rank</a> : string option
  }
  type <a href="#type-events">events</a> = {
    <a href="#fld-events.duplications">duplications</a> : int option,
    <a href="#fld-events.speciations">speciations</a> : int option,
    <a href="#fld-events.losses">losses</a> : int option,
    <a href="#fld-events.eventtype">eventType</a> : string option
  }
  type <a href="#type-phylo_record">phylo_record</a> = {
    <a href="#fld-phylo_record.name">name</a> : string option,
    <a href="#fld-phylo_record.description">description</a> : string option,
    <a href="#fld-phylo_record.tree">tree</a> : BioPhylo.tree,
    <a href="#fld-phylo_record.taxonomies">taxonomies</a> : (int * taxonomy) list,
    <a href="#fld-phylo_record.confidences">confidences</a> : (int * confidence list) list,
    <a href="#fld-phylo_record.events">events</a> : (int * events) list,
    <a href="#fld-phylo_record.branchcolors">branchColors</a> : (int * {r : int, g : int, b : int}) list
  }
  val <a href="#val-fromxml">fromXml</a> : BioLimits.limits -&gt; Xml.document -&gt; phylo_record list
  val <a href="#val-parse">parse</a> : BioLimits.limits -&gt; string -&gt; phylo_record list
  val <a href="#val-toxml">toXml</a> : phylo_record list -&gt; Xml.document
  val <a href="#val-format">format</a> : phylo_record list -&gt; string
  val <a href="#val-fromtree">fromTree</a> : BioPhylo.tree -&gt; phylo_record
end
</pre>

## Types

### <a name="type-confidence"></a>`confidence`

```sml
type confidence = {
  kind : string,
  value : real
}
```

Parsed PhyloXML confidence element (`<confidence type="bootstrap">98</confidence>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-confidence.kind"></a>`kind` | `string` |  |
| <a name="fld-confidence.value"></a>`value` | `real` |  |

### <a name="type-taxonomy"></a>`taxonomy`

```sml
type taxonomy = {
  id : string option,
  code : string option,
  scientificName : string option,
  commonName : string option,
  rank : string option
}
```

Parsed PhyloXML taxonomy annotation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-taxonomy.id"></a>`id` | `string option` |  |
| <a name="fld-taxonomy.code"></a>`code` | `string option` |  |
| <a name="fld-taxonomy.scientificname"></a>`scientificName` | `string option` |  |
| <a name="fld-taxonomy.commonname"></a>`commonName` | `string option` |  |
| <a name="fld-taxonomy.rank"></a>`rank` | `string option` |  |

### <a name="type-events"></a>`events`

```sml
type events = {
  duplications : int option,
  speciations : int option,
  losses : int option,
  eventType : string option
}
```

Parsed PhyloXML evolutionary event counts on an internal clade.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-events.duplications"></a>`duplications` | `int option` |  |
| <a name="fld-events.speciations"></a>`speciations` | `int option` |  |
| <a name="fld-events.losses"></a>`losses` | `int option` |  |
| <a name="fld-events.eventtype"></a>`eventType` | `string option` |  |

### <a name="type-phylo_record"></a>`phylo_record`

```sml
type phylo_record = {
  name : string option,
  description : string option,
  tree : BioPhylo.tree,
  taxonomies : (int * taxonomy) list,
  confidences : (int * confidence list) list,
  events : (int * events) list,
  branchColors : (int * {r : int, g : int, b : int}) list
}
```

Rich PhyloXML clade record paired with its converted [`BioPhylo.tree`](../../bio/sig/BIO_PHYLO.md#type-tree).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phylo_record.name"></a>`name` | `string option` |  |
| <a name="fld-phylo_record.description"></a>`description` | `string option` |  |
| <a name="fld-phylo_record.tree"></a>`tree` | `BioPhylo.tree` |  |
| <a name="fld-phylo_record.taxonomies"></a>`taxonomies` | `(int * taxonomy) list` |  |
| <a name="fld-phylo_record.confidences"></a>`confidences` | `(int * confidence list) list` |  |
| <a name="fld-phylo_record.events"></a>`events` | `(int * events) list` |  |
| <a name="fld-phylo_record.branchcolors"></a>`branchColors` | `(int * {r : int, g : int, b : int}) list` |  |

## Codecs

### <a name="val-fromxml"></a>`fromXml`

```sml
val fromXml : BioLimits.limits -> Xml.document -> phylo_record list
```

`fromXml lim doc` extracts all `<phylogeny>` trees and annotations from PhyloXML `doc`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded`.

### <a name="val-parse"></a>`parse`

```sml
val parse : BioLimits.limits -> string -> phylo_record list
```

`parse lim xmlText` parses UTF-8 PhyloXML 1.10 text into `phylo_record list`.

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : phylo_record list -> Xml.document
```

`toXml recs` serializes `recs` into a valid PhyloXML 1.10 [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-format"></a>`format`

```sml
val format : phylo_record list -> string
```

`format recs` serializes `recs` as formatted PhyloXML 1.10 text.

### <a name="val-fromtree"></a>`fromTree`

```sml
val fromTree : BioPhylo.tree -> phylo_record
```

`fromTree t` wraps a plain [`BioPhylo.tree`](../../bio/sig/BIO_PHYLO.md#type-tree) into a [`phylo_record`](#type-phylo_record) ready for PhyloXML export.

---

<sub>Generated by runedoc from lib/bio/io/bio\_phylo\_xml\_sig.sml; do not edit.</sub>
