# signature KML

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **KML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/kml\_sig.sml](../../../../lib/gis/io/kml_sig.sml) |

## Synopsis

```sml
signature KML
structure Kml :> KML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Kml`](../str/Kml.md) | OGC KML 2.2 and compressed KMZ reader, writer, and GeoGeom converter (docs/plans/lib/gis.md, M10). | [lib/gis/io/kml.sml](../../../../lib/gis/io/kml.sml) |

OGC KML 2.2 and compressed KMZ reader, writer, and [`GeoGeom`](../../gis/str/GeoGeom.md) converter for `lib/gis/io`.

## Interface

<pre>
signature KML =
sig
  type <a href="#type-style_line">style_line</a> = {
    <a href="#fld-style_line.color">color</a> : string option,
    <a href="#fld-style_line.width">width</a> : real option
  }
  type <a href="#type-style_poly">style_poly</a> = {
    <a href="#fld-style_poly.color">color</a> : string option,
    <a href="#fld-style_poly.fill">fill</a> : bool option,
    <a href="#fld-style_poly.outline">outline</a> : bool option
  }
  type <a href="#type-style_icon">style_icon</a> = {
    <a href="#fld-style_icon.color">color</a> : string option,
    <a href="#fld-style_icon.scale">scale</a> : real option,
    <a href="#fld-style_icon.href">href</a> : string option
  }
  type <a href="#type-style">style</a> = {
    <a href="#fld-style.id">id</a> : string option,
    <a href="#fld-style.linestyle">lineStyle</a> : style_line option,
    <a href="#fld-style.polystyle">polyStyle</a> : style_poly option,
    <a href="#fld-style.iconstyle">iconStyle</a> : style_icon option
  }
  type <a href="#type-style_map">style_map</a> = {
    <a href="#fld-style_map.id">id</a> : string option,
    <a href="#fld-style_map.normalurl">normalUrl</a> : string option,
    <a href="#fld-style_map.highlighturl">highlightUrl</a> : string option
  }
  datatype <a href="#type-altitude_mode">altitude_mode</a> =
      <a href="#con-clamptoground">ClampToGround</a>
    | <a href="#con-relativetoground">RelativeToGround</a>
    | <a href="#con-absolute">Absolute</a>
    | <a href="#con-clamptoseafloor">ClampToSeaFloor</a>
    | <a href="#con-relativetoseafloor">RelativeToSeaFloor</a>
  datatype <a href="#type-kml_geom">kml_geom</a> =
      <a href="#con-kmlpoint">KmlPoint</a> of {
        <a href="#fld-kmlpoint.coord">coord</a> : GeoGeom.coord,
        <a href="#fld-kmlpoint.extrude">extrude</a> : bool,
        <a href="#fld-kmlpoint.altitudemode">altitudeMode</a> : altitude_mode option
      }
    | <a href="#con-kmllinestring">KmlLineString</a> of {
        <a href="#fld-kmllinestring.coords">coords</a> : GeoGeom.coord vector,
        <a href="#fld-kmllinestring.extrude">extrude</a> : bool,
        <a href="#fld-kmllinestring.tessellate">tessellate</a> : bool,
        <a href="#fld-kmllinestring.altitudemode">altitudeMode</a> : altitude_mode option
      }
    | <a href="#con-kmlpolygon">KmlPolygon</a> of {
        <a href="#fld-kmlpolygon.outer">outer</a> : GeoGeom.coord vector,
        <a href="#fld-kmlpolygon.inner">inner</a> : GeoGeom.coord vector vector,
        <a href="#fld-kmlpolygon.extrude">extrude</a> : bool,
        <a href="#fld-kmlpolygon.tessellate">tessellate</a> : bool,
        <a href="#fld-kmlpolygon.altitudemode">altitudeMode</a> : altitude_mode option
      }
    | <a href="#con-kmlmultigeometry">KmlMultiGeometry</a> of kml_geom list
  type <a href="#type-simple_data">simple_data</a> = {
    <a href="#fld-simple_data.name">name</a> : string,
    <a href="#fld-simple_data.value">value</a> : string
  }
  type <a href="#type-data_entry">data_entry</a> = {
    <a href="#fld-data_entry.name">name</a> : string,
    <a href="#fld-data_entry.displayname">displayName</a> : string option,
    <a href="#fld-data_entry.value">value</a> : string
  }
  type <a href="#type-extended_data">extended_data</a> = {
    <a href="#fld-extended_data.data">data</a> : data_entry list,
    <a href="#fld-extended_data.schemadata">schemaData</a> : (string * simple_data list) list
  }
  type <a href="#type-placemark">placemark</a> = {
    <a href="#fld-placemark.id">id</a> : string option,
    <a href="#fld-placemark.name">name</a> : string option,
    <a href="#fld-placemark.description">description</a> : string option,
    <a href="#fld-placemark.visibility">visibility</a> : bool option,
    <a href="#fld-placemark.styleurl">styleUrl</a> : string option,
    <a href="#fld-placemark.inlinestyle">inlineStyle</a> : style option,
    <a href="#fld-placemark.extendeddata">extendedData</a> : extended_data option,
    <a href="#fld-placemark.geometry">geometry</a> : kml_geom option
  }
  datatype <a href="#type-feature">feature</a> =
      <a href="#con-placemark">Placemark</a> of placemark
    | <a href="#con-folder">Folder</a> of {
        <a href="#fld-folder.id">id</a> : string option,
        <a href="#fld-folder.name">name</a> : string option,
        <a href="#fld-folder.description">description</a> : string option,
        <a href="#fld-folder.visibility">visibility</a> : bool option,
        <a href="#fld-folder.openfolder">openFolder</a> : bool option,
        <a href="#fld-folder.styles">styles</a> : style list,
        <a href="#fld-folder.stylemaps">styleMaps</a> : style_map list,
        <a href="#fld-folder.features">features</a> : feature list
      }
    | <a href="#con-document">Document</a> of {
        <a href="#fld-document.id">id</a> : string option,
        <a href="#fld-document.name">name</a> : string option,
        <a href="#fld-document.description">description</a> : string option,
        <a href="#fld-document.styles">styles</a> : style list,
        <a href="#fld-document.stylemaps">styleMaps</a> : style_map list,
        <a href="#fld-document.features">features</a> : feature list
      }
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.styles">styles</a> : style list,
    <a href="#fld-t.stylemaps">styleMaps</a> : style_map list,
    <a href="#fld-t.features">features</a> : feature list
  }
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.limits">limits</a> : GisLimits.limits
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.pretty">pretty</a> : bool,
    <a href="#fld-write_options.writexmldecl">writeXmlDecl</a> : bool
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-parse">parse</a> : string -&gt; t
  val <a href="#val-parsewith">parseWith</a> : parse_options -&gt; string -&gt; t
  val <a href="#val-parsefile">parseFile</a> : string -&gt; t
  val <a href="#val-parsefilewith">parseFileWith</a> : parse_options -&gt; string -&gt; t
  val <a href="#val-fromxmldoc">fromXmlDoc</a> : parse_options -&gt; Xml.document -&gt; t
  val <a href="#val-toxmldoc">toXmlDoc</a> : write_options -&gt; t -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : write_options -&gt; t -&gt; string
  val <a href="#val-writefile">writeFile</a> : string -&gt; t -&gt; unit
  val <a href="#val-writefilewith">writeFileWith</a> : write_options -&gt; string -&gt; t -&gt; unit
  val <a href="#val-fromkmzbytes">fromKmzBytes</a> : Word8Vector.vector -&gt; t
  val <a href="#val-fromkmzbyteswith">fromKmzBytesWith</a> : parse_options -&gt; Word8Vector.vector -&gt; t
  val <a href="#val-fromkmzfile">fromKmzFile</a> : string -&gt; t
  val <a href="#val-fromkmzfilewith">fromKmzFileWith</a> : parse_options -&gt; string -&gt; t
  val <a href="#val-tokmzbytes">toKmzBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-tokmzfile">toKmzFile</a> : string -&gt; t -&gt; unit
  val <a href="#val-kmlgeomtogeogeom">kmlGeomToGeoGeom</a> : kml_geom -&gt; GeoGeom.t
  val <a href="#val-geogeomtokmlgeom">geoGeomToKmlGeom</a> : GeoGeom.t -&gt; kml_geom
  val <a href="#val-togeogeom">toGeoGeom</a> : t -&gt; GeoGeom.t
  val <a href="#val-fromgeogeom">fromGeoGeom</a> : {<a href="#fld-fromgeogeom.name">name</a> : string option} -&gt; GeoGeom.t -&gt; t
  val <a href="#val-tofeatures">toFeatures</a> : t -&gt; GeoGeom.feature list
  val <a href="#val-fromfeatures">fromFeatures</a> : {<a href="#fld-fromfeatures.name">name</a> : string option} -&gt; GeoGeom.feature list -&gt; t
