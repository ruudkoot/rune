(* Pre-allocation, decompression, and bitstream resource budgets for `lib/mesh/io`
   codecs, wrapping core `MeshLimits.limits` with codec-specific byte, ZIP-entry,
   and Draco symbol caps. *)

(* Implements: MESH_IO_LIMITS *)
structure MeshIoLimits :> MESH_IO_LIMITS =
struct
  type t = {
    core : MeshLimits.limits,
    maxBufferBytes : IntInf.int,
    maxDecompressedBytes : IntInf.int,
    maxTextureBytes : IntInf.int,
    maxZipEntries : int,
    maxDracoSymbols : int
  }

  type limits = t

  val default : t = {
    core = MeshLimits.default,
    maxBufferBytes = IntInf.fromInt 256 * IntInf.fromInt (1024 * 1024),
    maxDecompressedBytes = IntInf.fromInt 256 * IntInf.fromInt (1024 * 1024),
    maxTextureBytes = IntInf.fromInt 128 * IntInf.fromInt (1024 * 1024),
    maxZipEntries = 4096,
    maxDracoSymbols = 4194304
  }

  val strict : t = {
    core = MeshLimits.strict,
    maxBufferBytes = IntInf.fromInt 32 * IntInf.fromInt (1024 * 1024),
    maxDecompressedBytes = IntInf.fromInt 32 * IntInf.fromInt (1024 * 1024),
    maxTextureBytes = IntInf.fromInt 16 * IntInf.fromInt (1024 * 1024),
    maxZipEntries = 256,
    maxDracoSymbols = 262144
  }

  val permissive : t = {
    core = MeshLimits.permissive,
    maxBufferBytes = IntInf.fromInt 2048 * IntInf.fromInt (1024 * 1024),
    maxDecompressedBytes = IntInf.fromInt 2048 * IntInf.fromInt (1024 * 1024),
    maxTextureBytes = IntInf.fromInt 1024 * IntInf.fromInt (1024 * 1024),
    maxZipEntries = 65536,
    maxDracoSymbols = 33554432
  }

  val maxInt = valOf Int.maxInt

  val unlimited : t = {
    core = MeshLimits.unlimited,
    maxBufferBytes = IntInf.fromLarge 1152921504606846975,
    maxDecompressedBytes = IntInf.fromLarge 1152921504606846975,
    maxTextureBytes = IntInf.fromLarge 1152921504606846975,
    maxZipEntries = maxInt,
    maxDracoSymbols = maxInt
  }

  fun core (lim : t) : MeshLimits.limits = #core lim

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_INVALID",
        "MeshIoLimits." ^ name ^ " must be strictly positive, got " ^ Int.toString v)
    else ()

  fun checkPosIntInf (name : string, v : IntInf.int) : unit =
    if IntInf.<= (v, IntInf.fromInt 0) then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_INVALID",
        "MeshIoLimits." ^ name ^ " must be strictly positive, got " ^ IntInf.toString v)
    else ()

  fun validate (lim : t) : unit =
    (MeshLimits.validate (#core lim);
     checkPosIntInf ("maxBufferBytes", #maxBufferBytes lim);
     checkPosIntInf ("maxDecompressedBytes", #maxDecompressedBytes lim);
     checkPosIntInf ("maxTextureBytes", #maxTextureBytes lim);
     checkPosInt ("maxZipEntries", #maxZipEntries lim);
     checkPosInt ("maxDracoSymbols", #maxDracoSymbols lim))

  fun checkVertices (lim : t, n : int) : unit =
    MeshLimits.checkVertices (#core lim, n)

  fun checkTriangles (lim : t, n : int) : unit =
    MeshLimits.checkTriangles (#core lim, n)

  fun checkPolygons (lim : t, n : int) : unit =
    MeshLimits.checkPolygons (#core lim, n)

  fun checkPolygonArity (lim : t, arity : int) : unit =
    MeshLimits.checkPolygonArity (#core lim, arity)

  fun checkSceneDepth (lim : t, depth : int) : unit =
    MeshLimits.checkSceneDepth (#core lim, depth)

  fun checkBufferBytes (lim : t, bytes : IntInf.int) : unit =
    if bytes < 0 orelse bytes > #maxBufferBytes lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_BUFFER_BYTES",
        "buffer size (" ^ IntInf.toString bytes ^ " bytes) exceeds limit ("
        ^ IntInf.toString (#maxBufferBytes lim) ^ " bytes)")
    else ()

  fun checkDecompressedBytes (lim : t, bytes : IntInf.int) : unit =
    if bytes < 0 orelse bytes > #maxDecompressedBytes lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_DECOMPRESSED_BYTES",
        "decompressed size (" ^ IntInf.toString bytes ^ " bytes) exceeds limit ("
        ^ IntInf.toString (#maxDecompressedBytes lim) ^ " bytes)")
    else ()

  fun checkDracoSymbols (lim : t, n : int) : unit =
    if n < 0 orelse n > #maxDracoSymbols lim then
      MeshError.fail (MeshError.LimitExceeded, "LIMIT_DRACO_SYMBOLS",
        "Draco symbol count (" ^ Int.toString n ^ ") exceeds limit ("
        ^ Int.toString (#maxDracoSymbols lim) ^ ")")
    else ()
end
