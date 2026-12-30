(* 1-D, 2-D, and N-D FFT convolution, cross-correlation, autocorrelation,
   Overlap-Add, Overlap-Save, O(1)-memory streaming uniformly partitioned
   convolution, and frequency-domain Wiener and Tikhonov deconvolution.

   Implements: FFT_CONV *)
structure FftConv :> FFT_CONV =
struct
  datatype conv_mode =
      Full
    | Same
    | Valid
    | Circular

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen
  val maxWord8ArrInf : IntInf.int = IntInf.fromInt Word8Array.maxLen
  val maxWord8VecInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  (* ---- General Validation, Limits & Index Helpers ---- *)

  fun prodShapeInf (shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun checkRankLim (ctx : string, lim : FftError.limits, rk : int) : unit =
    if rk > #maxRank lim then
      FftError.fail (FftError.LimitExceeded, ctx,
        "rank " ^ Int.toString rk ^ " exceeds maxRank (" ^ Int.toString (#maxRank lim) ^ ")")
    else ()

  fun checkElemLim (ctx : string, lim : FftError.limits, countInf : IntInf.int) : int =
    if IntInf.> (countInf, #maxElements lim) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "element count " ^ IntInf.toString countInf ^ " exceeds maxElements ("
        ^ IntInf.toString (#maxElements lim) ^ ")")
    else if IntInf.> (countInf, maxIntInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "element count " ^ IntInf.toString countInf ^ " exceeds machine int range")
    else IntInf.toInt countInf

  fun checkRealBufLim (ctx : string, realsInf : IntInf.int) : int =
    if IntInf.> (realsInf, maxRealArrInf) orelse IntInf.> (realsInf, maxRealVecInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "buffer length " ^ IntInf.toString realsInf ^ " exceeds RealArray/RealVector maxLen")
    else if IntInf.> (realsInf, maxIntInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "buffer length " ^ IntInf.toString realsInf ^ " exceeds machine int range")
    else IntInf.toInt realsInf

  fun checkByteBufLim (ctx : string, bytesInf : IntInf.int) : int =
    if IntInf.> (bytesInf, maxWord8ArrInf) orelse IntInf.> (bytesInf, maxWord8VecInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "byte buffer size " ^ IntInf.toString bytesInf ^ " exceeds Word8Array/Word8Vector maxLen")
    else if IntInf.> (bytesInf, maxIntInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "byte buffer size " ^ IntInf.toString bytesInf ^ " exceeds machine int range")
    else IntInf.toInt bytesInf

  fun checkPlanBytesLim (ctx : string, lim : FftError.limits, bytesInf : IntInf.int) : unit =
    if IntInf.> (bytesInf, #maxPlanBytes lim) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "plan memory " ^ IntInf.toString bytesInf ^ " bytes exceeds maxPlanBytes ("
        ^ IntInf.toString (#maxPlanBytes lim) ^ ")")
    else ()

  fun normalizeAxes (ctx : string, rk : int, axesOpt : int list option) : int list =
    case axesOpt of
      NONE => List.tabulate (rk, fn i => i)
    | SOME axs => FftUtil.normalizeAxesList (ctx, rk, axs)

  fun computeStrides (shp : int list) : int vector =
    let
      val rk = List.length shp
      val arr = Array.array (rk, 1)
      fun fill i acc =
        if i < 0 then ()
        else (Array.update (arr, i, acc); fill (i - 1) (acc * List.nth (shp, i)))
      val () = fill (rk - 1) 1
    in
      Array.vector arr
    end

  val replaceAt = FftUtil.replaceAt
  val splitShapeAround = FftUtil.splitShapeAround

  fun copyRealsFromVec (src : RealVector.vector, srcOff : int,
                        dst : RealArray.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (RealArray.update (dst, dstOff + i, RealVector.sub (src, srcOff + i)); lp (i + 1))
    in
      lp 0
    end

  fun copyRealsArr (src : RealArray.array, srcOff : int,
                    dst : RealArray.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (RealArray.update (dst, dstOff + i, RealArray.sub (src, srcOff + i)); lp (i + 1))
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

  fun unpackF32BytesToRealVec (bytes : Word8Vector.vector, nF32 : int) : RealVector.vector =
    RealVector.tabulate (nF32, fn i => Real32.toLarge (PackReal32Little.subVec (bytes, i)))

  (* ---- Convolution Shape & Slice Geometry ---- *)

  type conv_geom = {
    rk : int,
    axList : int list,
    isConvAx : bool vector,
    aShp : int list,
    bShp : int list,
    batchShpA : int list,
    batchShpB : int list,
    needBcastA : bool,
    needBcastB : bool,
    outShp : int list,
    fullShp : int list,
    starts : int list,
    outElems : int
  }

  fun analyzeConvGeom (ctx : string, mode : conv_mode, axesOpt : int list option,
                       lim : FftError.limits, shp1 : int list, shp2 : int list) : conv_geom =
    let
      val rk = List.length shp1
      val () =
        if rk = 0 then
          FftError.fail (FftError.InvalidShape, ctx,
            "cannot convolve 0-D scalar tensors")
        else if List.length shp2 <> rk then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "input ranks must match: got " ^ Int.toString rk
            ^ " and " ^ Int.toString (List.length shp2))
        else checkRankLim (ctx, lim, rk)
      val axList = normalizeAxes (ctx, rk, axesOpt)
      val axMark = Array.array (rk, false)
      val () = List.app (fn a => Array.update (axMark, a, true)) axList
      val isConvAx = Array.vector axMark

      (* Check SciPy dominance rule for Valid mode across all convolved axes *)
      val () =
        case mode of
          Valid =>
            let
              val allA = List.all (fn a => List.nth (shp1, a) >= List.nth (shp2, a)) axList
              val allB = List.all (fn a => List.nth (shp2, a) >= List.nth (shp1, a)) axList
            in
              if not allA andalso not allB then
                FftError.fail (FftError.ShapeMismatch, ctx,
                  "for Valid mode, one input must be at least as large as the other on every convolved axis")
              else ()
            end
        | _ => ()

      fun perAxis (i, d1 :: ds1, d2 :: ds2, accOut, accFull, accStart, accBA, accBB, chgA, chgB) =
            if Vector.sub (isConvAx, i) then
              let
                val () =
                  if d1 <= 0 orelse d2 <= 0 then
                    FftError.fail (FftError.InvalidLength, ctx,
                      "convolved axis " ^ Int.toString i ^ " must have positive length, got "
                      ^ Int.toString d1 ^ " and " ^ Int.toString d2)
                  else ()
                val fullInf = IntInf.+ (IntInf.fromInt d1, IntInf.fromInt (d2 - 1))
                val fullDim =
                  case mode of
                    Circular =>
                      if d1 <> d2 then
                        FftError.fail (FftError.ShapeMismatch, ctx,
                          "Circular mode requires equal lengths on axis " ^ Int.toString i
                          ^ ", got " ^ Int.toString d1 ^ " and " ^ Int.toString d2)
                      else d1
                  | _ => checkElemLim (ctx, lim, fullInf)
                val (outDim, startIdx) =
                  case mode of
                    Full => (fullDim, 0)
                  | Same => (d1, (d2 - 1) div 2)
                  | Valid => (Int.abs (d1 - d2) + 1, Int.min (d1, d2) - 1)
                  | Circular => (d1, 0)
              in
                perAxis (i + 1, ds1, ds2,
                         outDim :: accOut, fullDim :: accFull, startIdx :: accStart,
                         d1 :: accBA, d2 :: accBB, chgA, chgB)
              end
            else
              let
                val (bDim, cA, cB) =
                  if d1 = d2 then (d1, false, false)
                  else if d1 = 1 then (d2, true, false)
                  else if d2 = 1 then (d1, false, true)
                  else
                    FftError.fail (FftError.ShapeMismatch, ctx,
                      "incompatible batch dimension on axis " ^ Int.toString i
                      ^ ": " ^ Int.toString d1 ^ " vs " ^ Int.toString d2)
              in
                perAxis (i + 1, ds1, ds2,
                         bDim :: accOut, bDim :: accFull, 0 :: accStart,
                         bDim :: accBA, bDim :: accBB, chgA orelse cA, chgB orelse cB)
              end
        | perAxis (_, [], [], accOut, accFull, accStart, accBA, accBB, chgA, chgB) =
            (List.rev accOut, List.rev accFull, List.rev accStart,
             List.rev accBA, List.rev accBB, chgA, chgB)
        | perAxis _ = raise Fail "unreachable"

      val (outShp, fullShp, starts, batchShpA, batchShpB, needBcastA, needBcastB) =
        perAxis (0, shp1, shp2, [], [], [], [], [], false, false)
      val outElems = checkElemLim (ctx, lim, prodShapeInf outShp)
    in
      {
        rk = rk,
        axList = axList,
        isConvAx = isConvAx,
        aShp = shp1,
        bShp = shp2,
        batchShpA = batchShpA,
        batchShpB = batchShpB,
        needBcastA = needBcastA,
        needBcastB = needBcastB,
        outShp = outShp,
        fullShp = fullShp,
        starts = starts,
        outElems = outElems
      }
    end

  (* ---- Unboxed C128 Axis FFT In-Place over RealArray ---- *)

  fun execC128AxisInPlace (pl : FftPlan.c128_plan, sc : FftPlan.c128_scratch,
                           forward : bool, nm : FftPlan.norm,
                           shp : int list, ax : int,
                           arr : RealArray.array) : unit =
    let
      val (outerProd, n, innerProd) = splitShapeAround (shp, ax)
      val execOpts = {forward = forward, norm = nm}
      val fiber = RealArray.array (2 * n, 0.0)
      fun loopOuter oIdx =
        if oIdx >= outerProd then ()
        else if innerProd = 1 then
          let
            val base = 2 * oIdx * n
          in
            copyRealsArr (arr, base, fiber, 0, 2 * n);
            FftPlan.execC128InPlace (pl, sc) execOpts fiber;
            copyRealsArr (fiber, 0, arr, base, 2 * n);
            loopOuter (oIdx + 1)
          end
        else
          let
            fun loopInner kIdx =
              if kIdx >= innerProd then ()
              else
                let
                  fun gather j =
                    if j >= n then ()
                    else
                      let val p = 2 * ((oIdx * n + j) * innerProd + kIdx)
                      in
                        RealArray.update (fiber, 2 * j, RealArray.sub (arr, p));
                        RealArray.update (fiber, 2 * j + 1, RealArray.sub (arr, p + 1));
                        gather (j + 1)
                      end
                  val () = gather 0
                  val () = FftPlan.execC128InPlace (pl, sc) execOpts fiber
                  fun scatter j =
                    if j >= n then ()
                    else
                      let val p = 2 * ((oIdx * n + j) * innerProd + kIdx)
                      in
                        RealArray.update (arr, p, RealArray.sub (fiber, 2 * j));
                        RealArray.update (arr, p + 1, RealArray.sub (fiber, 2 * j + 1));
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
      loopOuter 0
    end

  (* ---- N-D Real-Valued FFT Convolution & Correlation (`RealVector` Core) ---- *)

  fun mulSpectrumInPlace (a : RealArray.array, b : RealArray.array,
                          nCplx : int, conjB : bool) : unit =
    if conjB then
      let
        fun lp i =
          if i >= nCplx then ()
          else
            let
              val p = 2 * i
              val ar = RealArray.sub (a, p)
              val ai = RealArray.sub (a, p + 1)
              val br = RealArray.sub (b, p)
              val bi = RealArray.sub (b, p + 1)
            in
              RealArray.update (a, p, ar * br + ai * bi);
              RealArray.update (a, p + 1, ai * br - ar * bi);
              lp (i + 1)
            end
      in
        lp 0
      end
    else
      let
        fun lp i =
          if i >= nCplx then ()
          else
            let
              val p = 2 * i
              val ar = RealArray.sub (a, p)
              val ai = RealArray.sub (a, p + 1)
              val br = RealArray.sub (b, p)
              val bi = RealArray.sub (b, p + 1)
            in
              RealArray.update (a, p, ar * br - ai * bi);
              RealArray.update (a, p + 1, ar * bi + ai * br);
              lp (i + 1)
            end
      in
        lp 0
      end

  fun realConvNdVec (ctx : string, mode : conv_mode, isCorrelate : bool,
                     lim : FftError.limits, g : conv_geom,
                     vecA : RealVector.vector, vecB : RealVector.vector) : RealVector.vector =
    if #outElems g = 0 then RealVector.fromList []
    else if null (#axList g) then
      RealVector.tabulate (#outElems g, fn i => RealVector.sub (vecA, i) * RealVector.sub (vecB, i))
    else
      let
        val rk = #rk g
        val axList = #axList g
        val nConv = List.length axList
        val lastAx = List.last axList
        val initAxes = List.take (axList, nConv - 1)
        val shpA = #batchShpA g
        val shpB = #batchShpB g
        val fullShp = #fullShp g

        val fftShp =
          List.tabulate (rk, fn i =>
            if Vector.sub (#isConvAx g, i) then
              let val fd = List.nth (fullShp, i)
              in case mode of Circular => fd | _ => FftPlan.nextFastLen fd end
            else List.nth (fullShp, i))
        val lastN = List.nth (fftShp, lastAx)
        val lastHalf = lastN div 2 + 1
        val specShp = replaceAt (fftShp, lastAx, lastHalf)
        val specElems = checkElemLim (ctx, lim, prodShapeInf specShp)
        val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt specElems))

        (* Pre-validate and plan every transformed axis before allocating large buffers *)
        val rPlan = FftPlan.planRfftWithLimits lim lastN
        val rScratch = FftPlan.allocRfftScratch rPlan
        val cPlans =
          List.map (fn ax =>
            let
              val len = List.nth (fftShp, ax)
              val pl = FftPlan.planC128WithLimits lim len
              val sc = FftPlan.allocScratch pl
            in
              (ax, pl, sc)
            end) initAxes

        val specA = RealArray.array (2 * specElems, 0.0)
        val specB = RealArray.array (2 * specElems, 0.0)

        (* Pad and RFFT along lastAx for a source vector into dstSpec *)
        fun padAndRfft (srcShp : int list, srcVec : RealVector.vector,
                        flipConv : bool, dstSpec : RealArray.array) : unit =
          let
            val srcStr = computeStrides srcShp
            val specStr = computeStrides specShp
            val inLastLen = List.nth (srcShp, lastAx)
            val srcLastStr = Vector.sub (srcStr, lastAx)
            val dstLastStr = Vector.sub (specStr, lastAx)
            val fiberIn = RealArray.array (lastN, 0.0)
            val fiberOut = RealArray.array (2 * lastHalf, 0.0)
            val coords = Array.array (rk, 0)
            fun runFiber (srcOff, dstOff) =
              let
                fun fill j =
                  if j >= inLastLen then ()
                  else
                    let
                      val sj = if flipConv then inLastLen - 1 - j else j
                    in
                      RealArray.update (fiberIn, j, RealVector.sub (srcVec, srcOff + sj * srcLastStr));
                      fill (j + 1)
                    end
                val () = fill 0
                val () = zeroReals (fiberIn, inLastLen, lastN - inLastLen)
                val () = FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                           {src = RealArray.vector fiberIn, dst = fiberOut}
                fun store j =
                  if j >= lastHalf then ()
                  else
                    let val p = 2 * (dstOff + j * dstLastStr)
                    in
                      RealArray.update (dstSpec, p, RealArray.sub (fiberOut, 2 * j));
                      RealArray.update (dstSpec, p + 1, RealArray.sub (fiberOut, 2 * j + 1));
                      store (j + 1)
                    end
              in
                store 0
              end
            fun iter (ax, srcOff, dstOff) =
              if ax >= rk then runFiber (srcOff, dstOff)
              else if ax = lastAx then iter (ax + 1, srcOff, dstOff)
              else
                let
                  val d = List.nth (srcShp, ax)
                  val ss = Vector.sub (srcStr, ax)
                  val ds = Vector.sub (specStr, ax)
                  val doFlip = flipConv andalso Vector.sub (#isConvAx g, ax)
                  fun lp i =
                    if i >= d then ()
                    else
                      let
                        val si = if doFlip then d - 1 - i else i
                      in
                        Array.update (coords, ax, i);
                        iter (ax + 1, srcOff + si * ss, dstOff + i * ds);
                        lp (i + 1)
                      end
                in
                  lp 0
                end
          in
            iter (0, 0, 0)
          end

        val flipB = isCorrelate andalso (case mode of Circular => false | _ => true)
        val () = padAndRfft (shpA, vecA, false, specA)
        val () = padAndRfft (shpB, vecB, flipB, specB)

        (* Forward C2C FFT on remaining convolved axes *)
        val () =
          List.app (fn (ax, pl, sc) => (
            execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specA);
            execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specB)
          )) cPlans

        (* Spectral multiply (conjugating B for Circular correlation) *)
        val conjSpecB = isCorrelate andalso (case mode of Circular => true | _ => false)
        val () = mulSpectrumInPlace (specA, specB, specElems, conjSpecB)

        (* Inverse C2C FFT on remaining convolved axes *)
        val () =
          List.app (fn (ax, pl, sc) =>
            execC128AxisInPlace (pl, sc, false, FftPlan.Backward, specShp, ax, specA))
            (List.rev cPlans)

        (* Inverse RFFT along lastAx directly into outArr over the output slice *)
        val outShp = #outShp g
        val starts = #starts g
        val outArr = RealArray.array (#outElems g, 0.0)
        val specStr = computeStrides specShp
        val outStr = computeStrides outShp
        val specLastStr = Vector.sub (specStr, lastAx)
        val outLastStr = Vector.sub (outStr, lastAx)
        val outLastLen = List.nth (outShp, lastAx)
        val outLastStart = List.nth (starts, lastAx)
        val fiberIn = RealArray.array (2 * lastHalf, 0.0)
        val fiberOut = RealArray.array (lastN, 0.0)

        fun finishFiber (specOff, outOff) =
          let
            fun gather j =
              if j >= lastHalf then ()
              else
                let val p = 2 * (specOff + j * specLastStr)
                in
                  RealArray.update (fiberIn, 2 * j, RealArray.sub (specA, p));
                  RealArray.update (fiberIn, 2 * j + 1, RealArray.sub (specA, p + 1));
                  gather (j + 1)
                end
            val () = gather 0
            val () = FftPlan.execIrfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
                       {src = RealArray.vector fiberIn, dst = fiberOut}
            fun store j =
              if j >= outLastLen then ()
              else (
                RealArray.update (outArr, outOff + j * outLastStr,
                  RealArray.sub (fiberOut, outLastStart + j));
                store (j + 1)
              )
          in
            store 0
          end

        fun iterOut (ax, specOff, outOff) =
          if ax >= rk then finishFiber (specOff, outOff)
          else if ax = lastAx then iterOut (ax + 1, specOff, outOff)
          else
            let
              val d = List.nth (outShp, ax)
              val st = List.nth (starts, ax)
              val ss = Vector.sub (specStr, ax)
              val os = Vector.sub (outStr, ax)
              fun lp i =
                if i >= d then ()
                else (
                  iterOut (ax + 1, specOff + (st + i) * ss, outOff + i * os);
                  lp (i + 1)
                )
            in
              lp 0
            end
        val () = iterOut (0, 0, 0)
      in
        RealArray.vector outArr
      end

  (* ---- N-D Complex-Valued FFT Convolution & Correlation (`RealVector` C128 Core) ---- *)

  fun c128ConvNdVec (ctx : string, mode : conv_mode, isCorrelate : bool,
                     lim : FftError.limits, g : conv_geom,
                     vecA : RealVector.vector, vecB : RealVector.vector) : RealVector.vector =
    if #outElems g = 0 then RealVector.fromList []
    else if null (#axList g) then
      let
        val n = #outElems g
        val out = RealArray.array (2 * n, 0.0)
        fun lp i =
          if i >= n then ()
          else
            let
              val p = 2 * i
              val ar = RealVector.sub (vecA, p)
              val ai = RealVector.sub (vecA, p + 1)
              val br = RealVector.sub (vecB, p)
              val bi = RealVector.sub (vecB, p + 1)
            in
              if isCorrelate then (
                RealArray.update (out, p, ar * br + ai * bi);
                RealArray.update (out, p + 1, ai * br - ar * bi)
              ) else (
                RealArray.update (out, p, ar * br - ai * bi);
                RealArray.update (out, p + 1, ar * bi + ai * br)
              );
              lp (i + 1)
            end
        val () = lp 0
      in
        RealArray.vector out
      end
    else
      let
        val rk = #rk g
        val axList = #axList g
        val shpA = #batchShpA g
        val shpB = #batchShpB g
        val fullShp = #fullShp g

        val fftShp =
          List.tabulate (rk, fn i =>
            if Vector.sub (#isConvAx g, i) then
              let val fd = List.nth (fullShp, i)
              in case mode of Circular => fd | _ => FftPlan.nextFastLen fd end
            else List.nth (fullShp, i))
        val fftElems = checkElemLim (ctx, lim, prodShapeInf fftShp)
        val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt fftElems))

        val cPlans =
          List.map (fn ax =>
            let
              val len = List.nth (fftShp, ax)
              val pl = FftPlan.planC128WithLimits lim len
              val sc = FftPlan.allocScratch pl
            in
              (ax, pl, sc)
            end) axList

        val bufA = RealArray.array (2 * fftElems, 0.0)
        val bufB = RealArray.array (2 * fftElems, 0.0)

        fun padInto (srcShp : int list, srcVec : RealVector.vector,
                     flipConj : bool, dstBuf : RealArray.array) : unit =
          let
            val srcStr = computeStrides srcShp
            val dstStr = computeStrides fftShp
            fun iter (ax, srcOff, dstOff) =
              if ax >= rk then
                let
                  val re = RealVector.sub (srcVec, 2 * srcOff)
                  val im = RealVector.sub (srcVec, 2 * srcOff + 1)
                in
                  RealArray.update (dstBuf, 2 * dstOff, re);
                  RealArray.update (dstBuf, 2 * dstOff + 1, if flipConj then ~im else im)
                end
              else
                let
                  val d = List.nth (srcShp, ax)
                  val ss = Vector.sub (srcStr, ax)
                  val ds = Vector.sub (dstStr, ax)
                  val doFlip = flipConj andalso Vector.sub (#isConvAx g, ax)
                  fun lp i =
                    if i >= d then ()
                    else
                      let val si = if doFlip then d - 1 - i else i
                      in
                        iter (ax + 1, srcOff + si * ss, dstOff + i * ds);
                        lp (i + 1)
                      end
                in
                  lp 0
                end
          in
            iter (0, 0, 0)
          end

        val flipB = isCorrelate andalso (case mode of Circular => false | _ => true)
        val () = padInto (shpA, vecA, false, bufA)
        val () = padInto (shpB, vecB, flipB, bufB)

        val () =
          List.app (fn (ax, pl, sc) => (
            execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, fftShp, ax, bufA);
            execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, fftShp, ax, bufB)
          )) cPlans

        val conjSpecB = isCorrelate andalso (case mode of Circular => true | _ => false)
        val () = mulSpectrumInPlace (bufA, bufB, fftElems, conjSpecB)

        val () =
          List.app (fn (ax, pl, sc) =>
            execC128AxisInPlace (pl, sc, false, FftPlan.Backward, fftShp, ax, bufA))
            (List.rev cPlans)

        val outShp = #outShp g
        val starts = #starts g
        val outArr = RealArray.array (2 * (#outElems g), 0.0)
        val fftStr = computeStrides fftShp
        val outStr = computeStrides outShp
        fun iterOut (ax, srcOff, outOff) =
          if ax >= rk then (
            RealArray.update (outArr, 2 * outOff, RealArray.sub (bufA, 2 * srcOff));
            RealArray.update (outArr, 2 * outOff + 1, RealArray.sub (bufA, 2 * srcOff + 1))
          ) else
            let
              val d = List.nth (outShp, ax)
              val st = List.nth (starts, ax)
              val ss = Vector.sub (fftStr, ax)
              val os = Vector.sub (outStr, ax)
              fun lp i =
                if i >= d then ()
                else (
                  iterOut (ax + 1, srcOff + (st + i) * ss, outOff + i * os);
                  lp (i + 1)
                )
            in
              lp 0
            end
        val () = iterOut (0, 0, 0)
      in
        RealArray.vector outArr
      end

  (* ---- Public Convolution & Correlation Entry Points ---- *)

  fun prepPairF64 (g : conv_geom, a : Tensor.f64, b : Tensor.f64) : RealVector.vector * RealVector.vector =
    let
      val a' = if #needBcastA g then Tensor.broadcastTo (a, #batchShpA g) else a
      val b' = if #needBcastB g then Tensor.broadcastTo (b, #batchShpB g) else b
    in
      (Tensor.toRealVector a', Tensor.toRealVector b')
    end

  fun prepPairC128 (g : conv_geom, a : Tensor.c128, b : Tensor.c128) : RealVector.vector * RealVector.vector =
    let
      val a' = if #needBcastA g then Tensor.broadcastTo (a, #batchShpA g) else a
      val b' = if #needBcastB g then Tensor.broadcastTo (b, #batchShpB g) else b
    in
      (Tensor.toComplex128RealVector a', Tensor.toComplex128RealVector b')
    end

  fun prepPairF32 (g : conv_geom, a : Tensor.f32, b : Tensor.f32) : RealVector.vector * RealVector.vector =
    let
      val a' = if #needBcastA g then Tensor.broadcastTo (a, #batchShpA g) else a
      val b' = if #needBcastB g then Tensor.broadcastTo (b, #batchShpB g) else b
    in
      (unpackF32BytesToRealVec (Tensor.toCompactBytes a', Tensor.size a'),
       unpackF32BytesToRealVec (Tensor.toCompactBytes b', Tensor.size b'))
    end

  fun prepPairC64 (g : conv_geom, a : Tensor.c64, b : Tensor.c64) : RealVector.vector * RealVector.vector =
    let
      val a' = if #needBcastA g then Tensor.broadcastTo (a, #batchShpA g) else a
      val b' = if #needBcastB g then Tensor.broadcastTo (b, #batchShpB g) else b
    in
      (unpackF32BytesToRealVec (Tensor.toCompactBytes a', 2 * Tensor.size a'),
       unpackF32BytesToRealVec (Tensor.toCompactBytes b', 2 * Tensor.size b'))
    end

  fun packOutF32 (ctx : string, outShp : int list, outElems : int, outVec : RealVector.vector) : Tensor.f32 =
    if outElems = 0 then Tensor.zeros TensorDtype.f32 outShp
    else
      let
        val _ = checkByteBufLim (ctx, IntInf.* (IntInf.fromInt 4, IntInf.fromInt outElems))
        val arr = RealArray.array (outElems, 0.0)
        val () = RealArray.copyVec {src = outVec, dst = arr, di = 0}
        val bytes = packRealArrToF32Bytes (arr, outElems)
      in
        Tensor.fromBytes TensorDtype.f32 {shape = outShp, order = Tensor.COrder, bytes = bytes}
      end

  fun packOutC64 (ctx : string, outShp : int list, outElems : int, outVec : RealVector.vector) : Tensor.c64 =
    if outElems = 0 then Tensor.zeros TensorDtype.c64 outShp
    else
      let
        val _ = checkByteBufLim (ctx, IntInf.* (IntInf.fromInt 8, IntInf.fromInt outElems))
        val arr = RealArray.array (2 * outElems, 0.0)
        val () = RealArray.copyVec {src = outVec, dst = arr, di = 0}
        val bytes = packRealArrToF32Bytes (arr, 2 * outElems)
      in
        Tensor.fromBytes TensorDtype.c64 {shape = outShp, order = Tensor.COrder, bytes = bytes}
      end

  fun convolveNd {mode, axes, limits} (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "FftConv.convolveNd"
      val g = analyzeConvGeom (ctx, mode, axes, limits, Tensor.shape a, Tensor.shape b)
      val (vA, vB) = prepPairF64 (g, a, b)
      val outVec = realConvNdVec (ctx, mode, false, limits, g, vA, vB)
    in
      Tensor.fromRealVector (#outShp g, outVec)
    end

  fun convolve mode (a, b) =
    convolveNd {mode = mode, axes = NONE, limits = FftError.defaultLimits} (a, b)

  fun convolve2d mode (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    if Tensor.rank a <> 2 orelse Tensor.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.convolve2d",
        "convolve2d requires rank-2 tensors, got ranks "
        ^ Int.toString (Tensor.rank a) ^ " and " ^ Int.toString (Tensor.rank b))
    else convolveNd {mode = mode, axes = SOME [0, 1], limits = FftError.defaultLimits} (a, b)

  fun convolveNdC128 {mode, axes, limits} (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "FftConv.convolveNdC128"
      val g = analyzeConvGeom (ctx, mode, axes, limits, Tensor.shape a, Tensor.shape b)
      val (vA, vB) = prepPairC128 (g, a, b)
      val outVec = c128ConvNdVec (ctx, mode, false, limits, g, vA, vB)
    in
      Tensor.fromComplex128RealVector (#outShp g, outVec)
    end

  fun convolveC128 mode (a, b) =
    convolveNdC128 {mode = mode, axes = NONE, limits = FftError.defaultLimits} (a, b)

  fun convolve2dC128 mode (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    if Tensor.rank a <> 2 orelse Tensor.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.convolve2dC128",
        "convolve2dC128 requires rank-2 tensors, got ranks "
        ^ Int.toString (Tensor.rank a) ^ " and " ^ Int.toString (Tensor.rank b))
    else convolveNdC128 {mode = mode, axes = SOME [0, 1], limits = FftError.defaultLimits} (a, b)

  fun convolveNdF32 {mode, axes, limits} (a : Tensor.f32, b : Tensor.f32) : Tensor.f32 =
    let
      val ctx = "FftConv.convolveNdF32"
      val g = analyzeConvGeom (ctx, mode, axes, limits, Tensor.shape a, Tensor.shape b)
      val _ = checkByteBufLim (ctx, IntInf.* (IntInf.fromInt 4, IntInf.fromInt (#outElems g)))
      val (vA, vB) = prepPairF32 (g, a, b)
      val outVec = realConvNdVec (ctx, mode, false, limits, g, vA, vB)
    in
      packOutF32 (ctx, #outShp g, #outElems g, outVec)
    end

  fun convolveF32 mode (a, b) =
    convolveNdF32 {mode = mode, axes = NONE, limits = FftError.defaultLimits} (a, b)

  fun convolve2dF32 mode (a : Tensor.f32, b : Tensor.f32) : Tensor.f32 =
    if Tensor.rank a <> 2 orelse Tensor.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.convolve2dF32",
        "convolve2dF32 requires rank-2 tensors, got ranks "
        ^ Int.toString (Tensor.rank a) ^ " and " ^ Int.toString (Tensor.rank b))
    else convolveNdF32 {mode = mode, axes = SOME [0, 1], limits = FftError.defaultLimits} (a, b)

  fun convolveNdC64 {mode, axes, limits} (a : Tensor.c64, b : Tensor.c64) : Tensor.c64 =
    let
      val ctx = "FftConv.convolveNdC64"
      val g = analyzeConvGeom (ctx, mode, axes, limits, Tensor.shape a, Tensor.shape b)
      val _ = checkByteBufLim (ctx, IntInf.* (IntInf.fromInt 8, IntInf.fromInt (#outElems g)))
      val (vA, vB) = prepPairC64 (g, a, b)
      val outVec = c128ConvNdVec (ctx, mode, false, limits, g, vA, vB)
    in
      packOutC64 (ctx, #outShp g, #outElems g, outVec)
    end

  fun convolveC64 mode (a, b) =
    convolveNdC64 {mode = mode, axes = NONE, limits = FftError.defaultLimits} (a, b)

  fun convolve2dC64 mode (a : Tensor.c64, b : Tensor.c64) : Tensor.c64 =
    if Tensor.rank a <> 2 orelse Tensor.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.convolve2dC64",
        "convolve2dC64 requires rank-2 tensors, got ranks "
        ^ Int.toString (Tensor.rank a) ^ " and " ^ Int.toString (Tensor.rank b))
    else convolveNdC64 {mode = mode, axes = SOME [0, 1], limits = FftError.defaultLimits} (a, b)

  fun correlateNd {mode, axes, limits} (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "FftConv.correlateNd"
      val g = analyzeConvGeom (ctx, mode, axes, limits, Tensor.shape a, Tensor.shape b)
      val (vA, vB) = prepPairF64 (g, a, b)
      val outVec = realConvNdVec (ctx, mode, true, limits, g, vA, vB)
    in
      Tensor.fromRealVector (#outShp g, outVec)
    end

  fun correlate mode (a, b) =
    correlateNd {mode = mode, axes = NONE, limits = FftError.defaultLimits} (a, b)

  fun correlate2d mode (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    if Tensor.rank a <> 2 orelse Tensor.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.correlate2d",
        "correlate2d requires rank-2 tensors, got ranks "
        ^ Int.toString (Tensor.rank a) ^ " and " ^ Int.toString (Tensor.rank b))
    else correlateNd {mode = mode, axes = SOME [0, 1], limits = FftError.defaultLimits} (a, b)

  fun correlateNdC128 {mode, axes, limits} (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "FftConv.correlateNdC128"
      val g = analyzeConvGeom (ctx, mode, axes, limits, Tensor.shape a, Tensor.shape b)
      val (vA, vB) = prepPairC128 (g, a, b)
      val outVec = c128ConvNdVec (ctx, mode, true, limits, g, vA, vB)
    in
      Tensor.fromComplex128RealVector (#outShp g, outVec)
    end

  fun correlateC128 mode (a, b) =
    correlateNdC128 {mode = mode, axes = NONE, limits = FftError.defaultLimits} (a, b)

  fun correlate2dC128 mode (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    if Tensor.rank a <> 2 orelse Tensor.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.correlate2dC128",
        "correlate2dC128 requires rank-2 tensors, got ranks "
        ^ Int.toString (Tensor.rank a) ^ " and " ^ Int.toString (Tensor.rank b))
    else correlateNdC128 {mode = mode, axes = SOME [0, 1], limits = FftError.defaultLimits} (a, b)

  fun correlateF32 mode (a : Tensor.f32, b : Tensor.f32) : Tensor.f32 =
    let
      val ctx = "FftConv.correlateF32"
      val g = analyzeConvGeom (ctx, mode, NONE, FftError.defaultLimits, Tensor.shape a, Tensor.shape b)
      val _ = checkByteBufLim (ctx, IntInf.* (IntInf.fromInt 4, IntInf.fromInt (#outElems g)))
      val (vA, vB) = prepPairF32 (g, a, b)
      val outVec = realConvNdVec (ctx, mode, true, FftError.defaultLimits, g, vA, vB)
    in
      packOutF32 (ctx, #outShp g, #outElems g, outVec)
    end

  fun correlateC64 mode (a : Tensor.c64, b : Tensor.c64) : Tensor.c64 =
    let
      val ctx = "FftConv.correlateC64"
      val g = analyzeConvGeom (ctx, mode, NONE, FftError.defaultLimits, Tensor.shape a, Tensor.shape b)
      val _ = checkByteBufLim (ctx, IntInf.* (IntInf.fromInt 8, IntInf.fromInt (#outElems g)))
      val (vA, vB) = prepPairC64 (g, a, b)
      val outVec = c128ConvNdVec (ctx, mode, true, FftError.defaultLimits, g, vA, vB)
    in
      packOutC64 (ctx, #outShp g, #outElems g, outVec)
    end

  (* ---- Autocorrelation & Cross-Correlation with Lag Grids ---- *)

  fun autocorr {maxLag : int option, unbiased : bool, normalize : bool} (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "FftConv.autocorr"
      val () =
        if Tensor.rank x <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "autocorr requires a 1-D tensor, got rank " ^ Int.toString (Tensor.rank x))
        else ()
      val n = Tensor.size x
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "autocorr requires positive length, got " ^ Int.toString n)
        else ()
      val kMax =
        case maxLag of
          NONE => n - 1
        | SOME k =>
            if k < 0 orelse k >= n then
              FftError.fail (FftError.InvalidArgument, ctx,
                "maxLag must satisfy 0 <= maxLag < " ^ Int.toString n
                ^ ", got " ^ Int.toString k)
            else k
      val fullCorr = correlate Full (x, x)
      val cVec = Tensor.toRealVector fullCorr
      val zeroIdx = n - 1
      val r0 = RealVector.sub (cVec, zeroIdx)
      val outLen = kMax + 1
      val outVec =
        RealVector.tabulate (outLen, fn k =>
          let
            val raw = RealVector.sub (cVec, zeroIdx + k)
            val val1 =
              if unbiased then raw / Real.fromInt (n - k)
              else raw
          in
            if normalize then
              let
                val denom = if unbiased then r0 / Real.fromInt n else r0
              in
                if Real.== (denom, 0.0) then 0.0 else val1 / denom
              end
            else val1
          end)
    in
      Tensor.fromRealVector ([outLen], outVec)
    end

  fun xcorr {maxLag : int option, normalize : bool} (x : Tensor.f64, y : Tensor.f64)
      : {lags : Tensor.i64, values : Tensor.f64} =
    let
      val ctx = "FftConv.xcorr"
      val () =
        if Tensor.rank x <> 1 orelse Tensor.rank y <> 1 then
          FftError.fail (FftError.InvalidShape, ctx,
            "xcorr requires 1-D tensors, got ranks "
            ^ Int.toString (Tensor.rank x) ^ " and " ^ Int.toString (Tensor.rank y))
        else ()
      val nx = Tensor.size x
      val ny = Tensor.size y
      val () =
        if nx <= 0 orelse ny <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "xcorr requires positive lengths, got " ^ Int.toString nx ^ " and " ^ Int.toString ny)
        else ()
      val maxLen = Int.max (nx, ny)
      val kMax =
        case maxLag of
          NONE => maxLen - 1
        | SOME k =>
            if k < 0 then
              FftError.fail (FftError.InvalidArgument, ctx,
                "maxLag must be non-negative, got " ^ Int.toString k)
            else k
      val outLenInf = IntInf.+ (IntInf.* (IntInf.fromInt 2, IntInf.fromInt kMax), IntInf.fromInt 1)
      val outLen = checkElemLim (ctx, FftError.defaultLimits, outLenInf)
      fun scaledUnit (t : Tensor.f64) : Tensor.f64 * bool * bool =
        let
          val v = Tensor.toRealVector t
          val len = RealVector.length v
          fun findMax (i, mx, hasNonFin) =
            if i >= len then (mx, hasNonFin)
            else
              let val u = RealVector.sub (v, i)
              in
                if not (Real.isFinite u) then (mx, true)
                else findMax (i + 1, Real.max (mx, Real.abs u), hasNonFin)
              end
          val (mx, hasNonFin) = findMax (0, 0.0, false)
        in
          if hasNonFin then (t, false, true)
          else if mx <= 0.0 then (t, true, false)
          else
            let
              fun sumSqScaled (i, acc) =
                if i >= len then acc
                else
                  let val r = RealVector.sub (v, i) / mx
                  in sumSqScaled (i + 1, acc + r * r) end
              val s = Math.sqrt (sumSqScaled (0, 0.0))
              val unitVec = RealVector.tabulate (len, fn i => (RealVector.sub (v, i) / mx) / s)
            in
              (Tensor.fromRealVector ([len], unitVec), false, false)
            end
        end
      val (useFullCorr, zeroNorm) =
        if normalize then
          let
            val (ux, xZero, xNonFin) = scaledUnit x
            val (uy, yZero, yNonFin) = scaledUnit y
          in
            if xNonFin orelse yNonFin then (correlate Full (x, y), false)
            else if xZero orelse yZero then (Tensor.zeros TensorDtype.f64 [nx + ny - 1], true)
            else (correlate Full (ux, uy), false)
          end
        else (correlate Full (x, y), false)
      val cVec = Tensor.toRealVector useFullCorr
      val zeroOffset = ny - 1
      val fullLen = nx + ny - 1
      val lags =
        Tensor.fromVector TensorDtype.i64 ([outLen],
          Vector.tabulate (outLen, fn i => Int64.fromInt (i - kMax)))
      val values =
        Tensor.fromRealVector ([outLen],
          RealVector.tabulate (outLen, fn i =>
            if zeroNorm then 0.0
            else
              let
                val lag = i - kMax
                val idx = lag + zeroOffset
              in
                if idx >= 0 andalso idx < fullLen then RealVector.sub (cVec, idx) else 0.0
              end))
    in
      {lags = lags, values = values}
    end

  (* ---- Overlap-Add & Overlap-Save Blocked N-D Convolution ---- *)

  fun sliceFullToMode (fullArr : RealArray.array, fullShp : int list,
                       outShp : int list, starts : int list,
                       outElems : int, elemsPerItem : int) : RealVector.vector =
    if outShp = fullShp andalso List.all (fn s => s = 0) starts then
      RealArray.vector fullArr
    else
      let
        val rk = List.length outShp
        val fullStr = computeStrides fullShp
        val outStr = computeStrides outShp
        val outArr = RealArray.array (elemsPerItem * outElems, 0.0)
        fun iter (ax, srcOff, dstOff) =
          if ax >= rk then
            if elemsPerItem = 1 then
              RealArray.update (outArr, dstOff, RealArray.sub (fullArr, srcOff))
            else (
              RealArray.update (outArr, 2 * dstOff, RealArray.sub (fullArr, 2 * srcOff));
              RealArray.update (outArr, 2 * dstOff + 1, RealArray.sub (fullArr, 2 * srcOff + 1))
            )
          else
            let
              val d = List.nth (outShp, ax)
              val st = List.nth (starts, ax)
              val ss = Vector.sub (fullStr, ax)
              val ds = Vector.sub (outStr, ax)
              fun lp i =
                if i >= d then ()
                else (iter (ax + 1, srcOff + (st + i) * ss, dstOff + i * ds); lp (i + 1))
            in
              lp 0
            end
        val () = iter (0, 0, 0)
      in
        RealArray.vector outArr
      end

  fun chooseOaParams (ctx : string, lim : FftError.limits, blockOpt : int option,
                      nx : int, nh : int) : int * int =
    case blockOpt of
      SOME bs =>
        if bs <= 0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "blockSize must be positive, got " ^ Int.toString bs)
        else
          let
            val bUse = Int.min (nx, bs)
            val minLInf = IntInf.+ (IntInf.fromInt bUse, IntInf.fromInt (nh - 1))
            val minL = checkElemLim (ctx, lim, minLInf)
          in
            (bUse, FftPlan.nextFastLen minL)
          end
    | NONE =>
        if nx <= 2 * nh orelse nx <= 64 then
          let
            val minLInf = IntInf.+ (IntInf.fromInt nx, IntInf.fromInt (nh - 1))
            val minL = checkElemLim (ctx, lim, minLInf)
          in
            (nx, FftPlan.nextFastLen minL)
          end
        else
          let
            val nhInf = IntInf.fromInt nh
            val twoNhInf = IntInf.* (IntInf.fromInt 2, nhInf)
            val fourNhInf = IntInf.* (IntInf.fromInt 4, nhInf)
            val targetRawInf = IntInf.max (IntInf.fromInt 64,
                                 IntInf.min (IntInf.fromInt 65536, fourNhInf))
            val targetMinInf = IntInf.max (targetRawInf, twoNhInf)
            val targetMin = checkElemLim (ctx, lim, targetMinInf)
            val l = FftPlan.nextFastLen targetMin
            val b = Int.min (nx, Int.max (1, l - nh + 1))
          in
            (b, l)
          end

  fun chooseOsParams (ctx : string, lim : FftError.limits, blockOpt : int option,
                      nx : int, nh : int) : int * int =
    let val ov = nh - 1
    in
      case blockOpt of
        SOME bs =>
          if bs <= 0 then
            FftError.fail (FftError.InvalidArgument, ctx,
              "blockSize must be positive, got " ^ Int.toString bs)
          else
            let
              val minLInf = IntInf.+ (IntInf.fromInt bs, IntInf.fromInt ov)
              val minL = checkElemLim (ctx, lim, minLInf)
              val l = FftPlan.nextFastLen minL
            in
              (l - ov, l)
            end
      | NONE =>
          if nx <= 2 * nh orelse nx <= 64 then
            let
              val minLInf = IntInf.+ (IntInf.fromInt nx, IntInf.fromInt ov)
              val minL = checkElemLim (ctx, lim, minLInf)
              val l = FftPlan.nextFastLen minL
            in
              (l - ov, l)
            end
          else
            let
              val nhInf = IntInf.fromInt nh
              val twoNhInf = IntInf.* (IntInf.fromInt 2, nhInf)
              val fourNhInf = IntInf.* (IntInf.fromInt 4, nhInf)
              val targetRawInf = IntInf.max (IntInf.fromInt 64,
                                   IntInf.min (IntInf.fromInt 65536, fourNhInf))
              val targetMinInf = IntInf.max (targetRawInf, twoNhInf)
              val targetMin = checkElemLim (ctx, lim, targetMinInf)
              val l = FftPlan.nextFastLen targetMin
            in
              (l - ov, l)
            end
    end

  fun oaConvolveRealCore (ctx : string, mode : conv_mode, axesOpt : int list option,
                          blockOpt : int option, lim : FftError.limits,
                          a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    case mode of
      Circular => convolveNd {mode = Circular, axes = axesOpt, limits = lim} (a, b)
    | _ =>
        let
          val g0 = analyzeConvGeom (ctx, mode, axesOpt, lim, Tensor.shape a, Tensor.shape b)
        in
          if #outElems g0 = 0 then Tensor.zeros TensorDtype.f64 (#outShp g0)
          else if null (#axList g0) then
            let
              val (vA, vB) = prepPairF64 (g0, a, b)
            in
              Tensor.fromRealVector (#outShp g0, realConvNdVec (ctx, mode, false, lim, g0, vA, vB))
            end
          else
            let
              (* Commutativity of convolution: let X be the larger tensor and H the smaller *)
              val (vA, vB) = prepPairF64 (g0, a, b)
              val (xShp, xVec, hShp, hVec) =
                if RealVector.length vA >= RealVector.length vB then
                  (#batchShpA g0, vA, #batchShpB g0, vB)
                else
                  (#batchShpB g0, vB, #batchShpA g0, vA)
              val rk = #rk g0
              val axList = #axList g0
              val nConv = List.length axList
              val lastAx = List.last axList
              val initAxes = List.take (axList, nConv - 1)
              val fullShp = #fullShp g0
              val fullElems = checkElemLim (ctx, lim, prodShapeInf fullShp)
              val _ = checkRealBufLim (ctx, IntInf.fromInt fullElems)

              val (blkShp, fftShp) =
                let
                  fun build (i, xd :: xds, hd_ :: hds, accB, accL) =
                        if Vector.sub (#isConvAx g0, i) then
                          let val (bi, li) = chooseOaParams (ctx, lim, blockOpt, xd, hd_)
                          in build (i + 1, xds, hds, bi :: accB, li :: accL) end
                        else build (i + 1, xds, hds, 1 :: accB, xd :: accL)
                    | build (_, [], [], accB, accL) = (List.rev accB, List.rev accL)
                    | build _ = raise Fail "unreachable"
                in
                  build (0, xShp, hShp, [], [])
                end

              val lastN = List.nth (fftShp, lastAx)
              val lastHalf = lastN div 2 + 1
              val specShp = replaceAt (fftShp, lastAx, lastHalf)
              val specElems = checkElemLim (ctx, lim, prodShapeInf specShp)
              val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt specElems))

              val rPlan = FftPlan.planRfftWithLimits lim lastN
              val rScratch = FftPlan.allocRfftScratch rPlan
              val cPlans =
                List.map (fn ax =>
                  let
                    val len = List.nth (fftShp, ax)
                    val pl = FftPlan.planC128WithLimits lim len
                    val sc = FftPlan.allocScratch pl
                  in
                    (ax, pl, sc)
                  end) initAxes

              val specH = RealArray.array (2 * specElems, 0.0)
              val specX = RealArray.array (2 * specElems, 0.0)
              val fullOut = RealArray.array (fullElems, 0.0)

              val xStr = computeStrides xShp
              val hStr = computeStrides hShp
              val specStr = computeStrides specShp
              val fullStr = computeStrides fullShp
              val fiberIn = RealArray.array (lastN, 0.0)
              val fiberSpec = RealArray.array (2 * lastHalf, 0.0)
              val fiberOut = RealArray.array (lastN, 0.0)

              (* Precompute RFFT of H once *)
              val hLastLen = List.nth (hShp, lastAx)
              val hLastStr = Vector.sub (hStr, lastAx)
              val specLastStr = Vector.sub (specStr, lastAx)
              fun fillH (ax, hOff, sOff) =
                if ax >= rk then
                  let
                    fun cp j =
                      if j >= hLastLen then ()
                      else (RealArray.update (fiberIn, j, RealVector.sub (hVec, hOff + j * hLastStr)); cp (j + 1))
                    val () = cp 0
                    val () = zeroReals (fiberIn, hLastLen, lastN - hLastLen)
                    val () = FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                               {src = RealArray.vector fiberIn, dst = fiberSpec}
                    fun st j =
                      if j >= lastHalf then ()
                      else
                        let val p = 2 * (sOff + j * specLastStr)
                        in
                          RealArray.update (specH, p, RealArray.sub (fiberSpec, 2 * j));
                          RealArray.update (specH, p + 1, RealArray.sub (fiberSpec, 2 * j + 1));
                          st (j + 1)
                        end
                  in
                    st 0
                  end
                else if ax = lastAx then fillH (ax + 1, hOff, sOff)
                else
                  let
                    val d = List.nth (hShp, ax)
                    val hs = Vector.sub (hStr, ax)
                    val ss = Vector.sub (specStr, ax)
                    fun lp i = if i >= d then () else (fillH (ax + 1, hOff + i * hs, sOff + i * ss); lp (i + 1))
                  in
                    lp 0
                  end
              val () = fillH (0, 0, 0)
              val () =
                List.app (fn (ax, pl, sc) =>
                  execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specH))
                  cPlans

              val tileOrigin = Array.array (rk, 0)
              val tileLens = Array.array (rk, 0)

              fun runTile () =
                let
                  val () = zeroReals (specX, 0, 2 * specElems)
                  val xLastLen = Array.sub (tileLens, lastAx)
                  val xLastStart = Array.sub (tileOrigin, lastAx)
                  val xLastStr = Vector.sub (xStr, lastAx)
                  fun fillX (ax, xOff, sOff) =
                    if ax >= rk then
                      let
                        fun cp j =
                          if j >= xLastLen then ()
                          else (RealArray.update (fiberIn, j, RealVector.sub (xVec, xOff + j * xLastStr)); cp (j + 1))
                        val () = cp 0
                        val () = zeroReals (fiberIn, xLastLen, lastN - xLastLen)
                        val () = FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                                   {src = RealArray.vector fiberIn, dst = fiberSpec}
                        fun st j =
                          if j >= lastHalf then ()
                          else
                            let val p = 2 * (sOff + j * specLastStr)
                            in
                              RealArray.update (specX, p, RealArray.sub (fiberSpec, 2 * j));
                              RealArray.update (specX, p + 1, RealArray.sub (fiberSpec, 2 * j + 1));
                              st (j + 1)
                            end
                      in
                        st 0
                      end
                    else if ax = lastAx then fillX (ax + 1, xOff, sOff)
                    else if Vector.sub (#isConvAx g0, ax) then
                      let
                        val d = Array.sub (tileLens, ax)
                        val st0 = Array.sub (tileOrigin, ax)
                        val xs = Vector.sub (xStr, ax)
                        val ss = Vector.sub (specStr, ax)
                        fun lp i =
                          if i >= d then ()
                          else (fillX (ax + 1, xOff + (st0 + i) * xs, sOff + i * ss); lp (i + 1))
                      in
                        lp 0
                      end
                    else
                      let
                        val d = List.nth (xShp, ax)
                        val xs = Vector.sub (xStr, ax)
                        val ss = Vector.sub (specStr, ax)
                        fun lp i =
                          if i >= d then ()
                          else (fillX (ax + 1, xOff + i * xs, sOff + i * ss); lp (i + 1))
                      in
                        lp 0
                      end
                  val () = fillX (0, xLastStart * xLastStr, 0)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specX))
                      cPlans
                  val () = mulSpectrumInPlace (specX, specH, specElems, false)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, false, FftPlan.Backward, specShp, ax, specX))
                      (List.rev cPlans)

                  val validLastLen = Int.min (xLastLen + hLastLen - 1, List.nth (fullShp, lastAx) - xLastStart)
                  val fullLastStr = Vector.sub (fullStr, lastAx)
                  fun accumOut (ax, sOff, fOff) =
                    if ax >= rk then
                      let
                        fun g j =
                          if j >= lastHalf then ()
                          else
                            let val p = 2 * (sOff + j * specLastStr)
                            in
                              RealArray.update (fiberSpec, 2 * j, RealArray.sub (specX, p));
                              RealArray.update (fiberSpec, 2 * j + 1, RealArray.sub (specX, p + 1));
                              g (j + 1)
                            end
                        val () = g 0
                        val () = FftPlan.execIrfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
                                   {src = RealArray.vector fiberSpec, dst = fiberOut}
                        fun add j =
                          if j >= validLastLen then ()
                          else
                            let val idx = fOff + j * fullLastStr
                            in
                              RealArray.update (fullOut, idx,
                                RealArray.sub (fullOut, idx) + RealArray.sub (fiberOut, j));
                              add (j + 1)
                            end
                      in
                        add 0
                      end
                    else if ax = lastAx then accumOut (ax + 1, sOff, fOff)
                    else if Vector.sub (#isConvAx g0, ax) then
                      let
                        val st0 = Array.sub (tileOrigin, ax)
                        val span = Int.min (Array.sub (tileLens, ax) + List.nth (hShp, ax) - 1,
                                            List.nth (fullShp, ax) - st0)
                        val ss = Vector.sub (specStr, ax)
                        val fs = Vector.sub (fullStr, ax)
                        fun lp i =
                          if i >= span then ()
                          else (accumOut (ax + 1, sOff + i * ss, fOff + (st0 + i) * fs); lp (i + 1))
                      in
                        lp 0
                      end
                    else
                      let
                        val d = List.nth (fullShp, ax)
                        val ss = Vector.sub (specStr, ax)
                        val fs = Vector.sub (fullStr, ax)
                        fun lp i =
                          if i >= d then ()
                          else (accumOut (ax + 1, sOff + i * ss, fOff + i * fs); lp (i + 1))
                      in
                        lp 0
                      end
                in
                  accumOut (0, 0, xLastStart * fullLastStr)
                end

              fun iterTiles ax =
                if ax >= rk then runTile ()
                else if Vector.sub (#isConvAx g0, ax) then
                  let
                    val nx = List.nth (xShp, ax)
                    val blk = List.nth (blkShp, ax)
                    fun lp pos =
                      if pos >= nx then ()
                      else (
                        Array.update (tileOrigin, ax, pos);
                        Array.update (tileLens, ax, Int.min (blk, nx - pos));
                        iterTiles (ax + 1);
                        lp (pos + blk)
                      )
                  in
                    lp 0
                  end
                else iterTiles (ax + 1)
              val () = iterTiles 0
              val outVec = sliceFullToMode (fullOut, fullShp, #outShp g0, #starts g0, #outElems g0, 1)
            in
              Tensor.fromRealVector (#outShp g0, outVec)
            end
        end

  fun oaConvolveOpts {mode, axes, blockSize, limits} (a, b) =
    oaConvolveRealCore ("FftConv.oaConvolveOpts", mode, axes, blockSize, limits, a, b)

  fun oaConvolve mode (a, b) =
    oaConvolveRealCore ("FftConv.oaConvolve", mode, NONE, NONE, FftError.defaultLimits, a, b)

  fun oaConvolveC128 mode (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    case mode of
      Circular => convolveC128 Circular (a, b)
    | _ =>
        let
          val ctx = "FftConv.oaConvolveC128"
          val g0 = analyzeConvGeom (ctx, mode, NONE, FftError.defaultLimits, Tensor.shape a, Tensor.shape b)
        in
          if #outElems g0 = 0 then Tensor.zeros TensorDtype.c128 (#outShp g0)
          else
            let
              val (vA, vB) = prepPairC128 (g0, a, b)
              val (xShp, xVec, hShp, hVec) =
                if RealVector.length vA >= RealVector.length vB then
                  (#batchShpA g0, vA, #batchShpB g0, vB)
                else
                  (#batchShpB g0, vB, #batchShpA g0, vA)
              val rk = #rk g0
              val axList = #axList g0
              val fullShp = #fullShp g0
              val fullElems = checkElemLim (ctx, FftError.defaultLimits, prodShapeInf fullShp)
              val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt fullElems))
              val (blkShp, fftShp) =
                let
                  fun build (i, xd :: xds, hd_ :: hds, accB, accL) =
                        let val (bi, li) = chooseOaParams (ctx, FftError.defaultLimits, NONE, xd, hd_)
                        in build (i + 1, xds, hds, bi :: accB, li :: accL) end
                    | build (_, [], [], accB, accL) = (List.rev accB, List.rev accL)
                    | build _ = raise Fail "unreachable"
                in
                  build (0, xShp, hShp, [], [])
                end
              val fftElems = checkElemLim (ctx, FftError.defaultLimits, prodShapeInf fftShp)
              val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt fftElems))
              val cPlans =
                List.map (fn ax =>
                  let
                    val len = List.nth (fftShp, ax)
                    val pl = FftPlan.planC128WithLimits FftError.defaultLimits len
                    val sc = FftPlan.allocScratch pl
                  in
                    (ax, pl, sc)
                  end) axList
              val bufH = RealArray.array (2 * fftElems, 0.0)
              val bufX = RealArray.array (2 * fftElems, 0.0)
              val fullOut = RealArray.array (2 * fullElems, 0.0)
              val xStr = computeStrides xShp
              val hStr = computeStrides hShp
              val fftStr = computeStrides fftShp
              val fullStr = computeStrides fullShp

              fun fillH (ax, hOff, fOff) =
                if ax >= rk then (
                  RealArray.update (bufH, 2 * fOff, RealVector.sub (hVec, 2 * hOff));
                  RealArray.update (bufH, 2 * fOff + 1, RealVector.sub (hVec, 2 * hOff + 1))
                ) else
                  let
                    val d = List.nth (hShp, ax)
                    val hs = Vector.sub (hStr, ax)
                    val fs = Vector.sub (fftStr, ax)
                    fun lp i = if i >= d then () else (fillH (ax + 1, hOff + i * hs, fOff + i * fs); lp (i + 1))
                  in lp 0 end
              val () = fillH (0, 0, 0)
              val () =
                List.app (fn (ax, pl, sc) =>
                  execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, fftShp, ax, bufH))
                  cPlans

              val tileOrigin = Array.array (rk, 0)
              val tileLens = Array.array (rk, 0)
              fun runTile () =
                let
                  val () = zeroReals (bufX, 0, 2 * fftElems)
                  fun fillX (ax, xOff, fOff) =
                    if ax >= rk then (
                      RealArray.update (bufX, 2 * fOff, RealVector.sub (xVec, 2 * xOff));
                      RealArray.update (bufX, 2 * fOff + 1, RealVector.sub (xVec, 2 * xOff + 1))
                    ) else
                      let
                        val d = Array.sub (tileLens, ax)
                        val st0 = Array.sub (tileOrigin, ax)
                        val xs = Vector.sub (xStr, ax)
                        val fs = Vector.sub (fftStr, ax)
                        fun lp i = if i >= d then () else (fillX (ax + 1, xOff + (st0 + i) * xs, fOff + i * fs); lp (i + 1))
                      in lp 0 end
                  val () = fillX (0, 0, 0)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, fftShp, ax, bufX))
                      cPlans
                  val () = mulSpectrumInPlace (bufX, bufH, fftElems, false)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, false, FftPlan.Backward, fftShp, ax, bufX))
                      (List.rev cPlans)
                  fun accum (ax, bOff, oOff) =
                    if ax >= rk then (
                      RealArray.update (fullOut, 2 * oOff,
                        RealArray.sub (fullOut, 2 * oOff) + RealArray.sub (bufX, 2 * bOff));
                      RealArray.update (fullOut, 2 * oOff + 1,
                        RealArray.sub (fullOut, 2 * oOff + 1) + RealArray.sub (bufX, 2 * bOff + 1))
                    ) else
                      let
                        val st0 = Array.sub (tileOrigin, ax)
                        val span = Int.min (Array.sub (tileLens, ax) + List.nth (hShp, ax) - 1,
                                            List.nth (fullShp, ax) - st0)
                        val bs = Vector.sub (fftStr, ax)
                        val os = Vector.sub (fullStr, ax)
                        fun lp i = if i >= span then () else (accum (ax + 1, bOff + i * bs, oOff + (st0 + i) * os); lp (i + 1))
                      in lp 0 end
                in
                  accum (0, 0, 0)
                end
              fun iterTiles ax =
                if ax >= rk then runTile ()
                else
                  let
                    val nx = List.nth (xShp, ax)
                    val blk = List.nth (blkShp, ax)
                    fun lp pos =
                      if pos >= nx then ()
                      else (
                        Array.update (tileOrigin, ax, pos);
                        Array.update (tileLens, ax, Int.min (blk, nx - pos));
                        iterTiles (ax + 1);
                        lp (pos + blk)
                      )
                  in lp 0 end
              val () = iterTiles 0
              val outVec = sliceFullToMode (fullOut, fullShp, #outShp g0, #starts g0, #outElems g0, 2)
            in
              Tensor.fromComplex128RealVector (#outShp g0, outVec)
            end
        end

  fun osConvolveRealCore (ctx : string, mode : conv_mode, axesOpt : int list option,
                          blockOpt : int option, lim : FftError.limits,
                          a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    case mode of
      Circular => convolveNd {mode = Circular, axes = axesOpt, limits = lim} (a, b)
    | _ =>
        let
          val g0 = analyzeConvGeom (ctx, mode, axesOpt, lim, Tensor.shape a, Tensor.shape b)
        in
          if #outElems g0 = 0 then Tensor.zeros TensorDtype.f64 (#outShp g0)
          else if null (#axList g0) then
            let
              val (vA, vB) = prepPairF64 (g0, a, b)
            in
              Tensor.fromRealVector (#outShp g0, realConvNdVec (ctx, mode, false, lim, g0, vA, vB))
            end
          else
            let
              val (vA, vB) = prepPairF64 (g0, a, b)
              val (xShp, xVec, hShp, hVec) =
                if RealVector.length vA >= RealVector.length vB then
                  (#batchShpA g0, vA, #batchShpB g0, vB)
                else
                  (#batchShpB g0, vB, #batchShpA g0, vA)
              val rk = #rk g0
              val axList = #axList g0
              val nConv = List.length axList
              val lastAx = List.last axList
              val initAxes = List.take (axList, nConv - 1)
              val fullShp = #fullShp g0
              val fullElems = checkElemLim (ctx, lim, prodShapeInf fullShp)
              val _ = checkRealBufLim (ctx, IntInf.fromInt fullElems)

              val (stepShp, fftShp, ovShp) =
                let
                  fun build (i, xd :: xds, hd_ :: hds, accS, accL, accO) =
                        if Vector.sub (#isConvAx g0, i) then
                          let val (si, li) = chooseOsParams (ctx, lim, blockOpt, xd, hd_)
                          in build (i + 1, xds, hds, si :: accS, li :: accL, (hd_ - 1) :: accO) end
                        else build (i + 1, xds, hds, 1 :: accS, xd :: accL, 0 :: accO)
                    | build (_, [], [], accS, accL, accO) =
                        (List.rev accS, List.rev accL, List.rev accO)
                    | build _ = raise Fail "unreachable"
                in
                  build (0, xShp, hShp, [], [], [])
                end

              val lastN = List.nth (fftShp, lastAx)
              val lastHalf = lastN div 2 + 1
              val specShp = replaceAt (fftShp, lastAx, lastHalf)
              val specElems = checkElemLim (ctx, lim, prodShapeInf specShp)
              val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt specElems))

              val rPlan = FftPlan.planRfftWithLimits lim lastN
              val rScratch = FftPlan.allocRfftScratch rPlan
              val cPlans =
                List.map (fn ax =>
                  let
                    val len = List.nth (fftShp, ax)
                    val pl = FftPlan.planC128WithLimits lim len
                    val sc = FftPlan.allocScratch pl
                  in
                    (ax, pl, sc)
                  end) initAxes

              val specH = RealArray.array (2 * specElems, 0.0)
              val specX = RealArray.array (2 * specElems, 0.0)
              val fullOut = RealArray.array (fullElems, 0.0)

              val xStr = computeStrides xShp
              val hStr = computeStrides hShp
              val specStr = computeStrides specShp
              val fullStr = computeStrides fullShp
              val fiberIn = RealArray.array (lastN, 0.0)
              val fiberSpec = RealArray.array (2 * lastHalf, 0.0)
              val fiberOut = RealArray.array (lastN, 0.0)

              val hLastLen = List.nth (hShp, lastAx)
              val hLastStr = Vector.sub (hStr, lastAx)
              val specLastStr = Vector.sub (specStr, lastAx)
              fun fillH (ax, hOff, sOff) =
                if ax >= rk then
                  let
                    fun cp j =
                      if j >= hLastLen then ()
                      else (RealArray.update (fiberIn, j, RealVector.sub (hVec, hOff + j * hLastStr)); cp (j + 1))
                    val () = cp 0
                    val () = zeroReals (fiberIn, hLastLen, lastN - hLastLen)
                    val () = FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                               {src = RealArray.vector fiberIn, dst = fiberSpec}
                    fun st j =
                      if j >= lastHalf then ()
                      else
                        let val p = 2 * (sOff + j * specLastStr)
                        in
                          RealArray.update (specH, p, RealArray.sub (fiberSpec, 2 * j));
                          RealArray.update (specH, p + 1, RealArray.sub (fiberSpec, 2 * j + 1));
                          st (j + 1)
                        end
                  in st 0 end
                else if ax = lastAx then fillH (ax + 1, hOff, sOff)
                else
                  let
                    val d = List.nth (hShp, ax)
                    val hs = Vector.sub (hStr, ax)
                    val ss = Vector.sub (specStr, ax)
                    fun lp i = if i >= d then () else (fillH (ax + 1, hOff + i * hs, sOff + i * ss); lp (i + 1))
                  in lp 0 end
              val () = fillH (0, 0, 0)
              val () =
                List.app (fn (ax, pl, sc) =>
                  execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specH))
                  cPlans

              val outOrigin = Array.array (rk, 0)
              fun runTile () =
                let
                  val () = zeroReals (specX, 0, 2 * specElems)
                  val ovLast = List.nth (ovShp, lastAx)
                  val oLast = Array.sub (outOrigin, lastAx)
                  val nxLast = List.nth (xShp, lastAx)
                  val xLastStr = Vector.sub (xStr, lastAx)
                  fun fillX (ax, xBase, inBounds, sOff) =
                    if ax >= rk then
                      if not inBounds then ()
                      else
                        let
                          fun cp j =
                            if j >= lastN then ()
                            else
                              let
                                val xi = j - ovLast + oLast
                                val v =
                                  if xi >= 0 andalso xi < nxLast then
                                    RealVector.sub (xVec, xBase + xi * xLastStr)
                                  else 0.0
                              in
                                RealArray.update (fiberIn, j, v);
                                cp (j + 1)
                              end
                          val () = cp 0
                          val () = FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                                     {src = RealArray.vector fiberIn, dst = fiberSpec}
                          fun st j =
                            if j >= lastHalf then ()
                            else
                              let val p = 2 * (sOff + j * specLastStr)
                              in
                                RealArray.update (specX, p, RealArray.sub (fiberSpec, 2 * j));
                                RealArray.update (specX, p + 1, RealArray.sub (fiberSpec, 2 * j + 1));
                                st (j + 1)
                              end
                        in st 0 end
                    else if ax = lastAx then fillX (ax + 1, xBase, inBounds, sOff)
                    else if Vector.sub (#isConvAx g0, ax) then
                      let
                        val lAx = List.nth (fftShp, ax)
                        val ovAx = List.nth (ovShp, ax)
                        val oAx = Array.sub (outOrigin, ax)
                        val nxAx = List.nth (xShp, ax)
                        val xs = Vector.sub (xStr, ax)
                        val ss = Vector.sub (specStr, ax)
                        fun lp c =
                          if c >= lAx then ()
                          else
                            let val xi = c - ovAx + oAx
                            in
                              if xi >= 0 andalso xi < nxAx then
                                fillX (ax + 1, xBase + xi * xs, inBounds, sOff + c * ss)
                              else ();
                              lp (c + 1)
                            end
                      in lp 0 end
                    else
                      let
                        val d = List.nth (xShp, ax)
                        val xs = Vector.sub (xStr, ax)
                        val ss = Vector.sub (specStr, ax)
                        fun lp i = if i >= d then () else (fillX (ax + 1, xBase + i * xs, inBounds, sOff + i * ss); lp (i + 1))
                      in lp 0 end
                  val () = fillX (0, 0, true, 0)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specX))
                      cPlans
                  val () = mulSpectrumInPlace (specX, specH, specElems, false)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, false, FftPlan.Backward, specShp, ax, specX))
                      (List.rev cPlans)

                  val stepLast = List.nth (stepShp, lastAx)
                  val fullLast = List.nth (fullShp, lastAx)
                  val validLast = Int.min (stepLast, fullLast - oLast)
                  val fullLastStr = Vector.sub (fullStr, lastAx)
                  fun saveOut (ax, sOff, fOff) =
                    if ax >= rk then
                      let
                        fun g j =
                          if j >= lastHalf then ()
                          else
                            let val p = 2 * (sOff + j * specLastStr)
                            in
                              RealArray.update (fiberSpec, 2 * j, RealArray.sub (specX, p));
                              RealArray.update (fiberSpec, 2 * j + 1, RealArray.sub (specX, p + 1));
                              g (j + 1)
                            end
                        val () = g 0
                        val () = FftPlan.execIrfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
                                   {src = RealArray.vector fiberSpec, dst = fiberOut}
                        fun cp j =
                          if j >= validLast then ()
                          else (
                            RealArray.update (fullOut, fOff + j * fullLastStr,
                              RealArray.sub (fiberOut, ovLast + j));
                            cp (j + 1)
                          )
                      in cp 0 end
                    else if ax = lastAx then saveOut (ax + 1, sOff, fOff)
                    else if Vector.sub (#isConvAx g0, ax) then
                      let
                        val st0 = Array.sub (outOrigin, ax)
                        val ovAx = List.nth (ovShp, ax)
                        val validSpan = Int.min (List.nth (stepShp, ax), List.nth (fullShp, ax) - st0)
                        val ss = Vector.sub (specStr, ax)
                        val fs = Vector.sub (fullStr, ax)
                        fun lp j =
                          if j >= validSpan then ()
                          else (saveOut (ax + 1, sOff + (ovAx + j) * ss, fOff + (st0 + j) * fs); lp (j + 1))
                      in lp 0 end
                    else
                      let
                        val d = List.nth (fullShp, ax)
                        val ss = Vector.sub (specStr, ax)
                        val fs = Vector.sub (fullStr, ax)
                        fun lp i = if i >= d then () else (saveOut (ax + 1, sOff + i * ss, fOff + i * fs); lp (i + 1))
                      in lp 0 end
                in
                  saveOut (0, 0, oLast * fullLastStr)
                end

              fun iterTiles ax =
                if ax >= rk then runTile ()
                else if Vector.sub (#isConvAx g0, ax) then
                  let
                    val fullLen = List.nth (fullShp, ax)
                    val stp = List.nth (stepShp, ax)
                    fun lp pos =
                      if pos >= fullLen then ()
                      else (
                        Array.update (outOrigin, ax, pos);
                        iterTiles (ax + 1);
                        lp (pos + stp)
                      )
                  in lp 0 end
                else iterTiles (ax + 1)
              val () = iterTiles 0
              val outVec = sliceFullToMode (fullOut, fullShp, #outShp g0, #starts g0, #outElems g0, 1)
            in
              Tensor.fromRealVector (#outShp g0, outVec)
            end
        end

  fun osConvolveOpts {mode, axes, blockSize, limits} (a, b) =
    osConvolveRealCore ("FftConv.osConvolveOpts", mode, axes, blockSize, limits, a, b)

  fun osConvolve mode (a, b) =
    osConvolveRealCore ("FftConv.osConvolve", mode, NONE, NONE, FftError.defaultLimits, a, b)

  fun osConvolveC128 mode (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    case mode of
      Circular => convolveC128 Circular (a, b)
    | _ =>
        let
          val ctx = "FftConv.osConvolveC128"
          val g0 = analyzeConvGeom (ctx, mode, NONE, FftError.defaultLimits, Tensor.shape a, Tensor.shape b)
        in
          if #outElems g0 = 0 then Tensor.zeros TensorDtype.c128 (#outShp g0)
          else
            let
              val (vA, vB) = prepPairC128 (g0, a, b)
              val (xShp, xVec, hShp, hVec) =
                if RealVector.length vA >= RealVector.length vB then
                  (#batchShpA g0, vA, #batchShpB g0, vB)
                else
                  (#batchShpB g0, vB, #batchShpA g0, vA)
              val rk = #rk g0
              val axList = #axList g0
              val fullShp = #fullShp g0
              val fullElems = checkElemLim (ctx, FftError.defaultLimits, prodShapeInf fullShp)
              val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt fullElems))
              val (stepShp, fftShp, ovShp) =
                let
                  fun build (xd :: xds, hd_ :: hds, accS, accL, accO) =
                        let val (si, li) = chooseOsParams (ctx, FftError.defaultLimits, NONE, xd, hd_)
                        in build (xds, hds, si :: accS, li :: accL, (hd_ - 1) :: accO) end
                    | build ([], [], accS, accL, accO) = (List.rev accS, List.rev accL, List.rev accO)
                    | build _ = raise Fail "unreachable"
                in build (xShp, hShp, [], [], []) end
              val fftElems = checkElemLim (ctx, FftError.defaultLimits, prodShapeInf fftShp)
              val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt fftElems))
              val cPlans =
                List.map (fn ax =>
                  let
                    val len = List.nth (fftShp, ax)
                    val pl = FftPlan.planC128WithLimits FftError.defaultLimits len
                    val sc = FftPlan.allocScratch pl
                  in (ax, pl, sc) end) axList
              val bufH = RealArray.array (2 * fftElems, 0.0)
              val bufX = RealArray.array (2 * fftElems, 0.0)
              val fullOut = RealArray.array (2 * fullElems, 0.0)
              val xStr = computeStrides xShp
              val hStr = computeStrides hShp
              val fftStr = computeStrides fftShp
              val fullStr = computeStrides fullShp

              fun fillH (ax, hOff, fOff) =
                if ax >= rk then (
                  RealArray.update (bufH, 2 * fOff, RealVector.sub (hVec, 2 * hOff));
                  RealArray.update (bufH, 2 * fOff + 1, RealVector.sub (hVec, 2 * hOff + 1))
                ) else
                  let
                    val d = List.nth (hShp, ax)
                    val hs = Vector.sub (hStr, ax)
                    val fs = Vector.sub (fftStr, ax)
                    fun lp i = if i >= d then () else (fillH (ax + 1, hOff + i * hs, fOff + i * fs); lp (i + 1))
                  in lp 0 end
              val () = fillH (0, 0, 0)
              val () =
                List.app (fn (ax, pl, sc) =>
                  execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, fftShp, ax, bufH))
                  cPlans

              val outOrigin = Array.array (rk, 0)
              fun runTile () =
                let
                  val () = zeroReals (bufX, 0, 2 * fftElems)
                  fun fillX (ax, xBase, fOff) =
                    if ax >= rk then (
                      RealArray.update (bufX, 2 * fOff, RealVector.sub (xVec, 2 * xBase));
                      RealArray.update (bufX, 2 * fOff + 1, RealVector.sub (xVec, 2 * xBase + 1))
                    ) else
                      let
                        val lAx = List.nth (fftShp, ax)
                        val ovAx = List.nth (ovShp, ax)
                        val oAx = Array.sub (outOrigin, ax)
                        val nxAx = List.nth (xShp, ax)
                        val xs = Vector.sub (xStr, ax)
                        val fs = Vector.sub (fftStr, ax)
                        fun lp c =
                          if c >= lAx then ()
                          else
                            let val xi = c - ovAx + oAx
                            in
                              if xi >= 0 andalso xi < nxAx then
                                fillX (ax + 1, xBase + xi * xs, fOff + c * fs)
                              else ();
                              lp (c + 1)
                            end
                      in lp 0 end
                  val () = fillX (0, 0, 0)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, fftShp, ax, bufX))
                      cPlans
                  val () = mulSpectrumInPlace (bufX, bufH, fftElems, false)
                  val () =
                    List.app (fn (ax, pl, sc) =>
                      execC128AxisInPlace (pl, sc, false, FftPlan.Backward, fftShp, ax, bufX))
                      (List.rev cPlans)
                  fun saveOut (ax, bOff, oOff) =
                    if ax >= rk then (
                      RealArray.update (fullOut, 2 * oOff, RealArray.sub (bufX, 2 * bOff));
                      RealArray.update (fullOut, 2 * oOff + 1, RealArray.sub (bufX, 2 * bOff + 1))
                    ) else
                      let
                        val st0 = Array.sub (outOrigin, ax)
                        val ovAx = List.nth (ovShp, ax)
                        val span = Int.min (List.nth (stepShp, ax), List.nth (fullShp, ax) - st0)
                        val bs = Vector.sub (fftStr, ax)
                        val os = Vector.sub (fullStr, ax)
                        fun lp j = if j >= span then () else (saveOut (ax + 1, bOff + (ovAx + j) * bs, oOff + (st0 + j) * os); lp (j + 1))
                      in lp 0 end
                in
                  saveOut (0, 0, 0)
                end
              fun iterTiles ax =
                if ax >= rk then runTile ()
                else
                  let
                    val fullLen = List.nth (fullShp, ax)
                    val stp = List.nth (stepShp, ax)
                    fun lp pos =
                      if pos >= fullLen then ()
                      else (Array.update (outOrigin, ax, pos); iterTiles (ax + 1); lp (pos + stp))
                  in lp 0 end
              val () = iterTiles 0
              val outVec = sliceFullToMode (fullOut, fullShp, #outShp g0, #starts g0, #outElems g0, 2)
            in
              Tensor.fromComplex128RealVector (#outShp g0, outVec)
            end
        end

  (* ---- O(1)-Memory Streaming Uniformly Partitioned Convolution ---- *)

  structure PartitionedConv =
  struct
    datatype state = State of {
      irLen : int,
      blockSize : int,
      nBins : int,
      numParts : int,
      plan : FftPlan.rfft_plan,
      scratch : FftPlan.c128_scratch,
      irSpecs : RealVector.vector,
      fdl : RealArray.array,
      prevInput : RealArray.array,
      pendingInput : RealArray.array,
      timeBuf : RealArray.array,
      specBuf : RealArray.array,
      accumSpec : RealArray.array,
      outBuf : RealArray.array,
      fdlHead : int ref,
      pendingLen : int ref,
      totalSamples : IntInf.int ref
    }

    fun init {ir : Tensor.f64, blockSize : int, limits : FftError.limits} : state =
      let
        val ctx = "FftConv.PartitionedConv.init"
        val () =
          if Tensor.rank ir <> 1 then
            FftError.fail (FftError.InvalidShape, ctx,
              "PartitionedConv requires a 1-D impulse response, got rank " ^ Int.toString (Tensor.rank ir))
          else ()
        val irLen = Tensor.size ir
        val () =
          if irLen <= 0 then
            FftError.fail (FftError.InvalidLength, ctx,
              "impulse response length must be positive, got " ^ Int.toString irLen)
          else if blockSize <= 0 then
            FftError.fail (FftError.InvalidArgument, ctx,
              "blockSize must be positive, got " ^ Int.toString blockSize)
          else ()
        val nfftInf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt blockSize)
        val nfft = checkElemLim (ctx, limits, nfftInf)
        val nBins = blockSize + 1
        val numParts = (irLen + blockSize - 1) div blockSize
        val () =
          if numParts > #maxSegments limits then
            FftError.fail (FftError.LimitExceeded, ctx,
              "partition count " ^ Int.toString numParts ^ " exceeds maxSegments ("
              ^ Int.toString (#maxSegments limits) ^ ")")
          else ()
        val specSize = 2 * nBins
        val totalSpecRealsInf = IntInf.* (IntInf.fromInt numParts, IntInf.fromInt specSize)
        val totalSpecReals = checkRealBufLim (ctx, totalSpecRealsInf)
        val _ = checkElemLim (ctx, limits, IntInf.* (IntInf.fromInt numParts, IntInf.fromInt nBins))
        (* Account for irSpecs + fdl + scratch buffers in bytes (8 bytes per real) *)
        val estBytesInf =
          IntInf.* (IntInf.fromInt 8,
            IntInf.+ (IntInf.* (IntInf.fromInt 2, totalSpecRealsInf),
                      IntInf.fromInt (5 * blockSize + 6 * nBins)))
        val () = checkPlanBytesLim (ctx, limits, estBytesInf)

        val plan = FftPlan.planRfftWithLimits limits nfft
        val scratch = FftPlan.allocRfftScratch plan
        val irVec = Tensor.toRealVector ir
        val irSpecsArr = RealArray.array (totalSpecReals, 0.0)
        val tmpTime = RealArray.array (nfft, 0.0)
        val tmpSpec = RealArray.array (specSize, 0.0)

        fun buildPart p =
          if p >= numParts then ()
          else
            let
              val srcStart = p * blockSize
              val copyLen = Int.min (blockSize, irLen - srcStart)
            in
              copyRealsFromVec (irVec, srcStart, tmpTime, 0, copyLen);
              zeroReals (tmpTime, copyLen, nfft - copyLen);
              FftPlan.execRfftInto (plan, scratch) {norm = FftPlan.Unnormalized}
                {src = RealArray.vector tmpTime, dst = tmpSpec};
              copyRealsArr (tmpSpec, 0, irSpecsArr, p * specSize, specSize);
              buildPart (p + 1)
            end
        val () = buildPart 0
      in
        State {
          irLen = irLen,
          blockSize = blockSize,
          nBins = nBins,
          numParts = numParts,
          plan = plan,
          scratch = scratch,
          irSpecs = RealArray.vector irSpecsArr,
          fdl = RealArray.array (totalSpecReals, 0.0),
          prevInput = RealArray.array (blockSize, 0.0),
          pendingInput = RealArray.array (blockSize, 0.0),
          timeBuf = RealArray.array (nfft, 0.0),
          specBuf = RealArray.array (specSize, 0.0),
          accumSpec = RealArray.array (specSize, 0.0),
          outBuf = RealArray.array (blockSize, 0.0),
          fdlHead = ref 0,
          pendingLen = ref 0,
          totalSamples = ref (IntInf.fromInt 0)
        }
      end

    fun reset (State s) : unit =
      let
        val b = #blockSize s
        val specLen = 2 * (#nBins s)
      in
        zeroReals (#fdl s, 0, (#numParts s) * specLen);
        zeroReals (#prevInput s, 0, b);
        zeroReals (#pendingInput s, 0, b);
        zeroReals (#timeBuf s, 0, 2 * b);
        zeroReals (#specBuf s, 0, specLen);
        zeroReals (#accumSpec s, 0, specLen);
        zeroReals (#outBuf s, 0, b);
        #fdlHead s := 0;
        #pendingLen s := 0;
        #totalSamples s := IntInf.fromInt 0
      end

    fun macSpectrum (accum : RealArray.array, specA : RealArray.array, specAOff : int,
                     irSpecs : RealVector.vector, hOff : int, nBins : int) : unit =
      let
        fun kLoop k =
          if k >= nBins then ()
          else
            let
              val k2 = 2 * k
              val ar = RealArray.sub (specA, specAOff + k2)
              val ai = RealArray.sub (specA, specAOff + k2 + 1)
              val br = RealVector.sub (irSpecs, hOff + k2)
              val bi = RealVector.sub (irSpecs, hOff + k2 + 1)
            in
              RealArray.update (accum, k2, RealArray.sub (accum, k2) + (ar * br - ai * bi));
              RealArray.update (accum, k2 + 1, RealArray.sub (accum, k2 + 1) + (ar * bi + ai * br));
              kLoop (k + 1)
            end
      in
        kLoop 0
      end

    (* Run one full B-sample FDL commit from prevInput + currSrc[currOff..currOff+B-1] into outBuf *)
    fun commitBlockFrom (State s, currSrc : RealArray.array, currOff : int) : unit =
      let
        val b = #blockSize s
        val nBins = #nBins s
        val specSize = 2 * nBins
        val numParts = #numParts s
        val head = !(#fdlHead s)
        val timeBuf = #timeBuf s
        val fdl = #fdl s
        val accum = #accumSpec s
        val irSpecs = #irSpecs s
      in
        copyRealsArr (#prevInput s, 0, timeBuf, 0, b);
        copyRealsArr (currSrc, currOff, timeBuf, b, b);
        copyRealsArr (currSrc, currOff, #prevInput s, 0, b);
        FftPlan.execRfftInto (#plan s, #scratch s) {norm = FftPlan.Unnormalized}
          {src = RealArray.vector timeBuf, dst = #specBuf s};
        copyRealsArr (#specBuf s, 0, fdl, head * specSize, specSize);
        zeroReals (accum, 0, specSize);
        let
          fun pLoop p =
            if p >= numParts then ()
            else
              let
                val slot = (head - p) mod numParts
                val slot' = if slot < 0 then slot + numParts else slot
              in
                macSpectrum (accum, fdl, slot' * specSize, irSpecs, p * specSize, nBins);
                pLoop (p + 1)
              end
        in
          pLoop 0
        end;
        #fdlHead s := (head + 1) mod numParts;
        FftPlan.execIrfftInto (#plan s, #scratch s) {norm = FftPlan.Backward}
          {src = RealArray.vector accum, dst = timeBuf};
        copyRealsArr (timeBuf, b, #outBuf s, 0, b)
      end

    (* Same hot path reading directly from an immutable RealVector (zero copy into pendingInput) *)
    fun commitBlockFromVec (State s, currVec : RealVector.vector, currOff : int) : unit =
      let
        val b = #blockSize s
        val nBins = #nBins s
        val specSize = 2 * nBins
        val numParts = #numParts s
        val head = !(#fdlHead s)
        val timeBuf = #timeBuf s
        val fdl = #fdl s
        val accum = #accumSpec s
        val irSpecs = #irSpecs s
      in
        copyRealsArr (#prevInput s, 0, timeBuf, 0, b);
        copyRealsFromVec (currVec, currOff, timeBuf, b, b);
        copyRealsFromVec (currVec, currOff, #prevInput s, 0, b);
        FftPlan.execRfftInto (#plan s, #scratch s) {norm = FftPlan.Unnormalized}
          {src = RealArray.vector timeBuf, dst = #specBuf s};
        copyRealsArr (#specBuf s, 0, fdl, head * specSize, specSize);
        zeroReals (accum, 0, specSize);
        let
          fun pLoop p =
            if p >= numParts then ()
            else
              let
                val slot = (head - p) mod numParts
                val slot' = if slot < 0 then slot + numParts else slot
              in
                macSpectrum (accum, fdl, slot' * specSize, irSpecs, p * specSize, nBins);
                pLoop (p + 1)
              end
        in
          pLoop 0
        end;
        #fdlHead s := (head + 1) mod numParts;
        FftPlan.execIrfftInto (#plan s, #scratch s) {norm = FftPlan.Backward}
          {src = RealArray.vector accum, dst = timeBuf};
        copyRealsArr (timeBuf, b, #outBuf s, 0, b)
      end

    (* Non-mutating speculative FDL step on pendingInput[0..pendingLen-1] zero-padded to B *)
    fun speculativeStep (State s) : unit =
      let
        val b = #blockSize s
        val pLen = !(#pendingLen s)
        val nBins = #nBins s
        val specSize = 2 * nBins
        val numParts = #numParts s
        val head = !(#fdlHead s)
        val timeBuf = #timeBuf s
        val fdl = #fdl s
        val accum = #accumSpec s
        val irSpecs = #irSpecs s
      in
        copyRealsArr (#prevInput s, 0, timeBuf, 0, b);
        copyRealsArr (#pendingInput s, 0, timeBuf, b, pLen);
        zeroReals (timeBuf, b + pLen, b - pLen);
        FftPlan.execRfftInto (#plan s, #scratch s) {norm = FftPlan.Unnormalized}
          {src = RealArray.vector timeBuf, dst = #specBuf s};
        zeroReals (accum, 0, specSize);
        (* p = 0 uses specBuf directly without modifying fdl *)
        macSpectrum (accum, #specBuf s, 0, irSpecs, 0, nBins);
        let
          fun pLoop p =
            if p >= numParts then ()
            else
              let
                val slot = (head - p) mod numParts
                val slot' = if slot < 0 then slot + numParts else slot
              in
                macSpectrum (accum, fdl, slot' * specSize, irSpecs, p * specSize, nBins);
                pLoop (p + 1)
              end
        in
          pLoop 1
        end;
        FftPlan.execIrfftInto (#plan s, #scratch s) {norm = FftPlan.Backward}
          {src = RealArray.vector accum, dst = timeBuf};
        copyRealsArr (timeBuf, b, #outBuf s, 0, pLen)
      end

    fun processBlock (st as State s) (block : Tensor.f64) : Tensor.f64 =
      let
        val ctx = "FftConv.PartitionedConv.processBlock"
        val () =
          if Tensor.rank block <> 1 then
            FftError.fail (FftError.InvalidShape, ctx,
              "processBlock requires a 1-D tensor, got rank " ^ Int.toString (Tensor.rank block))
          else ()
        val m = Tensor.size block
        val b = #blockSize s
      in
        if m = 0 then Tensor.zeros TensorDtype.f64 [0]
        else
          let
            val blkVec = Tensor.toRealVector block
          in
            if m = b andalso !(#pendingLen s) = 0 then (
              commitBlockFromVec (st, blkVec, 0);
              #totalSamples s := IntInf.+ (!(#totalSamples s), IntInf.fromInt b);
              Tensor.fromRealVector ([b], RealArray.vector (#outBuf s))
            ) else
              let
                val outArr = RealArray.array (m, 0.0)
                fun feed (inPos, outPos) =
                  if inPos >= m then ()
                  else
                    let
                      val rem = m - inPos
                      val pLen = !(#pendingLen s)
                    in
                      if pLen > 0 then
                        let
                          val take = Int.min (rem, b - pLen)
                          val () = copyRealsFromVec (blkVec, inPos, #pendingInput s, pLen, take)
                          val newPLen = pLen + take
                          val () = #pendingLen s := newPLen
                        in
                          if newPLen = b then (
                            commitBlockFrom (st, #pendingInput s, 0);
                            copyRealsArr (#outBuf s, pLen, outArr, outPos, take);
                            #pendingLen s := 0;
                            feed (inPos + take, outPos + take)
                          ) else (
                            speculativeStep st;
                            copyRealsArr (#outBuf s, pLen, outArr, outPos, take);
                            feed (inPos + take, outPos + take)
                          )
                        end
                      else if rem >= b then (
                        commitBlockFromVec (st, blkVec, inPos);
                        copyRealsArr (#outBuf s, 0, outArr, outPos, b);
                        feed (inPos + b, outPos + b)
                      ) else (
                        copyRealsFromVec (blkVec, inPos, #pendingInput s, 0, rem);
                        #pendingLen s := rem;
                        speculativeStep st;
                        copyRealsArr (#outBuf s, 0, outArr, outPos, rem);
                        feed (inPos + rem, outPos + rem)
                      )
                    end
                val () = feed (0, 0)
                val () = #totalSamples s := IntInf.+ (!(#totalSamples s), IntInf.fromInt m)
              in
                Tensor.fromRealVector ([m], RealArray.vector outArr)
              end
          end
      end

    fun flush (st as State s) : Tensor.f64 =
      if IntInf.<= (!(#totalSamples s), IntInf.fromInt 0) then
        Tensor.zeros TensorDtype.f64 [0]
      else
        let
          val tailLen = #irLen s - 1
        in
          if tailLen <= 0 then (reset st; Tensor.zeros TensorDtype.f64 [0])
          else
            let
              val b = #blockSize s
              val tailArr = RealArray.array (tailLen, 0.0)
              val pLen = !(#pendingLen s)
              val pos0 =
                if pLen > 0 then
                  let
                    val () = zeroReals (#pendingInput s, pLen, b - pLen)
                    val () = commitBlockFrom (st, #pendingInput s, 0)
                    val avail = Int.min (tailLen, b - pLen)
                  in
                    copyRealsArr (#outBuf s, pLen, tailArr, 0, avail);
                    avail
                  end
                else 0
              val zeros = RealArray.array (b, 0.0)
              fun drain pos =
                if pos >= tailLen then ()
                else
                  let
                    val () = commitBlockFrom (st, zeros, 0)
                    val take = Int.min (b, tailLen - pos)
                  in
                    copyRealsArr (#outBuf s, 0, tailArr, pos, take);
                    drain (pos + take)
                  end
              val () = drain pos0
              val () = reset st
            in
              Tensor.fromRealVector ([tailLen], RealArray.vector tailArr)
            end
        end
  end

  (* ---- Frequency-Domain Wiener & Tikhonov Deconvolution ---- *)

  fun checkFiniteVec (ctx : string, label : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun lp i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          FftError.fail (FftError.NonFiniteInput, ctx,
            label ^ " contains non-finite value at flat index " ^ Int.toString i)
        else lp (i + 1)
    in
      lp 0
    end

  fun deconvCore (ctx : string, regParam : real, paramName : string,
                  sigT : Tensor.f64, psfT : Tensor.f64) : Tensor.f64 =
    let
      val sigShp = Tensor.shape sigT
      val psfShp = Tensor.shape psfT
      val rk = List.length sigShp
      val () =
        if rk = 0 then
          FftError.fail (FftError.InvalidShape, ctx,
            "deconvolution requires rank >= 1")
        else if List.length psfShp <> rk then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "signal rank (" ^ Int.toString rk ^ ") and psf rank ("
            ^ Int.toString (List.length psfShp) ^ ") must match")
        else if not (Real.isFinite regParam) orelse regParam < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            paramName ^ " must be finite and non-negative")
        else checkRankLim (ctx, FftError.defaultLimits, rk)

      fun checkDims ([], [], same) = same
        | checkDims (sd :: sds, pd :: pds, same) =
            if sd <= 0 orelse pd <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "signal and psf extents must be positive")
            else if pd > sd then
              FftError.fail (FftError.ShapeMismatch, ctx,
                "psf extent (" ^ Int.toString pd ^ ") exceeds signal extent ("
                ^ Int.toString sd ^ ")")
            else checkDims (sds, pds, same andalso (sd = pd))
        | checkDims _ = raise Fail "unreachable"
      val exactMatch = checkDims (sigShp, psfShp, true)

      val sigVec = Tensor.toRealVector sigT
      val psfVec = Tensor.toRealVector psfT
      val () = checkFiniteVec (ctx, "signal", sigVec)
      val () = checkFiniteVec (ctx, "psf", psfVec)

      val lastAx = rk - 1
      val lastN = List.nth (sigShp, lastAx)
      val lastHalf = lastN div 2 + 1
      val specShp = replaceAt (sigShp, lastAx, lastHalf)
      val specElems = checkElemLim (ctx, FftError.defaultLimits, prodShapeInf specShp)
      val _ = checkRealBufLim (ctx, IntInf.* (IntInf.fromInt 2, IntInf.fromInt specElems))

      val rPlan = FftPlan.planRfftWithLimits FftError.defaultLimits lastN
      val rScratch = FftPlan.allocRfftScratch rPlan
      val cPlans =
        List.tabulate (rk - 1, fn ax =>
          let
            val len = List.nth (sigShp, ax)
            val pl = FftPlan.planC128WithLimits FftError.defaultLimits len
            val sc = FftPlan.allocScratch pl
          in
            (ax, pl, sc)
          end)

      (* Build circularly aligned PSF in sigShp *)
      val sigElems = Tensor.size sigT
      val psfPadArr = RealArray.array (sigElems, 0.0)
      val sigStr = computeStrides sigShp
      val psfStr = computeStrides psfShp
      val shifts =
        if exactMatch then List.tabulate (rk, fn _ => 0)
        else List.map (fn pd => (pd - 1) div 2) psfShp

      fun placePsf (ax, pOff, dOff) =
        if ax >= rk then
          RealArray.update (psfPadArr, dOff, RealVector.sub (psfVec, pOff))
        else
          let
            val pd = List.nth (psfShp, ax)
            val sd = List.nth (sigShp, ax)
            val sh = List.nth (shifts, ax)
            val ps = Vector.sub (psfStr, ax)
            val ds = Vector.sub (sigStr, ax)
            fun lp i =
              if i >= pd then ()
              else
                let
                  val di = (i - sh) mod sd
                  val di' = if di < 0 then di + sd else di
                in
                  placePsf (ax + 1, pOff + i * ps, dOff + di' * ds);
                  lp (i + 1)
                end
          in
            lp 0
          end
      val () = placePsf (0, 0, 0)
      val psfPadVec = RealArray.vector psfPadArr

      val specY = RealArray.array (2 * specElems, 0.0)
      val specH = RealArray.array (2 * specElems, 0.0)
      val fiberIn = RealArray.array (lastN, 0.0)
      val fiberSpec = RealArray.array (2 * lastHalf, 0.0)
      val specStr = computeStrides specShp
      val specLastStr = Vector.sub (specStr, lastAx)
      val sigLastStr = Vector.sub (sigStr, lastAx)

      fun rfftSlices (srcVec : RealVector.vector, dstSpec : RealArray.array) : unit =
        let
          fun iter (ax, sOff, dOff) =
            if ax >= rk then
              let
                fun cp j =
                  if j >= lastN then ()
                  else (RealArray.update (fiberIn, j, RealVector.sub (srcVec, sOff + j * sigLastStr)); cp (j + 1))
                val () = cp 0
                val () = FftPlan.execRfftInto (rPlan, rScratch) {norm = FftPlan.Unnormalized}
                           {src = RealArray.vector fiberIn, dst = fiberSpec}
                fun st j =
                  if j >= lastHalf then ()
                  else
                    let val p = 2 * (dOff + j * specLastStr)
                    in
                      RealArray.update (dstSpec, p, RealArray.sub (fiberSpec, 2 * j));
                      RealArray.update (dstSpec, p + 1, RealArray.sub (fiberSpec, 2 * j + 1));
                      st (j + 1)
                    end
              in st 0 end
            else if ax = lastAx then iter (ax + 1, sOff, dOff)
            else
              let
                val d = List.nth (sigShp, ax)
                val ss = Vector.sub (sigStr, ax)
                val ds = Vector.sub (specStr, ax)
                fun lp i = if i >= d then () else (iter (ax + 1, sOff + i * ss, dOff + i * ds); lp (i + 1))
              in lp 0 end
        in
          iter (0, 0, 0)
        end

      val () = rfftSlices (sigVec, specY)
      val () = rfftSlices (psfPadVec, specH)
      val () =
        List.app (fn (ax, pl, sc) => (
          execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specY);
          execC128AxisInPlace (pl, sc, true, FftPlan.Unnormalized, specShp, ax, specH)
        )) cPlans

      (* Wiener / Tikhonov spectral filter: Y * conj(H) / (|H|^2 + regParam) *)
      fun applyFilter i =
        if i >= specElems then ()
        else
          let
            val p = 2 * i
            val yr = RealArray.sub (specY, p)
            val yi = RealArray.sub (specY, p + 1)
            val hr = RealArray.sub (specH, p)
            val hi = RealArray.sub (specH, p + 1)
            val hMagSq = hr * hr + hi * hi
            val denom = hMagSq + regParam
          in
            if Real.== (denom, 0.0) then (
              RealArray.update (specY, p, 0.0);
              RealArray.update (specY, p + 1, 0.0)
            ) else (
              RealArray.update (specY, p, (yr * hr + yi * hi) / denom);
              RealArray.update (specY, p + 1, (yi * hr - yr * hi) / denom)
            );
            applyFilter (i + 1)
          end
      val () = applyFilter 0

      val () =
        List.app (fn (ax, pl, sc) =>
          execC128AxisInPlace (pl, sc, false, FftPlan.Backward, specShp, ax, specY))
          (List.rev cPlans)

      val outArr = RealArray.array (sigElems, 0.0)
      val fiberOut = RealArray.array (lastN, 0.0)
      fun irfftSlices (ax, sOff, dOff) =
        if ax >= rk then
          let
            fun g j =
              if j >= lastHalf then ()
              else
                let val p = 2 * (sOff + j * specLastStr)
                in
                  RealArray.update (fiberSpec, 2 * j, RealArray.sub (specY, p));
                  RealArray.update (fiberSpec, 2 * j + 1, RealArray.sub (specY, p + 1));
                  g (j + 1)
                end
            val () = g 0
            val () = FftPlan.execIrfftInto (rPlan, rScratch) {norm = FftPlan.Backward}
                       {src = RealArray.vector fiberSpec, dst = fiberOut}
            fun cp j =
              if j >= lastN then ()
              else (RealArray.update (outArr, dOff + j * sigLastStr, RealArray.sub (fiberOut, j)); cp (j + 1))
          in cp 0 end
        else if ax = lastAx then irfftSlices (ax + 1, sOff, dOff)
        else
          let
            val d = List.nth (sigShp, ax)
            val ss = Vector.sub (specStr, ax)
            val ds = Vector.sub (sigStr, ax)
            fun lp i = if i >= d then () else (irfftSlices (ax + 1, sOff + i * ss, dOff + i * ds); lp (i + 1))
          in lp 0 end
      val () = irfftSlices (0, 0, 0)
    in
      Tensor.fromRealVector (sigShp, RealArray.vector outArr)
    end

  fun wienerDeconvolve {signal, psf, nsr} =
    if Tensor.rank signal <> 1 orelse Tensor.rank psf <> 1 then
      FftError.fail (FftError.InvalidShape, "FftConv.wienerDeconvolve",
        "wienerDeconvolve requires 1-D tensors, got ranks "
        ^ Int.toString (Tensor.rank signal) ^ " and " ^ Int.toString (Tensor.rank psf))
    else deconvCore ("FftConv.wienerDeconvolve", nsr, "nsr", signal, psf)

  fun wienerDeconvolve2d {image, psf, nsr} =
    if Tensor.rank image <> 2 orelse Tensor.rank psf <> 2 then
      FftError.fail (FftError.InvalidShape, "FftConv.wienerDeconvolve2d",
        "wienerDeconvolve2d requires 2-D tensors, got ranks "
        ^ Int.toString (Tensor.rank image) ^ " and " ^ Int.toString (Tensor.rank psf))
    else deconvCore ("FftConv.wienerDeconvolve2d", nsr, "nsr", image, psf)

  fun tikhonovDeconvolve {signal, psf, lambda} =
    deconvCore ("FftConv.tikhonovDeconvolve", lambda, "lambda", signal, psf)
end
