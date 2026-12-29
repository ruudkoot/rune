(* Resource-safety bounds for `lib/chem` parsers and solvers.

   Implements: CHEM_LIMITS *)
structure ChemLimits :> CHEM_LIMITS =
struct
  type limits = {
    maxAtoms : int,
    maxBonds : int,
    maxRings : int,
    maxRingSize : int,
    maxSmilesBranchDepth : int,
    maxRecursiveSmartsDepth : int,
    maxMatchStates : int,
    maxMcsStates : int,
    maxInputBytes : IntInf.int,
    maxDecompressedBytes : IntInf.int,
    maxCifColumns : int,
    maxCifRows : int,
    maxCubeGridPoints : IntInf.int,
    maxSymOps : int,
    maxConformers : int
  }

  type t = limits

  val defaults : limits = {
    maxAtoms = 100000,
    maxBonds = 250000,
    maxRings = 4096,
    maxRingSize = 64,
    maxSmilesBranchDepth = 256,
    maxRecursiveSmartsDepth = 8,
    maxMatchStates = 100000,
    maxMcsStates = 100000,
    maxInputBytes = IntInf.fromInt 67108864,
    maxDecompressedBytes = IntInf.fromInt 67108864,
    maxCifColumns = 4096,
    maxCifRows = 1000000,
    maxCubeGridPoints = IntInf.fromInt 16777216,
    maxSymOps = 192,
    maxConformers = 500
  }

  val default : t = defaults

  val strict : limits = {
    maxAtoms = 10000,
    maxBonds = 25000,
    maxRings = 512,
    maxRingSize = 32,
    maxSmilesBranchDepth = 64,
    maxRecursiveSmartsDepth = 4,
    maxMatchStates = 20000,
    maxMcsStates = 20000,
    maxInputBytes = IntInf.fromInt 4194304,
    maxDecompressedBytes = IntInf.fromInt 4194304,
    maxCifColumns = 512,
    maxCifRows = 50000,
    maxCubeGridPoints = IntInf.fromInt 1000000,
    maxSymOps = 192,
    maxConformers = 50
  }

  local
    val maxInt31 : int =
      case Int.maxInt of
        SOME m => Int.min (m, 1073741823)
      | NONE => 1073741823
    val oneTiB : IntInf.int = IntInf.* (IntInf.fromInt 1048576, IntInf.fromInt 1048576)
  in
    val unlimited : t = {
      maxAtoms = maxInt31,
      maxBonds = maxInt31,
      maxRings = maxInt31,
      maxRingSize = 1024,
      maxSmilesBranchDepth = 65536,
      maxRecursiveSmartsDepth = 256,
      maxMatchStates = maxInt31,
      maxMcsStates = maxInt31,
      maxInputBytes = oneTiB,
      maxDecompressedBytes = oneTiB,
      maxCifColumns = maxInt31,
      maxCifRows = maxInt31,
      maxCubeGridPoints = oneTiB,
      maxSymOps = 65536,
      maxConformers = maxInt31
    }
  end

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      ChemError.fail (ChemError.Format, "LIM-INVALID",
        "ChemLimits." ^ name ^ " must be strictly positive, got " ^ Int.toString v)
    else ()

  fun checkPosIntInf (name : string, v : IntInf.int) : unit =
    if IntInf.<= (v, IntInf.fromInt 0) then
      ChemError.fail (ChemError.Format, "LIM-INVALID",
        "ChemLimits." ^ name ^ " must be strictly positive, got " ^ IntInf.toString v)
    else ()

  fun validate (lim : limits) : unit =
    (checkPosInt ("maxAtoms", #maxAtoms lim);
     checkPosInt ("maxBonds", #maxBonds lim);
     checkPosInt ("maxRings", #maxRings lim);
     checkPosInt ("maxRingSize", #maxRingSize lim);
     checkPosInt ("maxSmilesBranchDepth", #maxSmilesBranchDepth lim);
     checkPosInt ("maxRecursiveSmartsDepth", #maxRecursiveSmartsDepth lim);
     checkPosInt ("maxMatchStates", #maxMatchStates lim);
     checkPosInt ("maxMcsStates", #maxMcsStates lim);
     checkPosIntInf ("maxInputBytes", #maxInputBytes lim);
     checkPosIntInf ("maxDecompressedBytes", #maxDecompressedBytes lim);
     checkPosInt ("maxCifColumns", #maxCifColumns lim);
     checkPosInt ("maxCifRows", #maxCifRows lim);
     checkPosIntInf ("maxCubeGridPoints", #maxCubeGridPoints lim);
     checkPosInt ("maxSymOps", #maxSymOps lim);
     checkPosInt ("maxConformers", #maxConformers lim))
end
