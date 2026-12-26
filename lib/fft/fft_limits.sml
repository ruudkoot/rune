(* Pre-allocation resource bounds shared across `lib/fft`, `lib/fft/autograd`,
   and `lib/fft/plot`.

   Implements: FFT_LIMITS *)
structure FftLimits :> FFT_LIMITS =
struct
  type t = {
    maxElements : IntInf.int,
    maxPlanBytes : IntInf.int,
    maxRank : int,
    maxNufftGrid : IntInf.int,
    maxSegments : int,
    maxWaveletLevel : int
  }

  val default : t = {
    maxElements = IntInf.fromInt 134217728,
    maxPlanBytes = IntInf.fromInt 536870912,
    maxRank = 32,
    maxNufftGrid = IntInf.fromInt 67108864,
    maxSegments = 1048576,
    maxWaveletLevel = 64
  }

  val strict : t = {
    maxElements = IntInf.fromInt 1048576,
    maxPlanBytes = IntInf.fromInt 16777216,
    maxRank = 8,
    maxNufftGrid = IntInf.fromInt 1048576,
    maxSegments = 16384,
    maxWaveletLevel = 24
  }

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  val unlimited : t =
    let
      val bigInf = IntInf.pow (IntInf.fromInt 2, 62)
    in
      {
        maxElements = bigInf,
        maxPlanBytes = bigInf,
        maxRank = maxInt31,
        maxNufftGrid = bigInf,
        maxSegments = maxInt31,
        maxWaveletLevel = maxInt31
      }
    end

  fun validate (lim : t) : unit =
    let
      val zeroInf = IntInf.fromInt 0
      fun chkInt (name, v) =
        if v <= 0 then
          FftError.fail (FftError.InvalidArgument, "FftLimits.validate",
            name ^ " must be > 0, got " ^ Int.toString v)
        else ()
      fun chkInf (name, v) =
        if IntInf.<= (v, zeroInf) then
          FftError.fail (FftError.InvalidArgument, "FftLimits.validate",
            name ^ " must be > 0, got " ^ IntInf.toString v)
        else ()
    in
      chkInf ("maxElements", #maxElements lim);
      chkInf ("maxPlanBytes", #maxPlanBytes lim);
      chkInt ("maxRank", #maxRank lim);
      chkInf ("maxNufftGrid", #maxNufftGrid lim);
      chkInt ("maxSegments", #maxSegments lim);
      chkInt ("maxWaveletLevel", #maxWaveletLevel lim)
    end
end
