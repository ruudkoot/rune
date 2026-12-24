(* Immutable densely-indexed 3D triangle mesh representation backed by unboxed
   float64 `RealVector.vector` coordinate and attribute arrays, with MikkTSpace
   tangent generation, coordinate-system conversion, and functional builders.

   Area: Graphics *)
signature MESH =
sig
  (* ---- Types ---- *)

  (* An immutable validated indexed triangle mesh. *)
  type t

  (* Coordinate-system handedness and vertical axis convention. *)
  datatype coord_system =
      YUpRightHanded (* Right-handed `+X` right, `+Y` up, `+Z` toward viewer (glTF 2.0 / OpenGL default). *)
    | ZUpRightHanded (* Right-handed `+X` right, `+Y` forward, `+Z` up (STL / 3MF / CAD / Blender). *)
    | YUpLeftHanded  (* Left-handed `+X` right, `+Y` up, `+Z` into screen (DirectX / Unity). *)
    | ZUpLeftHanded  (* Left-handed `+X` forward, `+Y` right, `+Z` up (Unreal). *)

  (* Vertex-normal weighting and hard-edge crease strategy. *)
  datatype normal_mode =
      AreaWeighted        (* Weight incident face normals by triangle area (cross-product magnitude). *)
    | AngleWeighted       (* Weight incident face normals by interior corner angle (Thuermer-Wuethrich). *)
    | UniformWeighted     (* Equal unit-normal weight per incident triangle. *)
    | CreaseAngle of real (* Split vertices across edges whose dihedral angle exceeds threshold radians. *)

  (* Named morph-target delta channels matching glTF 2.0 morph targets. *)
  type morph_target = {
    name : string option,
    positionDeltas : RealVector.vector,
    normalDeltas : RealVector.vector option,
    tangentDeltas : RealVector.vector option
  }

  (* Custom per-vertex or per-triangle attribute payload (PLY / glTF `_CUSTOM`). *)
  datatype custom_attr =
      CustomReal of {components : int, data : RealVector.vector} (* Packed real scalars with `components >= 1` per element. *)
    | CustomInt of {components : int, data : int vector}         (* Packed integer scalars with `components >= 1` per element. *)

  (* Complete validated mesh construction record. *)
  type raw_mesh = {
    name : string option,
    positions : RealVector.vector,
    indices : int vector,
    normals : RealVector.vector option,
    tangents : RealVector.vector option,
    texcoords0 : RealVector.vector option,
    texcoords1 : RealVector.vector option,
    colors : RealVector.vector option,
    joints : int vector option,
    weights : RealVector.vector option,
    materialIds : int vector option,
    morphTargets : morph_target vector,
    customVertexAttrs : (string * custom_attr) list,
    customFaceAttrs : (string * custom_attr) list
  }

  (* Scoped mutable triangle-mesh accumulator for incremental construction. *)
  type builder

  (* ---- Construction and validation ---- *)

  (* The empty triangle mesh with zero vertices and zero triangles. *)
  val empty : t

  (* `fromRaw raw` validates lengths, finite coordinates, and index bounds, returning an immutable `t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute`, `InvalidIndex`, or `Degenerate`. *)
  val fromRaw : raw_mesh -> t

  (* `toRaw m` returns the immutable underlying packed buffers and metadata of `m`. *)
  val toRaw : t -> raw_mesh

  (* `fromPointsAndTriangles {positions, triangles}` builds a triangle mesh from `Geom3d.point3` and `(i, j, k)` vectors. *)
  val fromPointsAndTriangles : {
    positions : Geom3d.point3 vector,
    triangles : (int * int * int) vector
  } -> t

  (* `validate m` verifies all index bounds, channel lengths, finite coordinates, and unit normal/weight invariants. *)
  val validate : t -> unit

  (* `newBuilder ()` creates an empty incremental mesh builder. *)
  val newBuilder : unit -> builder

  (* `addVertex (b, p)` appends position `p` to `b` and returns its 0-based vertex index. *)
  val addVertex : builder * Geom3d.point3 -> int

  (* `addVertexFull b attr` appends a vertex with optional normal, UV0, and RGBA color, returning its index. *)
  val addVertexFull : builder -> {
    pos : Geom3d.point3,
    normal : Geom3d.vec3 option,
    uv0 : Geom2d.point option,
    color : (real * real * real * real) option
  } -> int

  (* `addTriangle (b, i0, i1, i2)` appends triangle `(i0, i1, i2)` with default material ID `0`. *)
  val addTriangle : builder * int * int * int -> unit

  (* `addTriangleMat (b, i0, i1, i2, matId)` appends triangle `(i0, i1, i2)` tagged with `matId`. *)
  val addTriangleMat : builder * int * int * int * int -> unit

  (* `finishBuilder name b` freezes `b` into a validated immutable `t`. *)
  val finishBuilder : string option -> builder -> t

  (* ---- Basic queries and element access ---- *)

  (* `name m` returns the optional name of `m`. *)
  val name : t -> string option

  (* `withName (m, name)` returns `m` with its optional name replaced. *)
  val withName : t * string option -> t

  (* `vertexCount m` returns the number of vertices `V` in `m`. *)
  val vertexCount : t -> int

  (* `triangleCount m` returns the number of triangles `T` in `m`. *)
  val triangleCount : t -> int

  (* `isEmpty m` is `true` when `triangleCount m = 0`. *)
  val isEmpty : t -> bool

  (* `positions m` returns the flat packed `3 * V` position array `[x0, y0, z0, ...]`. *)
  val positions : t -> RealVector.vector

  (* `indices m` returns the flat packed `3 * T` triangle vertex index array. *)
  val indices : t -> int vector

  (* `vertexPos (m, v)` returns vertex `v` as a `Geom3d.point3`. *)
  val vertexPos : t * int -> Geom3d.point3

  (* `triangleIndices (m, f)` returns `(i0, i1, i2)` for triangle `f`. *)
  val triangleIndices : t * int -> int * int * int

  (* `trianglePositions (m, f)` returns `(p0, p1, p2)` for triangle `f`. *)
  val trianglePositions : t * int -> Geom3d.point3 * Geom3d.point3 * Geom3d.point3

  (* `normals m` returns the optional flat packed `3 * V` unit vertex normal array. *)
  val normals : t -> RealVector.vector option

  (* `tangents m` returns the optional flat packed `4 * V` MikkTSpace tangent array `(tx, ty, tz, sign)`. *)
  val tangents : t -> RealVector.vector option

  (* `texcoords0 m` returns the optional flat packed `2 * V` primary UV array. *)
  val texcoords0 : t -> RealVector.vector option

  (* `texcoords1 m` returns the optional flat packed `2 * V` secondary UV array. *)
  val texcoords1 : t -> RealVector.vector option

  (* `colors m` returns the optional flat packed `4 * V` linear RGBA vertex color array. *)
  val colors : t -> RealVector.vector option

  (* `joints m` returns the optional flat packed `4 * V` skeletal joint index array. *)
  val joints : t -> int vector option

  (* `weights m` returns the optional flat packed `4 * V` skeletal blend weight array. *)
  val weights : t -> RealVector.vector option

  (* `materialIds m` returns the optional `T`-length per-triangle material index array. *)
  val materialIds : t -> int vector option

  (* `morphTargets m` returns the vector of morph targets attached to `m`. *)
  val morphTargets : t -> morph_target vector

  (* `customVertexAttr (m, key)` looks up named custom per-vertex attribute `key`. *)
  val customVertexAttr : t * string -> custom_attr option

  (* `customFaceAttr (m, key)` looks up named custom per-triangle attribute `key`. *)
  val customFaceAttr : t * string -> custom_attr option

  (* `bounds m` returns the tight axis-aligned `Geom3d.bbox3` of `m`. *)
  val bounds : t -> Geom3d.bbox3

  (* ---- Attribute updates, transforms, normals, and MikkTSpace tangents ---- *)

  (* `withNormals (m, ns)` replaces the vertex normal channel after length validation. *)
  val withNormals : t * RealVector.vector option -> t

  (* `withTangents (m, ts)` replaces the 4-component tangent channel after length validation. *)
  val withTangents : t * RealVector.vector option -> t

  (* `withTexcoords0 (m, uvs)` replaces the primary 2-component UV channel. *)
  val withTexcoords0 : t * RealVector.vector option -> t

  (* `withTexcoords1 (m, uvs)` replaces the secondary 2-component UV channel. *)
  val withTexcoords1 : t * RealVector.vector option -> t

  (* `withColors (m, cols)` replaces the 4-component linear RGBA vertex color channel. *)
  val withColors : t * RealVector.vector option -> t

  (* `withMaterialIds (m, ids)` replaces per-triangle material IDs. *)
  val withMaterialIds : t * int vector option -> t

  (* `withCustomVertexAttr (m, key, attr)` adds or replaces named custom vertex attribute `key`. *)
  val withCustomVertexAttr : t * string * custom_attr -> t

  (* `withCustomFaceAttr (m, key, attr)` adds or replaces named custom face attribute `key`. *)
  val withCustomFaceAttr : t * string * custom_attr -> t

  (* `transform (xform, m)` applies `xform` to positions, inverse-transpose normal matrix to normals/tangents, and flips winding if `det4 xform < 0`. *)
  val transform : Geom3d.mat4 * t -> t

  (* `convertCoordinateSystem {from, to} m` converts positions, normals, tangents, and winding between coordinate conventions. *)
  val convertCoordinateSystem : {from : coord_system, to : coord_system} -> t -> t

  (* `flipWinding m` swaps `(i1, i2)` in every triangle and negates vertex normals if present. *)
  val flipWinding : t -> t

  (* `flipV m` maps `v -> 1.0 - v` on `texcoords0` and `texcoords1` when present. *)
  val flipV : t -> t

  (* `computeFaceNormals m` returns one unit face normal per triangle (or `zeroVec3` for degenerate triangles). *)
  val computeFaceNormals : t -> Geom3d.vec3 vector

  (* `computeVertexNormals mode m` computes vertex normals using `mode`, splitting hard crease vertices when `CreaseAngle` is selected. *)
  val computeVertexNormals : normal_mode -> t -> t

  (* `computeTangents m` generates glTF 2.0 / MikkTSpace 4-component vertex tangents `(tx, ty, tz, sign)` from positions, normals, and `texcoords0`.

     Computes angle-weighted vertex normals first if `normals m = NONE`; raises `InvalidAttribute` if `texcoords0 m = NONE`. *)
  val computeTangents : t -> t

  (* ---- Merging and partitioning ---- *)

  (* `merge meshes` concatenates `meshes` into one `t`, intersecting present attribute channels cleanly. *)
  val merge : t list -> t

  (* `extractSubmesh (m, triIndices)` extracts a compact submesh containing only the selected triangles and referenced vertices. *)
  val extractSubmesh : t * int vector -> t

  (* `splitByMaterial m` partitions `m` into `(materialId, submesh)` pairs sorted by `materialId`. *)
  val splitByMaterial : t -> (int * t) list
end
