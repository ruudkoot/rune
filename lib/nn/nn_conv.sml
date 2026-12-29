(* 1-D/2-D/3-D convolutions, transposed convolutions, pooling layers, and 2-D
   spatial upsampling with fused `im2col`/`Blas.gemm` forward and `col2im` adjoints.

   Implements: NN_CONV *)
structure NnConv :> NN_CONV =
struct
  structure A = Autograd
  structure D = TensorDtype

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkSameDtype (opName : string, a : 'a A.var, b : 'b A.var) : unit =
    if D.id (A.dtype a) = D.id (A.dtype b) then ()
    else NnError.dtypeError (opName,
           "dtype mismatch (" ^ D.name (A.dtype a) ^ " vs " ^ D.name (A.dtype b) ^ ")")

  fun checkFloat (opName : string, a : 'a A.var) : unit =
    if D.isFloat (D.id (A.dtype a)) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (A.dtype a))

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun toCheckedInt (opName : string, v : IntInf.int) : int =
    if IntInf.> (v, maxIntInf) then
      NnError.limitError (opName, "computed spatial dimension overflows int")
    else IntInf.toInt v

  fun checkAlloc (dt : 'a D.dtype, shp : int list) : unit =
    let
      val elemBytes = case D.itemSize (D.id dt) of SOME b => b | NONE => 8
    in
      NnLimits.validateTensorSize NnLimits.defaultLimits shp elemBytes
    end

  fun convOutDim (opName : string, inLen : int, pad : int, dil : int, k : int, st : int) : int =
    let
      val eff = IntInf.+ (IntInf.* (IntInf.fromInt dil, IntInf.fromInt (k - 1)), IntInf.fromInt 1)
      val num = IntInf.- (IntInf.+ (IntInf.fromInt inLen, IntInf.* (IntInf.fromInt 2, IntInf.fromInt pad)), eff)
    in
      if IntInf.< (num, IntInf.fromInt 0) then
        NnError.shapeError (opName, "effective kernel exceeds padded input spatial size")
      else
        toCheckedInt (opName, IntInf.+ (IntInf.div (num, IntInf.fromInt st), IntInf.fromInt 1))
    end

  fun convTransposeOutDim (opName : string, inLen : int, st : int, pad : int, opad : int, dil : int, k : int) : int =
    let
      val eff = IntInf.+ (IntInf.* (IntInf.fromInt dil, IntInf.fromInt (k - 1)), IntInf.fromInt 1)
      val outInf =
        IntInf.+ (
          IntInf.+ (
            IntInf.- (IntInf.* (IntInf.fromInt (inLen - 1), IntInf.fromInt st),
                      IntInf.* (IntInf.fromInt 2, IntInf.fromInt pad)),
            eff),
          IntInf.fromInt opad)
    in
      if IntInf.<= (outInf, IntInf.fromInt 0) then
        NnError.shapeError (opName, "computed output spatial size is non-positive: " ^ IntInf.toString outInf)
      else
        toCheckedInt (opName, outInf)
    end

  fun addBias (opName : string, y : 'a A.var, biasOpt : 'a A.var option,
               wasUnbatched : bool, cOut : int, spatialRk : int) : 'a A.var =
    case biasOpt of
      NONE => y
    | SOME b =>
        let
          val () = checkSameDtype (opName, y, b)
          val () =
            case A.shape b of
              [c] =>
                if c = cOut then ()
                else NnError.shapeError (opName,
                       "bias length " ^ Int.toString c ^ " does not match outChannels "
                       ^ Int.toString cOut)
            | _ => NnError.shapeError (opName, "bias must be 1-D [outChannels]")
          val tailOnes = List.tabulate (spatialRk, fn _ => 1)
          val bShp = if wasUnbatched then cOut :: tailOnes else 1 :: cOut :: tailOnes
        in
          A.add (y, A.reshape (b, bShp))
        end

  fun convInit (opName : string, wShape : int list, outChannels : int, bias : bool)
      (dt : 'a D.dtype) (g0 : Random.gen) : 'a ParamTree.t * unit * Random.gen =
    let
      val (w, g1) =
        NnInit.kaimingUniform
          {mode = NnInit.FanIn, nonlinearity = NnInit.LeakyReLU (Math.sqrt 5.0)}
          dt wShape g0
    in
      if bias then
        let
          val (fanIn, _) = NnInit.calculateFans wShape
          val bound = 1.0 / Math.sqrt (Real.fromInt fanIn)
          val (b, g2) = NnInit.uniform {low = ~bound, high = bound} dt [outChannels] g1
        in
          (ParamTree.fromList [("weight", w), ("bias", b)], (), g2)
        end
      else
        (ParamTree.singleton ("weight", w), (), g1)
    end

  (* ---- Shared Fused Convolution Core (1-D / 2-D / 3-D) ---- *)

  fun gemmGrouped (dt : 'a D.dtype, transA : Blas.trans, transB : Blas.trans,
                   a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    Blas.gemm {
      transA = transA, transB = transB,
      alpha = scalarOf (dt, 1.0),
      a = a, b = b,
      beta = scalarOf (dt, 0.0),
      c = NONE
    }

  fun sumTensorList (dt : 'a D.dtype, shp : int list, xs : 'a Tensor.t list) : 'a Tensor.t =
    case xs of
      [] => Tensor.zeros dt shp
    | t :: rest => List.foldl (fn (m, acc) => Tensor.add (acc, m)) t rest

  fun convCore
      {opName : string,
       groups : int,
       cIn : int,
       cOut : int,
       kProd : int,
       outSpatial : int list,
       wasUnbatched : bool,
       im2colFn : 'a Tensor.t -> 'a Tensor.t,
       col2imFn : 'a Tensor.t -> 'a Tensor.t,
       backendFwdOpt : ('a Tensor.t * 'a Tensor.t -> 'a Tensor.t option),
       xBatched : 'a Tensor.t,
       w : 'a Tensor.t}
    : 'a Tensor.t * ('a Tensor.t -> 'a Tensor.t list) =
    let
      val dt = Tensor.dtype xBatched
      val xShp = Tensor.shape xBatched
      val wShp = Tensor.shape w
      val nBatch = List.nth (xShp, 0)
      val cInG = cIn div groups
      val cOutG = cOut div groups
      val lOut = List.foldl (op * ) 1 outSpatial
      val yBatchedShp = [nBatch, cOut] @ outSpatial
      val yOutShp = if wasUnbatched then cOut :: outSpatial else yBatchedShp
      val xOutShp = if wasUnbatched then tl xShp else xShp

      val wMat = Tensor.reshape (w, [cOut, cInG * kProd])
      val wGroupMats =
        if groups = 1 then [wMat]
        else Tensor.split {axis = 0, sizes = List.tabulate (groups, fn _ => cOutG)} wMat

      fun computeColForward () : 'a Tensor.t * 'a Tensor.t =
        let
          val col = im2colFn xBatched (* [N, cIn * kProd, lOut] *)
          val yFlat =
            if nBatch = 0 orelse lOut = 0 then
              Tensor.zeros dt yBatchedShp
            else
              let
                val colGroupSizes = List.tabulate (groups, fn _ => cInG * kProd)
                fun doBatch ni =
                  let
                    val colN = Tensor.slice (col, [Tensor.Idx ni, Tensor.All, Tensor.All])
                    val yN =
                      if groups = 1 then
                        gemmGrouped (dt, Blas.NoTrans, Blas.NoTrans, wMat, colN)
                      else
                        let
                          val colGroups = Tensor.split {axis = 0, sizes = colGroupSizes} colN
                          val yGroups =
                            ListPair.map (fn (wg, xg) =>
                              gemmGrouped (dt, Blas.NoTrans, Blas.NoTrans, wg, xg))
                              (wGroupMats, colGroups)
                        in
                          Tensor.concat {axis = 0} yGroups
                        end
                  in
                    yN
                  end
                val yBatches = List.tabulate (nBatch, doBatch)
                val y3 = Tensor.stack {axis = 0} yBatches
              in
                Tensor.reshape (y3, yBatchedShp)
              end
          val yRes = if wasUnbatched then Tensor.squeeze (yFlat, SOME [0]) else yFlat
        in
          (yRes, col)
        end

      val (yRes, colOpt) =
        if nBatch = 0 orelse lOut = 0 orelse cIn = 0 orelse cOut = 0 then
          (Tensor.zeros dt yOutShp, NONE)
        else
          case backendFwdOpt (xBatched, w) of
            SOME yB =>
              let val yOut = if wasUnbatched then Tensor.squeeze (yB, SOME [0]) else yB
              in (yOut, NONE) end
          | NONE =>
              let val (yOut, c) = computeColForward ()
              in (yOut, SOME c) end

      fun pullback (gY : 'a Tensor.t) : 'a Tensor.t list =
        if nBatch = 0 orelse lOut = 0 orelse cIn = 0 orelse cOut = 0 then
          [Tensor.zeros dt xOutShp, Tensor.zeros dt wShp]
        else
          let
            val col =
              case colOpt of
                SOME c => c
              | NONE => im2colFn xBatched
            val gYBatched = if wasUnbatched then Tensor.unsqueeze (gY, 0) else gY
            val gY3 = Tensor.reshape (gYBatched, [nBatch, cOut, lOut])
            val colGroupSizes = List.tabulate (groups, fn _ => cInG * kProd)
            val gyGroupSizes = List.tabulate (groups, fn _ => cOutG)

            fun bwdBatch ni =
              let
                val colN = Tensor.slice (col, [Tensor.Idx ni, Tensor.All, Tensor.All])
                val gyN = Tensor.slice (gY3, [Tensor.Idx ni, Tensor.All, Tensor.All])
              in
                if groups = 1 then
                  let
                    val dWn = gemmGrouped (dt, Blas.NoTrans, Blas.Trans, gyN, colN)
                    val dColN = gemmGrouped (dt, Blas.Trans, Blas.NoTrans, wMat, gyN)
                  in
                    (dColN, [dWn])
                  end
                else
                  let
                    val colGroups = Tensor.split {axis = 0, sizes = colGroupSizes} colN
                    val gyGroups = Tensor.split {axis = 0, sizes = gyGroupSizes} gyN
                    fun oneGroup (wg, (xg, gyg)) =
                      let
                        val dWg = gemmGrouped (dt, Blas.NoTrans, Blas.Trans, gyg, xg)
                        val dColg = gemmGrouped (dt, Blas.Trans, Blas.NoTrans, wg, gyg)
                      in
                        (dColg, dWg)
                      end
                    val pairs = ListPair.map oneGroup (wGroupMats, ListPair.zip (colGroups, gyGroups))
                    val dColN = Tensor.concat {axis = 0} (List.map #1 pairs)
                    val dWGroups = List.map #2 pairs
                  in
                    (dColN, dWGroups)
                  end
              end

            val batchRes = List.tabulate (nBatch, bwdBatch)
            val dCol = Tensor.stack {axis = 0} (List.map #1 batchRes)
            val dXBatched = col2imFn dCol
            val dX = if wasUnbatched then Tensor.squeeze (dXBatched, SOME [0]) else dXBatched

            val dWGroupLists = List.map #2 batchRes
            val dWGroups =
              List.tabulate (groups, fn g =>
                sumTensorList (dt, [cOutG, cInG * kProd],
                  List.map (fn gs => List.nth (gs, g)) dWGroupLists))
            val dWFlat =
              if groups = 1 then hd dWGroups
              else Tensor.concat {axis = 0} dWGroups
            val dW = Tensor.reshape (dWFlat, wShp)
          in
            [dX, dW]
          end
    in
      (yRes, pullback)
    end

  (* ---- Conv1d ---- *)

  fun conv1dFn {stride : int, padding : int, dilation : int, groups : int}
      {input : 'a A.var, weight : 'a A.var, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnConv.conv1d"
      val tracked =
        A.isGradEnabled ()
        andalso (A.isTracked input orelse A.isTracked weight
                 orelse (case bias of SOME b => A.isTracked b | NONE => false))
    in
      if not tracked then
        A.const (NnOps.conv1d {stride = stride, padding = padding,
                               dilation = dilation, groups = groups}
                   (A.primal input, A.primal weight, Option.map A.primal bias))
      else
      let
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val () =
        if stride <= 0 orelse padding < 0 orelse dilation <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else ()
      val inShp = A.shape input
      val wShp = A.shape weight
      val (wasUnbatched, nBatch, cIn, lIn) =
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
      val lOut = convOutDim (opName, lIn, padding, dilation, kLen, stride)
      val () = checkAlloc (A.dtype input, [nBatch, cOut, lOut])
      val () = checkAlloc (A.dtype input, [nBatch, cIn, kLen, lOut])
      val im2colParams = {kernel = kLen, stride = stride, padding = padding, dilation = dilation}
      val col2imParams = {outputLen = lIn, kernel = kLen, stride = stride,
                          padding = padding, dilation = dilation}
      val convOut =
        A.customVjp {
          forward = (fn [px, pw] =>
            let
              val px3 = if wasUnbatched then Tensor.unsqueeze (px, 0) else px
            in
              convCore {
                opName = opName, groups = groups, cIn = cIn, cOut = cOut, kProd = kLen,
                outSpatial = [lOut], wasUnbatched = wasUnbatched,
                im2colFn = Tensor.im2col1d im2colParams,
                col2imFn = Tensor.col2im1d col2imParams,
                backendFwdOpt = (fn _ => NONE),
                xBatched = px3, w = pw
              }
            end
            | _ => NnError.argError (opName, "internal arity"))
        } [input, weight]
    in
      addBias (opName, convOut, bias, wasUnbatched, cOut, 1)
    end
    end

  fun conv1d {inChannels, outChannels, kernelSize, stride, padding, dilation, groups, bias} =
    let
      val opName = "NnConv.conv1d"
      val () =
        if inChannels <= 0 orelse outChannels <= 0 orelse kernelSize <= 0 then
          NnError.argError (opName, "channels and kernelSize must be positive")
        else if stride <= 0 orelse padding < 0 orelse dilation <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else if inChannels mod groups <> 0 orelse outChannels mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else ()
      val wShape = [outChannels, inChannels div groups, kernelSize]
    in
      {
        init = convInit (opName, wShape, outChannels, bias),
        apply = (fn (vt, (), ctx, x) =>
          let
            val w = ParamTree.lookupVar (vt, "weight")
            val bOpt = if bias then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = conv1dFn {stride = stride, padding = padding, dilation = dilation, groups = groups}
                             {input = x, weight = w, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  (* ---- Conv2d ---- *)

  fun conv2dFn {stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw), groups : int}
      {input : 'a A.var, weight : 'a A.var, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnConv.conv2d"
      val tracked =
        A.isGradEnabled ()
        andalso (A.isTracked input orelse A.isTracked weight
                 orelse (case bias of SOME b => A.isTracked b | NONE => false))
    in
      if not tracked then
        A.const (NnOps.conv2d {stride = (sh, sw), padding = (ph, pw),
                               dilation = (dh, dw), groups = groups}
                   (A.primal input, A.primal weight, Option.map A.primal bias))
      else
      let
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val () =
        if sh <= 0 orelse sw <= 0 orelse ph < 0 orelse pw < 0
           orelse dh <= 0 orelse dw <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else ()
      val inShp = A.shape input
      val wShp = A.shape weight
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
      val hOut = convOutDim (opName, hIn, ph, dh, kh, sh)
      val wOut = convOutDim (opName, wIn, pw, dw, kw, sw)
      val () = checkAlloc (A.dtype input, [nBatch, cOut, hOut, wOut])
      val () = checkAlloc (A.dtype input, [nBatch, cIn, kh, kw, hOut, wOut])
      val im2colParams = {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw)}
      val col2imParams = {outputSize = (hIn, wIn), kernel = (kh, kw), stride = (sh, sw),
                          padding = (ph, pw), dilation = (dh, dw)}
      val dt = A.dtype input
      val hookFn =
        if A.isCreateGraph () then (fn _ => NONE)
        else
          fn (px4, pwT) =>
            case #conv2dForward (NnBackend.currentBackend ()) {
              input = DynTensor.pack px4,
              weight = DynTensor.pack pwT,
              bias = NONE,
              stride = (sh, sw),
              padding = (ph, pw),
              dilation = (dh, dw),
              groups = groups
            } of
              NONE => NONE
            | SOME dynOut =>
                let
                  val tOut =
                    DynTensor.unpackExn dt dynOut
                    handle TensorError.TensorError {message, ...} =>
                      NnError.dtypeError (opName, "backend conv2dForward dtype mismatch: " ^ message)
                  val expectedShp = [nBatch, cOut, hOut, wOut]
                  val () =
                    if Tensor.shape tOut = expectedShp then ()
                    else NnError.shapeError (opName, "backend conv2dForward returned unexpected shape")
                in
                  SOME tOut
                end
      val convOut =
        A.customVjp {
          forward = (fn [px, pwT] =>
            let
              val px4 = if wasUnbatched then Tensor.unsqueeze (px, 0) else px
            in
              convCore {
                opName = opName, groups = groups, cIn = cIn, cOut = cOut, kProd = kh * kw,
                outSpatial = [hOut, wOut], wasUnbatched = wasUnbatched,
                im2colFn = Tensor.im2col im2colParams,
                col2imFn = Tensor.col2im col2imParams,
                backendFwdOpt = hookFn,
                xBatched = px4, w = pwT
              }
            end
            | _ => NnError.argError (opName, "internal arity"))
        } [input, weight]
    in
      addBias (opName, convOut, bias, wasUnbatched, cOut, 2)
    end
    end

  fun conv2d {inChannels, outChannels, kernelSize = (kh, kw),
              stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw),
              groups, bias} =
    let
      val opName = "NnConv.conv2d"
      val () =
        if inChannels <= 0 orelse outChannels <= 0 orelse kh <= 0 orelse kw <= 0 then
          NnError.argError (opName, "channels and kernelSize must be positive")
        else if sh <= 0 orelse sw <= 0 orelse ph < 0 orelse pw < 0
                orelse dh <= 0 orelse dw <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else if inChannels mod groups <> 0 orelse outChannels mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else ()
      val wShape = [outChannels, inChannels div groups, kh, kw]
    in
      {
        init = convInit (opName, wShape, outChannels, bias),
        apply = (fn (vt, (), ctx, x) =>
          let
            val w = ParamTree.lookupVar (vt, "weight")
            val bOpt = if bias then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = conv2dFn {stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw), groups = groups}
                             {input = x, weight = w, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  (* ---- Conv3d ---- *)

  fun conv3dFn {stride = (sd, sh, sw), padding = (pd, ph, pw),
                dilation = (dd, dh, dw), groups : int}
      {input : 'a A.var, weight : 'a A.var, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnConv.conv3d"
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val () =
        if sd <= 0 orelse sh <= 0 orelse sw <= 0
           orelse pd < 0 orelse ph < 0 orelse pw < 0
           orelse dd <= 0 orelse dh <= 0 orelse dw <= 0
           orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else ()
      val inShp = A.shape input
      val wShp = A.shape weight
      val (wasUnbatched, nBatch, cIn, dIn, hIn, wIn) =
        case inShp of
          [c, d, h, w] => (true, 1, c, d, h, w)
        | [n, c, d, h, w] => (false, n, c, d, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, D, H, W] or [C, D, H, W] input")
      val (cOut, cInG, kd, kh, kw) =
        case wShp of
          [co, cig, kd', kh', kw'] => (co, cig, kd', kh', kw')
        | _ => NnError.shapeError (opName, "expected 5-D [outC, inC/groups, kD, kH, kW] weight")
      val () =
        if kd <= 0 orelse kh <= 0 orelse kw <= 0 then
          NnError.shapeError (opName, "kernelSize must be positive")
        else if cIn mod groups <> 0 orelse cOut mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else if cIn div groups <> cInG then
          NnError.shapeError (opName, "weight input channels do not match inChannels / groups")
        else ()
      val dOut = convOutDim (opName, dIn, pd, dd, kd, sd)
      val hOut = convOutDim (opName, hIn, ph, dh, kh, sh)
      val wOut = convOutDim (opName, wIn, pw, dw, kw, sw)
      val () = checkAlloc (A.dtype input, [nBatch, cOut, dOut, hOut, wOut])
      val () = checkAlloc (A.dtype input, [nBatch, cIn, kd, kh, kw, dOut, hOut, wOut])
      val im2colParams = {kernel = (kd, kh, kw), stride = (sd, sh, sw),
                          padding = (pd, ph, pw), dilation = (dd, dh, dw)}
      val col2imParams = {outputSize = (dIn, hIn, wIn), kernel = (kd, kh, kw),
                          stride = (sd, sh, sw), padding = (pd, ph, pw), dilation = (dd, dh, dw)}
      val convOut =
        A.customVjp {
          forward = (fn [px, pwT] =>
            let
              val px5 = if wasUnbatched then Tensor.unsqueeze (px, 0) else px
            in
              convCore {
                opName = opName, groups = groups, cIn = cIn, cOut = cOut, kProd = kd * kh * kw,
                outSpatial = [dOut, hOut, wOut], wasUnbatched = wasUnbatched,
                im2colFn = Tensor.im2col3d im2colParams,
                col2imFn = Tensor.col2im3d col2imParams,
                backendFwdOpt = (fn _ => NONE),
                xBatched = px5, w = pwT
              }
            end
            | _ => NnError.argError (opName, "internal arity"))
        } [input, weight]
    in
      addBias (opName, convOut, bias, wasUnbatched, cOut, 3)
    end

  fun conv3d {inChannels, outChannels, kernelSize = (kd, kh, kw),
              stride = (sd, sh, sw), padding = (pd, ph, pw),
              dilation = (dd, dh, dw), groups, bias} =
    let
      val opName = "NnConv.conv3d"
      val () =
        if inChannels <= 0 orelse outChannels <= 0 orelse kd <= 0 orelse kh <= 0 orelse kw <= 0 then
          NnError.argError (opName, "channels and kernelSize must be positive")
        else if sd <= 0 orelse sh <= 0 orelse sw <= 0
                orelse pd < 0 orelse ph < 0 orelse pw < 0
                orelse dd <= 0 orelse dh <= 0 orelse dw <= 0
                orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/dilation/groups")
        else if inChannels mod groups <> 0 orelse outChannels mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else ()
      val wShape = [outChannels, inChannels div groups, kd, kh, kw]
    in
      {
        init = convInit (opName, wShape, outChannels, bias),
        apply = (fn (vt, (), ctx, x) =>
          let
            val w = ParamTree.lookupVar (vt, "weight")
            val bOpt = if bias then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = conv3dFn {stride = (sd, sh, sw), padding = (pd, ph, pw),
                              dilation = (dd, dh, dw), groups = groups}
                             {input = x, weight = w, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  (* ---- ConvTranspose1d & ConvTranspose2d ---- *)

  fun convTranspose1dFn {stride : int, padding : int, outputPadding : int,
                         dilation : int, groups : int}
      {input : 'a A.var, weight : 'a A.var, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnConv.convTranspose1d"
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val () =
        if stride <= 0 orelse padding < 0 orelse outputPadding < 0
           orelse dilation <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/outputPadding/dilation/groups")
        else if outputPadding >= Int.max (stride, dilation) then
          NnError.argError (opName, "outputPadding must be < max(stride, dilation)")
        else ()
      val inShp = A.shape input
      val wShp = A.shape weight
      val (wasUnbatched, nBatch, cIn, lIn) =
        case inShp of
          [c, l] => (true, 1, c, l)
        | [n, c, l] => (false, n, c, l)
        | _ => NnError.shapeError (opName, "expected [N, C, L] or [C, L] input")
      val (cInW, cOutG, kLen) =
        case wShp of
          [ci, cog, k] => (ci, cog, k)
        | _ => NnError.shapeError (opName, "expected 3-D [inC, outC/groups, K] weight")
      val () =
        if kLen <= 0 then NnError.shapeError (opName, "kernelSize must be positive")
        else if cIn <> cInW then NnError.shapeError (opName, "weight inChannels mismatch")
        else if cIn mod groups <> 0 then
          NnError.shapeError (opName, "inChannels must be divisible by groups")
        else ()
      val cOut = cOutG * groups
      val cInG = cIn div groups
      val lOut = convTransposeOutDim (opName, lIn, stride, padding, outputPadding, dilation, kLen)
      val lColExpected = convOutDim (opName, lOut, padding, dilation, kLen, stride)
      val () = checkAlloc (A.dtype input, [nBatch, cOut, lOut])
      val () = checkAlloc (A.dtype input, [nBatch, cOut, kLen, lColExpected])
      val im2colParams = {kernel = kLen, stride = stride, padding = padding, dilation = dilation}
      val col2imParams = {outputLen = lOut, kernel = kLen, stride = stride,
                          padding = padding, dilation = dilation}
      val convOut =
        A.customVjp {
          forward = (fn [px, pwT] =>
            let
              val dt = Tensor.dtype px
              val zero = scalarOf (dt, 0.0)
              val px3 = if wasUnbatched then Tensor.unsqueeze (px, 0) else px
              val xOutShp = if wasUnbatched then [cIn, lIn] else [nBatch, cIn, lIn]
              val yOutShp = if wasUnbatched then [cOut, lOut] else [nBatch, cOut, lOut]
            in
              if nBatch = 0 orelse lIn = 0 orelse cIn = 0 orelse cOut = 0 then
                (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt xOutShp, Tensor.zeros dt wShp])
              else
                let
                  val wMat = Tensor.reshape (pwT, [cIn, cOutG * kLen])
                  val wGroupMats =
                    if groups = 1 then [wMat]
                    else Tensor.split {axis = 0, sizes = List.tabulate (groups, fn _ => cInG)} wMat
                  val xGroupSizes = List.tabulate (groups, fn _ => cInG)
                  fun fwdBatch ni =
                    let
                      val xN = Tensor.slice (px3, [Tensor.Idx ni, Tensor.All, Tensor.All])
                    in
                      if groups = 1 then
                        gemmGrouped (dt, Blas.Trans, Blas.NoTrans, wMat, xN)
                      else
                        let
                          val xGroups = Tensor.split {axis = 0, sizes = xGroupSizes} xN
                          val colGroups =
                            ListPair.map (fn (wg, xg) =>
                              gemmGrouped (dt, Blas.Trans, Blas.NoTrans, wg, xg))
                              (wGroupMats, xGroups)
                        in
                          Tensor.concat {axis = 0} colGroups
                        end
                    end
                  val colRaw = Tensor.stack {axis = 0} (List.tabulate (nBatch, fwdBatch))
                  val colPadded =
                    if lColExpected = lIn then colRaw
                    else
                      Tensor.padConstant {
                        widths = [(0, 0), (0, 0), (0, lColExpected - lIn)],
                        value = zero
                      } colRaw
                  val y3 = Tensor.col2im1d col2imParams colPadded
                  val yRes = if wasUnbatched then Tensor.squeeze (y3, SOME [0]) else y3
                  fun pullback (gY : 'a Tensor.t) : 'a Tensor.t list =
                    let
                      val gY3 = if wasUnbatched then Tensor.unsqueeze (gY, 0) else gY
                      val dColFull = Tensor.im2col1d im2colParams gY3
                      val dCol =
                        if lColExpected = lIn then dColFull
                        else Tensor.slice (dColFull,
                               [Tensor.All, Tensor.All,
                                Tensor.Range {start = SOME 0, stop = SOME lIn, step = NONE}])
                      val dColGroupSizes = List.tabulate (groups, fn _ => cOutG * kLen)
                      fun bwdBatch ni =
                        let
                          val xN = Tensor.slice (px3, [Tensor.Idx ni, Tensor.All, Tensor.All])
                          val dcN = Tensor.slice (dCol, [Tensor.Idx ni, Tensor.All, Tensor.All])
                        in
                          if groups = 1 then
                            let
                              val dXn = gemmGrouped (dt, Blas.NoTrans, Blas.NoTrans, wMat, dcN)
                              val dWn = gemmGrouped (dt, Blas.NoTrans, Blas.Trans, xN, dcN)
                            in
                              (dXn, [dWn])
                            end
                          else
                            let
                              val xGroups = Tensor.split {axis = 0, sizes = xGroupSizes} xN
                              val dcGroups = Tensor.split {axis = 0, sizes = dColGroupSizes} dcN
                              fun oneGroup (wg, (xg, dcg)) =
                                (gemmGrouped (dt, Blas.NoTrans, Blas.NoTrans, wg, dcg),
                                 gemmGrouped (dt, Blas.NoTrans, Blas.Trans, xg, dcg))
                              val pairs =
                                ListPair.map oneGroup (wGroupMats, ListPair.zip (xGroups, dcGroups))
                            in
                              (Tensor.concat {axis = 0} (List.map #1 pairs), List.map #2 pairs)
                            end
                        end
                      val batchRes = List.tabulate (nBatch, bwdBatch)
                      val dX3 = Tensor.stack {axis = 0} (List.map #1 batchRes)
                      val dX = if wasUnbatched then Tensor.squeeze (dX3, SOME [0]) else dX3
                      val dWGroupLists = List.map #2 batchRes
                      val dWGroups =
                        List.tabulate (groups, fn g =>
                          sumTensorList (dt, [cInG, cOutG * kLen],
                            List.map (fn gs => List.nth (gs, g)) dWGroupLists))
                      val dWFlat =
                        if groups = 1 then hd dWGroups
                        else Tensor.concat {axis = 0} dWGroups
                      val dW = Tensor.reshape (dWFlat, wShp)
                    in
                      [dX, dW]
                    end
                in
                  (yRes, pullback)
                end
            end
            | _ => NnError.argError (opName, "internal arity"))
        } [input, weight]
    in
      addBias (opName, convOut, bias, wasUnbatched, cOut, 1)
    end

  fun convTranspose1d {inChannels, outChannels, kernelSize, stride, padding,
                       outputPadding, dilation, groups, bias} =
    let
      val opName = "NnConv.convTranspose1d"
      val () =
        if inChannels <= 0 orelse outChannels <= 0 orelse kernelSize <= 0 then
          NnError.argError (opName, "channels and kernelSize must be positive")
        else if stride <= 0 orelse padding < 0 orelse outputPadding < 0
                orelse dilation <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/outputPadding/dilation/groups")
        else if outputPadding >= Int.max (stride, dilation) then
          NnError.argError (opName, "outputPadding must be < max(stride, dilation)")
        else if inChannels mod groups <> 0 orelse outChannels mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else ()
      val wShape = [inChannels, outChannels div groups, kernelSize]
    in
      {
        init = convInit (opName, wShape, outChannels, bias),
        apply = (fn (vt, (), ctx, x) =>
          let
            val w = ParamTree.lookupVar (vt, "weight")
            val bOpt = if bias then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = convTranspose1dFn {stride = stride, padding = padding,
                                       outputPadding = outputPadding,
                                       dilation = dilation, groups = groups}
                                      {input = x, weight = w, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  fun convTranspose2dFn {stride = (sh, sw), padding = (ph, pw),
                         outputPadding = (oph, opw), dilation = (dh, dw), groups : int}
      {input : 'a A.var, weight : 'a A.var, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnConv.convTranspose2d"
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, weight)
      val () =
        if sh <= 0 orelse sw <= 0 orelse ph < 0 orelse pw < 0
           orelse oph < 0 orelse opw < 0 orelse dh <= 0 orelse dw <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/outputPadding/dilation/groups")
        else if oph >= Int.max (sh, dh) orelse opw >= Int.max (sw, dw) then
          NnError.argError (opName, "outputPadding must be < max(stride, dilation)")
        else ()
      val inShp = A.shape input
      val wShp = A.shape weight
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val (cInW, cOutG, kh, kw) =
        case wShp of
          [ci, cog, kh', kw'] => (ci, cog, kh', kw')
        | _ => NnError.shapeError (opName, "expected 4-D [inC, outC/groups, kH, kW] weight")
      val () =
        if kh <= 0 orelse kw <= 0 then NnError.shapeError (opName, "kernelSize must be positive")
        else if cIn <> cInW then NnError.shapeError (opName, "weight inChannels mismatch")
        else if cIn mod groups <> 0 then
          NnError.shapeError (opName, "inChannels must be divisible by groups")
        else ()
      val cOut = cOutG * groups
      val cInG = cIn div groups
      val kProd = kh * kw
      val hOut = convTransposeOutDim (opName, hIn, sh, ph, oph, dh, kh)
      val wOut = convTransposeOutDim (opName, wIn, sw, pw, opw, dw, kw)
      val hColExpected = convOutDim (opName, hOut, ph, dh, kh, sh)
      val wColExpected = convOutDim (opName, wOut, pw, dw, kw, sw)
      val () = checkAlloc (A.dtype input, [nBatch, cOut, hOut, wOut])
      val () = checkAlloc (A.dtype input, [nBatch, cOut, kh, kw, hColExpected, wColExpected])
      val lIn = hIn * wIn
      val im2colParams = {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw)}
      val col2imParams = {outputSize = (hOut, wOut), kernel = (kh, kw), stride = (sh, sw),
                          padding = (ph, pw), dilation = (dh, dw)}
      val convOut =
        A.customVjp {
          forward = (fn [px, pwT] =>
            let
              val dt = Tensor.dtype px
              val zero = scalarOf (dt, 0.0)
              val px4 = if wasUnbatched then Tensor.unsqueeze (px, 0) else px
              val xOutShp = if wasUnbatched then [cIn, hIn, wIn] else [nBatch, cIn, hIn, wIn]
              val yOutShp = if wasUnbatched then [cOut, hOut, wOut] else [nBatch, cOut, hOut, wOut]
            in
              if nBatch = 0 orelse hIn = 0 orelse wIn = 0 orelse cIn = 0 orelse cOut = 0 then
                (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt xOutShp, Tensor.zeros dt wShp])
              else
                let
                  val pxFlat = Tensor.reshape (px4, [nBatch, cIn, lIn])
                  val wMat = Tensor.reshape (pwT, [cIn, cOutG * kProd])
                  val wGroupMats =
                    if groups = 1 then [wMat]
                    else Tensor.split {axis = 0, sizes = List.tabulate (groups, fn _ => cInG)} wMat
                  val xGroupSizes = List.tabulate (groups, fn _ => cInG)
                  fun fwdBatch ni =
                    let
                      val xN = Tensor.slice (pxFlat, [Tensor.Idx ni, Tensor.All, Tensor.All])
                    in
                      if groups = 1 then
                        gemmGrouped (dt, Blas.Trans, Blas.NoTrans, wMat, xN)
                      else
                        let
                          val xGroups = Tensor.split {axis = 0, sizes = xGroupSizes} xN
                          val colGroups =
                            ListPair.map (fn (wg, xg) =>
                              gemmGrouped (dt, Blas.Trans, Blas.NoTrans, wg, xg))
                              (wGroupMats, xGroups)
                        in
                          Tensor.concat {axis = 0} colGroups
                        end
                    end
                  val colRaw = Tensor.stack {axis = 0} (List.tabulate (nBatch, fwdBatch))
                  val colPadded =
                    if hColExpected = hIn andalso wColExpected = wIn then colRaw
                    else
                      let
                        val col4 = Tensor.reshape (colRaw, [nBatch, cOut * kProd, hIn, wIn])
                        val col4Pad =
                          Tensor.padConstant {
                            widths = [(0, 0), (0, 0), (0, hColExpected - hIn), (0, wColExpected - wIn)],
                            value = zero
                          } col4
                      in
                        Tensor.reshape (col4Pad, [nBatch, cOut * kProd, hColExpected * wColExpected])
                      end
                  val y4 = Tensor.col2im col2imParams colPadded
                  val yRes = if wasUnbatched then Tensor.squeeze (y4, SOME [0]) else y4
                  fun pullback (gY : 'a Tensor.t) : 'a Tensor.t list =
                    let
                      val gY4 = if wasUnbatched then Tensor.unsqueeze (gY, 0) else gY
                      val dColFull = Tensor.im2col im2colParams gY4
                      val dCol =
                        if hColExpected = hIn andalso wColExpected = wIn then dColFull
                        else
                          let
                            val dCol4 = Tensor.reshape (dColFull, [nBatch, cOut * kProd, hColExpected, wColExpected])
                            val dCol4Sub =
                              Tensor.slice (dCol4,
                                [Tensor.All, Tensor.All,
                                 Tensor.Range {start = SOME 0, stop = SOME hIn, step = NONE},
                                 Tensor.Range {start = SOME 0, stop = SOME wIn, step = NONE}])
                          in
                            Tensor.reshape (dCol4Sub, [nBatch, cOut * kProd, lIn])
                          end
                      val dColGroupSizes = List.tabulate (groups, fn _ => cOutG * kProd)
                      fun bwdBatch ni =
                        let
                          val xN = Tensor.slice (pxFlat, [Tensor.Idx ni, Tensor.All, Tensor.All])
                          val dcN = Tensor.slice (dCol, [Tensor.Idx ni, Tensor.All, Tensor.All])
                        in
                          if groups = 1 then
                            let
                              val dXn = gemmGrouped (dt, Blas.NoTrans, Blas.NoTrans, wMat, dcN)
                              val dWn = gemmGrouped (dt, Blas.NoTrans, Blas.Trans, xN, dcN)
                            in
                              (dXn, [dWn])
                            end
                          else
                            let
                              val xGroups = Tensor.split {axis = 0, sizes = xGroupSizes} xN
                              val dcGroups = Tensor.split {axis = 0, sizes = dColGroupSizes} dcN
                              fun oneGroup (wg, (xg, dcg)) =
                                (gemmGrouped (dt, Blas.NoTrans, Blas.NoTrans, wg, dcg),
                                 gemmGrouped (dt, Blas.NoTrans, Blas.Trans, xg, dcg))
                              val pairs =
                                ListPair.map oneGroup (wGroupMats, ListPair.zip (xGroups, dcGroups))
                            in
                              (Tensor.concat {axis = 0} (List.map #1 pairs), List.map #2 pairs)
                            end
                        end
                      val batchRes = List.tabulate (nBatch, bwdBatch)
                      val dXFlat = Tensor.stack {axis = 0} (List.map #1 batchRes)
                      val dX4 = Tensor.reshape (dXFlat, [nBatch, cIn, hIn, wIn])
                      val dX = if wasUnbatched then Tensor.squeeze (dX4, SOME [0]) else dX4
                      val dWGroupLists = List.map #2 batchRes
                      val dWGroups =
                        List.tabulate (groups, fn g =>
                          sumTensorList (dt, [cInG, cOutG * kProd],
                            List.map (fn gs => List.nth (gs, g)) dWGroupLists))
                      val dWFlat =
                        if groups = 1 then hd dWGroups
                        else Tensor.concat {axis = 0} dWGroups
                      val dW = Tensor.reshape (dWFlat, wShp)
                    in
                      [dX, dW]
                    end
                in
                  (yRes, pullback)
                end
            end
            | _ => NnError.argError (opName, "internal arity"))
        } [input, weight]
    in
      addBias (opName, convOut, bias, wasUnbatched, cOut, 2)
    end

  fun convTranspose2d {inChannels, outChannels, kernelSize = (kh, kw),
                       stride = (sh, sw), padding = (ph, pw),
                       outputPadding = (oph, opw), dilation = (dh, dw),
                       groups, bias} =
    let
      val opName = "NnConv.convTranspose2d"
      val () =
        if inChannels <= 0 orelse outChannels <= 0 orelse kh <= 0 orelse kw <= 0 then
          NnError.argError (opName, "channels and kernelSize must be positive")
        else if sh <= 0 orelse sw <= 0 orelse ph < 0 orelse pw < 0
                orelse oph < 0 orelse opw < 0 orelse dh <= 0 orelse dw <= 0 orelse groups <= 0 then
          NnError.argError (opName, "invalid stride/padding/outputPadding/dilation/groups")
        else if oph >= Int.max (sh, dh) orelse opw >= Int.max (sw, dw) then
          NnError.argError (opName, "outputPadding must be < max(stride, dilation)")
        else if inChannels mod groups <> 0 orelse outChannels mod groups <> 0 then
          NnError.shapeError (opName, "inChannels and outChannels must be divisible by groups")
        else ()
      val wShape = [inChannels, outChannels div groups, kh, kw]
    in
      {
        init = convInit (opName, wShape, outChannels, bias),
        apply = (fn (vt, (), ctx, x) =>
          let
            val w = ParamTree.lookupVar (vt, "weight")
            val bOpt = if bias then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = convTranspose2dFn {stride = (sh, sw), padding = (ph, pw),
                                       outputPadding = (oph, opw),
                                       dilation = (dh, dw), groups = groups}
                                      {input = x, weight = w, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  (* ---- Pooling Helpers ---- *)

  fun poolOutputLen (opName : string, inLen : int, k : int, s : int, p : int, d : int,
                     ceilMode : bool) : int =
    let
      val effK = IntInf.+ (IntInf.* (IntInf.fromInt d, IntInf.fromInt (k - 1)), IntInf.fromInt 1)
      val num = IntInf.- (IntInf.+ (IntInf.fromInt inLen, IntInf.* (IntInf.fromInt 2, IntInf.fromInt p)), effK)
      val () =
        if IntInf.< (num, IntInf.fromInt 0) then
          NnError.shapeError (opName, "effective kernel exceeds padded input size")
        else ()
      val sInf = IntInf.fromInt s
      val outInf =
        if ceilMode then
          let
            val q = IntInf.+ (IntInf.div (IntInf.+ (num, IntInf.fromInt (s - 1)), sInf), IntInf.fromInt 1)
            val rhs = IntInf.+ (IntInf.fromInt inLen, IntInf.fromInt p)
          in
            if IntInf.>= (IntInf.* (IntInf.- (q, IntInf.fromInt 1), sInf), rhs) then
              IntInf.- (q, IntInf.fromInt 1)
            else q
          end
        else
          IntInf.+ (IntInf.div (num, sInf), IntInf.fromInt 1)
    in
      if IntInf.<= (outInf, IntInf.fromInt 0) then
        NnError.shapeError (opName, "pool output size must be positive")
      else toCheckedInt (opName, outInf)
    end

  fun toF64Vec (x : 'a Tensor.t) : RealVector.vector =
    Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 x))

  fun fromF64Vec (dt : 'a D.dtype, shp : int list, v : RealVector.vector) : 'a Tensor.t =
    Tensor.cast dt (Tensor.fromRealVector (shp, v))

  (* ---- MaxPool1d & MaxPool2d ---- *)

  fun maxPool1dFn {kernel : int, stride : int, padding : int, dilation : int, ceilMode : bool}
      (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.maxPool1d"
      val () = checkFloat (opName, x)
      val () =
        if kernel <= 0 orelse stride <= 0 orelse padding < 0 orelse dilation <= 0 then
          NnError.argError (opName, "invalid pool kernel/stride/padding/dilation")
        else if padding > kernel div 2 then
          NnError.argError (opName, "padding must be at most half of kernelSize")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, lIn) =
        case inShp of
          [c, l] => (true, 1, c, l)
        | [n, c, l] => (false, n, c, l)
        | _ => NnError.shapeError (opName, "expected [N, C, L] or [C, L] input")
      val lOut = poolOutputLen (opName, lIn, kernel, stride, padding, dilation, ceilMode)
      val yOutShp = if wasUnbatched then [cIn, lOut] else [nBatch, cIn, lOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val inSize = totalNc * lIn
            val outSize = totalNc * lOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                val idxArr = Array.array (outSize, ~1)
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * lIn
                      val outBase = nc * lOut
                      fun loopOut ol =
                        if ol >= lOut then ()
                        else
                          let
                            val lStart = ol * stride - padding
                            fun scanK (k, bestVal, bestIdx, found) =
                              if k >= kernel then (bestVal, bestIdx)
                              else
                                let
                                  val il = lStart + k * dilation
                                in
                                  if il < 0 orelse il >= lIn then
                                    scanK (k + 1, bestVal, bestIdx, found)
                                  else
                                    let
                                      val idx = inBase + il
                                      val v = RealVector.sub (xVec, idx)
                                    in
                                      if not found then
                                        scanK (k + 1, v, idx, true)
                                      else if Real.isNan bestVal then
                                        scanK (k + 1, bestVal, bestIdx, true)
                                      else if Real.isNan v orelse v > bestVal then
                                        scanK (k + 1, v, idx, true)
                                      else
                                        scanK (k + 1, bestVal, bestIdx, true)
                                    end
                                end
                            val (bv, bi) = scanK (0, Real.negInf, ~1, false)
                          in
                            RealArray.update (outArr, outBase + ol, bv);
                            Array.update (idxArr, outBase + ol, bi);
                            loopOut (ol + 1)
                          end
                    in
                      loopOut 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun accum i =
                      if i >= outSize then ()
                      else
                        let val idx = Array.sub (idxArr, i)
                        in
                          if idx >= 0 then
                            RealArray.update (gxArr, idx,
                              RealArray.sub (gxArr, idx) + RealVector.sub (gVec, i))
                          else ();
                          accum (i + 1)
                        end
                    val () = accum 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun maxPool1d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (maxPool1dFn opts x, (), ctx))
  }

  fun maxPool2dFn {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw),
                   dilation = (dh, dw), ceilMode : bool} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.maxPool2d"
      val () = checkFloat (opName, x)
      val () =
        if kh <= 0 orelse kw <= 0 orelse sh <= 0 orelse sw <= 0
           orelse ph < 0 orelse pw < 0 orelse dh <= 0 orelse dw <= 0 then
          NnError.argError (opName, "invalid pool kernel/stride/padding/dilation")
        else if ph > kh div 2 orelse pw > kw div 2 then
          NnError.argError (opName, "padding must be at most half of kernelSize")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val hOut = poolOutputLen (opName, hIn, kh, sh, ph, dh, ceilMode)
      val wOut = poolOutputLen (opName, wIn, kw, sw, pw, dw, ceilMode)
      val yOutShp = if wasUnbatched then [cIn, hOut, wOut] else [nBatch, cIn, hOut, wOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val hwIn = hIn * wIn
            val hwOut = hOut * wOut
            val inSize = totalNc * hwIn
            val outSize = totalNc * hwOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                val idxArr = Array.array (outSize, ~1)
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * hwIn
                      val outBase = nc * hwOut
                      fun loopH oh =
                        if oh >= hOut then ()
                        else
                          let
                            val hStart = oh * sh - ph
                            fun loopW ow =
                              if ow >= wOut then ()
                              else
                                let
                                  val wStart = ow * sw - pw
                                  fun scanH (khi, bestV, bestI, found) =
                                    if khi >= kh then (bestV, bestI)
                                    else
                                      let val ih = hStart + khi * dh
                                      in
                                        if ih < 0 orelse ih >= hIn then
                                          scanH (khi + 1, bestV, bestI, found)
                                        else
                                          let
                                            val rowBase = inBase + ih * wIn
                                            fun scanW (kwi, bv, bi, fnd) =
                                              if kwi >= kw then (bv, bi, fnd)
                                              else
                                                let val iw = wStart + kwi * dw
                                                in
                                                  if iw < 0 orelse iw >= wIn then
                                                    scanW (kwi + 1, bv, bi, fnd)
                                                  else
                                                    let
                                                      val idx = rowBase + iw
                                                      val v = RealVector.sub (xVec, idx)
                                                    in
                                                      if not fnd then
                                                        scanW (kwi + 1, v, idx, true)
                                                      else if Real.isNan bv then
                                                        scanW (kwi + 1, bv, bi, true)
                                                      else if Real.isNan v orelse v > bv then
                                                        scanW (kwi + 1, v, idx, true)
                                                      else
                                                        scanW (kwi + 1, bv, bi, true)
                                                    end
                                                end
                                            val (bv', bi', fnd') = scanW (0, bestV, bestI, found)
                                          in
                                            scanH (khi + 1, bv', bi', fnd')
                                          end
                                      end
                                  val (bv, bi) = scanH (0, Real.negInf, ~1, false)
                                  val oIdx = outBase + oh * wOut + ow
                                in
                                  RealArray.update (outArr, oIdx, bv);
                                  Array.update (idxArr, oIdx, bi);
                                  loopW (ow + 1)
                                end
                          in
                            loopW 0;
                            loopH (oh + 1)
                          end
                    in
                      loopH 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun accum i =
                      if i >= outSize then ()
                      else
                        let val idx = Array.sub (idxArr, i)
                        in
                          if idx >= 0 then
                            RealArray.update (gxArr, idx,
                              RealArray.sub (gxArr, idx) + RealVector.sub (gVec, i))
                          else ();
                          accum (i + 1)
                        end
                    val () = accum 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun maxPool2d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (maxPool2dFn opts x, (), ctx))
  }

  (* ---- AvgPool1d & AvgPool2d ---- *)

  fun avgPool1dFn {kernel : int, stride : int, padding : int,
                   ceilMode : bool, countIncludePad : bool} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.avgPool1d"
      val () = checkFloat (opName, x)
      val () =
        if kernel <= 0 orelse stride <= 0 orelse padding < 0 then
          NnError.argError (opName, "invalid pool kernel/stride/padding")
        else if padding > kernel div 2 then
          NnError.argError (opName, "padding must be at most half of kernelSize")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, lIn) =
        case inShp of
          [c, l] => (true, 1, c, l)
        | [n, c, l] => (false, n, c, l)
        | _ => NnError.shapeError (opName, "expected [N, C, L] or [C, L] input")
      val lOut = poolOutputLen (opName, lIn, kernel, stride, padding, 1, ceilMode)
      val yOutShp = if wasUnbatched then [cIn, lOut] else [nBatch, cIn, lOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val inSize = totalNc * lIn
            val outSize = totalNc * lOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                fun computeWindow ol =
                  let
                    val lStart = ol * stride - padding
                    val lo = Int.max (0, lStart)
                    val hi = Int.min (lIn, lStart + kernel)
                    val denom =
                      if countIncludePad then
                        Int.min (lIn + padding, lStart + kernel) - lStart
                      else
                        Int.max (1, hi - lo)
                  in
                    (lo, hi, Real.fromInt (Int.max (1, denom)))
                  end
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * lIn
                      val outBase = nc * lOut
                      fun loopOut ol =
                        if ol >= lOut then ()
                        else
                          let
                            val (lo, hi, d) = computeWindow ol
                            fun sumRange (i, acc) =
                              if i >= hi then acc
                              else sumRange (i + 1, acc + RealVector.sub (xVec, inBase + i))
                            val s = sumRange (lo, 0.0)
                          in
                            RealArray.update (outArr, outBase + ol, s / d);
                            loopOut (ol + 1)
                          end
                    in
                      loopOut 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun bwdNc nc =
                      if nc >= totalNc then ()
                      else
                        let
                          val inBase = nc * lIn
                          val outBase = nc * lOut
                          fun bwdOut ol =
                            if ol >= lOut then ()
                            else
                              let
                                val (lo, hi, d) = computeWindow ol
                                val g = RealVector.sub (gVec, outBase + ol) / d
                                fun addRange i =
                                  if i >= hi then ()
                                  else
                                    (RealArray.update (gxArr, inBase + i,
                                       RealArray.sub (gxArr, inBase + i) + g);
                                     addRange (i + 1))
                              in
                                addRange lo;
                                bwdOut (ol + 1)
                              end
                        in
                          bwdOut 0;
                          bwdNc (nc + 1)
                        end
                    val () = bwdNc 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun avgPool1d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (avgPool1dFn opts x, (), ctx))
  }

  fun avgPool2dFn {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw),
                   ceilMode : bool, countIncludePad : bool} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.avgPool2d"
      val () = checkFloat (opName, x)
      val () =
        if kh <= 0 orelse kw <= 0 orelse sh <= 0 orelse sw <= 0 orelse ph < 0 orelse pw < 0 then
          NnError.argError (opName, "invalid pool kernel/stride/padding")
        else if ph > kh div 2 orelse pw > kw div 2 then
          NnError.argError (opName, "padding must be at most half of kernelSize")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val hOut = poolOutputLen (opName, hIn, kh, sh, ph, 1, ceilMode)
      val wOut = poolOutputLen (opName, wIn, kw, sw, pw, 1, ceilMode)
      val yOutShp = if wasUnbatched then [cIn, hOut, wOut] else [nBatch, cIn, hOut, wOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val hwIn = hIn * wIn
            val hwOut = hOut * wOut
            val inSize = totalNc * hwIn
            val outSize = totalNc * hwOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                fun winBounds (oh, ow) =
                  let
                    val hs = oh * sh - ph
                    val ws = ow * sw - pw
                    val h0 = Int.max (0, hs)
                    val h1 = Int.min (hIn, hs + kh)
                    val w0 = Int.max (0, ws)
                    val w1 = Int.min (wIn, ws + kw)
                    val dInt =
                      if countIncludePad then
                        let
                          val hSpan = Int.min (hIn + ph, hs + kh) - hs
                          val wSpan = Int.min (wIn + pw, ws + kw) - ws
                        in
                          Int.max (1, hSpan * wSpan)
                        end
                      else
                        Int.max (1, (h1 - h0) * (w1 - w0))
                  in
                    (h0, h1, w0, w1, Real.fromInt dInt)
                  end
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * hwIn
                      val outBase = nc * hwOut
                      fun loopH oh =
                        if oh >= hOut then ()
                        else
                          let
                            fun loopW ow =
                              if ow >= wOut then ()
                              else
                                let
                                  val (h0, h1, w0, w1, d) = winBounds (oh, ow)
                                  fun sumH (ih, acc) =
                                    if ih >= h1 then acc
                                    else
                                      let
                                        val rowBase = inBase + ih * wIn
                                        fun sumW (iw, accW) =
                                          if iw >= w1 then accW
                                          else sumW (iw + 1, accW + RealVector.sub (xVec, rowBase + iw))
                                      in
                                        sumH (ih + 1, sumW (w0, acc))
                                      end
                                  val s = sumH (h0, 0.0)
                                in
                                  RealArray.update (outArr, outBase + oh * wOut + ow, s / d);
                                  loopW (ow + 1)
                                end
                          in
                            loopW 0;
                            loopH (oh + 1)
                          end
                    in
                      loopH 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun bwdNc nc =
                      if nc >= totalNc then ()
                      else
                        let
                          val inBase = nc * hwIn
                          val outBase = nc * hwOut
                          fun bwdH oh =
                            if oh >= hOut then ()
                            else
                              let
                                fun bwdW ow =
                                  if ow >= wOut then ()
                                  else
                                    let
                                      val (h0, h1, w0, w1, d) = winBounds (oh, ow)
                                      val g = RealVector.sub (gVec, outBase + oh * wOut + ow) / d
                                      fun addH ih =
                                        if ih >= h1 then ()
                                        else
                                          let
                                            val rowBase = inBase + ih * wIn
                                            fun addW iw =
                                              if iw >= w1 then ()
                                              else
                                                (RealArray.update (gxArr, rowBase + iw,
                                                   RealArray.sub (gxArr, rowBase + iw) + g);
                                                 addW (iw + 1))
                                          in
                                            addW w0;
                                            addH (ih + 1)
                                          end
                                    in
                                      addH h0;
                                      bwdW (ow + 1)
                                    end
                              in
                                bwdW 0;
                                bwdH (oh + 1)
                              end
                        in
                          bwdH 0;
                          bwdNc (nc + 1)
                        end
                    val () = bwdNc 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun avgPool2d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (avgPool2dFn opts x, (), ctx))
  }

  (* ---- AdaptiveAvgPool1d & AdaptiveAvgPool2d ---- *)

  fun adaptStart (i : int, inLen : int, outLen : int) : int = (i * inLen) div outLen
  fun adaptEnd (i : int, inLen : int, outLen : int) : int =
    ((i + 1) * inLen + outLen - 1) div outLen

  fun adaptiveAvgPool1dFn {outputLen : int} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.adaptiveAvgPool1d"
      val () = checkFloat (opName, x)
      val () =
        if outputLen <= 0 then NnError.argError (opName, "outputLen must be positive")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, lIn) =
        case inShp of
          [c, l] => (true, 1, c, l)
        | [n, c, l] => (false, n, c, l)
        | _ => NnError.shapeError (opName, "expected [N, C, L] or [C, L] input")
      val () = if lIn <= 0 then NnError.shapeError (opName, "input spatial length must be positive") else ()
      val yOutShp = if wasUnbatched then [cIn, outputLen] else [nBatch, cIn, outputLen]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val inSize = totalNc * lIn
            val outSize = totalNc * outputLen
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * lIn
                      val outBase = nc * outputLen
                      fun loopOut ol =
                        if ol >= outputLen then ()
                        else
                          let
                            val s0 = adaptStart (ol, lIn, outputLen)
                            val s1 = adaptEnd (ol, lIn, outputLen)
                            val d = Real.fromInt (Int.max (1, s1 - s0))
                            fun sumRange (i, acc) =
                              if i >= s1 then acc
                              else sumRange (i + 1, acc + RealVector.sub (xVec, inBase + i))
                          in
                            RealArray.update (outArr, outBase + ol, sumRange (s0, 0.0) / d);
                            loopOut (ol + 1)
                          end
                    in
                      loopOut 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun bwdNc nc =
                      if nc >= totalNc then ()
                      else
                        let
                          val inBase = nc * lIn
                          val outBase = nc * outputLen
                          fun bwdOut ol =
                            if ol >= outputLen then ()
                            else
                              let
                                val s0 = adaptStart (ol, lIn, outputLen)
                                val s1 = adaptEnd (ol, lIn, outputLen)
                                val d = Real.fromInt (Int.max (1, s1 - s0))
                                val g = RealVector.sub (gVec, outBase + ol) / d
                                fun addRange i =
                                  if i >= s1 then ()
                                  else
                                    (RealArray.update (gxArr, inBase + i,
                                       RealArray.sub (gxArr, inBase + i) + g);
                                     addRange (i + 1))
                              in
                                addRange s0;
                                bwdOut (ol + 1)
                              end
                        in
                          bwdOut 0;
                          bwdNc (nc + 1)
                        end
                    val () = bwdNc 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun adaptiveAvgPool1d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (adaptiveAvgPool1dFn opts x, (), ctx))
  }

  fun adaptiveAvgPool2dFn {outputSize = (ohOut, owOut)} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.adaptiveAvgPool2d"
      val () = checkFloat (opName, x)
      val () =
        if ohOut <= 0 orelse owOut <= 0 then
          NnError.argError (opName, "outputSize must be positive")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val () =
        if hIn <= 0 orelse wIn <= 0 then
          NnError.shapeError (opName, "input spatial dims must be positive")
        else ()
      val yOutShp = if wasUnbatched then [cIn, ohOut, owOut] else [nBatch, cIn, ohOut, owOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val hwIn = hIn * wIn
            val hwOut = ohOut * owOut
            val inSize = totalNc * hwIn
            val outSize = totalNc * hwOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * hwIn
                      val outBase = nc * hwOut
                      fun loopH oh =
                        if oh >= ohOut then ()
                        else
                          let
                            val h0 = adaptStart (oh, hIn, ohOut)
                            val h1 = adaptEnd (oh, hIn, ohOut)
                            fun loopW ow =
                              if ow >= owOut then ()
                              else
                                let
                                  val w0 = adaptStart (ow, wIn, owOut)
                                  val w1 = adaptEnd (ow, wIn, owOut)
                                  val d = Real.fromInt (Int.max (1, (h1 - h0) * (w1 - w0)))
                                  fun sumH (ih, acc) =
                                    if ih >= h1 then acc
                                    else
                                      let
                                        val rowBase = inBase + ih * wIn
                                        fun sumW (iw, accW) =
                                          if iw >= w1 then accW
                                          else sumW (iw + 1, accW + RealVector.sub (xVec, rowBase + iw))
                                      in
                                        sumH (ih + 1, sumW (w0, acc))
                                      end
                                in
                                  RealArray.update (outArr, outBase + oh * owOut + ow, sumH (h0, 0.0) / d);
                                  loopW (ow + 1)
                                end
                          in
                            loopW 0;
                            loopH (oh + 1)
                          end
                    in
                      loopH 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun bwdNc nc =
                      if nc >= totalNc then ()
                      else
                        let
                          val inBase = nc * hwIn
                          val outBase = nc * hwOut
                          fun bwdH oh =
                            if oh >= ohOut then ()
                            else
                              let
                                val h0 = adaptStart (oh, hIn, ohOut)
                                val h1 = adaptEnd (oh, hIn, ohOut)
                                fun bwdW ow =
                                  if ow >= owOut then ()
                                  else
                                    let
                                      val w0 = adaptStart (ow, wIn, owOut)
                                      val w1 = adaptEnd (ow, wIn, owOut)
                                      val d = Real.fromInt (Int.max (1, (h1 - h0) * (w1 - w0)))
                                      val g = RealVector.sub (gVec, outBase + oh * owOut + ow) / d
                                      fun addH ih =
                                        if ih >= h1 then ()
                                        else
                                          let
                                            val rowBase = inBase + ih * wIn
                                            fun addW iw =
                                              if iw >= w1 then ()
                                              else
                                                (RealArray.update (gxArr, rowBase + iw,
                                                   RealArray.sub (gxArr, rowBase + iw) + g);
                                                 addW (iw + 1))
                                          in
                                            addW w0;
                                            addH (ih + 1)
                                          end
                                    in
                                      addH h0;
                                      bwdW (ow + 1)
                                    end
                              in
                                bwdW 0;
                                bwdH (oh + 1)
                              end
                        in
                          bwdH 0;
                          bwdNc (nc + 1)
                        end
                    val () = bwdNc 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun adaptiveAvgPool2d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (adaptiveAvgPool2dFn opts x, (), ctx))
  }

  (* ---- Spatial Upsampling (Nearest & Bilinear 2-D) ---- *)

  fun upsampleNearest2dFn {outputSize = (ohOut, owOut)} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.upsampleNearest2d"
      val () = checkFloat (opName, x)
      val () =
        if ohOut <= 0 orelse owOut <= 0 then
          NnError.argError (opName, "outputSize must be positive")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val () =
        if hIn <= 0 orelse wIn <= 0 then
          NnError.shapeError (opName, "input spatial dims must be positive")
        else ()
      val yOutShp = if wasUnbatched then [cIn, ohOut, owOut] else [nBatch, cIn, ohOut, owOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val hwIn = hIn * wIn
            val hwOut = ohOut * owOut
            val inSize = totalNc * hwIn
            val outSize = totalNc * hwOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                val srcH = Vector.tabulate (ohOut, fn oh => Int.min (hIn - 1, (oh * hIn) div ohOut))
                val srcW = Vector.tabulate (owOut, fn ow => Int.min (wIn - 1, (ow * wIn) div owOut))
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * hwIn
                      val outBase = nc * hwOut
                      fun loopH oh =
                        if oh >= ohOut then ()
                        else
                          let
                            val ih = Vector.sub (srcH, oh)
                            val rowIn = inBase + ih * wIn
                            val rowOut = outBase + oh * owOut
                            fun loopW ow =
                              if ow >= owOut then ()
                              else
                                (RealArray.update (outArr, rowOut + ow,
                                   RealVector.sub (xVec, rowIn + Vector.sub (srcW, ow)));
                                 loopW (ow + 1))
                          in
                            loopW 0;
                            loopH (oh + 1)
                          end
                    in
                      loopH 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun bwdNc nc =
                      if nc >= totalNc then ()
                      else
                        let
                          val inBase = nc * hwIn
                          val outBase = nc * hwOut
                          fun bwdH oh =
                            if oh >= ohOut then ()
                            else
                              let
                                val ih = Vector.sub (srcH, oh)
                                val rowIn = inBase + ih * wIn
                                val rowOut = outBase + oh * owOut
                                fun bwdW ow =
                                  if ow >= owOut then ()
                                  else
                                    let val idx = rowIn + Vector.sub (srcW, ow)
                                    in
                                      RealArray.update (gxArr, idx,
                                        RealArray.sub (gxArr, idx) + RealVector.sub (gVec, rowOut + ow));
                                      bwdW (ow + 1)
                                    end
                              in
                                bwdW 0;
                                bwdH (oh + 1)
                              end
                        in
                          bwdH 0;
                          bwdNc (nc + 1)
                        end
                    val () = bwdNc 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun upsampleNearest2d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (upsampleNearest2dFn opts x, (), ctx))
  }

  fun bilinearCoords (inLen : int, outLen : int, alignCorners : bool)
    : (int * int * real) vector =
    Vector.tabulate (outLen, fn i =>
      if inLen <= 1 orelse (alignCorners andalso outLen <= 1) then (0, 0, 0.0)
      else
        let
          val r0 =
            if alignCorners then
              Real.fromInt i * Real.fromInt (inLen - 1) / Real.fromInt (outLen - 1)
            else
              (Real.fromInt i + 0.5) * (Real.fromInt inLen / Real.fromInt outLen) - 0.5
          val r = Real.min (Real.fromInt (inLen - 1), Real.max (0.0, r0))
          val i0 = Int.max (0, Int.min (inLen - 1, Real.floor r))
          val i1 = Int.min (inLen - 1, i0 + 1)
          val alpha = r - Real.fromInt i0
        in
          (i0, i1, alpha)
        end)

  fun upsampleBilinear2dFn {outputSize = (ohOut, owOut), alignCorners : bool}
      (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnConv.upsampleBilinear2d"
      val () = checkFloat (opName, x)
      val () =
        if ohOut <= 0 orelse owOut <= 0 then
          NnError.argError (opName, "outputSize must be positive")
        else ()
      val inShp = A.shape x
      val (wasUnbatched, nBatch, cIn, hIn, wIn) =
        case inShp of
          [c, h, w] => (true, 1, c, h, w)
        | [n, c, h, w] => (false, n, c, h, w)
        | _ => NnError.shapeError (opName, "expected [N, C, H, W] or [C, H, W] input")
      val () =
        if hIn <= 0 orelse wIn <= 0 then
          NnError.shapeError (opName, "input spatial dims must be positive")
        else ()
      val yOutShp = if wasUnbatched then [cIn, ohOut, owOut] else [nBatch, cIn, ohOut, owOut]
      val () = checkAlloc (A.dtype x, yOutShp)
    in
      A.customVjp {
        forward = (fn [px] =>
          let
            val dt = Tensor.dtype px
            val totalNc = nBatch * cIn
            val hwIn = hIn * wIn
            val hwOut = ohOut * owOut
            val inSize = totalNc * hwIn
            val outSize = totalNc * hwOut
          in
            if inSize = 0 orelse outSize = 0 then
              (Tensor.zeros dt yOutShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val outArr = RealArray.array (outSize, 0.0)
                val hCoords = bilinearCoords (hIn, ohOut, alignCorners)
                val wCoords = bilinearCoords (wIn, owOut, alignCorners)
                fun loopNc nc =
                  if nc >= totalNc then ()
                  else
                    let
                      val inBase = nc * hwIn
                      val outBase = nc * hwOut
                      fun loopH oh =
                        if oh >= ohOut then ()
                        else
                          let
                            val (y0, y1, ay) = Vector.sub (hCoords, oh)
                            val wy0 = 1.0 - ay
                            val r0 = inBase + y0 * wIn
                            val r1 = inBase + y1 * wIn
                            val rowOut = outBase + oh * owOut
                            fun loopW ow =
                              if ow >= owOut then ()
                              else
                                let
                                  val (x0, x1, ax) = Vector.sub (wCoords, ow)
                                  val wx0 = 1.0 - ax
                                  val v00 = RealVector.sub (xVec, r0 + x0)
                                  val v01 = RealVector.sub (xVec, r0 + x1)
                                  val v10 = RealVector.sub (xVec, r1 + x0)
                                  val v11 = RealVector.sub (xVec, r1 + x1)
                                  val v = wy0 * (wx0 * v00 + ax * v01)
                                        + ay * (wx0 * v10 + ax * v11)
                                in
                                  RealArray.update (outArr, rowOut + ow, v);
                                  loopW (ow + 1)
                                end
                          in
                            loopW 0;
                            loopH (oh + 1)
                          end
                    in
                      loopH 0;
                      loopNc (nc + 1)
                    end
                val () = loopNc 0
                val y = fromF64Vec (dt, yOutShp, RealArray.vector outArr)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (inSize, 0.0)
                    fun addAt (idx, delta) =
                      RealArray.update (gxArr, idx, RealArray.sub (gxArr, idx) + delta)
                    fun bwdNc nc =
                      if nc >= totalNc then ()
                      else
                        let
                          val inBase = nc * hwIn
                          val outBase = nc * hwOut
                          fun bwdH oh =
                            if oh >= ohOut then ()
                            else
                              let
                                val (y0, y1, ay) = Vector.sub (hCoords, oh)
                                val wy0 = 1.0 - ay
                                val r0 = inBase + y0 * wIn
                                val r1 = inBase + y1 * wIn
                                val rowOut = outBase + oh * owOut
                                fun bwdW ow =
                                  if ow >= owOut then ()
                                  else
                                    let
                                      val (x0, x1, ax) = Vector.sub (wCoords, ow)
                                      val wx0 = 1.0 - ax
                                      val g = RealVector.sub (gVec, rowOut + ow)
                                    in
                                      addAt (r0 + x0, g * wy0 * wx0);
                                      addAt (r0 + x1, g * wy0 * ax);
                                      addAt (r1 + x0, g * ay * wx0);
                                      addAt (r1 + x1, g * ay * ax);
                                      bwdW (ow + 1)
                                    end
                              in
                                bwdW 0;
                                bwdH (oh + 1)
                              end
                        in
                          bwdH 0;
                          bwdNc (nc + 1)
                        end
                    val () = bwdNc 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun upsampleBilinear2d opts = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (upsampleBilinear2dFn opts x, (), ctx))
  }
end
