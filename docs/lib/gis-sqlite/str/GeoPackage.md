# structure GeoPackage

[Geospatial SQLite Containers and PROJ Database](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoPackage**

|  |  |
| --- | --- |
| Signature | [`GEO_PACKAGE`](../sig/GEO_PACKAGE.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/gis/sqlite/geopackage.sml](../../../../lib/gis/sqlite/geopackage.sml) |

## Synopsis

```sml
structure GeoPackage :> GEO_PACKAGE
```

OGC GeoPackage 1.3/1.4 vector, spatial index, and tile pyramid container
built over lib/sqlite and lib/gis (docs/plans/lib/gis.md, M12).

## Members

What each means is on [`GEO_PACKAGE`](../sig/GEO_PACKAGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`col_type`](../sig/GEO_PACKAGE.md#type-col_type) | `ColText` &#124; `ColInteger` &#124; `ColReal` &#124; `ColBlob` &#124; `ColBoolean` |
| type | [`column_def`](../sig/GEO_PACKAGE.md#type-column_def) | `{colType : col_type, name : string, notNull : bool}` |
| type | [`content_entry`](../sig/GEO_PACKAGE.md#type-content_entry) | `{bounds : {maxX : real, maxY : real, minX : real, minY : real} option, dataType : string, description : string, identifier : string option, lastChange : string, srsId : int option, tableName : string}` |
| type | [`feature`](../sig/GEO_PACKAGE.md#type-feature) | `{fid : Int64.int, geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, properties : (string * property_value) list}` |
| type | [`feature_table_spec`](../sig/GEO_PACKAGE.md#type-feature_table_spec) | `{columns : column_def list, fidColumn : string, geomColumn : string, geometryType : string, hasM : bool, hasZ : bool, spatialIndex : bool, srsId : int, tableName : string}` |
| type | [`geometry_column`](../sig/GEO_PACKAGE.md#type-geometry_column) | `{columnName : string, geometryTypeName : string, hasM : bool, hasZ : bool, srsId : int, tableName : string}` |
| datatype | [`property_value`](../sig/GEO_PACKAGE.md#type-property_value) | `PropNull` &#124; `PropText` &#124; `PropInt` &#124; `PropReal` &#124; `PropBlob` &#124; `PropBool` |
| type | [`srs_entry`](../sig/GEO_PACKAGE.md#type-srs_entry) | `{definition : string, definition12063 : string option, description : string option, organization : string, organizationCoordsysId : int, srsId : int, srsName : string}` |
| type | [`t`](../sig/GEO_PACKAGE.md#type-t) | *a type of its own* |
| type | [`tile_matrix`](../sig/GEO_PACKAGE.md#type-tile_matrix) | `{matrixHeight : int, matrixWidth : int, pixelXSize : real, pixelYSize : real, tableName : string, tileHeight : int, tileWidth : int, zoomLevel : int}` |
| type | [`tile_matrix_set`](../sig/GEO_PACKAGE.md#type-tile_matrix_set) | `{bounds : {maxX : real, maxY : real, minX : real, minY : real}, srsId : int, tableName : string}` |
| val | [`applicationId`](../sig/GEO_PACKAGE.md#val-applicationid) | `int` |
| val | [`close`](../sig/GEO_PACKAGE.md#val-close) | `t -> unit` |
| val | [`create`](../sig/GEO_PACKAGE.md#val-create) | `string -> t` |
| val | [`createFeatureTable`](../sig/GEO_PACKAGE.md#val-createfeaturetable) | `t * feature_table_spec -> unit` |
| val | [`createSpatialIndex`](../sig/GEO_PACKAGE.md#val-createspatialindex) | `t * string * string -> unit` |
| val | [`createTilePyramid`](../sig/GEO_PACKAGE.md#val-createtilepyramid) | `t * {bounds : {maxX : real, maxY : real, minX : real, minY : real}, matrices : {matrixHeight : int, matrixWidth : int, pixelXSize : real, pixelYSize : real, zoomLevel : int} list, srsId : int, tableName : string, tileHeight : int, tileWidth : int} -> unit` |
| val | [`createWithLimits`](../sig/GEO_PACKAGE.md#val-createwithlimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> string -> t` |
| val | [`db`](../sig/GEO_PACKAGE.md#val-db) | `t -> Sqlite.db` |
| val | [`deleteFeature`](../sig/GEO_PACKAGE.md#val-deletefeature) | `t * string * Int64.int -> unit` |
| val | [`deleteTile`](../sig/GEO_PACKAGE.md#val-deletetile) | `t * string * {col : int, row : int, zoom : int} -> unit` |
| val | [`ensureCrs`](../sig/GEO_PACKAGE.md#val-ensurecrs) | `t * Crs.t -> int` |
| val | [`featureCount`](../sig/GEO_PACKAGE.md#val-featurecount) | `t * string -> int` |
| val | [`foldFeatures`](../sig/GEO_PACKAGE.md#val-foldfeatures) | `t * string * (feature * 'a -> 'a) * 'a -> 'a` |
| val | [`fromDb`](../sig/GEO_PACKAGE.md#val-fromdb) | `Sqlite.db -> t` |
| val | [`fromDbWithLimits`](../sig/GEO_PACKAGE.md#val-fromdbwithlimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> Sqlite.db -> t` |
| val | [`getContent`](../sig/GEO_PACKAGE.md#val-getcontent) | `t * string -> content_entry option` |
| val | [`getFeature`](../sig/GEO_PACKAGE.md#val-getfeature) | `t * string * Int64.int -> feature option` |
| val | [`getSrs`](../sig/GEO_PACKAGE.md#val-getsrs) | `t * int -> srs_entry option` |
| val | [`getTile`](../sig/GEO_PACKAGE.md#val-gettile) | `t * string * {col : int, row : int, zoom : int} -> Word8Vector.vector option` |
| val | [`getTileMatrixSet`](../sig/GEO_PACKAGE.md#val-gettilematrixset) | `t * string -> tile_matrix_set option` |
| val | [`hasSpatialIndex`](../sig/GEO_PACKAGE.md#val-hasspatialindex) | `t * string * string -> bool` |
| val | [`insertFeature`](../sig/GEO_PACKAGE.md#val-insertfeature) | `t * string * {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, properties : (string * property_value) list} -> Int64.int` |
| val | [`insertFeatures`](../sig/GEO_PACKAGE.md#val-insertfeatures) | `t * string * {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, properties : (string * property_value) list} list -> Int64.int list` |
| val | [`limits`](../sig/GEO_PACKAGE.md#val-limits) | `t -> {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}` |
| val | [`listContents`](../sig/GEO_PACKAGE.md#val-listcontents) | `t -> content_entry list` |
| val | [`listGeometryColumns`](../sig/GEO_PACKAGE.md#val-listgeometrycolumns) | `t -> geometry_column list` |
| val | [`listTileMatrices`](../sig/GEO_PACKAGE.md#val-listtilematrices) | `t * string -> tile_matrix list` |
| val | [`listZoomLevels`](../sig/GEO_PACKAGE.md#val-listzoomlevels) | `t * string -> int list` |
| val | [`openFile`](../sig/GEO_PACKAGE.md#val-openfile) | `string -> t` |
| val | [`openFileReadOnly`](../sig/GEO_PACKAGE.md#val-openfilereadonly) | `string -> t` |
| val | [`openMemory`](../sig/GEO_PACKAGE.md#val-openmemory) | `unit -> t` |
| val | [`openWithLimits`](../sig/GEO_PACKAGE.md#val-openwithlimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {path : string, readOnly : bool} -> t` |
| val | [`putTile`](../sig/GEO_PACKAGE.md#val-puttile) | `t * string * {col : int, data : Word8Vector.vector, row : int, zoom : int} -> unit` |
| val | [`queryAll`](../sig/GEO_PACKAGE.md#val-queryall) | `t * string -> feature list` |
| val | [`queryBbox`](../sig/GEO_PACKAGE.md#val-querybbox) | `t * string * {maxX : real, maxY : real, minX : real, minY : real} -> feature list` |
| val | [`registerOgcFunctions`](../sig/GEO_PACKAGE.md#val-registerogcfunctions) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> Sqlite.db -> unit` |
| val | [`updateFeature`](../sig/GEO_PACKAGE.md#val-updatefeature) | `t * string * Int64.int * {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, properties : (string * property_value) list} -> unit` |
| val | [`upsertSrs`](../sig/GEO_PACKAGE.md#val-upsertsrs) | `t * srs_entry -> unit` |
| val | [`userVersion14`](../sig/GEO_PACKAGE.md#val-userversion14) | `int` |
| val | [`withFile`](../sig/GEO_PACKAGE.md#val-withfile) | `string -> (t -> 'a) -> 'a` |
| val | [`withMemory`](../sig/GEO_PACKAGE.md#val-withmemory) | `(t -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/gis/sqlite/geopackage.sml; do not edit.</sub>
