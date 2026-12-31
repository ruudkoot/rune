(* Pre-allocation and search resource bounds for `lib/math/cpsat`.

   Implements: CPSAT_LIMITS *)
structure CpSatLimits :> CPSAT_LIMITS =
struct
  type t = {
    maxVars : int,
    maxConstraints : int,
    maxBoolLiterals : int,
    maxDomainIntervals : int,
    maxConflicts : int,
    maxBranches : int,
    maxLpSolves : int,
    maxPresolvePasses : int,
    maxBytes : IntInf.int
  }

  val default : t = {
    maxVars = 200000,
    maxConstraints = 500000,
    maxBoolLiterals = 2000000,
    maxDomainIntervals = 100000,
    maxConflicts = 500000,
    maxBranches = 500000,
    maxLpSolves = 2000,
    maxPresolvePasses = 32,
    maxBytes = IntInf.fromInt (64 * 1024 * 1024)
  }

  val strict : t = {
    maxVars = 2000,
    maxConstraints = 5000,
    maxBoolLiterals = 20000,
    maxDomainIntervals = 2048,
    maxConflicts = 2000,
    maxBranches = 5000,
    maxLpSolves = 64,
    maxPresolvePasses = 8,
    maxBytes = IntInf.fromInt (1024 * 1024)
  }

  val unlimited : t = {
    maxVars = 10000000,
    maxConstraints = 20000000,
    maxBoolLiterals = 100000000,
    maxDomainIntervals = 10000000,
    maxConflicts = 100000000,
    maxBranches = 100000000,
    maxLpSolves = 1000000,
    maxPresolvePasses = 256,
    maxBytes = IntInf.fromInt (1024 * 1024 * 1024)
  }

  fun validate (lim : t) : unit =
    let
      fun chk (name, v) =
        if v <= 0 then
          CpSatError.fail (CpSatError.LimitExceeded, name ^ " must be positive")
        else ()
    in
      chk ("maxVars", #maxVars lim);
      chk ("maxConstraints", #maxConstraints lim);
      chk ("maxBoolLiterals", #maxBoolLiterals lim);
      chk ("maxDomainIntervals", #maxDomainIntervals lim);
      chk ("maxConflicts", #maxConflicts lim);
      chk ("maxBranches", #maxBranches lim);
      chk ("maxLpSolves", #maxLpSolves lim);
      chk ("maxPresolvePasses", #maxPresolvePasses lim);
      if IntInf.<= (#maxBytes lim, IntInf.fromInt 0) then
        CpSatError.fail (CpSatError.LimitExceeded, "maxBytes must be positive")
      else ()
    end
end
