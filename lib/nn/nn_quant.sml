(* Post-training quantization (`PTQ` with MinMax, Percentile, and Entropy/KL
   calibration) and Quantization-Aware Training (`QAT` Straight-Through Estimator).

   Implements: NN_QUANT *)
structure NnQuant :> NN_QUANT =
struct
  structure A = Autograd
  structure D = TensorDtype

  datatype qdtype = QInt8 | QUInt8 | QInt4

  datatype qscheme =
      PerTensor
    | PerChannel of int
    | PerGroup of {axis : int, groupSize : int}

  type qparams = {
    qdtype : qdtype,
    symmetric : bool,
    scheme : qscheme,
    scale : Tensor.f64,
    zeroPoint : Tensor.i64
  }

  type qtensor = {
    data : Tensor.i64,
    params : qparams,
    shape : int list
  }

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkFloatTensor (opName : string, x : 'a Tensor.t) : unit =
    if D.isFloat (Tensor.dtypeId x) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (Tensor.dtype x))

  fun toF64Vec (x : 'a Tensor.t) : RealVector.vector =
    Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 x))

  fun qBounds (qdt : qdtype, sym : bool) : int * int * real =
    case (qdt, sym) of
      (QInt8, true) => (~127, 127, 127.0)
    | (QInt8, false) => (~128, 127, 255.0)
    | (QUInt8, true) => (0, 255, 127.0)
    | (QUInt8, false) => (0, 255, 255.0)
    | (QInt4, true) => (~7, 7, 7.0)
    | (QInt4, false) => (~8, 7, 15.0)

  fun checkAllFinite (opName : string, xv : RealVector.vector) : unit =
    RealVector.app (fn v =>
      if Real.isFinite v then ()
      else NnError.numericalError (opName, "calibration input contains non-finite value")) xv

  fun toCheckedZp (opName : string, zp64 : Int64.int) : int =
    Int64.toInt zp64
    handle Overflow => NnError.argError (opName, "zeroPoint overflows int")

  fun safeQuantizeScalar (v : real, sc : real, zp : int, qmin : int, qmax : int) : int =
    if Real.isNan v then Int.min (qmax, Int.max (qmin, zp))
    else
      let
        val lo = Real.fromInt qmin - Real.fromInt zp
        val hi = Real.fromInt qmax - Real.fromInt zp
        val r = v / sc
      in
        if r <= lo then qmin
        else if r >= hi then qmax
        else if zp >= ~1000000 andalso zp <= 1000000 then
          Int.min (qmax, Int.max (qmin, Real.round r + zp))
        else
          Int.min (qmax, Int.max (qmin, Real.round (r + Real.fromInt zp)))
      end

  fun sliceCountAndMapper (opName : string, scheme : qscheme, shp : int list)
    : int * int list * (int -> int) =
    let
      val rk = List.length shp
      val total = List.foldl (op * ) 1 shp
    in
      case scheme of
        PerTensor => (1, [1], fn _ => 0)
      | PerChannel ax =>
          let
            val axNorm = if ax < 0 then rk + ax else ax
            val () =
              if rk = 0 orelse axNorm < 0 orelse axNorm >= rk then
                NnError.argError (opName, "PerChannel axis out of range")
              else ()
            val c = List.nth (shp, axNorm)
            val tailProd = List.foldl (op * ) 1 (List.drop (shp, axNorm + 1))
          in
            if c = 0 then NnError.shapeError (opName, "empty channel dimension")
            else
              (c, [c], fn flatIdx => (flatIdx div tailProd) mod c)
          end
      | PerGroup {axis, groupSize} =>
          let
            val axNorm = if axis < 0 then rk + axis else axis
            val () =
              if rk = 0 orelse axNorm < 0 orelse axNorm >= rk then
                NnError.argError (opName, "PerGroup axis out of range")
              else if groupSize <= 0 then
                NnError.argError (opName, "groupSize must be positive")
              else ()
            val c = List.nth (shp, axNorm)
            val () =
              if c = 0 orelse c mod groupSize <> 0 then
                NnError.shapeError (opName, "axis dimension must be positive and divisible by groupSize")
              else ()
            val numGroups = c div groupSize
            val prefixProd = List.foldl (op * ) 1 (List.take (shp, axNorm))
            val tailProd = List.foldl (op * ) 1 (List.drop (shp, axNorm + 1))
            val _ = total
          in
            (prefixProd * numGroups * tailProd,
             List.take (shp, axNorm) @ [numGroups] @ List.drop (shp, axNorm + 1),
             fn flatIdx =>
               let
                 val tIdx = flatIdx mod tailProd
                 val tmp = flatIdx div tailProd
                 val cIdx = tmp mod c
                 val pIdx = tmp div c
                 val gIdx = cIdx div groupSize
               in
                 (pIdx * numGroups + gIdx) * tailProd + tIdx
               end)
          end
    end

  fun bucketValues (nSlices : int, mapper : int -> int, xv : RealVector.vector)
    : real list vector =
    let
      val n = RealVector.length xv
      val arr = Array.array (nSlices, [])
      fun loop i =
        if i >= n then ()
        else
          let
            val sIdx = mapper i
            val v = RealVector.sub (xv, i)
          in
            Array.update (arr, sIdx, v :: Array.sub (arr, sIdx));
            loop (i + 1)
          end
      val () = loop 0
    in
      Array.vector arr
    end

  fun rangeToQParams (qdt : qdtype, sym : bool, minV : real, maxV : real) : real * int =
    let
      val (qmin, qmax, qmaxSym) = qBounds (qdt, sym)
    in
      if sym then
        let
          val m = Real.max (1.0e~12, Real.max (Real.abs minV, Real.abs maxV))
          val s = m / qmaxSym
          val zp = case qdt of QUInt8 => 128 | _ => 0
        in
          (s, zp)
        end
      else
        let
          val lo = Real.min (0.0, minV)
          val hi = Real.max (0.0, maxV)
          val span = Real.max (1.0e~12, hi - lo)
          val s = span / Real.fromInt (qmax - qmin)
          val zp0 = Real.round (Real.fromInt qmin - lo / s)
          val zp = Int.min (qmax, Int.max (qmin, zp0))
        in
          (s, zp)
        end
    end

  fun makeQParams (qdt : qdtype, sym : bool, scheme : qscheme, pShp : int list,
                   pairs : (real * int) list) : qparams =
    let
      val scales = Tensor.fromList D.f64 (pShp, List.map #1 pairs)
      val zps = Tensor.fromList D.i64 (pShp, List.map (Int64.fromInt o #2) pairs)
    in
      {qdtype = qdt, symmetric = sym, scheme = scheme, scale = scales, zeroPoint = zps}
    end

  fun calibrateMinMax {qdtype, symmetric, scheme} (x : 'a Tensor.t) : qparams =
    let
      val opName = "NnQuant.calibrateMinMax"
      val () = checkFloatTensor (opName, x)
      val shp = Tensor.shape x
      val (nSlices, pShp, mapper) = sliceCountAndMapper (opName, scheme, shp)
      val xv = toF64Vec x
      val () = checkAllFinite (opName, xv)
      val n = RealVector.length xv
    in
      if n = 0 then
        makeQParams (qdtype, symmetric, scheme, pShp,
          List.tabulate (nSlices, fn _ => rangeToQParams (qdtype, symmetric, 0.0, 0.0)))
      else
        let
          val mins = RealArray.array (nSlices, Real.posInf)
          val maxs = RealArray.array (nSlices, Real.negInf)
          fun loop i =
            if i >= n then ()
            else
              let
                val s = mapper i
                val v = RealVector.sub (xv, i)
              in
                if v < RealArray.sub (mins, s) then RealArray.update (mins, s, v) else ();
                if v > RealArray.sub (maxs, s) then RealArray.update (maxs, s, v) else ();
                loop (i + 1)
              end
          val () = loop 0
          val pairs =
            List.tabulate (nSlices, fn s =>
              let
                val lo = RealArray.sub (mins, s)
                val hi = RealArray.sub (maxs, s)
              in
                if lo > hi then rangeToQParams (qdtype, symmetric, 0.0, 0.0)
                else rangeToQParams (qdtype, symmetric, lo, hi)
              end)
        in
          makeQParams (qdtype, symmetric, scheme, pShp, pairs)
        end
    end

  fun calibratePercentile {qdtype, symmetric, scheme, percentile} (x : 'a Tensor.t) : qparams =
    let
      val opName = "NnQuant.calibratePercentile"
      val () = checkFloatTensor (opName, x)
      val () =
        if not (Real.isFinite percentile) orelse percentile <= 0.0 orelse percentile > 100.0 then
          NnError.argError (opName, "percentile must be in (0.0, 100.0]")
        else ()
      val shp = Tensor.shape x
      val (nSlices, pShp, mapper) = sliceCountAndMapper (opName, scheme, shp)
      val xv = toF64Vec x
      val () = checkAllFinite (opName, xv)
      val buckets = bucketValues (nSlices, mapper, xv)
      val pFrac = percentile / 100.0
      val pairs =
        List.tabulate (nSlices, fn s =>
          case Vector.sub (buckets, s) of
            [] => rangeToQParams (qdtype, symmetric, 0.0, 0.0)
          | xs =>
              if symmetric then
                let
                  val absArr = Array.fromList (List.map Real.abs xs)
                  val () = ArraySort.sort Real.compare absArr
                  val len = Array.length absArr
                  val idx = Int.min (len - 1, Int.max (0, Real.floor (pFrac * Real.fromInt (len - 1))))
                  val mx = Array.sub (absArr, idx)
                in
                  rangeToQParams (qdtype, true, ~mx, mx)
                end
              else
                let
                  val arr = Array.fromList xs
                  val () = ArraySort.sort Real.compare arr
                  val len = Array.length arr
                  val i1 = Int.min (len - 1, Int.max (0, Real.floor (pFrac * Real.fromInt (len - 1))))
                  val i2 = Int.min (len - 1, Int.max (0, Real.floor ((1.0 - pFrac) * Real.fromInt (len - 1))))
                  val loIdx = Int.min (i1, i2)
                  val hiIdx = Int.max (i1, i2)
                in
                  rangeToQParams (qdtype, false, Array.sub (arr, loIdx), Array.sub (arr, hiIdx))
                end)
    in
      makeQParams (qdtype, symmetric, scheme, pShp, pairs)
    end

  fun entropyOptimalThreshold (xs : real list, numBins : int, targetBins : int) : real =
    let
      val maxAbs = List.foldl (fn (v, acc) => Real.max (acc, Real.abs v)) 0.0 xs
    in
      if maxAbs <= 1.0e~12 then 1.0e~12
      else
        let
          val hist = RealArray.array (numBins, 0.0)
          val binWidth = maxAbs / Real.fromInt numBins
          val () =
            List.app (fn v =>
              let
                val b = Int.min (numBins - 1, Int.max (0, Real.floor (Real.abs v / binWidth)))
              in
                RealArray.update (hist, b, RealArray.sub (hist, b) + 1.0)
              end) xs
          val suffix = RealArray.array (numBins + 1, 0.0)
          fun buildSuffix k =
            if k < 0 then ()
            else
              (RealArray.update (suffix, k, RealArray.sub (suffix, k + 1) + RealArray.sub (hist, k));
               buildSuffix (k - 1))
          val () = buildSuffix (numBins - 1)

          val startBin = Int.min (numBins, targetBins)
          val bestThresh = ref maxAbs
          val bestKl = ref Real.posInf
          val qDist = RealArray.array (targetBins, 0.0)
          val nzCount = Array.array (targetBins, 0)

          fun evalThreshold i =
            if i > numBins then ()
            else
              let
                val tail = RealArray.sub (suffix, i - 1)
                val step = Real.fromInt i / Real.fromInt targetBins
                fun clearQ k =
                  if k >= targetBins then ()
                  else
                    (RealArray.update (qDist, k, 0.0);
                     Array.update (nzCount, k, 0);
                     clearQ (k + 1))
                val () = clearQ 0

                fun fillQ b =
                  if b >= i then ()
                  else
                    let
                      val qb = Int.min (targetBins - 1, Real.floor (Real.fromInt b / step))
                      val c = RealArray.sub (hist, b)
                      val pv = if b = i - 1 then tail else c
                    in
                      RealArray.update (qDist, qb, RealArray.sub (qDist, qb) + c);
                      if pv > 0.0 then Array.update (nzCount, qb, Array.sub (nzCount, qb) + 1)
                      else ();
                      fillQ (b + 1)
                    end
                val () = fillQ 0

                fun klSum (b, pTot, qTot, acc, zeroQ) =
                  if b >= i then (pTot, qTot, acc, zeroQ)
                  else
                    let
                      val pv = if b = i - 1 then tail else RealArray.sub (hist, b)
                    in
                      if pv <= 0.0 then
                        klSum (b + 1, pTot, qTot, acc, zeroQ)
                      else
                        let
                          val qb = Int.min (targetBins - 1, Real.floor (Real.fromInt b / step))
                          val nz = Array.sub (nzCount, qb)
                          val qv =
                            if nz > 0 then RealArray.sub (qDist, qb) / Real.fromInt nz
                            else 0.0
                        in
                          if qv <= 0.0 then
                            klSum (b + 1, pTot + pv, qTot, acc, true)
                          else
                            klSum (b + 1, pTot + pv, qTot + qv,
                                   acc + pv * Math.ln (pv / qv), zeroQ)
                        end
                    end
                val (pTot, qTot, rawAcc, zeroQ) = klSum (0, 0.0, 0.0, 0.0, false)
                val kl =
                  if zeroQ orelse pTot <= 0.0 orelse qTot <= 0.0 then Real.posInf
                  else Real.max (0.0, rawAcc / pTot + Math.ln (qTot / pTot))
              in
                if kl < !bestKl then
                  (bestKl := kl; bestThresh := Real.min (maxAbs, Real.fromInt i * binWidth))
                else ();
                evalThreshold (i + 1)
              end
          val () = evalThreshold startBin
        in
          !bestThresh
        end
    end

  fun calibrateEntropy {qdtype, symmetric, scheme, numBins} (x : 'a Tensor.t) : qparams =
    let
      val opName = "NnQuant.calibrateEntropy"
      val () = checkFloatTensor (opName, x)
      val () =
        if numBins < 16 then NnError.argError (opName, "numBins must be >= 16")
        else ()
      val shp = Tensor.shape x
      val (nSlices, pShp, mapper) = sliceCountAndMapper (opName, scheme, shp)
      val xv = toF64Vec x
      val () = checkAllFinite (opName, xv)
      val buckets = bucketValues (nSlices, mapper, xv)
      val targetBins = case qdtype of QInt4 => 8 | _ => 128
      val pairs =
        List.tabulate (nSlices, fn s =>
          case Vector.sub (buckets, s) of
            [] => rangeToQParams (qdtype, symmetric, 0.0, 0.0)
          | xs =>
              let
                val th = entropyOptimalThreshold (xs, numBins, targetBins)
                val minV = List.foldl Real.min (hd xs) xs
                val maxV = List.foldl Real.max (hd xs) xs
              in
                if symmetric then rangeToQParams (qdtype, true, ~th, th)
                else rangeToQParams (qdtype, false, Real.max (minV, ~th), Real.min (maxV, th))
              end)
    in
      makeQParams (qdtype, symmetric, scheme, pShp, pairs)
    end

  fun quantize (qp : qparams) (x : 'a Tensor.t) : qtensor =
    let
      val opName = "NnQuant.quantize"
      val () = checkFloatTensor (opName, x)
      val shp = Tensor.shape x
      val (nSlices, pShp, mapper) = sliceCountAndMapper (opName, #scheme qp, shp)
      val () =
        if Tensor.shape (#scale qp) = pShp andalso Tensor.shape (#zeroPoint qp) = pShp then ()
        else NnError.shapeError (opName, "qparams scale/zeroPoint shape mismatch with tensor")
      val (qmin, qmax, _) = qBounds (#qdtype qp, #symmetric qp)
      val sVec = toF64Vec (#scale qp)
      val () =
        RealVector.app
          (fn sc =>
            if Real.isFinite sc andalso sc > 0.0 then ()
            else NnError.argError (opName, "quantization scale must be finite and > 0.0"))
          sVec
      val zpVec =
        Vector.map (fn z => toCheckedZp (opName, z))
          (Tensor.toVector (Tensor.contiguous (#zeroPoint qp)))
      val () =
        if RealVector.length sVec <> nSlices then
          NnError.shapeError (opName, "qparams slice count mismatch")
        else ()
      val xv = toF64Vec x
      val n = RealVector.length xv
      val qVec =
        Vector.tabulate (n, fn i =>
          let
            val sIdx = mapper i
            val sc = RealVector.sub (sVec, sIdx)
            val zp = Vector.sub (zpVec, sIdx)
            val q = safeQuantizeScalar (RealVector.sub (xv, i), sc, zp, qmin, qmax)
          in
            Int64.fromInt q
          end)
    in
      {data = Tensor.fromVector D.i64 (shp, qVec), params = qp, shape = shp}
    end

  fun dequantize (dt : 'a D.dtype) (qt : qtensor) : 'a Tensor.t =
    let
      val opName = "NnQuant.dequantize"
      val () =
        if D.isFloat (D.id dt) then ()
        else NnError.dtypeError (opName, "target dtype must be floating-point")
      val qp = #params qt
      val shp = #shape qt
      val () =
        if Tensor.shape (#data qt) = shp then ()
        else NnError.shapeError (opName, "qtensor data shape does not match logical shape")
      val (_, pShp, mapper) = sliceCountAndMapper (opName, #scheme qp, shp)
      val () =
        if Tensor.shape (#scale qp) = pShp andalso Tensor.shape (#zeroPoint qp) = pShp then ()
        else NnError.shapeError (opName, "qparams scale/zeroPoint shape mismatch with qtensor")
      val sVec = toF64Vec (#scale qp)
      val () =
        RealVector.app
          (fn sc =>
            if Real.isFinite sc andalso sc > 0.0 then ()
            else NnError.argError (opName, "quantization scale must be finite and > 0.0"))
          sVec
      val zpVec = Tensor.toVector (Tensor.contiguous (#zeroPoint qp))
      val qVec = Tensor.toVector (Tensor.contiguous (#data qt))
      val n = Vector.length qVec
      val outVec =
        RealVector.tabulate (n, fn i =>
          let
            val sIdx = mapper i
            val sc = RealVector.sub (sVec, sIdx)
            val zp = Int64.toLarge (Vector.sub (zpVec, sIdx))
            val q = Int64.toLarge (Vector.sub (qVec, i))
          in
            Real.fromLargeInt (IntInf.- (q, zp)) * sc
          end)
    in
      Tensor.cast dt (Tensor.fromRealVector (shp, outVec))
    end

  fun fakeQuantize (qp : qparams) (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnQuant.fakeQuantize"
      val () =
        if D.isFloat (D.id (A.dtype x)) then ()
        else NnError.dtypeError (opName, "expected float tensor")
      val shp = A.shape x
      val (nSlices, pShp, mapper) = sliceCountAndMapper (opName, #scheme qp, shp)
      val () =
        if Tensor.shape (#scale qp) = pShp andalso Tensor.shape (#zeroPoint qp) = pShp then ()
        else NnError.shapeError (opName, "qparams shape mismatch")
      val (qmin, qmax, _) = qBounds (#qdtype qp, #symmetric qp)
      val sVec = toF64Vec (#scale qp)
      val () =
        RealVector.app
          (fn sc =>
            if Real.isFinite sc andalso sc > 0.0 then ()
            else NnError.argError (opName, "quantization scale must be finite and > 0.0"))
          sVec
      val zpVec =
        Vector.map (fn z => toCheckedZp (opName, z))
          (Tensor.toVector (Tensor.contiguous (#zeroPoint qp)))
      val _ = nSlices
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val xv = toF64Vec px
            val n = RealVector.length xv
            val yArr = RealArray.array (n, 0.0)
            val maskArr = Array.array (n, true)
            val nanArr = Array.array (n, false)
            fun loop i =
              if i >= n then ()
              else
                let
                  val sIdx = mapper i
                  val sc = RealVector.sub (sVec, sIdx)
                  val zp = Vector.sub (zpVec, sIdx)
                  val v = RealVector.sub (xv, i)
                in
                  if Real.isNan v then
                    (RealArray.update (yArr, i, v);
                     Array.update (maskArr, i, false);
                     Array.update (nanArr, i, true))
                  else
                    let
                      val xMin = (Real.fromInt qmin - Real.fromInt zp) * sc
                      val xMax = (Real.fromInt qmax - Real.fromInt zp) * sc
                      val q = safeQuantizeScalar (v, sc, zp, qmin, qmax)
                      val y = (Real.fromInt q - Real.fromInt zp) * sc
                    in
                      RealArray.update (yArr, i, y);
                      Array.update (maskArr, i, v >= xMin andalso v <= xMax)
                    end;
                  loop (i + 1)
                end
            val () = loop 0
            val yT = Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector yArr))
            fun pullback gY =
              let
                val gv = toF64Vec gY
                val gxVec =
                  RealVector.tabulate (n, fn i =>
                    if Array.sub (nanArr, i) then 0.0 / 0.0
                    else if Array.sub (maskArr, i) then RealVector.sub (gv, i)
                    else 0.0)
              in
                [Tensor.cast dt (Tensor.fromRealVector (shp, gxVec))]
              end
          in
            (yT, pullback)
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun quantizeLinearLayer {qdtype, symmetric, perChannel} (pt : 'a ParamTree.t)
    : {qweight : qtensor, bias : 'a Tensor.t option} =
    let
      val opName = "NnQuant.quantizeLinearLayer"
      val w = ParamTree.lookup (pt, "weight")
      val () =
        case Tensor.shape w of
          [_, _] => ()
        | _ => NnError.shapeError (opName, "weight must be 2-D [outFeatures, inFeatures]")
      val scheme = if perChannel then PerChannel 0 else PerTensor
      val qp = calibrateMinMax {qdtype = qdtype, symmetric = symmetric, scheme = scheme} w
      val qw = quantize qp w
      val bOpt = ParamTree.find (pt, "bias")
    in
      {qweight = qw, bias = bOpt}
    end

  fun linearQuantizedForward {qweight : qtensor, bias : 'a Tensor.t option}
      (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnQuant.linearQuantizedForward"
      val () = checkFloatTensor (opName, x)
      val () =
        case #shape qweight of
          [_, _] => ()
        | _ => NnError.shapeError (opName, "qweight must be 2-D [outFeatures, inFeatures]")
      val dt = Tensor.dtype x
      val wDequant = dequantize dt qweight
    in
      NnOps.linear {weight = wDequant, bias = bias} x
    end
end
