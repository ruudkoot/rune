(* Pre-allocation and solver resource bounds for `lib/math/opt`.

   Implements: OPT_LIMITS *)
structure OptLimits :> OPT_LIMITS =
struct
  type t = {
    maxVars : int,
    maxCons : int,
    maxNnz : int,
    maxSdpDim : int,
    maxIter : int,
    maxFuncEvals : int,
    maxBbNodes : int,
    maxBytes : IntInf.int
  }

  val default : t = {
    maxVars = 100000,
    maxCons = 100000,
    maxNnz = 2000000,
    maxSdpDim = 256,
    maxIter = 10000,
    maxFuncEvals = 100000,
    maxBbNodes = 50000,
    maxBytes = IntInf.fromInt (64 * 1024 * 1024)
  }

  val strict : t = {
    maxVars = 1000,
    maxCons = 1000,
    maxNnz = 20000,
    maxSdpDim = 32,
    maxIter = 500,
    maxFuncEvals = 2000,
    maxBbNodes = 500,
    maxBytes = IntInf.fromInt (1024 * 1024)
  }

  val unlimited : t = {
    maxVars = 10000000,
    maxCons = 10000000,
    maxNnz = 100000000,
    maxSdpDim = 2048,
    maxIter = 1000000,
    maxFuncEvals = 10000000,
    maxBbNodes = 10000000,
    maxBytes = IntInf.fromInt (1024 * 1024 * 1024)
  }

  fun validate (lim : t) : unit =
    let
      fun chk (name, v) =
        if v <= 0 then
          OptError.fail (OptError.LimitExceeded, name ^ " must be positive")
        else ()
    in
      chk ("maxVars", #maxVars lim);
      chk ("maxCons", #maxCons lim);
      chk ("maxNnz", #maxNnz lim);
      chk ("maxSdpDim", #maxSdpDim lim);
      chk ("maxIter", #maxIter lim);
      chk ("maxFuncEvals", #maxFuncEvals lim);
      chk ("maxBbNodes", #maxBbNodes lim);
      if IntInf.<= (#maxBytes lim, IntInf.fromInt 0) then
        OptError.fail (OptError.LimitExceeded, "maxBytes must be positive")
      else ()
    end
end
