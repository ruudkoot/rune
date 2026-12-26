(* Unified pre-allocation DoS resource limits for `lib/astro*`.

   Implements: ASTRO_LIMITS *)
structure AstroLimits :> ASTRO_LIMITS =
struct
  type t = {
    maxFileBytes : IntInf.int,
    maxHeaderCards : int,
    maxHdus : int,
    maxAxes : int,
    maxElements : IntInf.int,
    maxHeapBytes : IntInf.int,
    maxTileBytes : int,
    maxTableRows : int,
    maxTableCols : int,
    maxSpkSegments : int,
    maxMocRanges : int,
    maxSources : int,
    maxXmlDepth : int
  }

  local
    fun mib (n : int) : IntInf.int =
      IntInf.* (IntInf.fromInt n, IntInf.fromInt 1048576)

    val maxInt31 : int =
      case Int.maxInt of
        SOME m => Int.min (m, 1073741823)
      | NONE => 1073741823
  in
    val default : t = {
      maxFileBytes = mib 512,
      maxHeaderCards = 65536,
      maxHdus = 4096,
      maxAxes = 16,
      maxElements = IntInf.fromInt 67108864,
      maxHeapBytes = mib 128,
      maxTileBytes = 32 * 1024 * 1024,
      maxTableRows = 2000000,
      maxTableCols = 2048,
      maxSpkSegments = 16384,
      maxMocRanges = 2000000,
      maxSources = 500000,
      maxXmlDepth = 128
    }

    val strict : t = {
      maxFileBytes = mib 16,
      maxHeaderCards = 4096,
      maxHdus = 256,
      maxAxes = 8,
      maxElements = IntInf.fromInt 4194304,
      maxHeapBytes = mib 16,
      maxTileBytes = 8 * 1024 * 1024,
      maxTableRows = 100000,
      maxTableCols = 512,
      maxSpkSegments = 1024,
      maxMocRanges = 100000,
      maxSources = 50000,
      maxXmlDepth = 64
    }

    val unlimited : t = {
      maxFileBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
      maxHeaderCards = maxInt31,
      maxHdus = maxInt31,
      maxAxes = 1024,
      maxElements = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
      maxHeapBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
      maxTileBytes = maxInt31,
      maxTableRows = maxInt31,
      maxTableCols = maxInt31,
      maxSpkSegments = maxInt31,
      maxMocRanges = maxInt31,
      maxSources = maxInt31,
      maxXmlDepth = 65536
    }
  end

  fun validate (lim : t) : unit =
    let
      val zeroInf = IntInf.fromInt 0
      fun checkInt (name : string, v : int) : unit =
        if v <= 0 then
          raise AstroError.Error {
            code = AstroError.InvalidArgument,
            context = "AstroLimits.validate",
            message = name ^ " must be positive"
          }
        else ()
      fun checkInf (name : string, v : IntInf.int) : unit =
        if IntInf.<= (v, zeroInf) then
          raise AstroError.Error {
            code = AstroError.InvalidArgument,
            context = "AstroLimits.validate",
            message = name ^ " must be positive"
          }
        else ()
    in
      checkInf ("maxFileBytes", #maxFileBytes lim);
      checkInt ("maxHeaderCards", #maxHeaderCards lim);
      checkInt ("maxHdus", #maxHdus lim);
      checkInt ("maxAxes", #maxAxes lim);
      checkInf ("maxElements", #maxElements lim);
      checkInf ("maxHeapBytes", #maxHeapBytes lim);
      checkInt ("maxTileBytes", #maxTileBytes lim);
      checkInt ("maxTableRows", #maxTableRows lim);
      checkInt ("maxTableCols", #maxTableCols lim);
      checkInt ("maxSpkSegments", #maxSpkSegments lim);
      checkInt ("maxMocRanges", #maxMocRanges lim);
      checkInt ("maxSources", #maxSources lim);
      checkInt ("maxXmlDepth", #maxXmlDepth lim)
    end
end
