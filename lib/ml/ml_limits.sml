(* Pre-allocation resource bounds shared across `lib/ml`, `lib/ml/io`,
   `lib/ml/relation`, and `lib/ml/plot`.

   Implements: ML_LIMITS *)
structure MlLimits :> ML_LIMITS =
struct
  type t = {
    maxSamples : int,
    maxFeatures : int,
    maxClasses : int,
    maxTrees : int,
    maxTreeDepth : int,
    maxNodes : int,
    maxSupportVectors : int,
    maxBins : int,
    maxClusters : int,
    maxComponents : int,
    maxIter : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int,
    maxPmmlDepth : int
  }

  type limits = t

  val default : t = MlError.defaultLimits

  val strict : t = {
    maxSamples = 100000,
    maxFeatures = 4096,
    maxClasses = 1024,
    maxTrees = 1000,
    maxTreeDepth = 16,
    maxNodes = 65536,
    maxSupportVectors = 16384,
    maxBins = 256,
    maxClusters = 1024,
    maxComponents = 1024,
    maxIter = 10000,
    maxBytes = IntInf.fromInt 2097152,
    maxJsonDepth = 128,
    maxPmmlDepth = 128
  }

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  val unlimited : t = {
    maxSamples = maxInt31,
    maxFeatures = maxInt31,
    maxClasses = maxInt31,
    maxTrees = maxInt31,
    maxTreeDepth = maxInt31,
    maxNodes = maxInt31,
    maxSupportVectors = maxInt31,
    maxBins = maxInt31,
    maxClusters = maxInt31,
    maxComponents = maxInt31,
    maxIter = maxInt31,
    maxBytes = IntInf.* (IntInf.fromInt 4096, IntInf.fromInt 1048576),
    maxJsonDepth = maxInt31,
    maxPmmlDepth = maxInt31
  }

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      MlError.fail (MlError.InvalidConfig,
        "MlLimits." ^ name ^ " must be strictly positive, got " ^ Int.toString v)
    else ()

  fun checkPosIntInf (name : string, v : IntInf.int) : unit =
    if IntInf.<= (v, IntInf.fromInt 0) then
      MlError.fail (MlError.InvalidConfig,
        "MlLimits." ^ name ^ " must be strictly positive, got " ^ IntInf.toString v)
    else ()

  fun validate (lim : t) : unit =
    (checkPosInt ("maxSamples", #maxSamples lim);
     checkPosInt ("maxFeatures", #maxFeatures lim);
     checkPosInt ("maxClasses", #maxClasses lim);
     checkPosInt ("maxTrees", #maxTrees lim);
     checkPosInt ("maxTreeDepth", #maxTreeDepth lim);
     checkPosInt ("maxNodes", #maxNodes lim);
     checkPosInt ("maxSupportVectors", #maxSupportVectors lim);
     checkPosInt ("maxBins", #maxBins lim);
     checkPosInt ("maxClusters", #maxClusters lim);
     checkPosInt ("maxComponents", #maxComponents lim);
     checkPosInt ("maxIter", #maxIter lim);
     checkPosIntInf ("maxBytes", #maxBytes lim);
     checkPosInt ("maxJsonDepth", #maxJsonDepth lim);
     checkPosInt ("maxPmmlDepth", #maxPmmlDepth lim))
end