end
</pre>

### <a name="type-style_line"></a>`style_line`

```sml
type style_line = {
  color : string option,
  width : real option
}
```

KML stroke style for linear geometries and polygon outlines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_line.color"></a>`color` | `string option` |  |
| <a name="fld-style_line.width"></a>`width` | `real option` |  |

### <a name="type-style_poly"></a>`style_poly`

```sml
type style_poly = {
  color : string option,
  fill : bool option,
  outline : bool option
}
```

KML fill and outline style for polygon geometries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_poly.color"></a>`color` | `string option` |  |
| <a name="fld-style_poly.fill"></a>`fill` | `bool option` |  |
| <a name="fld-style_poly.outline"></a>`outline` | `bool option` |  |

### <a name="type-style_icon"></a>`style_icon`

```sml
type style_icon = {
  color : string option,
  scale : real option,
  href : string option
}
```

KML icon style for point placemarks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_icon.color"></a>`color` | `string option` |  |
| <a name="fld-style_icon.scale"></a>`scale` | `real option` |  |
| <a name="fld-style_icon.href"></a>`href` | `string option` |  |

### <a name="type-style"></a>`style`

```sml
type style = {
  id : string option,
  lineStyle : style_line option,
  polyStyle : style_poly option,
  iconStyle : style_icon option
}
```

