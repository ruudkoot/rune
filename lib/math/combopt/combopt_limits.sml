(* Pre-allocation and solver resource bounds for combinatorial OR workloads.

   Implements: COMBOPT_LIMITS *)
structure CombOptLimits :> COMBOPT_LIMITS =
struct
  structure E = CombOptError

  type t = {
    maxItems : int,
    maxCapacityDp : int,
    maxArcFlowStates : int,
    maxSubsets : int,
    maxElements : int,
    maxJobs : int,
    maxTasks : int,
    maxHorizon : int,
    maxQapN : int,
    maxIterations : int,
    maxBytes : IntInf.int
  }

  val default : t = {
    maxItems = 100000,
    maxCapacityDp = 1000000,
    maxArcFlowStates = 200000,
    maxSubsets = 200000,
    maxElements = 200000,
    maxJobs = 10000,
    maxTasks = 100000,
    maxHorizon = 10000000,
    maxQapN = 2000,
    maxIterations = 500000,
    maxBytes = IntInf.fromInt 67108864
  }

  val strict : t = {
    maxItems = 2048,
    maxCapacityDp = 20000,
    maxArcFlowStates = 4096,
    maxSubsets = 4096,
    maxElements = 4096,
    maxJobs = 256,
    maxTasks = 1024,
    maxHorizon = 100000,
    maxQapN = 128,
    maxIterations = 25000,
    maxBytes = IntInf.fromInt 1048576
  }

  val unlimited : t = {
    maxItems = 10000000,
    maxCapacityDp = 100000000,
    maxArcFlowStates = 20000000,
    maxSubsets = 10000000,
    maxElements = 10000000,
    maxJobs = 1000000,
    maxTasks = 10000000,
    maxHorizon = 1000000000,
    maxQapN = 50000,
    maxIterations = 100000000,
    maxBytes = IntInf.fromInt 1073741824
  }

  fun checkPos (name : string, v : int) : unit =
    if v <= 0 then
      E.fail (E.LimitExceeded, "CombOptLimits." ^ name ^ " must be strictly positive")
    else ()

  fun validate (lim : t) : unit =
    (checkPos ("maxItems", #maxItems lim);
     checkPos ("maxCapacityDp", #maxCapacityDp lim);
     checkPos ("maxArcFlowStates", #maxArcFlowStates lim);
     checkPos ("maxSubsets", #maxSubsets lim);
     checkPos ("maxElements", #maxElements lim);
     checkPos ("maxJobs", #maxJobs lim);
     checkPos ("maxTasks", #maxTasks lim);
     checkPos ("maxHorizon", #maxHorizon lim);
     checkPos ("maxQapN", #maxQapN lim);
     checkPos ("maxIterations", #maxIterations lim);
     if IntInf.<= (#maxBytes lim, IntInf.fromInt 0) then
       E.fail (E.LimitExceeded, "CombOptLimits.maxBytes must be strictly positive")
     else ())
end
