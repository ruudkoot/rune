# structure AstroVo

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroVo**

|  |  |
| --- | --- |
| Signature | [`ASTRO_VO`](../sig/ASTRO_VO.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/astro/io/astro\_vo.sml](../../../../lib/astro/io/astro_vo.sml) |

## Synopsis

```sml
structure AstroVo :> ASTRO_VO
```

IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer
(`TABLEDATA`, [`BINARY`](../../binary/sig/BINARY.md), `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel
region codecs &amp; point-in-region tests, and spherical KD-tree / HEALPix
catalog cone-search and cross-matching.

## Members

What each means is on [`ASTRO_VO`](../sig/ASTRO_VO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cross_match`](../sig/ASTRO_VO.md#type-cross_match) | `{idxA : int, idxB : int, sepRad : real}` |
| type | [`region`](../sig/ASTRO_VO.md#type-region) | `{color : string option, coordSys : region_coord_sys, includeRegion : bool, label : string option, shape : region_shape, tag : string option}` |
| datatype | [`region_coord_sys`](../sig/ASTRO_VO.md#type-region_coord_sys) | `RegionPixel` &#124; `RegionSky` |
| datatype | [`region_shape`](../sig/ASTRO_VO.md#type-region_shape) | `RegCircle` &#124; `RegEllipse` &#124; `RegBox` &#124; `RegPolygon` &#124; `RegAnnulus` &#124; `RegPoint` &#124; `RegLine` &#124; `RegText` |
| type | [`sky_index`](../sig/ASTRO_VO.md#type-sky_index) | *a type of its own* |
| type | [`votable_coosys`](../sig/ASTRO_VO.md#type-votable_coosys) | `{epoch : string option, equinox : string option, id : string, system : string}` |
| type | [`votable_doc`](../sig/ASTRO_VO.md#type-votable_doc) | `{description : string option, tables : votable_table list, version : string}` |
| datatype | [`votable_encoding`](../sig/ASTRO_VO.md#type-votable_encoding) | `VoTableData` &#124; `VoBinary` &#124; `VoBinary2` |
| type | [`votable_field`](../sig/ASTRO_VO.md#type-votable_field) | `{arraysize : string option, datatypeName : string, description : string option, id : string option, name : string, ucd : string option, unit : string option, utype : string option, xtype : string option}` |
| type | [`votable_table`](../sig/ASTRO_VO.md#type-votable_table) | `{coosys : votable_coosys list, data : FitsTable.t, description : string option, fields : votable_field list, id : string option, name : string option}` |
| val | [`buildSkyIndex`](../sig/ASTRO_VO.md#val-buildskyindex) | `({distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} * 'a) vector -> 'a sky_index` |
| val | [`coneSearch`](../sig/ASTRO_VO.md#val-conesearch) | `'a sky_index -> {center : {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle}, radius : AstroConst.angle} -> (int * real * 'a) list` |
| val | [`crossMatch`](../sig/ASTRO_VO.md#val-crossmatch) | `{catA : {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} vector, catB : {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} vector, maxSep : AstroConst.angle} -> cross_match vector` |
| val | [`formatCrtfRegions`](../sig/ASTRO_VO.md#val-formatcrtfregions) | `region list -> string` |
| val | [`formatDs9Regions`](../sig/ASTRO_VO.md#val-formatds9regions) | `region list -> string` |
| val | [`fromFitsTable`](../sig/ASTRO_VO.md#val-fromfitstable) | `{coosys : votable_coosys list, name : string option, table : FitsTable.t} -> votable_table` |
| val | [`nearestK`](../sig/ASTRO_VO.md#val-nearestk) | `'a sky_index -> {center : {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle}, k : int} -> (int * real * 'a) list` |
| val | [`parseCrtfRegions`](../sig/ASTRO_VO.md#val-parsecrtfregions) | `string -> region list` |
| val | [`parseDs9Regions`](../sig/ASTRO_VO.md#val-parseds9regions) | `string -> region list` |
| val | [`parseVotable`](../sig/ASTRO_VO.md#val-parsevotable) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> votable_doc` |
| val | [`parseVotableString`](../sig/ASTRO_VO.md#val-parsevotablestring) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> string -> votable_doc` |
| val | [`regionContainsPixel`](../sig/ASTRO_VO.md#val-regioncontainspixel) | `Wcs.t option * region -> real * real -> bool` |
| val | [`regionContainsSky`](../sig/ASTRO_VO.md#val-regioncontainssky) | `{location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} * region -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> bool` |
| val | [`toVotableXml`](../sig/ASTRO_VO.md#val-tovotablexml) | `votable_encoding -> votable_doc -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |

---

<sub>Generated by runedoc from lib/astro/io/astro\_vo.sml; do not edit.</sub>