Named or inline KML style definition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style.id"></a>`id` | `string option` |  |
| <a name="fld-style.linestyle"></a>`lineStyle` | `style_line option` |  |
| <a name="fld-style.polystyle"></a>`polyStyle` | `style_poly option` |  |
| <a name="fld-style.iconstyle"></a>`iconStyle` | `style_icon option` |  |

### <a name="type-style_map"></a>`style_map`

```sml
type style_map = {
  id : string option,
  normalUrl : string option,
  highlightUrl : string option
}
```

StyleMap mapping normal and highlight states to style URLs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_map.id"></a>`id` | `string option` |  |
| <a name="fld-style_map.normalurl"></a>`normalUrl` | `string option` |  |
| <a name="fld-style_map.highlighturl"></a>`highlightUrl` | `string option` |  |

### <a name="type-altitude_mode"></a>`altitude_mode`

```sml
datatype altitude_mode =
    ClampToGround
  | RelativeToGround
  | Absolute
  | ClampToSeaFloor
  | RelativeToSeaFloor
```

KML altitude interpretation mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clamptoground"></a>`ClampToGround` |  | Ignore altitude and drape geometry onto terrain. |
| <a name="con-relativetoground"></a>`RelativeToGround` |  | Interpret altitude relative to ground elevation. |
| <a name="con-absolute"></a>`Absolute` |  | Interpret altitude relative to sea level / EGM96. |
| <a name="con-clamptoseafloor"></a>`ClampToSeaFloor` |  | Drape geometry onto the sea floor (`gx:altitudeMode`). |
| <a name="con-relativetoseafloor"></a>`RelativeToSeaFloor` |  | Interpret altitude relative to the sea floor (`gx:altitudeMode`). |

### <a name="type-kml_geom"></a>`kml_geom`

