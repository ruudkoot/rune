(* Pre-allocation, recursion, and algorithmic complexity budgets protecting
   parsers, CSG, voxelization, and compressed bitstream decoders against
   adversarial inputs and out-of-memory bombs. *)

(* Implements: MESH_LIMITS *)
structure MeshLimits :> MESH_LIMITS =
struct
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

  val default : limits = {
    maxVertices = 10000000,
    maxTriangles = 20000000,
    maxPolygons = 10000000,
    maxPolygonArity = 65536,
    maxAttributes = 64,
    maxMorphTargets = 256,
    maxSceneNodes = 65536,
    maxSceneDepth = 128,
    maxBuffers = 1024,
    maxBufferBytes = IntInf.fromInt 256 * IntInf.fromInt (1024 * 1024),
    maxDecompressedBytes = IntInf.fromInt 256 * IntInf.fromInt (1024 * 1024),
    maxTextureBytes = IntInf.fromInt 128 * IntInf.fromInt (1024 * 1024),
    maxZipEntries = 4096,
    maxDracoSymbols = 4194304,
    maxBvhDepth = 64,
    maxOctreeDepth = 16,
    maxCsgTriangles = 500000,
    maxVoxelCells = 33554432
  }

  val strict : limits = {
    maxVertices = 500000,
    maxTriangles = 1000000,
    maxPolygons = 500000,
    maxPolygonArity = 4096,
    maxAttributes = 32,
    maxMorphTargets = 32,
    maxSceneNodes = 4096,
    maxSceneDepth = 32,
    maxBuffers = 64,
    maxBufferBytes = IntInf.fromInt 32 * IntInf.fromInt (1024 * 1024),
    maxDecompressedBytes = IntInf.fromInt 32 * IntInf.fromInt (1024 * 1024),
    maxTextureBytes = IntInf.fromInt 16 * IntInf.fromInt (1024 * 1024),
    maxZipEntries = 256,
    maxDracoSymbols = 262144,
    maxBvhDepth = 48,
    maxOctreeDepth = 12,
    maxCsgTriangles = 50000,
    maxVoxelCells = 2097152
  }

  val permissive : limits = {
    maxVertices = 100000000,
    maxTriangles = 200000000,
    maxPolygons = 100000000,
    maxPolygonArity = 1048576,
    maxAttributes = 256,
    maxMorphTargets = 1024,
    maxSceneNodes = 1048576,
    maxSceneDepth = 512,
    maxBuffers = 16384,
    maxBufferBytes = IntInf.fromInt 2048 * IntInf.fromInt (1024 * 1024),
    maxDecompressedBytes = IntInf.fromInt 2048 * IntInf.fromInt (1024 * 1024),
    maxTextureBytes = IntInf.fromInt 1024 * IntInf.fromInt (1024 * 1024),
    maxZipEntries = 65536,
    maxDracoSymbols = 33554432,
    maxBvhDepth = 128,
    maxOctreeDepth = 24,
    maxCsgTriangles = 5000000,
    maxVoxelCells = 268435456
  }

  val maxInt = valOf Int.maxInt

  val unlimited : limits = {
    maxVertices = maxInt,
    maxTriangles = maxInt,
    maxPolygons = maxInt,
    maxPolygonArity = maxInt,
    maxAttributes = maxInt,
    maxMorphTargets = maxInt,
    maxSceneNodes = maxInt,
    maxSceneDepth = maxInt,
    maxBuffers = maxInt,
    maxBufferBytes = IntInf.fromLarge 1152921504606846975,
    maxDecompressedBytes = IntInf.fromLarge 1152921504606846975,
    maxTextureBytes = IntInf.fromLarge 1152921504606846975,
    maxZipEntries = maxInt,
    maxDracoSymbols = maxInt,
    maxBvhDepth = maxInt,
    maxOctreeDepth = maxInt,
    maxCsgTriangles = maxInt,
    maxVoxelCells = maxInt
  }

  fun checkIntCap (code, what, n, cap) =
    if n < 0 orelse n > cap then
      MeshError.fail (MeshError.LimitExceeded, code,
        what ^ " (" ^ Int.toString n ^ ") exceeds limit (" ^ Int.toString cap ^ ")")
    else ()

  fun checkVertices (lim : limits, n) =
    checkIntCap ("LIMIT_VERTICES", "vertex count", n, #maxVertices lim)

  fun checkTriangles (lim : limits, n) =
    checkIntCap ("LIMIT_TRIANGLES", "triangle count", n, #maxTriangles lim)

  fun checkPolygons (lim : limits, n) =
    checkIntCap ("LIMIT_POLYGONS", "polygon count", n, #maxPolygons lim)

  fun checkPolygonArity (lim : limits, arity) =
    if arity < 3 orelse arity > #maxPolygonArity lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_POLYGON_ARITY",
        "polygon arity (" ^ Int.toString arity ^ ") out of allowed range [3, "
        ^ Int.toString (#maxPolygonArity lim) ^ "]")
    else ()

  fun checkBufferBytes (lim : limits, bytes) =
    if bytes < 0 orelse bytes > #maxBufferBytes lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
        "buffer size (" ^ IntInf.toString bytes ^ " bytes) exceeds limit ("
        ^ IntInf.toString (#maxBufferBytes lim) ^ " bytes)")
    else ()

  fun checkDecompressedBytes (lim : limits, bytes) =
    if bytes < 0 orelse bytes > #maxDecompressedBytes lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_DECOMPRESSED_BYTES",
        "decompressed size (" ^ IntInf.toString bytes ^ " bytes) exceeds limit ("
        ^ IntInf.toString (#maxDecompressedBytes lim) ^ " bytes)")
    else ()

  fun checkSceneDepth (lim : limits, depth) =
    if depth < 0 orelse depth > #maxSceneDepth lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_SCENE_DEPTH",
        "scene depth (" ^ Int.toString depth ^ ") exceeds limit ("
        ^ Int.toString (#maxSceneDepth lim) ^ ")")
    else ()

  fun checkVoxelCells (lim : limits, nx, ny, nz) =
    if nx < 0 orelse ny < 0 orelse nz < 0 then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_VOXEL_CELLS",
        "negative voxel grid dimensions")
    else
      let
        val total = IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
        val cap = IntInf.fromInt (#maxVoxelCells lim)
      in
        if total > cap then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_VOXEL_CELLS",
            "voxel cell count (" ^ IntInf.toString total ^ ") exceeds limit ("
            ^ IntInf.toString cap ^ ")")
        else ()
      end

  fun checkDracoSymbols (lim : limits, n) =
    checkIntCap ("LIMIT_DRACO_SYMBOLS", "Draco symbol count", n, #maxDracoSymbols lim)
end
