(* Pre-allocation, recursion, and algorithmic complexity budgets protecting
   mesh construction, BVH/octree traversal, CSG, and voxelization against
   adversarial inputs and out-of-memory bombs.

   Area: Graphics *)
signature MESH_LIMITS =
sig
  (* ---- Types ---- *)

  (* Hard resource caps enforced before allocating buffers or expanding graphs. *)
  type limits = {
    maxVertices : int,
    maxTriangles : int,
    maxPolygons : int,
    maxPolygonArity : int,
    maxAttributes : int,
    maxMorphTargets : int,
    maxSceneNodes : int,
    maxSceneDepth : int,
    maxBuffers : int,
    maxBvhDepth : int,
    maxOctreeDepth : int,
    maxCsgTriangles : int,
    maxVoxelCells : int
  }

  (* ---- Preset budgets ---- *)

  (* Balanced default safety limits suitable for desktop and server asset processing. *)
  val default : limits

  (* Conservative limits intended for untrusted network or sandboxed uploads. *)
  val strict : limits

  (* Raised limits for large scientific, photogrammetry, or high-poly CAD meshes. *)
  val permissive : limits

  (* Unbounded limits (only bounded by host memory) for trusted local offline tools. *)
  val unlimited : limits

  (* ---- Validation and pre-allocation guard helpers ---- *)

  (* `validate lim` checks that every cap in `lim` is strictly positive (`> 0`).

     Raises: `MeshError.MeshError` with `LimitExceeded` if any cap is `<= 0`. *)
  val validate : limits -> unit

  (* `checkVertices (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxVertices lim`. *)
  val checkVertices : limits * int -> unit

  (* `checkTriangles (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxTriangles lim`. *)
  val checkTriangles : limits * int -> unit

  (* `checkPolygons (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxPolygons lim`. *)
  val checkPolygons : limits * int -> unit

  (* `checkPolygonArity (lim, arity)` raises `MeshError.LimitExceeded` if `arity < 3` or `arity > #maxPolygonArity lim`. *)
  val checkPolygonArity : limits * int -> unit

  (* `checkSceneDepth (lim, depth)` raises `MeshError.LimitExceeded` if `depth < 0` or `depth > #maxSceneDepth lim`. *)
  val checkSceneDepth : limits * int -> unit

  (* `checkVoxelCells (lim, nx, ny, nz)` checks overflow-safe `nx * ny * nz <= #maxVoxelCells lim`. *)
  val checkVoxelCells : limits * int * int * int -> unit
end
