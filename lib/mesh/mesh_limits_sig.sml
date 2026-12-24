(* Pre-allocation, recursion, and algorithmic complexity budgets protecting
   parsers, CSG, voxelization, and compressed bitstream decoders against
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
    maxBufferBytes : IntInf.int,
    maxDecompressedBytes : IntInf.int,
    maxTextureBytes : IntInf.int,
    maxZipEntries : int,
    maxDracoSymbols : int,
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

  (* ---- Pre-allocation guard helpers ---- *)

  (* `checkVertices (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxVertices lim`. *)
  val checkVertices : limits * int -> unit

  (* `checkTriangles (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxTriangles lim`. *)
  val checkTriangles : limits * int -> unit

  (* `checkPolygons (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxPolygons lim`. *)
  val checkPolygons : limits * int -> unit

  (* `checkPolygonArity (lim, arity)` raises `MeshError.LimitExceeded` if `arity < 3` or `arity > #maxPolygonArity lim`. *)
  val checkPolygonArity : limits * int -> unit

  (* `checkBufferBytes (lim, bytes)` raises `MeshError.LimitExceeded` if `bytes < 0` or `bytes > #maxBufferBytes lim`. *)
  val checkBufferBytes : limits * IntInf.int -> unit

  (* `checkDecompressedBytes (lim, bytes)` raises `MeshError.LimitExceeded` if `bytes < 0` or `bytes > #maxDecompressedBytes lim`. *)
  val checkDecompressedBytes : limits * IntInf.int -> unit

  (* `checkSceneDepth (lim, depth)` raises `MeshError.LimitExceeded` if `depth > #maxSceneDepth lim`. *)
  val checkSceneDepth : limits * int -> unit

  (* `checkVoxelCells (lim, nx, ny, nz)` checks overflow-safe `nx * ny * nz <= #maxVoxelCells lim`. *)
  val checkVoxelCells : limits * int * int * int -> unit

  (* `checkDracoSymbols (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxDracoSymbols lim`. *)
  val checkDracoSymbols : limits * int -> unit
end
