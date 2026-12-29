(* Bit-exact Uber H3 v4 hexagonal discrete global grid system (resolutions 0..15,
   122 base cells, 12 pentagons) for `lib/gis`.

   Provides grid traversal, compaction, polyfill, directed edges, and cell vertices.

   Area: Geospatial and GIS

   See also: `S2_CELL`, `GEOHASH`, `TILE_GRID`, `GEO_INDEX`, `GEO_SPHERE` *)
signature H3 =
sig
  (* Opaque 64-bit Uber H3 v4 index (cell, directed edge, or vertex). *)
  eqtype t

  (* Geographic coordinate in WGS84 degrees `(latDeg, lonDeg)`. *)
  type lat_lng = {
    latDeg : real,
    lonDeg : real
  }

  (* ---- String and 64-bit Word64 conversions ---- *)

  (* `toWord64 h` extracts the raw 64-bit `Word64.word` encoding of `h`.

     Example: `toWord64 (fromWord64 0wx8928308280fffff) = 0wx8928308280fffff` *)
  val toWord64 : t -> Word64.word

  (* `fromWord64 w` wraps a 64-bit `Word64.word` as an `H3.t` without forcing cell-only mode.

     Accepts valid cells, directed edges, and vertices; raises `InvalidGridCell` otherwise.

     Raises: `GisError.GisError` with `InvalidGridCell` if `w` is not a valid H3 index.

     Example: `isValidCell (fromWord64 0wx8928308280fffff)` *)
  val fromWord64 : Word64.word -> t

  (* `toString h` formats `h` as a canonical lowercase hexadecimal string without `"0x"`.

     Example: `toString (fromString "8928308280fffff") = "8928308280fffff"` *)
  val toString : t -> string

  (* `fromString s` parses a hexadecimal H3 string (with optional `"0x"` prefix).

     Raises: `GisError.GisError` with `InvalidGridCell` if `s` is malformed or not a valid H3 index.

     Example: `getResolution (fromString "8928308280fffff") = 9` *)
  val fromString : string -> t

  (* ---- Indexing and geometry ---- *)

  (* `latLngToCell (coord, res)` indexes WGS84 `{latDeg, lonDeg}` into an H3 cell at resolution `res` (`0..15`).

     Raises: `GisError.GisError` with `InvalidGridCell` if `res` is outside `0..15` or coordinates are invalid.

     Example: `toString (latLngToCell ({latDeg = 37.7767, lonDeg = ~122.4185}, 9)) = "8928308280fffff"` *)
  val latLngToCell : lat_lng * int -> t

  (* `cellToLatLng cell` returns the center `{latDeg, lonDeg}` of H3 cell `cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is not a valid H3 cell.

     Example: `let val c = cellToLatLng (fromString "8928308280fffff") in Real.abs (#latDeg c - 37.7767) < 0.001 end` *)
  val cellToLatLng : t -> lat_lng

  (* `cellToBoundary cell` returns the 6 (or 5 for pentagons) CCW boundary vertices of `cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is not a valid H3 cell.

     Example: `Vector.length (cellToBoundary (fromString "8928308280fffff")) = 6` *)
  val cellToBoundary : t -> lat_lng vector

  (* `cellToPolygon cell` returns `cellToBoundary cell` as a closed WGS84 `GeoGeom.t` polygon.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is not a valid H3 cell. *)
  val cellToPolygon : t -> GeoGeom.t

  (* ---- Inspection and areas ---- *)

  (* `isValidCell h` returns `true` iff `h` is a valid H3 mode-1 cell index.

     Example: `isValidCell (fromString "8928308280fffff") andalso isValidCell (fromString "8009fffffffffff")` *)
  val isValidCell : t -> bool

  (* `getResolution h` returns the resolution `0..15` of `h`.

     Example: `getResolution (fromString "891fb466257ffff") = 9` *)
  val getResolution : t -> int

  (* `getBaseCellNumber h` returns the resolution-0 base cell index `0..121` of `h`.

     Example: `getBaseCellNumber (fromString "891fb466257ffff") = 15` *)
  val getBaseCellNumber : t -> int

  (* `isPentagon h` returns `true` iff `h` is one of the 12 pentagonal cells at its resolution.

     Example: `isPentagon (fromString "8009fffffffffff") andalso not (isPentagon (fromString "8928308280fffff"))` *)
  val isPentagon : t -> bool

  (* `isResClassIII h` returns `true` iff `getResolution h` is odd (Class III aperture-7 orientation).

     Example: `isResClassIII (fromString "8928308280fffff")` *)
  val isResClassIII : t -> bool

  (* `cellAreaRad2 cell` computes the exact spherical surface area of `cell` in steradians.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is not a valid H3 cell. *)
  val cellAreaRad2 : t -> real

  (* `cellAreaKm2 cell` computes the exact spherical surface area of `cell` in square kilometres.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is not a valid H3 cell.

     Example: `let val a = cellAreaKm2 (fromString "8928308280fffff") in a > 0.05 andalso a < 0.2 end` *)
  val cellAreaKm2 : t -> real

  (* ---- Grid traversal ---- *)

  (* `gridDisk (origin, k)` returns all cells within grid distance `k >= 0` of `origin`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (gridDisk (fromString "8928308280fffff", 1)) = 7` *)
  val gridDisk : t * int -> t vector

  (* `gridDiskDistances (origin, k)` returns `(cell, distance)` pairs within grid distance `k` of `origin`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (gridDiskDistances (fromString "8009fffffffffff", 1)) = 6` *)
  val gridDiskDistances : t * int -> (t * int) vector

  (* `gridRing (origin, k)` returns the hollow ring of cells at exact grid distance `k >= 0` from `origin`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (gridRing (fromString "8928308280fffff", 1)) = 6` *)
  val gridRing : t * int -> t vector

  (* `gridDistance (a, b)` returns the minimum grid step distance between same-resolution cells `a` and `b`.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid cells or resolution mismatch.

     Example: `let val c = fromString "8928308280fffff" val n = Vector.sub (gridRing (c, 1), 0) in gridDistance (c, n) = 1 end` *)
  val gridDistance : t * t -> int

  (* `gridPath (a, b)` returns a shortest sequence of adjacent cells from `a` to `b`.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid cells or resolution mismatch.

     Example: `let val c = fromString "8928308280fffff" in Vector.length (gridPath (c, c)) = 1 end` *)
  val gridPath : t * t -> t vector

  (* ---- Hierarchy and compaction ---- *)

  (* `cellToParent (cell, parentRes)` returns the ancestor of `cell` at resolution `parentRes`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `parentRes < 0` or `parentRes > getResolution cell`.

     Example: `getResolution (cellToParent (fromString "8928308280fffff", 5)) = 5` *)
  val cellToParent : t * int -> t

  (* `cellToChildren (cell, childRes)` returns all descendants of `cell` at resolution `childRes`.

     Enforces `GisLimits.defaults` (`#maxGridCells`).

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (cellToChildren (fromString "8928308280fffff", 10)) = 7` *)
  val cellToChildren : t * int -> t vector

  (* `cellToCenterChild (cell, childRes)` returns the central descendant of `cell` at `childRes`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `childRes < getResolution cell` or `childRes > 15`.

     Example: `cellToParent (cellToCenterChild (fromString "8928308280fffff", 12), 9) = fromString "8928308280fffff"` *)
  val cellToCenterChild : t * int -> t

  (* `compactCells cells` merges complete sibling sets into their coarser parent cells.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid or overlapping/duplicate cells.

     Example: `let val p = fromString "8928308280fffff" in Vector.sub (compactCells (cellToChildren (p, 10)), 0) = p end` *)
  val compactCells : t vector -> t vector

  (* `uncompactCells (cells, targetRes)` expands compacted cells to `targetRes`.

     Enforces `GisLimits.defaults` (`#maxGridCells`).

     Raises: `GisError.GisError` with `InvalidGridCell` or `LimitExceeded`.

     Example: `Vector.length (uncompactCells (Vector.fromList [fromString "8928308280fffff"], 10)) = 7` *)
  val uncompactCells : t vector * int -> t vector

  (* ---- Polygonization ---- *)

  (* `polygonToCells (geom, res)` returns all H3 cells at `res` whose centers lie inside `geom`.

     Enforces `GisLimits.defaults` (`#maxGridCells`).

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

     Example: `Vector.length (polygonToCells (cellToPolygon (fromString "85283473fffffff"), 6)) >= 1` *)
  val polygonToCells : GeoGeom.t * int -> t vector

  (* `polygonToCellsWith lim (geom, res)` fills `geom` at `res` while enforcing explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`. *)
  val polygonToCellsWith : GisLimits.limits -> GeoGeom.t * int -> t vector

  (* `cellsToMultiPolygon cells` dissolves a set of H3 cells into an exact `GeoGeom.t` MultiPolygon.

     Raises: `GisError.GisError` with `InvalidGridCell` if any cell is invalid or resolutions differ.

     Example: `GeoGeom.geomTypeName (cellsToMultiPolygon (Vector.fromList [fromString "8928308280fffff"])) = "MultiPolygon"` *)
  val cellsToMultiPolygon : t vector -> GeoGeom.t

  (* ---- Directed edges ---- *)

  (* `areNeighborCells (a, b)` returns `true` iff `a` and `b` share an edge at the same resolution.

     Raises: `GisError.GisError` with `InvalidGridCell` if either index is not a valid cell.

     Example: `let val c = fromString "8928308280fffff" in areNeighborCells (c, Vector.sub (gridRing (c, 1), 0)) end` *)
  val areNeighborCells : t * t -> bool

  (* `cellsToDirectedEdge (origin, dest)` returns the mode-2 directed edge index from `origin` to `dest`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `origin` and `dest` are not neighbors.

     Example: `let val c = fromString "8928308280fffff" val d = Vector.sub (gridRing (c, 1), 0) in isValidDirectedEdge (cellsToDirectedEdge (c, d)) end` *)
  val cellsToDirectedEdge : t * t -> t

  (* `isValidDirectedEdge edge` returns `true` iff `edge` is a valid mode-2 H3 directed edge index.

     Example: `not (isValidDirectedEdge (fromString "8928308280fffff"))` *)
  val isValidDirectedEdge : t -> bool

  (* `getDirectedEdgeOrigin edge` returns the origin cell of directed edge `edge`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `edge` is not a valid directed edge. *)
  val getDirectedEdgeOrigin : t -> t

  (* `getDirectedEdgeDestination edge` returns the destination cell of directed edge `edge`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `edge` is not a valid directed edge. *)
  val getDirectedEdgeDestination : t -> t

  (* `directedEdgeToCells edge` returns `(origin, destination)` for directed edge `edge`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `edge` is not a valid directed edge. *)
  val directedEdgeToCells : t -> t * t

  (* `originToDirectedEdges origin` returns all 6 (or 5 for pentagons) outgoing directed edges of `origin`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `origin` is not a valid cell.

     Example: `Vector.length (originToDirectedEdges (fromString "8928308280fffff")) = 6` *)
  val originToDirectedEdges : t -> t vector

  (* `directedEdgeToBoundary edge` returns the ordered vertices of directed edge `edge`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `edge` is not a valid directed edge. *)
  val directedEdgeToBoundary : t -> lat_lng vector

  (* ---- Vertices ---- *)

  (* `cellToVertex (cell, vertexNum)` returns the canonical mode-4 vertex index for corner `vertexNum` of `cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is invalid or `vertexNum` is out of range.

     Example: `isValidVertex (cellToVertex (fromString "8928308280fffff", 0))` *)
  val cellToVertex : t * int -> t

  (* `cellToVertexes cell` returns all 6 (or 5 for pentagons) canonical vertex indices of `cell`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `cell` is not a valid cell.

     Example: `Vector.length (cellToVertexes (fromString "8928308280fffff")) = 6` *)
  val cellToVertexes : t -> t vector

  (* `vertexToLatLng vertex` returns the `{latDeg, lonDeg}` coordinate of H3 vertex `vertex`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `vertex` is not a valid vertex index. *)
  val vertexToLatLng : t -> lat_lng

  (* `isValidVertex vertex` returns `true` iff `vertex` is a canonical mode-4 H3 vertex index.

     Example: `not (isValidVertex (fromString "8928308280fffff"))` *)
  val isValidVertex : t -> bool
end
