(* Pre-allocation and solver resource bounds for `lib/math/interp`.

   Implements: INTERP_LIMITS *)
structure InterpLimits :> INTERP_LIMITS =
struct
  type t = {
    maxNodes : int,
    maxDim : int,
    maxDegree : int,
    maxKnots : int,
    maxIter : int,
    maxCells : IntInf.int
  }

  val default : t = {
    maxNodes = 1000000,
    maxDim = 16,
    maxDegree = 64,
    maxKnots = 100000,
    maxIter = 10000,
    maxCells = IntInf.fromInt 16777216
  }

  val strict : t = {
    maxNodes = 4096,
    maxDim = 6,
    maxDegree = 16,
    maxKnots = 1024,
    maxIter = 500,
    maxCells = IntInf.fromInt 65536
  }

  val unlimited : t = {
    maxNodes = 100000000,
    maxDim = 64,
    maxDegree = 256,
    maxKnots = 10000000,
    maxIter = 1000000,
    maxCells = IntInf.fromInt 1073741824
  }

  fun validate (lim : t) : unit =
    let
      val zero = IntInf.fromInt 0
    in
      if #maxNodes lim <= 0 then
        InterpError.fail (InterpError.LimitExceeded, "InterpLimits: maxNodes must be positive")
      else if #maxDim lim <= 0 then
        InterpError.fail (InterpError.LimitExceeded, "InterpLimits: maxDim must be positive")
      else if #maxDegree lim <= 0 then
        InterpError.fail (InterpError.LimitExceeded, "InterpLimits: maxDegree must be positive")
      else if #maxKnots lim <= 0 then
        InterpError.fail (InterpError.LimitExceeded, "InterpLimits: maxKnots must be positive")
      else if #maxIter lim <= 0 then
        InterpError.fail (InterpError.LimitExceeded, "InterpLimits: maxIter must be positive")
      else if IntInf.<= (#maxCells lim, zero) then
        InterpError.fail (InterpError.LimitExceeded, "InterpLimits: maxCells must be positive")
      else ()
    end
end
