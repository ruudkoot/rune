(* High-level N-dimensional Fourier transforms (`fft`, `ifft`, `fft2`, `fftn`,
   `rfft`, `irfft`, `hfft`, `ihfft`), frequency grids, and spectrum shifts over
   `F64`/`C128` and `F32`/`C64` tensors.

   Implements: FFT *)
structure Fft :> FFT =
struct
  structure K = FftKernels

  datatype norm = datatype FftPlan.norm

  type opts1d = {
    n : int option,
    axis : int,
    norm : norm,
    limits : FftError.limits
  }

  type optsNd = {
    s : int list option,
    axes : int list option,
    norm : norm,
    limits : FftError.limits
  }

  val defaultOpts1d : opts1d = {
    n = NONE,
    axis = ~1,
    norm = Backward,
    limits = FftError.defaultLimits
  }

  val defaultOptsNd : optsNd = {
    s = NONE,
    axes = NONE,
    norm = Backward,
    limits = FftError.defaultLimits
  }

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)

  val maxWord8ArrInf : IntInf.int = IntInf.fromInt Word8Array.maxLen
  val maxWord8VecInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  (* ---- Common Validation, Limits & Axis Helpers ---- *)

  fun prodShapeInf (shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun checkByteBufInf (ctx : string, bytesInf : IntInf.int) : int =
    if IntInf.> (bytesInf, maxWord8ArrInf) orelse IntInf.> (bytesInf, maxWord8VecInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "byte buffer size " ^ IntInf.toString bytesInf ^ " exceeds Word8Array/Word8Vector maxLen")
    else IntInf.toInt bytesInf

  fun checkOutShapeLimits (ctx : string, lim : FftError.limits, shp : int list,
                           realsPerElem : int, bytesPerElem : int) : int =
    let
      val () = K.checkRank (ctx, lim, List.length shp)
      val elemsInf = prodShapeInf shp
      val () = K.checkElements (ctx, lim, elemsInf)
      val () =
        if IntInf.> (elemsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds machine int range")
        else ()
      val () =
        if realsPerElem > 0 then
          let val _ = K.checkRealBufInf (ctx, IntInf.* (IntInf.fromInt realsPerElem, elemsInf))
          in () end
        else ()
      val () =
        if bytesPerElem > 0 then
          let val _ = checkByteBufInf (ctx, IntInf.* (IntInf.fromInt bytesPerElem, elemsInf))
          in () end
        else ()
    in
      IntInf.toInt elemsInf
    end

  fun checkPlanLimitsOnly (ctx : string, lim : FftError.limits, n : int, bytesPerElem : int) : unit =
    let
      val () = K.checkElements (ctx, lim, IntInf.fromInt n)
      val bytesInf = IntInf.* (IntInf.fromInt bytesPerElem, IntInf.fromInt n)
    in
      if IntInf.> (bytesInf, #maxPlanBytes lim) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "plan memory " ^ IntInf.toString bytesInf ^ " bytes exceeds maxPlanBytes ("
          ^ IntInf.toString (#maxPlanBytes lim) ^ ")")
      else ()
    end

  val normalizeAxis = FftUtil.normalizeAxis
  val normalizeAxesList = FftUtil.normalizeAxesList
  val resolveNdSpecs = FftUtil.resolveNdSpecs
  val replaceAt = FftUtil.replaceAt
  val splitShapeAround = FftUtil.splitShapeAround

  fun scaleFactor (n : int, forward : bool, nm : norm) : real =
    case nm of
      Backward => if forward then 1.0 else 1.0 / Real.fromInt n
    | Ortho => 1.0 / Math.sqrt (Real.fromInt n)
    | Forward => if forward then 1.0 / Real.fromInt n else 1.0
    | Unnormalized => 1.0

  fun swapNorm (nm : norm) : norm =
    case nm of
      Backward => Forward
    | Forward => Backward
    | Ortho => Ortho
    | Unnormalized => Unnormalized

  fun scaleRealArr (arr : RealArray.array, lenReals : int, sc : real) : unit =
    if Real.== (sc, 1.0) then ()
    else
      let
        fun lp i =
          if i >= lenReals then ()
          else (RealArray.update (arr, i, sc * RealArray.sub (arr, i)); lp (i + 1))
      in
        lp 0
      end

  fun conjRealArr (arr : RealArray.array, nCplx : int) : unit =
    let
      fun lp i =
        if i >= nCplx then ()
        else
          let val idx = 2 * i + 1
          in RealArray.update (arr, idx, ~(RealArray.sub (arr, idx))); lp (i + 1) end
    in
      lp 0
    end

  fun copyRealsFromVec (src : RealVector.vector, srcOff : int,
                        dst : RealArray.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (
          RealArray.update (dst, dstOff + i, RealVector.sub (src, srcOff + i));
          lp (i + 1)
        )
    in
      lp 0
    end

  fun zeroReals (arr : RealArray.array, off : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (RealArray.update (arr, off + i, 0.0); lp (i + 1))
    in
      lp 0
    end

  fun copyRealsArr (src : RealArray.array, srcOff : int,
                    dst : RealArray.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (
          RealArray.update (dst, dstOff + i, RealArray.sub (src, srcOff + i));
          lp (i + 1)
        )
    in
      lp 0
    end

  fun copyBytesFromVec (src : Word8Vector.vector, srcOff : int,
                        dst : Word8Array.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (
          Word8Array.update (dst, dstOff + i, Word8Vector.sub (src, srcOff + i));
          lp (i + 1)
        )
    in
      lp 0
    end

  fun zeroBytes (arr : Word8Array.array, off : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (Word8Array.update (arr, off + i, 0w0); lp (i + 1))
    in
      lp 0
    end

  fun copyBytesArr (src : Word8Array.array, srcOff : int,
                    dst : Word8Array.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (
          Word8Array.update (dst, dstOff + i, Word8Array.sub (src, srcOff + i));
          lp (i + 1)
        )
    in
      lp 0
    end

  fun scaleF32Bytes (arr : Word8Array.array, nF32 : int, sc : real) : unit =
    if Real.== (sc, 1.0) then ()
    else
      let
        fun lp i =
          if i >= nF32 then ()
          else
            let
              val v = Real32.toLarge (PackReal32Little.subArr (arr, i))
              val v' = Real32.fromLarge IEEEReal.TO_NEAREST (sc * v)
            in
              PackReal32Little.update (arr, i, v');
              lp (i + 1)
            end
      in
        lp 0
      end

  fun packRealArrToF32Bytes (src : RealArray.array, nF32 : int) : Word8Vector.vector =
    let
      val outBytes = Word8Array.array (nF32 * 4, 0w0)
      fun lp i =
        if i >= nF32 then ()
        else (
          PackReal32Little.update (outBytes, i,
            Real32.fromLarge IEEEReal.TO_NEAREST (RealArray.sub (src, i)));
          lp (i + 1)
        )
      val () = lp 0
    in
      Word8Array.vector outBytes
    end

  fun unpackF32BytesToRealArr (bytes : Word8Vector.vector, nF32 : int) : RealArray.array =
    let
      val arr = RealArray.array (nF32, 0.0)
      fun lp i =
        if i >= nF32 then ()
        else (
          RealArray.update (arr, i, Real32.toLarge (PackReal32Little.subVec (bytes, i)));
          lp (i + 1)
        )
      val () = lp 0
    in
      arr
    end

  (* ---- Unboxed 1-D Axis Passes over RealArray (C128 / F64) ---- *)

  fun toKernelNorm (nm : norm) : K.norm =
    case nm of
      Backward => K.Backward
    | Ortho => K.Ortho
    | Forward => K.Forward
    | Unnormalized => K.Unnormalized

  fun c128ArrayAxisPassPrebuilt (ctx : string, forward : bool, nOpt : int option, ax : int,
                                 nm : norm, lim : FftError.limits, prebuilt : K.c128_plan option)
                                (shp : int list, srcVec : RealVector.vector) : int list * RealVector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val n = case nOpt of SOME v => v | NONE => inLen
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "FFT length must be positive, got " ^ Int.toString n)
        else ()
      val outShp = replaceAt (shp, ax, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 2, 0)
      val b = FftBackend.currentBackend ()
      val hookOpt = if n >= #minSize b then #fftC128 b else NONE
      val planOpt =
        case hookOpt of
          SOME _ => (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
        | NONE =>
            (case prebuilt of
               SOME pl => SOME pl
             | NONE => SOME (K.planC128WithLimits lim n))
    in
      if outElems = 0 then (outShp, RealVector.fromList [])
      else
        let
          val copyLen = Int.min (inLen, n)
        in
          case hookOpt of
            SOME cb =>
              let
                val dir = if forward then FftBackend.Forward else FftBackend.Inverse
                val scFac = scaleFactor (n, forward, nm)
              in
                if outerProd = 1 andalso innerProd = 1 andalso n = inLen then
                  let
                    val outArr = RealArray.array (2 * n, 0.0)
                    val () = cb {n = n, dir = dir, src = srcVec, srcOff = 0, dst = outArr, dstOff = 0}
                    val () = scaleRealArr (outArr, 2 * n, scFac)
                  in
                    (outShp, RealArray.vector outArr)
                  end
                else
                  let
                    val outArr = RealArray.array (2 * outElems, 0.0)
                    val fiberArr = RealArray.array (2 * n, 0.0)
                    val dstFiber = RealArray.array (2 * n, 0.0)
                    fun runOne () =
                      let
                        val () = cb {n = n, dir = dir, src = RealArray.vector fiberArr, srcOff = 0,
                                     dst = dstFiber, dstOff = 0}
                      in
                        scaleRealArr (dstFiber, 2 * n, scFac)
                      end
                    fun loopOuter oIdx =
                      if oIdx >= outerProd then ()
                      else if innerProd = 1 then
                        let
                          val srcBase = 2 * oIdx * inLen
                          val dstBase = 2 * oIdx * n
                        in
                          copyRealsFromVec (srcVec, srcBase, fiberArr, 0, 2 * copyLen);
                          zeroReals (fiberArr, 2 * copyLen, 2 * (n - copyLen));
                          runOne ();
                          copyRealsArr (dstFiber, 0, outArr, dstBase, 2 * n);
                          loopOuter (oIdx + 1)
                        end
                      else
                        let
                          fun loopInner kIdx =
                            if kIdx >= innerProd then ()
                            else
                              let
                                fun gather j =
                                  if j >= copyLen then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * inLen + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (fiberArr, 2 * j, RealVector.sub (srcVec, p));
                                      RealArray.update (fiberArr, 2 * j + 1, RealVector.sub (srcVec, p + 1));
                                      gather (j + 1)
                                    end
                                val () = gather 0
                                val () = zeroReals (fiberArr, 2 * copyLen, 2 * (n - copyLen))
                                val () = runOne ()
                                fun scatter j =
                                  if j >= n then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * n + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (outArr, p, RealArray.sub (dstFiber, 2 * j));
                                      RealArray.update (outArr, p + 1, RealArray.sub (dstFiber, 2 * j + 1));
                                      scatter (j + 1)
                                    end
                              in
                                scatter 0;
                                loopInner (kIdx + 1)
                              end
                        in
                          loopInner 0;
                          loopOuter (oIdx + 1)
                        end
                  in
                    loopOuter 0;
                    (outShp, RealArray.vector outArr)
                  end
              end
          | NONE =>
              let
                val pl = valOf planOpt
                val sc = K.allocScratch pl
                val execOpts = {forward = forward, norm = toKernelNorm nm}
              in
                if outerProd = 1 andalso innerProd = 1 then
                  let
                    val outArr = RealArray.array (2 * n, 0.0)
                    val () = copyRealsFromVec (srcVec, 0, outArr, 0, 2 * copyLen)
                    val () = K.execC128InPlace (pl, sc) execOpts outArr
                  in
                    (outShp, RealArray.vector outArr)
                  end
                else
                  let
                    val outArr = RealArray.array (2 * outElems, 0.0)
                    val fiberArr = RealArray.array (2 * n, 0.0)
                    fun loopOuter oIdx =
                      if oIdx >= outerProd then ()
                      else if innerProd = 1 then
                        let
                          val srcBase = 2 * oIdx * inLen
                          val dstBase = 2 * oIdx * n
                        in
                          copyRealsFromVec (srcVec, srcBase, fiberArr, 0, 2 * copyLen);
                          zeroReals (fiberArr, 2 * copyLen, 2 * (n - copyLen));
                          K.execC128InPlace (pl, sc) execOpts fiberArr;
                          copyRealsArr (fiberArr, 0, outArr, dstBase, 2 * n);
                          loopOuter (oIdx + 1)
                        end
                      else
                        let
                          fun loopInner kIdx =
                            if kIdx >= innerProd then ()
                            else
                              let
                                fun gather j =
                                  if j >= copyLen then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * inLen + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (fiberArr, 2 * j, RealVector.sub (srcVec, p));
                                      RealArray.update (fiberArr, 2 * j + 1, RealVector.sub (srcVec, p + 1));
                                      gather (j + 1)
                                    end
                                val () = gather 0
                                val () = zeroReals (fiberArr, 2 * copyLen, 2 * (n - copyLen))
                                val () = K.execC128InPlace (pl, sc) execOpts fiberArr
                                fun scatter j =
                                  if j >= n then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * n + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (outArr, p, RealArray.sub (fiberArr, 2 * j));
                                      RealArray.update (outArr, p + 1, RealArray.sub (fiberArr, 2 * j + 1));
                                      scatter (j + 1)
                                    end
                              in
                                scatter 0;
                                loopInner (kIdx + 1)
                              end
                        in
                          loopInner 0;
                          loopOuter (oIdx + 1)
                        end
                  in
                    loopOuter 0;
                    (outShp, RealArray.vector outArr)
                  end
              end
        end
    end

  fun c128ArrayAxisPass (ctx : string, forward : bool, nOpt : int option, ax : int,
                         nm : norm, lim : FftError.limits) =
    c128ArrayAxisPassPrebuilt (ctx, forward, nOpt, ax, nm, lim, NONE)

  fun rfftArrayAxisPassPrebuilt (ctx : string, conjOutput : bool, nOpt : int option, ax : int,
                                 nm : norm, lim : FftError.limits, prebuilt : K.rfft_plan option)
                                (shp : int list, srcVec : RealVector.vector) : int list * RealVector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val n = case nOpt of SOME v => v | NONE => inLen
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "RFFT length must be positive, got " ^ Int.toString n)
        else ()
      val half = n div 2 + 1
      val outShp = replaceAt (shp, ax, half)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 2, 0)
      val b = FftBackend.currentBackend ()
      val hookOpt = if n >= #minSize b then #rfftF64 b else NONE
      val planOpt =
        case hookOpt of
          SOME _ => (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
        | NONE =>
            (case prebuilt of
               SOME pl => SOME pl
             | NONE => SOME (K.planRfftWithLimits lim n))
    in
      if outElems = 0 then (outShp, RealVector.fromList [])
      else
        let
          val copyLen = Int.min (inLen, n)
        in
          case hookOpt of
            SOME cb =>
              let
                val scFac = scaleFactor (n, true, nm)
              in
                if outerProd = 1 andalso innerProd = 1 andalso n = inLen then
                  let
                    val outArr = RealArray.array (2 * half, 0.0)
                    val () = cb {n = n, src = srcVec, srcOff = 0, dst = outArr, dstOff = 0}
                    val () = scaleRealArr (outArr, 2 * half, scFac)
                    val () = if conjOutput then conjRealArr (outArr, half) else ()
                  in
                    (outShp, RealArray.vector outArr)
                  end
                else
                  let
                    val outArr = RealArray.array (2 * outElems, 0.0)
                    val fiberArr = RealArray.array (n, 0.0)
                    val dstFiber = RealArray.array (2 * half, 0.0)
                    fun runOne () =
                      let
                        val () = cb {n = n, src = RealArray.vector fiberArr, srcOff = 0,
                                     dst = dstFiber, dstOff = 0}
                        val () = scaleRealArr (dstFiber, 2 * half, scFac)
                      in
                        if conjOutput then conjRealArr (dstFiber, half) else ()
                      end
                    fun loopOuter oIdx =
                      if oIdx >= outerProd then ()
                      else if innerProd = 1 then
                        let
                          val srcBase = oIdx * inLen
                          val dstBase = 2 * oIdx * half
                        in
                          copyRealsFromVec (srcVec, srcBase, fiberArr, 0, copyLen);
                          zeroReals (fiberArr, copyLen, n - copyLen);
                          runOne ();
                          copyRealsArr (dstFiber, 0, outArr, dstBase, 2 * half);
                          loopOuter (oIdx + 1)
                        end
                      else
                        let
                          fun loopInner kIdx =
                            if kIdx >= innerProd then ()
                            else
                              let
                                fun gather j =
                                  if j >= copyLen then ()
                                  else (
                                    RealArray.update (fiberArr, j,
                                      RealVector.sub (srcVec, (oIdx * inLen + j) * innerProd + kIdx));
                                    gather (j + 1)
                                  )
                                val () = gather 0
                                val () = zeroReals (fiberArr, copyLen, n - copyLen)
                                val () = runOne ()
                                fun scatter j =
                                  if j >= half then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * half + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (outArr, p, RealArray.sub (dstFiber, 2 * j));
                                      RealArray.update (outArr, p + 1, RealArray.sub (dstFiber, 2 * j + 1));
                                      scatter (j + 1)
                                    end
                              in
                                scatter 0;
                                loopInner (kIdx + 1)
                              end
                        in
                          loopInner 0;
                          loopOuter (oIdx + 1)
                        end
                  in
                    loopOuter 0;
                    (outShp, RealArray.vector outArr)
                  end
              end
          | NONE =>
              let
                val pl = valOf planOpt
                val sc = K.allocRfftScratch pl
                val execOpts = {norm = toKernelNorm nm}
              in
                if outerProd = 1 andalso innerProd = 1 andalso n = inLen then
                  let
                    val outArr = RealArray.array (2 * half, 0.0)
                    val () = K.execRfftInto (pl, sc) execOpts {src = srcVec, dst = outArr}
                    val () = if conjOutput then conjRealArr (outArr, half) else ()
                  in
                    (outShp, RealArray.vector outArr)
                  end
                else
                  let
                    val outArr = RealArray.array (2 * outElems, 0.0)
                    val fiberArr = RealArray.array (n, 0.0)
                    val dstFiber = RealArray.array (2 * half, 0.0)
                    fun loopOuter oIdx =
                      if oIdx >= outerProd then ()
                      else if innerProd = 1 then
                        let
                          val srcBase = oIdx * inLen
                          val dstBase = 2 * oIdx * half
                        in
                          copyRealsFromVec (srcVec, srcBase, fiberArr, 0, copyLen);
                          zeroReals (fiberArr, copyLen, n - copyLen);
                          K.execRfftArrayInto (pl, sc) execOpts
                            {src = fiberArr, dst = dstFiber};
                          if conjOutput then conjRealArr (dstFiber, half) else ();
                          copyRealsArr (dstFiber, 0, outArr, dstBase, 2 * half);
                          loopOuter (oIdx + 1)
                        end
                      else
                        let
                          fun loopInner kIdx =
                            if kIdx >= innerProd then ()
                            else
                              let
                                fun gather j =
                                  if j >= copyLen then ()
                                  else (
                                    RealArray.update (fiberArr, j,
                                      RealVector.sub (srcVec, (oIdx * inLen + j) * innerProd + kIdx));
                                    gather (j + 1)
                                  )
                                val () = gather 0
                                val () = zeroReals (fiberArr, copyLen, n - copyLen)
                                val () = K.execRfftArrayInto (pl, sc) execOpts
                                           {src = fiberArr, dst = dstFiber}
                                val () = if conjOutput then conjRealArr (dstFiber, half) else ()
                                fun scatter j =
                                  if j >= half then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * half + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (outArr, p, RealArray.sub (dstFiber, 2 * j));
                                      RealArray.update (outArr, p + 1, RealArray.sub (dstFiber, 2 * j + 1));
                                      scatter (j + 1)
                                    end
                              in
                                scatter 0;
                                loopInner (kIdx + 1)
                              end
                        in
                          loopInner 0;
                          loopOuter (oIdx + 1)
                        end
                  in
                    loopOuter 0;
                    (outShp, RealArray.vector outArr)
                  end
              end
        end
    end

  fun rfftArrayAxisPass (ctx : string, conjOutput : bool, nOpt : int option, ax : int,
                         nm : norm, lim : FftError.limits) =
    rfftArrayAxisPassPrebuilt (ctx, conjOutput, nOpt, ax, nm, lim, NONE)

  fun irfftArrayAxisPassPrebuilt (ctx : string, conjInput : bool, nOpt : int option, ax : int,
                                  nm : norm, lim : FftError.limits, prebuilt : K.rfft_plan option)
                                 (shp : int list, srcVec : RealVector.vector) : int list * RealVector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input axis length must be positive, got " ^ Int.toString inLen)
        else ()
      val n = case nOpt of SOME v => v | NONE => 2 * (inLen - 1)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "IRFFT output length must be positive, got " ^ Int.toString n)
        else ()
      val half = n div 2 + 1
      val outShp = replaceAt (shp, ax, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 1, 0)
      val b = FftBackend.currentBackend ()
      val hookOpt = if n >= #minSize b then #irfftF64 b else NONE
      val planOpt =
        case hookOpt of
          SOME _ => (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
        | NONE =>
            (case prebuilt of
               SOME pl => SOME pl
             | NONE => SOME (K.planRfftWithLimits lim n))
    in
      if outElems = 0 then (outShp, RealVector.fromList [])
      else
        let
          val copyLen = Int.min (inLen, half)
          val imSign = if conjInput then ~1.0 else 1.0
        in
          case hookOpt of
            SOME cb =>
              let
                val scFac = scaleFactor (n, false, nm)
              in
                if outerProd = 1 andalso innerProd = 1 andalso half = inLen andalso not conjInput then
                  let
                    val outArr = RealArray.array (n, 0.0)
                    val () = cb {n = n, src = srcVec, srcOff = 0, dst = outArr, dstOff = 0}
                    val () = scaleRealArr (outArr, n, scFac)
                  in
                    (outShp, RealArray.vector outArr)
                  end
                else
                  let
                    val outArr = RealArray.array (outElems, 0.0)
                    val fiberArr = RealArray.array (2 * half, 0.0)
                    val dstFiber = RealArray.array (n, 0.0)
                    fun runOne () =
                      let
                        val () = cb {n = n, src = RealArray.vector fiberArr, srcOff = 0,
                                     dst = dstFiber, dstOff = 0}
                      in
                        scaleRealArr (dstFiber, n, scFac)
                      end
                    fun loadContig srcBase =
                      let
                        fun lp j =
                          if j >= copyLen then ()
                          else (
                            RealArray.update (fiberArr, 2 * j, RealVector.sub (srcVec, srcBase + 2 * j));
                            RealArray.update (fiberArr, 2 * j + 1, imSign * RealVector.sub (srcVec, srcBase + 2 * j + 1));
                            lp (j + 1)
                          )
                      in
                        lp 0;
                        zeroReals (fiberArr, 2 * copyLen, 2 * (half - copyLen))
                      end
                    fun loopOuter oIdx =
                      if oIdx >= outerProd then ()
                      else if innerProd = 1 then
                        let
                          val srcBase = 2 * oIdx * inLen
                          val dstBase = oIdx * n
                        in
                          loadContig srcBase;
                          runOne ();
                          copyRealsArr (dstFiber, 0, outArr, dstBase, n);
                          loopOuter (oIdx + 1)
                        end
                      else
                        let
                          fun loopInner kIdx =
                            if kIdx >= innerProd then ()
                            else
                              let
                                fun gather j =
                                  if j >= copyLen then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * inLen + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (fiberArr, 2 * j, RealVector.sub (srcVec, p));
                                      RealArray.update (fiberArr, 2 * j + 1, imSign * RealVector.sub (srcVec, p + 1));
                                      gather (j + 1)
                                    end
                                val () = gather 0
                                val () = zeroReals (fiberArr, 2 * copyLen, 2 * (half - copyLen))
                                val () = runOne ()
                                fun scatter j =
                                  if j >= n then ()
                                  else (
                                    RealArray.update (outArr, (oIdx * n + j) * innerProd + kIdx,
                                      RealArray.sub (dstFiber, j));
                                    scatter (j + 1)
                                  )
                              in
                                scatter 0;
                                loopInner (kIdx + 1)
                              end
                        in
                          loopInner 0;
                          loopOuter (oIdx + 1)
                        end
                  in
                    loopOuter 0;
                    (outShp, RealArray.vector outArr)
                  end
              end
          | NONE =>
              let
                val pl = valOf planOpt
                val sc = K.allocRfftScratch pl
                val execOpts = {norm = toKernelNorm nm}
              in
                if outerProd = 1 andalso innerProd = 1 andalso half = inLen andalso not conjInput then
                  let
                    val outArr = RealArray.array (n, 0.0)
                    val () = K.execIrfftInto (pl, sc) execOpts {src = srcVec, dst = outArr}
                  in
                    (outShp, RealArray.vector outArr)
                  end
                else
                  let
                    val outArr = RealArray.array (outElems, 0.0)
                    val fiberArr = RealArray.array (2 * half, 0.0)
                    val dstFiber = RealArray.array (n, 0.0)
                    fun loadContig srcBase =
                      let
                        fun lp j =
                          if j >= copyLen then ()
                          else (
                            RealArray.update (fiberArr, 2 * j, RealVector.sub (srcVec, srcBase + 2 * j));
                            RealArray.update (fiberArr, 2 * j + 1, imSign * RealVector.sub (srcVec, srcBase + 2 * j + 1));
                            lp (j + 1)
                          )
                      in
                        lp 0;
                        zeroReals (fiberArr, 2 * copyLen, 2 * (half - copyLen))
                      end
                    fun loopOuter oIdx =
                      if oIdx >= outerProd then ()
                      else if innerProd = 1 then
                        let
                          val srcBase = 2 * oIdx * inLen
                          val dstBase = oIdx * n
                        in
                          loadContig srcBase;
                          K.execIrfftArrayInto (pl, sc) execOpts
                            {src = fiberArr, dst = dstFiber};
                          copyRealsArr (dstFiber, 0, outArr, dstBase, n);
                          loopOuter (oIdx + 1)
                        end
                      else
                        let
                          fun loopInner kIdx =
                            if kIdx >= innerProd then ()
                            else
                              let
                                fun gather j =
                                  if j >= copyLen then ()
                                  else
                                    let
                                      val p = 2 * ((oIdx * inLen + j) * innerProd + kIdx)
                                    in
                                      RealArray.update (fiberArr, 2 * j, RealVector.sub (srcVec, p));
                                      RealArray.update (fiberArr, 2 * j + 1, imSign * RealVector.sub (srcVec, p + 1));
                                      gather (j + 1)
                                    end
                                val () = gather 0
                                val () = zeroReals (fiberArr, 2 * copyLen, 2 * (half - copyLen))
                                val () = K.execIrfftArrayInto (pl, sc) execOpts
                                           {src = fiberArr, dst = dstFiber}
                                fun scatter j =
                                  if j >= n then ()
                                  else (
                                    RealArray.update (outArr, (oIdx * n + j) * innerProd + kIdx,
                                      RealArray.sub (dstFiber, j));
                                    scatter (j + 1)
                                  )
                              in
                                scatter 0;
                                loopInner (kIdx + 1)
                              end
                        in
                          loopInner 0;
                          loopOuter (oIdx + 1)
                        end
                  in
                    loopOuter 0;
                    (outShp, RealArray.vector outArr)
                  end
              end
        end
    end

  fun irfftArrayAxisPass (ctx : string, conjInput : bool, nOpt : int option, ax : int,
                          nm : norm, lim : FftError.limits) =
    irfftArrayAxisPassPrebuilt (ctx, conjInput, nOpt, ax, nm, lim, NONE)

  (* ---- Byte-Level Backend Dispatch Passes (C64 / F32) ---- *)

  fun c64BackendAxisPass (ctx : string, forward : bool, n : int, ax : int,
                          nm : norm, lim : FftError.limits,
                          cb : FftBackend.c64_1d_args -> unit)
                         (shp : int list, srcBytes : Word8Vector.vector)
      : int list * Word8Vector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val outShp = replaceAt (shp, ax, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 0, 8)
      val () = checkPlanLimitsOnly (ctx, lim, n, 8)
    in
      if outElems = 0 then (outShp, Word8Vector.fromList [])
      else
        let
          val dir = if forward then FftBackend.Forward else FftBackend.Inverse
          val scFac = scaleFactor (n, forward, nm)
          val copyLen = Int.min (inLen, n)
        in
          if outerProd = 1 andalso innerProd = 1 andalso n = inLen then
            let
              val outArr = Word8Array.array (8 * n, 0w0)
              val () = cb {n = n, dir = dir, src = srcBytes, srcOff = 0, dst = outArr, dstOff = 0}
              val () = scaleF32Bytes (outArr, 2 * n, scFac)
            in
              (outShp, Word8Array.vector outArr)
            end
          else
            let
              val outArr = Word8Array.array (8 * outElems, 0w0)
              val fiberArr = Word8Array.array (8 * n, 0w0)
              val dstFiber = Word8Array.array (8 * n, 0w0)
              fun runOne () =
                (cb {n = n, dir = dir, src = Word8Array.vector fiberArr, srcOff = 0,
                     dst = dstFiber, dstOff = 0};
                 scaleF32Bytes (dstFiber, 2 * n, scFac))
              fun loopOuter oIdx =
                if oIdx >= outerProd then ()
                else if innerProd = 1 then
                  let
                    val srcBase = 8 * oIdx * inLen
                    val dstBase = 8 * oIdx * n
                  in
                    copyBytesFromVec (srcBytes, srcBase, fiberArr, 0, 8 * copyLen);
                    zeroBytes (fiberArr, 8 * copyLen, 8 * (n - copyLen));
                    runOne ();
                    copyBytesArr (dstFiber, 0, outArr, dstBase, 8 * n);
                    loopOuter (oIdx + 1)
                  end
                else
                  let
                    fun loopInner kIdx =
                      if kIdx >= innerProd then ()
                      else
                        let
                          fun gather j =
                            if j >= copyLen then ()
                            else
                              let val p = 8 * ((oIdx * inLen + j) * innerProd + kIdx)
                              in copyBytesFromVec (srcBytes, p, fiberArr, 8 * j, 8); gather (j + 1) end
                          val () = gather 0
                          val () = zeroBytes (fiberArr, 8 * copyLen, 8 * (n - copyLen))
                          val () = runOne ()
                          fun scatter j =
                            if j >= n then ()
                            else
                              let val p = 8 * ((oIdx * n + j) * innerProd + kIdx)
                              in copyBytesArr (dstFiber, 8 * j, outArr, p, 8); scatter (j + 1) end
                        in
                          scatter 0;
                          loopInner (kIdx + 1)
                        end
                  in
                    loopInner 0;
                    loopOuter (oIdx + 1)
                  end
            in
              loopOuter 0;
              (outShp, Word8Array.vector outArr)
            end
        end
    end

  fun rfftF32BackendAxisPass (ctx : string, conjOutput : bool, n : int, ax : int,
                              nm : norm, lim : FftError.limits,
                              cb : FftBackend.r2c_f32_args -> unit)
                             (shp : int list, srcBytes : Word8Vector.vector)
      : int list * Word8Vector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val half = n div 2 + 1
      val outShp = replaceAt (shp, ax, half)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 0, 8)
      val () = checkPlanLimitsOnly (ctx, lim, n, 8)
      fun conjC64Bytes (arr : Word8Array.array, countCplx : int) : unit =
        let
          fun lp j =
            if j >= countCplx then ()
            else
              let
                val imIdx = 2 * j + 1
                val v = Real32.toLarge (PackReal32Little.subArr (arr, imIdx))
              in
                PackReal32Little.update (arr, imIdx, Real32.fromLarge IEEEReal.TO_NEAREST (~v));
                lp (j + 1)
              end
        in
          lp 0
        end
    in
      if outElems = 0 then (outShp, Word8Vector.fromList [])
      else
        let
          val scFac = scaleFactor (n, true, nm)
          val copyLen = Int.min (inLen, n)
        in
          if outerProd = 1 andalso innerProd = 1 andalso n = inLen then
            let
              val outArr = Word8Array.array (8 * half, 0w0)
              val () = cb {n = n, src = srcBytes, srcOff = 0, dst = outArr, dstOff = 0}
              val () = scaleF32Bytes (outArr, 2 * half, scFac)
              val () = if conjOutput then conjC64Bytes (outArr, half) else ()
            in
              (outShp, Word8Array.vector outArr)
            end
          else
            let
              val outArr = Word8Array.array (8 * outElems, 0w0)
              val fiberArr = Word8Array.array (4 * n, 0w0)
              val dstFiber = Word8Array.array (8 * half, 0w0)
              fun runOne () =
                (cb {n = n, src = Word8Array.vector fiberArr, srcOff = 0,
                     dst = dstFiber, dstOff = 0};
                 scaleF32Bytes (dstFiber, 2 * half, scFac);
                 if conjOutput then conjC64Bytes (dstFiber, half) else ())
              fun loopOuter oIdx =
                if oIdx >= outerProd then ()
                else if innerProd = 1 then
                  let
                    val srcBase = 4 * oIdx * inLen
                    val dstBase = 8 * oIdx * half
                  in
                    copyBytesFromVec (srcBytes, srcBase, fiberArr, 0, 4 * copyLen);
                    zeroBytes (fiberArr, 4 * copyLen, 4 * (n - copyLen));
                    runOne ();
                    copyBytesArr (dstFiber, 0, outArr, dstBase, 8 * half);
                    loopOuter (oIdx + 1)
                  end
                else
                  let
                    fun loopInner kIdx =
                      if kIdx >= innerProd then ()
                      else
                        let
                          fun gather j =
                            if j >= copyLen then ()
                            else
                              let val p = 4 * ((oIdx * inLen + j) * innerProd + kIdx)
                              in copyBytesFromVec (srcBytes, p, fiberArr, 4 * j, 4); gather (j + 1) end
                          val () = gather 0
                          val () = zeroBytes (fiberArr, 4 * copyLen, 4 * (n - copyLen))
                          val () = runOne ()
                          fun scatter j =
                            if j >= half then ()
                            else
                              let val p = 8 * ((oIdx * half + j) * innerProd + kIdx)
                              in copyBytesArr (dstFiber, 8 * j, outArr, p, 8); scatter (j + 1) end
                        in
                          scatter 0;
                          loopInner (kIdx + 1)
                        end
                  in
                    loopInner 0;
                    loopOuter (oIdx + 1)
                  end
            in
              loopOuter 0;
              (outShp, Word8Array.vector outArr)
            end
        end
    end

  fun irfftF32BackendAxisPass (ctx : string, conjInput : bool, n : int, ax : int,
                               nm : norm, lim : FftError.limits,
                               cb : FftBackend.c2r_f32_args -> unit)
                              (shp : int list, srcBytes : Word8Vector.vector)
      : int list * Word8Vector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val half = n div 2 + 1
      val outShp = replaceAt (shp, ax, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 0, 4)
      val () = checkPlanLimitsOnly (ctx, lim, n, 8)
      fun conjC64Bytes (arr : Word8Array.array, countCplx : int) : unit =
        let
          fun lp j =
            if j >= countCplx then ()
            else
              let
                val imIdx = 2 * j + 1
                val v = Real32.toLarge (PackReal32Little.subArr (arr, imIdx))
              in
                PackReal32Little.update (arr, imIdx, Real32.fromLarge IEEEReal.TO_NEAREST (~v));
                lp (j + 1)
              end
        in
          lp 0
        end
    in
      if outElems = 0 then (outShp, Word8Vector.fromList [])
      else
        let
          val scFac = scaleFactor (n, false, nm)
          val copyLen = Int.min (inLen, half)
        in
          if outerProd = 1 andalso innerProd = 1 andalso half = inLen andalso not conjInput then
            let
              val outArr = Word8Array.array (4 * n, 0w0)
              val () = cb {n = n, src = srcBytes, srcOff = 0, dst = outArr, dstOff = 0}
              val () = scaleF32Bytes (outArr, n, scFac)
            in
              (outShp, Word8Array.vector outArr)
            end
          else
            let
              val outArr = Word8Array.array (4 * outElems, 0w0)
              val fiberArr = Word8Array.array (8 * half, 0w0)
              val dstFiber = Word8Array.array (4 * n, 0w0)
              fun runOne () =
                (if conjInput then conjC64Bytes (fiberArr, copyLen) else ();
                 cb {n = n, src = Word8Array.vector fiberArr, srcOff = 0,
                     dst = dstFiber, dstOff = 0};
                 scaleF32Bytes (dstFiber, n, scFac))
              fun loopOuter oIdx =
                if oIdx >= outerProd then ()
                else if innerProd = 1 then
                  let
                    val srcBase = 8 * oIdx * inLen
                    val dstBase = 4 * oIdx * n
                  in
                    copyBytesFromVec (srcBytes, srcBase, fiberArr, 0, 8 * copyLen);
                    zeroBytes (fiberArr, 8 * copyLen, 8 * (half - copyLen));
                    runOne ();
                    copyBytesArr (dstFiber, 0, outArr, dstBase, 4 * n);
                    loopOuter (oIdx + 1)
                  end
                else
                  let
                    fun loopInner kIdx =
                      if kIdx >= innerProd then ()
                      else
                        let
                          fun gather j =
                            if j >= copyLen then ()
                            else
                              let val p = 8 * ((oIdx * inLen + j) * innerProd + kIdx)
                              in copyBytesFromVec (srcBytes, p, fiberArr, 8 * j, 8); gather (j + 1) end
                          val () = gather 0
                          val () = zeroBytes (fiberArr, 8 * copyLen, 8 * (half - copyLen))
                          val () = runOne ()
                          fun scatter j =
                            if j >= n then ()
                            else
                              let val p = 4 * ((oIdx * n + j) * innerProd + kIdx)
                              in copyBytesArr (dstFiber, 4 * j, outArr, p, 4); scatter (j + 1) end
                        in
                          scatter 0;
                          loopInner (kIdx + 1)
                        end
                  in
                    loopInner 0;
                    loopOuter (oIdx + 1)
                  end
            in
              loopOuter 0;
              (outShp, Word8Array.vector outArr)
            end
        end
    end

  (* ---- Public C128 Operations ---- *)

  fun fft1dCore (ctx : string, forward : bool, opts : opts1d, x : Tensor.c128) : Tensor.c128 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val srcVec = Tensor.toComplex128RealVector x
      val (outShp, outVec) =
        c128ArrayAxisPass (ctx, forward, #n opts, ax, #norm opts, lim) (shp, srcVec)
    in
      Tensor.fromComplex128RealVector (outShp, outVec)
    end

  fun fftOpts opts x = fft1dCore ("Fft.fftOpts", true, opts, x)
  fun ifftOpts opts x = fft1dCore ("Fft.ifftOpts", false, opts, x)
  fun fft x = fft1dCore ("Fft.fft", true, defaultOpts1d, x)
  fun ifft x = fft1dCore ("Fft.ifft", false, defaultOpts1d, x)

  fun fftnCore (ctx : string, forward : bool, opts : optsNd, x : Tensor.c128) : Tensor.c128 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.copy x
      else
        let
          val b = FftBackend.currentBackend ()
          val hasHook = Option.isSome (#fftC128 b)
          (* Pre-validate all intermediate & final shapes + limits and build pure-SML plans once. *)
          fun precheck ([], _, acc) = List.rev acc
            | precheck ((ax, nOpt) :: rest, curShp, acc) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "FFT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 2, 0)
                  val plOpt =
                    if hasHook andalso n >= #minSize b then
                      (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
                    else SOME (K.planC128WithLimits lim n)
                in
                  precheck (rest, nextShp, (ax, SOME n, plOpt) :: acc)
                end
          val plannedSpecs = precheck (specs, shp, [])
          val initVec = Tensor.toComplex128RealVector x
          val (finalShp, finalVec) =
            List.foldl (fn ((ax, nOpt, plOpt), (curShp, curVec)) =>
              c128ArrayAxisPassPrebuilt (ctx, forward, nOpt, ax, #norm opts, lim, plOpt) (curShp, curVec))
              (shp, initVec) plannedSpecs
        in
          Tensor.fromComplex128RealVector (finalShp, finalVec)
        end
    end

  fun fftn opts x = fftnCore ("Fft.fftn", true, opts, x)
  fun ifftn opts x = fftnCore ("Fft.ifftn", false, opts, x)

  fun fft2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Fft.fft2",
        "fft2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else fftnCore ("Fft.fft2", true, {s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  fun ifft2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Fft.ifft2",
        "ifft2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else fftnCore ("Fft.ifft2", false, {s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  (* ---- Public C64 Operations ---- *)

  fun c64SinglePass (ctx : string, forward : bool, nOpt : int option, ax : int,
                     nm : norm, lim : FftError.limits, z : Tensor.c64) : Tensor.c64 =
    let
      val shp = Tensor.shape z
      val rk = List.length shp
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size z))
      val normAx = normalizeAxis (ctx, rk, ax)
      val inLen = List.nth (shp, normAx)
      val n = case nOpt of SOME v => v | NONE => inLen
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "FFT length must be positive, got " ^ Int.toString n)
        else ()
      val outShp = replaceAt (shp, normAx, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 0, 8)
      val b = FftBackend.currentBackend ()
      val hookOpt = if n >= #minSize b then #fftC64 b else NONE
      val inBytes = Tensor.toCompactBytes z
    in
      case hookOpt of
        SOME cb =>
          let
            val (_, outBytes) =
              c64BackendAxisPass (ctx, forward, n, normAx, nm, lim, cb) (shp, inBytes)
          in
            if outElems = 0 then Tensor.zeros TensorDtype.c64 outShp
            else Tensor.fromBytes TensorDtype.c64 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
          end
      | NONE =>
          let
            val inReals = RealArray.vector (unpackF32BytesToRealArr (inBytes, 2 * Tensor.size z))
            val (_, outVec) =
              c128ArrayAxisPass (ctx, forward, SOME n, normAx, nm, lim) (shp, inReals)
          in
            if outElems = 0 then Tensor.zeros TensorDtype.c64 outShp
            else
              let
                val outArr = RealArray.array (2 * outElems, 0.0)
                val () = RealArray.copyVec {src = outVec, dst = outArr, di = 0}
                val outBytes = packRealArrToF32Bytes (outArr, 2 * outElems)
              in
                Tensor.fromBytes TensorDtype.c64 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
              end
          end
    end

  fun fftOptsC64 opts z = c64SinglePass ("Fft.fftOptsC64", true, #n opts, #axis opts, #norm opts, #limits opts, z)
  fun ifftOptsC64 opts z = c64SinglePass ("Fft.ifftOptsC64", false, #n opts, #axis opts, #norm opts, #limits opts, z)
  fun fftC64 z = fftOptsC64 defaultOpts1d z
  fun ifftC64 z = ifftOptsC64 defaultOpts1d z

  fun fftnC64Core (ctx : string, forward : bool, opts : optsNd, z : Tensor.c64) : Tensor.c64 =
    let
      val shp = Tensor.shape z
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size z))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.copy z
      else
        let
          val b = FftBackend.currentBackend ()
          val hasHook = Option.isSome (#fftC64 b)
          val hasC128Hook = Option.isSome (#fftC128 b)
          fun precheck ([], curShp, anyHookHit, acc) = (curShp, anyHookHit, List.rev acc)
            | precheck ((ax, nOpt) :: rest, curShp, anyHookHit, acc) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "FFT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 2, 8)
                  val axisC64Hook = hasHook andalso n >= #minSize b
                  val plOpt =
                    if axisC64Hook then (checkPlanLimitsOnly (ctx, lim, n, 8); NONE)
                    else if hasC128Hook andalso n >= #minSize b then (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
                    else SOME (K.planC128WithLimits lim n)
                  val hit = anyHookHit orelse axisC64Hook
                in
                  precheck (rest, nextShp, hit, (ax, SOME n, plOpt) :: acc)
                end
          val (finalShp, useBytePath, plannedSpecs) = precheck (specs, shp, false, [])
          val finalElems = checkOutShapeLimits (ctx, lim, finalShp, 2, 8)
        in
          if finalElems = 0 then Tensor.zeros TensorDtype.c64 finalShp
          else if useBytePath then
            let
              val initBytes = Tensor.toCompactBytes z
              val (_, outBytes) =
                List.foldl (fn ((ax, nOpt, plOpt), (curShp, curBytes)) =>
                  let
                    val n = case nOpt of SOME v => v | NONE => List.nth (curShp, ax)
                  in
                    if n >= #minSize b then
                      case #fftC64 b of
                        SOME cb => c64BackendAxisPass (ctx, forward, n, ax, #norm opts, lim, cb) (curShp, curBytes)
                      | NONE =>
                          let
                            val curElems = prodShapeInf curShp
                            val inReals = RealArray.vector (unpackF32BytesToRealArr (curBytes, 2 * IntInf.toInt curElems))
                            val (nShp, nReals) = c128ArrayAxisPassPrebuilt (ctx, forward, SOME n, ax, #norm opts, lim, plOpt) (curShp, inReals)
                            val nArr = RealArray.array (RealVector.length nReals, 0.0)
                            val () = RealArray.copyVec {src = nReals, dst = nArr, di = 0}
                          in
                            (nShp, packRealArrToF32Bytes (nArr, RealVector.length nReals))
                          end
                    else
                      let
                        val curElems = prodShapeInf curShp
                        val inReals = RealArray.vector (unpackF32BytesToRealArr (curBytes, 2 * IntInf.toInt curElems))
                        val (nShp, nReals) = c128ArrayAxisPassPrebuilt (ctx, forward, SOME n, ax, #norm opts, lim, plOpt) (curShp, inReals)
                        val nArr = RealArray.array (RealVector.length nReals, 0.0)
                        val () = RealArray.copyVec {src = nReals, dst = nArr, di = 0}
                      in
                        (nShp, packRealArrToF32Bytes (nArr, RealVector.length nReals))
                      end
                  end) (shp, initBytes) plannedSpecs
            in
              Tensor.fromBytes TensorDtype.c64 {shape = finalShp, order = Tensor.COrder, bytes = outBytes}
            end
          else
            let
              val inBytes = Tensor.toCompactBytes z
              val initVec = RealArray.vector (unpackF32BytesToRealArr (inBytes, 2 * Tensor.size z))
              val (_, finalVec) =
                List.foldl (fn ((ax, nOpt, plOpt), (curShp, curVec)) =>
                  c128ArrayAxisPassPrebuilt (ctx, forward, nOpt, ax, #norm opts, lim, plOpt) (curShp, curVec))
                  (shp, initVec) plannedSpecs
              val outArr = RealArray.array (2 * finalElems, 0.0)
              val () = RealArray.copyVec {src = finalVec, dst = outArr, di = 0}
              val outBytes = packRealArrToF32Bytes (outArr, 2 * finalElems)
            in
              Tensor.fromBytes TensorDtype.c64 {shape = finalShp, order = Tensor.COrder, bytes = outBytes}
            end
        end
    end

  fun fftnC64 opts z = fftnC64Core ("Fft.fftnC64", true, opts, z)
  fun ifftnC64 opts z = fftnC64Core ("Fft.ifftnC64", false, opts, z)

  (* ---- Public F64 <-> C128 Operations ---- *)

  fun rfft1dCore (ctx : string, conjOut : bool, opts : opts1d, x : Tensor.f64) : Tensor.c128 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val srcVec = Tensor.toRealVector x
      val (outShp, outVec) =
        rfftArrayAxisPass (ctx, conjOut, #n opts, ax, #norm opts, lim) (shp, srcVec)
    in
      Tensor.fromComplex128RealVector (outShp, outVec)
    end

  fun irfft1dCore (ctx : string, conjIn : bool, opts : opts1d, z : Tensor.c128) : Tensor.f64 =
    let
      val shp = Tensor.shape z
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size z))
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val srcVec = Tensor.toComplex128RealVector z
      val (outShp, outVec) =
        irfftArrayAxisPass (ctx, conjIn, #n opts, ax, #norm opts, lim) (shp, srcVec)
    in
      Tensor.fromRealVector (outShp, outVec)
    end

  fun rfftOpts opts x = rfft1dCore ("Fft.rfftOpts", false, opts, x)
  fun irfftOpts opts z = irfft1dCore ("Fft.irfftOpts", false, opts, z)
  fun rfft x = rfft1dCore ("Fft.rfft", false, defaultOpts1d, x)
  fun irfft nOpt z =
    irfft1dCore ("Fft.irfft", false, {n = nOpt, axis = ~1, norm = Backward, limits = FftError.defaultLimits}, z)

  fun hfft opts z =
    let
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      irfft1dCore ("Fft.hfft", true, opts', z)
    end

  fun ihfft opts x =
    let
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      rfft1dCore ("Fft.ihfft", true, opts', x)
    end

  fun rfftnCore (ctx : string, opts : optsNd, x : Tensor.f64) : Tensor.c128 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.cast TensorDtype.c128 x
      else
        let
          val revSpecs = List.rev specs
          val lastSpec = List.hd revSpecs
          val initSpecs = List.rev (List.tl revSpecs)
          (* Pre-validate rfft on lastSpec followed by fft on initSpecs *)
          val (lastAx, lastNOpt) = lastSpec
          val b = FftBackend.currentBackend ()
          val hasRfftHook = Option.isSome (#rfftF64 b)
          val hasC128Hook = Option.isSome (#fftC128 b)
          val lastInLen = List.nth (shp, lastAx)
          val lastN = case lastNOpt of SOME v => v | NONE => lastInLen
          val () =
            if lastN <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "RFFT length must be positive, got " ^ Int.toString lastN)
            else ()
          val lastHalf = lastN div 2 + 1
          val shpAfterRfft = replaceAt (shp, lastAx, lastHalf)
          val _ = checkOutShapeLimits (ctx, lim, shpAfterRfft, 2, 0)
          val rfftPlOpt =
            if hasRfftHook andalso lastN >= #minSize b then
              (checkPlanLimitsOnly (ctx, lim, lastN, 16); NONE)
            else SOME (K.planRfftWithLimits lim lastN)
          fun precheckC ([], _, acc) = List.rev acc
            | precheckC ((ax, nOpt) :: rest, curShp, acc) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "FFT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 2, 0)
                  val plOpt =
                    if hasC128Hook andalso n >= #minSize b then
                      (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
                    else SOME (K.planC128WithLimits lim n)
                in
                  precheckC (rest, nextShp, (ax, SOME n, plOpt) :: acc)
                end
          val plannedInit = precheckC (initSpecs, shpAfterRfft, [])
          val srcVec = Tensor.toRealVector x
          val (shp1, vec1) =
            rfftArrayAxisPassPrebuilt (ctx, false, SOME lastN, lastAx, #norm opts, lim, rfftPlOpt) (shp, srcVec)
          val (finalShp, finalVec) =
            List.foldl (fn ((ax, nOpt, plOpt), (curShp, curVec)) =>
              c128ArrayAxisPassPrebuilt (ctx, true, nOpt, ax, #norm opts, lim, plOpt) (curShp, curVec))
              (shp1, vec1) plannedInit
        in
          Tensor.fromComplex128RealVector (finalShp, finalVec)
        end
    end

  fun irfftnCore (ctx : string, opts : optsNd, z : Tensor.c128) : Tensor.f64 =
    let
      val shp = Tensor.shape z
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size z))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.realPartC128 z
      else
        let
          val b = FftBackend.currentBackend ()
          val hasC128Hook = Option.isSome (#fftC128 b)
          val hasIrfftHook = Option.isSome (#irfftF64 b)
          val revSpecs = List.rev specs
          val lastSpec = List.hd revSpecs
          val initSpecs = List.rev (List.tl revSpecs)
          fun precheckC ([], curShp, acc) = (curShp, List.rev acc)
            | precheckC ((ax, nOpt) :: rest, curShp, acc) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "FFT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 2, 0)
                  val plOpt =
                    if hasC128Hook andalso n >= #minSize b then
                      (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
                    else SOME (K.planC128WithLimits lim n)
                in
                  precheckC (rest, nextShp, (ax, SOME n, plOpt) :: acc)
                end
          val (shpBeforeIrfft, plannedInit) = precheckC (initSpecs, shp, [])
          val (lastAx, lastNOpt) = lastSpec
          val lastInLen = List.nth (shpBeforeIrfft, lastAx)
          val () =
            if lastInLen <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "IRFFT input axis length must be positive, got " ^ Int.toString lastInLen)
            else ()
          val lastN = case lastNOpt of SOME v => v | NONE => 2 * (lastInLen - 1)
          val () =
            if lastN <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "IRFFT output length must be positive, got " ^ Int.toString lastN)
            else ()
          val finalShpCheck = replaceAt (shpBeforeIrfft, lastAx, lastN)
          val _ = checkOutShapeLimits (ctx, lim, finalShpCheck, 1, 0)
          val irfftPlOpt =
            if hasIrfftHook andalso lastN >= #minSize b then
              (checkPlanLimitsOnly (ctx, lim, lastN, 16); NONE)
            else SOME (K.planRfftWithLimits lim lastN)
          val srcVec = Tensor.toComplex128RealVector z
          val (shp1, vec1) =
            List.foldl (fn ((ax, nOpt, plOpt), (curShp, curVec)) =>
              c128ArrayAxisPassPrebuilt (ctx, false, nOpt, ax, #norm opts, lim, plOpt) (curShp, curVec))
              (shp, srcVec) plannedInit
          val (finalShp, finalVec) =
            irfftArrayAxisPassPrebuilt (ctx, false, SOME lastN, lastAx, #norm opts, lim, irfftPlOpt) (shp1, vec1)
        in
          Tensor.fromRealVector (finalShp, finalVec)
        end
    end

  fun rfftn opts x = rfftnCore ("Fft.rfftn", opts, x)
  fun irfftn opts z = irfftnCore ("Fft.irfftn", opts, z)

  fun rfft2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Fft.rfft2",
        "rfft2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else rfftnCore ("Fft.rfft2", {s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  fun irfft2 sOpt z =
    if Tensor.rank z < 2 then
      FftError.fail (FftError.InvalidShape, "Fft.irfft2",
        "irfft2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank z))
    else
      let
        val sL = case sOpt of NONE => NONE | SOME (s0, s1) => SOME [s0, s1]
      in
        irfftnCore ("Fft.irfft2", {s = sL, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, z)
      end

  (* ---- Public F32 <-> C64 Operations ---- *)

  fun rfftF32Core (ctx : string, conjOut : bool, opts : opts1d, x : Tensor.f32) : Tensor.c64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val inLen = List.nth (shp, normAx)
      val n = case #n opts of SOME v => v | NONE => inLen
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "RFFT length must be positive, got " ^ Int.toString n)
        else ()
      val half = n div 2 + 1
      val outShp = replaceAt (shp, normAx, half)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 0, 8)
      val b = FftBackend.currentBackend ()
      val hookOpt = if n >= #minSize b then #rfftF32 b else NONE
      val inBytes = Tensor.toCompactBytes x
    in
      case hookOpt of
        SOME cb =>
          let
            val (_, outBytes) =
              rfftF32BackendAxisPass (ctx, conjOut, n, normAx, #norm opts, lim, cb) (shp, inBytes)
          in
            if outElems = 0 then Tensor.zeros TensorDtype.c64 outShp
            else Tensor.fromBytes TensorDtype.c64 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
          end
      | NONE =>
          let
            val inReals = RealArray.vector (unpackF32BytesToRealArr (inBytes, Tensor.size x))
            val (_, outVec) =
              rfftArrayAxisPass (ctx, conjOut, SOME n, normAx, #norm opts, lim) (shp, inReals)
          in
            if outElems = 0 then Tensor.zeros TensorDtype.c64 outShp
            else
              let
                val outArr = RealArray.array (2 * outElems, 0.0)
                val () = RealArray.copyVec {src = outVec, dst = outArr, di = 0}
                val outBytes = packRealArrToF32Bytes (outArr, 2 * outElems)
              in
                Tensor.fromBytes TensorDtype.c64 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
              end
          end
    end

  fun irfftF32Core (ctx : string, conjIn : bool, opts : opts1d, z : Tensor.c64) : Tensor.f32 =
    let
      val shp = Tensor.shape z
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size z))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val inLen = List.nth (shp, normAx)
      val () =
        if inLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "IRFFT input axis length must be positive, got " ^ Int.toString inLen)
        else ()
      val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "IRFFT output length must be positive, got " ^ Int.toString n)
        else ()
      val outShp = replaceAt (shp, normAx, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 0, 4)
      val b = FftBackend.currentBackend ()
      val hookOpt = if n >= #minSize b then #irfftF32 b else NONE
      val inBytes = Tensor.toCompactBytes z
    in
      case hookOpt of
        SOME cb =>
          let
            val (_, outBytes) =
              irfftF32BackendAxisPass (ctx, conjIn, n, normAx, #norm opts, lim, cb) (shp, inBytes)
          in
            if outElems = 0 then Tensor.zeros TensorDtype.f32 outShp
            else Tensor.fromBytes TensorDtype.f32 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
          end
      | NONE =>
          let
            val inReals = RealArray.vector (unpackF32BytesToRealArr (inBytes, 2 * Tensor.size z))
            val (_, outVec) =
              irfftArrayAxisPass (ctx, conjIn, SOME n, normAx, #norm opts, lim) (shp, inReals)
          in
            if outElems = 0 then Tensor.zeros TensorDtype.f32 outShp
            else
              let
                val outArr = RealArray.array (outElems, 0.0)
                val () = RealArray.copyVec {src = outVec, dst = outArr, di = 0}
                val outBytes = packRealArrToF32Bytes (outArr, outElems)
              in
                Tensor.fromBytes TensorDtype.f32 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
              end
          end
    end

  fun rfftOptsF32 opts x = rfftF32Core ("Fft.rfftOptsF32", false, opts, x)
  fun irfftOptsF32 opts z = irfftF32Core ("Fft.irfftOptsF32", false, opts, z)
  fun rfftF32 x = rfftF32Core ("Fft.rfftF32", false, defaultOpts1d, x)
  fun irfftF32 nOpt z =
    irfftF32Core ("Fft.irfftF32", false, {n = nOpt, axis = ~1, norm = Backward, limits = FftError.defaultLimits}, z)

  fun hfftC64 opts z =
    let
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      irfftF32Core ("Fft.hfftC64", true, opts', z)
    end

  fun ihfftF32 opts x =
    let
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      rfftF32Core ("Fft.ihfftF32", true, opts', x)
    end

  fun rfftnF32 (opts : optsNd) (x : Tensor.f32) : Tensor.c64 =
    let
      val ctx = "Fft.rfftnF32"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.cast TensorDtype.c64 x
      else
        let
          val b = FftBackend.currentBackend ()
          val hasRfftF64Hook = Option.isSome (#rfftF64 b)
          val hasC128Hook = Option.isSome (#fftC128 b)
          val revSpecs = List.rev specs
          val (lastAx, lastNOpt) = List.hd revSpecs
          val initSpecs = List.rev (List.tl revSpecs)
          val lastInLen = List.nth (shp, lastAx)
          val lastN = case lastNOpt of SOME v => v | NONE => lastInLen
          val () =
            if lastN <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "RFFT length must be positive, got " ^ Int.toString lastN)
            else ()
          val lastHalf = lastN div 2 + 1
          val shpAfterRfft = replaceAt (shp, lastAx, lastHalf)
          val _ = checkOutShapeLimits (ctx, lim, shpAfterRfft, 2, 8)
          val rfftHookHit = Option.isSome (#rfftF32 b) andalso lastN >= #minSize b
          val rfftPlOpt =
            if rfftHookHit then (checkPlanLimitsOnly (ctx, lim, lastN, 8); NONE)
            else if hasRfftF64Hook andalso lastN >= #minSize b then (checkPlanLimitsOnly (ctx, lim, lastN, 16); NONE)
            else SOME (K.planRfftWithLimits lim lastN)
          fun precheckC ([], curShp, hit, acc) = (curShp, hit, List.rev acc)
            | precheckC ((ax, nOpt) :: rest, curShp, hit, acc) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "FFT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 2, 8)
                  val axisC64Hook = Option.isSome (#fftC64 b) andalso n >= #minSize b
                  val plOpt =
                    if axisC64Hook then (checkPlanLimitsOnly (ctx, lim, n, 8); NONE)
                    else if hasC128Hook andalso n >= #minSize b then (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
                    else SOME (K.planC128WithLimits lim n)
                  val hit' = hit orelse axisC64Hook
                in
                  precheckC (rest, nextShp, hit', (ax, SOME n, plOpt) :: acc)
                end
          val (finalShp, c64HookHit, plannedInit) = precheckC (initSpecs, shpAfterRfft, false, [])
          val finalElems = checkOutShapeLimits (ctx, lim, finalShp, 2, 8)
        in
          if finalElems = 0 then Tensor.zeros TensorDtype.c64 finalShp
          else if rfftHookHit orelse c64HookHit then
            let
              val z0 = rfftF32Core (ctx, false,
                {n = SOME lastN, axis = lastAx, norm = #norm opts, limits = lim}, x)
            in
              List.foldl (fn ((ax, nOpt), acc) =>
                c64SinglePass (ctx, true, nOpt, ax, #norm opts, lim, acc))
                z0 initSpecs
            end
          else
            let
              val inBytes = Tensor.toCompactBytes x
              val initVec = RealArray.vector (unpackF32BytesToRealArr (inBytes, Tensor.size x))
              val (shp1, vec1) =
                rfftArrayAxisPassPrebuilt (ctx, false, SOME lastN, lastAx, #norm opts, lim, rfftPlOpt) (shp, initVec)
              val (_, finalVec) =
                List.foldl (fn ((ax, nOpt, plOpt), (curShp, curVec)) =>
                  c128ArrayAxisPassPrebuilt (ctx, true, nOpt, ax, #norm opts, lim, plOpt) (curShp, curVec))
                  (shp1, vec1) plannedInit
              val outArr = RealArray.array (2 * finalElems, 0.0)
              val () = RealArray.copyVec {src = finalVec, dst = outArr, di = 0}
              val outBytes = packRealArrToF32Bytes (outArr, 2 * finalElems)
            in
              Tensor.fromBytes TensorDtype.c64 {shape = finalShp, order = Tensor.COrder, bytes = outBytes}
            end
        end
    end

  fun irfftnF32 (opts : optsNd) (z : Tensor.c64) : Tensor.f32 =
    let
      val ctx = "Fft.irfftnF32"
      val shp = Tensor.shape z
      val rk = List.length shp
      val lim = #limits opts
      val () = K.checkRank (ctx, lim, rk)
      val () = K.checkElements (ctx, lim, IntInf.fromInt (Tensor.size z))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.realPartC64 z
      else
        let
          val b = FftBackend.currentBackend ()
          val hasC128Hook = Option.isSome (#fftC128 b)
          val hasIrfftF64Hook = Option.isSome (#irfftF64 b)
          val revSpecs = List.rev specs
          val (lastAx, lastNOpt) = List.hd revSpecs
          val initSpecs = List.rev (List.tl revSpecs)
          fun precheckC ([], curShp, hit, acc) = (curShp, hit, List.rev acc)
            | precheckC ((ax, nOpt) :: rest, curShp, hit, acc) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "FFT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 2, 8)
                  val axisC64Hook = Option.isSome (#fftC64 b) andalso n >= #minSize b
                  val plOpt =
                    if axisC64Hook then (checkPlanLimitsOnly (ctx, lim, n, 8); NONE)
                    else if hasC128Hook andalso n >= #minSize b then (checkPlanLimitsOnly (ctx, lim, n, 16); NONE)
                    else SOME (K.planC128WithLimits lim n)
                  val hit' = hit orelse axisC64Hook
                in
                  precheckC (rest, nextShp, hit', (ax, SOME n, plOpt) :: acc)
                end
          val (shpBeforeIrfft, c64HookHit, plannedInit) = precheckC (initSpecs, shp, false, [])
          val lastInLen = List.nth (shpBeforeIrfft, lastAx)
          val () =
            if lastInLen <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "IRFFT input axis length must be positive, got " ^ Int.toString lastInLen)
            else ()
          val lastN = case lastNOpt of SOME v => v | NONE => 2 * (lastInLen - 1)
          val () =
            if lastN <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "IRFFT output length must be positive, got " ^ Int.toString lastN)
            else ()
          val finalShp = replaceAt (shpBeforeIrfft, lastAx, lastN)
          val finalElems = checkOutShapeLimits (ctx, lim, finalShp, 1, 4)
          val irfftHookHit = Option.isSome (#irfftF32 b) andalso lastN >= #minSize b
          val irfftPlOpt =
            if irfftHookHit then (checkPlanLimitsOnly (ctx, lim, lastN, 8); NONE)
            else if hasIrfftF64Hook andalso lastN >= #minSize b then (checkPlanLimitsOnly (ctx, lim, lastN, 16); NONE)
            else SOME (K.planRfftWithLimits lim lastN)
        in
          if finalElems = 0 then Tensor.zeros TensorDtype.f32 finalShp
          else if c64HookHit orelse irfftHookHit then
            let
              val z1 =
                List.foldl (fn ((ax, nOpt), acc) =>
                  c64SinglePass (ctx, false, nOpt, ax, #norm opts, lim, acc))
                  z initSpecs
            in
              irfftF32Core (ctx, false,
                {n = SOME lastN, axis = lastAx, norm = #norm opts, limits = lim}, z1)
            end
          else
            let
              val inBytes = Tensor.toCompactBytes z
              val initVec = RealArray.vector (unpackF32BytesToRealArr (inBytes, 2 * Tensor.size z))
              val (shp1, vec1) =
                List.foldl (fn ((ax, nOpt, plOpt), (curShp, curVec)) =>
                  c128ArrayAxisPassPrebuilt (ctx, false, nOpt, ax, #norm opts, lim, plOpt) (curShp, curVec))
                  (shp, initVec) plannedInit
              val (_, finalVec) =
                irfftArrayAxisPassPrebuilt (ctx, false, SOME lastN, lastAx, #norm opts, lim, irfftPlOpt) (shp1, vec1)
              val outArr = RealArray.array (finalElems, 0.0)
              val () = RealArray.copyVec {src = finalVec, dst = outArr, di = 0}
              val outBytes = packRealArrToF32Bytes (outArr, finalElems)
            in
              Tensor.fromBytes TensorDtype.f32 {shape = finalShp, order = Tensor.COrder, bytes = outBytes}
            end
        end
    end

  (* ---- Frequency Grids, Shifts & Fast Lengths ---- *)

  fun fftfreq {n : int, d : real} : Tensor.f64 =
    let
      val ctx = "Fft.fftfreq"
    in
      if n <= 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "n must be positive, got " ^ Int.toString n)
      else if not (Real.isFinite d) orelse Real.== (d, 0.0) then
        FftError.fail (FftError.InvalidArgument, ctx,
          "sample spacing d must be finite and non-zero")
      else
        let
          val _ = checkOutShapeLimits (ctx, FftError.defaultLimits, [n], 1, 0)
          val denom = Real.fromInt n * d
          val mid = (n - 1) div 2 + 1
          val vec = RealVector.tabulate (n, fn k =>
            if k < mid then Real.fromInt k / denom
            else Real.fromInt (k - n) / denom)
        in
          Tensor.fromRealVector ([n], vec)
        end
    end

  fun rfftfreq {n : int, d : real} : Tensor.f64 =
    let
      val ctx = "Fft.rfftfreq"
    in
      if n <= 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "n must be positive, got " ^ Int.toString n)
      else if not (Real.isFinite d) orelse Real.== (d, 0.0) then
        FftError.fail (FftError.InvalidArgument, ctx,
          "sample spacing d must be finite and non-zero")
      else
        let
          val m = n div 2 + 1
          val _ = checkOutShapeLimits (ctx, FftError.defaultLimits, [m], 1, 0)
          val denom = Real.fromInt n * d
          val vec = RealVector.tabulate (m, fn k => Real.fromInt k / denom)
        in
          Tensor.fromRealVector ([m], vec)
        end
    end

  fun shiftImpl (ctx : string, forward : bool, axesOpt : int list option, x : 'a Tensor.t) : 'a Tensor.t =
    let
      val rk = Tensor.rank x
      val normAxes =
        case axesOpt of
          NONE => List.tabulate (rk, fn i => i)
        | SOME axs => normalizeAxesList (ctx, rk, axs)
    in
      if null normAxes then Tensor.copy x
      else
        let
          val shifts =
            List.map (fn a =>
              let val d = Tensor.dim (x, a) div 2
              in if forward then d else ~d end) normAxes
        in
          Tensor.roll {shifts = shifts, axes = normAxes} x
        end
    end

  fun fftshift axesOpt x = shiftImpl ("Fft.fftshift", true, axesOpt, x)
  fun ifftshift axesOpt x = shiftImpl ("Fft.ifftshift", false, axesOpt, x)

  val nextFastLen = FftPlan.nextFastLen
  val prevFastLen = FftPlan.prevFastLen
end
