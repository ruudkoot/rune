(* Explicit ONNX graph builder DSL, symbolic proxy tracer (`trace` + `TraceOps`),
   and declarative `ParamTree` sequential exporter (`exportSequential`).

   Implements: ONNX_EXPORT *)
structure OnnxExport :> ONNX_EXPORT =
struct
  structure E = NnError
  structure D = TensorDtype

  fun dtypeIdToOnnx (did : D.dtype_id) : Onnx.data_type =
    case did of
      D.F64 => Onnx.DT_DOUBLE
    | D.F32 => Onnx.DT_FLOAT
    | D.F16 => Onnx.DT_FLOAT16
    | D.BF16 => Onnx.DT_BFLOAT16
    | D.I64 => Onnx.DT_INT64
    | D.I32 => Onnx.DT_INT32
    | D.I16 => Onnx.DT_INT16
    | D.I8 => Onnx.DT_INT8
    | D.U64 => Onnx.DT_UINT64
    | D.U32 => Onnx.DT_UINT32
    | D.U16 => Onnx.DT_UINT16
    | D.U8 => Onnx.DT_UINT8
    | D.Bool => Onnx.DT_BOOL
    | D.C64 => Onnx.DT_COMPLEX64
    | D.C128 => Onnx.DT_COMPLEX128
    | _ => E.unsupportedError ("OnnxExport", "unsupported dtype " ^ D.idName did)

  fun onnxFloatToDtypeId (dt : Onnx.data_type) : D.dtype_id =
    case dt of
      Onnx.DT_DOUBLE => D.F64
    | Onnx.DT_FLOAT => D.F32
    | Onnx.DT_FLOAT16 => D.F16
    | Onnx.DT_BFLOAT16 => D.BF16
    | _ => D.F32

  fun mkValueInfo (name : string, dt : Onnx.data_type, shp : Onnx.tensor_shape) : Onnx.value_info =
    {
      name = name,
      typeProto = SOME {
        kind = Onnx.TypeTensor {elemType = dt, shape = SOME shp},
        denotation = ""
      },
      docString = ""
    }

  (* ---- Explicit Graph Builder DSL ---- *)

  structure OnnxBuilder =
  struct
    type builder = {
      opset : int,
      modelName : string,
      inputsRev : Onnx.value_info list,
      outputsRev : Onnx.value_info list,
      initializersRev : Onnx.tensor_proto list,
      nodesRev : Onnx.node list
    }

    fun newBuilder {opset : int, modelName : string} : builder =
      let
        val () =
          if opset < 11 orelse opset > 21 then
            E.argError ("OnnxBuilder.newBuilder", "opset must be in [11, 21]")
          else ()
      in
        {
          opset = opset,
          modelName = modelName,
          inputsRev = [],
          outputsRev = [],
          initializersRev = [],
          nodesRev = []
        }
      end

    fun addInput (b : builder) {name, dataType, shape} : builder =
      {
        opset = #opset b,
        modelName = #modelName b,
        inputsRev = mkValueInfo (name, dataType, shape) :: #inputsRev b,
        outputsRev = #outputsRev b,
        initializersRev = #initializersRev b,
        nodesRev = #nodesRev b
      }

    fun addInitializer (b : builder) (name : string, dyn : DynTensor.t) : builder =
      {
        opset = #opset b,
        modelName = #modelName b,
        inputsRev = #inputsRev b,
        outputsRev = #outputsRev b,
        initializersRev = Onnx.fromDynTensor name dyn :: #initializersRev b,
        nodesRev = #nodesRev b
      }

    fun addNode (b : builder) {opType, domain, inputs, outputs, name, attributes} : builder =
      let
        val nd : Onnx.node = {
          input = inputs,
          output = outputs,
          name = name,
          opType = opType,
          domain = domain,
          attribute = attributes,
          docString = ""
        }
      in
        {
          opset = #opset b,
          modelName = #modelName b,
          inputsRev = #inputsRev b,
          outputsRev = #outputsRev b,
          initializersRev = #initializersRev b,
          nodesRev = nd :: #nodesRev b
        }
      end

    fun addOutput (b : builder) {name, dataType, shape} : builder =
      {
        opset = #opset b,
        modelName = #modelName b,
        inputsRev = #inputsRev b,
        outputsRev = mkValueInfo (name, dataType, shape) :: #outputsRev b,
        initializersRev = #initializersRev b,
        nodesRev = #nodesRev b
      }

    fun finish (b : builder) : Onnx.model =
      let
        val inits = List.rev (#initializersRev b)
        val _ =
          List.foldl (fn (tp, seen) =>
            if #name tp = "" then seen
            else if StringSet.member (seen, #name tp) then
              E.argError ("OnnxBuilder.finish", "duplicate initializer name '" ^ #name tp ^ "'")
            else StringSet.add (seen, #name tp)) StringSet.empty inits
        val g : Onnx.graph = {
          name = #modelName b,
          node = List.rev (#nodesRev b),
          initializer = inits,
          input = List.rev (#inputsRev b),
          output = List.rev (#outputsRev b),
          valueInfo = [],
          docString = ""
        }
        val m : Onnx.model = {
          irVersion = IntInf.fromInt 9,
          opsetImport = [{domain = "", version = IntInf.fromInt (#opset b)}],
          producerName = "rune-onnx-export",
          producerVersion = "1.0",
          domain = "",
          modelVersion = IntInf.fromInt 1,
          docString = "",
          graph = SOME g,
          metadataProps = []
        }
        val () = Onnx.validate NnLimits.defaultLimits m
      in
        m
      end
  end

  (* ---- Symbolic Proxy Tracer ---- *)

  type trace_ctx = {
    opset : int,
    params : (string * DynTensor.t) list,
    usedNames : StringSet.set ref,
    initsRev : Onnx.tensor_proto list ref,
    initBound : StringSet.set ref,
    nodesRev : Onnx.node list ref,
    counter : int ref
  }

  type trace_tensor = {
    name : string,
    shape : int list option,
    dtype : Onnx.data_type
  }

  fun tensorName (t : trace_tensor) : string = #name t
  fun tensorShape (t : trace_tensor) : int list option = #shape t
  fun tensorDtype (t : trace_tensor) : Onnx.data_type = #dtype t

  fun freshSymbol (ctx : trace_ctx, prefix : string) : string =
    let
      val k = ! (#counter ctx)
      val () = #counter ctx := k + 1
      val cand = prefix ^ "_" ^ Int.toString k
    in
      if StringSet.member (! (#usedNames ctx), cand) then freshSymbol (ctx, prefix)
      else (#usedNames ctx := StringSet.add (! (#usedNames ctx), cand); cand)
    end

  fun attrInt (k : string, v : int) : Onnx.attribute =
    {name = k, value = Onnx.AttrInt (IntInf.fromInt v), docString = ""}

  fun attrFloat (k : string, v : real) : Onnx.attribute =
    {name = k, value = Onnx.AttrFloat v, docString = ""}

  fun attrInts (k : string, vs : int list) : Onnx.attribute =
    {name = k, value = Onnx.AttrInts (List.map IntInf.fromInt vs), docString = ""}

  fun attrString (k : string, s : string) : Onnx.attribute =
    {name = k, value = Onnx.AttrString s, docString = ""}

  fun attrTensor (k : string, dyn : DynTensor.t) : Onnx.attribute =
    {name = k, value = Onnx.AttrTensor (Onnx.fromDynTensor "" dyn), docString = ""}

  fun broadcastShapeOpt (s1Opt : int list option, s2Opt : int list option) : int list option =
    case (s1Opt, s2Opt) of
      (SOME s1, SOME s2) =>
        (SOME (Tensor.broadcastShapes (s1, s2)) handle TensorError.TensorError _ => NONE)
    | _ => NONE

  structure TraceOps =
  struct
    fun hasParam (ctx : trace_ctx) (key : string) : bool =
      List.exists (fn (k, _) => k = key) (#params ctx)

    fun param (ctx : trace_ctx) (key : string) : trace_tensor =
      case List.find (fn (k, _) => k = key) (#params ctx) of
        NONE => E.paramError ("OnnxExport.TraceOps.param", "missing parameter '" ^ key ^ "'")
      | SOME (_, dyn) =>
          let
            val initName =
              if StringSet.member (! (#initBound ctx), key) then key
              else
                let
                  val () = #usedNames ctx := StringSet.add (! (#usedNames ctx), key)
                  val () = #initBound ctx := StringSet.add (! (#initBound ctx), key)
                  val () = #initsRev ctx := Onnx.fromDynTensor key dyn :: ! (#initsRev ctx)
                in key end
          in
            {name = initName, shape = SOME (DynTensor.shape dyn), dtype = dtypeIdToOnnx (DynTensor.dtypeId dyn)}
          end

    fun const (ctx : trace_ctx) (hint : string) (dyn : DynTensor.t) : trace_tensor =
      let
        val nm = freshSymbol (ctx, hint)
        val () = #initBound ctx := StringSet.add (! (#initBound ctx), nm)
        val () = #initsRev ctx := Onnx.fromDynTensor nm dyn :: ! (#initsRev ctx)
      in
        {name = nm, shape = SOME (DynTensor.shape dyn), dtype = dtypeIdToOnnx (DynTensor.dtypeId dyn)}
      end

    fun emitMulti (ctx : trace_ctx) {opType, domain, inputs, attributes, outSpecs} : trace_tensor list =
      let
        val nodeName = freshSymbol (ctx, opType)
        val outs =
          List.map (fn (shpOpt, dt) =>
            {name = freshSymbol (ctx, opType ^ "_out"), shape = shpOpt, dtype = dt})
            outSpecs
        val nd : Onnx.node = {
          input = List.map #name inputs,
          output = List.map #name outs,
          name = nodeName,
          opType = opType,
          domain = domain,
          attribute = attributes,
          docString = ""
        }
        val () = #nodesRev ctx := nd :: ! (#nodesRev ctx)
      in
        outs
      end

    fun emit (ctx : trace_ctx) {opType, domain, inputs, attributes, outShape, outDtype} : trace_tensor =
      List.hd (emitMulti ctx {
        opType = opType, domain = domain, inputs = inputs,
        attributes = attributes, outSpecs = [(outShape, outDtype)]
      })

    fun scalarConstOf (ctx : trace_ctx) (dt : Onnx.data_type) (r : real) : trace_tensor =
      let
        val dyn =
          case dt of
            Onnx.DT_DOUBLE => DynTensor.F64 (Tensor.scalar D.f64 r)
          | Onnx.DT_FLOAT => DynTensor.F32 (Tensor.scalar D.f32 (Real32.fromLarge IEEEReal.TO_NEAREST r))
          | Onnx.DT_FLOAT16 => DynTensor.F16 (Tensor.scalar D.f16 (D.Float16.fromReal r))
          | Onnx.DT_BFLOAT16 => DynTensor.BF16 (Tensor.scalar D.bf16 (D.BFloat16.fromReal r))
          | _ => DynTensor.F64 (Tensor.scalar D.f64 r)
      in
        const ctx "scalar" dyn
      end

    fun i64VecConst (ctx : trace_ctx) (hint : string) (xs : int list) : trace_tensor =
      const ctx hint (DynTensor.I64 (Tensor.fromList D.i64 ([List.length xs], List.map Int64.fromInt xs)))

    fun add (ctx : trace_ctx) (a : trace_tensor, b : trace_tensor) : trace_tensor =
      emit ctx {opType = "Add", domain = "", inputs = [a, b], attributes = [],
                outShape = broadcastShapeOpt (#shape a, #shape b), outDtype = #dtype a}

    fun sub (ctx : trace_ctx) (a : trace_tensor, b : trace_tensor) : trace_tensor =
      emit ctx {opType = "Sub", domain = "", inputs = [a, b], attributes = [],
                outShape = broadcastShapeOpt (#shape a, #shape b), outDtype = #dtype a}

    fun mul (ctx : trace_ctx) (a : trace_tensor, b : trace_tensor) : trace_tensor =
      emit ctx {opType = "Mul", domain = "", inputs = [a, b], attributes = [],
                outShape = broadcastShapeOpt (#shape a, #shape b), outDtype = #dtype a}

    fun divOp (ctx : trace_ctx) (a : trace_tensor, b : trace_tensor) : trace_tensor =
      emit ctx {opType = "Div", domain = "", inputs = [a, b], attributes = [],
                outShape = broadcastShapeOpt (#shape a, #shape b), outDtype = #dtype a}

    fun relu (ctx : trace_ctx) (x : trace_tensor) : trace_tensor =
      emit ctx {opType = "Relu", domain = "", inputs = [x], attributes = [],
                outShape = #shape x, outDtype = #dtype x}

    fun leakyRelu (ctx : trace_ctx) {negativeSlope : real} (x : trace_tensor) : trace_tensor =
      emit ctx {opType = "LeakyRelu", domain = "", inputs = [x],
                attributes = [attrFloat ("alpha", negativeSlope)],
                outShape = #shape x, outDtype = #dtype x}

    fun sigmoid (ctx : trace_ctx) (x : trace_tensor) : trace_tensor =
      emit ctx {opType = "Sigmoid", domain = "", inputs = [x], attributes = [],
                outShape = #shape x, outDtype = #dtype x}

    fun tanh (ctx : trace_ctx) (x : trace_tensor) : trace_tensor =
      emit ctx {opType = "Tanh", domain = "", inputs = [x], attributes = [],
                outShape = #shape x, outDtype = #dtype x}

    fun gelu (ctx : trace_ctx) (x : trace_tensor) : trace_tensor =
      if #opset ctx >= 20 then
        emit ctx {opType = "Gelu", domain = "", inputs = [x], attributes = [],
                  outShape = #shape x, outDtype = #dtype x}
      else
        let
          val invSqrt2 = scalarConstOf ctx (#dtype x) 0.70710678118654752440
          val one = scalarConstOf ctx (#dtype x) 1.0
          val half = scalarConstOf ctx (#dtype x) 0.5
          val scaled = mul ctx (x, invSqrt2)
          val erfV = emit ctx {opType = "Erf", domain = "", inputs = [scaled], attributes = [],
                               outShape = #shape x, outDtype = #dtype x}
          val onePlus = add ctx (one, erfV)
        in
          mul ctx (mul ctx (x, half), onePlus)
        end

    fun silu (ctx : trace_ctx) (x : trace_tensor) : trace_tensor =
      mul ctx (x, sigmoid ctx x)

    fun softmax (ctx : trace_ctx) {axis : int} (x : trace_tensor) : trace_tensor =
      emit ctx {opType = "Softmax", domain = "", inputs = [x],
                attributes = [attrInt ("axis", axis)],
                outShape = #shape x, outDtype = #dtype x}

    fun logSoftmax (ctx : trace_ctx) {axis : int} (x : trace_tensor) : trace_tensor =
      emit ctx {opType = "LogSoftmax", domain = "", inputs = [x],
                attributes = [attrInt ("axis", axis)],
                outShape = #shape x, outDtype = #dtype x}

    fun dropout (_ : trace_ctx) (_ : real) (x : trace_tensor) : trace_tensor = x

    fun reshape (ctx : trace_ctx) (targetShape : int list) (x : trace_tensor) : trace_tensor =
      let
        val shpT = i64VecConst ctx "shape" targetShape
        val outShp =
          case #shape x of
            SOME inShp =>
              let
                fun resolveZeros ([], _) = []
                  | resolveZeros (d :: ds, i) =
                      (if d = 0 andalso i < List.length inShp then List.nth (inShp, i) else d)
                      :: resolveZeros (ds, i + 1)
                val resolved0 = resolveZeros (targetShape, 0)
                val negCount = List.length (List.filter (fn d => d = ~1) resolved0)
                val inProd = List.foldl (fn (d, a) => IntInf.* (IntInf.fromInt d, a)) (IntInf.fromInt 1) inShp
                val known = List.foldl (fn (d, a) => if d = ~1 then a else IntInf.* (IntInf.fromInt d, a)) (IntInf.fromInt 1) resolved0
              in
                if negCount = 0 then SOME resolved0
                else if negCount = 1 andalso IntInf.> (known, IntInf.fromInt 0) andalso IntInf.mod (inProd, known) = IntInf.fromInt 0 then
                  let val infD = IntInf.toInt (IntInf.div (inProd, known))
                  in SOME (List.map (fn d => if d = ~1 then infD else d) resolved0) end
                else NONE
              end
          | NONE => NONE
      in
        emit ctx {opType = "Reshape", domain = "", inputs = [x, shpT], attributes = [],
                  outShape = outShp, outDtype = #dtype x}
      end

    fun transpose (ctx : trace_ctx) (perm : int list) (x : trace_tensor) : trace_tensor =
      let
        val outShp = Option.map (fn s => List.map (fn i => List.nth (s, i)) perm) (#shape x)
      in
        emit ctx {opType = "Transpose", domain = "", inputs = [x],
                  attributes = [attrInts ("perm", perm)],
                  outShape = outShp, outDtype = #dtype x}
      end

    fun flatten (ctx : trace_ctx) {startAxis : int, endAxis : int} (x : trace_tensor) : trace_tensor =
      case #shape x of
        NONE =>
          emit ctx {opType = "Flatten", domain = "", inputs = [x],
                    attributes = [attrInt ("axis", startAxis)],
                    outShape = NONE, outDtype = #dtype x}
      | SOME shp =>
          let
            val rk = List.length shp
            val s = if startAxis < 0 then startAxis + rk else startAxis
            val e = if endAxis < 0 then endAxis + rk else endAxis
            val () =
              if s < 0 orelse e < s orelse e >= rk then
                E.argError ("OnnxExport.TraceOps.flatten", "invalid startAxis/endAxis for rank " ^ Int.toString rk)
              else ()
            val pre = List.take (shp, s)
            val mid = List.foldl (fn (d, a) => d * a) 1 (List.take (List.drop (shp, s), e - s + 1))
            val suf = List.drop (shp, e + 1)
          in
            reshape ctx (pre @ [mid] @ suf) x
          end

    fun concat (ctx : trace_ctx) {axis : int} (xs : trace_tensor list) : trace_tensor =
      let
        val x0 =
          case xs of
            [] => E.argError ("OnnxExport.TraceOps.concat", "concat requires at least 1 input tensor")
          | h :: _ => h
        val outShp =
          case #shape x0 of
            NONE => NONE
          | SOME s0 =>
              let
                val rk = List.length s0
                val ax = if axis < 0 then axis + rk else axis
                val () =
                  if ax < 0 orelse ax >= rk then
                    E.argError ("OnnxExport.TraceOps.concat", "axis out of bounds for rank " ^ Int.toString rk)
                  else ()
                val allKnown = List.all (fn t => Option.isSome (#shape t)) xs
              in
                if not allKnown then NONE
                else
                  let
                    val sumAx = List.foldl (fn (t, a) => a + List.nth (Option.valOf (#shape t), ax)) 0 xs
                  in SOME (List.tabulate (rk, fn i => if i = ax then sumAx else List.nth (s0, i))) end
              end
      in
        emit ctx {opType = "Concat", domain = "", inputs = xs,
                  attributes = [attrInt ("axis", axis)],
                  outShape = outShp, outDtype = #dtype x0}
      end

    fun split (ctx : trace_ctx) {axis : int, sizes : int list} (x : trace_tensor) : trace_tensor list =
      let
        val outSpecs =
          List.map (fn sz =>
            let
              val outShp =
                case #shape x of
                  NONE => NONE
                | SOME s =>
                    let
                      val rk = List.length s
                      val ax = if axis < 0 then axis + rk else axis
                    in SOME (List.tabulate (rk, fn i => if i = ax then sz else List.nth (s, i))) end
            in (outShp, #dtype x) end) sizes
      in
        if #opset ctx >= 13 then
          let val szT = i64VecConst ctx "split_sizes" sizes
          in
            emitMulti ctx {opType = "Split", domain = "", inputs = [x, szT],
                           attributes = [attrInt ("axis", axis)], outSpecs = outSpecs}
          end
        else
          emitMulti ctx {opType = "Split", domain = "", inputs = [x],
                         attributes = [attrInt ("axis", axis), attrInts ("split", sizes)], outSpecs = outSpecs}
      end

    fun gather (ctx : trace_ctx) {axis : int} (x : trace_tensor, idx : trace_tensor) : trace_tensor =
      let
        val outShp =
          case (#shape x, #shape idx) of
            (SOME xs, SOME is) =>
              let val rk = List.length xs
                  val ax = if axis < 0 then axis + rk else axis
              in SOME (List.take (xs, ax) @ is @ List.drop (xs, ax + 1)) end
          | _ => NONE
      in
        emit ctx {opType = "Gather", domain = "", inputs = [x, idx],
                  attributes = [attrInt ("axis", axis)],
                  outShape = outShp, outDtype = #dtype x}
      end

    fun matmul (ctx : trace_ctx) (a : trace_tensor, b : trace_tensor) : trace_tensor =
      let
        val outShp =
          case (#shape a, #shape b) of
            (SOME sa, SOME sb) =>
              let
                val r1 = List.length sa
                val r2 = List.length sb
              in
                if r1 = 2 andalso r2 = 2 then SOME [List.nth (sa, 0), List.nth (sb, 1)]
                else if r1 >= 2 andalso r2 >= 2 then
                  let
                    val batch = Tensor.broadcastShapes (List.take (sa, r1 - 2), List.take (sb, r2 - 2))
                  in SOME (batch @ [List.nth (sa, r1 - 2), List.nth (sb, r2 - 1)]) end
                else NONE
              end
          | _ => NONE
      in
        emit ctx {opType = "MatMul", domain = "", inputs = [a, b], attributes = [],
                  outShape = outShp, outDtype = #dtype a}
      end

    fun gemm (ctx : trace_ctx) {alpha, beta, transA, transB}
        (a : trace_tensor, b : trace_tensor, cOpt : trace_tensor option) : trace_tensor =
      let
        val ins = case cOpt of NONE => [a, b] | SOME c => [a, b, c]
        val outShp =
          case (#shape a, #shape b) of
            (SOME [a0, a1], SOME [b0, b1]) =>
              SOME [if transA then a1 else a0, if transB then b0 else b1]
          | _ => NONE
      in
        emit ctx {
          opType = "Gemm", domain = "", inputs = ins,
          attributes = [
            attrFloat ("alpha", alpha),
            attrFloat ("beta", beta),
            attrInt ("transA", if transA then 1 else 0),
            attrInt ("transB", if transB then 1 else 0)
          ],
          outShape = outShp, outDtype = #dtype a
        }
      end

    fun linear (ctx : trace_ctx) {weight : trace_tensor, bias : trace_tensor option}
        (x : trace_tensor) : trace_tensor =
      case #shape x of
        SOME [_, _] =>
          gemm ctx {alpha = 1.0, beta = 1.0, transA = false, transB = true} (x, weight, bias)
      | _ =>
          let
            val wT = transpose ctx [1, 0] weight
            val y0 = matmul ctx (x, wT)
          in
            case bias of NONE => y0 | SOME b => add ctx (y0, b)
          end

    fun conv1d (ctx : trace_ctx) {stride, padding, dilation, groups}
        {weight : trace_tensor, bias : trace_tensor option} (x : trace_tensor) : trace_tensor =
      let
        val ins = case bias of NONE => [x, weight] | SOME b => [x, weight, b]
        val (kLen, outC) =
          case #shape weight of
            SOME [co, _, k] => (SOME k, SOME co)
          | _ => (NONE, NONE)
        val outShp =
          case (#shape x, kLen, outC) of
            (SOME [n, _, l], SOME k, SOME co) =>
              let val effK = dilation * (k - 1) + 1
              in SOME [n, co, (l + 2 * padding - effK) div stride + 1] end
          | _ => NONE
        val attrs = [
          attrInts ("strides", [stride]),
          attrInts ("pads", [padding, padding]),
          attrInts ("dilations", [dilation]),
          attrInt ("group", groups)
        ] @ (case kLen of SOME k => [attrInts ("kernel_shape", [k])] | NONE => [])
      in
        emit ctx {opType = "Conv", domain = "", inputs = ins, attributes = attrs,
                  outShape = outShp, outDtype = #dtype x}
      end

    fun conv2d (ctx : trace_ctx) {stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw), groups}
        {weight : trace_tensor, bias : trace_tensor option} (x : trace_tensor) : trace_tensor =
      let
        val ins = case bias of NONE => [x, weight] | SOME b => [x, weight, b]
        val (kOpt, outC) =
          case #shape weight of
            SOME [co, _, kh, kw] => (SOME (kh, kw), SOME co)
          | _ => (NONE, NONE)
        val outShp =
          case (#shape x, kOpt, outC) of
            (SOME [n, _, h, w], SOME (kh, kw), SOME co) =>
              let
                val effKh = dh * (kh - 1) + 1
                val effKw = dw * (kw - 1) + 1
              in SOME [n, co, (h + 2 * ph - effKh) div sh + 1, (w + 2 * pw - effKw) div sw + 1] end
          | _ => NONE
        val attrs = [
          attrInts ("strides", [sh, sw]),
          attrInts ("pads", [ph, pw, ph, pw]),
          attrInts ("dilations", [dh, dw]),
          attrInt ("group", groups)
        ] @ (case kOpt of SOME (kh, kw) => [attrInts ("kernel_shape", [kh, kw])] | NONE => [])
      in
        emit ctx {opType = "Conv", domain = "", inputs = ins, attributes = attrs,
                  outShape = outShp, outDtype = #dtype x}
      end

    fun batchNorm2d (ctx : trace_ctx) {eps : real}
        {scale, bias, mean, var} (x : trace_tensor) : trace_tensor =
      emit ctx {
        opType = "BatchNormalization", domain = "",
        inputs = [x, scale, bias, mean, var],
        attributes = [attrFloat ("epsilon", eps)],
        outShape = #shape x, outDtype = #dtype x
      }

    fun layerNorm (ctx : trace_ctx) {normalizedShape : int list, eps : real}
        {weight : trace_tensor option, bias : trace_tensor option} (x : trace_tensor) : trace_tensor =
      let
        val normRank = List.length normalizedShape
        val axis = ~normRank
      in
        if #opset ctx >= 17 then
          let
            val scale =
              case weight of
                SOME w => w
              | NONE =>
                  let
                    val onesDyn =
                      DynTensor.cast (onnxFloatToDtypeId (#dtype x))
                        (DynTensor.F64 (Tensor.ones D.f64 normalizedShape))
                  in const ctx "ln_ones" onesDyn end
            val ins = case bias of NONE => [x, scale] | SOME b => [x, scale, b]
          in
            emit ctx {
              opType = "LayerNormalization", domain = "",
              inputs = ins,
              attributes = [attrInt ("axis", axis), attrFloat ("epsilon", eps)],
              outShape = #shape x, outDtype = #dtype x
            }
          end
        else
          let
            val rk = case #shape x of SOME s => List.length s | NONE => normRank
            val redAxes = List.tabulate (normRank, fn i => rk - normRank + i)
            val mn = emit ctx {opType = "ReduceMean", domain = "", inputs = [x],
                               attributes = [attrInts ("axes", redAxes), attrInt ("keepdims", 1)],
                               outShape = NONE, outDtype = #dtype x}
            val diff = sub ctx (x, mn)
            val sq = mul ctx (diff, diff)
            val vr = emit ctx {opType = "ReduceMean", domain = "", inputs = [sq],
                               attributes = [attrInts ("axes", redAxes), attrInt ("keepdims", 1)],
                               outShape = NONE, outDtype = #dtype x}
            val epsC = scalarConstOf ctx (#dtype x) eps
            val std = emit ctx {opType = "Sqrt", domain = "", inputs = [add ctx (vr, epsC)],
                                attributes = [], outShape = NONE, outDtype = #dtype x}
            val norm = divOp ctx (diff, std)
            val scaled = case weight of SOME w => mul ctx (norm, w) | NONE => norm
            val out = case bias of SOME b => add ctx (scaled, b) | NONE => scaled
          in
            {name = #name out, shape = #shape x, dtype = #dtype x}
          end
      end

    fun rmsNorm (ctx : trace_ctx) {normalizedShape : int list, eps : real, offset : real}
        {weight : trace_tensor option} (x : trace_tensor) : trace_tensor =
      let
        val normRank = List.length normalizedShape
        val rk = case #shape x of SOME s => List.length s | NONE => normRank
        val redAxes = List.tabulate (normRank, fn i => rk - normRank + i)
        val sq = mul ctx (x, x)
        val ms =
          if #opset ctx >= 18 then
            let val axT = i64VecConst ctx "rms_axes" redAxes
            in emit ctx {opType = "ReduceMean", domain = "", inputs = [sq, axT],
                         attributes = [attrInt ("keepdims", 1)], outShape = NONE, outDtype = #dtype x} end
          else
            emit ctx {opType = "ReduceMean", domain = "", inputs = [sq],
                      attributes = [attrInts ("axes", redAxes), attrInt ("keepdims", 1)],
                      outShape = NONE, outDtype = #dtype x}
        val epsC = scalarConstOf ctx (#dtype x) eps
        val rms = emit ctx {opType = "Sqrt", domain = "", inputs = [add ctx (ms, epsC)],
                            attributes = [], outShape = NONE, outDtype = #dtype x}
        val norm = divOp ctx (x, rms)
        val out =
          case weight of
            NONE => norm
          | SOME w =>
              let
                val effW =
                  if Real.== (offset, 0.0) then w
                  else add ctx (w, scalarConstOf ctx (#dtype x) offset)
              in mul ctx (norm, effW) end
      in
        {name = #name out, shape = #shape x, dtype = #dtype x}
      end

    fun maxPool2d (ctx : trace_ctx) {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw),
                                     dilation = (dh, dw), ceilMode} (x : trace_tensor) : trace_tensor =
      let
        val outShp =
          case #shape x of
            SOME [n, c, h, w] =>
              let
                val effKh = dh * (kh - 1) + 1
                val effKw = dw * (kw - 1) + 1
                val oh = if ceilMode then (h + 2 * ph - effKh + sh - 1) div sh + 1 else (h + 2 * ph - effKh) div sh + 1
                val ow = if ceilMode then (w + 2 * pw - effKw + sw - 1) div sw + 1 else (w + 2 * pw - effKw) div sw + 1
              in SOME [n, c, oh, ow] end
          | _ => NONE
      in
        emit ctx {
          opType = "MaxPool", domain = "", inputs = [x],
          attributes = [
            attrInts ("kernel_shape", [kh, kw]),
            attrInts ("strides", [sh, sw]),
            attrInts ("pads", [ph, pw, ph, pw]),
            attrInts ("dilations", [dh, dw]),
            attrInt ("ceil_mode", if ceilMode then 1 else 0)
          ],
          outShape = outShp, outDtype = #dtype x
        }
      end

    fun avgPool2d (ctx : trace_ctx) {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw),
                                     ceilMode, countIncludePad} (x : trace_tensor) : trace_tensor =
      let
        val outShp =
          case #shape x of
            SOME [n, c, h, w] =>
              let
                val oh = if ceilMode then (h + 2 * ph - kh + sh - 1) div sh + 1 else (h + 2 * ph - kh) div sh + 1
                val ow = if ceilMode then (w + 2 * pw - kw + sw - 1) div sw + 1 else (w + 2 * pw - kw) div sw + 1
              in SOME [n, c, oh, ow] end
          | _ => NONE
      in
        emit ctx {
          opType = "AveragePool", domain = "", inputs = [x],
          attributes = [
            attrInts ("kernel_shape", [kh, kw]),
            attrInts ("strides", [sh, sw]),
            attrInts ("pads", [ph, pw, ph, pw]),
            attrInt ("ceil_mode", if ceilMode then 1 else 0),
            attrInt ("count_include_pad", if countIncludePad then 1 else 0)
          ],
          outShape = outShp, outDtype = #dtype x
        }
      end

    fun globalAvgPool (ctx : trace_ctx) (x : trace_tensor) : trace_tensor =
      let
        val outShp =
          case #shape x of
            SOME (n :: c :: sp) => SOME (n :: c :: List.map (fn _ => 1) sp)
          | _ => NONE
      in
        emit ctx {opType = "GlobalAveragePool", domain = "", inputs = [x], attributes = [],
                  outShape = outShp, outDtype = #dtype x}
      end

    fun adaptiveAvgPool2d (ctx : trace_ctx) {outputSize = (oh, ow)} (x : trace_tensor) : trace_tensor =
      if oh <= 0 orelse ow <= 0 then
        E.argError ("OnnxExport.TraceOps.adaptiveAvgPool2d", "outputSize dimensions must be positive")
      else if oh = 1 andalso ow = 1 then globalAvgPool ctx x
      else
        case #shape x of
          SOME [_, _, h, w] =>
            if h < oh orelse w < ow then
              E.shapeError ("OnnxExport.TraceOps.adaptiveAvgPool2d",
                            "input spatial size must be >= outputSize for AdaptiveAvgPool2d export")
            else
              let
                val sh = h div oh
                val sw = w div ow
                val kh = h - (oh - 1) * sh
                val kw = w - (ow - 1) * sw
              in
                avgPool2d ctx {kernel = (kh, kw), stride = (sh, sw), padding = (0, 0),
                               ceilMode = false, countIncludePad = false} x
              end
        | _ => E.shapeError ("OnnxExport.TraceOps.adaptiveAvgPool2d",
                             "static [N, C, H, W] shape required for non-1x1 AdaptiveAvgPool2d")

    fun sdpa (ctx : trace_ctx) {scale : real option, causal : bool}
        {q : trace_tensor, k : trace_tensor, v : trace_tensor, mask : trace_tensor option}
      : trace_tensor =
      let
        val (bSz, hQ, nQ, dHead, hKv, nK, dV) =
          case (#shape q, #shape k, #shape v) of
            (SOME [b, hq, nq, d], SOME [_, hk, nk, _], SOME [_, _, _, dv]) => (b, hq, nq, d, hk, nk, dv)
          | _ => E.shapeError ("OnnxExport.TraceOps.sdpa", "expected static 4-D Q, K, V shapes [B, H, N, D]")
        val () =
          if hQ <= 0 orelse hKv <= 0 orelse dHead <= 0 orelse hQ mod hKv <> 0 then
            E.shapeError ("OnnxExport.TraceOps.sdpa", "invalid Q/KV head counts or head_dim")
          else ()
        val (kEff, vEff) =
          if hQ = hKv then (k, v)
          else
            let
              val rep = hQ div hKv
              fun repeatKv (t : trace_tensor, dimD : int, lenK : int) =
                let
                  val unsq = reshape ctx [bSz, hKv, 1, lenK, dimD] t
                  val reps = i64VecConst ctx "gqa_tile" [1, 1, rep, 1, 1]
                  val tiled = emit ctx {opType = "Tile", domain = "", inputs = [unsq, reps], attributes = [],
                                        outShape = SOME [bSz, hKv, rep, lenK, dimD], outDtype = #dtype t}
                in reshape ctx [bSz, hQ, lenK, dimD] tiled end
            in (repeatKv (k, dHead, nK), repeatKv (v, dV, nK)) end
        val kT = transpose ctx [0, 1, 3, 2] kEff
        val rawScores = matmul ctx (q, kT)
        val scVal = case scale of SOME s => s | NONE => 1.0 / Math.sqrt (Real.fromInt dHead)
        val scaledScores = mul ctx (rawScores, scalarConstOf ctx (#dtype q) scVal)
        val causalScores =
          if not causal then scaledScores
          else
            let
              val diag = nK - nQ + 1
              val cMat = Tensor.triu (Tensor.full D.f64 ([nQ, nK], ~1.0e30), diag)
              val cDyn = DynTensor.cast (onnxFloatToDtypeId (#dtype q)) (DynTensor.F64 cMat)
              val cMask = const ctx "causal_mask" cDyn
            in add ctx (scaledScores, cMask) end
        val maskedScores =
          case mask of
            NONE => causalScores
          | SOME m => add ctx (causalScores, m)
        val attn = softmax ctx {axis = ~1} maskedScores
      in
        matmul ctx (attn, vEff)
      end

    fun rope (ctx : trace_ctx) {headDim : int, base : real, posOffset : int, splitHalf : bool}
        (x : trace_tensor) : trace_tensor =
      let
        val (b, nh, sLen, hd) =
          case #shape x of
            SOME [b, nh, s, hd] => (b, nh, s, hd)
          | _ => E.shapeError ("OnnxExport.TraceOps.rope", "expected static 4-D [B, H, S, D] tensor")
        val () =
          if headDim <= 0 orelse headDim mod 2 <> 0 orelse headDim <> hd then
            E.argError ("OnnxExport.TraceOps.rope", "headDim must be positive, even, and match tensor last dim")
          else ()
        val halfD = headDim div 2
        val cosArr = RealArray.array (sLen * halfD, 0.0)
        val sinArr = RealArray.array (sLen * halfD, 0.0)
        val () =
          let
            fun doS s = if s >= sLen then () else
              let
                val pos = Real.fromInt (posOffset + s)
                fun doK k = if k >= halfD then () else
                  let
                    val invFreq = Math.pow (base, ~(Real.fromInt (2 * k)) / Real.fromInt headDim)
                    val ang = pos * invFreq
                  in
                    RealArray.update (cosArr, s * halfD + k, Math.cos ang);
                    RealArray.update (sinArr, s * halfD + k, Math.sin ang);
                    doK (k + 1)
                  end
              in doK 0; doS (s + 1) end
          in doS 0 end
        val cosT0 = Tensor.fromRealVector ([1, 1, sLen, halfD], RealArray.vector cosArr)
        val sinT0 = Tensor.fromRealVector ([1, 1, sLen, halfD], RealArray.vector sinArr)
        val targetDid = onnxFloatToDtypeId (#dtype x)
        val cosDyn = DynTensor.cast targetDid (DynTensor.F64 cosT0)
        val sinDyn = DynTensor.cast targetDid (DynTensor.F64 sinT0)
        val cosC = const ctx "rope_cos" cosDyn
        val sinC = const ctx "rope_sin" sinDyn
      in
        if splitHalf then
          (case split ctx {axis = 3, sizes = [halfD, halfD]} x of
             [x1, x2] =>
               let
                 val y1 = sub ctx (mul ctx (x1, cosC), mul ctx (x2, sinC))
                 val y2 = add ctx (mul ctx (x1, sinC), mul ctx (x2, cosC))
               in concat ctx {axis = 3} [y1, y2] end
           | _ => E.shapeError ("OnnxExport.TraceOps.rope", "splitHalf split error"))
        else
          let
            val paired = reshape ctx [b, nh, sLen, halfD, 2] x
            val (xEven, xOdd) =
              case split ctx {axis = 4, sizes = [1, 1]} paired of
                [e, o1] => (reshape ctx [b, nh, sLen, halfD] e, reshape ctx [b, nh, sLen, halfD] o1)
              | _ => E.shapeError ("OnnxExport.TraceOps.rope", "interleaved split error")
            val yEven = sub ctx (mul ctx (xEven, cosC), mul ctx (xOdd, sinC))
            val yOdd = add ctx (mul ctx (xEven, sinC), mul ctx (xOdd, cosC))
            val yE5 = reshape ctx [b, nh, sLen, halfD, 1] yEven
            val yO5 = reshape ctx [b, nh, sLen, halfD, 1] yOdd
            val stacked = concat ctx {axis = 4} [yE5, yO5]
          in
            reshape ctx [b, nh, sLen, hd] stacked
          end
      end

    fun lstm (ctx : trace_ctx) {hiddenSize : int, bidirectional : bool, batchFirst : bool}
        {wIh, wHh, bIh, bHh, wIhRev, wHhRev, bIhRev, bHhRev} (x : trace_tensor) : trace_tensor =
      let
        val () =
          if hiddenSize <= 0 then
            E.argError ("OnnxExport.TraceOps.lstm", "hiddenSize must be positive")
          else ()
        (* Repack Rune/PyTorch (i, f, g, o) gates -> ONNX (i, o, f, c) gates *)
        fun repackGates (tDyn : DynTensor.t, ax : int) : Tensor.f64 =
          let
            val t = case tDyn of DynTensor.F64 f => f | _ => DynTensor.unpackExn D.f64 (DynTensor.cast D.F64 tDyn)
          in
            case Tensor.split {axis = ax, sizes = [hiddenSize, hiddenSize, hiddenSize, hiddenSize]} t of
              [iG, fG, gG, oG] => Tensor.concat {axis = ax} [iG, oG, fG, gG]
            | _ => E.shapeError ("OnnxExport.TraceOps.lstm", "LSTM gate split mismatch")
          end
        fun packDirBias (b1Opt : DynTensor.t option, b2Opt : DynTensor.t option) : Tensor.f64 =
          let
            val b1 = case b1Opt of SOME d => repackGates (d, 0) | NONE => Tensor.zeros D.f64 [4 * hiddenSize]
            val b2 = case b2Opt of SOME d => repackGates (d, 0) | NONE => Tensor.zeros D.f64 [4 * hiddenSize]
          in Tensor.concat {axis = 0} [b1, b2] end
        val wFwd = repackGates (wIh, 0)
        val rFwd = repackGates (wHh, 0)
        val bFwd = packDirBias (bIh, bHh)
        val (wAll, rAll, bAll) =
          if bidirectional then
            let
              val wRevDyn =
                case wIhRev of
                  SOME d => d
                | NONE => E.argError ("OnnxExport.TraceOps.lstm", "bidirectional LSTM requires wIhRev")
              val rRevDyn =
                case wHhRev of
                  SOME d => d
                | NONE => E.argError ("OnnxExport.TraceOps.lstm", "bidirectional LSTM requires wHhRev")
              val wRev = repackGates (wRevDyn, 0)
              val rRev = repackGates (rRevDyn, 0)
              val bRev = packDirBias (bIhRev, bHhRev)
            in
              (Tensor.stack {axis = 0} [wFwd, wRev],
               Tensor.stack {axis = 0} [rFwd, rRev],
               Tensor.stack {axis = 0} [bFwd, bRev])
            end
          else
            (Tensor.unsqueeze (wFwd, 0), Tensor.unsqueeze (rFwd, 0), Tensor.unsqueeze (bFwd, 0))
        val targetDid = onnxFloatToDtypeId (#dtype x)
        val wT = const ctx "lstm_W" (DynTensor.cast targetDid (DynTensor.F64 wAll))
        val rT = const ctx "lstm_R" (DynTensor.cast targetDid (DynTensor.F64 rAll))
        val bT = const ctx "lstm_B" (DynTensor.cast targetDid (DynTensor.F64 bAll))
        val numDirs = if bidirectional then 2 else 1
        val xOnnx = if batchFirst then transpose ctx [1, 0, 2] x else x
        val (tLen, nB) =
          case #shape xOnnx of SOME [t, n, _] => (t, n) | _ => (1, 1)
        val yRaw =
          emit ctx {
            opType = "LSTM", domain = "",
            inputs = [xOnnx, wT, rT, bT],
            attributes = [
              attrString ("direction", if bidirectional then "bidirectional" else "forward"),
              attrInt ("hidden_size", hiddenSize)
            ],
            outShape = SOME [tLen, numDirs, nB, hiddenSize],
            outDtype = #dtype x
          }
        (* Permute [T, numDirs, N, H] -> [T, N, numDirs * H] (or [N, T, numDirs * H] if batchFirst) *)
        val yPerm = transpose ctx [0, 2, 1, 3] yRaw
        val yFlat = reshape ctx [tLen, nB, numDirs * hiddenSize] yPerm
      in
        if batchFirst then transpose ctx [1, 0, 2] yFlat else yFlat
      end
  end

  fun trace {opset : int, modelName : string}
      (fnBody : trace_ctx -> trace_tensor list -> trace_tensor list)
      (params : 'a ParamTree.t)
      (inputs : (string * DynTensor.t) list) : Onnx.model =
    let
      val () =
        if opset < 11 orelse opset > 21 then
          E.argError ("OnnxExport.trace", "opset must be in [11, 21]")
        else ()
      val inputUsed =
        List.foldl (fn ((nm, _), s) =>
          if nm = "" then E.argError ("OnnxExport.trace", "input name must be non-empty")
          else if StringSet.member (s, nm) then
            E.argError ("OnnxExport.trace", "duplicate input name '" ^ nm ^ "'")
          else StringSet.add (s, nm)) StringSet.empty inputs
      val paramList = ParamTree.toDynList params
      val used =
        ref (List.foldl (fn ((nm, _), s) => StringSet.add (s, nm)) inputUsed paramList)
      val ctx : trace_ctx = {
        opset = opset,
        params = paramList,
        usedNames = used,
        initsRev = ref [],
        initBound = ref StringSet.empty,
        nodesRev = ref [],
        counter = ref 0
      }
      val inTraceTensors =
        List.map (fn (nm, dyn) =>
          {name = nm, shape = SOME (DynTensor.shape dyn), dtype = dtypeIdToOnnx (DynTensor.dtypeId dyn)})
          inputs
      val outTraceTensors = fnBody ctx inTraceTensors

      fun toValueInfo (t : trace_tensor) : Onnx.value_info =
        let
          val shp =
            case #shape t of
              SOME s => List.map (fn d => Onnx.DimValue (IntInf.fromInt d)) s
            | NONE => []
        in
          mkValueInfo (#name t, #dtype t, shp)
        end

      val g : Onnx.graph = {
        name = modelName,
        node = List.rev (! (#nodesRev ctx)),
        initializer = List.rev (! (#initsRev ctx)),
        input = List.map toValueInfo inTraceTensors,
        output = List.map toValueInfo outTraceTensors,
        valueInfo = [],
        docString = ""
      }
      val m : Onnx.model = {
        irVersion = IntInf.fromInt 9,
        opsetImport = [{domain = "", version = IntInf.fromInt opset}],
        producerName = "rune-onnx-export",
        producerVersion = "1.0",
        domain = "",
        modelVersion = IntInf.fromInt 1,
        docString = "",
        graph = SOME g,
        metadataProps = []
      }
      val () = Onnx.validate NnLimits.defaultLimits m
    in
      m
    end

  (* ---- Declarative Sequential Exporter ---- *)

  datatype layer_spec =
      SpecLinear of {inFeatures : int, outFeatures : int, bias : bool}
    | SpecConv1d of {inChannels : int, outChannels : int, kernelSize : int,
                     stride : int, padding : int, dilation : int, groups : int, bias : bool}
    | SpecConv2d of {inChannels : int, outChannels : int, kernelSize : int * int,
                     stride : int * int, padding : int * int, dilation : int * int,
                     groups : int, bias : bool}
    | SpecBatchNorm2d of {numFeatures : int, eps : real, affine : bool,
                          runningMean : DynTensor.t, runningVar : DynTensor.t}
    | SpecLayerNorm of {normalizedShape : int list, eps : real, elementwiseAffine : bool}
    | SpecRMSNorm of {normalizedShape : int list, eps : real, elementwiseAffine : bool, offset : real}
    | SpecMaxPool2d of {kernel : int * int, stride : int * int, padding : int * int,
                        dilation : int * int, ceilMode : bool}
    | SpecAvgPool2d of {kernel : int * int, stride : int * int, padding : int * int,
                        ceilMode : bool, countIncludePad : bool}
    | SpecAdaptiveAvgPool2d of {outputSize : int * int}
    | SpecFlatten of {startAxis : int, endAxis : int}
    | SpecDropout of real
    | SpecRelu
    | SpecLeakyRelu of real
    | SpecGelu
    | SpecSilu
    | SpecSigmoid
    | SpecTanh
    | SpecSoftmax of int
    | SpecLogSoftmax of int
    | SpecResidual of layer_spec list

  fun exportSequential {opset : int, modelName : string, inputName : string,
                        inputShape : int list, dtype : Onnx.data_type}
      (specs : layer_spec list) (params : 'a ParamTree.t) : Onnx.model =
    let
      val dummyDyn =
        case dtype of
          Onnx.DT_DOUBLE => DynTensor.F64 (Tensor.zeros D.f64 inputShape)
        | Onnx.DT_FLOAT => DynTensor.F32 (Tensor.zeros D.f32 inputShape)
        | Onnx.DT_FLOAT16 => DynTensor.F16 (Tensor.zeros D.f16 inputShape)
        | Onnx.DT_BFLOAT16 => DynTensor.BF16 (Tensor.zeros D.bf16 inputShape)
        | _ => E.argError ("OnnxExport.exportSequential", "expected floating-point dtype")

      fun joinKey ("", k) = k
        | joinKey (pfx, k) = pfx ^ "." ^ k

      fun evalSpec (ctx : trace_ctx, pfx : string, spec : layer_spec, x : trace_tensor) : trace_tensor =
        case spec of
          SpecLinear {bias, ...} =>
            let
              val w = TraceOps.param ctx (joinKey (pfx, "weight"))
              val bOpt = if bias then SOME (TraceOps.param ctx (joinKey (pfx, "bias"))) else NONE
            in TraceOps.linear ctx {weight = w, bias = bOpt} x end
        | SpecConv1d {stride, padding, dilation, groups, bias, ...} =>
            let
              val w = TraceOps.param ctx (joinKey (pfx, "weight"))
              val bOpt = if bias then SOME (TraceOps.param ctx (joinKey (pfx, "bias"))) else NONE
            in TraceOps.conv1d ctx {stride = stride, padding = padding, dilation = dilation, groups = groups}
                 {weight = w, bias = bOpt} x end
        | SpecConv2d {stride, padding, dilation, groups, bias, ...} =>
            let
              val w = TraceOps.param ctx (joinKey (pfx, "weight"))
              val bOpt = if bias then SOME (TraceOps.param ctx (joinKey (pfx, "bias"))) else NONE
            in TraceOps.conv2d ctx {stride = stride, padding = padding, dilation = dilation, groups = groups}
                 {weight = w, bias = bOpt} x end
        | SpecBatchNorm2d {numFeatures, eps, affine, runningMean, runningVar} =>
            let
              val sc =
                if affine then TraceOps.param ctx (joinKey (pfx, "weight"))
                else TraceOps.const ctx "bn_ones" (DynTensor.cast (DynTensor.dtypeId runningMean) (DynTensor.F64 (Tensor.ones D.f64 [numFeatures])))
              val bs =
                if affine then TraceOps.param ctx (joinKey (pfx, "bias"))
                else TraceOps.const ctx "bn_zeros" (DynTensor.cast (DynTensor.dtypeId runningMean) (DynTensor.F64 (Tensor.zeros D.f64 [numFeatures])))
              val mn = TraceOps.const ctx (joinKey (pfx, "running_mean")) runningMean
              val vr = TraceOps.const ctx (joinKey (pfx, "running_var")) runningVar
            in TraceOps.batchNorm2d ctx {eps = eps} {scale = sc, bias = bs, mean = mn, var = vr} x end
        | SpecLayerNorm {normalizedShape, eps, elementwiseAffine} =>
            let
              val wOpt = if elementwiseAffine then SOME (TraceOps.param ctx (joinKey (pfx, "weight"))) else NONE
              val bOpt = if elementwiseAffine then SOME (TraceOps.param ctx (joinKey (pfx, "bias"))) else NONE
            in TraceOps.layerNorm ctx {normalizedShape = normalizedShape, eps = eps} {weight = wOpt, bias = bOpt} x end
        | SpecRMSNorm {normalizedShape, eps, elementwiseAffine, offset} =>
            let
              val wOpt = if elementwiseAffine then SOME (TraceOps.param ctx (joinKey (pfx, "weight"))) else NONE
            in TraceOps.rmsNorm ctx {normalizedShape = normalizedShape, eps = eps, offset = offset} {weight = wOpt} x end
        | SpecMaxPool2d cfg => TraceOps.maxPool2d ctx cfg x
        | SpecAvgPool2d cfg => TraceOps.avgPool2d ctx cfg x
        | SpecAdaptiveAvgPool2d cfg => TraceOps.adaptiveAvgPool2d ctx cfg x
        | SpecFlatten cfg => TraceOps.flatten ctx cfg x
        | SpecDropout p => TraceOps.dropout ctx p x
        | SpecRelu => TraceOps.relu ctx x
        | SpecLeakyRelu slope => TraceOps.leakyRelu ctx {negativeSlope = slope} x
        | SpecGelu => TraceOps.gelu ctx x
        | SpecSilu => TraceOps.silu ctx x
        | SpecSigmoid => TraceOps.sigmoid ctx x
        | SpecTanh => TraceOps.tanh ctx x
        | SpecSoftmax ax => TraceOps.softmax ctx {axis = ax} x
        | SpecLogSoftmax ax => TraceOps.logSoftmax ctx {axis = ax} x
        | SpecResidual innerSpecs =>
            let
              val y =
                case innerSpecs of
                  [single] =>
                    let val hasIdx0 = TraceOps.hasParam ctx (joinKey (pfx, "0.weight"))
                    in
                      if hasIdx0 then evalSeq (ctx, pfx, innerSpecs, 0, x)
                      else evalSpec (ctx, pfx, single, x)
                    end
                | _ => evalSeq (ctx, pfx, innerSpecs, 0, x)
            in
              TraceOps.add ctx (x, y)
            end

      and evalSeq (_ : trace_ctx, _ : string, [], _ : int, x : trace_tensor) : trace_tensor = x
        | evalSeq (ctx, pfx, s :: rest, idx, x) =
            let
              val subPfx = joinKey (pfx, Int.toString idx)
              val y = evalSpec (ctx, subPfx, s, x)
            in
              evalSeq (ctx, pfx, rest, idx + 1, y)
            end
    in
      trace {opset = opset, modelName = modelName}
        (fn ctx => fn [x] => [evalSeq (ctx, "", specs, 0, x)] | _ => E.argError ("OnnxExport.exportSequential", "expected 1 input"))
        params
        [(inputName, dummyDyn)]
    end
end
