(* Pre-allocation, decompression, and bitstream resource budgets for `lib/mesh/io`
   codecs, wrapping core `MeshLimits.limits` with codec-specific byte, ZIP-entry,
   and Draco symbol caps.

   Area: Graphics *)
signature MESH_IO_LIMITS =
sig
  (* ---- Types ---- *)

  (* Resource caps combining core mesh budgets with codec byte, ZIP-entry, and Draco symbol caps. *)
  type t = {
    core : MeshLimits.limits,
    maxBufferBytes : IntInf.int,
    maxDecompressedBytes : IntInf.int,
    maxTextureBytes : IntInf.int,
    maxZipEntries : int,
    maxDracoSymbols : int
  }

  (* Alias for `t` matching `MeshLimits.limits`. *)
  type limits = t

  (* ---- Preset budgets ---- *)

  (* Balanced default safety limits suitable for desktop and server asset processing. *)
  val default : t

  (* Conservative limits intended for untrusted network or sandboxed uploads. *)
  val strict : t

  (* Raised limits for large scientific, photogrammetry, or high-poly CAD assets. *)
  val permissive : t

  (* Unbounded limits (only bounded by host memory) for trusted local offline tools. *)
  val unlimited : t

  (* ---- Validation and pre-allocation guard helpers ---- *)

  (* `core lim` extracts the underlying `MeshLimits.limits` budget from `lim`. *)
  val core : t -> MeshLimits.limits

  (* `validate lim` checks that every core and codec cap in `lim` is strictly positive (`> 0`).

     Raises: `MeshError.MeshError` with `LimitExceeded` if any cap is `<= 0`. *)
  val validate : t -> unit

  (* `checkVertices (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxVertices (#core lim)`. *)
  val checkVertices : t * int -> unit

  (* `checkTriangles (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxTriangles (#core lim)`. *)
  val checkTriangles : t * int -> unit

  (* `checkPolygons (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxPolygons (#core lim)`. *)
  val checkPolygons : t * int -> unit

  (* `checkPolygonArity (lim, arity)` raises `MeshError.LimitExceeded` if `arity < 3` or `arity > #maxPolygonArity (#core lim)`. *)
  val checkPolygonArity : t * int -> unit

  (* `checkSceneDepth (lim, depth)` raises `MeshError.LimitExceeded` if `depth < 0` or `depth > #maxSceneDepth (#core lim)`. *)
  val checkSceneDepth : t * int -> unit

  (* `checkBufferBytes (lim, bytes)` raises `MeshError.LimitExceeded` if `bytes < 0` or `bytes > #maxBufferBytes lim`. *)
  val checkBufferBytes : t * IntInf.int -> unit

  (* `checkDecompressedBytes (lim, bytes)` raises `MeshError.LimitExceeded` if `bytes < 0` or `bytes > #maxDecompressedBytes lim`. *)
  val checkDecompressedBytes : t * IntInf.int -> unit

  (* `checkDracoSymbols (lim, n)` raises `MeshError.LimitExceeded` if `n < 0` or `n > #maxDracoSymbols lim`. *)
  val checkDracoSymbols : t * int -> unit
end
