# signature PROJ_DB

[Geospatial SQLite Containers and PROJ Database](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **PROJ_DB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/gis/sqlite/proj\_db\_sig.sml](../../../../lib/gis/sqlite/proj_db_sig.sml) |

## Synopsis

```sml
signature PROJ_DB
structure ProjDb :> PROJ_DB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ProjDb`](../str/ProjDb.md) | Read-only query interface over standard PROJ proj.db SQLite catalogs, loading EPSG/ESRI/IAU CRSs into Crs.t and Crs.registry (docs/plans/lib/gis.md, M12). | [lib/gis/sqlite/proj\_db.sml](../../../../lib/gis/sqlite/proj_db.sml) |

Read-only query interface over standard PROJ proj.db SQLite catalogs,
loading EPSG/ESRI/IAU CRSs into [`Crs.t`](../../gis/sig/CRS.md#type-t) and [`Crs.registry`](../../gis/sig/CRS.md#type-registry).

## Contents

[Lifecycle](#lifecycle) &middot;
[Catalog queries and CRS loading](#catalog-queries-and-crs-loading)

## Interface

<pre>
signature PROJ_DB =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-authority_summary">authority_summary</a> = {
    <a href="#fld-authority_summary.authority">authority</a> : string,
    <a href="#fld-authority_summary.crscount">crsCount</a> : int
  }
  type <a href="#type-crs_record">crs_record</a> = {
    <a href="#fld-crs_record.authority">authority</a> : string,
    <a href="#fld-crs_record.code">code</a> : int,
    <a href="#fld-crs_record.name">name</a> : string,
    <a href="#fld-crs_record.crstype">crsType</a> : string,
    <a href="#fld-crs_record.deprecated">deprecated</a> : bool
  }
  val <a href="#val-openfile">openFile</a> : string -&gt; t
  val <a href="#val-openwithlimits">openWithLimits</a> : GisLimits.limits -&gt; string -&gt; t
  val <a href="#val-fromdb">fromDb</a> : Sqlite.db -&gt; t
  val <a href="#val-fromdbwithlimits">fromDbWithLimits</a> : GisLimits.limits -&gt; Sqlite.db -&gt; t
  val <a href="#val-db">db</a> : t -&gt; Sqlite.db
  val <a href="#val-limits">limits</a> : t -&gt; GisLimits.limits
  val <a href="#val-close">close</a> : t -&gt; unit
  val <a href="#val-withfile">withFile</a> : string -&gt; (t -&gt; 'a) -&gt; 'a
  val <a href="#val-loadcrs">loadCrs</a> : t * string * int -&gt; Crs.t option
  val <a href="#val-loadepsg">loadEpsg</a> : t * int -&gt; Crs.t option
  val <a href="#val-loadallintoregistry">loadAllIntoRegistry</a> : t * Crs.registry -&gt; Crs.registry
  val <a href="#val-loadallwithoptions">loadAllWithOptions</a> : {
    <a href="#fld-loadallwithoptions.includedeprecated">includeDeprecated</a> : bool,
    <a href="#fld-loadallwithoptions.authorities">authorities</a> : string list option
  } -&gt; t * Crs.registry -&gt; Crs.registry
  val <a href="#val-listauthorities">listAuthorities</a> : t -&gt; authority_summary list
  val <a href="#val-searchbyname">searchByName</a> : t * string -&gt; crs_record list
  val <a href="#val-listcrs">listCrs</a> : t * {
    <a href="#fld-listcrs.authority">authority</a> : string option,
    <a href="#fld-listcrs.includedeprecated">includeDeprecated</a> : bool,
    <a href="#fld-listcrs.limit">limit</a> : int option
  } -&gt; crs_record list
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

An open read-only PROJ proj.db catalog handle.

### <a name="type-authority_summary"></a>`authority_summary`

```sml
type authority_summary = {
  authority : string,
  crsCount : int
}
```

Summary count of non-deprecated CRSs grouped by authority namespace.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-authority_summary.authority"></a>`authority` | `string` |  |
| <a name="fld-authority_summary.crscount"></a>`crsCount` | `int` |  |

### <a name="type-crs_record"></a>`crs_record`

```sml
type crs_record = {
  authority : string,
  code : int,
  name : string,
  crsType : string,
  deprecated : bool
}
```

Lightweight catalog entry returned by [`searchByName`](#val-searchbyname) and [`listCrs`](#val-listcrs).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crs_record.authority"></a>`authority` | `string` |  |
| <a name="fld-crs_record.code"></a>`code` | `int` |  |
| <a name="fld-crs_record.name"></a>`name` | `string` |  |
| <a name="fld-crs_record.crstype"></a>`crsType` | `string` |  |
| <a name="fld-crs_record.deprecated"></a>`deprecated` | `bool` |  |

## Lifecycle

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> t
```

`openFile path` opens an existing PROJ proj.db SQLite file at `path` in read-only mode.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `path` lacks core PROJ tables; [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open errors.

### <a name="val-openwithlimits"></a>`openWithLimits`

```sml
val openWithLimits : GisLimits.limits -> string -> t
```

`openWithLimits lim path` opens a PROJ proj.db file at `path` enforcing resource limits `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid limits, missing tables, or I/O errors.

### <a name="val-fromdb"></a>`fromDb`

```sml
val fromDb : Sqlite.db -> t
```

`fromDb conn` wraps an already-open [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) containing a PROJ proj.db schema.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if required PROJ tables (`ellipsoid`, `geodetic_datum`, `geodetic_crs`, `projected_crs`) are absent.

### <a name="val-fromdbwithlimits"></a>`fromDbWithLimits`

```sml
val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t
```

`fromDbWithLimits lim conn` wraps `conn` as a [`ProjDb`](../str/ProjDb.md) handle under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid limits or missing PROJ schema tables.

### <a name="val-db"></a>`db`

```sml
val db : t -> Sqlite.db
```

`db pdb` returns the underlying [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) connection.

### <a name="val-limits"></a>`limits`

```sml
val limits : t -> GisLimits.limits
```

`limits pdb` returns the [`GisLimits.limits`](../../gis/sig/GIS_LIMITS.md#type-limits) configured on `pdb`.

### <a name="val-close"></a>`close`

```sml
val close : t -> unit
```

`close pdb` closes the underlying SQLite connection if owned by this handle.

### <a name="val-withfile"></a>`withFile`

```sml
val withFile : string -> (t -> 'a) -> 'a
```

`withFile path f` opens `path` read-only, runs `f pdb`, and closes `pdb` on exit.

## Catalog queries and CRS loading

### <a name="val-loadcrs"></a>`loadCrs`

```sml
val loadCrs : t * string * int -> Crs.t option
```

`loadCrs (pdb, authority, code)` resolves `(authority, code)` (e.g. `("EPSG", 4326)`) into a [`Crs.t`](../../gis/sig/CRS.md#type-t).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed PROJ metadata; [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on SQL errors.

### <a name="val-loadepsg"></a>`loadEpsg`

```sml
val loadEpsg : t * int -> Crs.t option
```

`loadEpsg (pdb, code)` is `loadCrs (pdb, "EPSG", code)`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on malformed metadata or SQL errors.

### <a name="val-loadallintoregistry"></a>`loadAllIntoRegistry`

```sml
val loadAllIntoRegistry : t * Crs.registry -> Crs.registry
```

`loadAllIntoRegistry (pdb, reg)` loads all non-deprecated CRSs from `pdb` and registers them in `reg`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on exceeded limits or malformed metadata; [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on SQL errors.

### <a name="val-loadallwithoptions"></a>`loadAllWithOptions`

```sml
val loadAllWithOptions : {
  includeDeprecated : bool,
  authorities : string list option
} -> t * Crs.registry -> Crs.registry
```

`loadAllWithOptions opts (pdb, reg)` loads matching CRSs from `pdb` into `reg` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on exceeded limits, malformed metadata, or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadallwithoptions.includedeprecated"></a>`includeDeprecated` | `bool` |  |
| <a name="fld-loadallwithoptions.authorities"></a>`authorities` | `string list option` |  |

### <a name="val-listauthorities"></a>`listAuthorities`

```sml
val listAuthorities : t -> authority_summary list
```

`listAuthorities pdb` returns distinct authority names and CRS counts from `pdb`.

### <a name="val-searchbyname"></a>`searchByName`

```sml
val searchByName : t * string -> crs_record list
```

`searchByName (pdb, substring)` performs a case-insensitive substring search over CRS names in `pdb`.

### <a name="val-listcrs"></a>`listCrs`

```sml
val listCrs : t * {
  authority : string option,
  includeDeprecated : bool,
  limit : int option
} -> crs_record list
```

`listCrs (pdb, opts)` lists CRS catalog summaries filtered by authority and deprecation flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listcrs.authority"></a>`authority` | `string option` |  |
| <a name="fld-listcrs.includedeprecated"></a>`includeDeprecated` | `bool` |  |
| <a name="fld-listcrs.limit"></a>`limit` | `int option` |  |

## See also

`CRS`, `PROJ`, `GEODESY`

---

<sub>Generated by runedoc from lib/gis/sqlite/proj\_db\_sig.sml; do not edit.</sub>
