(* Pre-allocation and solver resource limits for `lib/math/routing`.

   Implements: ROUTING_LIMITS *)
structure RoutingLimits :> ROUTING_LIMITS =
struct
  type t = {
    maxNodes : int,
    maxVehicles : int,
    maxDimensions : int,
    maxDisjunctions : int,
    maxLsSteps : int,
    maxSolutions : int,
    maxIlsIters : int,
    maxBytes : IntInf.int
  }

  val default : t = {
    maxNodes = 10000,
    maxVehicles = 1000,
    maxDimensions = 32,
    maxDisjunctions = 10000,
    maxLsSteps = 100000,
    maxSolutions = 10000,
    maxIlsIters = 1000,
    maxBytes = IntInf.fromInt (64 * 1024 * 1024)
  }

  val strict : t = {
    maxNodes = 256,
    maxVehicles = 64,
    maxDimensions = 8,
    maxDisjunctions = 256,
    maxLsSteps = 2000,
    maxSolutions = 200,
    maxIlsIters = 50,
    maxBytes = IntInf.fromInt (1024 * 1024)
  }

  val unlimited : t = {
    maxNodes = 1000000,
    maxVehicles = 100000,
    maxDimensions = 256,
    maxDisjunctions = 1000000,
    maxLsSteps = 10000000,
    maxSolutions = 1000000,
    maxIlsIters = 100000,
    maxBytes = IntInf.fromInt (1024 * 1024 * 1024)
  }

  fun validate (lim : t) : unit =
    let
      fun chk (name, v) =
        if v <= 0 then
          RoutingError.fail (RoutingError.LimitExceeded, name ^ " must be positive")
        else ()
    in
      chk ("maxNodes", #maxNodes lim);
      chk ("maxVehicles", #maxVehicles lim);
      chk ("maxDimensions", #maxDimensions lim);
      chk ("maxDisjunctions", #maxDisjunctions lim);
      chk ("maxLsSteps", #maxLsSteps lim);
      chk ("maxSolutions", #maxSolutions lim);
      chk ("maxIlsIters", #maxIlsIters lim);
      if IntInf.<= (#maxBytes lim, IntInf.fromInt 0) then
        RoutingError.fail (RoutingError.LimitExceeded, "maxBytes must be positive")
      else ()
    end
end