```sml
datatype kml_geom =
    KmlPoint of {
      coord : GeoGeom.coord,
      extrude : bool,
      altitudeMode : altitude_mode option
    }
  | KmlLineString of {
      coords : GeoGeom.coord vector,
      extrude : bool,
      tessellate : bool,
      altitudeMode : altitude_mode option
    }
  | KmlPolygon of {
      outer : GeoGeom.coord vector,
      inner : GeoGeom.coord vector vector,
      extrude : bool,
      tessellate : bool,
      altitudeMode : altitude_mode option
    }
  | KmlMultiGeometry of kml_geom list
```

KML geometry node (`Point`, `LineString`, `Polygon`, or `MultiGeometry`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kmlpoint"></a>`KmlPoint` | `{ coord : GeoGeom.coord, extrude : bool, altitudeMode : altitude_mode option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpoint.coord"></a>`coord` | `GeoGeom.coord` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpoint.extrude"></a>`extrude` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpoint.altitudemode"></a>`altitudeMode` | `altitude_mode option` |  |
| <a name="con-kmllinestring"></a>`KmlLineString` | `{ coords : GeoGeom.coord vector, extrude : bool, tessellate : bool, altitudeMode : altitude_mode option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmllinestring.coords"></a>`coords` | `GeoGeom.coord vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmllinestring.extrude"></a>`extrude` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmllinestring.tessellate"></a>`tessellate` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmllinestring.altitudemode"></a>`altitudeMode` | `altitude_mode option` |  |
| <a name="con-kmlpolygon"></a>`KmlPolygon` | `{ outer : GeoGeom.coord vector, inner : GeoGeom.coord vector vector, extrude : bool, tessellate : bool, altitudeMode : altitude_mode option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpolygon.outer"></a>`outer` | `GeoGeom.coord vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpolygon.inner"></a>`inner` | `GeoGeom.coord vector vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpolygon.extrude"></a>`extrude` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpolygon.tessellate"></a>`tessellate` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kmlpolygon.altitudemode"></a>`altitudeMode` | `altitude_mode option` |  |
| <a name="con-kmlmultigeometry"></a>`KmlMultiGeometry` | `kml_geom list` |  |

### <a name="type-simple_data"></a>`simple_data`

```sml
type simple_data = {
  name : string,
  value : string
}
```

Typed `SimpleData` entry inside a KML `SchemaData` block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simple_data.name"></a>`name` | `string` |  |
| <a name="fld-simple_data.value"></a>`value` | `string` |  |

### <a name="type-data_entry"></a>`data_entry`

```sml
type data_entry = {
  name : string,
  displayName : string option,
  value : string
}
```

Untyped `Data` entry inside a KML `ExtendedData` block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-data_entry.name"></a>`name` | `string` |  |
| <a name="fld-data_entry.displayname"></a>`displayName` | `string option` |  |
| <a name="fld-data_entry.value"></a>`value` | `string` |  |

### <a name="type-extended_data"></a>`extended_data`

```sml
type extended_data = {
  data : data_entry list,
  schemaData : (string * simple_data list) list
}
```

Structured `ExtendedData` attribute payload on a KML placemark.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extended_data.data"></a>`data` | `data_entry list` |  |
| <a name="fld-extended_data.schemadata"></a>`schemaData` | `(string * simple_data list) list` |  |

### <a name="type-placemark"></a>`placemark`

```sml
type placemark = {
  id : string option,
  name : string option,
  description : string option,
  visibility : bool option,
  styleUrl : string option,
  inlineStyle : style option,
  extendedData : extended_data option,
  geometry : kml_geom option
}
```

A KML [`Placemark`](#con-placemark) feature with optional geometry, style, and attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placemark.id"></a>`id` | `string option` |  |
| <a name="fld-placemark.name"></a>`name` | `string option` |  |
| <a name="fld-placemark.description"></a>`description` | `string option` |  |
| <a name="fld-placemark.visibility"></a>`visibility` | `bool option` |  |
| <a name="fld-placemark.styleurl"></a>`styleUrl` | `string option` |  |
| <a name="fld-placemark.inlinestyle"></a>`inlineStyle` | `style option` |  |
| <a name="fld-placemark.extendeddata"></a>`extendedData` | `extended_data option` |  |
| <a name="fld-placemark.geometry"></a>`geometry` | `kml_geom option` |  |

### <a name="type-feature"></a>`feature`

```sml
datatype feature =
    Placemark of placemark
  | Folder of {
      id : string option,
      name : string option,
      description : string option,
      visibility : bool option,
      openFolder : bool option,
      styles : style list,
      styleMaps : style_map list,
      features : feature list
    }
  | Document of {
      id : string option,
      name : string option,
      description : string option,
      styles : style list,
      styleMaps : style_map list,
      features : feature list
    }
```

Hierarchical KML feature container or leaf placemark.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-placemark"></a>`Placemark` | `placemark` |  |
| <a name="con-folder"></a>`Folder` | `{ id : string option, name : string option, description : string option, visibility : bool option, openFolder : bool option, styles : style list, styleMaps : style_map list, features : feature list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.id"></a>`id` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.description"></a>`description` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.visibility"></a>`visibility` | `bool option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.openfolder"></a>`openFolder` | `bool option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.styles"></a>`styles` | `style list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.stylemaps"></a>`styleMaps` | `style_map list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-folder.features"></a>`features` | `feature list` |  |
| <a name="con-document"></a>`Document` | `{ id : string option, name : string option, description : string option, styles : style list, styleMaps : style_map list, features : feature list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-document.id"></a>`id` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-document.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-document.description"></a>`description` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-document.styles"></a>`styles` | `style list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-document.stylemaps"></a>`styleMaps` | `style_map list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-document.features"></a>`features` | `feature list` |  |

### <a name="type-t"></a>`t`

```sml
type t = {
  styles : style list,
  styleMaps : style_map list,
  features : feature list
}
```

Complete parsed KML document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.styles"></a>`styles` | `style list` |  |
| <a name="fld-t.stylemaps"></a>`styleMaps` | `style_map list` |  |
| <a name="fld-t.features"></a>`features` | `feature list` |  |

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  limits : GisLimits.limits
}
```

Options controlling KML/KMZ parsing and resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.limits"></a>`limits` | `GisLimits.limits` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  pretty : bool,
  writeXmlDecl : bool
}
```

Options controlling KML XML serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.pretty"></a>`pretty` | `bool` |  |
| <a name="fld-write_options.writexmldecl"></a>`writeXmlDecl` | `bool` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default parser options enforcing [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Example** `#maxNestingDepth (#limits defaultParseOptions) = 64`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options emitting compact XML with an XML declaration.

**Example** `#writeXmlDecl defaultWriteOptions`

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty KML document.

**Example** `length (#features empty) = 0`

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse xml` parses an OGC KML 2.2 XML string using [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `length (#features (parse "<kml xmlns=\"http://www.opengis.net/kml/2.2\"><Document/></kml>")) = 1`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : parse_options -> string -> t
```

`parseWith opts xml` parses a KML XML string under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : string -> t
```

`parseFile path` reads and parses a `.kml` file from `path` under [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed XML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-parsefilewith"></a>`parseFileWith`

```sml
val parseFileWith : parse_options -> string -> t
```

`parseFileWith opts path` reads and parses a `.kml` file from `path` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed XML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-fromxmldoc"></a>`fromXmlDoc`

```sml
val fromXmlDoc : parse_options -> Xml.document -> t
```

`fromXmlDoc opts doc` decodes a KML document from a parsed [`Xml.document`](../../xml/sig/XML.md#type-document).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-toxmldoc"></a>`toXmlDoc`

```sml
val toXmlDoc : write_options -> t -> Xml.document
```

`toXmlDoc opts kml` serializes `kml` into an [`Xml.document`](../../xml/sig/XML.md#type-document).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString kml` serializes `kml` to KML 2.2 XML text using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Example** `String.isSubstring "<kml" (toString empty)`

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : write_options -> t -> string
```

`toStringWith opts kml` serializes `kml` to KML 2.2 XML text according to `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> t -> unit
```

`writeFile path kml` atomically writes `toString kml` to `path`.

### <a name="val-writefilewith"></a>`writeFileWith`

```sml
val writeFileWith : write_options -> string -> t -> unit
```

`writeFileWith opts path kml` atomically writes `toStringWith opts kml` to `path`.

### <a name="val-fromkmzbytes"></a>`fromKmzBytes`

```sml
val fromKmzBytes : Word8Vector.vector -> t
```

`fromKmzBytes bytes` extracts the root `.kml` entry from a compressed `.kmz` archive under [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded` on invalid KMZ or zip bombs.

### <a name="val-fromkmzbyteswith"></a>`fromKmzBytesWith`

```sml
val fromKmzBytesWith : parse_options -> Word8Vector.vector -> t
```

`fromKmzBytesWith opts bytes` extracts and parses the root `.kml` entry from `.kmz` bytes under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-fromkmzfile"></a>`fromKmzFile`

```sml
val fromKmzFile : string -> t
```

`fromKmzFile path` reads and parses a `.kmz` archive from `path` under [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid KMZ/KML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-fromkmzfilewith"></a>`fromKmzFileWith`

```sml
val fromKmzFileWith : parse_options -> string -> t
```

`fromKmzFileWith opts path` reads and parses a `.kmz` archive from `path` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid KMZ/KML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-tokmzbytes"></a>`toKmzBytes`

```sml
val toKmzBytes : t -> Word8Vector.vector
```

`toKmzBytes kml` packages `kml` as "doc.kml" inside a compressed `.kmz` ZIP archive.

**Example** `length (#features (fromKmzBytes (toKmzBytes (fromGeoGeom {name = SOME "p"} (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))))) = 1`

### <a name="val-tokmzfile"></a>`toKmzFile`

```sml
val toKmzFile : string -> t -> unit
```

`toKmzFile path kml` atomically writes `toKmzBytes kml` to `path`.

### <a name="val-kmlgeomtogeogeom"></a>`kmlGeomToGeoGeom`

```sml
val kmlGeomToGeoGeom : kml_geom -> GeoGeom.t
```

`kmlGeomToGeoGeom kg` converts a KML geometry node to [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) with `srid = SOME 4326`.

### <a name="val-geogeomtokmlgeom"></a>`geoGeomToKmlGeom`

```sml
val geoGeomToKmlGeom : GeoGeom.t -> kml_geom
```

`geoGeomToKmlGeom g` converts a [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) to a [`kml_geom`](#type-kml_geom) node.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `FormatError` on empty or non-finite geometries.

### <a name="val-togeogeom"></a>`toGeoGeom`

```sml
val toGeoGeom : t -> GeoGeom.t
```

`toGeoGeom kml` flattens all placemark geometries in `kml` into a [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) (`srid = SOME 4326`).

### <a name="val-fromgeogeom"></a>`fromGeoGeom`

```sml
val fromGeoGeom : {name : string option} -> GeoGeom.t -> t
```

`fromGeoGeom {name} g` wraps `g` into a single-placemark KML document.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `FormatError` on empty or invalid coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgeogeom.name"></a>`name` | `string option` |  |

### <a name="val-tofeatures"></a>`toFeatures`

```sml
val toFeatures : t -> GeoGeom.feature list
```

`toFeatures kml` flattens all placemarks in `kml` into `GeoGeom.feature list` (`srid = SOME 4326`).

### <a name="val-fromfeatures"></a>`fromFeatures`

```sml
val fromFeatures : {name : string option} -> GeoGeom.feature list -> t
```

`fromFeatures {name} fs` builds a KML [`Document`](#con-document) containing placemarks for each feature in `fs`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfeatures.name"></a>`name` | `string option` |  |

## See also

`GEO_GEOM`, [`GPX`](../sig/GPX.md), [`GEO_GML`](../sig/GEO_GML.md), `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/kml\_sig.sml; do not edit.</sub>
