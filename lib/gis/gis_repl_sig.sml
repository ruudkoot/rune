(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `lib/gis` geometries, CRSs, projections, grids, cells, and spatial indices.

   Pretty-printers are registered for `GeoGeom.geom`, `Crs.t`, `Proj.t`,
   `Proj.shift_grid`, `GeoPrepared.t`, `S2Cell.t`, `H3.t`, `'a GeoIndex.t`,
   and `'a GeoIndex.sphere_index`.

   When `lib/gis` is loaded in `rune-repl`, `GisRepl` automatically installs
   custom pretty-printers via `PrettyRepl`. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Geospatial and GIS

   Equivalents: `Shapely` `__repr__` / WKT REPL display; `pyproj` `CRS.__repr__` /
   `Transformer.__repr__`. *)
signature GIS_REPL =
sig
  (* Formatting options controlling coordinate precision, truncation, width, SRID display, and detail lines. *)
  type print_options = {
    precision : int,
    maxCoords : int,
    maxWidth : int,
    showSrid : bool,
    showDetails : bool
  }

  (* Default print options (`precision = 6`, `maxCoords = 16`, `maxWidth = 80`, `showSrid = true`, `showDetails = true`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL GIS print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyGeoGeom depth args g` formats `GeoGeom.t` as a `Compiler.pretty` tree. *)
  val prettyGeoGeom : int -> unit -> GeoGeom.t -> Compiler.pretty

  (* `prettyGeom depth args g` formats `GeoGeom.geom` for `Compiler.addPrettyPrinter`. *)
  val prettyGeom : int -> unit -> GeoGeom.geom -> Compiler.pretty

  (* `prettyCrs depth args crs` formats `Crs.t` for `Compiler.addPrettyPrinter`. *)
  val prettyCrs : int -> unit -> Crs.t -> Compiler.pretty

  (* `prettyProj depth args tr` formats `Proj.t` for `Compiler.addPrettyPrinter`. *)
  val prettyProj : int -> unit -> Proj.t -> Compiler.pretty

  (* `prettyShiftGrid depth args grid` formats `Proj.shift_grid` for `Compiler.addPrettyPrinter`. *)
  val prettyShiftGrid : int -> unit -> Proj.shift_grid -> Compiler.pretty

  (* `prettyPrepared depth args p` formats `GeoPrepared.t` for `Compiler.addPrettyPrinter`. *)
  val prettyPrepared : int -> unit -> GeoPrepared.t -> Compiler.pretty

  (* `prettyS2Cell depth args cell` formats `S2Cell.t` for `Compiler.addPrettyPrinter`. *)
  val prettyS2Cell : int -> unit -> S2Cell.t -> Compiler.pretty

  (* `prettyH3 depth args idx` formats `H3.t` for `Compiler.addPrettyPrinter`. *)
  val prettyH3 : int -> unit -> H3.t -> Compiler.pretty

  (* `prettyGeoIndex depth showVal idx` formats `'a GeoIndex.t` for `Compiler.addPrettyPrinter`. *)
  val prettyGeoIndex : int -> ('a * int -> Compiler.pretty) -> 'a GeoIndex.t -> Compiler.pretty

  (* `prettySphereIndex depth showVal idx` formats `'a GeoIndex.sphere_index` for `Compiler.addPrettyPrinter`. *)
  val prettySphereIndex : int -> ('a * int -> Compiler.pretty) -> 'a GeoIndex.sphere_index -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/gis`. *)
  val installPrinters : unit -> unit
end
