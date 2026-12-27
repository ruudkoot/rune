(* Pre-allocation and factorization resource limits shared across
   `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

   Implements: SPARSE_LIMITS *)
structure SparseLimits :> SPARSE_LIMITS =
struct
  type t = {
    maxDim : int,
    maxNnz : int,
    maxFactorNnz : int,
    maxDenseBytes : IntInf.int,
    maxFormatBytes : IntInf.int,
    maxTensorRank : int,
    maxBlockSize : int
  }

  val default : t = {
    maxDim = 100000000,
    maxNnz = 50000000,
    maxFactorNnz = 50000000,
    maxDenseBytes = IntInf.fromInt 268435456,
    maxFormatBytes = IntInf.fromInt 268435456,
    maxTensorRank = 16,
    maxBlockSize = 256
  }

  val strict : t = {
    maxDim = 10000000,
    maxNnz = 2000000,
    maxFactorNnz = 2000000,
    maxDenseBytes = IntInf.fromInt 8388608,
    maxFormatBytes = IntInf.fromInt 8388608,
    maxTensorRank = 12,
    maxBlockSize = 64
  }

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  val unlimited : t = {
    maxDim = maxInt31,
    maxNnz = maxInt31,
    maxFactorNnz = maxInt31,
    maxDenseBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
    maxFormatBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
    maxTensorRank = maxInt31,
    maxBlockSize = maxInt31
  }

  fun validate (lim : t) : unit =
    let
      val zeroInf = IntInf.fromInt 0
      fun chkInt (name, v) =
        if v <= 0 then
          SparseError.fail (SparseError.InvalidOption,
            "SparseLimits.validate: " ^ name ^ " must be > 0, got " ^ Int.toString v)
        else ()
      fun chkInf (name, v) =
        if IntInf.<= (v, zeroInf) then
          SparseError.fail (SparseError.InvalidOption,
            "SparseLimits.validate: " ^ name ^ " must be > 0, got " ^ IntInf.toString v)
        else ()
    in
      chkInt ("maxDim", #maxDim lim);
      chkInt ("maxNnz", #maxNnz lim);
      chkInt ("maxFactorNnz", #maxFactorNnz lim);
      chkInf ("maxDenseBytes", #maxDenseBytes lim);
      chkInf ("maxFormatBytes", #maxFormatBytes lim);
      chkInt ("maxTensorRank", #maxTensorRank lim);
      chkInt ("maxBlockSize", #maxBlockSize lim)
    end
end
