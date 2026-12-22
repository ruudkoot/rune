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

  fun makeStrides (shp : int list) : int vector =
    let
      fun go ([], _) = []
        | go (d :: ds, acc) =
            let val rest = go (ds, acc)
                val s = case rest of [] => 1 | r :: _ => r * hd ds
            in ignore acc; s :: rest end
      val rk = List.length shp
      val arr = Array.array (rk, 1)
      fun fill (i, cur) =
        if i < 0 then ()
        else (Array.update (arr, i, cur); fill (i - 1, cur * List.nth (shp, i)))
      val () = fill (rk - 1, 1)
      val _ = go
    in
      Array.vector arr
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
                  val hiIdx = Int.min (len - 1, Int.max (0, Real.floor (pFrac * Real.fromInt (len - 1))))
                  val loIdx = Int.min (len - 1, Int.max (0, Real.floor ((1.0 - pFrac) * Real.fromInt (len - 1))))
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
          val hist = Array.array (numBins, 0.0)
          val binWidth = maxAbs / Real.fromInt numBins
          val () =
            List.app (fn v =>
              let
                val b = Int.min (numBins - 1, Int.max (0, Real.floor (Real.abs v / binWidth)))
              in
                Array.update (hist, b, Array.sub (hist, b) + 1.0)
              end) xs
          val startBin = Int.min (numBins, targetBins)
          val bestThresh = ref maxAbs
          val bestKl = ref Real.posInf
          val qDist = RealArray.array (targetBins, 0.0)

          fun evalThreshold i =
            if i > numBins then ()
            else
              let
                (* Reference P: bins 0..i-2 plus tail sum of bins i-1..numBins-1 *)
                fun sumTail (k, acc) =
                  if k >= numBins then acc else sumTail (k + 1, acc + Array.sub (hist, k))
                val tail = sumTail (i - 1, 0.0)
                val step = Real.fromInt i / Real.fromInt targetBins
                fun clearQ k =
                  if k >= targetBins then ()
                  else (RealArray.update (qDist, k, 0.0); clearQ (k + 1))
                val () = clearQ 0

                fun fillQ b =
                  if b >= i then ()
                  else
                    let
                      val qb = Int.min (targetBins - 1, Real.floor (Real.fromInt b / step))
                      val c = Array.sub (hist, b)
                    in
                      RealArray.update (qDist, qb, RealArray.sub (qDist, qb) + c);
                      fillQ (b + 1)
                    end
                val () = fillQ 0

                (* Count non-zero source bins mapping into each quantized bucket *)
                fun klSum (b, pTot, qTot, acc) =
                  if b >= i then (pTot, qTot, acc)
                  else
                    let
                      val pv = if b = i - 1 then tail else Array.sub (hist, b)
                      val qb = Int.min (targetBins - 1, Real.floor (Real.fromInt b / step))
                      val qBucketSum = RealArray.sub (qDist, qb)
                      val bStart = Real.ceil (Real.fromInt qb * step)
                      val bEnd = Int.min (i, Real.ceil (Real.fromInt (qb + 1) * step))
                      fun countNz (k, cnt) =
                        if k >= bEnd then cnt
                        else countNz (k + 1, if Array.sub (hist, k) > 0.0 then cnt + 1 else cnt)
                      val nz = Int.max (1, countNz (bStart, 0))
                      val qv = qBucketSum / Real.fromInt nz
                    in
                      if pv > 0.0 andalso qv > 0.0 then
                        klSum (b + 1, pTot + pv, qTot + qv, acc + pv * Math.ln (pv / qv))
                      else
                        klSum (b + 1, pTot + pv, qTot + qv, acc)
                    end
                val (_, _, kl) = klSum (0, 0.0, 0.0, 0.0)
              in
                if kl < !bestKl then
                  (bestKl := kl; bestThresh := (Real.fromInt i + 0.5) * binWidth)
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
      val zpVec = Tensor.toVector (Tensor.contiguous (#zeroPoint qp))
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
            val zp = Int64.toInt (Vector.sub (zpVec, sIdx))
            val q0 = Real.round (RealVector.sub (xv, i) / sc) + zp
            val q = Int.min (qmax, Int.max (qmin, q0))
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
      val (_, _, mapper) = sliceCountAndMapper (opName, #scheme qp, shp)
      val sVec = toF64Vec (#scale qp)
      val zpVec = Tensor.toVector (Tensor.contiguous (#zeroPoint qp))
      val qVec = Tensor.toVector (Tensor.contiguous (#data qt))
      val n = Vector.length qVec
      val outVec =
        RealVector.tabulate (n, fn i =>
          let
            val sIdx = mapper i
            val sc = RealVector.sub (sVec, sIdx)
            val zp = Int64.toInt (Vector.sub (zpVec, sIdx))
            val q = Int64.toInt (Vector.sub (qVec, i))
          in
            Real.fromInt (q - zp) * sc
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
      val zpVec = Tensor.toVector (Tensor.contiguous (#zeroPoint qp))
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
            fun loop i =
              if i >= n then ()
              else
                let
                  val sIdx = mapper i
                  val sc = RealVector.sub (sVec, sIdx)
                  val zp = Int64.toInt (Vector.sub (zpVec, sIdx))
                  val v = RealVector.sub (xv, i)
                  val xMin = Real.fromInt (qmin - zp) * sc
                  val xMax = Real.fromInt (qmax - zp) * sc
                  val q0 = Real.round (v / sc) + zp
                  val q = Int.min (qmax, Int.max (qmin, q0))
                  val y = Real.fromInt (q - zp) * sc
                in
                  RealArray.update (yArr, i, y);
                  Array.update (maskArr, i, v >= xMin andalso v <= xMax);
                  loop (i + 1)
                end
            val () = loop 0
            val yT = Tensor.cast dt (Tensor.fromRealVector (shp, RealArray.vector yArr))
            fun pullback gY =
              let
                val gv = toF64Vec gY
                val gxVec =
                  RealVector.tabulate (n, fn i =>
                    if Array.sub (maskArr, i) then RealVector.sub (gv, i) else 0.0)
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
      val dt = Tensor.dtype x
      val wDequant = dequantize dt qweight
      val y = Blas.matmul (x, Tensor.transpose2d wDequant)
    in
      case bias of
        NONE => y
      | SOME b => Tensor.add (y, b)
    end
end
