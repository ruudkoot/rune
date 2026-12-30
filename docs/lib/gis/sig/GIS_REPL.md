# signature GIS_REPL

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GIS_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/gis/gis\_repl\_sig.sml](../../../../lib/gis/gis_repl_sig.sml) |

## Synopsis

```sml
signature GIS_REPL
structure GisRepl :> GIS_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GisRepl`](../str/GisRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`GeoGeom.geom`](../sig/GEO_GEOM.md#type-geom), [`Crs.t`](../sig/CRS.md#type-t), [`Proj.t`](../sig/PROJ.md#type-t), [`Proj.shift_grid`](../sig/PROJ.md#type-shift_grid), [`GeoPrepared.t`](../sig/GEO_PREPARED.md#type-t), [`S2Cell.t`](../sig/S2_CELL.md#type-t), [`H3.t`](../sig/H3.md#type-t), `'a GeoIndex.t`, and `'a GeoIndex.sphere_index`. | [lib/gis/gis\_repl.sml](../../../../lib/gis/gis_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
`lib/gis` geometries, CRSs, projections, grids, cells, and spatial indices.

Pretty-printers are registered for [`GeoGeom.geom`](../sig/GEO_GEOM.md#type-geom), [`Crs.t`](../sig/CRS.md#type-t), [`Proj.t`](../sig/PROJ.md#type-t),
[`Proj.shift_grid`](../sig/PROJ.md#type-shift_grid), [`GeoPrepared.t`](../sig/GEO_PREPARED.md#type-t), [`S2Cell.t`](../sig/S2_CELL.md#type-t), [`H3.t`](../sig/H3.md#type-t), `'a GeoIndex.t`,
and `'a GeoIndex.sphere_index`.

When `lib/gis` is loaded in `rune-repl`, [`GisRepl`](../str/GisRepl.md) automatically installs
custom pretty-printers via [`PrettyRepl`](../../pretty-repl/str/PrettyRepl.md). In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** `Shapely` `__repr__` / WKT REPL display; `pyproj` `CRS.__repr__` /
`Transformer.__repr__`.

## Interface

<pre>
signature GIS_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxcoords">maxCoords</a> : int,
    <a href="#fld-print_options.maxwidth">maxWidth</a> : int,
    <a href="#fld-print_options.showsrid">showSrid</a> : bool,
    <a href="#fld-print_options.showdetails">showDetails</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-prettygeogeom">prettyGeoGeom</a> : int -&gt; unit -&gt; GeoGeom.t -&gt; Compiler.pretty
  val <a href="#val-prettygeom">prettyGeom</a> : int -&gt; unit -&gt; GeoGeom.geom -&gt; Compiler.pretty
  val <a href="#val-prettycrs">prettyCrs</a> : int -&gt; unit -&gt; Crs.t -&gt; Compiler.pretty
  val <a href="#val-prettyproj">prettyProj</a> : int -&gt; unit -&gt; Proj.t -&gt; Compiler.pretty
  val <a href="#val-prettyshiftgrid">prettyShiftGrid</a> : int -&gt; unit -&gt; Proj.shift_grid -&gt; Compiler.pretty
  val <a href="#val-prettyprepared">prettyPrepared</a> : int -&gt; unit -&gt; GeoPrepared.t -&gt; Compiler.pretty
  val <a href="#val-prettys2cell">prettyS2Cell</a> : int -&gt; unit -&gt; S2Cell.t -&gt; Compiler.pretty
  val <a href="#val-prettyh3">prettyH3</a> : int -&gt; unit -&gt; H3.t -&gt; Compiler.pretty
  val <a href="#val-prettygeoindex">prettyGeoIndex</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a GeoIndex.t -&gt; Compiler.pretty
  val <a href="#val-prettysphereindex">prettySphereIndex</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a GeoIndex.sphere_index -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxCoords : int,
  maxWidth : int,
  showSrid : bool,
  showDetails : bool
}
```

Formatting options controlling coordinate precision, truncation, width, SRID display, and detail lines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxcoords"></a>`maxCoords` | `int` |  |
| <a name="fld-print_options.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="fld-print_options.showsrid"></a>`showSrid` | `bool` |  |
| <a name="fld-print_options.showdetails"></a>`showDetails` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`precision = 6`, `maxCoords = 16`, `maxWidth = 80`, `showSrid = true`, `showDetails = true`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL GIS print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettygeogeom"></a>`prettyGeoGeom`

```sml
val prettyGeoGeom : int -> unit -> GeoGeom.t -> Compiler.pretty
```

`prettyGeoGeom depth args g` formats [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t) as a [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) tree.

### <a name="val-prettygeom"></a>`prettyGeom`

```sml
val prettyGeom : int -> unit -> GeoGeom.geom -> Compiler.pretty
```

`prettyGeom depth args g` formats [`GeoGeom.geom`](../sig/GEO_GEOM.md#type-geom) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycrs"></a>`prettyCrs`

```sml
val prettyCrs : int -> unit -> Crs.t -> Compiler.pretty
```

`prettyCrs depth args crs` formats [`Crs.t`](../sig/CRS.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyproj"></a>`prettyProj`

```sml
val prettyProj : int -> unit -> Proj.t -> Compiler.pretty
```

`prettyProj depth args tr` formats [`Proj.t`](../sig/PROJ.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyshiftgrid"></a>`prettyShiftGrid`

```sml
val prettyShiftGrid : int -> unit -> Proj.shift_grid -> Compiler.pretty
```

`prettyShiftGrid depth args grid` formats [`Proj.shift_grid`](../sig/PROJ.md#type-shift_grid) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyprepared"></a>`prettyPrepared`

```sml
val prettyPrepared : int -> unit -> GeoPrepared.t -> Compiler.pretty
```

`prettyPrepared depth args p` formats [`GeoPrepared.t`](../sig/GEO_PREPARED.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettys2cell"></a>`prettyS2Cell`

```sml
val prettyS2Cell : int -> unit -> S2Cell.t -> Compiler.pretty
```

`prettyS2Cell depth args cell` formats [`S2Cell.t`](../sig/S2_CELL.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyh3"></a>`prettyH3`

```sml
val prettyH3 : int -> unit -> H3.t -> Compiler.pretty
```

`prettyH3 depth args idx` formats [`H3.t`](../sig/H3.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygeoindex"></a>`prettyGeoIndex`

```sml
val prettyGeoIndex : int -> ('a * int -> Compiler.pretty) -> 'a GeoIndex.t -> Compiler.pretty
```

`prettyGeoIndex depth showVal idx` formats `'a GeoIndex.t` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysphereindex"></a>`prettySphereIndex`

```sml
val prettySphereIndex : int -> ('a * int -> Compiler.pretty) -> 'a GeoIndex.sphere_index -> Compiler.pretty
```

`prettySphereIndex depth showVal idx` formats `'a GeoIndex.sphere_index` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for `lib/gis`.

---

<sub>Generated by runedoc from lib/gis/gis\_repl\_sig.sml; do not edit.</sub>
