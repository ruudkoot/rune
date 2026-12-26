(* IVOA Virtual Observatory interchange: VOTable 1.4/1.5 XML parser and writer
   (`TABLEDATA`, `BINARY`, `BINARY2` over `lib/xml`), DS9 and CRTF sky/pixel
   region codecs & point-in-region tests, and spherical KD-tree / HEALPix
   catalog cone-search and cross-matching.

   Area: Science and engineering *)
signature ASTRO_VO =
sig
  (* ---- IVOA VOTable 1.4 / 1.5 ---- *)

  (* VOTable data serialization encoding. *)
  datatype votable_encoding =
      VoTableData (* Inline XML `<TR><TD>...</TD></TR>` cells. *)
    | VoBinary    (* Base64-encoded big-endian `<BINARY>` stream. *)
    | VoBinary2   (* Base64-encoded `<BINARY2>` stream with per-row null bitmask. *)

  (* VOTable `<FIELD>` column metadata (`name`, `datatype`, `arraysize`, `ucd`, `utype`, `unit`, `xtype`). *)
  type votable_field = {
    id : string option,
    name : string,
    datatypeName : string, (* `"boolean"`, `"bit"`, `"unsignedByte"`, `"short"`, `"int"`, `"long"`, `"char"`, `"unicodeChar"`, `"float"`, `"double"`, `"floatComplex"`, `"doubleComplex"`. *)
    arraysize : string option,
    unit : string option,
    ucd : string option,
    utype : string option,
    xtype : string option,
    description : string option
  }

  (* VOTable `<COOSYS>` coordinate-system metadata element. *)
  type votable_coosys = {
    id : string,
    system : string,       (* e.g. `"ICRS"`, `"eq_FK5"`, `"galactic"`. *)
    equinox : string option,
    epoch : string option
  }

  (* Single parsed VOTable `<TABLE>` combining VO metadata with a columnar `FitsTable.t` payload. *)
  type votable_table = {
    id : string option,
    name : string option,
    description : string option,
    fields : votable_field list,
    coosys : votable_coosys list,
    data : FitsTable.t
  }

  (* Complete VOTable XML document containing one or more `<RESOURCE>` tables. *)
  type votable_doc = {
    version : string,
    description : string option,
    tables : votable_table list
  }

  (* `parseVotable lim doc` parses an IVOA VOTable 1.4/1.5 `Xml.document` (`TABLEDATA`, `BINARY`, or `BINARY2`). *)
  val parseVotable : AstroError.limits -> Xml.document -> votable_doc

  (* `parseVotableString lim xmlText` parses UTF-8 VOTable XML text via `lib/xml`. *)
  val parseVotableString : AstroError.limits -> string -> votable_doc

  (* `toVotableXml enc doc` serializes `doc` as a valid IVOA VOTable 1.4 `Xml.document` using encoding `enc`. *)
  val toVotableXml : votable_encoding -> votable_doc -> Xml.document

  (* `fromFitsTable {name, coosys, table}` wraps a `FitsTable.t` into a single-table `votable_table`. *)
  val fromFitsTable : {name : string option, coosys : votable_coosys list, table : FitsTable.t} -> votable_table

  (* ---- DS9 & CRTF Astronomical Regions ---- *)

  (* Region coordinate system tag. *)
  datatype region_coord_sys =
      RegionPixel
    | RegionSky of AstroFrame.frame

  (* 2D geometric shape in pixel or sky coordinates (angles in degrees for sky, pixels for pixel coords). *)
  datatype region_shape =
      RegCircle of {cx : real, cy : real, radius : real}
    | RegEllipse of {cx : real, cy : real, semiMajor : real, semiMinor : real, angleDeg : real}
    | RegBox of {cx : real, cy : real, width : real, height : real, angleDeg : real}
    | RegPolygon of (real * real) list
    | RegAnnulus of {cx : real, cy : real, innerRadius : real, outerRadius : real}
    | RegPoint of {x : real, y : real}
    | RegLine of {x1 : real, y1 : real, x2 : real, y2 : real}
    | RegText of {x : real, y : real, label : string}

  (* Single DS9 / CRTF region item with inclusion/exclusion flag and visual metadata. *)
  type region = {
    coordSys : region_coord_sys,
    shape : region_shape,
    includeRegion : bool,
    color : string option,
    label : string option,
    tag : string option
  }

  (* `parseDs9Regions text` parses a SAOImageDS9 `.reg` file into typed regions. *)
  val parseDs9Regions : string -> region list

  (* `formatDs9Regions regs` formats `regs` as a canonical DS9 `.reg` file string. *)
  val formatDs9Regions : region list -> string

  (* `parseCrtfRegions text` parses a CASA Region Text Format (`.crtf`) file into typed regions. *)
  val parseCrtfRegions : string -> region list

  (* `formatCrtfRegions regs` formats `regs` as a canonical CRTF `.crtf` string. *)
  val formatCrtfRegions : region list -> string

  (* `regionContainsPixel (wcsOpt, reg) (x, y)` tests whether pixel `(x, y)` lies inside `reg` (projecting sky regions through `wcsOpt`). *)
  val regionContainsPixel : Wcs.t option * region -> real * real -> bool

  (* `regionContainsSky (obsCtx, reg) coord` tests whether celestial `coord` lies inside sky region `reg`. *)
  val regionContainsSky : AstroFrame.obs_context * region -> AstroFrame.sky_coord -> bool

  (* ---- Spherical Spatial Index, Cone Search & Catalog Cross-Matching ---- *)

  (* Immutable 3D unit-sphere KD-tree indexing an arbitrary payload catalog `'a`. *)
  type 'a sky_index

  (* Single cross-match pair result between catalog A index `idxA` and catalog B index `idxB`. *)
  type cross_match = {
    idxA : int,
    idxB : int,
    sepRad : real
  }

  (* `buildSkyIndex entries` builds a balanced 3D spherical KD-tree from `(icrsCoord, payload)` vector entries. *)
  val buildSkyIndex : (AstroFrame.sky_coord * 'a) vector -> 'a sky_index

  (* `coneSearch index {center, radius}` returns all `(idx, sepRad, payload)` within angular `radius` of `center`, sorted by ascending separation. *)
  val coneSearch : 'a sky_index -> {center : AstroFrame.sky_coord, radius : AstroConst.angle} -> (int * real * 'a) list

  (* `nearestK index {center, k}` returns the `k` nearest catalog entries to `center`. *)
  val nearestK : 'a sky_index -> {center : AstroFrame.sky_coord, k : int} -> (int * real * 'a) list

  (* `crossMatch {catA, catB, maxSep}` matches each source in `catA` to its nearest neighbor in `catB` within `maxSep`. *)
  val crossMatch : {
    catA : AstroFrame.sky_coord vector,
    catB : AstroFrame.sky_coord vector,
    maxSep : AstroConst.angle
  } -> cross_match vector
end
