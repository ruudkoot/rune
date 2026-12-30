(* Pure tensor-level neural network forward kernels dispatched through
   `NnBackend`, shared by `NnLayer`, `OnnxRuntime`, `LlmRuntime`, and `SpeechWhisper`.

   Implements: NN_OPS *)
structure NnOps :> NN_OPS =
struct
  structure D = TensorDtype

  val invSqrt2 = 0.70710678118654752440
  val sqrt2OverPi = 0.79788456080286535588
  val geluCoeff = 0.044715

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkFloat (opName : string, x : 'a Tensor.t) : unit =
    if D.isFloat (D.id (Tensor.dtype x)) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (Tensor.dtype x))

  fun checkFloatDtype (opName : string, dt : 'a D.dtype) : unit =
    if D.isFloat (D.id dt) then ()
    else NnError.dtypeError (opName, "expected float dtype, got " ^ D.name dt)

  fun checkSameDtype (opName : string, a : 'a Tensor.t, b : 'b Tensor.t) : unit =
    if D.id (Tensor.dtype a) = D.id (Tensor.dtype b) then ()
    else NnError.dtypeError (opName,
           "dtype mismatch (" ^ D.name (Tensor.dtype a) ^ " vs " ^ D.name (Tensor.dtype b) ^ ")")

  fun checkEps (opName : string, eps : real) : unit =
    if Real.isFinite eps andalso eps > 0.0 then ()
    else NnError.argError (opName, "eps must be finite and positive")

  fun toF64Vec (x : 'a Tensor.t) : RealVector.vector =
    Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 x))

  fun fromF64Vec (dt : 'a D.dtype, shp : int list, v : RealVector.vector) : 'a Tensor.t =
    Tensor.cast dt (Tensor.fromRealVector (shp, v))

  fun mapRealUnary (f : real -> real) (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype x
      val shp = Tensor.shape x
      val v = toF64Vec x
      val n = RealVector.length v
      val out = RealVector.tabulate (n, fn i => f (RealVector.sub (v, i)))
    in
      fromF64Vec (dt, shp, out)
    end

  fun sigmoidReal (v : real) : real =
    if v >= 0.0 then 1.0 / (1.0 + Math.exp (~v))
    else
      let val ex = Math.exp v
      in ex / (1.0 + ex) end

  (* ---- Activations ---- *)

  fun relu (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkFloat ("NnOps.relu", x)
    in
      Tensor.maximum (x, Tensor.zerosLike x)
    end

  fun gelu {approximate : bool} (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkFloat ("NnOps.gelu", x)
      fun exactF v =
        if Real.isNan v then v
        else if Real.== (v, Real.negInf) then 0.0
        else if Real.== (v, Real.posInf) then Real.posInf
        else 0.5 * v * Special.erfc (~v * invSqrt2)
      fun tanhF v =
        if Real.isNan v then v
        else if v > 20.0 then v
        else if v < ~20.0 then 0.0
        else
          let val u = sqrt2OverPi * (v + geluCoeff * v * v * v)
          in 0.5 * v * (1.0 + Math.tanh u) end
    in
      mapRealUnary (if approximate then tanhF else exactF) x
    end

  fun sigmoid (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkFloat ("NnOps.sigmoid", x)
    in
      mapRealUnary sigmoidReal x
    end

  fun silu (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkFloat ("NnOps.silu", x)
    in
      mapRealUnary (fn v =>
        if Real.isNan v then v
        else if Real.== (v, Real.negInf) then 0.0
        else v * sigmoidReal v) x
    end

  fun softmax {axis : int} (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.softmax"
      val () = checkFloat (opName, x)
      val rk = Tensor.rank x
      val () =
        if rk = 0 then
          NnError.argError (opName, "softmax requires rank >= 1")
        else ()
      val ax = if axis < 0 then rk + axis else axis
      val () =
        if ax < 0 orelse ax >= rk then
          NnError.argError (opName,
            "axis " ^ Int.toString axis ^ " out of bounds for rank " ^ Int.toString rk)
        else ()
    in
      Tensor.softmax {axis = ax} x
      handle TensorError.TensorError {message, ...} => NnError.argError (opName, message)
    end

  (* ---- Linear, Embedding, and Convolutions ---- *)

  fun linear {weight : 'a Tensor.t, bias : 'a Tensor.t option} (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.linear"
      val () = checkFloat (opName, x)
      val () = checkSameDtype (opName, x, weight)
      val dt = Tensor.dtype x
      val xShp = Tensor.shape x
      val xRk = List.length xShp
      val () =
        if xRk < 1 then
          NnError.shapeError (opName, "expected input rank >= 1, got scalar")
        else ()
      val (outF, inF) =
        case Tensor.shape weight of
          [oF, iF] => (oF, iF)
        | _ => NnError.shapeError (opName, "weight must be 2-D [outFeatures, inFeatures]")
      val xInF = List.nth (xShp, xRk - 1)
      val () =
        if xInF <> inF then
          NnError.shapeError (opName,
            "expected trailing dimension " ^ Int.toString inF ^ ", got " ^ Int.toString xInF)
        else ()
      val () =
        case bias of
          NONE => ()
        | SOME b =>
            let
              val () = checkSameDtype (opName, x, b)
            in
              if Tensor.shape b = [outF] then ()
              else NnError.shapeError (opName,
                     "bias must have shape [" ^ Int.toString outF ^ "]")
            end
      val batchDims = List.take (xShp, xRk - 1)
      val batchSz = List.foldl (op * ) 1 batchDims
      val outShp = batchDims @ [outF]
    in
      if batchSz = 0 orelse outF = 0 orelse inF = 0 then
        let
          val z = Tensor.zeros dt outShp
        in
          case bias of
            NONE => z
          | SOME b => Tensor.add (z, b)
        end
      else
        let
          val x2d =
            if xRk = 2 then x
            else Tensor.reshape (Tensor.contiguous x, [batchSz, inF])
          val y2d =
            Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.Trans,
              alpha = scalarOf (dt, 1.0),
              a = x2d,
              b = weight,
              beta = scalarOf (dt, 0.0),
              c = NONE
            }
          val y = if xRk = 2 then y2d else Tensor.reshape (y2d, outShp)
        in
          case bias of
            NONE => y
          | SOME b => Tensor.add (y, b)
        end
    end

  fun normalizePadIdx (opName : string, numEmb : int, padOpt : int option) : int option =
    case padOpt of
      NONE => NONE
    | SOME p =>
        let
          val pNorm = if p < 0 then numEmb + p else p
        in
          if pNorm < 0 orelse pNorm >= numEmb then
            NnError.argError (opName,
              "paddingIdx out of range [0, " ^ Int.toString numEmb ^ ")")
          else SOME pNorm
        end

  fun embedding {paddingIdx : int option}
      (weight : 'a Tensor.t, indices : Tensor.i64) : 'a Tensor.t =
    let
      val opName = "NnOps.embedding"
      val (numEmb, embDim) =
        case Tensor.shape weight of
          [n, d] => (n, d)
        | _ => NnError.shapeError (opName, "embedding weight must be 2-D [numEmbeddings, embeddingDim]")
      val padNormOpt = normalizePadIdx (opName, numEmb, paddingIdx)
      val idxShp = Tensor.shape indices
      val nIdx = Tensor.size indices
      val outShp = idxShp @ [embDim]
    in
      if nIdx = 0 then
        Tensor.zeros (Tensor.dtype weight) outShp
      else
        let
          val idxVec64 = Tensor.toVector (Tensor.contiguous indices)
          val intVec =
            Vector.tabulate (nIdx, fn i =>
              let
                val v =
                  Int64.toInt (Vector.sub (idxVec64, i))
                  handle Overflow => NnError.argError (opName, "embedding index overflow")
              in
                if v < 0 orelse v >= numEmb then
                  NnError.argError (opName,
                    "embedding index " ^ Int.toString v ^ " out of bounds [0, "
                    ^ Int.toString numEmb ^ ")")
                else v
              end)
          val gathered = Tensor.indexSelect {axis = 0} (weight, intVec)
          val reshaped = Tensor.reshape (gathered, outShp)
        in
          case padNormOpt of
            NONE => reshaped
          | SOME pidx =>
              let
                val padScal = Tensor.scalar D.i64 (Int64.fromInt pidx)
                val notPad = Tensor.ne (Tensor.unsqueeze (indices, Tensor.rank indices), padScal)
                val notPadMask = Tensor.broadcastTo (notPad, outShp)
              in
                Tensor.where' (notPadMask, reshaped, Tensor.zerosLike reshaped)
              end
        end
    end

  fun gemmSimple (dt : 'a D.dtype, a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    Blas.gemm {
      transA = Blas.NoTrans, transB = Blas.NoTrans,
      alpha = scalarOf (dt, 1.0), a = a, b = b,
      beta = scalarOf (dt, 0.0), c = NONE
    }

  fun addConvBias (opName : string, y : 'a Tensor.t, biasOpt : 'a Tensor.t option,
                   wasUnbatched : bool, cOut : int, spatialRk : int) : 'a Tensor.t =
    case biasOpt of
      NONE => y
    | SOME b =>
        let
          val () = checkSameDtype (opName, y, b)
          val () =
            case Tensor.shape b of
              [c] =>
                if c = cOut then ()
                else NnError.shapeError (opName,
                       "bias length " ^ Int.toString c ^ " does not match outChannels "
                       ^ Int.toString cOut)
            | _ => NnError.shapeError (opName, "bias must be 1-D [outChannels]")
          val tailOnes = List.tabulate (spatialRk, fn _ => 1)
          val bShp = if wasUnbatched then cOut :: tailOnes else 1 :: cOut :: tailOnes
        in
          Tensor.add (y, Tensor.reshape (b, bShp))
        end

  fun convForwardCore
      {groups : int,
       cIn : int,
       cOut : int,
       kProd : int,
       outSpatial : int list,
       wasUnbatched : bool,
       im2colFn : 'a Tensor.t -> 'a Tensor.t,
       xBatched : 'a Tensor.t,
       w : 'a Tensor.t} : 'a Tensor.t =
    let
      val dt = Tensor.dtype xBatched
      val nBatch = List.nth (Tensor.shape xBatched, 0)
      val cInG = cIn div groups
      val cOutG = cOut div groups
      val lOut = List.foldl (op * ) 1 outSpatial
      val yBatchedShp = [nBatch, cOut] @ outSpatial
      val yOutShp = if wasUnbatched then cOut :: outSpatial else yBatchedShp
    in
      if nBatch = 0 orelse lOut = 0 orelse cIn = 0 orelse cOut = 0 then
        Tensor.zeros dt yOutShp
      else
        let
          val wMat = Tensor.reshape (w, [cOut, cInG * kProd])
          val wGroupMats =
            if groups = 1 then [wMat]
            else Tensor.split {axis = 0, sizes = List.tabulate (groups, fn _ => cOutG)} wMat
          val col = im2colFn xBatched
          val colGroupSizes = List.tabulate (groups, fn _ => cInG * kProd)
          fun doBatch ni =
            let
              val colN = Tensor.slice (col, [Tensor.Idx ni, Tensor.All, Tensor.All])
            in
              if groups = 1 then
                gemmSimple (dt, wMat, colN)
              else
                let
                  val colGroups = Tensor.split {axis = 0, sizes = colGroupSizes} colN
                  val yGroups =
                    ListPair.map (fn (wg, xg) => gemmSimple (dt, wg, xg)) (wGroupMats, colGroups)
                in
                  Tensor.concat {axis = 0} yGroups
                end
            end
          val y3 = Tensor.stack {axis = 0} (List.tabulate (nBatch, doBatch))
          val yBatched = Tensor.reshape (y3, yBatchedShp)
        in
          if wasUnbatched then Tensor.squeeze (yBatched, SOME [0]) else yBatched
        end
    end

  fun conv1d {stride : int, padding : int, dilation : int, groups : int}
      (input : 'a Tensor.t, weight : 'a Tensor.t, bias : 'a Tensor.t option) : 'a Tensor.t =
    let
      val opName = "NnOps.conv1d"
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val () =
        if stride <= 0 orelse padding < 0 orelse dilation <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else ()
      val inShp = Tensor.shape input
      val wShp = Tensor.shape weight
      val (wasUnbatched, _, cIn, lIn) =
        case inShp of
          [c, l] => (true, 1, c, l)
        | [n, c, l] => (false, n, c, l)
        | _ => NnError.shapeError (opName, "expected [N, C, L] or [C, L] input")
      val (cOut, cInG, kLen) =
        case wShp of
          [co, cig, k] => (co, cig, k)
        | _ => NnError.shapeError (opName, "expected 3-D [outC, inC/groups, K] weight")
      val () =
        if kLen <= 0 then NnError.shapeError (opName, "kernelSize must be positive")
        else if cIn mod groups <> 0 orelse cOut mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else if cIn div groups <> cInG then
          NnError.shapeError (opName, "weight input channels do not match inChannels / groups")
        else ()
      val maxIntInf =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.fromInt 1073741823
      val effKInf = IntInf.+ (IntInf.* (IntInf.fromInt dilation, IntInf.fromInt (kLen - 1)), IntInf.fromInt 1)
      val lNumInf = IntInf.- (IntInf.+ (IntInf.fromInt lIn, IntInf.* (IntInf.fromInt 2, IntInf.fromInt padding)), effKInf)
      val () =
        if IntInf.< (lNumInf, IntInf.fromInt 0) then
          NnError.shapeError (opName, "effective kernel exceeds padded input length")
        else ()
      val lOutInf = IntInf.+ (IntInf.div (lNumInf, IntInf.fromInt stride), IntInf.fromInt 1)
      val lOut =
        if IntInf.> (lOutInf, maxIntInf) then
          NnError.limitError (opName, "conv1d output length overflows int")
        else IntInf.toInt lOutInf
      val nBatch = if wasUnbatched then 1 else List.nth (inShp, 0)
      val elemBytes = case D.itemSize (D.id (Tensor.dtype input)) of SOME b => b | NONE => 8
      val () = NnLimits.validateTensorSize NnLimits.defaultLimits [nBatch, cOut, lOut] elemBytes
      val () = NnLimits.validateTensorSize NnLimits.defaultLimits [nBatch, cIn, kLen, lOut] elemBytes
      val xBatched = if wasUnbatched then Tensor.unsqueeze (input, 0) else input
      val y =
        convForwardCore {
          groups = groups, cIn = cIn, cOut = cOut, kProd = kLen,
          outSpatial = [lOut], wasUnbatched = wasUnbatched,
          im2colFn = Tensor.im2col1d {kernel = kLen, stride = stride, padding = padding, dilation = dilation},
          xBatched = xBatched, w = weight
        }
    in
      addConvBias (opName, y, bias, wasUnbatched, cOut, 1)
    end

  fun conv2d {stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw), groups : int}
      (input : 'a Tensor.t, weight : 'a Tensor.t, bias : 'a Tensor.t option) : 'a Tensor.t =
    let
      val opName = "NnOps.conv2d"
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val dt = Tensor.dtype input
      val () =
        if sh <= 0 orelse sw <= 0 orelse ph < 0 orelse pw < 0
           orelse dh <= 0 orelse dw <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else ()
      val inShp = Tensor.shape input
      val wShp = Tensor.shape weight
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val (cOut, cInG, kh, kw) =
        case wShp of
          [co, cig, kh', kw'] => (co, cig, kh', kw')
        | _ => NnError.shapeError (opName, "expected 4-D [outC, inC/groups, kH, kW] weight")
      val () =
        if kh <= 0 orelse kw <= 0 then NnError.shapeError (opName, "kernelSize must be positive")
        else if cIn mod groups <> 0 orelse cOut mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else if cIn div groups <> cInG then
          NnError.shapeError (opName, "weight input channels do not match inChannels / groups")
        else ()
      val () =
        case bias of
          NONE => ()
        | SOME b =>
            let
              val () = checkSameDtype (opName, input, b)
            in
              if Tensor.shape b = [cOut] then ()
              else NnError.shapeError (opName,
                     "bias length does not match outChannels " ^ Int.toString cOut)
            end
      val maxIntInf =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.fromInt 1073741823
      fun outDimInf (inLen, pad, dil, k, st) =
        let
          val eff = IntInf.+ (IntInf.* (IntInf.fromInt dil, IntInf.fromInt (k - 1)), IntInf.fromInt 1)
          val num = IntInf.- (IntInf.+ (IntInf.fromInt inLen, IntInf.* (IntInf.fromInt 2, IntInf.fromInt pad)), eff)
        in
          if IntInf.< (num, IntInf.fromInt 0) then
            NnError.shapeError (opName, "effective kernel exceeds padded input spatial size")
          else
            let val oInf = IntInf.+ (IntInf.div (num, IntInf.fromInt st), IntInf.fromInt 1)
            in
              if IntInf.> (oInf, maxIntInf) then
                NnError.limitError (opName, "conv2d output spatial size overflows int")
              else IntInf.toInt oInf
            end
        end
      val hOut = outDimInf (hIn, ph, dh, kh, sh)
      val wOut = outDimInf (wIn, pw, dw, kw, sw)
      val elemBytes = case D.itemSize (D.id dt) of SOME b => b | NONE => 8
      val () = NnLimits.validateTensorSize NnLimits.defaultLimits [nBatch, cOut, hOut, wOut] elemBytes
      val () = NnLimits.validateTensorSize NnLimits.defaultLimits [nBatch, cIn, kh, kw, hOut, wOut] elemBytes
      val xBatched = if wasUnbatched then Tensor.unsqueeze (input, 0) else input
      val yBatchedShp = [nBatch, cOut, hOut, wOut]
      val yOutShp = if wasUnbatched then [cOut, hOut, wOut] else yBatchedShp
    in
      if nBatch = 0 orelse hOut = 0 orelse wOut = 0 orelse cOut = 0 then
        Tensor.zeros dt yOutShp
      else if cIn = 0 then
        addConvBias (opName, Tensor.zeros dt yOutShp, bias, wasUnbatched, cOut, 2)
      else
        case #conv2dForward (NnBackend.currentBackend ()) {
          input = DynTensor.pack xBatched,
          weight = DynTensor.pack weight,
          bias = Option.map DynTensor.pack bias,
          stride = (sh, sw),
          padding = (ph, pw),
          dilation = (dh, dw),
          groups = groups
        } of
          SOME dynOut =>
            let
              val tOut =
                DynTensor.unpackExn dt dynOut
                handle TensorError.TensorError {message, ...} =>
                  NnError.dtypeError (opName, "backend conv2dForward dtype mismatch: " ^ message)
              val () =
                if Tensor.shape tOut = yBatchedShp then ()
                else NnError.shapeError (opName, "backend conv2dForward returned unexpected shape")
            in
              if wasUnbatched then Tensor.squeeze (tOut, SOME [0]) else tOut
            end
        | NONE =>
            let
              val y =
                convForwardCore {
                  groups = groups, cIn = cIn, cOut = cOut, kProd = kh * kw,
                  outSpatial = [hOut, wOut], wasUnbatched = wasUnbatched,
                  im2colFn = Tensor.im2col {kernel = (kh, kw), stride = (sh, sw),
                                            padding = (ph, pw), dilation = (dh, dw)},
                  xBatched = xBatched, w = weight
                }
            in
              addConvBias (opName, y, bias, wasUnbatched, cOut, 2)
            end
    end

  (* ---- Normalization ---- *)

  fun resolveNormShape (opName : string, x : 'a Tensor.t,
                        wOpt : 'a Tensor.t option, bOpt : 'a Tensor.t option)
    : int list * int * int =
    let
      val dt = Tensor.dtype x
      val inShp = Tensor.shape x
      val inRk = List.length inShp
      val () =
        if inRk < 1 then
          NnError.shapeError (opName, "expected input rank >= 1, got scalar")
        else ()
      val normShape =
        case (wOpt, bOpt) of
          (SOME w, SOME b) =>
            let
              val () = checkSameDtype (opName, x, w)
              val () = checkSameDtype (opName, x, b)
              val ws = Tensor.shape w
              val bs = Tensor.shape b
            in
              if ws = bs then ws
              else NnError.shapeError (opName, "weight and bias shapes do not match")
            end
        | (SOME w, NONE) => (checkSameDtype (opName, x, w); Tensor.shape w)
        | (NONE, SOME b) => (checkSameDtype (opName, x, b); Tensor.shape b)
        | (NONE, NONE) => [List.last inShp]
      val normRk = List.length normShape
      val () =
        if normRk = 0 orelse List.exists (fn d => d <= 0) normShape then
          NnError.shapeError (opName, "normalized shape must be non-empty with positive dims")
        else if inRk < normRk then
          NnError.shapeError (opName, "input rank is smaller than normalized shape rank")
        else if List.drop (inShp, inRk - normRk) <> normShape then
          NnError.shapeError (opName, "trailing input dimensions do not match normalized shape")
        else ()
      val dCols = List.foldl (op * ) 1 normShape
      val bRows = List.foldl (op * ) 1 (List.take (inShp, inRk - normRk))
    in
      (normShape, bRows, dCols)
    end

  fun layerNormRows (dt : 'a D.dtype, shp : int list, bRows : int, dCols : int,
                     eps : real, x : 'a Tensor.t) : 'a Tensor.t =
    if bRows = 0 orelse dCols = 0 then
      Tensor.zeros dt shp
    else
      let
        val xVec = toF64Vec x
        val outArr = RealArray.array (bRows * dCols, 0.0)
        val dReal = Real.fromInt dCols
        val sqrtEps = Math.sqrt eps
        fun doRow b =
          if b >= bRows then ()
          else
            let
              val base = b * dCols
              fun findMaxAbs (j, mx, hasNan) =
                if j >= dCols then (mx, hasNan)
                else
                  let val xv = RealVector.sub (xVec, base + j)
                  in
                    if Real.isNan xv then (mx, true)
                    else
                      let val a = Real.abs xv
                      in findMaxAbs (j + 1, if a > mx then a else mx, hasNan) end
                  end
              val (maxX, hasNan) = findMaxAbs (0, 0.0, false)
            in
              if hasNan orelse not (Real.isFinite maxX) then
                let
                  val nanV = 0.0 / 0.0
                  fun writeNan j =
                    if j >= dCols then ()
                    else (RealArray.update (outArr, base + j, nanV); writeNan (j + 1))
                in
                  writeNan 0;
                  doRow (b + 1)
                end
              else
                let
                  val mu =
                    if Real.== (maxX, 0.0) then 0.0
                    else
                      let
                        fun sumScaled (j, acc) =
                          if j >= dCols then acc
                          else sumScaled (j + 1, acc + RealVector.sub (xVec, base + j) / maxX)
                      in
                        maxX * (sumScaled (0, 0.0) / dReal)
                      end
                  fun findMaxDiff (j, mx) =
                    if j >= dCols then mx
                    else
                      let val a = Real.abs (RealVector.sub (xVec, base + j) - mu)
                      in findMaxDiff (j + 1, if a > mx then a else mx) end
                  val maxDiff = findMaxDiff (0, 0.0)
                  val s = Real.max (maxDiff, sqrtEps)
                  fun sumSqScaled (j, acc) =
                    if j >= dCols then acc
                    else
                      let val u = (RealVector.sub (xVec, base + j) - mu) / s
                      in sumSqScaled (j + 1, acc + u * u) end
                  val epsScaled = let val q = sqrtEps / s in q * q end
                  val stdVal = s * Math.sqrt (sumSqScaled (0, 0.0) / dReal + epsScaled)
                  fun writeHat j =
                    if j >= dCols then ()
                    else
                      (RealArray.update (outArr, base + j,
                         (RealVector.sub (xVec, base + j) - mu) / stdVal);
                       writeHat (j + 1))
                in
                  writeHat 0;
                  doRow (b + 1)
                end
            end
        val () = doRow 0
      in
        fromF64Vec (dt, shp, RealArray.vector outArr)
      end

  fun layerNorm {eps : real, weight : 'a Tensor.t option, bias : 'a Tensor.t option}
      (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.layerNorm"
      val () = checkFloat (opName, x)
      val () = checkEps (opName, eps)
      val dt = Tensor.dtype x
      val inShp = Tensor.shape x
      val (_, bRows, dCols) = resolveNormShape (opName, x, weight, bias)
      val xNorm = layerNormRows (dt, inShp, bRows, dCols, eps, x)
      val y1 =
        case weight of
          NONE => xNorm
        | SOME w => Tensor.mul (xNorm, w)
    in
      case bias of
        NONE => y1
      | SOME b => Tensor.add (y1, b)
    end

  fun rmsNorm {eps : real, weight : 'a Tensor.t option} (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.rmsNorm"
      val () = checkFloat (opName, x)
      val () = checkEps (opName, eps)
      val dt = Tensor.dtype x
      val inShp = Tensor.shape x
      val (_, bRows, dCols) = resolveNormShape (opName, x, weight, NONE)
      val xNorm =
        if bRows = 0 orelse dCols = 0 then
          Tensor.zeros dt inShp
        else
          let
            val xVec = toF64Vec x
            val outArr = RealArray.array (bRows * dCols, 0.0)
            val dReal = Real.fromInt dCols
            val sqrtEps = Math.sqrt eps
            fun doRow b =
              if b >= bRows then ()
              else
                let
                  val base = b * dCols
                  fun findMaxAbs (j, mx, hasNan) =
                    if j >= dCols then (mx, hasNan)
                    else
                      let val xv = RealVector.sub (xVec, base + j)
                      in
                        if Real.isNan xv then (mx, true)
                        else
                          let val a = Real.abs xv
                          in findMaxAbs (j + 1, if a > mx then a else mx, hasNan) end
                      end
                  val (maxX, hasNan) = findMaxAbs (0, 0.0, false)
                in
                  if hasNan orelse not (Real.isFinite maxX) then
                    let
                      val nanV = 0.0 / 0.0
                      fun writeNan j =
                        if j >= dCols then ()
                        else (RealArray.update (outArr, base + j, nanV); writeNan (j + 1))
                    in
                      writeNan 0;
                      doRow (b + 1)
                    end
                  else
                    let
                      val s = Real.max (maxX, sqrtEps)
                      fun sumSqScaled (j, acc) =
                        if j >= dCols then acc
                        else
                          let val u = RealVector.sub (xVec, base + j) / s
                          in sumSqScaled (j + 1, acc + u * u) end
                      val epsScaled = let val q = sqrtEps / s in q * q end
                      val rmsVal = s * Math.sqrt (sumSqScaled (0, 0.0) / dReal + epsScaled)
                      fun writeHat j =
                        if j >= dCols then ()
                        else
                          (RealArray.update (outArr, base + j,
                             RealVector.sub (xVec, base + j) / rmsVal);
                           writeHat (j + 1))
                    in
                      writeHat 0;
                      doRow (b + 1)
                    end
                end
            val () = doRow 0
          in
            fromF64Vec (dt, inShp, RealArray.vector outArr)
          end
    in
      case weight of
        NONE => xNorm
      | SOME w => Tensor.mul (xNorm, w)
    end

  fun groupNorm {numGroups : int, eps : real,
                 weight : 'a Tensor.t option, bias : 'a Tensor.t option}
      (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.groupNorm"
      val () = checkFloat (opName, x)
      val () = checkEps (opName, eps)
      val () =
        if numGroups <= 0 then
          NnError.argError (opName, "numGroups must be positive")
        else ()
      val dt = Tensor.dtype x
      val inShp = Tensor.shape x
      val rk = List.length inShp
      val () =
        if rk < 2 then
          NnError.shapeError (opName,
            "groupNorm requires rank >= 2 ([N, C, ...]), got rank " ^ Int.toString rk)
        else ()
      val nBatch = List.nth (inShp, 0)
      val c = List.nth (inShp, 1)
      val () =
        if c <= 0 orelse c mod numGroups <> 0 then
          NnError.shapeError (opName,
            "channels " ^ Int.toString c ^ " must be positive and divisible by numGroups "
            ^ Int.toString numGroups)
        else ()
      val () =
        case weight of
          NONE => ()
        | SOME w =>
            let val () = checkSameDtype (opName, x, w)
            in
              if Tensor.shape w = [c] then ()
              else NnError.shapeError (opName, "weight must have shape [" ^ Int.toString c ^ "]")
            end
      val () =
        case bias of
          NONE => ()
        | SOME b =>
            let val () = checkSameDtype (opName, x, b)
            in
              if Tensor.shape b = [c] then ()
              else NnError.shapeError (opName, "bias must have shape [" ^ Int.toString c ^ "]")
            end
      val spatial = List.drop (inShp, 2)
      val dCols = (c div numGroups) * List.foldl (op * ) 1 spatial
      val bRows = nBatch * numGroups
      val xNorm = layerNormRows (dt, inShp, bRows, dCols, eps, x)
      val affShp = 1 :: c :: List.tabulate (rk - 2, fn _ => 1)
      val y1 =
        case weight of
          NONE => xNorm
        | SOME w => Tensor.mul (xNorm, Tensor.reshape (w, affShp))
    in
      case bias of
        NONE => y1
      | SOME b => Tensor.add (y1, Tensor.reshape (b, affShp))
    end

  (* ---- Positional Encodings & Attention ---- *)

  fun rotaryEmbedding {theta : real, positionOffset : int, interleaved : bool}
      (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.rotaryEmbedding"
      val () = checkFloat (opName, x)
      val () =
        if not (Real.isFinite theta) orelse theta <= 0.0 then
          NnError.argError (opName, "theta must be finite and positive")
        else if positionOffset < 0 then
          NnError.argError (opName, "positionOffset must be >= 0")
        else ()
      val dt = Tensor.dtype x
      val shp = Tensor.shape x
      val rk = List.length shp
      val () =
        if rk < 2 then
          NnError.shapeError (opName, "rotaryEmbedding requires rank >= 2, got " ^ Int.toString rk)
        else ()
      val seqLen = List.nth (shp, rk - 2)
      val headDim = List.nth (shp, rk - 1)
      val () =
        if headDim <= 0 orelse headDim mod 2 <> 0 then
          NnError.shapeError (opName,
            "headDim must be positive and even, got " ^ Int.toString headDim)
        else ()
      val bEff = List.foldl (op * ) 1 (List.take (shp, rk - 2))
    in
      if bEff = 0 orelse seqLen = 0 then
        Tensor.zeros dt shp
      else
        let
          val half = headDim div 2
          val dReal = Real.fromInt headDim
          val invFreqs =
            Vector.tabulate (half, fn k =>
              Math.pow (theta, ~(Real.fromInt (2 * k) / dReal)))
          val cosTab = RealArray.array (seqLen * half, 0.0)
          val sinTab = RealArray.array (seqLen * half, 0.0)
          fun precomp (s, k) =
            if s >= seqLen then ()
            else if k >= half then precomp (s + 1, 0)
            else
              let
                val ang = Real.fromInt (positionOffset + s) * Vector.sub (invFreqs, k)
                val idx = s * half + k
              in
                RealArray.update (cosTab, idx, Math.cos ang);
                RealArray.update (sinTab, idx, Math.sin ang);
                precomp (s, k + 1)
              end
          val () = precomp (0, 0)
          val xv = toF64Vec x
          val outArr = RealArray.array (bEff * seqLen * headDim, 0.0)
          fun loop (b, s) =
            if b >= bEff then ()
            else if s >= seqLen then loop (b + 1, 0)
            else
              let
                val trigBase = s * half
                val xBase = (b * seqLen + s) * headDim
                fun rotPair k =
                  if k >= half then ()
                  else
                    let
                      val c = RealArray.sub (cosTab, trigBase + k)
                      val sn = RealArray.sub (sinTab, trigBase + k)
                      val (i0, i1) =
                        if interleaved then (2 * k, 2 * k + 1)
                        else (k, k + half)
                      val x0 = RealVector.sub (xv, xBase + i0)
                      val x1 = RealVector.sub (xv, xBase + i1)
                    in
                      RealArray.update (outArr, xBase + i0, x0 * c - x1 * sn);
                      RealArray.update (outArr, xBase + i1, x0 * sn + x1 * c);
                      rotPair (k + 1)
                    end
              in
                rotPair 0;
                loop (b, s + 1)
              end
          val () = loop (0, 0)
        in
          fromF64Vec (dt, shp, RealArray.vector outArr)
        end
    end

  fun sinusoidalPosEmb {maxLen : int, dim : int, dtype : 'a D.dtype} : 'a Tensor.t =
    let
      val opName = "NnOps.sinusoidalPosEmb"
      val () = checkFloatDtype (opName, dtype)
      val () =
        if maxLen <= 0 then
          NnError.argError (opName, "maxLen must be positive")
        else if dim <= 0 orelse dim mod 2 <> 0 then
          NnError.argError (opName, "dim must be positive and even")
        else ()
      val arr = RealArray.array (maxLen * dim, 0.0)
      val dReal = Real.fromInt dim
      val ln10000 = Math.ln 10000.0
      val half = dim div 2
      val divTerms =
        Vector.tabulate (half, fn k =>
          Math.exp (~(Real.fromInt (2 * k) / dReal) * ln10000))
      fun fill (pos, k) =
        if pos >= maxLen then ()
        else if k >= half then fill (pos + 1, 0)
        else
          let
            val ang = Real.fromInt pos * Vector.sub (divTerms, k)
            val base = pos * dim + 2 * k
          in
            RealArray.update (arr, base, Math.sin ang);
            RealArray.update (arr, base + 1, Math.cos ang);
            fill (pos, k + 1)
          end
      val () = fill (0, 0)
    in
      fromF64Vec (dtype, [maxLen, dim], RealArray.vector arr)
    end

  fun parseQkvShapes (opName : string, qShp : int list, kShp : int list, vShp : int list)
    : int list * int * int * int * int * int * int * int =
    let
      val qRk = List.length qShp
      val kRk = List.length kShp
      val vRk = List.length vShp
      val () =
        if qRk < 3 orelse kRk <> qRk orelse vRk <> qRk then
          NnError.shapeError (opName, "q, k, v must have matching rank >= 3 ([..., H, N, D])")
        else ()
      val batchDims = List.take (qShp, qRk - 3)
      val kBatch = List.take (kShp, kRk - 3)
      val vBatch = List.take (vShp, vRk - 3)
      val () =
        if batchDims <> kBatch orelse batchDims <> vBatch then
          NnError.shapeError (opName, "q, k, v batch dimensions must match")
        else ()
      val bEff = List.foldl (op * ) 1 batchDims
      val hQ = List.nth (qShp, qRk - 3)
      val nQ = List.nth (qShp, qRk - 2)
      val dK = List.nth (qShp, qRk - 1)
      val hKv = List.nth (kShp, kRk - 3)
      val nK = List.nth (kShp, kRk - 2)
      val dK2 = List.nth (kShp, kRk - 1)
      val hV = List.nth (vShp, vRk - 3)
      val nV = List.nth (vShp, vRk - 2)
      val dV = List.nth (vShp, vRk - 1)
      val () =
        if hQ <= 0 orelse hKv <= 0 orelse hKv <> hV then
          NnError.shapeError (opName, "k and v must have identical positive head counts")
        else if hQ mod hKv <> 0 then
          NnError.shapeError (opName, "numQueryHeads must be divisible by numKvHeads")
        else if dK <= 0 orelse dK <> dK2 then
          NnError.shapeError (opName, "q and k must have identical positive headDim")
        else if nK <> nV then
          NnError.shapeError (opName, "k and v must have identical sequence lengths")
        else if dV <= 0 then
          NnError.shapeError (opName, "v headDim must be positive")
        else ()
    in
      (batchDims, bEff, hQ, hKv, nQ, nK, dK, dV)
    end

  fun scaledDotProductAttention
      {scale : real option, mask : 'a Tensor.t option, causal : bool}
      (q : 'a Tensor.t, k : 'a Tensor.t, v : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOps.scaledDotProductAttention"
      val () = checkFloat (opName, q)
      val () = checkSameDtype (opName, q, k)
      val () = checkSameDtype (opName, q, v)
      val dt = Tensor.dtype q
      val (batchDims, bEff, hQ, hKv, nQ, nK, dK, dV) =
        parseQkvShapes (opName, Tensor.shape q, Tensor.shape k, Tensor.shape v)
      val outShp = batchDims @ [hQ, nQ, dV]
      val scaleVal =
        case scale of
          SOME s =>
            if Real.isFinite s then s
            else NnError.argError (opName, "scale must be finite")
        | NONE => 1.0 / Math.sqrt (Real.fromInt dK)
      val maskVecOpt =
        case mask of
          NONE => NONE
        | SOME m =>
            let
              val () = checkSameDtype (opName, q, m)
              val targetShp = batchDims @ [hQ, nQ, nK]
              val mBcast =
                Tensor.broadcastTo (m, targetShp)
                handle TensorError.TensorError {message, ...} =>
                  NnError.shapeError (opName, "mask shape cannot broadcast to q/k: " ^ message)
              val mFlat = Tensor.reshape (mBcast, [bEff, hQ, nQ, nK])
            in
              SOME (toF64Vec mFlat)
            end
    in
      if bEff = 0 orelse nQ = 0 orelse nK = 0 then
        Tensor.zeros dt outShp
      else
        case #sdpaForward (NnBackend.currentBackend ()) {
          q = DynTensor.pack (Tensor.reshape (q, [bEff, hQ, nQ, dK])),
          k = DynTensor.pack (Tensor.reshape (k, [bEff, hKv, nK, dK])),
          v = DynTensor.pack (Tensor.reshape (v, [bEff, hKv, nK, dV])),
          mask = Option.map DynTensor.pack mask,
          scale = scaleVal,
          causal = causal
        } of
          SOME (dynO, _) =>
            let
              val tO =
                DynTensor.unpackExn dt dynO
                handle TensorError.TensorError {message, ...} =>
                  NnError.dtypeError (opName, "backend sdpaForward O dtype mismatch: " ^ message)
              val expected4d = [bEff, hQ, nQ, dV]
              val oShp = Tensor.shape tO
              val () =
                if oShp = expected4d orelse oShp = outShp then ()
                else NnError.shapeError (opName, "backend sdpaForward returned unexpected shape")
            in
              if oShp = outShp then tO else Tensor.reshape (tO, outShp)
            end
        | NONE =>
            let
              val qVec = toF64Vec q
              val kVec = toF64Vec k
              val vVec = toF64Vec v
              val groupSize = hQ div hKv
              val posOffset = Int.max (0, nK - nQ)
              val br = 64
              val bc = 64
              val oArr = RealArray.array (bEff * hQ * nQ * dV, 0.0)
              val mTile = RealArray.array (br, Real.negInf)
              val lTile = RealArray.array (br, 0.0)
              val pRow = RealArray.array (bc, 0.0)
              val sTile = RealArray.array (br * bc, 0.0)

              fun runHead (b, hq) =
                let
                  val hkv = hq div groupSize
                  val qHeadBase = (b * hQ + hq) * nQ * dK
                  val oHeadBase = (b * hQ + hq) * nQ * dV
                  val kHeadBase = (b * hKv + hkv) * nK * dK
                  val vHeadBase = (b * hKv + hkv) * nK * dV
                  val mHeadBase = (b * hQ + hq) * nQ * nK

                  fun loopQ qStart =
                    if qStart >= nQ then ()
                    else
                      let
                        val qEnd = Int.min (nQ, qStart + br)
                        val curBr = qEnd - qStart
                        fun initRow r =
                          if r >= curBr then ()
                          else
                            (RealArray.update (mTile, r, Real.negInf);
                             RealArray.update (lTile, r, 0.0);
                             initRow (r + 1))
                        val () = initRow 0

                        fun loopK kStart =
                          if kStart >= nK then ()
                          else
                            let
                              val kEnd = Int.min (nK, kStart + bc)
                              val curBc = kEnd - kStart
                            in
                              if causal andalso (kStart > posOffset + (qEnd - 1)) then
                                loopK kEnd
                              else
                                let
                                  fun compScoresR r =
                                    if r >= curBr then ()
                                    else
                                      let
                                        val qi = qStart + r
                                        val qOff = qHeadBase + qi * dK
                                        val posQ = posOffset + qi
                                        fun compScoresC c =
                                          if c >= curBc then ()
                                          else
                                            let
                                              val kj = kStart + c
                                              val sVal =
                                                if causal andalso kj > posQ then Real.negInf
                                                else
                                                  let
                                                    val kOff = kHeadBase + kj * dK
                                                    fun dotD (d, acc) =
                                                      if d >= dK then acc
                                                      else
                                                        dotD (d + 1,
                                                          acc + RealVector.sub (qVec, qOff + d)
                                                                * RealVector.sub (kVec, kOff + d))
                                                    val rawS = scaleVal * dotD (0, 0.0)
                                                  in
                                                    case maskVecOpt of
                                                      NONE => rawS
                                                    | SOME mv => rawS + RealVector.sub (mv, mHeadBase + qi * nK + kj)
                                                  end
                                            in
                                              RealArray.update (sTile, r * curBc + c, sVal);
                                              compScoresC (c + 1)
                                            end
                                      in
                                        compScoresC 0;
                                        compScoresR (r + 1)
                                      end
                                  val () = compScoresR 0

                                  fun updateRow r =
                                    if r >= curBr then ()
                                    else
                                      let
                                        val qi = qStart + r
                                        val sRowOff = r * curBc
                                        val mOld = RealArray.sub (mTile, r)
                                        fun findMax (c, mx) =
                                          if c >= curBc then mx
                                          else
                                            let val sv = RealArray.sub (sTile, sRowOff + c)
                                            in
                                              if Real.isNan sv then sv
                                              else findMax (c + 1, if sv > mx then sv else mx)
                                            end
                                        val rowMax = findMax (0, Real.negInf)
                                      in
                                        if Real.isNan mOld orelse Real.isNan rowMax then
                                          let
                                            val nanV = 0.0 / 0.0
                                            val oOff = oHeadBase + qi * dV
                                            fun setNan d =
                                              if d >= dV then ()
                                              else (RealArray.update (oArr, oOff + d, nanV); setNan (d + 1))
                                          in
                                            setNan 0;
                                            RealArray.update (mTile, r, nanV);
                                            RealArray.update (lTile, r, nanV);
                                            updateRow (r + 1)
                                          end
                                        else if Real.== (rowMax, Real.negInf) then
                                          updateRow (r + 1)
                                        else
                                          let
                                            val mNew = Real.max (mOld, rowMax)
                                            val alpha =
                                              if Real.== (mOld, Real.negInf) then 0.0
                                              else Math.exp (mOld - mNew)
                                            fun compExp (c, sumP) =
                                              if c >= curBc then sumP
                                              else
                                                let
                                                  val sv = RealArray.sub (sTile, sRowOff + c)
                                                  val p =
                                                    if Real.== (sv, Real.negInf) then 0.0
                                                    else Math.exp (sv - mNew)
                                                in
                                                  RealArray.update (pRow, c, p);
                                                  compExp (c + 1, sumP + p)
                                                end
                                            val rowSumP = compExp (0, 0.0)
                                            val lOld = RealArray.sub (lTile, r)
                                            val lNew = alpha * lOld + rowSumP
                                            val oOff = oHeadBase + qi * dV

                                            fun scaleO d =
                                              if d >= dV then ()
                                              else
                                                (RealArray.update (oArr, oOff + d,
                                                   alpha * RealArray.sub (oArr, oOff + d));
                                                 scaleO (d + 1))
                                            val () = scaleO 0

                                            fun accumV c =
                                              if c >= curBc then ()
                                              else
                                                let
                                                  val kj = kStart + c
                                                  val p = RealArray.sub (pRow, c)
                                                in
                                                  if Real.== (p, 0.0) then ()
                                                  else
                                                    let
                                                      val vOff = vHeadBase + kj * dV
                                                      fun addD d =
                                                        if d >= dV then ()
                                                        else
                                                          (RealArray.update (oArr, oOff + d,
                                                             RealArray.sub (oArr, oOff + d)
                                                             + p * RealVector.sub (vVec, vOff + d));
                                                           addD (d + 1))
                                                    in
                                                      addD 0
                                                    end;
                                                  accumV (c + 1)
                                                end
                                            val () = accumV 0
                                          in
                                            RealArray.update (mTile, r, mNew);
                                            RealArray.update (lTile, r, lNew);
                                            updateRow (r + 1)
                                          end
                                      end
                                  val () = updateRow 0
                                in
                                  loopK kEnd
                                end
                            end
                        val () = loopK 0

                        fun finalizeR r =
                          if r >= curBr then ()
                          else
                            let
                              val qi = qStart + r
                              val lVal = RealArray.sub (lTile, r)
                              val oOff = oHeadBase + qi * dV
                            in
                              if lVal > 0.0 then
                                let
                                  val invL = 1.0 / lVal
                                  fun divD d =
                                    if d >= dV then ()
                                    else
                                      (RealArray.update (oArr, oOff + d,
                                         RealArray.sub (oArr, oOff + d) * invL);
                                       divD (d + 1))
                                in
                                  divD 0
                                end
                              else ();
                              finalizeR (r + 1)
                            end
                        val () = finalizeR 0
                      in
                        loopQ qEnd
                      end
                in
                  loopQ 0
                end

              fun loopAll (b, hq) =
                if b >= bEff then ()
                else if hq >= hQ then loopAll (b + 1, 0)
                else (runHead (b, hq); loopAll (b, hq + 1))
              val () = loopAll (0, 0)
            in
              fromF64Vec (dt, outShp, RealArray.vector oArr)
            end
    end
end
