# signature GEO_PACKAGE

[Geospatial SQLite Containers and PROJ Database](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_PACKAGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/gis/sqlite/geopackage\_sig.sml](../../../../lib/gis/sqlite/geopackage_sig.sml) |

## Synopsis

```sml
signature GEO_PACKAGE
structure GeoPackage :> GEO_PACKAGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoPackage`](../str/GeoPackage.md) | OGC GeoPackage 1.3/1.4 vector, spatial index, and tile pyramid container built over lib/sqlite and lib/gis (docs/plans/lib/gis.md, M12). | [lib/gis/sqlite/geopackage.sml](../../../../lib/gis/sqlite/geopackage.sml) |

OGC GeoPackage 1.3/1.4 vector, spatial index, and tile pyramid container
built over `lib/sqlite` and `lib/gis`.

## Contents

[Constants and lifecycle](#constants-and-lifecycle) &middot;
[Spatial reference systems and metadata](#spatial-reference-systems-and-metadata) &middot;
[Vector feature tables](#vector-feature-tables) &middot;
[Tile pyramid tables](#tile-pyramid-tables)

## Interface

<pre>
signature GEO_PACKAGE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-col_type">col_type</a> =
      <a href="#con-coltext">ColText</a>
    | <a href="#con-colinteger">ColInteger</a>
    | <a href="#con-colreal">ColReal</a>
    | <a href="#con-colblob">ColBlob</a>
    | <a href="#con-colboolean">ColBoolean</a>
  type <a href="#type-column_def">column_def</a> = {
    <a href="#fld-column_def.name">name</a> : string,
    <a href="#fld-column_def.coltype">colType</a> : col_type,
    <a href="#fld-column_def.notnull">notNull</a> : bool
  }
  datatype <a href="#type-property_value">property_value</a> =
      <a href="#con-propnull">PropNull</a>
    | <a href="#con-proptext">PropText</a> of string
    | <a href="#con-propint">PropInt</a> of Int64.int
    | <a href="#con-propreal">PropReal</a> of real
    | <a href="#con-propblob">PropBlob</a> of Word8Vector.vector
    | <a href="#con-propbool">PropBool</a> of bool
  type <a href="#type-srs_entry">srs_entry</a> = {
    <a href="#fld-srs_entry.srsname">srsName</a> : string,
    <a href="#fld-srs_entry.srsid">srsId</a> : int,
    <a href="#fld-srs_entry.organization">organization</a> : string,
    <a href="#fld-srs_entry.organizationcoordsysid">organizationCoordsysId</a> : int,
    <a href="#fld-srs_entry.definition">definition</a> : string,
    <a href="#fld-srs_entry.description">description</a> : string option,
    <a href="#fld-srs_entry.definition12063">definition12063</a> : string option
  }
  type <a href="#type-content_entry">content_entry</a> = {
    <a href="#fld-content_entry.tablename">tableName</a> : string,
    <a href="#fld-content_entry.datatype">dataType</a> : string,
    <a href="#fld-content_entry.identifier">identifier</a> : string option,
    <a href="#fld-content_entry.description">description</a> : string,
    <a href="#fld-content_entry.lastchange">lastChange</a> : string,
    <a href="#fld-content_entry.bounds">bounds</a> : GeoGeom.bbox option,
    <a href="#fld-content_entry.srsid">srsId</a> : int option
  }
  type <a href="#type-geometry_column">geometry_column</a> = {
    <a href="#fld-geometry_column.tablename">tableName</a> : string,
    <a href="#fld-geometry_column.columnname">columnName</a> : string,
    <a href="#fld-geometry_column.geometrytypename">geometryTypeName</a> : string,
    <a href="#fld-geometry_column.srsid">srsId</a> : int,
    <a href="#fld-geometry_column.hasz">hasZ</a> : bool,
    <a href="#fld-geometry_column.hasm">hasM</a> : bool
  }
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.fid">fid</a> : Int64.int,
    <a href="#fld-feature.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-feature.properties">properties</a> : (string * property_value) list
  }
  type <a href="#type-feature_table_spec">feature_table_spec</a> = {
    <a href="#fld-feature_table_spec.tablename">tableName</a> : string,
    <a href="#fld-feature_table_spec.fidcolumn">fidColumn</a> : string,
    <a href="#fld-feature_table_spec.geomcolumn">geomColumn</a> : string,
    <a href="#fld-feature_table_spec.geometrytype">geometryType</a> : string,
    <a href="#fld-feature_table_spec.srsid">srsId</a> : int,
    <a href="#fld-feature_table_spec.hasz">hasZ</a> : bool,
    <a href="#fld-feature_table_spec.hasm">hasM</a> : bool,
    <a href="#fld-feature_table_spec.columns">columns</a> : column_def list,
    <a href="#fld-feature_table_spec.spatialindex">spatialIndex</a> : bool
  }
  type <a href="#type-tile_matrix_set">tile_matrix_set</a> = {
    <a href="#fld-tile_matrix_set.tablename">tableName</a> : string,
    <a href="#fld-tile_matrix_set.srsid">srsId</a> : int,
    <a href="#fld-tile_matrix_set.bounds">bounds</a> : GeoGeom.bbox
  }
  type <a href="#type-tile_matrix">tile_matrix</a> = {
    <a href="#fld-tile_matrix.tablename">tableName</a> : string,
    <a href="#fld-tile_matrix.zoomlevel">zoomLevel</a> : int,
    <a href="#fld-tile_matrix.matrixwidth">matrixWidth</a> : int,
    <a href="#fld-tile_matrix.matrixheight">matrixHeight</a> : int,
    <a href="#fld-tile_matrix.tilewidth">tileWidth</a> : int,
    <a href="#fld-tile_matrix.tileheight">tileHeight</a> : int,
    <a href="#fld-tile_matrix.pixelxsize">pixelXSize</a> : real,
    <a href="#fld-tile_matrix.pixelysize">pixelYSize</a> : real
  }
  val <a href="#val-applicationid">applicationId</a> : int
  val <a href="#val-userversion14">userVersion14</a> : int
  val <a href="#val-create">create</a> : string -&gt; t
  val <a href="#val-createwithlimits">createWithLimits</a> : GisLimits.limits -&gt; string -&gt; t
  val <a href="#val-openfile">openFile</a> : string -&gt; t
  val <a href="#val-openfilereadonly">openFileReadOnly</a> : string -&gt; t
  val <a href="#val-openwithlimits">openWithLimits</a> : GisLimits.limits -&gt; {<a href="#fld-openwithlimits.path">path</a> : string, <a href="#fld-openwithlimits.readonly">readOnly</a> : bool} -&gt; t
  val <a href="#val-openmemory">openMemory</a> : unit -&gt; t
  val <a href="#val-fromdb">fromDb</a> : Sqlite.db -&gt; t
  val <a href="#val-fromdbwithlimits">fromDbWithLimits</a> : GisLimits.limits -&gt; Sqlite.db -&gt; t
  val <a href="#val-db">db</a> : t -&gt; Sqlite.db
  val <a href="#val-limits">limits</a> : t -&gt; GisLimits.limits
  val <a href="#val-close">close</a> : t -&gt; unit
  val <a href="#val-withfile">withFile</a> : string -&gt; (t -&gt; 'a) -&gt; 'a
  val <a href="#val-withmemory">withMemory</a> : (t -&gt; 'a) -&gt; 'a
  val <a href="#val-registerogcfunctions">registerOgcFunctions</a> : GisLimits.limits -&gt; Sqlite.db -&gt; unit
  val <a href="#val-getsrs">getSrs</a> : t * int -&gt; srs_entry option
  val <a href="#val-upsertsrs">upsertSrs</a> : t * srs_entry -&gt; unit
  val <a href="#val-ensurecrs">ensureCrs</a> : t * Crs.t -&gt; int
  val <a href="#val-listcontents">listContents</a> : t -&gt; content_entry list
  val <a href="#val-getcontent">getContent</a> : t * string -&gt; content_entry option
  val <a href="#val-listgeometrycolumns">listGeometryColumns</a> : t -&gt; geometry_column list
  val <a href="#val-hasspatialindex">hasSpatialIndex</a> : t * string * string -&gt; bool
  val <a href="#val-createfeaturetable">createFeatureTable</a> : t * feature_table_spec -&gt; unit
  val <a href="#val-createspatialindex">createSpatialIndex</a> : t * string * string -&gt; unit
  val <a href="#val-insertfeature">insertFeature</a> : t * string * {
    <a href="#fld-insertfeature.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-insertfeature.properties">properties</a> : (string * property_value) list
  } -&gt; Int64.int
  val <a href="#val-insertfeatures">insertFeatures</a> : t * string * {
    <a href="#fld-insertfeatures.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-insertfeatures.properties">properties</a> : (string * property_value) list
  } list -&gt; Int64.int list
  val <a href="#val-updatefeature">updateFeature</a> : t * string * Int64.int * {
    <a href="#fld-updatefeature.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-updatefeature.properties">properties</a> : (string * property_value) list
  } -&gt; unit
  val <a href="#val-deletefeature">deleteFeature</a> : t * string * Int64.int -&gt; unit
  val <a href="#val-getfeature">getFeature</a> : t * string * Int64.int -&gt; feature option
  val <a href="#val-featurecount">featureCount</a> : t * string -&gt; int
  val <a href="#val-queryall">queryAll</a> : t * string -&gt; feature list
  val <a href="#val-querybbox">queryBbox</a> : t * string * GeoGeom.bbox -&gt; feature list
  val <a href="#val-foldfeatures">foldFeatures</a> : t * string * (feature * 'a -&gt; 'a) * 'a -&gt; 'a
  val <a href="#val-createtilepyramid">createTilePyramid</a> : t * {
    <a href="#fld-createtilepyramid.tablename">tableName</a> : string,
    <a href="#fld-createtilepyramid.srsid">srsId</a> : int,
    <a href="#fld-createtilepyramid.bounds">bounds</a> : GeoGeom.bbox,
    <a href="#fld-createtilepyramid.tilewidth">tileWidth</a> : int,
    <a href="#fld-createtilepyramid.tileheight">tileHeight</a> : int,
    <a href="#fld-createtilepyramid.matrices">matrices</a> : {
      zoomLevel : int,
      matrixWidth : int,
      matrixHeight : int,
      pixelXSize : real,
      pixelYSize : real
    } list
  } -&gt; unit
  val <a href="#val-gettilematrixset">getTileMatrixSet</a> : t * string -&gt; tile_matrix_set option
  val <a href="#val-listtilematrices">listTileMatrices</a> : t * string -&gt; tile_matrix list
  val <a href="#val-listzoomlevels">listZoomLevels</a> : t * string -&gt; int list
  val <a href="#val-puttile">putTile</a> : t * string * {<a href="#fld-puttile.zoom">zoom</a> : int, <a href="#fld-puttile.col">col</a> : int, <a href="#fld-puttile.row">row</a> : int, <a href="#fld-puttile.data">data</a> : Word8Vector.vector} -&gt; unit
  val <a href="#val-gettile">getTile</a> : t * string * {<a href="#fld-gettile.zoom">zoom</a> : int, <a href="#fld-gettile.col">col</a> : int, <a href="#fld-gettile.row">row</a> : int} -&gt; Word8Vector.vector option
  val <a href="#val-deletetile">deleteTile</a> : t * string * {<a href="#fld-deletetile.zoom">zoom</a> : int, <a href="#fld-deletetile.col">col</a> : int, <a href="#fld-deletetile.row">row</a> : int} -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

An open OGC GeoPackage database handle.

### <a name="type-col_type"></a>`col_type`

```sml
datatype col_type =
    ColText
  | ColInteger
  | ColReal
  | ColBlob
  | ColBoolean
```

Column types supported for user-defined GeoPackage feature attributes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coltext"></a>`ColText` |  |  |
| <a name="con-colinteger"></a>`ColInteger` |  |  |
| <a name="con-colreal"></a>`ColReal` |  |  |
| <a name="con-colblob"></a>`ColBlob` |  |  |
| <a name="con-colboolean"></a>`ColBoolean` |  |  |

### <a name="type-column_def"></a>`column_def`

```sml
type column_def = {
  name : string,
  colType : col_type,
  notNull : bool
}
```

Definition of a non-geometry attribute column on a feature table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column_def.name"></a>`name` | `string` |  |
| <a name="fld-column_def.coltype"></a>`colType` | `col_type` |  |
| <a name="fld-column_def.notnull"></a>`notNull` | `bool` |  |

### <a name="type-property_value"></a>`property_value`

```sml
datatype property_value =
    PropNull
  | PropText of string
  | PropInt of Int64.int
  | PropReal of real
  | PropBlob of Word8Vector.vector
  | PropBool of bool
```

Typed attribute value stored in or read from a GeoPackage feature row.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-propnull"></a>`PropNull` |  |  |
| <a name="con-proptext"></a>`PropText` | `string` |  |
| <a name="con-propint"></a>`PropInt` | `Int64.int` |  |
| <a name="con-propreal"></a>`PropReal` | `real` |  |
| <a name="con-propblob"></a>`PropBlob` | `Word8Vector.vector` |  |
| <a name="con-propbool"></a>`PropBool` | `bool` |  |

### <a name="type-srs_entry"></a>`srs_entry`

```sml
type srs_entry = {
  srsName : string,
  srsId : int,
  organization : string,
  organizationCoordsysId : int,
  definition : string,
  description : string option,
  definition12063 : string option
}
```

Entry in the `gpkg_spatial_ref_sys` catalog table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-srs_entry.srsname"></a>`srsName` | `string` |  |
| <a name="fld-srs_entry.srsid"></a>`srsId` | `int` |  |
| <a name="fld-srs_entry.organization"></a>`organization` | `string` |  |
| <a name="fld-srs_entry.organizationcoordsysid"></a>`organizationCoordsysId` | `int` |  |
| <a name="fld-srs_entry.definition"></a>`definition` | `string` |  |
| <a name="fld-srs_entry.description"></a>`description` | `string option` |  |
| <a name="fld-srs_entry.definition12063"></a>`definition12063` | `string option` |  |

### <a name="type-content_entry"></a>`content_entry`

```sml
type content_entry = {
  tableName : string,
  dataType : string,
  identifier : string option,
  description : string,
  lastChange : string,
  bounds : GeoGeom.bbox option,
  srsId : int option
}
```

Entry in the `gpkg_contents` metadata table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-content_entry.tablename"></a>`tableName` | `string` |  |
| <a name="fld-content_entry.datatype"></a>`dataType` | `string` |  |
| <a name="fld-content_entry.identifier"></a>`identifier` | `string option` |  |
| <a name="fld-content_entry.description"></a>`description` | `string` |  |
| <a name="fld-content_entry.lastchange"></a>`lastChange` | `string` |  |
| <a name="fld-content_entry.bounds"></a>`bounds` | `GeoGeom.bbox option` |  |
| <a name="fld-content_entry.srsid"></a>`srsId` | `int option` |  |

### <a name="type-geometry_column"></a>`geometry_column`

```sml
type geometry_column = {
  tableName : string,
  columnName : string,
  geometryTypeName : string,
  srsId : int,
  hasZ : bool,
  hasM : bool
}
```

Entry in the `gpkg_geometry_columns` catalog table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geometry_column.tablename"></a>`tableName` | `string` |  |
| <a name="fld-geometry_column.columnname"></a>`columnName` | `string` |  |
| <a name="fld-geometry_column.geometrytypename"></a>`geometryTypeName` | `string` |  |
| <a name="fld-geometry_column.srsid"></a>`srsId` | `int` |  |
| <a name="fld-geometry_column.hasz"></a>`hasZ` | `bool` |  |
| <a name="fld-geometry_column.hasm"></a>`hasM` | `bool` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  fid : Int64.int,
  geometry : GeoGeom.t option,
  properties : (string * property_value) list
}
```

Feature row decoded from a GeoPackage vector feature table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.fid"></a>`fid` | `Int64.int` |  |
| <a name="fld-feature.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-feature.properties"></a>`properties` | `(string * property_value) list` |  |

### <a name="type-feature_table_spec"></a>`feature_table_spec`

```sml
type feature_table_spec = {
  tableName : string,
  fidColumn : string,
  geomColumn : string,
  geometryType : string,
  srsId : int,
  hasZ : bool,
  hasM : bool,
  columns : column_def list,
  spatialIndex : bool
}
```

Specification for creating a GeoPackage vector feature table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature_table_spec.tablename"></a>`tableName` | `string` |  |
| <a name="fld-feature_table_spec.fidcolumn"></a>`fidColumn` | `string` |  |
| <a name="fld-feature_table_spec.geomcolumn"></a>`geomColumn` | `string` |  |
| <a name="fld-feature_table_spec.geometrytype"></a>`geometryType` | `string` |  |
| <a name="fld-feature_table_spec.srsid"></a>`srsId` | `int` |  |
| <a name="fld-feature_table_spec.hasz"></a>`hasZ` | `bool` |  |
| <a name="fld-feature_table_spec.hasm"></a>`hasM` | `bool` |  |
| <a name="fld-feature_table_spec.columns"></a>`columns` | `column_def list` |  |
| <a name="fld-feature_table_spec.spatialindex"></a>`spatialIndex` | `bool` |  |

### <a name="type-tile_matrix_set"></a>`tile_matrix_set`

```sml
type tile_matrix_set = {
  tableName : string,
  srsId : int,
  bounds : GeoGeom.bbox
}
```

Entry in `gpkg_tile_matrix_set` describing a tile pyramid extent.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile_matrix_set.tablename"></a>`tableName` | `string` |  |
| <a name="fld-tile_matrix_set.srsid"></a>`srsId` | `int` |  |
| <a name="fld-tile_matrix_set.bounds"></a>`bounds` | `GeoGeom.bbox` |  |

### <a name="type-tile_matrix"></a>`tile_matrix`

```sml
type tile_matrix = {
  tableName : string,
  zoomLevel : int,
  matrixWidth : int,
  matrixHeight : int,
  tileWidth : int,
  tileHeight : int,
  pixelXSize : real,
  pixelYSize : real
}
```

Entry in `gpkg_tile_matrix` describing a single zoom level grid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile_matrix.tablename"></a>`tableName` | `string` |  |
| <a name="fld-tile_matrix.zoomlevel"></a>`zoomLevel` | `int` |  |
| <a name="fld-tile_matrix.matrixwidth"></a>`matrixWidth` | `int` |  |
| <a name="fld-tile_matrix.matrixheight"></a>`matrixHeight` | `int` |  |
| <a name="fld-tile_matrix.tilewidth"></a>`tileWidth` | `int` |  |
| <a name="fld-tile_matrix.tileheight"></a>`tileHeight` | `int` |  |
| <a name="fld-tile_matrix.pixelxsize"></a>`pixelXSize` | `real` |  |
| <a name="fld-tile_matrix.pixelysize"></a>`pixelYSize` | `real` |  |

## Constants and lifecycle

### <a name="val-applicationid"></a>`applicationId`

```sml
val applicationId : int
```

SQLite `application_id` for OGC GeoPackage 1.2+ (`0x47504B47`, `"GPKG"`).

**Example** `GeoPackage.applicationId = 0x47504B47`

### <a name="val-userversion14"></a>`userVersion14`

```sml
val userVersion14 : int
```

SQLite `user_version` for OGC GeoPackage 1.4 (`10400`).

**Example** `GeoPackage.userVersion14 = 10400`

### <a name="val-create"></a>`create`

```sml
val create : string -> t
```

`create path` creates a GeoPackage 1.4 database at `path` with core tables and OGC scalar functions.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on I/O or schema errors.

### <a name="val-createwithlimits"></a>`createWithLimits`

```sml
val createWithLimits : GisLimits.limits -> string -> t
```

`createWithLimits lim path` creates a GeoPackage 1.4 database at `path` enforcing `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid limits or I/O errors.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> t
```

`openFile path` opens an existing GeoPackage database at `path` for reading and writing.

Registers the five OGC R-tree trigger functions (`ST_MinX`, `ST_MaxX`, `ST_MinY`, `ST_MaxY`, `ST_IsEmpty`).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid GeoPackage headers or missing catalog tables; [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open errors.

### <a name="val-openfilereadonly"></a>`openFileReadOnly`

```sml
val openFileReadOnly : string -> t
```

`openFileReadOnly path` opens an existing GeoPackage database at `path` in read-only mode.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open or format errors.

### <a name="val-openwithlimits"></a>`openWithLimits`

```sml
val openWithLimits : GisLimits.limits -> {path : string, readOnly : bool} -> t
```

`openWithLimits lim {path, readOnly}` opens an existing GeoPackage under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid headers, limits, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwithlimits.path"></a>`path` | `string` |  |
| <a name="fld-openwithlimits.readonly"></a>`readOnly` | `bool` |  |

### <a name="val-openmemory"></a>`openMemory`

```sml
val openMemory : unit -> t
```

`openMemory ()` creates an in-memory GeoPackage 1.4 database with core tables and OGC scalar functions.

**Example** `let val g = GeoPackage.openMemory () val ok = isSome (GeoPackage.getSrs (g, 4326)) in GeoPackage.close g; ok end`

### <a name="val-fromdb"></a>`fromDb`

```sml
val fromDb : Sqlite.db -> t
```

`fromDb conn` wraps an open [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) handle as a GeoPackage and registers the OGC scalar functions.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `conn` carries a non-GeoPackage non-zero `application_id`.

### <a name="val-fromdbwithlimits"></a>`fromDbWithLimits`

```sml
val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t
```

`fromDbWithLimits lim conn` wraps `conn` as a GeoPackage under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid limits or non-GeoPackage `application_id`.

### <a name="val-db"></a>`db`

```sml
val db : t -> Sqlite.db
```

`db gpkg` returns the underlying [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) connection.

### <a name="val-limits"></a>`limits`

```sml
val limits : t -> GisLimits.limits
```

`limits gpkg` returns the [`GisLimits.limits`](../../gis/sig/GIS_LIMITS.md#type-limits) configured on `gpkg`.

### <a name="val-close"></a>`close`

```sml
val close : t -> unit
```

`close gpkg` closes the underlying SQLite connection.

### <a name="val-withfile"></a>`withFile`

```sml
val withFile : string -> (t -> 'a) -> 'a
```

`withFile path f` opens `path`, runs `f gpkg`, and closes `gpkg` on return or raise.

### <a name="val-withmemory"></a>`withMemory`

```sml
val withMemory : (t -> 'a) -> 'a
```

`withMemory f` creates an in-memory GeoPackage, runs `f gpkg`, and closes it on exit.

### <a name="val-registerogcfunctions"></a>`registerOgcFunctions`

```sml
val registerOgcFunctions : GisLimits.limits -> Sqlite.db -> unit
```

`registerOgcFunctions lim conn` registers `ST_MinX`, `ST_MaxX`, `ST_MinY`, `ST_MaxY`, and `ST_IsEmpty` on `conn`.

## Spatial reference systems and metadata

### <a name="val-getsrs"></a>`getSrs`

```sml
val getSrs : t * int -> srs_entry option
```

`getSrs (gpkg, srsId)` looks up `srsId` in `gpkg_spatial_ref_sys`.

### <a name="val-upsertsrs"></a>`upsertSrs`

```sml
val upsertSrs : t * srs_entry -> unit
```

`upsertSrs (gpkg, entry)` inserts or updates `entry` in `gpkg_spatial_ref_sys`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on constraint or write errors.

### <a name="val-ensurecrs"></a>`ensureCrs`

```sml
val ensureCrs : t * Crs.t -> int
```

`ensureCrs (gpkg, crs)` ensures `crs` is recorded in `gpkg_spatial_ref_sys` and returns its `srs_id`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on database write errors.

### <a name="val-listcontents"></a>`listContents`

```sml
val listContents : t -> content_entry list
```

`listContents gpkg` returns all rows from `gpkg_contents`.

### <a name="val-getcontent"></a>`getContent`

```sml
val getContent : t * string -> content_entry option
```

`getContent (gpkg, tableName)` returns the `gpkg_contents` entry for `tableName`, if present.

### <a name="val-listgeometrycolumns"></a>`listGeometryColumns`

```sml
val listGeometryColumns : t -> geometry_column list
```

`listGeometryColumns gpkg` returns all rows from `gpkg_geometry_columns`.

### <a name="val-hasspatialindex"></a>`hasSpatialIndex`

```sml
val hasSpatialIndex : t * string * string -> bool
```

`hasSpatialIndex (gpkg, tableName, geomCol)` returns `true` iff an `rtree_<table>_<geom>` index is registered.

## Vector feature tables

### <a name="val-createfeaturetable"></a>`createFeatureTable`

```sml
val createFeatureTable : t * feature_table_spec -> unit
```

`createFeatureTable (gpkg, spec)` creates a feature table, registers metadata, and optionally creates an R-tree index.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid identifiers or schema conflicts.

### <a name="val-createspatialindex"></a>`createSpatialIndex`

```sml
val createSpatialIndex : t * string * string -> unit
```

`createSpatialIndex (gpkg, tableName, geomCol)` creates OGC 1.4 R-tree virtual table and triggers for `tableName`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) if the table or column is missing.

### <a name="val-insertfeature"></a>`insertFeature`

```sml
val insertFeature : t * string * {
  geometry : GeoGeom.t option,
  properties : (string * property_value) list
} -> Int64.int
```

`insertFeature (gpkg, tableName, feat)` inserts one feature and returns its assigned `fid`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on SRID mismatch or invalid data; [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-insertfeature.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-insertfeature.properties"></a>`properties` | `(string * property_value) list` |  |

### <a name="val-insertfeatures"></a>`insertFeatures`

```sml
val insertFeatures : t * string * {
  geometry : GeoGeom.t option,
  properties : (string * property_value) list
} list -> Int64.int list
```

`insertFeatures (gpkg, tableName, feats)` inserts `feats` inside a transaction and returns assigned `fid`s.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on SRID mismatch or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-insertfeatures.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-insertfeatures.properties"></a>`properties` | `(string * property_value) list` |  |

### <a name="val-updatefeature"></a>`updateFeature`

```sml
val updateFeature : t * string * Int64.int * {
  geometry : GeoGeom.t option,
  properties : (string * property_value) list
} -> unit
```

`updateFeature (gpkg, tableName, fid, feat)` updates geometry and properties for `fid`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on SRID mismatch, missing row, or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-updatefeature.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-updatefeature.properties"></a>`properties` | `(string * property_value) list` |  |

### <a name="val-deletefeature"></a>`deleteFeature`

```sml
val deleteFeature : t * string * Int64.int -> unit
```

`deleteFeature (gpkg, tableName, fid)` deletes feature `fid` from `tableName`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on missing table or SQL errors.

### <a name="val-getfeature"></a>`getFeature`

```sml
val getFeature : t * string * Int64.int -> feature option
```

`getFeature (gpkg, tableName, fid)` retrieves a single feature by `fid`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on corrupt geometry blobs or exceeded limits.

### <a name="val-featurecount"></a>`featureCount`

```sml
val featureCount : t * string -> int
```

`featureCount (gpkg, tableName)` returns the number of rows in `tableName`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) if `tableName` is not a registered feature table.

### <a name="val-queryall"></a>`queryAll`

```sml
val queryAll : t * string -> feature list
```

`queryAll (gpkg, tableName)` decodes and returns all features from `tableName`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on corrupt geometry blobs or exceeded limits.

### <a name="val-querybbox"></a>`queryBbox`

```sml
val queryBbox : t * string * GeoGeom.bbox -> feature list
```

`queryBbox (gpkg, tableName, bbox)` returns features intersecting `bbox`, using `rtree_*` when present.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on corrupt geometry blobs or exceeded limits.

### <a name="val-foldfeatures"></a>`foldFeatures`

```sml
val foldFeatures : t * string * (feature * 'a -> 'a) * 'a -> 'a
```

`foldFeatures (gpkg, tableName, f, init)` folds over all features in `tableName` in `O(1)` memory.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on corrupt geometry blobs or exceeded limits.

## Tile pyramid tables

### <a name="val-createtilepyramid"></a>`createTilePyramid`

```sml
val createTilePyramid : t * {
  tableName : string,
  srsId : int,
  bounds : GeoGeom.bbox,
  tileWidth : int,
  tileHeight : int,
  matrices : {
    zoomLevel : int,
    matrixWidth : int,
    matrixHeight : int,
    pixelXSize : real,
    pixelYSize : real
  } list
} -> unit
```

`createTilePyramid (gpkg, spec)` creates a GeoPackage tile pyramid table and matrix metadata.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid spec or schema conflicts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createtilepyramid.tablename"></a>`tableName` | `string` |  |
| <a name="fld-createtilepyramid.srsid"></a>`srsId` | `int` |  |
| <a name="fld-createtilepyramid.bounds"></a>`bounds` | `GeoGeom.bbox` |  |
| <a name="fld-createtilepyramid.tilewidth"></a>`tileWidth` | `int` |  |
| <a name="fld-createtilepyramid.tileheight"></a>`tileHeight` | `int` |  |
| <a name="fld-createtilepyramid.matrices"></a>`matrices` | `{ zoomLevel : int, matrixWidth : int, matrixHeight : int, pixelXSize : real, pixelYSize : real } list` |  |

### <a name="val-gettilematrixset"></a>`getTileMatrixSet`

```sml
val getTileMatrixSet : t * string -> tile_matrix_set option
```

`getTileMatrixSet (gpkg, tableName)` returns the `gpkg_tile_matrix_set` entry for `tableName`.

### <a name="val-listtilematrices"></a>`listTileMatrices`

```sml
val listTileMatrices : t * string -> tile_matrix list
```

`listTileMatrices (gpkg, tableName)` returns all `gpkg_tile_matrix` entries for `tableName` ordered by zoom.

### <a name="val-listzoomlevels"></a>`listZoomLevels`

```sml
val listZoomLevels : t * string -> int list
```

`listZoomLevels (gpkg, tableName)` returns sorted zoom levels configured for tile pyramid `tableName`.

### <a name="val-puttile"></a>`putTile`

```sml
val putTile : t * string * {zoom : int, col : int, row : int, data : Word8Vector.vector} -> unit
```

`putTile (gpkg, tableName, tile)` inserts or replaces tile bytes at `(zoom, col, row)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if tile bytes exceed [`limits`](#val-limits); [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puttile.zoom"></a>`zoom` | `int` |  |
| <a name="fld-puttile.col"></a>`col` | `int` |  |
| <a name="fld-puttile.row"></a>`row` | `int` |  |
| <a name="fld-puttile.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-gettile"></a>`getTile`

```sml
val getTile : t * string * {zoom : int, col : int, row : int} -> Word8Vector.vector option
```

`getTile (gpkg, tableName, {zoom, col, row})` fetches tile bytes at `(zoom, col, row)`, if present.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if decoded tile exceeds [`limits`](#val-limits).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gettile.zoom"></a>`zoom` | `int` |  |
| <a name="fld-gettile.col"></a>`col` | `int` |  |
| <a name="fld-gettile.row"></a>`row` | `int` |  |

### <a name="val-deletetile"></a>`deleteTile`

```sml
val deleteTile : t * string * {zoom : int, col : int, row : int} -> unit
```

`deleteTile (gpkg, tableName, {zoom, col, row})` deletes the tile at `(zoom, col, row)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deletetile.zoom"></a>`zoom` | `int` |  |
| <a name="fld-deletetile.col"></a>`col` | `int` |  |
| <a name="fld-deletetile.row"></a>`row` | `int` |  |

## See also

`WKB`, `CRS`, [`MB_TILES`](../sig/MB_TILES.md), [`SPATIA_LITE`](../sig/SPATIA_LITE.md)

---

<sub>Generated by runedoc from lib/gis/sqlite/geopackage\_sig.sml; do not edit.</sub>
