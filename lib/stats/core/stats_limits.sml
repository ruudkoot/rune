(* Pre-allocation resource bounds for statistical modeling, MCMC, formulas, and
   codecs in `lib/stats*`.

   Implements: STATS_LIMITS *)
structure StatsLimits :> STATS_LIMITS =
struct
  type t = {
    maxSamples : int,
    maxFeatures : int,
    maxGroups : int,
    maxChains : int,
    maxDraws : int,
    maxTreeDepth : int,
    maxFormulaDepth : int,
    maxFormulaTerms : int,
    maxLag : int,
    maxOrder : int,
    maxIter : int,
    maxExactStates : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int
  }

  val default : t = {
    maxSamples = 10000000,
    maxFeatures = 1000000,
    maxGroups = 1000000,
    maxChains = 64,
    maxDraws = 1000000,
    maxTreeDepth = 16,
    maxFormulaDepth = 64,
    maxFormulaTerms = 1024,
    maxLag = 10000,
    maxOrder = 100,
    maxIter = 100000,
    maxExactStates = 1000000,
    maxBytes = IntInf.fromInt 536870912,
    maxJsonDepth = 512
  }

  val strict : t = {
    maxSamples = 100000,
    maxFeatures = 4096,
    maxGroups = 4096,
    maxChains = 16,
    maxDraws = 50000,
    maxTreeDepth = 10,
    maxFormulaDepth = 16,
    maxFormulaTerms = 128,
    maxLag = 1000,
    maxOrder = 24,
    maxIter = 10000,
    maxExactStates = 50000,
    maxBytes = IntInf.fromInt 2097152,
    maxJsonDepth = 128
  }

  val unlimited : t = {
    maxSamples = 1000000000,
    maxFeatures = 100000000,
    maxGroups = 100000000,
    maxChains = 1024,
    maxDraws = 100000000,
    maxTreeDepth = 64,
    maxFormulaDepth = 1024,
    maxFormulaTerms = 65536,
    maxLag = 1000000,
    maxOrder = 10000,
    maxIter = 10000000,
    maxExactStates = 100000000,
    maxBytes = IntInf.* (IntInf.fromInt 4096, IntInf.fromInt 1048576),
    maxJsonDepth = 4096
  }

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      StatsError.fail (StatsError.InvalidConfig,
        "StatsLimits." ^ name ^ " must be strictly positive, got " ^ Int.toString v)
    else ()

  fun checkPosIntInf (name : string, v : IntInf.int) : unit =
    if IntInf.<= (v, IntInf.fromInt 0) then
      StatsError.fail (StatsError.InvalidConfig,
        "StatsLimits." ^ name ^ " must be strictly positive, got " ^ IntInf.toString v)
    else ()

  fun validate (lim : t) : unit =
    (checkPosInt ("maxSamples", #maxSamples lim);
     checkPosInt ("maxFeatures", #maxFeatures lim);
     checkPosInt ("maxGroups", #maxGroups lim);
     checkPosInt ("maxChains", #maxChains lim);
     checkPosInt ("maxDraws", #maxDraws lim);
     checkPosInt ("maxTreeDepth", #maxTreeDepth lim);
     checkPosInt ("maxFormulaDepth", #maxFormulaDepth lim);
     checkPosInt ("maxFormulaTerms", #maxFormulaTerms lim);
     checkPosInt ("maxLag", #maxLag lim);
     checkPosInt ("maxOrder", #maxOrder lim);
     checkPosInt ("maxIter", #maxIter lim);
     checkPosInt ("maxExactStates", #maxExactStates lim);
     checkPosIntInf ("maxBytes", #maxBytes lim);
     checkPosInt ("maxJsonDepth", #maxJsonDepth lim))
end
