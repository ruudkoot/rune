(* Per-layer key/value attention cache supporting FP32, FP16, and Q8_0
   storage with copy-on-write prefix rollback and sliding-window eviction.

   Implements: LLM_KV_CACHE *)
structure LlmKvCache :> LLM_KV_CACHE =
struct
  structure D = TensorDtype
  structure F16 = D.Float16

  datatype kv_dtype = KvF32 | KvF16 | KvQ8_0

  type layer_buf = {
    kBytes : Word8Array.array,
    vBytes : Word8Array.array,
    committedLen : int ref
  }

  type t = {
    numLayers : int,
    numKvHeads : int,
    headDim : int,
    maxSeqLen : int,
    kvDtype : kv_dtype,
    layerLens : int vector,
    layers : layer_buf vector
  }

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  val f16MaxReal : real = 65504.0

  fun clampF16Scale (x : real) : real =
    if Real.isNan x then 0.0
    else if x > f16MaxReal then f16MaxReal
    else if x < ~f16MaxReal then ~f16MaxReal
    else F16.toReal (F16.fromReal x)

  fun vecByteStrideInf (dt : kv_dtype, headDim : int) : IntInf.int =
    let val hd = IntInf.fromInt headDim
    in
      case dt of
        KvF32 => IntInf.* (hd, IntInf.fromInt 4)
      | KvF16 => IntInf.* (hd, IntInf.fromInt 2)
      | KvQ8_0 =>
          let
            val fullBlocks = headDim div 32
            val rem = headDim mod 32
          in
            IntInf.+ (IntInf.* (IntInf.fromInt fullBlocks, IntInf.fromInt 34),
                      IntInf.fromInt (if rem > 0 then 2 + rem else 0))
          end
    end

  fun vecByteStride (dt : kv_dtype, headDim : int) : int =
    IntInf.toInt (vecByteStrideInf (dt, headDim))

  fun makeEmptyLayerBuf (dt : kv_dtype, numKvHeads : int, maxSeqLen : int, headDim : int) : layer_buf =
    let
      val perVec = vecByteStride (dt, headDim)
      val totalBytes = numKvHeads * maxSeqLen * perVec
    in
      {
        kBytes = Word8Array.array (totalBytes, 0w0),
        vBytes = Word8Array.array (totalBytes, 0w0),
        committedLen = ref 0
      }
    end

  fun cloneLayerBuf (dt : kv_dtype, numKvHeads : int, maxSeqLen : int, headDim : int,
                     src : layer_buf, validLen : int) : layer_buf =
    let
      val perVec = vecByteStride (dt, headDim)
      val totalBytes = numKvHeads * maxSeqLen * perVec
      val kNew = Word8Array.array (totalBytes, 0w0)
      val vNew = Word8Array.array (totalBytes, 0w0)
      val headStride = maxSeqLen * perVec
      val copyPerHead = validLen * perVec
      fun copyHead h =
        if h >= numKvHeads then ()
        else
          let
            val base = h * headStride
            fun copyByte i =
              if i >= copyPerHead then ()
              else
                (Word8Array.update (kNew, base + i, Word8Array.sub (#kBytes src, base + i));
                 Word8Array.update (vNew, base + i, Word8Array.sub (#vBytes src, base + i));
                 copyByte (i + 1))
          in
            copyByte 0;
            copyHead (h + 1)
          end
      val () = copyHead 0
    in
      {kBytes = kNew, vBytes = vNew, committedLen = ref validLen}
    end

  fun create {numLayers : int, numKvHeads : int, headDim : int, maxSeqLen : int, kvDtype : kv_dtype} : t =
    let
      val opName = "LlmKvCache.create"
      val () =
        if numLayers <= 0 orelse numKvHeads <= 0 orelse headDim <= 0 orelse maxSeqLen <= 0 then
          NnError.argError (opName, "numLayers, numKvHeads, headDim, and maxSeqLen must be positive")
        else ()
      val perVecInf = vecByteStrideInf (kvDtype, headDim)
      val perLayerInf =
        IntInf.* (IntInf.* (IntInf.fromInt numKvHeads, IntInf.fromInt maxSeqLen), perVecInf)
      val totalCacheInf =
        IntInf.* (IntInf.* (IntInf.fromInt numLayers, IntInf.fromInt 2), perLayerInf)
      val maxTotalBytes = #maxTensorBytes NnLimits.defaultLimits
      val () =
        if IntInf.> (perLayerInf, maxIntInf) orelse IntInf.> (totalCacheInf, maxTotalBytes) then
          NnError.limitError (opName,
            "KV cache allocation (" ^ IntInf.toString totalCacheInf
            ^ " bytes) exceeds maximum limit")
        else ()
    in
      {
        numLayers = numLayers,
        numKvHeads = numKvHeads,
        headDim = headDim,
        maxSeqLen = maxSeqLen,
        kvDtype = kvDtype,
        layerLens = Vector.tabulate (numLayers, fn _ => 0),
        layers = Vector.tabulate (numLayers, fn _ =>
          makeEmptyLayerBuf (kvDtype, numKvHeads, maxSeqLen, headDim))
      }
    end

  fun seqLen (c : t) : int =
    Vector.foldl Int.max 0 (#layerLens c)

  fun maxSeqLen (c : t) : int = #maxSeqLen c
  fun kvDtype (c : t) : kv_dtype = #kvDtype c
  fun numLayers (c : t) : int = #numLayers c
  fun numKvHeads (c : t) : int = #numKvHeads c
  fun headDim (c : t) : int = #headDim c

  fun safeRound (x : real, lo : int, hi : int) : int =
    if not (Real.isFinite x) then
      if Real.isNan x then 0 else if x > 0.0 then hi else lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else Real.round x

  fun encodeVec (dt : kv_dtype, src : Word8Vector.vector, srcElemOff : int,
                 dst : Word8Array.array, dstByteOff : int, headDim : int) : unit =
    case dt of
      KvF32 =>
        let
          val srcByteOff = srcElemOff * 4
          val n = headDim * 4
          fun loop i =
            if i >= n then ()
            else (Word8Array.update (dst, dstByteOff + i, Word8Vector.sub (src, srcByteOff + i));
                  loop (i + 1))
        in
          loop 0
        end
    | KvF16 =>
        let
          fun loop i =
            if i >= headDim then ()
            else
              let
                val v = BinaryFloat.getF32LE (src, (srcElemOff + i) * 4)
                val bits = Word16.toInt (F16.toBits (F16.fromReal v))
              in
                Binary.setU16LE (dst, dstByteOff + i * 2, bits);
                loop (i + 1)
              end
        in
          loop 0
        end
    | KvQ8_0 =>
        let
          fun quantSlice (elemStart : int, sliceLen : int, byteStart : int) =
            let
              fun findAmax (i, mx) =
                if i >= sliceLen then mx
                else
                  let val v = Real.abs (BinaryFloat.getF32LE (src, (srcElemOff + elemStart + i) * 4))
                  in findAmax (i + 1, Real.max (mx, v)) end
              val amax = findAmax (0, 0.0)
              val df = clampF16Scale (amax / 127.0)
              val id = if not (Real.isFinite df) orelse Real.== (df, 0.0) then 0.0 else 1.0 / df
              val () = Binary.setU16LE (dst, byteStart, Word16.toInt (F16.toBits (F16.fromReal df)))
              fun loopI i =
                if i >= sliceLen then ()
                else
                  let
                    val v = BinaryFloat.getF32LE (src, (srcElemOff + elemStart + i) * 4)
                    val q = safeRound (v * id, ~127, 127)
                  in
                    Binary.setI8 (dst, byteStart + 2 + i, q);
                    loopI (i + 1)
                  end
            in
              loopI 0
            end
          fun loopBlocks (elemPos, bytePos) =
            if elemPos >= headDim then ()
            else
              let
                val len = Int.min (32, headDim - elemPos)
              in
                quantSlice (elemPos, len, bytePos);
                loopBlocks (elemPos + len, bytePos + 2 + len)
              end
        in
          loopBlocks (0, dstByteOff)
        end

  fun decodeVec (dt : kv_dtype, src : Word8Array.array, srcByteOff : int,
                 dst : Word8Array.array, dstElemOff : int, headDim : int) : unit =
    case dt of
      KvF32 =>
        let
          val dstByteOff = dstElemOff * 4
          val n = headDim * 4
          fun loop i =
            if i >= n then ()
            else (Word8Array.update (dst, dstByteOff + i, Word8Array.sub (src, srcByteOff + i));
                  loop (i + 1))
        in
          loop 0
        end
    | KvF16 =>
        let
          fun loop i =
            if i >= headDim then ()
            else
              let
                val bits = Binary.getU16LEArr (src, srcByteOff + i * 2)
                val r = F16.toReal (F16.fromBits (Word16.fromInt bits))
              in
                BinaryFloat.setF32LE (dst, (dstElemOff + i) * 4, r);
                loop (i + 1)
              end
        in
          loop 0
        end
    | KvQ8_0 =>
        let
          fun deqSlice (byteStart : int, elemStart : int, sliceLen : int) =
            let
              val bits = Binary.getU16LEArr (src, byteStart)
              val d = F16.toReal (F16.fromBits (Word16.fromInt bits))
              fun loopI i =
                if i >= sliceLen then ()
                else
                  let
                    val q = Binary.getI8Arr (src, byteStart + 2 + i)
                  in
                    BinaryFloat.setF32LE (dst, (dstElemOff + elemStart + i) * 4, Real.fromInt q * d);
                    loopI (i + 1)
                  end
            in
              loopI 0
            end
          fun loopBlocks (elemPos, bytePos) =
            if elemPos >= headDim then ()
            else
              let val len = Int.min (32, headDim - elemPos)
              in
                deqSlice (bytePos, elemPos, len);
                loopBlocks (elemPos + len, bytePos + 2 + len)
              end
        in
          loopBlocks (0, srcByteOff)
        end

  fun append (layerIdx : int) (k : Tensor.f32, v : Tensor.f32) (c : t) : t =
    let
      val opName = "LlmKvCache.append"
      val () =
        if layerIdx < 0 orelse layerIdx >= #numLayers c then
          NnError.argError (opName, "layerIdx " ^ Int.toString layerIdx ^ " out of bounds")
        else ()
      val (hk, newToks, dk) =
        case Tensor.shape k of
          [a, b, d] => (a, b, d)
        | _ => NnError.shapeError (opName, "expected 3-D k [numKvHeads, newTokens, headDim]")
      val (hv, newToksV, dv) =
        case Tensor.shape v of
          [a, b, d] => (a, b, d)
        | _ => NnError.shapeError (opName, "expected 3-D v [numKvHeads, newTokens, headDim]")
      val () =
        if hk <> #numKvHeads c orelse hv <> #numKvHeads c
           orelse dk <> #headDim c orelse dv <> #headDim c
           orelse newToks <> newToksV then
          NnError.shapeError (opName, "k/v shape does not match cache dimensions")
        else ()
      val curLen = Vector.sub (#layerLens c, layerIdx)
      val () =
        if newToks > #maxSeqLen c - curLen then
          NnError.limitError (opName,
            "KV cache length " ^ IntInf.toString (IntInf.+ (IntInf.fromInt curLen, IntInf.fromInt newToks))
            ^ " exceeds maxSeqLen " ^ Int.toString (#maxSeqLen c))
        else ()
      val nextLen = curLen + newToks
    in
      if newToks = 0 then c
      else
        let
          val origBuf = Vector.sub (#layers c, layerIdx)
          val buf =
            if !(#committedLen origBuf) = curLen then origBuf
            else cloneLayerBuf (#kvDtype c, #numKvHeads c, #maxSeqLen c, #headDim c, origBuf, curLen)
          val kSrc = Tensor.toCompactBytes k
          val vSrc = Tensor.toCompactBytes v
          val perVec = vecByteStride (#kvDtype c, #headDim c)
          val headStride = #maxSeqLen c * perVec
          val dt = #kvDtype c
          val hd = #headDim c
          val nh = #numKvHeads c
          fun writeHead h =
            if h >= nh then ()
            else
              let
                fun writePos p =
                  if p >= newToks then ()
                  else
                    let
                      val srcElemOff = (h * newToks + p) * hd
                      val dstByteOff = h * headStride + (curLen + p) * perVec
                    in
                      encodeVec (dt, kSrc, srcElemOff, #kBytes buf, dstByteOff, hd);
                      encodeVec (dt, vSrc, srcElemOff, #vBytes buf, dstByteOff, hd);
                      writePos (p + 1)
                    end
              in
                writePos 0;
                writeHead (h + 1)
              end
          val () = writeHead 0
          val () = (#committedLen buf) := nextLen
          val layers' =
            Vector.tabulate (#numLayers c, fn i =>
              if i = layerIdx then buf else Vector.sub (#layers c, i))
          val lens' =
            Vector.tabulate (#numLayers c, fn i =>
              if i = layerIdx then nextLen else Vector.sub (#layerLens c, i))
        in
          {
            numLayers = #numLayers c,
            numKvHeads = #numKvHeads c,
            headDim = #headDim c,
            maxSeqLen = #maxSeqLen c,
            kvDtype = #kvDtype c,
            layerLens = lens',
            layers = layers'
          }
        end
    end

  fun getLayer (layerIdx : int) (c : t) : Tensor.f32 * Tensor.f32 =
    let
      val opName = "LlmKvCache.getLayer"
      val () =
        if layerIdx < 0 orelse layerIdx >= #numLayers c then
          NnError.argError (opName, "layerIdx " ^ Int.toString layerIdx ^ " out of bounds")
        else ()
      val curLen = Vector.sub (#layerLens c, layerIdx)
      val nh = #numKvHeads c
      val hd = #headDim c
    in
      if curLen = 0 then
        (Tensor.zeros D.f32 [nh, 0, hd], Tensor.zeros D.f32 [nh, 0, hd])
      else
        let
          val buf = Vector.sub (#layers c, layerIdx)
          val perVec = vecByteStride (#kvDtype c, hd)
          val headStride = #maxSeqLen c * perVec
          val outBytesInf =
            IntInf.* (IntInf.* (IntInf.* (IntInf.fromInt nh, IntInf.fromInt curLen),
                                IntInf.fromInt hd), IntInf.fromInt 4)
          val () =
            if IntInf.> (outBytesInf, maxIntInf) then
              NnError.limitError (opName, "KV cache layer F32 output exceeds addressable int range")
            else ()
          val outBytes = IntInf.toInt outBytesInf
          val kOut = Word8Array.array (outBytes, 0w0)
          val vOut = Word8Array.array (outBytes, 0w0)
          val dt = #kvDtype c
          fun readHead h =
            if h >= nh then ()
            else
              let
                fun readPos p =
                  if p >= curLen then ()
                  else
                    let
                      val srcByteOff = h * headStride + p * perVec
                      val dstElemOff = (h * curLen + p) * hd
                    in
                      decodeVec (dt, #kBytes buf, srcByteOff, kOut, dstElemOff, hd);
                      decodeVec (dt, #vBytes buf, srcByteOff, vOut, dstElemOff, hd);
                      readPos (p + 1)
                    end
              in
                readPos 0;
                readHead (h + 1)
              end
          val () = readHead 0
        in
          (Tensor.fromBytes D.f32 {shape = [nh, curLen, hd], order = Tensor.COrder, bytes = Word8Array.vector kOut},
           Tensor.fromBytes D.f32 {shape = [nh, curLen, hd], order = Tensor.COrder, bytes = Word8Array.vector vOut})
        end
    end

  fun truncateTo (newLen : int) (c : t) : t =
    let
      val opName = "LlmKvCache.truncateTo"
      val cur = seqLen c
      val () =
        if newLen < 0 orelse newLen > cur then
          NnError.argError (opName, "newLen " ^ Int.toString newLen ^ " out of [0, " ^ Int.toString cur ^ "]")
        else ()
    in
      {
        numLayers = #numLayers c,
        numKvHeads = #numKvHeads c,
        headDim = #headDim c,
        maxSeqLen = #maxSeqLen c,
        kvDtype = #kvDtype c,
        layerLens = Vector.map (fn l => Int.min (l, newLen)) (#layerLens c),
        layers = #layers c
      }
    end

  fun slideWindow (keepLen : int) (c : t) : t =
    let
      val opName = "LlmKvCache.slideWindow"
      val () =
        if keepLen < 0 then
          NnError.argError (opName, "keepLen must be non-negative")
        else ()
      val perVec = vecByteStride (#kvDtype c, #headDim c)
      val headStride = #maxSeqLen c * perVec
      val nh = #numKvHeads c
      fun slideLayer l =
        let
          val curLen = Vector.sub (#layerLens c, l)
          val orig = Vector.sub (#layers c, l)
        in
          if curLen <= keepLen then (curLen, orig)
          else if keepLen = 0 then
            (0, makeEmptyLayerBuf (#kvDtype c, nh, #maxSeqLen c, #headDim c))
          else
            let
              val fresh = makeEmptyLayerBuf (#kvDtype c, nh, #maxSeqLen c, #headDim c)
              val dropPos = curLen - keepLen
              val copyBytes = keepLen * perVec
              fun copyHead h =
                if h >= nh then ()
                else
                  let
                    val srcBase = h * headStride + dropPos * perVec
                    val dstBase = h * headStride
                    fun loop i =
                      if i >= copyBytes then ()
                      else
                        (Word8Array.update (#kBytes fresh, dstBase + i, Word8Array.sub (#kBytes orig, srcBase + i));
                         Word8Array.update (#vBytes fresh, dstBase + i, Word8Array.sub (#vBytes orig, srcBase + i));
                         loop (i + 1))
                  in
                    loop 0;
                    copyHead (h + 1)
                  end
              val () = copyHead 0
              val () = (#committedLen fresh) := keepLen
            in
              (keepLen, fresh)
            end
        end
      val slid = Vector.tabulate (#numLayers c, slideLayer)
    in
      {
        numLayers = #numLayers c,
        numKvHeads = #numKvHeads c,
        headDim = #headDim c,
        maxSeqLen = #maxSeqLen c,
        kvDtype = #kvDtype c,
        layerLens = Vector.map #1 slid,
        layers = Vector.map #2 slid
      }
    end

  fun reset (c : t) : t =
    truncateTo 0 c
end
