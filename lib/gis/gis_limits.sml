(* Resource limits and adversarial DoS bounds for lib/gis (docs/plans/lib/gis.md, M3).

   Implements: GIS_LIMITS *)
structure GisLimits :> GIS_LIMITS =
struct
  type limits = {
    maxCoords : int,
    maxRings : int,
    maxParts : int,
    maxNestingDepth : int,
    maxInputBytes : IntInf.int,
    maxGridCells : int,
    maxBufferSegments : int,
    maxOverlayNodes : int
  }

  val zeroInf : IntInf.int = IntInf.fromInt 0

  val defaults : limits = {
    maxCoords = 500000,
    maxRings = 65536,
    maxParts = 65536,
    maxNestingDepth = 64,
    maxInputBytes = IntInf.fromInt 4194304,
    maxGridCells = 131072,
    maxBufferSegments = 131072,
    maxOverlayNodes = 131072
  }

  val strict : limits = {
    maxCoords = 16384,
    maxRings = 1024,
    maxParts = 1024,
    maxNestingDepth = 16,
    maxInputBytes = IntInf.fromInt 262144,
    maxGridCells = 4096,
    maxBufferSegments = 4096,
    maxOverlayNodes = 4096
  }

  val unlimited : limits = {
    maxCoords = 500000000,
    maxRings = 500000000,
    maxParts = 500000000,
    maxNestingDepth = 1000000,
    maxInputBytes = IntInf.<< (IntInf.fromInt 1, 0w40),
    maxGridCells = 500000000,
    maxBufferSegments = 500000000,
    maxOverlayNodes = 500000000
  }

  fun validate (lim : limits) =
    if #maxCoords lim <= 0 orelse #maxRings lim <= 0 orelse #maxParts lim <= 0
       orelse #maxNestingDepth lim <= 0 orelse IntInf.<= (#maxInputBytes lim, zeroInf)
       orelse #maxGridCells lim <= 0 orelse #maxBufferSegments lim <= 0
       orelse #maxOverlayNodes lim <= 0
    then GisError.fail (GisError.InvalidConfig, "limits must be positive")
    else ()

  fun checkCap (name, cap, n) =
    if cap <= 0 then
      GisError.failDetail (GisError.InvalidConfig,
        name ^ " limit must be positive",
        Int.toString cap)
    else if n < 0 then
      GisError.failDetail (GisError.InvalidInput,
        name ^ " count must be non-negative",
        Int.toString n)
    else if n > cap then
      GisError.failDetail (GisError.LimitExceeded,
        name ^ " limit exceeded",
        Int.toString n ^ " > " ^ Int.toString cap)
    else ()

  fun checkInputBytes (lim : limits, n : IntInf.int) =
    let
      val cap = #maxInputBytes lim
    in
      if IntInf.<= (cap, zeroInf) then
        GisError.failDetail (GisError.InvalidConfig,
          "maxInputBytes limit must be positive",
          IntInf.toString cap)
      else if IntInf.< (n, zeroInf) then
        GisError.failDetail (GisError.InvalidInput,
          "maxInputBytes count must be non-negative",
          IntInf.toString n)
      else if IntInf.> (n, cap) then
        GisError.failDetail (GisError.LimitExceeded,
          "maxInputBytes limit exceeded",
          IntInf.toString n ^ " > " ^ IntInf.toString cap)
      else ()
    end
  fun checkDepth (lim : limits, d) = checkCap ("maxNestingDepth", #maxNestingDepth lim, d)
  fun checkCoords (lim : limits, n) = checkCap ("maxCoords", #maxCoords lim, n)
  fun checkRings (lim : limits, n) = checkCap ("maxRings", #maxRings lim, n)
  fun checkParts (lim : limits, n) = checkCap ("maxParts", #maxParts lim, n)
end
