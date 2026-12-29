(* libraries: test/unit random math/float tensor autograd nn nn/onnx *)
(* Black-box acceptance & parity tests for OnnxRuntime and OnnxExport:
   - Full operator coverage across OnnxRuntime.supportedOps () (>= 95 ops; all 145)
   - NnBackend #onnxEvalNode and registerCustomOp dispatch priority
   - OnnxBuilder, trace + TraceOps, and exportSequential round-tripping
     MLP, CNN (Conv2d+BN+Pool+Linear), BiLSTM, and GQA+RoPE+SwiGLU Transformer
     through OnnxOpt.optimize O2 -> Onnx.encode/decode -> OnnxRuntime.run
     matching lib/nn outputs (< 1e-12 in F64, < 1e-5 in F32). *)
structure OnnxRuntimeExportTests =
struct
  structure O = Onnx
  structure Opt = OnnxOpt
  structure RT = OnnxRuntime
  structure Ex = OnnxExport
  structure TO = Ex.TraceOps
  structure B = Ex.OnnxBuilder
  structure L = NnLimits
  structure E = NnError
  structure Be = NnBackend
  structure Layer = NnLayer
  structure Conv = NnConv
  structure Norm = NnNorm
  structure Act = NnActivation
  structure Rnn = NnRnn
  structure Att = NnAttention
  structure Tr = NnTransformer
  structure Ctx = NnContext
  structure PT = ParamTree
  structure A = Autograd
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun dynApprox (eps : real, d1 : DynTensor.t, d2 : DynTensor.t) : bool =
    DynTensor.shape d1 = DynTensor.shape d2
    andalso DynTensor.dtypeId d1 = DynTensor.dtypeId d2
    andalso
    (case (DynTensor.cast D.F64 d1, DynTensor.cast D.F64 d2) of
       (DynTensor.F64 t1, DynTensor.F64 t2) =>
         ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)
     | _ => false)

  fun vecApprox64 (eps : real, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun vecApprox32 (eps : real, t1 : T.f32, t2 : T.f32) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, Real32.toLarge a, Real32.toLarge b))
              (T.toList t1, T.toList t2)

  fun dtypeIdToOnnx (did : D.dtype_id) : O.data_type =
    case did of
      D.F32 => O.DT_FLOAT
    | D.F64 => O.DT_DOUBLE
    | D.F16 => O.DT_FLOAT16
    | D.BF16 => O.DT_BFLOAT16
    | D.I64 => O.DT_INT64
    | D.I32 => O.DT_INT32
    | D.I16 => O.DT_INT16
    | D.I8 => O.DT_INT8
    | D.U64 => O.DT_UINT64
    | D.U32 => O.DT_UINT32
    | D.U16 => O.DT_UINT16
    | D.U8 => O.DT_UINT8
    | D.Bool => O.DT_BOOL
    | _ => O.DT_UNDEFINED

  fun toOnnxShape (shp : int list) : O.tensor_shape =
    List.map (fn d => O.DimValue (IntInf.fromInt d)) shp

  fun mkVI (nm : string, dt : O.data_type, shp : int list) : O.value_info = {
    name = nm,
    typeProto = SOME {kind = O.TypeTensor {elemType = dt, shape = SOME (toOnnxShape shp)}, denotation = ""},
    docString = ""
  }

  fun attrI (nm : string, v : int) : O.attribute =
    {name = nm, value = O.AttrInt (IntInf.fromInt v), docString = ""}
  fun attrIs (nm : string, vs : int list) : O.attribute =
    {name = nm, value = O.AttrInts (List.map IntInf.fromInt vs), docString = ""}
  fun attrF (nm : string, r : real) : O.attribute =
    {name = nm, value = O.AttrFloat r, docString = ""}
  fun attrS (nm : string, s : string) : O.attribute =
    {name = nm, value = O.AttrString s, docString = ""}
  fun attrT (nm : string, d : DynTensor.t) : O.attribute =
    {name = nm, value = O.AttrTensor (O.fromDynTensor nm d), docString = ""}
  fun attrG (nm : string, g : O.graph) : O.attribute =
    {name = nm, value = O.AttrGraph g, docString = ""}

  fun f64 (shp, xs) = DynTensor.F64 (T.fromList D.f64 (shp, xs))
  fun f32 (shp, xs) = DynTensor.F32 (T.fromList D.f32 (shp, List.map (fn r => Real32.fromLarge IEEEReal.TO_NEAREST r) xs))
  fun i64 (shp, xs) = DynTensor.I64 (T.fromList D.i64 (shp, List.map Int64.fromInt xs))
  fun i32 (shp, xs) = DynTensor.I32 (T.fromList D.i32 (shp, List.map Int32.fromInt xs))
  fun i8 (shp, xs) = DynTensor.I8 (T.fromList D.i8 (shp, List.map Int8.fromInt xs))
  fun u8 (shp, xs) = DynTensor.U8 (T.fromList D.u8 (shp, List.map Word8.fromInt xs))
  fun bT (shp, xs) = DynTensor.Bool (T.fromList D.bool (shp, xs))

  val testedOpsRef : string list ref = ref []
  fun recordOp (opT : string) : unit =
    if List.exists (fn x => x = opT) (!testedOpsRef) then ()
    else testedOpsRef := opT :: !testedOpsRef

  fun runOpDom (dom : string, opT : string, attrs : O.attribute list,
                ins : (string * DynTensor.t) list, outSpecs : (string * O.data_type * int list) list)
    : DynTensor.t list =
    let
      val () = recordOp opT
      val b0 = B.newBuilder {opset = 18, modelName = "op_" ^ opT}
      val b1 = List.foldl (fn ((nm, d), b) =>
        B.addInput b {name = nm, dataType = dtypeIdToOnnx (DynTensor.dtypeId d), shape = toOnnxShape (DynTensor.shape d)})
        b0 ins
      val b2 = B.addNode b1 {
        opType = opT, domain = dom,
        inputs = List.map #1 ins,
        outputs = List.map #1 outSpecs,
        name = opT ^ "_node",
        attributes = attrs
      }
      val b3 = List.foldl (fn ((nm, dt, shp), b) =>
        B.addOutput b {name = nm, dataType = dt, shape = toOnnxShape shp})
        b2 outSpecs
      val m = B.finish b3
      val sess = RT.createSession L.defaultLimits m
      val res = RT.run sess ins
    in
      List.map #2 res
    end

  fun runOp1 (opT, attrs, ins, outDt, outShp) : DynTensor.t =
    List.hd (runOpDom ("", opT, attrs, ins, [("y", outDt, outShp)]))

  fun asF64List (d : DynTensor.t) : real list =
    T.toList (DynTensor.unpackExn D.f64 (DynTensor.cast D.F64 d))

  fun listApprox (d : DynTensor.t, expected : real list) : bool =
    let val xs = asF64List d
    in List.length xs = List.length expected
       andalso ListPair.all (fn (a, b) => approx (1e~12, a, b)) (xs, expected)
    end

  fun asBoolList (d : DynTensor.t) : bool list =
    T.toList (DynTensor.unpackExn D.bool d)

  fun testAllSupportedOps () =
    let
      val () = testedOpsRef := []

      (* ---- 1. Linear / Contraction (5) ---- *)
      val yMM = runOp1 ("MatMul", [],
        [("a", f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])),
         ("b", f64 ([3, 2], [1.0, 0.0, 0.0, 1.0, 1.0, 1.0]))],
        O.DT_DOUBLE, [2, 2])
      val yGemm = runOp1 ("Gemm", [attrF ("alpha", 0.5), attrF ("beta", 2.0), attrI ("transB", 1)],
        [("a", f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])),
         ("b", f64 ([2, 2], [1.0, 0.0, 0.0, 1.0])),
         ("c", f64 ([2], [1.0, ~1.0]))],
        O.DT_DOUBLE, [2, 2])
      val yEin = runOp1 ("Einsum", [attrS ("equation", "ij,jk->ik")],
        [("a", f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])),
         ("b", f64 ([2, 2], [2.0, 0.0, 0.0, 3.0]))],
        O.DT_DOUBLE, [2, 2])
      val yMMInt = runOp1 ("MatMulInteger", [],
        [("a", i8 ([1, 2], [3, 4])), ("b", i8 ([2, 1], [5, 6])),
         ("azp", i8 ([], [1])), ("bzp", i8 ([], [1]))],
        O.DT_INT32, [1, 1])
      val yQMM = runOp1 ("QLinearMatMul", [],
        [("a", u8 ([1, 2], [10, 20])), ("asc", f32 ([], [0.5])), ("azp", u8 ([], [0])),
         ("b", u8 ([2, 1], [2, 4])), ("bsc", f32 ([], [0.5])), ("bzp", u8 ([], [0])),
         ("ysc", f32 ([], [1.0])), ("yzp", u8 ([], [0]))],
        O.DT_UINT8, [1, 1])

      (* ---- 2. Conv / Pool / Spatial (11) ---- *)
      val x4 = f64 ([1, 1, 4, 4], List.tabulate (16, fn i => Real.fromInt (i + 1)))
      val kConv = f64 ([1, 1, 2, 2], [1.0, 0.0, 0.0, 1.0])
      val yConv = runOp1 ("Conv", [attrIs ("kernel_shape", [2, 2]), attrIs ("strides", [1, 1])],
        [("x", x4), ("w", kConv)], O.DT_DOUBLE, [1, 1, 3, 3])
      val yConvT = runOp1 ("ConvTranspose", [attrIs ("kernel_shape", [2, 2]), attrIs ("strides", [2, 2])],
        [("x", f64 ([1, 1, 2, 2], [1.0, 2.0, 3.0, 4.0])), ("w", kConv)], O.DT_DOUBLE, [1, 1, 4, 4])
      val yMaxPool = List.hd (runOpDom ("", "MaxPool",
        [attrIs ("kernel_shape", [2, 2]), attrIs ("strides", [2, 2])],
        [("x", x4)], [("y", O.DT_DOUBLE, [1, 1, 2, 2])]))
      val yAvgPool = runOp1 ("AveragePool",
        [attrIs ("kernel_shape", [2, 2]), attrIs ("strides", [2, 2])],
        [("x", x4)], O.DT_DOUBLE, [1, 1, 2, 2])
      val yGap = runOp1 ("GlobalAveragePool", [], [("x", x4)], O.DT_DOUBLE, [1, 1, 1, 1])
      val yGmp = runOp1 ("GlobalMaxPool", [], [("x", x4)], O.DT_DOUBLE, [1, 1, 1, 1])
      val yLpPool = runOp1 ("LpPool", [attrIs ("kernel_shape", [2, 2]), attrIs ("strides", [2, 2]), attrI ("p", 2)],
        [("x", f64 ([1, 1, 2, 2], [3.0, 4.0, 0.0, 0.0]))], O.DT_DOUBLE, [1, 1, 1, 1])
      val yResize = runOp1 ("Resize", [attrS ("mode", "linear")],
        [("x", f64 ([1, 1, 2, 2], [1.0, 2.0, 3.0, 4.0])),
         ("roi", f32 ([0], [])), ("scales", f32 ([0], [])),
         ("sizes", i64 ([4], [1, 1, 4, 4]))],
        O.DT_DOUBLE, [1, 1, 4, 4])
      val yS2D = runOp1 ("SpaceToDepth", [attrI ("blocksize", 2)], [("x", x4)], O.DT_DOUBLE, [1, 4, 2, 2])
      val yD2S = runOp1 ("DepthToSpace", [attrI ("blocksize", 2), attrS ("mode", "CRD")],
        [("x", yS2D)], O.DT_DOUBLE, [1, 1, 4, 4])
      val yGrid = runOp1 ("GridSample", [attrS ("mode", "bilinear"), attrI ("align_corners", 1)],
        [("x", f64 ([1, 1, 2, 2], [10.0, 20.0, 30.0, 40.0])),
         ("grid", f64 ([1, 1, 2, 2], [~1.0, ~1.0, 1.0, 1.0]))],
        O.DT_DOUBLE, [1, 1, 1, 2])

      (* ---- 3. Normalizations & Dropout (9) ---- *)
      val xNorm = f64 ([1, 2, 2, 2], [1.0, 2.0, 3.0, 4.0, 2.0, 4.0, 6.0, 8.0])
      val yBN = runOp1 ("BatchNormalization", [attrF ("epsilon", 1e~5)],
        [("x", xNorm), ("sc", f64 ([2], [1.0, 2.0])), ("bs", f64 ([2], [0.0, 1.0])),
         ("mn", f64 ([2], [2.5, 5.0])), ("vr", f64 ([2], [1.25, 5.0]))],
        O.DT_DOUBLE, [1, 2, 2, 2])
      val yLN = List.hd (runOpDom ("", "LayerNormalization", [attrI ("axis", ~1), attrF ("epsilon", 1e~5)],
        [("x", f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])),
         ("sc", f64 ([3], [1.0, 1.0, 1.0])), ("bs", f64 ([3], [0.0, 0.0, 0.0]))],
        [("y", O.DT_DOUBLE, [2, 3])]))
      val yRMS = runOp1 ("RMSNormalization", [attrI ("axis", ~1), attrF ("epsilon", 1e~5)],
        [("x", f64 ([1, 2], [3.0, 4.0])), ("sc", f64 ([2], [1.0, 1.0]))],
        O.DT_DOUBLE, [1, 2])
      val ySLN = List.hd (runOpDom ("", "SimplifiedLayerNormalization", [attrI ("axis", ~1), attrF ("epsilon", 1e~5)],
        [("x", f64 ([1, 2], [3.0, 4.0])), ("sc", f64 ([2], [1.0, 1.0]))],
        [("y", O.DT_DOUBLE, [1, 2])]))
      val ySkipLN = List.hd (runOpDom ("com.microsoft", "SkipLayerNormalization", [attrF ("epsilon", 1e~5)],
        [("a", f64 ([1, 3], [1.0, 2.0, 3.0])), ("b", f64 ([1, 3], [0.0, 0.0, 0.0])),
         ("g", f64 ([3], [1.0, 1.0, 1.0])), ("bt", f64 ([3], [0.0, 0.0, 0.0]))],
        [("y", O.DT_DOUBLE, [1, 3])]))
      val yGN = runOp1 ("GroupNormalization", [attrI ("num_groups", 2), attrF ("epsilon", 1e~5)],
        [("x", xNorm), ("sc", f64 ([2], [1.0, 1.0])), ("bs", f64 ([2], [0.0, 0.0]))],
        O.DT_DOUBLE, [1, 2, 2, 2])
      val yIN = runOp1 ("InstanceNormalization", [attrF ("epsilon", 1e~5)],
        [("x", xNorm), ("sc", f64 ([2], [1.0, 1.0])), ("bs", f64 ([2], [0.0, 0.0]))],
        O.DT_DOUBLE, [1, 2, 2, 2])
      val yLRN = runOp1 ("LRN", [attrI ("size", 3), attrF ("alpha", 0.0001), attrF ("beta", 0.75), attrF ("bias", 1.0)],
        [("x", xNorm)], O.DT_DOUBLE, [1, 2, 2, 2])
      val yDrop = List.hd (runOpDom ("", "Dropout", [],
        [("x", f64 ([2], [1.0, ~2.0]))], [("y", O.DT_DOUBLE, [2])]))

      (* ---- 4. All 18 Activations ---- *)
      val xAct = f64 ([2, 3], [~1.2, 0.0, 1.5, ~0.4, 0.8, 2.2])
      val actTable : (string * O.attribute list) list = [
        ("Relu", []), ("LeakyRelu", [attrF ("alpha", 0.2)]),
        ("Elu", [attrF ("alpha", 1.0)]), ("Selu", []), ("Celu", [attrF ("alpha", 1.0)]),
        ("Gelu", [attrS ("approximate", "none")]), ("QuickGelu", [attrF ("alpha", 1.702)]),
        ("Sigmoid", []), ("HardSigmoid", []), ("HardSwish", []),
        ("Tanh", []), ("Softplus", []), ("Softsign", []), ("Mish", []),
        ("ThresholdedRelu", [attrF ("alpha", 1.0)]),
        ("Softmax", [attrI ("axis", ~1)]), ("LogSoftmax", [attrI ("axis", ~1)])
      ]
      val actOuts = List.map (fn (opT, attrs) =>
        (opT, runOp1 (opT, attrs, [("x", xAct)], O.DT_DOUBLE, [2, 3]))) actTable
      val yPRelu = runOp1 ("PRelu", [], [("x", xAct), ("s", f64 ([3], [0.1, 0.2, 0.3]))], O.DT_DOUBLE, [2, 3])

      (* ---- 5. Elementwise Math / Logic / Bitwise w/ Broadcasting (46) ---- *)
      val xA = f64 ([2, 2], [2.0, 4.0, 6.0, 8.0])
      val xB = f64 ([1, 2], [1.0, 2.0]) (* broadcast along axis 0 *)
      val binMathOps = ["Add", "Sub", "Mul", "Div", "Pow", "Mod", "Min", "Max", "Sum", "Mean"]
      val binMathOuts = List.map (fn opT =>
        (opT, runOp1 (opT, [], [("a", xA), ("b", xB)], O.DT_DOUBLE, [2, 2]))) binMathOps
      val xUnit = f64 ([3], [0.25, 0.5, 0.75])
      val xPos = f64 ([3], [0.5, 1.5, 2.75])
      val unaryMathTable : (string * DynTensor.t) list = [
        ("Neg", xAct), ("Abs", xAct), ("Sign", xAct), ("Reciprocal", xPos),
        ("Sqrt", xPos), ("Exp", xUnit), ("Log", xPos), ("Erf", xUnit),
        ("Sin", xUnit), ("Cos", xUnit), ("Tan", xUnit),
        ("Asin", xUnit), ("Acos", xUnit), ("Atan", xUnit),
        ("Sinh", xUnit), ("Cosh", xUnit), ("Floor", xPos), ("Ceil", xPos), ("Round", xPos)
      ]
      val unaryMathOuts = List.map (fn (opT, inp) =>
        (opT, runOp1 (opT, [], [("x", inp)], O.DT_DOUBLE, DynTensor.shape inp))) unaryMathTable
      val yClip = runOp1 ("Clip", [], [("x", xAct), ("min", f64 ([], [~0.5])), ("max", f64 ([], [1.0]))],
        O.DT_DOUBLE, [2, 3])
      val yWhere = runOp1 ("Where", [],
        [("c", bT ([2, 2], [true, false, false, true])), ("a", xA), ("b", xB)],
        O.DT_DOUBLE, [2, 2])
      val cmpOps = ["Equal", "Less", "LessOrEqual", "Greater", "GreaterOrEqual"]
      val cmpOuts = List.map (fn opT =>
        (opT, runOp1 (opT, [], [("a", xA), ("b", xB)], O.DT_BOOL, [2, 2]))) cmpOps
      val b1 = bT ([2], [true, false])
      val b2 = bT ([2], [true, true])
      val logicBinOuts = List.map (fn opT =>
        (opT, runOp1 (opT, [], [("a", b1), ("b", b2)], O.DT_BOOL, [2]))) ["And", "Or", "Xor"]
      val yNot = runOp1 ("Not", [], [("a", b1)], O.DT_BOOL, [2])
      val yIsNan = runOp1 ("IsNaN", [], [("x", f64 ([2], [1.0, 0.0 / 0.0]))], O.DT_BOOL, [2])
      val yIsInf = runOp1 ("IsInf", [], [("x", f64 ([2], [1.0, 1.0 / 0.0]))], O.DT_BOOL, [2])
      val bwA = i32 ([2], [6, 3])
      val bwB = i32 ([2], [3, 5])
      val bwOuts = List.map (fn opT =>
        (opT, runOp1 (opT, [], [("a", bwA), ("b", bwB)], O.DT_INT32, [2]))) ["BitwiseAnd", "BitwiseOr", "BitwiseXor"]
      val yBwNot = runOp1 ("BitwiseNot", [], [("a", bwA)], O.DT_INT32, [2])

      (* ---- 6. Shape, Indexing & Manipulation (34) ---- *)
      val m2x3 = f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val yReshape = runOp1 ("Reshape", [], [("x", m2x3), ("s", i64 ([2], [3, 2]))], O.DT_DOUBLE, [3, 2])
      val yTrans = runOp1 ("Transpose", [attrIs ("perm", [1, 0])], [("x", m2x3)], O.DT_DOUBLE, [3, 2])
      val yUnsq = runOp1 ("Unsqueeze", [], [("x", m2x3), ("axes", i64 ([1], [0]))], O.DT_DOUBLE, [1, 2, 3])
      val ySq = runOp1 ("Squeeze", [], [("x", yUnsq), ("axes", i64 ([1], [0]))], O.DT_DOUBLE, [2, 3])
      val yFlat = runOp1 ("Flatten", [attrI ("axis", 1)], [("x", f64 ([2, 2, 2], List.tabulate (8, Real.fromInt)))],
        O.DT_DOUBLE, [2, 4])
      val yConcat = runOp1 ("Concat", [attrI ("axis", 0)], [("a", m2x3), ("b", m2x3)], O.DT_DOUBLE, [4, 3])
      val ySplit = runOpDom ("", "Split", [attrI ("axis", 1)],
        [("x", m2x3), ("sz", i64 ([2], [1, 2]))],
        [("y0", O.DT_DOUBLE, [2, 1]), ("y1", O.DT_DOUBLE, [2, 2])])
      val ySlice = runOp1 ("Slice", [],
        [("x", m2x3), ("st", i64 ([2], [0, 1])), ("en", i64 ([2], [2, 3])), ("ax", i64 ([2], [0, 1]))],
        O.DT_DOUBLE, [2, 2])
      val yGather = runOp1 ("Gather", [attrI ("axis", 0)], [("x", m2x3), ("idx", i64 ([1], [1]))],
        O.DT_DOUBLE, [1, 3])
      val yGatherEl = runOp1 ("GatherElements", [attrI ("axis", 1)],
        [("x", m2x3), ("idx", i64 ([2, 2], [2, 0, 1, 2]))], O.DT_DOUBLE, [2, 2])
      val yGatherND = runOp1 ("GatherND", [],
        [("x", m2x3), ("idx", i64 ([2, 2], [0, 1, 1, 2]))], O.DT_DOUBLE, [2])
      val yScatter = runOp1 ("Scatter", [attrI ("axis", 1)],
        [("d", f64 ([2, 3], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])),
         ("idx", i64 ([2, 1], [1, 2])), ("upd", f64 ([2, 1], [7.0, 9.0]))],
        O.DT_DOUBLE, [2, 3])
      val yScatterEl = runOp1 ("ScatterElements", [attrI ("axis", 1), attrS ("reduction", "add")],
        [("d", f64 ([2, 3], [1.0, 1.0, 1.0, 1.0, 1.0, 1.0])),
         ("idx", i64 ([2, 1], [0, 2])), ("upd", f64 ([2, 1], [5.0, 6.0]))],
        O.DT_DOUBLE, [2, 3])
      val yScatterND = runOp1 ("ScatterND", [],
        [("d", f64 ([2, 3], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])),
         ("idx", i64 ([1, 2], [1, 1])), ("upd", f64 ([1], [8.0]))],
        O.DT_DOUBLE, [2, 3])
      val yTile = runOp1 ("Tile", [], [("x", f64 ([1, 2], [1.0, 2.0])), ("r", i64 ([2], [2, 2]))],
        O.DT_DOUBLE, [2, 4])
      val yExpand = runOp1 ("Expand", [], [("x", f64 ([1, 2], [3.0, 4.0])), ("s", i64 ([2], [2, 2]))],
        O.DT_DOUBLE, [2, 2])
      val yPad = runOp1 ("Pad", [attrS ("mode", "constant")],
        [("x", f64 ([1, 2], [1.0, 2.0])), ("pads", i64 ([4], [0, 1, 0, 1])), ("c", f64 ([], [9.0]))],
        O.DT_DOUBLE, [1, 4])
      val yConst = runOp1 ("Constant", [attrT ("value", f64 ([2], [3.0, 4.0]))], [], O.DT_DOUBLE, [2])
      val yConstShape = runOp1 ("ConstantOfShape", [attrT ("value", f64 ([1], [7.0]))],
        [("s", i64 ([2], [2, 2]))], O.DT_DOUBLE, [2, 2])
      val yIdent = runOp1 ("Identity", [], [("x", m2x3)], O.DT_DOUBLE, [2, 3])
      val yShape = runOp1 ("Shape", [], [("x", m2x3)], O.DT_INT64, [2])
      val ySize = runOp1 ("Size", [], [("x", m2x3)], O.DT_INT64, [])
      val yCast = runOp1 ("Cast", [attrI ("to", O.dataTypeToInt O.DT_INT32)], [("x", f64 ([2], [1.0, 2.0]))],
        O.DT_INT32, [2])
      val yCastLike = runOp1 ("CastLike", [], [("x", f64 ([2], [1.0, 2.0])), ("t", i32 ([1], [0]))],
        O.DT_INT32, [2])
      val yRange = runOp1 ("Range", [],
        [("s", i64 ([], [0])), ("l", i64 ([], [5])), ("d", i64 ([], [2]))], O.DT_INT64, [3])
      val yOneHot = runOp1 ("OneHot", [attrI ("axis", ~1)],
        [("idx", i64 ([2], [0, 2])), ("depth", i64 ([], [3])), ("vals", f64 ([2], [0.0, 1.0]))],
        O.DT_DOUBLE, [2, 3])
      val yEye = runOp1 ("EyeLike", [attrI ("k", 0)], [("x", f64 ([2, 2], [0.0, 0.0, 0.0, 0.0]))],
        O.DT_DOUBLE, [2, 2])
      val yTrilu = runOp1 ("Trilu", [attrI ("upper", 1)],
        [("x", f64 ([2, 2], [1.0, 2.0, 3.0, 4.0]))], O.DT_DOUBLE, [2, 2])
      val yTopK = runOpDom ("", "TopK", [attrI ("axis", 0), attrI ("largest", 1), attrI ("sorted", 1)],
        [("x", f64 ([4], [1.0, 9.0, 3.0, 5.0])), ("k", i64 ([1], [2]))],
        [("vals", O.DT_DOUBLE, [2]), ("idxs", O.DT_INT64, [2])])
      val yArgMax = runOp1 ("ArgMax", [attrI ("axis", 0), attrI ("keepdims", 0)],
        [("x", f64 ([3], [1.0, 5.0, 2.0]))], O.DT_INT64, [])
      val yArgMin = runOp1 ("ArgMin", [attrI ("axis", 0), attrI ("keepdims", 0)],
        [("x", f64 ([3], [1.0, 5.0, 2.0]))], O.DT_INT64, [])
      val yNonZero = runOp1 ("NonZero", [], [("x", f64 ([3], [0.0, 2.0, 0.0]))], O.DT_INT64, [1, 1])
      val yCumSum = runOp1 ("CumSum", [], [("x", f64 ([3], [1.0, 2.0, 3.0])), ("ax", i64 ([], [0]))],
        O.DT_DOUBLE, [3])
      val yRevSeq = runOp1 ("ReverseSequence", [attrI ("time_axis", 0), attrI ("batch_axis", 1)],
        [("x", f64 ([3, 1, 1], [1.0, 2.0, 3.0])), ("lens", i64 ([1], [2]))],
        O.DT_DOUBLE, [3, 1, 1])

      (* ---- 7. All 10 Reductions ---- *)
      val redOps = [
        "ReduceSum", "ReduceMean", "ReduceMax", "ReduceMin", "ReduceProd",
        "ReduceL1", "ReduceL2", "ReduceLogSum", "ReduceLogSumExp", "ReduceSumSquare"
      ]
      val redOuts = List.map (fn opT =>
        (opT, runOp1 (opT, [attrI ("keepdims", 1)],
          [("x", f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])), ("axes", i64 ([1], [1]))],
          O.DT_DOUBLE, [2, 1]))) redOps

      (* ---- 8. Sequence & Attention (5) ---- *)
      val seqX = f64 ([2, 1, 2], [1.0, 0.0, 0.0, 1.0])
      val yRnn = List.hd (runOpDom ("", "RNN", [attrI ("hidden_size", 2)],
        [("x", seqX), ("w", f64 ([1, 2, 2], [1.0, 0.0, 0.0, 1.0])), ("r", f64 ([1, 2, 2], [0.0, 0.0, 0.0, 0.0]))],
        [("y", O.DT_DOUBLE, [2, 1, 1, 2])]))
      val yLstm = List.hd (runOpDom ("", "LSTM", [attrI ("hidden_size", 1)],
        [("x", seqX), ("w", f64 ([1, 4, 2], [0.5, 0.0, 0.5, 0.0, 0.5, 0.0, 0.5, 0.0])),
         ("r", f64 ([1, 4, 1], [0.0, 0.0, 0.0, 0.0]))],
        [("y", O.DT_DOUBLE, [2, 1, 1, 1])]))
      val yGru = List.hd (runOpDom ("", "GRU", [attrI ("hidden_size", 1)],
        [("x", seqX), ("w", f64 ([1, 3, 2], [0.5, 0.0, 0.5, 0.0, 0.5, 0.0])),
         ("r", f64 ([1, 3, 1], [0.0, 0.0, 0.0]))],
        [("y", O.DT_DOUBLE, [2, 1, 1, 1])]))
      val yAttn = runOp1 ("Attention", [attrI ("num_heads", 1)],
        [("x", f64 ([1, 2, 2], [1.0, 0.0, 0.0, 1.0])),
         ("w", f64 ([2, 6], List.tabulate (12, fn i => if i mod 3 = 0 then 1.0 else 0.0))),
         ("b", f64 ([6], List.tabulate (6, fn _ => 0.0)))],
        O.DT_DOUBLE, [1, 2, 2])
      val yRopeOp = runOp1 ("RotaryEmbedding", [attrI ("interleaved", 0)],
        [("x", f64 ([1, 1, 2, 2], [1.0, 0.0, 0.0, 1.0])),
         ("pos", i64 ([1, 2], [0, 1])),
         ("cos", f64 ([2, 1], [1.0, 0.0])),
         ("sin", f64 ([2, 1], [0.0, 1.0]))],
        O.DT_DOUBLE, [1, 1, 2, 2])

      (* ---- 9. Quantization (4) ---- *)
      val yQ = runOp1 ("QuantizeLinear", [],
        [("x", f32 ([2], [0.0, 2.0])), ("sc", f32 ([], [0.5])), ("zp", u8 ([], [10]))],
        O.DT_UINT8, [2])
      val yDQ = runOp1 ("DequantizeLinear", [],
        [("x", yQ), ("sc", f32 ([], [0.5])), ("zp", u8 ([], [10]))],
        O.DT_FLOAT, [2])
      val yDynQ = runOpDom ("", "DynamicQuantizeLinear", [],
        [("x", f32 ([3], [0.0, 1.0, 2.0]))],
        [("y", O.DT_UINT8, [3]), ("sc", O.DT_FLOAT, []), ("zp", O.DT_UINT8, [])])
      val yQConv = runOp1 ("QLinearConv", [attrIs ("kernel_shape", [1, 1])],
        [("x", u8 ([1, 1, 2, 2], [2, 4, 6, 8])), ("xsc", f32 ([], [1.0])), ("xzp", u8 ([], [0])),
         ("w", u8 ([1, 1, 1, 1], [2])), ("wsc", f32 ([], [1.0])), ("wzp", u8 ([], [0])),
         ("ysc", f32 ([], [1.0])), ("yzp", u8 ([], [0]))],
        O.DT_UINT8, [1, 1, 2, 2])

      (* ---- 10. Control Flow: If / Loop / Scan (3) ---- *)
      val thenG : O.graph = {
        name = "then_g",
        node = [{input = ["x_cf"], output = ["y_then"], name = "t1", opType = "Add", domain = "",
                 attribute = [], docString = ""}],
        initializer = [], input = [], output = [mkVI ("y_then", O.DT_DOUBLE, [2])],
        valueInfo = [], docString = ""
      }
      val elseG : O.graph = {
        name = "else_g",
        node = [{input = ["x_cf"], output = ["y_else"], name = "e1", opType = "Neg", domain = "",
                 attribute = [], docString = ""}],
        initializer = [], input = [], output = [mkVI ("y_else", O.DT_DOUBLE, [2])],
        valueInfo = [], docString = ""
      }
      (* Wrap If in a small builder graph with x_cf available *)
      val () = recordOp "If"
      val ifModel = B.finish (
        B.addOutput (
          B.addNode (
            B.addNode (
              B.addInput (
                B.addInput (B.newBuilder {opset = 18, modelName = "if_m"})
                  {name = "cond", dataType = O.DT_BOOL, shape = [O.DimValue 1]})
                {name = "x_cf", dataType = O.DT_DOUBLE, shape = [O.DimValue 2]})
              {opType = "Identity", domain = "", inputs = ["x_cf"], outputs = ["_keep"], name = "k", attributes = []})
            {opType = "If", domain = "", inputs = ["cond"], outputs = ["y"], name = "if_n",
             attributes = [
               attrG ("then_branch", {
                 name = "then_g",
                 node = [{input = ["x_cf", "x_cf"], output = ["yt"], name = "add_t", opType = "Add", domain = "", attribute = [], docString = ""}],
                 initializer = [], input = [], output = [mkVI ("yt", O.DT_DOUBLE, [2])], valueInfo = [], docString = ""
               }),
               attrG ("else_branch", {
                 name = "else_g",
                 node = [{input = ["x_cf"], output = ["ye"], name = "neg_e", opType = "Neg", domain = "", attribute = [], docString = ""}],
                 initializer = [], input = [], output = [mkVI ("ye", O.DT_DOUBLE, [2])], valueInfo = [], docString = ""
               })
             ]})
          {name = "y", dataType = O.DT_DOUBLE, shape = [O.DimValue 2]})
      val ifSess = RT.createSession L.defaultLimits ifModel
      val yIfTrue = #2 (List.hd (RT.run ifSess [("cond", bT ([1], [true])), ("x_cf", f64 ([2], [3.0, 5.0]))]))
      val yIfFalse = #2 (List.hd (RT.run ifSess [("cond", bT ([1], [false])), ("x_cf", f64 ([2], [3.0, 5.0]))]))

      (* Loop: sum 0..3 -> 6.0 *)
      val loopBody : O.graph = {
        name = "loop_body",
        node = [
          {input = ["iter"], output = ["iter_f"], name = "c_f", opType = "Cast", domain = "",
           attribute = [attrI ("to", O.dataTypeToInt O.DT_DOUBLE)], docString = ""},
          {input = ["acc", "iter_f"], output = ["acc_next"], name = "add_l", opType = "Add", domain = "",
           attribute = [], docString = ""},
          {input = ["cond_in"], output = ["cond_out"], name = "id_c", opType = "Identity", domain = "",
           attribute = [], docString = ""}
        ],
        initializer = [],
        input = [mkVI ("iter", O.DT_INT64, []), mkVI ("cond_in", O.DT_BOOL, []), mkVI ("acc", O.DT_DOUBLE, [1])],
        output = [mkVI ("cond_out", O.DT_BOOL, []), mkVI ("acc_next", O.DT_DOUBLE, [1])],
        valueInfo = [], docString = ""
      }
      val yLoop = runOp1 ("Loop", [attrG ("body", loopBody)],
        [("M", i64 ([], [4])), ("cond", bT ([], [true])), ("acc0", f64 ([1], [0.0]))],
        O.DT_DOUBLE, [1])

      (* Scan: cumulative sum over sequence [1.0, 2.0, 3.0] *)
      val scanBody : O.graph = {
        name = "scan_body",
        node = [
          {input = ["st", "el"], output = ["st_next"], name = "add_s", opType = "Add", domain = "",
           attribute = [], docString = ""},
          {input = ["st_next"], output = ["out_el"], name = "id_s", opType = "Identity", domain = "",
           attribute = [], docString = ""}
        ],
        initializer = [],
        input = [mkVI ("st", O.DT_DOUBLE, [1]), mkVI ("el", O.DT_DOUBLE, [1])],
        output = [mkVI ("st_next", O.DT_DOUBLE, [1]), mkVI ("out_el", O.DT_DOUBLE, [1])],
        valueInfo = [], docString = ""
      }
      val yScan = runOpDom ("", "Scan", [attrG ("body", scanBody), attrI ("num_scan_inputs", 1)],
        [("st0", f64 ([1], [0.0])), ("seq", f64 ([3, 1], [1.0, 2.0, 3.0]))],
        [("st_final", O.DT_DOUBLE, [1]), ("seq_out", O.DT_DOUBLE, [3, 1])])

      val allSupported = RT.supportedOps ()
      val tested = !testedOpsRef
      val missing = List.filter (fn s => not (List.exists (fn t => t = s) tested)) allSupported
    in
      check ("all supportedOps (>=95, actually all 145) exercised",
        List.length tested >= 95 andalso List.null missing);
      check ("Linear/Contraction spot checks",
        dynApprox (1e~12, yMM, f64 ([2, 2], [4.0, 5.0, 10.0, 11.0]))
        andalso dynApprox (1e~12, yGemm, f64 ([2, 2], [2.5, ~1.0, 3.5, 0.0]))
        andalso dynApprox (1e~12, yEin, f64 ([2, 2], [2.0, 6.0, 6.0, 12.0]))
        andalso listApprox (yMMInt, [23.0])
        andalso listApprox (yQMM, [25.0]));
      check ("Conv/Pool/Spatial spot checks",
        DynTensor.shape yConv = [1, 1, 3, 3]
        andalso DynTensor.shape yConvT = [1, 1, 4, 4]
        andalso listApprox (yMaxPool, [6.0, 8.0, 14.0, 16.0])
        andalso listApprox (yAvgPool, [3.5, 5.5, 11.5, 13.5])
        andalso listApprox (yGap, [8.5])
        andalso listApprox (yGmp, [16.0])
        andalso approx (1e~12, List.hd (asF64List yLpPool), 5.0)
        andalso DynTensor.shape yResize = [1, 1, 4, 4]
        andalso dynApprox (1e~12, yD2S, x4)
        andalso dynApprox (1e~12, yGrid, f64 ([1, 1, 1, 2], [10.0, 40.0])));
      check ("Norms & Activations sanity",
        DynTensor.shape yBN = [1, 2, 2, 2]
        andalso DynTensor.shape yLN = [2, 3]
        andalso dynApprox (1e~12, yRMS, f64 ([1, 2], [3.0 / Math.sqrt (12.5 + 1e~5), 4.0 / Math.sqrt (12.5 + 1e~5)]))
        andalso dynApprox (1e~12, ySLN, yRMS)
        andalso DynTensor.shape ySkipLN = [1, 3]
        andalso DynTensor.shape yGN = [1, 2, 2, 2]
        andalso DynTensor.shape yIN = [1, 2, 2, 2]
        andalso DynTensor.shape yLRN = [1, 2, 2, 2]
        andalso dynApprox (1e~12, yDrop, f64 ([2], [1.0, ~2.0]))
        andalso List.length actOuts = 17
        andalso DynTensor.shape yPRelu = [2, 3]);
      check ("Elementwise/Logic/Bitwise/Shape/Reduce/Seq/Quant sanity",
        List.length binMathOuts = 10
        andalso List.length unaryMathOuts = 19
        andalso DynTensor.shape yClip = [2, 3]
        andalso listApprox (yWhere, [2.0, 2.0, 1.0, 8.0])
        andalso List.length cmpOuts = 5
        andalso List.length logicBinOuts = 3
        andalso asBoolList yNot = [false, true]
        andalso asBoolList yIsNan = [false, true]
        andalso asBoolList yIsInf = [false, true]
        andalso List.length bwOuts = 3
        andalso DynTensor.shape yBwNot = [2]
        andalso DynTensor.shape yReshape = [3, 2]
        andalso DynTensor.shape yTrans = [3, 2]
        andalso DynTensor.shape ySq = [2, 3]
        andalso DynTensor.shape yFlat = [2, 4]
        andalso DynTensor.shape yConcat = [4, 3]
        andalso List.length ySplit = 2
        andalso DynTensor.shape ySlice = [2, 2]
        andalso DynTensor.shape yGather = [1, 3]
        andalso DynTensor.shape yGatherEl = [2, 2]
        andalso DynTensor.shape yGatherND = [2]
        andalso listApprox (yScatter, [0.0, 7.0, 0.0, 0.0, 0.0, 9.0])
        andalso listApprox (yScatterEl, [6.0, 1.0, 1.0, 1.0, 1.0, 7.0])
        andalso listApprox (yScatterND, [0.0, 0.0, 0.0, 0.0, 8.0, 0.0])
        andalso DynTensor.shape yTile = [2, 4]
        andalso DynTensor.shape yExpand = [2, 2]
        andalso listApprox (yPad, [9.0, 1.0, 2.0, 9.0])
        andalso listApprox (yConst, [3.0, 4.0])
        andalso listApprox (yConstShape, [7.0, 7.0, 7.0, 7.0])
        andalso DynTensor.shape yIdent = [2, 3]
        andalso listApprox (yShape, [2.0, 3.0])
        andalso listApprox (ySize, [6.0])
        andalso DynTensor.dtypeId yCast = D.I32
        andalso DynTensor.dtypeId yCastLike = D.I32
        andalso listApprox (yRange, [0.0, 2.0, 4.0])
        andalso listApprox (yOneHot, [1.0, 0.0, 0.0, 0.0, 0.0, 1.0])
        andalso listApprox (yEye, [1.0, 0.0, 0.0, 1.0])
        andalso listApprox (yTrilu, [1.0, 2.0, 0.0, 4.0])
        andalso listApprox (List.hd yTopK, [9.0, 5.0])
        andalso listApprox (yArgMax, [1.0])
        andalso listApprox (yArgMin, [0.0])
        andalso listApprox (yNonZero, [1.0])
        andalso listApprox (yCumSum, [1.0, 3.0, 6.0])
        andalso listApprox (yRevSeq, [2.0, 1.0, 3.0])
        andalso List.length redOuts = 10
        andalso DynTensor.shape yRnn = [2, 1, 1, 2]
        andalso DynTensor.shape yLstm = [2, 1, 1, 1]
        andalso DynTensor.shape yGru = [2, 1, 1, 1]
        andalso DynTensor.shape yAttn = [1, 2, 2]
        andalso dynApprox (1e~12, yRopeOp, f64 ([1, 1, 2, 2], [1.0, 0.0, ~1.0, 0.0]))
        andalso listApprox (yQ, [10.0, 14.0])
        andalso dynApprox (1e~5, yDQ, f32 ([2], [0.0, 2.0]))
        andalso List.length yDynQ = 3
        andalso listApprox (yQConv, [4.0, 8.0, 12.0, 16.0]));
      check ("Control flow If / Loop / Scan results",
        dynApprox (1e~12, yIfTrue, f64 ([2], [6.0, 10.0]))
        andalso dynApprox (1e~12, yIfFalse, f64 ([2], [~3.0, ~5.0]))
        andalso dynApprox (1e~12, yLoop, f64 ([1], [6.0]))
        andalso dynApprox (1e~12, List.nth (yScan, 0), f64 ([1], [6.0]))
        andalso dynApprox (1e~12, List.nth (yScan, 1), f64 ([3, 1], [1.0, 3.0, 6.0])))
    end

  fun testBackendAndCustomOp () =
    let
      val m = B.finish (
        B.addOutput (
          B.addNode (
            B.addInput (B.newBuilder {opset = 18, modelName = "custom_dispatch"})
              {name = "x", dataType = O.DT_DOUBLE, shape = [O.DimValue 2]})
            {opType = "MyCustomAdd", domain = "ai.rune.custom", inputs = ["x"], outputs = ["y"],
             name = "c1", attributes = [attrF ("offset", 10.0)]})
          {name = "y", dataType = O.DT_DOUBLE, shape = [O.DimValue 2]})

      val sessBase = RT.createSession L.defaultLimits m
      val xIn = [("x", f64 ([2], [1.0, 2.0]))]

      val beCalls = ref 0
      val mockBe : Be.backend = {
        name = "onnx-test-be",
        conv2dForward = fn _ => NONE,
        sdpaForward = fn _ => NONE,
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn {opType, domain, inputs = [d], ...} =>
          if domain = "ai.rune.custom" andalso opType = "MyCustomAdd" then
            (beCalls := !beCalls + 1;
             SOME [DynTensor.add (d, f64 ([2], [200.0, 200.0]))])
          else NONE
          | _ => NONE
      }

      val beOut = Be.withBackend mockBe (fn () =>
        #2 (List.hd (RT.run sessBase xIn)))

      val sessCustom = RT.registerCustomOp {domain = "ai.rune.custom", opType = "MyCustomAdd"}
        (fn _ => fn [d] => [DynTensor.add (d, f64 ([2], [100.0, 100.0]))]
          | _ => raise Fail "arity") sessBase

      val customOverBeOut = Be.withBackend mockBe (fn () =>
        #2 (List.hd (RT.run sessCustom xIn)))

      (* Verify OnnxRuntime Conv & Attention dispatch through NnOps -> NnBackend hooks *)
      val convCalls = ref 0
      val sdpaCalls = ref 0
      val opsHookBe : Be.backend = {
        name = "onnx-nnops-hook",
        conv2dForward = fn _ => (convCalls := !convCalls + 1; NONE),
        sdpaForward = fn _ => (sdpaCalls := !sdpaCalls + 1; NONE),
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      val () = Be.withBackend opsHookBe (fn () =>
        (ignore (runOp1 ("Conv", [attrIs ("kernel_shape", [2, 2]), attrIs ("strides", [1, 1])],
          [("x", f64 ([1, 1, 3, 3], List.tabulate (9, Real.fromInt))),
           ("w", f64 ([1, 1, 2, 2], [1.0, 0.0, 0.0, 1.0]))],
          O.DT_DOUBLE, [1, 1, 2, 2]));
         ignore (runOp1 ("Attention", [attrI ("num_heads", 1)],
          [("x", f64 ([1, 2, 2], [1.0, 0.0, 0.0, 1.0])),
           ("w", f64 ([2, 6], List.tabulate (12, fn i => if i mod 3 = 0 then 1.0 else 0.0)))],
          O.DT_DOUBLE, [1, 2, 2]))))
    in
      Expect.raises ("unregistered custom op raises UnsupportedOp",
        fn E.NnError {code = E.UnsupportedOp, ...} => true | _ => false,
        fn () => ignore (RT.run sessBase xIn));
      check ("NnBackend #onnxEvalNode invoked when no customOp registered",
        !beCalls = 1 andalso dynApprox (1e~12, beOut, f64 ([2], [201.0, 202.0])));
      check ("registerCustomOp takes priority over NnBackend #onnxEvalNode",
        !beCalls = 1 andalso dynApprox (1e~12, customOverBeOut, f64 ([2], [101.0, 102.0])));
      check ("OnnxRuntime Conv & Attention dispatch through NnOps -> NnBackend",
        !convCalls = 1 andalso !sdpaCalls = 1)
    end

  fun roundTripO2 (m : O.model) : RT.session =
    let
      val optM = Opt.optimize Opt.O2 m
      val bytes = O.encode optM
      val decM = O.decode L.defaultLimits bytes
    in
      RT.createSession L.defaultLimits decM
    end

  fun testExportParity () =
    let
      val g0 = Random.fromSeed 0wx778899AABBCCDDEE
      val evalCtx = Ctx.eval g0

      (* 1. OnnxBuilder manual graph round-trip *)
      val mBuilder = B.finish (
        B.addOutput (
          B.addNode (
            B.addNode (
              B.addInitializer (
                B.addInput (B.newBuilder {opset = 18, modelName = "builder_m"})
                  {name = "x", dataType = O.DT_DOUBLE, shape = [O.DimValue 2, O.DimValue 3]})
                ("w", f64 ([3, 2], [1.0, ~0.5, 0.25, 0.75, ~1.0, 2.0])))
              {opType = "MatMul", domain = "", inputs = ["x", "w"], outputs = ["h"], name = "mm", attributes = []})
            {opType = "Relu", domain = "", inputs = ["h"], outputs = ["y"], name = "rl", attributes = []})
          {name = "y", dataType = O.DT_DOUBLE, shape = [O.DimValue 2, O.DimValue 2]})
      val builderOut = #2 (List.hd (RT.run (roundTripO2 mBuilder)
        [("x", f64 ([2, 3], [1.0, 2.0, ~1.0, 0.5, ~1.5, 2.0]))]))

      (* 2. MLP parity via exportSequential (F64 & F32) *)
      fun mkMlpMod () = Layer.sequential [
        Layer.linear {inFeatures = 4, outFeatures = 6, bias = true},
        Act.stateless Act.gelu,
        Layer.dropout 0.2,
        Layer.linear {inFeatures = 6, outFeatures = 3, bias = true},
        Act.stateless (Act.softmax {axis = ~1})
      ]
      val mlpSpecs = [
        Ex.SpecLinear {inFeatures = 4, outFeatures = 6, bias = true},
        Ex.SpecGelu,
        Ex.SpecDropout 0.2,
        Ex.SpecLinear {inFeatures = 6, outFeatures = 3, bias = true},
        Ex.SpecSoftmax ~1
      ]
      val mlpMod64 = mkMlpMod ()
      val (pMlp64, sMlp64, g1) = #init mlpMod64 D.f64 g0
      val xMlp64 = T.fromList D.f64 ([2, 4], [0.5, ~0.3, 1.2, ~0.7, 0.1, 0.9, ~0.4, 0.6])
      val (yMlp64, _, _) = #apply mlpMod64 (PT.constVarTree pMlp64, sMlp64, evalCtx, A.const xMlp64)
      val mMlp64 = Ex.exportSequential {opset = 20, modelName = "mlp64", inputName = "x",
                                        inputShape = [2, 4], dtype = O.DT_DOUBLE} mlpSpecs pMlp64
      val rtMlp64 = DynTensor.unpackExn D.f64 (#2 (List.hd (RT.run (roundTripO2 mMlp64) [("x", DynTensor.F64 xMlp64)])))

      val mlpMod32 = mkMlpMod ()
      val (pMlp32, sMlp32, g2) = #init mlpMod32 D.f32 g1
      val xMlp32 = T.cast D.f32 xMlp64
      val (yMlp32, _, _) = #apply mlpMod32 (PT.constVarTree pMlp32, sMlp32, evalCtx, A.const xMlp32)
      val mMlp32 = Ex.exportSequential {opset = 20, modelName = "mlp32", inputName = "x",
                                        inputShape = [2, 4], dtype = O.DT_FLOAT} mlpSpecs pMlp32
      val rtMlp32 = DynTensor.unpackExn D.f32 (#2 (List.hd (RT.run (roundTripO2 mMlp32) [("x", DynTensor.F32 xMlp32)])))

      (* 3. CNN (Conv2d + BN + Pool + AdaptiveAvgPool + Flatten + Linear) parity (F64 & F32) *)
      fun mkCnnMod () = Layer.sequentialState [
        Layer.liftUnit (Conv.conv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                                     padding = (1, 1), dilation = (1, 1), groups = 1, bias = true}),
        Norm.batchNorm2d {numFeatures = 2, eps = 1e~5, momentum = 0.1, affine = true},
        Layer.liftUnit (Act.stateless Act.relu),
        Layer.liftUnit (Conv.maxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false}),
        Layer.liftUnit (Conv.adaptiveAvgPool2d {outputSize = (1, 1)}),
        Layer.liftUnit (Layer.flatten {startAxis = 1, endAxis = ~1}),
        Layer.liftUnit (Layer.linear {inFeatures = 2, outFeatures = 3, bias = true})
      ]
      val cnnMod64 = mkCnnMod ()
      val (pCnn64, sCnn64, g3) = #init cnnMod64 D.f64 g2
      val xCnn64 = T.tabulate D.f64 ([2, 1, 4, 4], fn [b, _, h, w] =>
        Real.fromInt (b * 7 + h * 4 + w - 5) * 0.15 | _ => 0.0)
      (* Run one train step so BN running stats become non-trivial *)
      val (_, sCnn64Trained, _) = #apply cnnMod64 (PT.constVarTree pCnn64, sCnn64, Ctx.train g3, A.const xCnn64)
      val (yCnn64, _, _) = #apply cnnMod64 (PT.constVarTree pCnn64, sCnn64Trained, evalCtx, A.const xCnn64)
      val bnSt64 = List.nth (sCnn64Trained, 1)
      val (bnMean64, bnVar64) =
        (DynTensor.F64 (PT.lookup (bnSt64, "running_mean")),
         DynTensor.F64 (PT.lookup (bnSt64, "running_var")))
      val cnnSpecs64 = [
        Ex.SpecConv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                       padding = (1, 1), dilation = (1, 1), groups = 1, bias = true},
        Ex.SpecBatchNorm2d {numFeatures = 2, eps = 1e~5, affine = true, runningMean = bnMean64, runningVar = bnVar64},
        Ex.SpecRelu,
        Ex.SpecMaxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false},
        Ex.SpecAdaptiveAvgPool2d {outputSize = (1, 1)},
        Ex.SpecFlatten {startAxis = 1, endAxis = ~1},
        Ex.SpecLinear {inFeatures = 2, outFeatures = 3, bias = true}
      ]
      val mCnn64 = Ex.exportSequential {opset = 18, modelName = "cnn64", inputName = "img",
                                        inputShape = [2, 1, 4, 4], dtype = O.DT_DOUBLE} cnnSpecs64 pCnn64
      val rtCnn64 = DynTensor.unpackExn D.f64 (#2 (List.hd (RT.run (roundTripO2 mCnn64) [("img", DynTensor.F64 xCnn64)])))

      val cnnMod32 = mkCnnMod ()
      val (pCnn32, sCnn32, g4) = #init cnnMod32 D.f32 g3
      val xCnn32 = T.cast D.f32 xCnn64
      val (_, sCnn32Trained, _) = #apply cnnMod32 (PT.constVarTree pCnn32, sCnn32, Ctx.train g4, A.const xCnn32)
      val (yCnn32, _, _) = #apply cnnMod32 (PT.constVarTree pCnn32, sCnn32Trained, evalCtx, A.const xCnn32)
      val bnSt32 = List.nth (sCnn32Trained, 1)
      val (bnMean32, bnVar32) =
        (DynTensor.F32 (PT.lookup (bnSt32, "running_mean")),
         DynTensor.F32 (PT.lookup (bnSt32, "running_var")))
      val cnnSpecs32 = [
        Ex.SpecConv2d {inChannels = 1, outChannels = 2, kernelSize = (3, 3), stride = (1, 1),
                       padding = (1, 1), dilation = (1, 1), groups = 1, bias = true},
        Ex.SpecBatchNorm2d {numFeatures = 2, eps = 1e~5, affine = true, runningMean = bnMean32, runningVar = bnVar32},
        Ex.SpecRelu,
        Ex.SpecMaxPool2d {kernel = (2, 2), stride = (2, 2), padding = (0, 0), dilation = (1, 1), ceilMode = false},
        Ex.SpecAdaptiveAvgPool2d {outputSize = (1, 1)},
        Ex.SpecFlatten {startAxis = 1, endAxis = ~1},
        Ex.SpecLinear {inFeatures = 2, outFeatures = 3, bias = true}
      ]
      val mCnn32 = Ex.exportSequential {opset = 18, modelName = "cnn32", inputName = "img",
                                        inputShape = [2, 1, 4, 4], dtype = O.DT_FLOAT} cnnSpecs32 pCnn32
      val rtCnn32 = DynTensor.unpackExn D.f32 (#2 (List.hd (RT.run (roundTripO2 mCnn32) [("img", DynTensor.F32 xCnn32)])))

      (* 4. BiLSTM parity via trace + TraceOps.lstm (F64) *)
      val lstmMod = Rnn.lstm {inputSize = 3, hiddenSize = 2, numLayers = 1,
                              bias = true, bidirectional = true, dropout = 0.0, batchFirst = true}
      val (pLstm64, (), g5) = #init lstmMod D.f64 g4
      val xLstm64 = T.tabulate D.f64 ([2, 3, 3], fn [b, t, d] =>
        Real.fromInt (b * 5 + t * 3 - d) * 0.2 | _ => 0.0)
      val (yLstm64, (), _) = #apply lstmMod (PT.constVarTree pLstm64, (), evalCtx, A.const xLstm64)
      val mLstm64 = Ex.trace {opset = 18, modelName = "bilstm64"} (fn ctx => fn [x] =>
        [TO.lstm ctx {hiddenSize = 2, bidirectional = true, batchFirst = true}
           {wIh = DynTensor.F64 (PT.lookup (pLstm64, "weight_ih_l0")),
            wHh = DynTensor.F64 (PT.lookup (pLstm64, "weight_hh_l0")),
            bIh = SOME (DynTensor.F64 (PT.lookup (pLstm64, "bias_ih_l0"))),
            bHh = SOME (DynTensor.F64 (PT.lookup (pLstm64, "bias_hh_l0"))),
            wIhRev = SOME (DynTensor.F64 (PT.lookup (pLstm64, "weight_ih_l0_reverse"))),
            wHhRev = SOME (DynTensor.F64 (PT.lookup (pLstm64, "weight_hh_l0_reverse"))),
            bIhRev = SOME (DynTensor.F64 (PT.lookup (pLstm64, "bias_ih_l0_reverse"))),
            bHhRev = SOME (DynTensor.F64 (PT.lookup (pLstm64, "bias_hh_l0_reverse")))} x]
        | _ => raise Fail "arity") pLstm64 [("seq", DynTensor.F64 xLstm64)]
      val rtLstm64 = DynTensor.unpackExn D.f64 (#2 (List.hd (RT.run (roundTripO2 mLstm64) [("seq", DynTensor.F64 xLstm64)])))

      (* 5. GQA + RoPE + SwiGLU Transformer parity (F64 & F32) *)
      val ropeC = Att.ropeCache {
        headDim = 2, rotaryDim = NONE, maxSeqLen = 8, base = 10000.0,
        layout = Att.SplitHalf, scaling = Att.Standard
      }
      val trCfg : Tr.layer_config = {
        dModel = 8, nHead = 4, nKvHead = 2, dimFeedforward = 6,
        dropout = 0.0, normKind = Tr.NormRms, activation = Tr.FfnSwiglu,
        preNorm = true, bias = false, eps = 1e~5, causal = true,
        slidingWindow = NONE, rope = SOME ropeC, useAlibi = false
      }
      fun mkTrMod () = Tr.transformerEncoderLayer trCfg
      val trMod64 = mkTrMod ()
      val trMod32 = mkTrMod ()

      fun traceTransformerBlock ctx [x] =
        let
          val (bSz, sLen, dMod) = (2, 3, 8)
          val (nH, nKv, hDim) = (4, 2, 2)
          val norm1 = TO.rmsNorm ctx {normalizedShape = [dMod], eps = 1e~5, offset = 0.0}
                        {weight = SOME (TO.param ctx "norm1.weight")} x
          val qProj = TO.linear ctx {weight = TO.param ctx "self_attn.q_proj.weight", bias = NONE} norm1
          val kProj = TO.linear ctx {weight = TO.param ctx "self_attn.k_proj.weight", bias = NONE} norm1
          val vProj = TO.linear ctx {weight = TO.param ctx "self_attn.v_proj.weight", bias = NONE} norm1
          val qH = TO.transpose ctx [0, 2, 1, 3] (TO.reshape ctx [bSz, sLen, nH, hDim] qProj)
          val kH = TO.transpose ctx [0, 2, 1, 3] (TO.reshape ctx [bSz, sLen, nKv, hDim] kProj)
          val vH = TO.transpose ctx [0, 2, 1, 3] (TO.reshape ctx [bSz, sLen, nKv, hDim] vProj)
          val qRot = TO.rope ctx {headDim = hDim, base = 10000.0, posOffset = 0, splitHalf = true} qH
          val kRot = TO.rope ctx {headDim = hDim, base = 10000.0, posOffset = 0, splitHalf = true} kH
          val attn = TO.sdpa ctx {scale = NONE, causal = true} {q = qRot, k = kRot, v = vH, mask = NONE}
          val merged = TO.reshape ctx [bSz, sLen, dMod] (TO.transpose ctx [0, 2, 1, 3] attn)
          val attnOut = TO.linear ctx {weight = TO.param ctx "self_attn.out_proj.weight", bias = NONE} merged
          val h1 = TO.add ctx (x, attnOut)
          val norm2 = TO.rmsNorm ctx {normalizedShape = [dMod], eps = 1e~5, offset = 0.0}
                        {weight = SOME (TO.param ctx "norm2.weight")} h1
          val ffn1 = TO.linear ctx {weight = TO.param ctx "linear1.weight", bias = NONE} norm2
          val (ff1, ff2) =
            case TO.split ctx {axis = ~1, sizes = [6, 6]} ffn1 of
              [a, b] => (a, b)
            | _ => raise Fail "swiglu split"
          val gated = TO.mul ctx (TO.silu ctx ff1, ff2)
          val ffn2 = TO.linear ctx {weight = TO.param ctx "linear2.weight", bias = NONE} gated
        in
          [TO.add ctx (h1, ffn2)]
        end
        | traceTransformerBlock _ _ = raise Fail "arity"

      val (pTr64, g6) = #init trMod64 D.f64 g5
      val xTr64 = T.tabulate D.f64 ([2, 3, 8], fn [b, s, d] =>
        Real.fromInt (b * 11 + s * 5 - d) * 0.1 | _ => 0.0)
      val (yTr64, _, _) = #apply trMod64 (PT.constVarTree pTr64, NONE, evalCtx,
        {src = A.const xTr64, mask = NONE, posOffset = 0})
      val mTr64 = Ex.trace {opset = 18, modelName = "gqa_rope_swiglu_64"}
        traceTransformerBlock pTr64 [("src", DynTensor.F64 xTr64)]
      val rtTr64 = DynTensor.unpackExn D.f64 (#2 (List.hd (RT.run (roundTripO2 mTr64) [("src", DynTensor.F64 xTr64)])))

      val (pTr32, _) = #init trMod32 D.f32 g6
      val xTr32 = T.cast D.f32 xTr64
      val (yTr32, _, _) = #apply trMod32 (PT.constVarTree pTr32, NONE, evalCtx,
        {src = A.const xTr32, mask = NONE, posOffset = 0})
      val mTr32 = Ex.trace {opset = 18, modelName = "gqa_rope_swiglu_32"}
        traceTransformerBlock pTr32 [("src", DynTensor.F32 xTr32)]
      val rtTr32 = DynTensor.unpackExn D.f32 (#2 (List.hd (RT.run (roundTripO2 mTr32) [("src", DynTensor.F32 xTr32)])))
    in
      check ("OnnxBuilder O2->encode->decode->run exact",
        dynApprox (1e~12, builderOut, f64 ([2, 2], [2.5, 0.0, 0.0, 2.625])));
      check ("MLP exportSequential parity F64 (<1e-12) & F32 (<1e-5)",
        vecApprox64 (1e~12, A.primal yMlp64, rtMlp64)
        andalso vecApprox32 (1e~5, A.primal yMlp32, rtMlp32));
      check ("CNN (Conv2d+BN+Pool+Linear) exportSequential parity F64 (<1e-12) & F32 (<1e-5)",
        vecApprox64 (1e~12, A.primal yCnn64, rtCnn64)
        andalso vecApprox32 (1e~5, A.primal yCnn32, rtCnn32));
      check ("BiLSTM trace parity F64 (<1e-12)",
        vecApprox64 (1e~12, A.primal yLstm64, rtLstm64));
      check ("GQA+RoPE+SwiGLU Transformer trace parity F64 (<1e-12) & F32 (<1e-5)",
        vecApprox64 (1e~12, A.primal yTr64, rtTr64)
        andalso vecApprox32 (1e~5, A.primal yTr32, rtTr32))
    end

  fun testEdgeRegressions () =
    let
      (* 1. Resize with positional "" optional inputs: ["x", "", "scales"] & ["x", "", "", "sizes"] *)
      val xRes = f64 ([1, 1, 2, 2], [1.0, 2.0, 3.0, 4.0])
      val mResizeScales = B.finish (
        B.addOutput (
          B.addNode (
            B.addInput (
              B.addInput (B.newBuilder {opset = 18, modelName = "resize_scales"})
                {name = "x", dataType = O.DT_DOUBLE, shape = toOnnxShape [1, 1, 2, 2]})
              {name = "scales", dataType = O.DT_FLOAT, shape = toOnnxShape [4]})
            {opType = "Resize", domain = "", inputs = ["x", "", "scales"], outputs = ["y"],
             name = "resize_s", attributes = [attrS ("mode", "nearest")]})
          {name = "y", dataType = O.DT_DOUBLE, shape = toOnnxShape [1, 1, 4, 4]})
      val yResizeScales = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mResizeScales)
        [("x", xRes), ("scales", f32 ([4], [1.0, 1.0, 2.0, 2.0]))]))

      val mResizeSizes = B.finish (
        B.addOutput (
          B.addNode (
            B.addInput (
              B.addInput (B.newBuilder {opset = 18, modelName = "resize_sizes"})
                {name = "x", dataType = O.DT_DOUBLE, shape = toOnnxShape [1, 1, 2, 2]})
              {name = "sizes", dataType = O.DT_INT64, shape = toOnnxShape [4]})
            {opType = "Resize", domain = "", inputs = ["x", "", "", "sizes"], outputs = ["y"],
             name = "resize_sz", attributes = [attrS ("mode", "linear")]})
          {name = "y", dataType = O.DT_DOUBLE, shape = toOnnxShape [1, 1, 4, 4]})
      val yResizeSizes = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mResizeSizes)
        [("x", xRes), ("sizes", i64 ([4], [1, 1, 4, 4]))]))

      (* 2. Bidirectional LSTM with sequence_lens = [3, 1] + initial_h + initial_c *)
      val xSeq = f64 ([3, 2, 2], List.tabulate (12, fn i => Real.fromInt (i + 1) * 0.1))
      val wSeq = f64 ([2, 8, 2], List.tabulate (32, fn _ => 0.25))
      val rSeq = f64 ([2, 8, 2], List.tabulate (32, fn _ => 0.1))
      val slSeq = i32 ([2], [3, 1])
      val h0Seq = f64 ([2, 2, 2], List.tabulate (8, fn _ => 0.2))
      val c0Seq = f64 ([2, 2, 2], List.tabulate (8, fn _ => 0.3))
      val mBiLstm = B.finish (
        B.addOutput (
          B.addOutput (
            B.addOutput (
              B.addNode (
                B.addInput (
                  B.addInput (
                    B.addInput (
                      B.addInput (
                        B.addInput (
                          B.addInput (B.newBuilder {opset = 18, modelName = "bilstm_seqlens"})
                            {name = "x", dataType = O.DT_DOUBLE, shape = toOnnxShape [3, 2, 2]})
                          {name = "w", dataType = O.DT_DOUBLE, shape = toOnnxShape [2, 8, 2]})
                        {name = "r", dataType = O.DT_DOUBLE, shape = toOnnxShape [2, 8, 2]})
                      {name = "seq_lens", dataType = O.DT_INT32, shape = toOnnxShape [2]})
                    {name = "h0", dataType = O.DT_DOUBLE, shape = toOnnxShape [2, 2, 2]})
                  {name = "c0", dataType = O.DT_DOUBLE, shape = toOnnxShape [2, 2, 2]})
                {opType = "LSTM", domain = "",
                 inputs = ["x", "w", "r", "", "seq_lens", "h0", "c0"],
                 outputs = ["Y", "Y_h", "Y_c"],
                 name = "lstm_n",
                 attributes = [attrI ("hidden_size", 2), attrS ("direction", "bidirectional")]})
              {name = "Y", dataType = O.DT_DOUBLE, shape = toOnnxShape [3, 2, 2, 2]})
            {name = "Y_h", dataType = O.DT_DOUBLE, shape = toOnnxShape [2, 2, 2]})
          {name = "Y_c", dataType = O.DT_DOUBLE, shape = toOnnxShape [2, 2, 2]})
      val biRes = RT.run (RT.createSession L.defaultLimits mBiLstm)
        [("x", xSeq), ("w", wSeq), ("r", rSeq), ("seq_lens", slSeq), ("h0", h0Seq), ("c0", c0Seq)]
      val yBi = #2 (List.nth (biRes, 0))
      val yhBi = #2 (List.nth (biRes, 1))
      val ycBi = #2 (List.nth (biRes, 2))
      val yBiT = DynTensor.unpackExn D.f64 yBi

      (* 3. 0-iteration Loop (M = 0) preserving float64[0, 2] scan output shape & dtype *)
      val loop0Body : O.graph = {
        name = "loop0_body",
        node = [
          {input = ["cond_in"], output = ["cond_out"], name = "id_c", opType = "Identity", domain = "",
           attribute = [], docString = ""},
          {input = ["acc"], output = ["acc_next"], name = "id_a", opType = "Identity", domain = "",
           attribute = [], docString = ""},
          {input = ["acc"], output = ["scan_el"], name = "id_s", opType = "Identity", domain = "",
           attribute = [], docString = ""}
        ],
        initializer = [],
        input = [mkVI ("iter", O.DT_INT64, []), mkVI ("cond_in", O.DT_BOOL, []), mkVI ("acc", O.DT_DOUBLE, [2])],
        output = [mkVI ("cond_out", O.DT_BOOL, []), mkVI ("acc_next", O.DT_DOUBLE, [2]), mkVI ("scan_el", O.DT_DOUBLE, [2])],
        valueInfo = [], docString = ""
      }
      val mLoop0 = B.finish (
        B.addOutput (
          B.addOutput (
            B.addNode (
              B.addInput (
                B.addInput (
                  B.addInput (B.newBuilder {opset = 18, modelName = "loop0_m"})
                    {name = "M", dataType = O.DT_INT64, shape = []})
                  {name = "cond", dataType = O.DT_BOOL, shape = []})
                {name = "acc0", dataType = O.DT_DOUBLE, shape = toOnnxShape [2]})
              {opType = "Loop", domain = "", inputs = ["M", "cond", "acc0"],
               outputs = ["acc_final", "scan_out"], name = "loop0_n",
               attributes = [attrG ("body", loop0Body)]})
            {name = "acc_final", dataType = O.DT_DOUBLE, shape = toOnnxShape [2]})
          {name = "scan_out", dataType = O.DT_DOUBLE, shape = toOnnxShape [0, 2]})
      val loop0Res = RT.run (RT.createSession L.defaultLimits mLoop0)
        [("M", i64 ([], [0])), ("cond", bT ([], [true])), ("acc0", f64 ([2], [1.25, ~2.5]))]
      val loop0Acc = #2 (List.nth (loop0Res, 0))
      val loop0Scan = #2 (List.nth (loop0Res, 1))
    in
      check ("Resize with positional empty optional inputs (scales & sizes)",
        DynTensor.shape yResizeScales = [1, 1, 4, 4]
        andalso DynTensor.shape yResizeSizes = [1, 1, 4, 4]
        andalso List.all Real.isFinite (asF64List yResizeScales)
        andalso List.all Real.isFinite (asF64List yResizeSizes));
      check ("Bidirectional LSTM with sequence_lens=[3,1] + initial_h/initial_c",
        DynTensor.shape yBi = [3, 2, 2, 2]
        andalso DynTensor.shape yhBi = [2, 2, 2]
        andalso DynTensor.shape ycBi = [2, 2, 2]
        andalso List.all Real.isFinite (T.toList yBiT)
        andalso Real.abs (T.get (yBiT, [1, 0, 1, 0])) <= 1e~12
        andalso Real.abs (T.get (yBiT, [2, 1, 1, 0])) <= 1e~12);
      check ("0-iteration Loop (M=0) preserves float64[0, 2] scan output shape & dtype",
        dynApprox (1e~12, loop0Acc, f64 ([2], [1.25, ~2.5]))
        andalso DynTensor.shape loop0Scan = [0, 2]
        andalso DynTensor.dtypeId loop0Scan = D.F64)
    end

  fun testAuditHardeningRegressions () =
    let
      fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
        | isErr _ _ = false

      val tightLim : L.limits = {
        maxProtoDepth = 4,
        maxMetadataDepth = 8,
        maxNodes = 16,
        maxTensorBytes = IntInf.fromInt 512,
        maxHeaderBytes = 4096,
        maxStringBytes = 1024,
        maxElements = IntInf.fromInt 64,
        maxEntries = 1024,
        maxRank = 8,
        maxArrayLen = 1024,
        maxTokens = 1024,
        maxMerges = 1024,
        maxKvSeqLen = 64
      }

      fun runTight (opT : string, attrs : O.attribute list,
                    ins : (string * DynTensor.t) list, outDt : O.data_type, outShp : int list) : DynTensor.t =
        let
          val b0 = B.newBuilder {opset = 18, modelName = "tight_" ^ opT}
          val b1 = List.foldl (fn ((nm, d), b) =>
            B.addInput b {name = nm, dataType = dtypeIdToOnnx (DynTensor.dtypeId d), shape = toOnnxShape (DynTensor.shape d)})
            b0 ins
          val b2 = B.addNode b1 {
            opType = opT, domain = "", inputs = List.map #1 ins, outputs = ["y"],
            name = opT ^ "_n", attributes = attrs
          }
          val m = B.finish (B.addOutput b2 {name = "y", dataType = outDt, shape = toOnnxShape outShp})
        in
          #2 (List.hd (RT.run (RT.createSession tightLim m) ins))
        end

      (* 1. Pre-allocation OOM bomb rejections *)
      val bombCos = (ignore (runTight ("ConstantOfShape", [], [("s", i64 ([1], [1000]))], O.DT_FLOAT, [0])); false)
        handle ex => isErr E.LimitExceeded ex
      val bombExp = (ignore (runTight ("Expand", [], [("x", f64 ([1], [1.0])), ("s", i64 ([1], [1000]))], O.DT_DOUBLE, [0])); false)
        handle ex => isErr E.LimitExceeded ex
      val bombTile = (ignore (runTight ("Tile", [], [("x", f64 ([2], [1.0, 2.0])), ("r", i64 ([1], [1000]))], O.DT_DOUBLE, [0])); false)
        handle ex => isErr E.LimitExceeded ex
      val bombPad = (ignore (runTight ("Pad", [], [("x", f64 ([2], [1.0, 2.0])), ("p", i64 ([2], [0, 1000]))], O.DT_DOUBLE, [0])); false)
        handle ex => isErr E.LimitExceeded ex
      val bombRange = (ignore (runTight ("Range", [], [("s", f64 ([], [0.0])), ("l", f64 ([], [1000.0])), ("d", f64 ([], [1.0]))], O.DT_DOUBLE, [0])); false)
        handle ex => isErr E.LimitExceeded ex
      val bombOh = (ignore (runTight ("OneHot", [], [("i", i64 ([1], [0])), ("d", i64 ([], [1000])), ("v", f64 ([2], [0.0, 1.0]))], O.DT_DOUBLE, [0, 0])); false)
        handle ex => isErr E.LimitExceeded ex
      val mBombResize = B.finish (
        B.addOutput (
          B.addNode (
            B.addInput (
              B.addInput (B.newBuilder {opset = 18, modelName = "bomb_resize"})
                {name = "x", dataType = O.DT_DOUBLE, shape = toOnnxShape [1, 1, 2, 2]})
              {name = "sizes", dataType = O.DT_INT64, shape = toOnnxShape [4]})
            {opType = "Resize", domain = "", inputs = ["x", "", "", "sizes"], outputs = ["y"],
             name = "rs", attributes = [attrS ("mode", "nearest")]})
          {name = "y", dataType = O.DT_DOUBLE, shape = toOnnxShape [1, 1, 0, 0]})
      val bombResize =
        (ignore (RT.run (RT.createSession tightLim mBombResize)
          [("x", f64 ([1, 1, 2, 2], [1.0, 2.0, 3.0, 4.0])), ("sizes", i64 ([4], [1, 1, 100, 100]))]); false)
        handle ex => isErr E.LimitExceeded ex

      (* Loop trip-count limit raises LimitExceeded instead of silently truncating *)
      val infLoopBody : O.graph = {
        name = "inf_loop_body",
        node = [
          {input = ["cond_in"], output = ["cond_out"], name = "id_c", opType = "Identity", domain = "", attribute = [], docString = ""},
          {input = ["acc"], output = ["acc_next"], name = "id_a", opType = "Identity", domain = "", attribute = [], docString = ""}
        ],
        initializer = [],
        input = [mkVI ("iter", O.DT_INT64, []), mkVI ("cond_in", O.DT_BOOL, []), mkVI ("acc", O.DT_DOUBLE, [1])],
        output = [mkVI ("cond_out", O.DT_BOOL, []), mkVI ("acc_next", O.DT_DOUBLE, [1])],
        valueInfo = [], docString = ""
      }
      val mBombLoop = B.finish (
        B.addOutput (
          B.addNode (
            B.addInput (
              B.addInput (
                B.addInput (B.newBuilder {opset = 18, modelName = "bomb_loop"})
                  {name = "M", dataType = O.DT_INT64, shape = []})
                {name = "cond", dataType = O.DT_BOOL, shape = []})
              {name = "acc0", dataType = O.DT_DOUBLE, shape = toOnnxShape [1]})
            {opType = "Loop", domain = "", inputs = ["M", "cond", "acc0"], outputs = ["acc_final"],
             name = "lp", attributes = [attrG ("body", infLoopBody)]})
          {name = "acc_final", dataType = O.DT_DOUBLE, shape = toOnnxShape [1]})
      val bombLoop =
        (ignore (RT.run (RT.createSession tightLim mBombLoop)
          [("M", i64 ([], [100])), ("cond", bT ([], [true])), ("acc0", f64 ([1], [1.0]))]); false)
        handle ex => isErr E.LimitExceeded ex

      (* 2. Bidirectional Expand: [3,1] expanded with [1,4] -> [3,4] *)
      val yExpBi = runOp1 ("Expand", [],
        [("x", f64 ([3, 1], [1.0, 2.0, 3.0])), ("s", i64 ([2], [1, 4]))],
        O.DT_DOUBLE, [3, 4])

      (* 3. Unidirectional Gemm rejects C=[3,2] for A=[1,2], B=[2,2] *)
      val gemmBiRej =
        (ignore (runOp1 ("Gemm", [],
          [("a", f64 ([1, 2], [1.0, 2.0])),
           ("b", f64 ([2, 2], [1.0, 0.0, 0.0, 1.0])),
           ("c", f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]))],
          O.DT_DOUBLE, [1, 2])); false)
        handle ex => isErr E.ShapeMismatch ex

      (* 4. ReduceMean/ReduceMax/ReduceProd with empty axes (noop=0 vs noop=1) *)
      val xRed = f64 ([2, 2], [2.0, 4.0, 6.0, 8.0])
      val emptyAx = i64 ([0], [])
      val yRedMeanAll = runOp1 ("ReduceMean", [attrI ("keepdims", 0), attrI ("noop_with_empty_axes", 0)],
        [("x", xRed), ("ax", emptyAx)], O.DT_DOUBLE, [])
      val yRedMaxAll = runOp1 ("ReduceMax", [attrI ("keepdims", 0), attrI ("noop_with_empty_axes", 0)],
        [("x", xRed), ("ax", emptyAx)], O.DT_DOUBLE, [])
      val yRedProdAll = runOp1 ("ReduceProd", [attrI ("keepdims", 0), attrI ("noop_with_empty_axes", 0)],
        [("x", xRed), ("ax", emptyAx)], O.DT_DOUBLE, [])
      val yRedNoopEmpty = runOp1 ("ReduceMean", [attrI ("keepdims", 0), attrI ("noop_with_empty_axes", 1)],
        [("x", xRed), ("ax", emptyAx)], O.DT_DOUBLE, [2, 2])
      val yRedNoopOmit = runOp1 ("ReduceMean", [attrI ("keepdims", 0), attrI ("noop_with_empty_axes", 1)],
        [("x", xRed)], O.DT_DOUBLE, [2, 2])

      (* 5. Slice negative-step edge cases (verified against onnx.reference & NumPy) *)
      val xSl = f64 ([5], [10.0, 20.0, 30.0, 40.0, 50.0])
      val ySlRevAll = runOp1 ("Slice", [],
        [("x", xSl), ("st", i64 ([1], [4])), ("en", i64 ([1], [~100])), ("ax", i64 ([1], [0])), ("sp", i64 ([1], [~1]))],
        O.DT_DOUBLE, [5])
      val ySlEmptyNeg = runOp1 ("Slice", [],
        [("x", xSl), ("st", i64 ([1], [~100])), ("en", i64 ([1], [~200])), ("ax", i64 ([1], [0])), ("sp", i64 ([1], [~1]))],
        O.DT_DOUBLE, [0])
      val ySlStrideNeg = runOp1 ("Slice", [],
        [("x", xSl), ("st", i64 ([1], [2])), ("en", i64 ([1], [~100])), ("ax", i64 ([1], [0])), ("sp", i64 ([1], [~2]))],
        O.DT_DOUBLE, [2])
      val sliceZeroStepRej =
        (ignore (runOp1 ("Slice", [],
          [("x", xSl), ("st", i64 ([1], [0])), ("en", i64 ([1], [3])), ("ax", i64 ([1], [0])), ("sp", i64 ([1], [0]))],
          O.DT_DOUBLE, [3])); false)
        handle ex => isErr E.InvalidArgument ex

      (* 6. Reshape allowzero=1 with [0, -1] rejected; allowzero=0 with [0, -1] works *)
      val xRsh = f64 ([2, 3, 4], List.tabulate (24, Real.fromInt))
      val yRshCopy = runOp1 ("Reshape", [attrI ("allowzero", 0)],
        [("x", xRsh), ("s", i64 ([2], [0, ~1]))], O.DT_DOUBLE, [2, 12])
      val rshAllowZeroRej =
        (ignore (runOp1 ("Reshape", [attrI ("allowzero", 1)],
          [("x", xRsh), ("s", i64 ([2], [0, ~1]))], O.DT_DOUBLE, [0, 0])); false)
        handle ex => isErr E.ShapeMismatch ex

      (* 7. ConvTranspose SAME_UPPER vs SAME_LOWER asymmetric odd padding *)
      val xCt = f64 ([1, 1, 3], [1.0, 2.0, 3.0])
      val wCt = f64 ([1, 1, 3], [1.0, 10.0, 100.0])
      val yCtUpper = runOp1 ("ConvTranspose", [attrIs ("strides", [2]), attrS ("auto_pad", "SAME_UPPER")],
        [("x", xCt), ("w", wCt)], O.DT_DOUBLE, [1, 1, 6])
      val yCtLower = runOp1 ("ConvTranspose", [attrIs ("strides", [2]), attrS ("auto_pad", "SAME_LOWER")],
        [("x", xCt), ("w", wCt)], O.DT_DOUBLE, [1, 1, 6])

      (* 8. Clip on I8 and U8 *)
      val yClipI8 = runOp1 ("Clip", [],
        [("x", i8 ([3], [~100, 0, 100])), ("lo", i8 ([], [~50])), ("hi", i8 ([], [50]))],
        O.DT_INT8, [3])
      val yClipU8 = runOp1 ("Clip", [],
        [("x", u8 ([3], [5, 100, 250])), ("lo", u8 ([], [10])), ("hi", u8 ([], [200]))],
        O.DT_UINT8, [3])

      (* 9. Mod on integers (fmod=0 vs fmod=1, plus zero divisor rejection) *)
      val yModPy = runOp1 ("Mod", [attrI ("fmod", 0)],
        [("a", i64 ([2], [~7, 7])), ("b", i64 ([2], [3, ~3]))], O.DT_INT64, [2])
      val yModC = runOp1 ("Mod", [attrI ("fmod", 1)],
        [("a", i64 ([2], [~7, 7])), ("b", i64 ([2], [3, ~3]))], O.DT_INT64, [2])
      val modZeroRej =
        (ignore (runOp1 ("Mod", [attrI ("fmod", 0)],
          [("a", i64 ([1], [5])), ("b", i64 ([1], [0]))], O.DT_INT64, [1])); false)
        handle ex => isErr E.NumericalError ex

      (* 10. QuantizeLinear scalar [] without zp preserves [] and respects output_dtype *)
      val yQScalar = runOp1 ("QuantizeLinear", [attrI ("output_dtype", 3)],
        [("x", f32 ([], [~2.0])), ("sc", f32 ([], [0.5]))], O.DT_INT8, [])

      (* 11. GatherND & ScatterND out-of-bounds -> InvalidArgument *)
      val gndOob =
        (ignore (runOp1 ("GatherND", [],
          [("x", f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])), ("i", i64 ([1, 1], [5]))],
          O.DT_DOUBLE, [1, 2])); false)
        handle ex => isErr E.InvalidArgument ex
      val sndOob =
        (ignore (runOp1 ("ScatterND", [],
          [("x", f64 ([2, 2], [1.0, 2.0, 3.0, 4.0])), ("i", i64 ([1, 1], [~5])), ("u", f64 ([1, 2], [9.0, 9.0]))],
          O.DT_DOUBLE, [2, 2])); false)
        handle ex => isErr E.InvalidArgument ex

      (* 12. BatchNormalization training_mode=1 -> UnsupportedOp *)
      val bnTrainRej =
        (ignore (runOp1 ("BatchNormalization", [attrI ("training_mode", 1)],
          [("x", f64 ([1, 1, 1, 1], [1.0])), ("s", f64 ([1], [1.0])), ("b", f64 ([1], [0.0])),
           ("m", f64 ([1], [0.0])), ("v", f64 ([1], [1.0]))],
          O.DT_DOUBLE, [1, 1, 1, 1])); false)
        handle ex => isErr E.UnsupportedOp ex

      (* 13. OnnxExport: param named "Relu_0" doesn't collide; opset 12 Split; sdpa nQ<nK; F16 layerNorm/rope *)
      val colParams = PT.fromList [("Relu_0", T.fromList D.f64 ([2], [10.0, 20.0]))]
      val mCol = Ex.trace {opset = 18, modelName = "no_param_collision"}
        (fn ctx => fn [x] =>
          let
            val r = TO.relu ctx x
            val p = TO.param ctx "Relu_0"
          in [TO.add ctx (r, p)] end
        | _ => [])
        colParams [("x", f64 ([2], [~1.0, 2.0]))]
      val yCol = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mCol) [("x", f64 ([2], [~1.0, 2.0]))]))

      val mSplit12 = Ex.trace {opset = 12, modelName = "split_opset12"}
        (fn ctx => fn [x] =>
          case TO.split ctx {axis = 0, sizes = [1, 2]} x of
            [a, b] => [a, b]
          | _ => [])
        (PT.empty : real PT.t) [("x", f64 ([3], [1.0, 2.0, 3.0]))]
      val split12Nd = List.hd (#node (Option.valOf (#graph mSplit12)))
      val split12Outs = RT.run (RT.createSession L.defaultLimits mSplit12) [("x", f64 ([3], [1.0, 2.0, 3.0]))]

      val mSdpaKv = Ex.trace {opset = 18, modelName = "sdpa_kv_decode"}
        (fn ctx => fn [q, k, v] => [TO.sdpa ctx {scale = SOME 1.0, causal = true} {q = q, k = k, v = v, mask = NONE}] | _ => [])
        (PT.empty : real PT.t)
        [("q", f64 ([1, 1, 1, 2], [0.0, 0.0])),
         ("k", f64 ([1, 1, 3, 2], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])),
         ("v", f64 ([1, 1, 3, 2], [3.0, 6.0, 6.0, 9.0, 9.0, 12.0]))]
      val ySdpaKv = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mSdpaKv)
        [("q", f64 ([1, 1, 1, 2], [0.0, 0.0])),
         ("k", f64 ([1, 1, 3, 2], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])),
         ("v", f64 ([1, 1, 3, 2], [3.0, 6.0, 6.0, 9.0, 9.0, 12.0]))]))

      val xF16 = DynTensor.cast D.F16 (f64 ([1, 1, 2, 4], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]))
      val mF16Export = Ex.trace {opset = 18, modelName = "f16_ln_rope"}
        (fn ctx => fn [x] =>
          let
            val ln = TO.layerNorm ctx {normalizedShape = [4], eps = 1e~5} {weight = NONE, bias = NONE} x
          in [TO.rope ctx {headDim = 4, base = 10000.0, posOffset = 0, splitHalf = true} ln] end
        | _ => [])
        (PT.empty : real PT.t) [("x", xF16)]
      val f16InitsAllF16 =
        List.all (fn tp => #dataType tp = O.DT_FLOAT16 orelse #dataType tp = O.DT_INT64)
          (#initializer (Option.valOf (#graph mF16Export)))
      val yF16Out = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mF16Export) [("x", xF16)]))
    in
      check ("OOM bomb ops reject with LimitExceeded before allocation",
        bombCos andalso bombExp andalso bombTile andalso bombPad
        andalso bombRange andalso bombOh andalso bombResize andalso bombLoop);
      check ("Bidirectional Expand [3,1] x [1,4] -> [3,4]",
        DynTensor.shape yExpBi = [3, 4]
        andalso listApprox (yExpBi, [1.0, 1.0, 1.0, 1.0, 2.0, 2.0, 2.0, 2.0, 3.0, 3.0, 3.0, 3.0]));
      check ("Gemm rejects bidirectional C=[3,2] for [1,2]x[2,2]", gemmBiRej);
      check ("ReduceMean/Max/Prod with empty axes honor op kind and noop_with_empty_axes",
        listApprox (yRedMeanAll, [5.0])
        andalso listApprox (yRedMaxAll, [8.0])
        andalso listApprox (yRedProdAll, [384.0])
        andalso dynApprox (1e~12, yRedNoopEmpty, xRed)
        andalso dynApprox (1e~12, yRedNoopOmit, xRed));
      check ("Slice negative-step edge cases match ONNX/NumPy and reject step=0",
        listApprox (ySlRevAll, [50.0, 40.0, 30.0, 20.0, 10.0])
        andalso DynTensor.shape ySlEmptyNeg = [0]
        andalso listApprox (ySlStrideNeg, [30.0, 10.0])
        andalso sliceZeroStepRej);
      check ("Reshape allowzero=0 copies dim and allowzero=1 rejects [0,-1]",
        DynTensor.shape yRshCopy = [2, 12] andalso rshAllowZeroRej);
      check ("ConvTranspose SAME_UPPER vs SAME_LOWER odd padding matches ONNX reference",
        DynTensor.shape yCtUpper = [1, 1, 6]
        andalso listApprox (yCtUpper, [1.0, 10.0, 102.0, 20.0, 203.0, 30.0])
        andalso DynTensor.shape yCtLower = [1, 1, 6]
        andalso listApprox (yCtLower, [10.0, 102.0, 20.0, 203.0, 30.0, 300.0]));
      check ("Clip works on I8 and U8",
        DynTensor.dtypeId yClipI8 = D.I8 andalso listApprox (yClipI8, [~50.0, 0.0, 50.0])
        andalso DynTensor.dtypeId yClipU8 = D.U8 andalso listApprox (yClipU8, [10.0, 100.0, 200.0]));
      check ("Mod supports integer fmod=0 (divisor sign), fmod=1 (dividend sign), and rejects div-by-0",
        DynTensor.dtypeId yModPy = D.I64 andalso listApprox (yModPy, [2.0, ~2.0])
        andalso DynTensor.dtypeId yModC = D.I64 andalso listApprox (yModC, [~1.0, 1.0])
        andalso modZeroRej);
      check ("QuantizeLinear scalar [] without zp preserves scalar shape and honors output_dtype",
        DynTensor.shape yQScalar = []
        andalso DynTensor.dtypeId yQScalar = D.I8
        andalso listApprox (yQScalar, [~4.0]));
      check ("GatherND and ScatterND reject out-of-bounds indices cleanly", gndOob andalso sndOob);
      check ("BatchNormalization rejects training_mode=1 with UnsupportedOp", bnTrainRej);
      check ("OnnxExport avoids param name collisions, supports opset-12 Split, KV-cache causal SDPA, and F16 LN/RoPE",
        listApprox (yCol, [10.0, 22.0])
        andalso List.length (#input split12Nd) = 1
        andalso listApprox (#2 (List.nth (split12Outs, 0)), [1.0])
        andalso listApprox (#2 (List.nth (split12Outs, 1)), [2.0, 3.0])
        andalso listApprox (ySdpaKv, [6.0, 9.0])
        andalso f16InitsAllF16
        andalso DynTensor.dtypeId yF16Out = D.F16
        andalso DynTensor.shape yF16Out = [1, 1, 2, 4])
    end

  val tests =
    Test.describe "nn/onnx/runtime-export"
      [Test.it "all-supported-ops-coverage" testAllSupportedOps,
       Test.it "backend-and-custom-op-dispatch" testBackendAndCustomOp,
       Test.it "onnx-export-o2-codec-parity" testExportParity,
       Test.it "gate2-edge-regressions" testEdgeRegressions,
       Test.it "audit-hardening-regressions" testAuditHardeningRegressions]
end

structure OnnxRuntimeExportTestsMain =
  Main (struct val name = "nn/onnx/runtime-export" val tests = OnnxRuntimeExportTests.tests end)
val () = OnnxRuntimeExportTestsMain.main ()
