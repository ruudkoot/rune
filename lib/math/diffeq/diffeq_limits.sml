(* Pre-allocation and solver resource bounds for `lib/math/diffeq`.

   Implements: DIFFEQ_LIMITS *)
structure DiffEqLimits :> DIFFEQ_LIMITS =
struct
  type t = {
    maxStateDim : int,
    maxSteps : int,
    maxMeshNodes : int,
    maxNewtonIter : int,
    maxQuadNodes : int,
    maxBytes : IntInf.int
  }

  val default : t = {
    maxStateDim = 10000,
    maxSteps = 200000,
    maxMeshNodes = 20000,
    maxNewtonIter = 100,
    maxQuadNodes = 8192,
    maxBytes = IntInf.fromInt 134217728
  }

  val strict : t = {
    maxStateDim = 256,
    maxSteps = 10000,
    maxMeshNodes = 1024,
    maxNewtonIter = 40,
    maxQuadNodes = 512,
    maxBytes = IntInf.fromInt 4194304
  }

  val unlimited : t = {
    maxStateDim = 1000000,
    maxSteps = 10000000,
    maxMeshNodes = 1000000,
    maxNewtonIter = 10000,
    maxQuadNodes = 262144,
    maxBytes = IntInf.fromInt 1073741824
  }

  fun validate (lim : t) : unit =
    let
      val zero = IntInf.fromInt 0
    in
      if #maxStateDim lim <= 0 then
        DiffEqError.fail (DiffEqError.LimitExceeded, "DiffEqLimits: maxStateDim must be positive")
      else if #maxSteps lim <= 0 then
        DiffEqError.fail (DiffEqError.LimitExceeded, "DiffEqLimits: maxSteps must be positive")
      else if #maxMeshNodes lim <= 0 then
        DiffEqError.fail (DiffEqError.LimitExceeded, "DiffEqLimits: maxMeshNodes must be positive")
      else if #maxNewtonIter lim <= 0 then
        DiffEqError.fail (DiffEqError.LimitExceeded, "DiffEqLimits: maxNewtonIter must be positive")
      else if #maxQuadNodes lim <= 0 then
        DiffEqError.fail (DiffEqError.LimitExceeded, "DiffEqLimits: maxQuadNodes must be positive")
      else if IntInf.<= (#maxBytes lim, zero) then
        DiffEqError.fail (DiffEqError.LimitExceeded, "DiffEqLimits: maxBytes must be positive")
      else ()
    end
end
