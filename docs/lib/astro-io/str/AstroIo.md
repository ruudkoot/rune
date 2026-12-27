# structure AstroIo

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroIo**

|  |  |
| --- | --- |
| Signature | [`ASTRO_IO`](../sig/ASTRO_IO.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/astro/io/astro\_io.sml](../../../../lib/astro/io/astro_io.sml) |

## Synopsis

```sml
structure AstroIo :> ASTRO_IO
```

I/O, FITS, XML, and JSON boundary adapters for `lib/astro`.

## Members

What each means is on [`ASTRO_IO`](../sig/ASTRO_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`catalogFromFitsTable`](../sig/ASTRO_IO.md#val-catalogfromfitstable) | `{decCol : string, idColOpt : string option, magCol : string, raCol : string, table : FitsTable.t} -> {decDeg : real, id : Int64.int, mag : real, raDeg : real} vector` |
| val | [`fitsArrayToImage2d`](../sig/ASTRO_IO.md#val-fitsarraytoimage2d) | `FitsArray.t -> {data : real vector, height : int, width : int}` |
| val | [`image2dToFitsArray`](../sig/ASTRO_IO.md#val-image2dtofitsarray) | `{data : real vector, height : int, width : int} -> FitsArray.t` |
| val | [`parseIersEopc04`](../sig/ASTRO_IO.md#val-parseierseopc04) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> AstroTime.eop_table` |
| val | [`parseIersFinals2000A`](../sig/ASTRO_IO.md#val-parseiersfinals2000a) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> AstroTime.eop_table` |
| val | [`parseOmmJson`](../sig/ASTRO_IO.md#val-parseommjson) | `Json.value -> {argPeriapsisDeg : real, bstar : real, classification : char, eccentricity : real, elementSetNo : int, ephemerisType : int, epoch : AstroTime.t, inclinationDeg : real, intlDesignator : string, meanAnomalyDeg : real, meanMotionDdot : real, meanMotionDot : real, meanMotionRevDay : real, noradId : int, objectName : string option, raanDeg : real, revAtEpoch : int} list` |
| val | [`parseOmmXml`](../sig/ASTRO_IO.md#val-parseommxml) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> {argPeriapsisDeg : real, bstar : real, classification : char, eccentricity : real, elementSetNo : int, ephemerisType : int, epoch : AstroTime.t, inclinationDeg : real, intlDesignator : string, meanAnomalyDeg : real, meanMotionDdot : real, meanMotionDot : real, meanMotionRevDay : real, noradId : int, objectName : string option, raanDeg : real, revAtEpoch : int} list` |
| val | [`readAstrometryNetIndex`](../sig/ASTRO_IO.md#val-readastrometrynetindex) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> AstroSolve.quad_index` |
| val | [`readQuadIndex`](../sig/ASTRO_IO.md#val-readquadindex) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> AstroSolve.quad_index` |
| val | [`segMapToFitsArray`](../sig/ASTRO_IO.md#val-segmaptofitsarray) | `{data : int vector, height : int, width : int} -> FitsArray.t` |
| val | [`smocFromFits`](../sig/ASTRO_IO.md#val-smocfromfits) | `{data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind} -> AstroMoc.smoc` |
| val | [`smocFromJson`](../sig/ASTRO_IO.md#val-smocfromjson) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> Json.value -> AstroMoc.smoc` |
| val | [`smocToFits`](../sig/ASTRO_IO.md#val-smoctofits) | `AstroMoc.smoc -> {data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind}` |
| val | [`smocToJson`](../sig/ASTRO_IO.md#val-smoctojson) | `AstroMoc.smoc -> Json.value` |
| val | [`sourcesToFitsTable`](../sig/ASTRO_IO.md#val-sourcestofitstable) | `{flags : Word32.word, flux : real, fwhm : real, id : int, kronRadius : real, npix : int, peak : real, roundness : real, semiMajor : real, semiMinor : real, sharpness : real, thetaRad : real, x : real, y : real} vector -> FitsTable.t` |
| val | [`wcsFromFitsHeader`](../sig/ASTRO_IO.md#val-wcsfromfitsheader) | `{alt : char option, docOpt : {data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind} vector option, header : Fits.header} -> Wcs.t` |
| val | [`wcsToFitsHeader`](../sig/ASTRO_IO.md#val-wcstofitsheader) | `{alt : char option, wcs : Wcs.t} -> Fits.header` |
| val | [`writeQuadIndex`](../sig/ASTRO_IO.md#val-writequadindex) | `AstroSolve.quad_index * ByteSink.sink -> unit` |

---

<sub>Generated by runedoc from lib/astro/io/astro\_io.sml; do not edit.</sub>
