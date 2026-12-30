(* Pre-allocation and solver resource bounds for `lib/math/pde`.

   Implements: PDE_LIMITS *)
structure PdeLimits :> PDE_LIMITS =
struct
  type t = {
    maxGridNodes : int,
    maxElements : int,
    maxTimeSteps : int,
    maxRefinementLevels : int,
    maxComponents : int,
    maxBytes : IntInf.int
  }

  val default : t = {
    maxGridNodes = 262144,
    maxElements = 524288,
    maxTimeSteps = 200000,
    maxRefinementLevels = 10,
    maxComponents = 64,
    maxBytes = IntInf.fromInt (256 * 1024 * 1024)
  }

  val strict : t = {
    maxGridNodes = 16384,
    maxElements = 32768,
    maxTimeSteps = 20000,
    maxRefinementLevels = 5,
    maxComponents = 16,
    maxBytes = IntInf.fromInt (4 * 1024 * 1024)
  }

  val unlimited : t = {
    maxGridNodes = 100000000,
    maxElements = 200000000,
    maxTimeSteps = 100000000,
    maxRefinementLevels = 32,
    maxComponents = 10000,
    maxBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt (1024 * 1024 * 1024))
  }

  fun validate ({maxGridNodes, maxElements, maxTimeSteps,
                 maxRefinementLevels, maxComponents, maxBytes} : t) : unit =
    if maxGridNodes <= 0 then
      PdeError.fail (PdeError.LimitExceeded, "PdeLimits.validate: maxGridNodes must be positive")
    else if maxElements <= 0 then
      PdeError.fail (PdeError.LimitExceeded, "PdeLimits.validate: maxElements must be positive")
    else if maxTimeSteps <= 0 then
      PdeError.fail (PdeError.LimitExceeded, "PdeLimits.validate: maxTimeSteps must be positive")
    else if maxRefinementLevels <= 0 then
      PdeError.fail (PdeError.LimitExceeded, "PdeLimits.validate: maxRefinementLevels must be positive")
    else if maxComponents <= 0 then
      PdeError.fail (PdeError.LimitExceeded, "PdeLimits.validate: maxComponents must be positive")
    else if IntInf.<= (maxBytes, IntInf.fromInt 0) then
      PdeError.fail (PdeError.LimitExceeded, "PdeLimits.validate: maxBytes must be positive")
    else ()
end
