(* Lossless general polygonal mesh representation preserving triangles, quads,
   and arbitrary N-gons with split per-corner attribute indices (OBJ, PLY, OFF,
   Catmull-Clark subdivision) and deterministic earcut/fan triangulation.

   Area: Graphics *)
signature POLY_MESH =
sig
  (* ---- Types ---- *)

  (* An immutable general polygonal mesh with CSR face offsets and split corner indices. *)
  type t

  (* Triangulation strategy used by `toMesh`. *)
  datatype triangulate_mode =
      Earcut  (* Constrained 2D earcut via `Geom2dMesh.triangulatePolygon` projected onto Newell plane (handles concave N-gons). *)
    | Fan     (* Fast triangle fan anchored at corner 0 (exact for convex faces). *)
    | MinArea (* Optimal minimum-area dynamic programming triangulation for polygons up to 64 vertices, Earcut fallback above. *)

  (* Raw polygonal mesh construction record with split position/normal/UV/color corner indices. *)
  type raw_poly = {
    name : string option,
    positions : RealVector.vector,
    normals : RealVector.vector option,
    texcoords : RealVector.vector option,
    colors : RealVector.vector option,
    faceOffsets : int vector,
    facePositions : int vector,
    faceNormals : int vector option,
    faceTexcoords : int vector option,
    faceColors : int vector option,
    faceMaterialIds : int vector option,
    faceSmoothingGroups : int vector option
  }

  (* ---- Construction and inspection ---- *)

  (* The empty polygonal mesh with zero vertices and zero faces. *)
  val empty : t

  (* `fromRaw raw` validates CSR offsets, polygon arities (`>= 3`), and split index bounds. *)
  val fromRaw : raw_poly -> t

  (* `toRaw pm` returns the underlying CSR polygonal representation of `pm`. *)
  val toRaw : t -> raw_poly

  (* `fromMesh m` wraps triangle mesh `m` losslessly as a 3-gon `PolyMesh.t`. *)
  val fromMesh : Mesh.t -> t

  (* `toMesh mode pm` triangulates every polygon using `mode` and unifies split corner attributes into an indexed `Mesh.t`. *)
  val toMesh : triangulate_mode -> t -> Mesh.t

  (* `vertexCount pm` returns the number of unique position vertices in `pm`. *)
  val vertexCount : t -> int

  (* `faceCount pm` returns the number of polygonal faces in `pm`. *)
  val faceCount : t -> int

  (* `cornerCount pm` returns the total number of face corners across all faces. *)
  val cornerCount : t -> int

  (* `faceArity (pm, f)` returns the number of vertices of face `f`. *)
  val faceArity : t * int -> int

  (* `faceVertexIndices (pm, f)` returns the ordered position indices around face `f`. *)
  val faceVertexIndices : t * int -> int vector

  (* `faceNormal (pm, f)` computes the unit Newell plane normal of polygonal face `f`. *)
  val faceNormal : t * int -> Geom3d.vec3

  (* `isPureTriangles pm` is `true` iff every face has arity 3. *)
  val isPureTriangles : t -> bool

  (* `isPureQuads pm` is `true` iff every face has arity 4. *)
  val isPureQuads : t -> bool

  (* `bounds pm` returns the tight `Geom3d.bbox3` enclosing all positions of `pm`. *)
  val bounds : t -> Geom3d.bbox3

  (* `transform (xform, pm)` transforms positions and normals by `xform`, reversing face winding when `det4 xform < 0`. *)
  val transform : Geom3d.mat4 * t -> t
end
