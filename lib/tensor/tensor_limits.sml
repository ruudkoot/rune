(* Pre-allocation and solver resource bounds shared across `lib/tensor` and
   `lib/tensor/io` to guard against shape-overflow and header bombs.

   Implements: TENSOR_LIMITS *)
structure TensorLimits :> TENSOR_LIMITS =
struct
  type t = {
    maxRank : int,
    maxElements : IntInf.int,
    maxBytes : IntInf.int,
    maxHeaderBytes : int,
    maxEntries : int,
    maxEinsumOperands : int,
    maxLapackIter : int
  }

  val default : t = {
    maxRank = 32,
    maxElements = IntInf.fromInt 100000000,
    maxBytes = IntInf.fromInt 536870912,
    maxHeaderBytes = 1048576,
    maxEntries = 10000,
    maxEinsumOperands = 32,
    maxLapackIter = 64
  }

  val strict : t = {
    maxRank = 16,
    maxElements = IntInf.fromInt 1048576,
    maxBytes = IntInf.fromInt 8388608,
    maxHeaderBytes = 65536,
    maxEntries = 1024,
    maxEinsumOperands = 16,
    maxLapackIter = 64
  }

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  val unlimited : t = {
    maxRank = maxInt31,
    maxElements = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
    maxBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
    maxHeaderBytes = maxInt31,
    maxEntries = maxInt31,
    maxEinsumOperands = maxInt31,
    maxLapackIter = maxInt31
  }

  fun validate (lim : t) : unit =
    let
      val zeroInf = IntInf.fromInt 0
      fun chkInt (name, v) =
        if v <= 0 then
          TensorError.fail (TensorError.LimitExceeded,
            "TensorLimits.validate: " ^ name ^ " must be > 0, got " ^ Int.toString v)
        else ()
      fun chkInf (name, v) =
        if IntInf.<= (v, zeroInf) then
          TensorError.fail (TensorError.LimitExceeded,
            "TensorLimits.validate: " ^ name ^ " must be > 0, got " ^ IntInf.toString v)
        else ()
    in
      chkInt ("maxRank", #maxRank lim);
      chkInf ("maxElements", #maxElements lim);
      chkInf ("maxBytes", #maxBytes lim);
      chkInt ("maxHeaderBytes", #maxHeaderBytes lim);
      chkInt ("maxEntries", #maxEntries lim);
      chkInt ("maxEinsumOperands", #maxEinsumOperands lim);
      chkInt ("maxLapackIter", #maxLapackIter lim)
    end
end
