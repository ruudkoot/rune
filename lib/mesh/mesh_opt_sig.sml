(* GPU-ready and storage mesh optimization algorithms: attribute-aware vertex
   reindexing, Forsyth post-transform vertex-cache optimization, overdraw
   reduction, linear vertex-fetch reordering, and spatial meshlet generation.

   Area: Graphics *)
signature MESH_OPT =
sig
  (* ---- Types ---- *)

  (* Post-transform vertex cache and fetch locality metrics. *)
  type cache_stats = {
    cacheSize : int,
    verticesTransformed : int,
    acmr : real,
    atvr : real,
    fetchBytesRatio : real
  }

  (* Spatial GPU triangle cluster (meshlet) with bounding sphere and backface culling cone. *)
  type meshlet = {
    vertexIndices : int vector,
    localTriangles : (int * int * int) vector,
    boundCenter : Geom3d.point3,
    boundRadius : real,
    coneApex : Geom3d.point3,
    coneAxis : Geom3d.vec3,
    coneCutoff : real
  }

  (* ---- Optimization passes ---- *)

  (* `reindex m` deduplicates vertices with bit-identical positions and present attribute channels, remapping all triangle indices. *)
  val reindex : Mesh.t -> Mesh.t

  (* `optimizeVertexCache {cacheSize} m` reorders triangles via Forsyth's linear-speed vertex-cache optimization algorithm. *)
  val optimizeVertexCache : {cacheSize : int} -> Mesh.t -> Mesh.t

  (* `optimizeOverdraw {threshold} m` reorders vertex-cache clusters to minimize pixel overdraw while bounding ACMR increase by `threshold` (e.g. `1.05`). *)
  val optimizeOverdraw : {threshold : real} -> Mesh.t -> Mesh.t

  (* `optimizeVertexFetch m` reorders the vertex buffer in first-reference index order for sequential cache-line fetches. *)
  val optimizeVertexFetch : Mesh.t -> Mesh.t

  (* `optimizeAll {cacheSize, overdrawThreshold} m` runs `reindex -> optimizeVertexCache -> optimizeOverdraw -> optimizeVertexFetch`. *)
  val optimizeAll : {cacheSize : int, overdrawThreshold : real} -> Mesh.t -> Mesh.t

  (* `buildMeshlets {maxVertices, maxTriangles, coneWeight} m` partitions `m` into spatial GPU meshlets (typical limits `maxVertices = 64`, `maxTriangles = 126`). *)
  val buildMeshlets : {
    maxVertices : int,
    maxTriangles : int,
    coneWeight : real
  } -> Mesh.t -> meshlet vector

  (* `computeCacheStats {cacheSize} m` simulates a FIFO post-transform vertex cache of `cacheSize` entries and computes ACMR and ATVR. *)
  val computeCacheStats : {cacheSize : int} -> Mesh.t -> cache_stats
end
