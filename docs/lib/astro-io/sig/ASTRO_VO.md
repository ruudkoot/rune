# signature ASTRO_VO

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_VO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/astro/io/astro\_vo\_sig.sml](../../../../lib/astro/io/astro_vo_sig.sml) |

## Synopsis

```sml
signature ASTRO_VO
structure AstroVo :> ASTRO_VO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroVo`](../str/AstroVo.md) | IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer (`TABLEDATA`, `BINARY`, `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel region codecs &amp; point-in-region tests, and spherical KD-tree / HEALPix catalog cone-search and cross-matching. | [lib/astro/io/astro\_vo.sml](../../../../lib/astro/io/astro_vo.sml) |

IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer
(`TABLEDATA`, [`BINARY`](../../binary/sig/BINARY.md), `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel
region codecs &amp; point-in-region tests, and spherical KD-tree / HEALPix
catalog cone-search and cross-matching.

## Contents

[IVOA VOTable 1.4 / 1.5](#ivoa-votable-14--15) &middot;
[DS9 &amp; CRTF Astronomical Regions](#ds9--crtf-astronomical-regions) &middot;
[Spherical Spatial Index, Cone Search &amp; Catalog Cross-Matching](#spherical-spatial-index-cone-search--catalog-cross-matching)

## Interface

<pre>
signature ASTRO_VO =
sig
  datatype <a href="#type-votable_encoding">votable_encoding</a> =
      <a href="#con-votabledata">VoTableData</a>
    | <a href="#con-vobinary">VoBinary</a>
    | <a href="#con-vobinary2">VoBinary2</a>
  type <a href="#type-votable_field">votable_field</a> = {
    <a href="#fld-votable_field.id">id</a> : string option,
    <a href="#fld-votable_field.name">name</a> : string,
    <a href="#fld-votable_field.datatypename">datatypeName</a> : string,
    <a href="#fld-votable_field.arraysize">arraysize</a> : string option,
    <a href="#fld-votable_field.unit">unit</a> : string option,
    <a href="#fld-votable_field.ucd">ucd</a> : string option,
    <a href="#fld-votable_field.utype">utype</a> : string option,
    <a href="#fld-votable_field.xtype">xtype</a> : string option,
    <a href="#fld-votable_field.description">description</a> : string option
  }
  type <a href="#type-votable_coosys">votable_coosys</a> = {
    <a href="#fld-votable_coosys.id">id</a> : string,
    <a href="#fld-votable_coosys.system">system</a> : string,
    <a href="#fld-votable_coosys.equinox">equinox</a> : string option,
    <a href="#fld-votable_coosys.epoch">epoch</a> : string option
  }
  type <a href="#type-votable_table">votable_table</a> = {
    <a href="#fld-votable_table.id">id</a> : string option,
    <a href="#fld-votable_table.name">name</a> : string option,
    <a href="#fld-votable_table.description">description</a> : string option,
    <a href="#fld-votable_table.fields">fields</a> : votable_field list,
    <a href="#fld-votable_table.coosys">coosys</a> : votable_coosys list,
    <a href="#fld-votable_table.data">data</a> : FitsTable.t
  }
  type <a href="#type-votable_doc">votable_doc</a> = {
    <a href="#fld-votable_doc.version">version</a> : string,
    <a href="#fld-votable_doc.description">description</a> : string option,
    <a href="#fld-votable_doc.tables">tables</a> : votable_table list
  }
  val <a href="#val-parsevotable">parseVotable</a> : AstroError.limits -&gt; Xml.document -&gt; votable_doc
  val <a href="#val-parsevotablestring">parseVotableString</a> : AstroError.limits -&gt; string -&gt; votable_doc
  val <a href="#val-tovotablexml">toVotableXml</a> : votable_encoding -&gt; votable_doc -&gt; Xml.document
  val <a href="#val-fromfitstable">fromFitsTable</a> : {<a href="#fld-fromfitstable.name">name</a> : string option, <a href="#fld-fromfitstable.coosys">coosys</a> : votable_coosys list, <a href="#fld-fromfitstable.table">table</a> : FitsTable.t} -&gt; votable_table
  datatype <a href="#type-region_coord_sys">region_coord_sys</a> =
      <a href="#con-regionpixel">RegionPixel</a>
    | <a href="#con-regionsky">RegionSky</a> of AstroFrame.frame
  datatype <a href="#type-region_shape">region_shape</a> =
      <a href="#con-regcircle">RegCircle</a> of {<a href="#fld-regcircle.cx">cx</a> : real, <a href="#fld-regcircle.cy">cy</a> : real, <a href="#fld-regcircle.radius">radius</a> : real}
    | <a href="#con-regellipse">RegEllipse</a> of {<a href="#fld-regellipse.cx">cx</a> : real, <a href="#fld-regellipse.cy">cy</a> : real, <a href="#fld-regellipse.semimajor">semiMajor</a> : real, <a href="#fld-regellipse.semiminor">semiMinor</a> : real, <a href="#fld-regellipse.angledeg">angleDeg</a> : real}
    | <a href="#con-regbox">RegBox</a> of {<a href="#fld-regbox.cx">cx</a> : real, <a href="#fld-regbox.cy">cy</a> : real, <a href="#fld-regbox.width">width</a> : real, <a href="#fld-regbox.height">height</a> : real, <a href="#fld-regbox.angledeg">angleDeg</a> : real}
    | <a href="#con-regpolygon">RegPolygon</a> of (real * real) list
    | <a href="#con-regannulus">RegAnnulus</a> of {<a href="#fld-regannulus.cx">cx</a> : real, <a href="#fld-regannulus.cy">cy</a> : real, <a href="#fld-regannulus.innerradius">innerRadius</a> : real, <a href="#fld-regannulus.outerradius">outerRadius</a> : real}
    | <a href="#con-regpoint">RegPoint</a> of {<a href="#fld-regpoint.x">x</a> : real, <a href="#fld-regpoint.y">y</a> : real}
    | <a href="#con-regline">RegLine</a> of {<a href="#fld-regline.x1">x1</a> : real, <a href="#fld-regline.y1">y1</a> : real, <a href="#fld-regline.x2">x2</a> : real, <a href="#fld-regline.y2">y2</a> : real}
    | <a href="#con-regtext">RegText</a> of {<a href="#fld-regtext.x">x</a> : real, <a href="#fld-regtext.y">y</a> : real, <a href="#fld-regtext.label">label</a> : string}
  type <a href="#type-region">region</a> = {
    <a href="#fld-region.coordsys">coordSys</a> : region_coord_sys,
    <a href="#fld-region.shape">shape</a> : region_shape,
    <a href="#fld-region.includeregion">includeRegion</a> : bool,
    <a href="#fld-region.color">color</a> : string option,
    <a href="#fld-region.label">label</a> : string option,
    <a href="#fld-region.tag">tag</a> : string option
  }
  val <a href="#val-parseds9regions">parseDs9Regions</a> : string -&gt; region list
  val <a href="#val-formatds9regions">formatDs9Regions</a> : region list -&gt; string
  val <a href="#val-parsecrtfregions">parseCrtfRegions</a> : string -&gt; region list
  val <a href="#val-formatcrtfregions">formatCrtfRegions</a> : region list -&gt; string
  val <a href="#val-regioncontainspixel">regionContainsPixel</a> : Wcs.t option * region -&gt; real * real -&gt; bool
  val <a href="#val-regioncontainssky">regionContainsSky</a> : AstroFrame.obs_context * region -&gt; AstroFrame.sky_coord -&gt; bool
  type 'a <a href="#type-sky_index">sky_index</a>
  type <a href="#type-cross_match">cross_match</a> = {
    <a href="#fld-cross_match.idxa">idxA</a> : int,
    <a href="#fld-cross_match.idxb">idxB</a> : int,
    <a href="#fld-cross_match.seprad">sepRad</a> : real
  }
  val <a href="#val-buildskyindex">buildSkyIndex</a> : (AstroFrame.sky_coord * 'a) vector -&gt; 'a sky_index
  val <a href="#val-conesearch">coneSearch</a> : 'a sky_index -&gt; {<a href="#fld-conesearch.center">center</a> : AstroFrame.sky_coord, <a href="#fld-conesearch.radius">radius</a> : AstroConst.angle} -&gt; (int * real * 'a) list
  val <a href="#val-nearestk">nearestK</a> : 'a sky_index -&gt; {<a href="#fld-nearestk.center">center</a> : AstroFrame.sky_coord, <a href="#fld-nearestk.k">k</a> : int} -&gt; (int * real * 'a) list
  val <a href="#val-crossmatch">crossMatch</a> : {
    <a href="#fld-crossmatch.cata">catA</a> : AstroFrame.sky_coord vector,
    <a href="#fld-crossmatch.catb">catB</a> : AstroFrame.sky_coord vector,
    <a href="#fld-crossmatch.maxsep">maxSep</a> : AstroConst.angle
  } -&gt; cross_match vector
end
</pre>

## IVOA VOTable 1.4 / 1.5

### <a name="type-votable_encoding"></a>`votable_encoding`

```sml
datatype votable_encoding =
    VoTableData
  | VoBinary
  | VoBinary2
```

VOTable data serialization encoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-votabledata"></a>`VoTableData` |  | Inline XML `<TR><TD>...</TD></TR>` cells. |
| <a name="con-vobinary"></a>`VoBinary` |  | Base64-encoded big-endian `<BINARY>` stream. |
| <a name="con-vobinary2"></a>`VoBinary2` |  | Base64-encoded `<BINARY2>` stream with per-row null bitmask. |

### <a name="type-votable_field"></a>`votable_field`

```sml
type votable_field = {
  id : string option,
  name : string,
  datatypeName : string,
  arraysize : string option,
  unit : string option,
  ucd : string option,
  utype : string option,
  xtype : string option,
  description : string option
}
```

VOTable `<FIELD>` column metadata (`name`, `datatype`, `arraysize`, `ucd`, `utype`, `unit`, `xtype`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-votable_field.id"></a>`id` | `string option` |  |
| <a name="fld-votable_field.name"></a>`name` | `string` |  |
| <a name="fld-votable_field.datatypename"></a>`datatypeName` | `string` | `"boolean"`, `"bit"`, `"unsignedByte"`, `"short"`, `"int"`, `"long"`, `"char"`, `"unicodeChar"`, `"float"`, `"double"`, `"floatComplex"`, `"doubleComplex"`. |
| <a name="fld-votable_field.arraysize"></a>`arraysize` | `string option` |  |
| <a name="fld-votable_field.unit"></a>`unit` | `string option` |  |
| <a name="fld-votable_field.ucd"></a>`ucd` | `string option` |  |
| <a name="fld-votable_field.utype"></a>`utype` | `string option` |  |
| <a name="fld-votable_field.xtype"></a>`xtype` | `string option` |  |
| <a name="fld-votable_field.description"></a>`description` | `string option` |  |

### <a name="type-votable_coosys"></a>`votable_coosys`

```sml
type votable_coosys = {
  id : string,
  system : string,
  equinox : string option,
  epoch : string option
}
```

VOTable `<COOSYS>` coordinate-system metadata element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-votable_coosys.id"></a>`id` | `string` |  |
| <a name="fld-votable_coosys.system"></a>`system` | `string` | e.g. `"ICRS"`, `"eq_FK5"`, `"galactic"`. |
| <a name="fld-votable_coosys.equinox"></a>`equinox` | `string option` |  |
| <a name="fld-votable_coosys.epoch"></a>`epoch` | `string option` |  |

### <a name="type-votable_table"></a>`votable_table`

```sml
type votable_table = {
  id : string option,
  name : string option,
  description : string option,
  fields : votable_field list,
  coosys : votable_coosys list,
  data : FitsTable.t
}
```

Single parsed VOTable `<TABLE>` combining VO metadata with a columnar [`FitsTable.t`](../sig/FITS_TABLE.md#type-t) payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-votable_table.id"></a>`id` | `string option` |  |
| <a name="fld-votable_table.name"></a>`name` | `string option` |  |
| <a name="fld-votable_table.description"></a>`description` | `string option` |  |
| <a name="fld-votable_table.fields"></a>`fields` | `votable_field list` |  |
| <a name="fld-votable_table.coosys"></a>`coosys` | `votable_coosys list` |  |
| <a name="fld-votable_table.data"></a>`data` | `FitsTable.t` |  |

### <a name="type-votable_doc"></a>`votable_doc`

```sml
type votable_doc = {
  version : string,
  description : string option,
  tables : votable_table list
}
```

Complete VOTable XML document containing one or more `<RESOURCE>` tables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-votable_doc.version"></a>`version` | `string` |  |
| <a name="fld-votable_doc.description"></a>`description` | `string option` |  |
| <a name="fld-votable_doc.tables"></a>`tables` | `votable_table list` |  |

### <a name="val-parsevotable"></a>`parseVotable`

```sml
val parseVotable : AstroError.limits -> Xml.document -> votable_doc
```

`parseVotable lim doc` parses an IVOA VOTable 1.4/1.5 [`Xml.document`](../../xml/sig/XML.md#type-document) (`TABLEDATA`, [`BINARY`](../../binary/sig/BINARY.md), or `BINARY2`).

### <a name="val-parsevotablestring"></a>`parseVotableString`

```sml
val parseVotableString : AstroError.limits -> string -> votable_doc
```

`parseVotableString lim xmlText` parses UTF-8 VOTable XML text via `lib/xml`.

### <a name="val-tovotablexml"></a>`toVotableXml`

```sml
val toVotableXml : votable_encoding -> votable_doc -> Xml.document
```

`toVotableXml enc doc` serializes `doc` as a valid IVOA VOTable 1.4 [`Xml.document`](../../xml/sig/XML.md#type-document) using encoding `enc`.

### <a name="val-fromfitstable"></a>`fromFitsTable`

```sml
val fromFitsTable : {name : string option, coosys : votable_coosys list, table : FitsTable.t} -> votable_table
```

`fromFitsTable {name, coosys, table}` wraps a [`FitsTable.t`](../sig/FITS_TABLE.md#type-t) into a single-table [`votable_table`](#type-votable_table).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfitstable.name"></a>`name` | `string option` |  |
| <a name="fld-fromfitstable.coosys"></a>`coosys` | `votable_coosys list` |  |
| <a name="fld-fromfitstable.table"></a>`table` | `FitsTable.t` |  |

## DS9 &amp; CRTF Astronomical Regions

### <a name="type-region_coord_sys"></a>`region_coord_sys`

```sml
datatype region_coord_sys =
    RegionPixel
  | RegionSky of AstroFrame.frame
```

Region coordinate system tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-regionpixel"></a>`RegionPixel` |  |  |
| <a name="con-regionsky"></a>`RegionSky` | `AstroFrame.frame` |  |

### <a name="type-region_shape"></a>`region_shape`

```sml
datatype region_shape =
    RegCircle of {cx : real, cy : real, radius : real}
  | RegEllipse of {cx : real, cy : real, semiMajor : real, semiMinor : real, angleDeg : real}
  | RegBox of {cx : real, cy : real, width : real, height : real, angleDeg : real}
  | RegPolygon of (real * real) list
  | RegAnnulus of {cx : real, cy : real, innerRadius : real, outerRadius : real}
  | RegPoint of {x : real, y : real}
  | RegLine of {x1 : real, y1 : real, x2 : real, y2 : real}
  | RegText of {x : real, y : real, label : string}
```

2D geometric shape in pixel or sky coordinates (angles in degrees for sky, pixels for pixel coords).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-regcircle"></a>`RegCircle` | `{cx : real, cy : real, radius : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regcircle.cx"></a>`cx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regcircle.cy"></a>`cy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regcircle.radius"></a>`radius` | `real` |  |
| <a name="con-regellipse"></a>`RegEllipse` | `{cx : real, cy : real, semiMajor : real, semiMinor : real, angleDeg : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regellipse.cx"></a>`cx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regellipse.cy"></a>`cy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regellipse.semimajor"></a>`semiMajor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regellipse.semiminor"></a>`semiMinor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regellipse.angledeg"></a>`angleDeg` | `real` |  |
| <a name="con-regbox"></a>`RegBox` | `{cx : real, cy : real, width : real, height : real, angleDeg : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regbox.cx"></a>`cx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regbox.cy"></a>`cy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regbox.width"></a>`width` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regbox.height"></a>`height` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regbox.angledeg"></a>`angleDeg` | `real` |  |
| <a name="con-regpolygon"></a>`RegPolygon` | `(real * real) list` |  |
| <a name="con-regannulus"></a>`RegAnnulus` | `{cx : real, cy : real, innerRadius : real, outerRadius : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regannulus.cx"></a>`cx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regannulus.cy"></a>`cy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regannulus.innerradius"></a>`innerRadius` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regannulus.outerradius"></a>`outerRadius` | `real` |  |
| <a name="con-regpoint"></a>`RegPoint` | `{x : real, y : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regpoint.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regpoint.y"></a>`y` | `real` |  |
| <a name="con-regline"></a>`RegLine` | `{x1 : real, y1 : real, x2 : real, y2 : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regline.x1"></a>`x1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regline.y1"></a>`y1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regline.x2"></a>`x2` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regline.y2"></a>`y2` | `real` |  |
| <a name="con-regtext"></a>`RegText` | `{x : real, y : real, label : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regtext.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regtext.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regtext.label"></a>`label` | `string` |  |

### <a name="type-region"></a>`region`

```sml
type region = {
  coordSys : region_coord_sys,
  shape : region_shape,
  includeRegion : bool,
  color : string option,
  label : string option,
  tag : string option
}
```

Single DS9 / CRTF region item with inclusion/exclusion flag and visual metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-region.coordsys"></a>`coordSys` | `region_coord_sys` |  |
| <a name="fld-region.shape"></a>`shape` | `region_shape` |  |
| <a name="fld-region.includeregion"></a>`includeRegion` | `bool` |  |
| <a name="fld-region.color"></a>`color` | `string option` |  |
| <a name="fld-region.label"></a>`label` | `string option` |  |
| <a name="fld-region.tag"></a>`tag` | `string option` |  |

### <a name="val-parseds9regions"></a>`parseDs9Regions`

```sml
val parseDs9Regions : string -> region list
```

`parseDs9Regions text` parses a SAOImageDS9 `.reg` file into typed regions.

### <a name="val-formatds9regions"></a>`formatDs9Regions`

```sml
val formatDs9Regions : region list -> string
```

`formatDs9Regions regs` formats `regs` as a canonical DS9 `.reg` file string.

### <a name="val-parsecrtfregions"></a>`parseCrtfRegions`

```sml
val parseCrtfRegions : string -> region list
```

`parseCrtfRegions text` parses a CASA Region Text Format (`.crtf`) file into typed regions.

### <a name="val-formatcrtfregions"></a>`formatCrtfRegions`

```sml
val formatCrtfRegions : region list -> string
```

`formatCrtfRegions regs` formats `regs` as a canonical CRTF `.crtf` string.

### <a name="val-regioncontainspixel"></a>`regionContainsPixel`

```sml
val regionContainsPixel : Wcs.t option * region -> real * real -> bool
```

`regionContainsPixel (wcsOpt, reg) (x, y)` tests whether pixel `(x, y)` lies inside `reg` (projecting sky regions through `wcsOpt`).

### <a name="val-regioncontainssky"></a>`regionContainsSky`

```sml
val regionContainsSky : AstroFrame.obs_context * region -> AstroFrame.sky_coord -> bool
```

`regionContainsSky (obsCtx, reg) coord` tests whether celestial `coord` lies inside sky region `reg`.

## Spherical Spatial Index, Cone Search &amp; Catalog Cross-Matching

### <a name="type-sky_index"></a>`sky_index`

```sml
type 'a sky_index
```

Immutable 3D unit-sphere KD-tree indexing an arbitrary payload catalog `'a`.

### <a name="type-cross_match"></a>`cross_match`

```sml
type cross_match = {
  idxA : int,
  idxB : int,
  sepRad : real
}
```

Single cross-match pair result between catalog A index `idxA` and catalog B index `idxB`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cross_match.idxa"></a>`idxA` | `int` |  |
| <a name="fld-cross_match.idxb"></a>`idxB` | `int` |  |
| <a name="fld-cross_match.seprad"></a>`sepRad` | `real` |  |

### <a name="val-buildskyindex"></a>`buildSkyIndex`

```sml
val buildSkyIndex : (AstroFrame.sky_coord * 'a) vector -> 'a sky_index
```

`buildSkyIndex entries` builds a balanced 3D spherical KD-tree from `(icrsCoord, payload)` vector entries.

### <a name="val-conesearch"></a>`coneSearch`

```sml
val coneSearch : 'a sky_index -> {center : AstroFrame.sky_coord, radius : AstroConst.angle} -> (int * real * 'a) list
```

`coneSearch index {center, radius}` returns all `(idx, sepRad, payload)` within angular `radius` of `center`, sorted by ascending separation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conesearch.center"></a>`center` | `AstroFrame.sky_coord` |  |
| <a name="fld-conesearch.radius"></a>`radius` | `AstroConst.angle` |  |

### <a name="val-nearestk"></a>`nearestK`

```sml
val nearestK : 'a sky_index -> {center : AstroFrame.sky_coord, k : int} -> (int * real * 'a) list
```

`nearestK index {center, k}` returns the `k` nearest catalog entries to `center`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearestk.center"></a>`center` | `AstroFrame.sky_coord` |  |
| <a name="fld-nearestk.k"></a>`k` | `int` |  |

### <a name="val-crossmatch"></a>`crossMatch`

```sml
val crossMatch : {
  catA : AstroFrame.sky_coord vector,
  catB : AstroFrame.sky_coord vector,
  maxSep : AstroConst.angle
} -> cross_match vector
```

`crossMatch {catA, catB, maxSep}` matches each source in `catA` to its nearest neighbor in `catB` within `maxSep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossmatch.cata"></a>`catA` | `AstroFrame.sky_coord vector` |  |
| <a name="fld-crossmatch.catb"></a>`catB` | `AstroFrame.sky_coord vector` |  |
| <a name="fld-crossmatch.maxsep"></a>`maxSep` | `AstroConst.angle` |  |

---

<sub>Generated by runedoc from lib/astro/io/astro\_vo\_sig.sml; do not edit.</sub>
