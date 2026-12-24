(* Procedural 3D primitive mesh generators, Platonic solids, quad meshes,
   and 2D-to-3D extrusion, lathe revolution, and sweep constructors with
   analytical normals and clean UV parameterizations.

   Area: Graphics *)
signature MESH_PRIM =
sig
  (* ---- Types ---- *)

  (* The five regular convex Platonic solids. *)
  datatype platonic_solid =
      Tetrahedron  (* 4 equilateral triangle faces, 4 vertices. *)
    | Cube         (* 6 square faces (12 triangles), 8 logical corners. *)
    | Octahedron   (* 8 equilateral triangle faces, 6 vertices. *)
    | Dodecahedron (* 12 regular pentagon faces (36 triangles), 20 vertices. *)
    | Icosahedron  (* 20 equilateral triangle faces, 12 vertices. *)

  (* Sweep frame propagation strategy along a 3D spine curve. *)
  datatype sweep_frame =
      BishopFrame (* Rotation-minimizing parallel transport frame (twist-free). *)
    | FrenetFrame (* Classical Frenet-Serret `(T, N, B)` frame with fallback at inflections. *)

  (* ---- Standard watertight 3D primitives ---- *)

  (* `box {width, height, depth}` creates a centered outward-oriented box with face normals and per-face UVs. *)
  val box : {width : real, height : real, depth : real} -> Mesh.t

  (* `boxSubdivided {width, height, depth, segX, segY, segZ}` creates a subdivided box grid. *)
  val boxSubdivided : {
    width : real, height : real, depth : real,
    segX : int, segY : int, segZ : int
  } -> Mesh.t

  (* `uvSphere {radius, slices, stacks}` creates a latitude-longitude sphere with smooth normals and equirectangular UVs. *)
  val uvSphere : {radius : real, slices : int, stacks : int} -> Mesh.t

  (* `icoSphere {radius, subdivisions}` creates a geodesically subdivided icosahedron sphere with uniform triangle area. *)
  val icoSphere : {radius : real, subdivisions : int} -> Mesh.t

  (* `cylinder {radiusBottom, radiusTop, height, slices, stacks, capped}` creates a Y-axis cylinder or frustum with optional end caps. *)
  val cylinder : {
    radiusBottom : real,
    radiusTop : real,
    height : real,
    slices : int,
    stacks : int,
    capped : bool
  } -> Mesh.t

  (* `cone {radius, height, slices, capped}` creates a Y-axis cone of base `radius` and `height`. *)
  val cone : {radius : real, height : real, slices : int, capped : bool} -> Mesh.t

  (* `capsule {radius, cylinderHeight, slices, hemiStacks}` creates a watertight hemispherical-capped capsule along the Y axis. *)
  val capsule : {
    radius : real,
    cylinderHeight : real,
    slices : int,
    hemiStacks : int
  } -> Mesh.t

  (* `torus {majorRadius, minorRadius, majorSegments, minorSegments}` creates a watertight genus-1 torus in the XZ plane. *)
  val torus : {
    majorRadius : real,
    minorRadius : real,
    majorSegments : int,
    minorSegments : int
  } -> Mesh.t

  (* `plane {width, depth, segX, segZ}` creates a horizontal XZ grid plane facing `+Y`. *)
  val plane : {width : real, depth : real, segX : int, segZ : int} -> Mesh.t

  (* `platonic {solid, radius}` creates the specified Platonic solid inscribed in a sphere of `radius`. *)
  val platonic : {solid : platonic_solid, radius : real} -> Mesh.t

  (* ---- Quad PolyMesh primitives (for Catmull-Clark subdivision) ---- *)

  (* `polyBox {width, height, depth}` creates a pure-quad 6-face `PolyMesh.t` cube/box. *)
  val polyBox : {width : real, height : real, depth : real} -> PolyMesh.t

  (* `polyTorus {majorRadius, minorRadius, majorSegments, minorSegments}` creates a pure-quad `PolyMesh.t` torus. *)
  val polyTorus : {
    majorRadius : real,
    minorRadius : real,
    majorSegments : int,
    minorSegments : int
  } -> PolyMesh.t

  (* ---- Constructive 2D-to-3D generators ---- *)

  (* `extrude2d cfg` extrudes a 2D polygon with holes along `+Z` by `depth`, with optional end caps and bevel chamfer. *)
  val extrude2d : {
    polygon : Geom2dMesh.polygon_with_holes,
    depth : real,
    bevelSize : real,
    bevelSegments : int,
    capped : bool
  } -> Mesh.t

  (* `revolve2d cfg` revolves a 2D profile `(r, y)` around the Y axis over `angleRad` (`2*pi` for closed lathe) in `segments` steps. *)
  val revolve2d : {
    profile : Geom2d.point vector,
    segments : int,
    angleRad : real,
    weldPoles : bool
  } -> Mesh.t

  (* `sweepPolyline cfg` sweeps a closed 2D cross-section along a 3D spine polyline using `frame`. *)
  val sweepPolyline : {
    profile : Geom2d.point vector,
    spine : Geom3d.point3 vector,
    closedSpine : bool,
    frame : sweep_frame,
    capped : bool
  } -> Mesh.t
end
