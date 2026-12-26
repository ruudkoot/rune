# signature ASTRO_IO

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/astro/io/astro\_io\_sig.sml](../../../../lib/astro/io/astro_io_sig.sml) |

## Synopsis

```sml
signature ASTRO_IO
structure AstroIo :> ASTRO_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroIo`](../str/AstroIo.md) | I/O, FITS, XML, and JSON boundary adapters for `lib/astro`. | [lib/astro/io/astro\_io.sml](../../../../lib/astro/io/astro_io.sml) |

I/O, FITS, XML, and JSON boundary adapters for `lib/astro`:
IERS EOP [`ByteSource`](../../io/str/ByteSource.md) readers, CCSDS OMM XML/JSON parsers, FITS WCS header
conversion, IVOA MOC 2.0 JSON/FITS codecs, photometry [`FitsArray`](../str/FitsArray.md)/[`FitsTable`](../str/FitsTable.md)
conversions, and astrometric quad-index FITS persistence.

## Contents

[IERS EOP Stream Parsers](#iers-eop-stream-parsers) &middot;
[CCSDS OMM XML &amp; JSON Parsers](#ccsds-omm-xml--json-parsers) &middot;
[FITS WCS Adapters](#fits-wcs-adapters) &middot;
[IVOA MOC 2.0 JSON &amp; FITS Codecs](#ivoa-moc-20-json--fits-codecs) &middot;
[Photometry FITS Conversions](#photometry-fits-conversions) &middot;
[Plate-Solving Quad-Index FITS Codecs](#plate-solving-quad-index-fits-codecs)

## Interface

<pre>
signature ASTRO_IO =
sig
  val <a href="#val-parseiersfinals2000a">parseIersFinals2000A</a> : AstroError.limits -&gt; ByteSource.source -&gt; AstroTime.eop_table
  val <a href="#val-parseierseopc04">parseIersEopc04</a> : AstroError.limits -&gt; ByteSource.source -&gt; AstroTime.eop_table
  val <a href="#val-parseommxml">parseOmmXml</a> : Xml.document -&gt; AstroOrbit.gp_elements list
  val <a href="#val-parseommjson">parseOmmJson</a> : Json.value -&gt; AstroOrbit.gp_elements list
  val <a href="#val-wcsfromfitsheader">wcsFromFitsHeader</a> : {
    <a href="#fld-wcsfromfitsheader.header">header</a> : Fits.header,
    <a href="#fld-wcsfromfitsheader.alt">alt</a> : char option,
    <a href="#fld-wcsfromfitsheader.docopt">docOpt</a> : Fits.document option
  } -&gt; Wcs.t
  val <a href="#val-wcstofitsheader">wcsToFitsHeader</a> : {<a href="#fld-wcstofitsheader.wcs">wcs</a> : Wcs.t, <a href="#fld-wcstofitsheader.alt">alt</a> : char option} -&gt; Fits.header
  val <a href="#val-smocfromjson">smocFromJson</a> : AstroError.limits -&gt; Json.value -&gt; AstroMoc.smoc
  val <a href="#val-smoctojson">smocToJson</a> : AstroMoc.smoc -&gt; Json.value
  val <a href="#val-smocfromfits">smocFromFits</a> : Fits.hdu -&gt; AstroMoc.smoc
  val <a href="#val-smoctofits">smocToFits</a> : AstroMoc.smoc -&gt; Fits.hdu
  val <a href="#val-fitsarraytoimage2d">fitsArrayToImage2d</a> : FitsArray.t -&gt; AstroPhot.image2d
  val <a href="#val-image2dtofitsarray">image2dToFitsArray</a> : AstroPhot.image2d -&gt; FitsArray.t
  val <a href="#val-segmaptofitsarray">segMapToFitsArray</a> : AstroPhot.seg_map -&gt; FitsArray.t
  val <a href="#val-sourcestofitstable">sourcesToFitsTable</a> : AstroPhot.source vector -&gt; FitsTable.t
  val <a href="#val-writequadindex">writeQuadIndex</a> : AstroSolve.quad_index * ByteSink.sink -&gt; unit
  val <a href="#val-readquadindex">readQuadIndex</a> : AstroError.limits -&gt; ByteSource.source -&gt; AstroSolve.quad_index
  val <a href="#val-readastrometrynetindex">readAstrometryNetIndex</a> : AstroError.limits -&gt; ByteSource.source -&gt; AstroSolve.quad_index
  val <a href="#val-catalogfromfitstable">catalogFromFitsTable</a> : {
    <a href="#fld-catalogfromfitstable.table">table</a> : FitsTable.t,
    <a href="#fld-catalogfromfitstable.racol">raCol</a> : string,
    <a href="#fld-catalogfromfitstable.deccol">decCol</a> : string,
    <a href="#fld-catalogfromfitstable.magcol">magCol</a> : string,
    <a href="#fld-catalogfromfitstable.idcolopt">idColOpt</a> : string option
  } -&gt; AstroSolve.catalog_star vector
end
</pre>

## IERS EOP Stream Parsers

### <a name="val-parseiersfinals2000a"></a>`parseIersFinals2000A`

```sml
val parseIersFinals2000A : AstroError.limits -> ByteSource.source -> AstroTime.eop_table
```

`parseIersFinals2000A lim src` parses USNO/IERS finals2000A.all records from `src`.

### <a name="val-parseierseopc04"></a>`parseIersEopc04`

```sml
val parseIersEopc04 : AstroError.limits -> ByteSource.source -> AstroTime.eop_table
```

`parseIersEopc04 lim src` parses IERS `EOP 14/20 C04` tables from `src`.

## CCSDS OMM XML &amp; JSON Parsers

### <a name="val-parseommxml"></a>`parseOmmXml`

```sml
val parseOmmXml : Xml.document -> AstroOrbit.gp_elements list
```

`parseOmmXml doc` parses CCSDS OMM XML (`<omm>`) orbital elements from `doc`.

### <a name="val-parseommjson"></a>`parseOmmJson`

```sml
val parseOmmJson : Json.value -> AstroOrbit.gp_elements list
```

`parseOmmJson v` parses CCSDS/CelesTrak OMM JSON object or array from `v`.

## FITS WCS Adapters

### <a name="val-wcsfromfitsheader"></a>`wcsFromFitsHeader`

```sml
val wcsFromFitsHeader : {
  header : Fits.header,
  alt : char option,
  docOpt : Fits.document option
} -> Wcs.t
```

`wcsFromFitsHeader {header, alt, docOpt}` parses a primary or alternating WCS from a [`Fits.header`](../sig/FITS.md#type-header).

Uses `alt = NONE` for primary or `SOME #"A"..#"Z"` for alternating WCS, resolving `-TAB` and `CPDIS`/`D2IM` extensions from `docOpt`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcsfromfitsheader.header"></a>`header` | `Fits.header` |  |
| <a name="fld-wcsfromfitsheader.alt"></a>`alt` | `char option` |  |
| <a name="fld-wcsfromfitsheader.docopt"></a>`docOpt` | `Fits.document option` |  |

### <a name="val-wcstofitsheader"></a>`wcsToFitsHeader`

```sml
val wcsToFitsHeader : {wcs : Wcs.t, alt : char option} -> Fits.header
```

`wcsToFitsHeader {wcs, alt}` emits canonical FITS WCS header cards as a [`Fits.header`](../sig/FITS.md#type-header).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcstofitsheader.wcs"></a>`wcs` | `Wcs.t` |  |
| <a name="fld-wcstofitsheader.alt"></a>`alt` | `char option` |  |

## IVOA MOC 2.0 JSON &amp; FITS Codecs

### <a name="val-smocfromjson"></a>`smocFromJson`

```sml
val smocFromJson : AstroError.limits -> Json.value -> AstroMoc.smoc
```

`smocFromJson lim v` parses an IVOA MOC 2.0 JSON object via `lib/json`.

### <a name="val-smoctojson"></a>`smocToJson`

```sml
val smocToJson : AstroMoc.smoc -> Json.value
```

`smocToJson m` serializes `m` as an IVOA MOC 2.0 [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-smocfromfits"></a>`smocFromFits`

```sml
val smocFromFits : Fits.hdu -> AstroMoc.smoc
```

`smocFromFits hdu` decodes an IVOA MOC 2.0 FITS `BINTABLE` (`NUNIQ` column).

### <a name="val-smoctofits"></a>`smocToFits`

```sml
val smocToFits : AstroMoc.smoc -> Fits.hdu
```

`smocToFits m` encodes `m` as an IVOA MOC 2.0 FITS `BINTABLE` HDU.

## Photometry FITS Conversions

### <a name="val-fitsarraytoimage2d"></a>`fitsArrayToImage2d`

```sml
val fitsArrayToImage2d : FitsArray.t -> AstroPhot.image2d
```

`fitsArrayToImage2d arr` extracts a 2D physical [`AstroPhot.image2d`](../../astro/sig/ASTRO_PHOT.md#type-image2d) from a 2D [`FitsArray.t`](../sig/FITS_ARRAY.md#type-t).

### <a name="val-image2dtofitsarray"></a>`image2dToFitsArray`

```sml
val image2dToFitsArray : AstroPhot.image2d -> FitsArray.t
```

`image2dToFitsArray img` wraps a 2D [`AstroPhot.image2d`](../../astro/sig/ASTRO_PHOT.md#type-image2d) as an `F64` [`FitsArray.t`](../sig/FITS_ARRAY.md#type-t).

### <a name="val-segmaptofitsarray"></a>`segMapToFitsArray`

```sml
val segMapToFitsArray : AstroPhot.seg_map -> FitsArray.t
```

`segMapToFitsArray seg` wraps a 2D [`AstroPhot.seg_map`](../../astro/sig/ASTRO_PHOT.md#type-seg_map) as an `I32` [`FitsArray.t`](../sig/FITS_ARRAY.md#type-t).

### <a name="val-sourcestofitstable"></a>`sourcesToFitsTable`

```sml
val sourcesToFitsTable : AstroPhot.source vector -> FitsTable.t
```

`sourcesToFitsTable srcs` converts detected `AstroPhot.source vector` into a standard [`FitsTable.t`](../sig/FITS_TABLE.md#type-t).

## Plate-Solving Quad-Index FITS Codecs

### <a name="val-writequadindex"></a>`writeQuadIndex`

```sml
val writeQuadIndex : AstroSolve.quad_index * ByteSink.sink -> unit
```

`writeQuadIndex (idx, sink)` serializes a Rune quad index as a portable FITS `BINTABLE` file to `sink`.

### <a name="val-readquadindex"></a>`readQuadIndex`

```sml
val readQuadIndex : AstroError.limits -> ByteSource.source -> AstroSolve.quad_index
```

`readQuadIndex lim src` reads a Rune quad index from `src`.

### <a name="val-readastrometrynetindex"></a>`readAstrometryNetIndex`

```sml
val readAstrometryNetIndex : AstroError.limits -> ByteSource.source -> AstroSolve.quad_index
```

`readAstrometryNetIndex lim src` loads an upstream astrometry.net FITS index (`STARS`/`QUADS`/`CODES` and `KDTREE_*`) from `src`.

### <a name="val-catalogfromfitstable"></a>`catalogFromFitsTable`

```sml
val catalogFromFitsTable : {
  table : FitsTable.t,
  raCol : string,
  decCol : string,
  magCol : string,
  idColOpt : string option
} -> AstroSolve.catalog_star vector
```

`catalogFromFitsTable {table, raCol, decCol, magCol, idColOpt}` extracts an `AstroSolve.catalog_star vector` from a [`FitsTable.t`](../sig/FITS_TABLE.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-catalogfromfitstable.table"></a>`table` | `FitsTable.t` |  |
| <a name="fld-catalogfromfitstable.racol"></a>`raCol` | `string` |  |
| <a name="fld-catalogfromfitstable.deccol"></a>`decCol` | `string` |  |
| <a name="fld-catalogfromfitstable.magcol"></a>`magCol` | `string` |  |
| <a name="fld-catalogfromfitstable.idcolopt"></a>`idColOpt` | `string option` |  |

---

<sub>Generated by runedoc from lib/astro/io/astro\_io\_sig.sml; do not edit.</sub>
