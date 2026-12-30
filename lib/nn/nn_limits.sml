(* Pre-allocation resource limits and tensor size validation for `lib/nn`.

   Implements: NN_LIMITS *)
structure NnLimits :> NN_LIMITS =
struct
  type limits = {
    maxProtoDepth : int,
    maxMetadataDepth : int,
    maxNodes : int,
    maxTensorBytes : IntInf.int,
    maxHeaderBytes : int,
    maxStringBytes : int,
    maxElements : IntInf.int,
    maxEntries : int,
    maxRank : int,
    maxArrayLen : int,
    maxTokens : int,
    maxMerges : int,
    maxKvSeqLen : int
  }

  type t = limits

  val defaultLimits : limits = {
    maxProtoDepth = 64,
    maxMetadataDepth = 32,
    maxNodes = 1000000,
    maxTensorBytes = IntInf.* (IntInf.fromInt 2, IntInf.fromInt 1073741824),
    maxHeaderBytes = 67108864,
    maxStringBytes = 16777216,
    maxElements = IntInf.fromInt 268435456,
    maxEntries = 100000,
    maxRank = 32,
    maxArrayLen = 10000000,
    maxTokens = 2000000,
    maxMerges = 2000000,
    maxKvSeqLen = 131072
  }

  val strictLimits : limits = {
    maxProtoDepth = 32,
    maxMetadataDepth = 16,
    maxNodes = 100000,
    maxTensorBytes = IntInf.fromInt 67108864,
    maxHeaderBytes = 1048576,
    maxStringBytes = 1048576,
    maxElements = IntInf.fromInt 16777216,
    maxEntries = 10000,
    maxRank = 16,
    maxArrayLen = 1000000,
    maxTokens = 262144,
    maxMerges = 262144,
    maxKvSeqLen = 32768
  }

  val default : t = defaultLimits

  val strict : t = strictLimits

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  val unlimited : t = {
    maxProtoDepth = maxInt31,
    maxMetadataDepth = maxInt31,
    maxNodes = maxInt31,
    maxTensorBytes = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
    maxHeaderBytes = maxInt31,
    maxStringBytes = maxInt31,
    maxElements = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt 1073741824),
    maxEntries = maxInt31,
    maxRank = maxInt31,
    maxArrayLen = maxInt31,
    maxTokens = maxInt31,
    maxMerges = maxInt31,
    maxKvSeqLen = maxInt31
  }

  fun validate (lim : t) : unit =
    let
      val opName = "NnLimits.validate"
      val zeroInf = IntInf.fromInt 0
      fun chkInt (name, v) =
        if v <= 0 then
          NnError.argError (opName, name ^ " must be strictly positive, got " ^ Int.toString v)
        else ()
      fun chkInf (name, v) =
        if IntInf.<= (v, zeroInf) then
          NnError.argError (opName, name ^ " must be strictly positive, got " ^ IntInf.toString v)
        else ()
    in
      chkInt ("maxProtoDepth", #maxProtoDepth lim);
      chkInt ("maxMetadataDepth", #maxMetadataDepth lim);
      chkInt ("maxNodes", #maxNodes lim);
      chkInf ("maxTensorBytes", #maxTensorBytes lim);
      chkInt ("maxHeaderBytes", #maxHeaderBytes lim);
      chkInt ("maxStringBytes", #maxStringBytes lim);
      chkInf ("maxElements", #maxElements lim);
      chkInt ("maxEntries", #maxEntries lim);
      chkInt ("maxRank", #maxRank lim);
      chkInt ("maxArrayLen", #maxArrayLen lim);
      chkInt ("maxTokens", #maxTokens lim);
      chkInt ("maxMerges", #maxMerges lim);
      chkInt ("maxKvSeqLen", #maxKvSeqLen lim)
    end

  fun toTensorLimits (lim : limits) : TensorError.limits = {
    maxRank = #maxRank lim,
    maxElements = #maxElements lim,
    maxBytes = #maxTensorBytes lim,
    maxHeaderBytes = #maxHeaderBytes lim,
    maxEntries = #maxEntries lim,
    maxEinsumOperands = 32,
    maxLapackIter = 64
  }

  fun validateTensorSize (lim : limits) (shape : int list) (elemBytes : int) : unit =
    let
      val opName = "NnLimits.validateTensorSize"
      val () =
        if elemBytes <= 0 then
          NnError.argError (opName, "elemBytes must be positive, got " ^ Int.toString elemBytes)
        else ()
      val rk = List.length shape
      val () =
        if rk > #maxRank lim then
          NnError.limitError (opName,
            "tensor rank " ^ Int.toString rk ^ " exceeds maxRank " ^ Int.toString (#maxRank lim))
        else ()
      fun checkDims ([], hasZero) = hasZero
        | checkDims (d :: ds, hasZero) =
            if d < 0 then
              NnError.shapeError (opName, "negative tensor dimension " ^ Int.toString d)
            else
              checkDims (ds, hasZero orelse d = 0)
      val hasZero = checkDims (shape, false)
      fun prodElems ([], acc) = acc
        | prodElems (d :: ds, acc) =
            let
              val next = IntInf.* (acc, IntInf.fromInt d)
            in
              if IntInf.> (next, #maxElements lim) then
                NnError.limitError (opName,
                  "tensor element count exceeds maxElements "
                  ^ IntInf.toString (#maxElements lim))
              else
                prodElems (ds, next)
            end
      val elems = if hasZero then IntInf.fromInt 0 else prodElems (shape, IntInf.fromInt 1)
      val totalBytes = IntInf.* (elems, IntInf.fromInt elemBytes)
    in
      if IntInf.> (totalBytes, #maxTensorBytes lim) then
        NnError.limitError (opName,
          "tensor byte size " ^ IntInf.toString totalBytes
          ^ " exceeds maxTensorBytes " ^ IntInf.toString (#maxTensorBytes lim))
      else ()
    end
end
