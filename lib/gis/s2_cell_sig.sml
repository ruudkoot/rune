(* Bit-exact Google S2 64-bit Hilbert cell hierarchy and S2RegionCoverer
   for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_SPHERE`, `H3`, `GEOHASH`, `TILE_GRID`, `GEO_INDEX` *)
signature S2_CELL =
sig
  (* Opaque 64-bit Google S2 cell identifier (`Word64.word` wrapper). *)
  eqtype t

  (* Region-covering parameters matching Google S2 `S2RegionCoverer`. *)
  type coverer_options = {
    minLevel : int,
    maxLevel : int,
    levelMod : int,
    maxCells : int
  }

  (* Default coverer options (`minLevel = 0`, `maxLevel = 30`, `levelMod = 1`, `maxCells = 8`).

     Example: `#maxCells S2Cell.defaultCovererOptions = 8` *)
  val defaultCovererOptions : coverer_options

  (* ---- Construction and conversions ---- *)

  (* `fromId w` wraps a raw 64-bit `Word64.word` as an `S2Cell.t` after validating it.

     Raises: `GisError.GisError` with `InvalidGridCell` if `w` is not a valid S2 cell ID.

     Example: `S2Cell.id (S2Cell.fromId 0wx1000000000000000) = 0wx1000000000000000` *)
  val fromId : Word64.word -> t

  (* `id cell` returns the underlying 64-bit `Word64.word` S2 cell ID.

     Example: `S2Cell.id (S2Cell.fromToken "1") = 0wx1000000000000000` *)
  val id : t -> Word64.word

  (* `isValidId w` returns `true` iff `w` encodes a valid S2 face `0..5` and level `0..30` sentinel.

     Example: `S2Cell.isValidId 0wx1000000000000000 andalso not (S2Cell.isValidId 0w0)` *)
  val isValidId : Word64.word -> bool

  (* `isValid cell` returns `true` iff `cell` is a valid S2 cell ID.

     Example: `S2Cell.isValid (S2Cell.fromLonLatDeg (0.0, 0.0))` *)
  val isValid : t -> bool

  (* `toToken cell` encodes `cell` as a canonical lowercase hex token with trailing zeros stripped.

     Example: `S2Cell.toToken (S2Cell.fromFaceIJ (0, 0, 0)) = "0000000000000001"` *)
  val toToken : t -> string

  (* `fromToken tok` decodes a hex S2 cell token into an `S2Cell.t`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tok` is empty, invalid hex, or not a valid S2 cell ID.

     Example: `S2Cell.face (S2Cell.fromToken "5") = 2` *)
  val fromToken : string -> t

  (* `fromPoint p` maps unit-sphere point `p` to the containing level-30 leaf `S2Cell.t`.

     Raises: `GisError.GisError` with `InvalidGridCell` on non-finite or zero coordinates.

     Example: `S2Cell.level (S2Cell.fromPoint (GeoSphere.fromLonLatDeg (0.0, 0.0))) = 30` *)
  val fromPoint : GeoSphere.s2_point -> t

  (* `fromLonLatDeg (lonDeg, latDeg)` maps WGS84 degrees to the containing level-30 leaf `S2Cell.t`.

     Raises: `GisError.GisError` with `InvalidGridCell` on non-finite coordinates or `|latDeg| > 90`.

     Example: `S2Cell.toToken (S2Cell.parentAt (1, S2Cell.fromLonLatDeg (0.0, 0.0))) = "14"` *)
  val fromLonLatDeg : real * real -> t

  (* `toPoint cell` returns the unit-sphere center point of `cell`.

     Example: `Real.abs (#x (S2Cell.toPoint (S2Cell.fromToken "1")) - 1.0) < 1.0e~12` *)
  val toPoint : t -> GeoSphere.s2_point

  (* `toLonLatDeg cell` returns the center `(lonDeg, latDeg)` of `cell`.

     Example: `let val (lon, lat) = S2Cell.toLonLatDeg (S2Cell.fromToken "1") in Real.abs lon < 1.0e~12 andalso Real.abs lat < 1.0e~12 end` *)
  val toLonLatDeg : t -> real * real

  (* `fromFaceIJ (face, i, j)` constructs the level-30 leaf cell on `face` (`0..5`) at `(i, j)` in `[0, 2^30 - 1]`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `face`, `i`, or `j` is out of bounds.

     Example: `S2Cell.face (S2Cell.fromFaceIJ (3, 0, 0)) = 3` *)
  val fromFaceIJ : int * int * int -> t

  (* `toFaceIJ cell` returns `{face, i, j, orientation}` for the low corner of `cell`.

     Example: `let val r = S2Cell.toFaceIJ (S2Cell.fromFaceIJ (2, 123, 456)) in #face r = 2 andalso #i r = 123 andalso #j r = 456 end` *)
  val toFaceIJ : t -> {face : int, i : int, j : int, orientation : int}

  (* ---- Projection helpers ---- *)

  (* `stToUV s` applies Google S2's exact quadratic ST-to-UV projection for `s` in `[0, 1]`.

     Example: `Real.== (S2Cell.stToUV 0.5, 0.0)` *)
  val stToUV : real -> real

  (* `uvToST u` applies Google S2's exact square-root UV-to-ST inverse projection for `u` in `[-1, 1]`.

     Example: `Real.== (S2Cell.uvToST 0.0, 0.5)` *)
  val uvToST : real -> real

  (* ---- Inspection and hierarchy ---- *)

  (* `face cell` returns the cube face index `0..5` of `cell`.

     Example: `S2Cell.face (S2Cell.fromLonLatDeg (0.0, 90.0)) = 2` *)
  val face : t -> int

  (* `level cell` returns the hierarchy level `0..30` of `cell`.

     Example: `S2Cell.level (S2Cell.fromToken "1") = 0` *)
  val level : t -> int

  (* `isLeaf cell` returns `true` iff `level cell = 30`.

     Example: `S2Cell.isLeaf (S2Cell.fromLonLatDeg (10.0, 20.0))` *)
  val isLeaf : t -> bool

  (* `isFace cell` returns `true` iff `level cell = 0`.

     Example: `S2Cell.isFace (S2Cell.fromToken "3")` *)
  val isFace : t -> bool

  (* `parent cell` returns the immediate parent cell at `level cell - 1`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `level cell = 0`.

     Example: `S2Cell.toToken (S2Cell.parent (S2Cell.fromToken "14")) = "1"` *)
  val parent : t -> t

  (* `parentAt (lvl, cell)` returns the ancestor of `cell` at level `lvl` (`0 <= lvl <= level cell`).

     Raises: `GisError.GisError` with `InvalidGridCell` if `lvl < 0` or `lvl > level cell`.

     Example: `S2Cell.toToken (S2Cell.parentAt (0, S2Cell.fromToken "14")) = "1"` *)
  val parentAt : int * t -> t

  (* `children cell` returns the 4 child cells of `cell` in Hilbert curve order.

     Raises: `GisError.GisError` with `InvalidGridCell` if `level cell = 30`.

     Example: `Vector.length (S2Cell.children (S2Cell.fromToken "1")) = 4` *)
  val children : t -> t vector

  (* `childBegin cell` returns the first leaf descendant of `cell` along the Hilbert curve.

     Example: `S2Cell.isLeaf (S2Cell.childBegin (S2Cell.fromToken "1"))` *)
  val childBegin : t -> t

  (* `childBeginAt (lvl, cell)` returns the first descendant of `cell` at level `lvl >= level cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `lvl < level cell` or `lvl > 30`. *)
  val childBeginAt : int * t -> t

  (* `childEnd cell` returns the sentinel leaf cell immediately past the last descendant of `cell`. *)
  val childEnd : t -> t

  (* `childEndAt (lvl, cell)` returns the sentinel cell at level `lvl` past the last descendant of `cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `lvl < level cell` or `lvl > 30`. *)
  val childEndAt : int * t -> t

  (* `next cell` advances to the next cell at the same level along the 6-face Hilbert curve, wrapping at face 5.

     Example: `S2Cell.toToken (S2Cell.next (S2Cell.fromToken "1")) = "3"` *)
  val next : t -> t

  (* `prev cell` steps to the previous cell at the same level along the 6-face Hilbert curve, wrapping at face 0.

     Example: `S2Cell.toToken (S2Cell.prev (S2Cell.fromToken "3")) = "1"` *)
  val prev : t -> t

  (* `contains (a, b)` returns `true` iff cell `a` contains or equals cell `b`.

     Example: `S2Cell.contains (S2Cell.fromToken "1", S2Cell.fromToken "14")` *)
  val contains : t * t -> bool

  (* `intersects (a, b)` returns `true` iff cells `a` and `b` overlap (one contains the other). *)
  val intersects : t * t -> bool

  (* ---- Neighbors and geometry ---- *)

  (* `edgeNeighbors cell` returns the 4 edge-adjacent cells at `level cell`.

     Example: `Vector.length (S2Cell.edgeNeighbors (S2Cell.fromToken "14")) = 4` *)
  val edgeNeighbors : t -> t vector

  (* `allNeighbors (lvl, cell)` returns all vertex-adjacent neighbors at level `lvl >= level cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `lvl < level cell` or `lvl > 30`.

     Example: `Vector.length (S2Cell.allNeighbors (1, S2Cell.fromToken "14")) >= 7` *)
  val allNeighbors : int * t -> t vector

  (* `cellVertices cell` returns the 4 CCW unit-sphere corner vertices of `cell`.

     Example: `Vector.length (S2Cell.cellVertices (S2Cell.fromToken "1")) = 4` *)
  val cellVertices : t -> GeoSphere.s2_point vector

  (* `cellBound cell` returns the tight `GeoSphere.s2_lat_lng_rect` enclosing `cell`.

     Example: `not (GeoSphere.rectIsEmpty (S2Cell.cellBound (S2Cell.fromToken "14")))` *)
  val cellBound : t -> GeoSphere.s2_lat_lng_rect

  (* `cellPolygon cell` returns `cell` as a single-loop `GeoSphere.s2_polygon`.

     Example: `GeoSphere.containsPoint (S2Cell.cellPolygon (S2Cell.fromToken "1"), S2Cell.toPoint (S2Cell.fromToken "1"))` *)
  val cellPolygon : t -> GeoSphere.s2_polygon

  (* `exactAreaSteradians cell` computes the exact spherical solid-angle area of `cell` in steradians.

     Example: `Real.abs (S2Cell.exactAreaSteradians (S2Cell.fromToken "1") - (4.0 * Math.pi) / 6.0) < 1.0e~12` *)
  val exactAreaSteradians : t -> real

  (* ---- S2RegionCoverer ---- *)

  (* `coverCap opts cap` covers spherical cap `cap` with S2 cells satisfying `opts`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (coverCap defaultCovererOptions (GeoSphere.capFromAxisAngle (GeoSphere.fromLonLatDeg (0.0, 0.0), 0.1))) >= 1` *)
  val coverCap : coverer_options -> GeoSphere.s2_cap -> t vector

  (* `coverRect opts rect` covers lat-lng rectangle `rect` with S2 cells satisfying `opts`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (coverRect defaultCovererOptions (GeoSphere.rectFromDeg {loLon = ~1.0, loLat = ~1.0, hiLon = 1.0, hiLat = 1.0})) >= 1` *)
  val coverRect : coverer_options -> GeoSphere.s2_lat_lng_rect -> t vector

  (* `coverPolygon opts poly` covers spherical polygon `poly` with S2 cells satisfying `opts`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (coverPolygon defaultCovererOptions (S2Cell.cellPolygon (S2Cell.fromToken "14"))) >= 1` *)
  val coverPolygon : coverer_options -> GeoSphere.s2_polygon -> t vector

  (* `coverPolygonWith lim opts poly` covers `poly` while enforcing explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`. *)
  val coverPolygonWith : GisLimits.limits -> coverer_options -> GeoSphere.s2_polygon -> t vector
end
