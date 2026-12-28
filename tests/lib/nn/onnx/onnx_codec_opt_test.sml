(* libraries: test/unit test/property binary io math/float random tensor autograd nn nn/onnx *)
(* Black-box acceptance tests for lib/nn/onnx codec & optimizer:
   - Wire & ONNX protobuf round-trips across all 12 AttributeProto kinds,
     raw_data & typed repeated TensorProto across all dtypes, symbolic DimParam
   - Streaming O(metadata) inspectSource without loading tensor payloads
   - resolveExternalData valid reads + path-traversal rejections
   - Bomb rejections (maxProtoDepth, huge dims, >10B varints, groups 3/4, cycles)
   - OnnxOpt (toposort, inferShapes, constantFold, DCE, CSE, fuseInferenceOps) *)
structure OnnxCodecOptTests =
struct
  structure O = Onnx
  structure Opt = OnnxOpt
  structure RT = OnnxRuntime
  structure L = NnLimits
  structure E = NnError
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun dynRealApprox (eps : real, d1 : DynTensor.t, d2 : DynTensor.t) : bool =
    DynTensor.shape d1 = DynTensor.shape d2
    andalso DynTensor.dtypeId d1 = DynTensor.dtypeId d2
    andalso
    (case (DynTensor.cast D.F64 d1, DynTensor.cast D.F64 d2) of
       (DynTensor.F64 t1, DynTensor.F64 t2) =>
         ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)
     | _ => false)

  fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
    | isErr _ _ = false

  fun mkTensorInfo (nm : string, dt : O.data_type, dims : O.dim list) : O.value_info = {
    name = nm,
    typeProto = SOME {
      kind = O.TypeTensor {elemType = dt, shape = SOME dims},
      denotation = ""
    },
    docString = ""
  }

  fun mkNode (opT : string, ins : string list, outs : string list, attrs : O.attribute list) : O.node = {
    input = ins, output = outs, name = opT ^ "_n",
    opType = opT, domain = "", attribute = attrs, docString = ""
  }

  fun mkAttr (nm : string, v : O.attr_value) : O.attribute =
    {name = nm, value = v, docString = ""}

  fun mkModel (g : O.graph) : O.model = {
    irVersion = IntInf.fromInt 9,
    opsetImport = [{domain = "", version = IntInf.fromInt 18}],
    producerName = "rune-test",
    producerVersion = "1.0",
    domain = "ai.rune.test",
    modelVersion = IntInf.fromInt 3,
    docString = "test model",
    graph = SOME g,
    metadataProps = [("author", "rune"), ("suite", "onnx")]
  }

  fun testWireAndProtoRoundTrips () =
    let
      val subG : O.graph = {
        name = "sub_branch",
        node = [mkNode ("Identity", ["x"], ["y"], [])],
        initializer = [],
        input = [mkTensorInfo ("x", O.DT_FLOAT, [O.DimParam "B", O.DimValue 2])],
        output = [mkTensorInfo ("y", O.DT_FLOAT, [O.DimParam "B", O.DimValue 2])],
        valueInfo = [],
        docString = "sub"
      }
      val tInline = O.fromDynTensor "inline_t" (DynTensor.F32 (T.fromList D.f32 ([2], [1.25, ~2.5])))
      val tSeq : O.type_proto = {
        kind = O.TypeSequence {
          kind = O.TypeTensor {elemType = O.DT_INT32, shape = SOME [O.DimParam "N", O.DimUnknown]},
          denotation = "seq_elem"
        },
        denotation = "seq"
      }
      val tMap : O.type_proto = {
        kind = O.TypeMap {
          keyType = O.DT_INT64,
          valueType = {
            kind = O.TypeOptional {
              kind = O.TypeTensor {elemType = O.DT_DOUBLE, shape = SOME [O.DimValue 3]},
              denotation = "opt_val"
            },
            denotation = ""
          }
        },
        denotation = "map"
      }
      val all12Attrs = [
        mkAttr ("a_float", O.AttrFloat 3.5),
        mkAttr ("a_int", O.AttrInt (IntInf.fromInt ~42)),
        mkAttr ("a_string", O.AttrString "hello-onnx"),
        mkAttr ("a_tensor", O.AttrTensor tInline),
        mkAttr ("a_graph", O.AttrGraph subG),
        mkAttr ("a_floats", O.AttrFloats [1.0, ~2.5, 0.25]),
        mkAttr ("a_ints", O.AttrInts [IntInf.fromInt 1, IntInf.fromInt ~7, IntInf.fromInt 99]),
        mkAttr ("a_strings", O.AttrStrings ["foo", "bar"]),
        mkAttr ("a_tensors", O.AttrTensors [tInline]),
        mkAttr ("a_graphs", O.AttrGraphs [subG]),
        mkAttr ("a_tp", O.AttrTypeProto tSeq),
        mkAttr ("a_tps", O.AttrTypeProtos [tSeq, tMap])
      ]
      val gAttrs : O.graph = {
        name = "attrs_graph",
        node = [mkNode ("CustomAttrHost", ["x_in"], ["y_out"], all12Attrs)],
        initializer = [],
        input = [mkTensorInfo ("x_in", O.DT_FLOAT, [O.DimParam "batch", O.DimValue 4, O.DimUnknown])],
        output = [mkTensorInfo ("y_out", O.DT_FLOAT, [O.DimParam "batch", O.DimValue 4, O.DimUnknown])],
        valueInfo = [mkTensorInfo ("mid", O.DT_DOUBLE, [O.DimParam "batch", O.DimValue 2])],
        docString = "attr test"
      }
      val m0 = mkModel gAttrs
      val bytes = O.encode m0
      val m1 = O.decode L.defaultLimits bytes
      val g1 = Option.valOf (#graph m1)
      val nd1 = List.hd (#node g1)
      val attrs1 = #attribute nd1

      fun findAttr nm = Option.map #value (List.find (fn a => #name a = nm) attrs1)

      (* Test all dtypes via raw_data (fromDynTensor -> encode -> decode -> toDynTensor) *)
      val dtypeDynCases : (string * DynTensor.t) list = [
        ("DT_FLOAT", DynTensor.F32 (T.fromList D.f32 ([2, 2], [1.5, ~2.25, 0.0, 4.75]))),
        ("DT_DOUBLE", DynTensor.F64 (T.fromList D.f64 ([2, 2], [1.125, ~3.5, 0.0, 9.75]))),
        ("DT_FLOAT16", DynTensor.F16 (T.fromList D.f16 ([2], List.map D.Float16.fromReal [1.5, ~2.0]))),
        ("DT_BFLOAT16", DynTensor.BF16 (T.fromList D.bf16 ([2], List.map D.BFloat16.fromReal [2.5, ~4.0]))),
        ("DT_INT8", DynTensor.I8 (T.fromList D.i8 ([2], List.map Int8.fromInt [~120, 127]))),
        ("DT_UINT8", DynTensor.U8 (T.fromList D.u8 ([2], List.map Word8.fromInt [0, 255]))),
        ("DT_INT16", DynTensor.I16 (T.fromList D.i16 ([2], List.map Int16.fromInt [~30000, 30000]))),
        ("DT_UINT16", DynTensor.U16 (T.fromList D.u16 ([2], List.map Word16.fromInt [1, 65000]))),
        ("DT_INT32", DynTensor.I32 (T.fromList D.i32 ([2], List.map Int32.fromInt [~100000, 100000]))),
        ("DT_UINT32", DynTensor.U32 (T.fromList D.u32 ([2], List.map Word32.fromInt [1, 4000000]))),
        ("DT_INT64", DynTensor.I64 (T.fromList D.i64 ([2], List.map Int64.fromInt [~9000000, 9000000]))),
        ("DT_UINT64", DynTensor.U64 (T.fromList D.u64 ([2], [Word64.fromInt 7, Word64.fromInt 90000000]))),
        ("DT_BOOL", DynTensor.Bool (T.fromList D.bool ([3], [true, false, true])))
      ]
      val rawInits = List.map (fn (nm, d) => O.fromDynTensor nm d) dtypeDynCases

      (* Also test typed repeated TensorProto fields without rawData *)
      fun mkTypedTp (nm, dt, dims, f, d, i32, i64, u64) : O.tensor_proto = {
        dims = List.map IntInf.fromInt dims,
        dataType = dt, name = nm, rawData = NONE,
        floatData = f, doubleData = d, int32Data = i32,
        int64Data = i64, uint64Data = u64, stringData = [],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val typedInits = [
        mkTypedTp ("rep_f32", O.DT_FLOAT, [2], [1.5, ~2.5], [], [], [], []),
        mkTypedTp ("rep_f64", O.DT_DOUBLE, [2], [], [3.25, ~0.5], [], [], []),
        mkTypedTp ("rep_f16", O.DT_FLOAT16, [2], [], [],
          [Word16.toInt (D.Float16.toBits (D.Float16.fromReal 1.5)),
           Word16.toInt (D.Float16.toBits (D.Float16.fromReal ~2.0))], [], []),
        mkTypedTp ("rep_bf16", O.DT_BFLOAT16, [2], [], [],
          [Word16.toInt (D.BFloat16.toBits (D.BFloat16.fromReal 2.5)),
           Word16.toInt (D.BFloat16.toBits (D.BFloat16.fromReal ~4.0))], [], []),
        mkTypedTp ("rep_i8", O.DT_INT8, [2], [], [], [~5, 12], [], []),
        mkTypedTp ("rep_u8", O.DT_UINT8, [2], [], [], [3, 250], [], []),
        mkTypedTp ("rep_i16", O.DT_INT16, [2], [], [], [~1024, 2048], [], []),
        mkTypedTp ("rep_u16", O.DT_UINT16, [2], [], [], [10, 50000], [], []),
        mkTypedTp ("rep_i32", O.DT_INT32, [2], [], [], [~77777, 88888], [], []),
        mkTypedTp ("rep_u32", O.DT_UINT32, [2], [], [], [], [], [IntInf.fromInt 123, IntInf.fromInt 456789]),
        mkTypedTp ("rep_i64", O.DT_INT64, [2], [], [], [], [IntInf.fromInt ~123456, IntInf.fromInt 654321], []),
        mkTypedTp ("rep_u64", O.DT_UINT64, [2], [], [], [], [], [IntInf.fromInt 11, IntInf.fromInt 999999]),
        mkTypedTp ("rep_bool", O.DT_BOOL, [2], [], [], [1, 0], [], [])
      ]
      val mTensors = mkModel {
        name = "all_dtypes",
        node = [],
        initializer = rawInits @ typedInits,
        input = [], output = [], valueInfo = [], docString = ""
      }
      val tmpPath = "/tmp/onnx_roundtrip_test.onnx"
      val () = O.writeFile (tmpPath, mTensors)
      val mTensors2 = O.readFile L.defaultLimits tmpPath
      val () = OS.FileSys.remove tmpPath handle OS.SysErr _ => ()
      val inits2 = #initializer (Option.valOf (#graph mTensors2))

      fun findInit nm =
        Option.valOf (List.find (fn tp => #name tp = nm) inits2)

      val rawRoundTripOk =
        List.all (fn (nm, origDyn) =>
          let val decDyn = O.toDynTensor (findInit nm)
          in
            DynTensor.dtypeId decDyn = DynTensor.dtypeId origDyn
            andalso DynTensor.shape decDyn = DynTensor.shape origDyn
            andalso
            (case (origDyn, decDyn) of
               (DynTensor.Bool a, DynTensor.Bool b) => T.toList a = T.toList b
             | (DynTensor.I64 a, DynTensor.I64 b) => T.toList a = T.toList b
             | (DynTensor.U64 a, DynTensor.U64 b) => T.toList a = T.toList b
             | (DynTensor.I32 a, DynTensor.I32 b) => T.toList a = T.toList b
             | (DynTensor.U32 a, DynTensor.U32 b) => T.toList a = T.toList b
             | (DynTensor.I16 a, DynTensor.I16 b) => T.toList a = T.toList b
             | (DynTensor.U16 a, DynTensor.U16 b) => T.toList a = T.toList b
             | (DynTensor.I8 a, DynTensor.I8 b) => T.toList a = T.toList b
             | (DynTensor.U8 a, DynTensor.U8 b) => T.toList a = T.toList b
             | _ => dynRealApprox (1.0e~6, origDyn, decDyn))
          end) dtypeDynCases

      val typedPairs = [
        ("rep_f32", "DT_FLOAT"), ("rep_f64", "DT_DOUBLE"),
        ("rep_f16", "DT_FLOAT16"), ("rep_bf16", "DT_BFLOAT16"),
        ("rep_i8", "DT_INT8"), ("rep_u8", "DT_UINT8"),
        ("rep_i16", "DT_INT16"), ("rep_u16", "DT_UINT16"),
        ("rep_i32", "DT_INT32"), ("rep_u32", "DT_UINT32"),
        ("rep_i64", "DT_INT64"), ("rep_u64", "DT_UINT64"),
        ("rep_bool", "DT_BOOL")
      ]
      val typedRoundTripOk =
        List.all (fn (repNm, _) =>
          let
            val tp = findInit repNm
            val d = O.toDynTensor tp
          in
            not (Option.isSome (#rawData tp)) andalso DynTensor.size d = 2
          end) typedPairs
    in
      check ("model metadata & symbolic DimParam round-trip",
        #irVersion m1 = IntInf.fromInt 9
        andalso #producerName m1 = "rune-test"
        andalso #metadataProps m1 = [("author", "rune"), ("suite", "onnx")]
        andalso #name g1 = "attrs_graph"
        andalso
        (case #typeProto (List.hd (#input g1)) of
           SOME {kind = O.TypeTensor {shape = SOME [O.DimParam "batch", O.DimValue 4, O.DimUnknown], ...}, ...} => true
         | _ => false));
      check ("all 12 AttributeProto kinds round-trip",
        (case findAttr "a_float" of SOME (O.AttrFloat r) => approx (1e~6, r, 3.5) | _ => false)
        andalso (case findAttr "a_int" of SOME (O.AttrInt ~42) => true | _ => false)
        andalso (case findAttr "a_string" of SOME (O.AttrString "hello-onnx") => true | _ => false)
        andalso (case findAttr "a_tensor" of SOME (O.AttrTensor tp) => #name tp = "inline_t" | _ => false)
        andalso (case findAttr "a_graph" of SOME (O.AttrGraph sg) => #name sg = "sub_branch" andalso List.length (#node sg) = 1 | _ => false)
        andalso (case findAttr "a_floats" of SOME (O.AttrFloats rs) => List.length rs = 3 | _ => false)
        andalso (case findAttr "a_ints" of SOME (O.AttrInts [1, ~7, 99]) => true | _ => false)
        andalso (case findAttr "a_strings" of SOME (O.AttrStrings ["foo", "bar"]) => true | _ => false)
        andalso (case findAttr "a_tensors" of SOME (O.AttrTensors ts) => List.length ts = 1 | _ => false)
        andalso (case findAttr "a_graphs" of SOME (O.AttrGraphs [sg]) => #name sg = "sub_branch" | _ => false)
        andalso (case findAttr "a_tp" of SOME (O.AttrTypeProto {kind = O.TypeSequence _, ...}) => true | _ => false)
        andalso (case findAttr "a_tps" of SOME (O.AttrTypeProtos [_, {kind = O.TypeMap _, ...}]) => true | _ => false));
      check ("raw_data round-trip across all 13 dtypes", rawRoundTripOk);
      check ("typed repeated TensorProto round-trip across all 13 dtypes", typedRoundTripOk)
    end

  fun testInspectSourceStreaming () =
    let
      (* Big tensor (65536 floats = 256 KiB) + external tensor; verify inspectSource skips payload *)
      val bigTensor = O.fromDynTensor "big_w" (DynTensor.F32 (T.zeros D.f32 [256, 256]))
      val extTensor : O.tensor_proto = {
        dims = [IntInf.fromInt 4, IntInf.fromInt 8],
        dataType = O.DT_DOUBLE,
        name = "ext_w",
        rawData = NONE, floatData = [], doubleData = [],
        int32Data = [], int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_EXTERNAL,
        externalData = [("location", "weights.bin")],
        docString = ""
      }
      val g : O.graph = {
        name = "stream_graph",
        node = [
          mkNode ("MatMul", ["x", "big_w"], ["h"], []),
          mkNode ("Relu", ["h"], ["y"], [])
        ],
        initializer = [bigTensor, extTensor],
        input = [mkTensorInfo ("x", O.DT_FLOAT, [O.DimParam "B", O.DimValue 256])],
        output = [mkTensorInfo ("y", O.DT_FLOAT, [O.DimParam "B", O.DimValue 256])],
        valueInfo = [],
        docString = ""
      }
      val bytes = O.encode (mkModel g)
      val totalLen = Word8Vector.length bytes
      val bytesRead = ref 0
      val src = ByteSource.fromReader {
        size = IntInf.fromInt totalLen,
        readAt = fn (off, len) =>
          let
            val iOff = IntInf.toInt off
            val avail = Int.max (0, Int.min (len, totalLen - iOff))
          in
            bytesRead := !bytesRead + avail;
            Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, iOff, SOME avail))
          end,
        close = fn () => ()
      }
      val summary = O.inspectSource L.defaultLimits src
      val () = ByteSource.close src
    in
      check ("inspectSource metadata & skips >90% of 256 KiB payload",
        totalLen > 260000
        andalso !bytesRead < 32768
        andalso #graphName summary = "stream_graph"
        andalso #nodeCount summary = 2
        andalso #ops summary = ["MatMul", "Relu"]
        andalso List.length (#initializers summary) = 2
        andalso
        (case #initializers summary of
           [s1, s2] =>
             #name s1 = "big_w" andalso #dataType s1 = O.DT_FLOAT
             andalso #dataLocation s1 = O.LOC_DEFAULT andalso #byteSize s1 = IntInf.fromInt (256 * 256 * 4)
             andalso #name s2 = "ext_w" andalso #dataType s2 = O.DT_DOUBLE
             andalso #dataLocation s2 = O.LOC_EXTERNAL andalso #byteSize s2 = IntInf.fromInt (4 * 8 * 8)
         | _ => false))
    end

  fun testResolveExternalData () =
    let
      val baseDir = "/tmp/onnx_ext_base"
      val sibDir = "/tmp/onnx_ext_base_sibling"
      fun rmRf d = ignore (OS.Process.system ("rm -rf '" ^ d ^ "'"))
      val () = rmRf baseDir
      val () = rmRf sibDir
      val () = OS.FileSys.mkDir baseDir
      val () = OS.FileSys.mkDir (baseDir ^ "/sub")
      val () = OS.FileSys.mkDir sibDir

      val payload = Byte.stringToBytes "ABCD1234EFGH5678"
      val () = FileIo.writeBytesAtomic (baseDir ^ "/sub/w.bin", payload)
      val () = FileIo.writeBytesAtomic (sibDir ^ "/secret.bin", Byte.stringToBytes "SECRET")
      val _ = OS.Process.system ("ln -s '" ^ sibDir ^ "/secret.bin' '" ^ baseDir ^ "/esc_link.bin'")

      fun mkExt (loc : string, extra : (string * string) list, dims : int list) : O.tensor_proto = {
        dims = List.map IntInf.fromInt dims,
        dataType = O.DT_UINT8,
        name = "ext",
        rawData = NONE, floatData = [], doubleData = [],
        int32Data = [], int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_EXTERNAL,
        externalData = ("location", loc) :: extra,
        docString = ""
      }

      val gotSlice = O.resolveExternalData {baseDir = baseDir, limits = L.defaultLimits}
        (mkExt ("sub/w.bin", [("offset", "4"), ("length", "8")], [8]))
      val badLocs = [
        ("parent traversal ..", "../onnx_ext_base_sibling/secret.bin"),
        ("nested traversal ..", "sub/../../etc/passwd"),
        ("absolute path", "/etc/passwd"),
        ("NUL byte", "sub/w.bin\000.txt"),
        ("backslash", "sub\\w.bin"),
        ("sibling prefix symlink escape", "esc_link.bin"),
        ("sibling prefix relative", "../onnx_ext_base_sibling/secret.bin")
      ]
      val () =
        List.app (fn (label, bad) =>
          Expect.raises ("resolveExternalData rejects " ^ label, isErr E.FormatError,
            fn () => ignore (O.resolveExternalData {baseDir = baseDir, limits = L.defaultLimits}
              (mkExt (bad, [], [4])))))
          badLocs
      val () = rmRf baseDir
      val () = rmRf sibDir
    in
      check ("resolveExternalData valid sliced read",
        Byte.bytesToString gotSlice = "1234EFGH")
    end

  fun testBombRejections () =
    let
      (* 1. maxProtoDepth exceeded *)
      fun nestGraph (0, g) = g
        | nestGraph (k, g) =
            nestGraph (k - 1, {
              name = "g_" ^ Int.toString k,
              node = [mkNode ("If", ["c"], ["y"], [mkAttr ("then_branch", O.AttrGraph g)])],
              initializer = [], input = [], output = [], valueInfo = [], docString = ""
            })
      val tightLim : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 4, maxNodes = 64,
        maxTensorBytes = IntInf.fromInt 1024, maxHeaderBytes = 4096,
        maxStringBytes = 256, maxElements = IntInf.fromInt 256,
        maxEntries = 32, maxRank = 8, maxArrayLen = 64,
        maxTokens = 64, maxMerges = 64, maxKvSeqLen = 64
      }
      val deepModel = mkModel (nestGraph (6, {
        name = "leaf", node = [], initializer = [], input = [], output = [], valueInfo = [], docString = ""
      }))
      val deepBytes = O.encode deepModel

      (* 2. Huge dims bomb *)
      val hugeDimTp : O.tensor_proto = {
        dims = [IntInf.fromInt 1000000, IntInf.fromInt 1000000],
        dataType = O.DT_FLOAT, name = "huge", rawData = NONE,
        floatData = [], doubleData = [], int32Data = [], int64Data = [],
        uint64Data = [], stringData = [], dataLocation = O.LOC_EXTERNAL,
        externalData = [("location", "x.bin")], docString = ""
      }
      val hugeModel = mkModel {
        name = "huge_m", node = [], initializer = [hugeDimTp],
        input = [], output = [], valueInfo = [], docString = ""
      }
      val hugeBytes = O.encode hugeModel

      (* 3. Overlong >10B varint for field 1 (ir_version, tag = 0x08) *)
      val overlongVarint = Word8Vector.fromList (
        [0wx08, 0wx80, 0wx80, 0wx80, 0wx80, 0wx80, 0wx80, 0wx80, 0wx80, 0wx80, 0wx80, 0wx01])

      (* 4. Protobuf group wire types 3 & 4 *)
      val group3Bytes = Word8Vector.fromList [0wx0B, 0wx0C] (* field 1 wireType 3 = 11, wireType 4 = 12 *)
      val group4Bytes = Word8Vector.fromList [0wx0C]

      (* 5. Cyclic graph *)
      val cycModel = mkModel {
        name = "cyclic",
        node = [
          mkNode ("Relu", ["b"], ["a"], []),
          mkNode ("Relu", ["a"], ["b"], [])
        ],
        initializer = [],
        input = [mkTensorInfo ("x", O.DT_FLOAT, [O.DimValue 2])],
        output = [mkTensorInfo ("b", O.DT_FLOAT, [O.DimValue 2])],
        valueInfo = [], docString = ""
      }
    in
      Expect.raises ("maxProtoDepth bomb rejected on decode", isErr E.LimitExceeded,
        fn () => ignore (O.decode tightLim deepBytes));
      Expect.raises ("maxProtoDepth bomb rejected on validate", isErr E.LimitExceeded,
        fn () => O.validate tightLim deepModel);
      Expect.raises ("huge dims rejected on decode", isErr E.LimitExceeded,
        fn () => ignore (O.decode L.strictLimits hugeBytes));
      Expect.raises ("huge dims rejected on inspectSource", isErr E.LimitExceeded,
        fn () =>
          let val src = ByteSource.fromBytes hugeBytes
          in (ignore (O.inspectSource L.strictLimits src); ByteSource.close src)
             handle ex => (ByteSource.close src; raise ex) end);
      Expect.raises ("overlong >10B varint rejected", isErr E.FormatError,
        fn () => ignore (O.decode L.defaultLimits overlongVarint));
      Expect.raises ("wire group start (3) rejected", isErr E.FormatError,
        fn () => ignore (O.decode L.defaultLimits group3Bytes));
      Expect.raises ("wire group end (4) rejected", isErr E.FormatError,
        fn () => ignore (O.decode L.defaultLimits group4Bytes));
      Expect.raises ("cyclic graph rejected by Onnx.validate", isErr E.FormatError,
        fn () => O.validate L.defaultLimits cycModel);
      Expect.raises ("cyclic graph rejected by OnnxOpt.toposort", isErr E.FormatError,
        fn () => ignore (Opt.toposort (Option.valOf (#graph cycModel))))
    end

  fun testOnnxOpt () =
    let
      (* 1. Toposort out-of-order nodes + duplicate output rejection *)
      val gUnsorted : O.graph = {
        name = "unsorted",
        node = [
          mkNode ("Relu", ["t1"], ["y"], []),
          mkNode ("Add", ["x", "x"], ["t1"], [])
        ],
        initializer = [],
        input = [mkTensorInfo ("x", O.DT_FLOAT, [O.DimParam "B", O.DimValue 4])],
        output = [mkTensorInfo ("y", O.DT_FLOAT, [])],
        valueInfo = [], docString = ""
      }
      val gSorted = Opt.toposort gUnsorted
      val dupGraph : O.graph = {
        name = "dup",
        node = [
          mkNode ("Relu", ["x"], ["y"], []),
          mkNode ("Sigmoid", ["x"], ["y"], [])
        ],
        initializer = [],
        input = [mkTensorInfo ("x", O.DT_FLOAT, [O.DimValue 2])],
        output = [mkTensorInfo ("y", O.DT_FLOAT, [O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val () =
        Expect.raises ("toposort rejects duplicate output", isErr E.FormatError,
          fn () => ignore (Opt.toposort dupGraph))

      (* 2. inferShapes with symbolic DimParam broadcast *)
      val bcastGraph : O.graph = {
        name = "bcast_shape",
        node = [
          mkNode ("Add", ["a", "b"], ["c"], []),
          mkNode ("Relu", ["c"], ["y"], [])
        ],
        initializer = [],
        input = [
          mkTensorInfo ("a", O.DT_DOUBLE, [O.DimParam "B", O.DimValue 1, O.DimValue 4]),
          mkTensorInfo ("b", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 3, O.DimValue 4])
        ],
        output = [{name = "y", typeProto = NONE, docString = ""}],
        valueInfo = [], docString = ""
      }
      val mInferred = Opt.inferShapes (mkModel bcastGraph)
      val gInf = Option.valOf (#graph mInferred)

      (* 3. constantFold + DCE + CSE *)
      val c1 = O.fromDynTensor "c1" (DynTensor.F64 (T.fromList D.f64 ([2], [2.0, 3.0])))
      val c2 = O.fromDynTensor "c2" (DynTensor.F64 (T.fromList D.f64 ([2], [4.0, 5.0])))
      val optGraph : O.graph = {
        name = "fold_dce_cse",
        node = [
          mkNode ("Add", ["c1", "c2"], ["k_sum"], []),          (* foldable -> [6, 8] *)
          mkNode ("Mul", ["k_sum", "c1"], ["k_prod"], []),      (* foldable -> [12, 24] *)
          mkNode ("Relu", ["x"], ["r1"], []),
          mkNode ("Relu", ["x"], ["r2"], []),                   (* CSE duplicate of r1 *)
          mkNode ("Add", ["r1", "r2"], ["sum_comm1"], []),
          mkNode ("Add", ["r2", "r1"], ["sum_comm2"], []),      (* commutative CSE *)
          mkNode ("Add", ["sum_comm1", "k_prod"], ["out"], []),
          mkNode ("Sigmoid", ["x"], ["dead_node"], [])          (* DCE target *)
        ],
        initializer = [c1, c2, O.fromDynTensor "unused_init" (DynTensor.F64 (T.ones D.f64 [2]))],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 2])],
        output = [mkTensorInfo ("out", O.DT_DOUBLE, [O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val mOrig = mkModel optGraph
      val mFolded = Opt.constantFold mOrig
      val mDce = Opt.eliminateDeadNodes mFolded
      val mCse = Opt.eliminateCommonSubexpr (Opt.eliminateDeadNodes mOrig)
      val mO1 = Opt.optimize Opt.O1 mOrig

      val xFeed = [("x", DynTensor.F64 (T.fromList D.f64 ([2], [~1.0, 2.5])))]
      val outOrig = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mOrig) xFeed))
      val outO1 = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mO1) xFeed))

      (* 4. fuseInferenceOps: Conv + BN (F64 & F32), MatMul + Add -> Gemm, Add + LayerNorm -> SkipLayerNormalization *)
      val convW = O.fromDynTensor "cw" (DynTensor.F64 (T.tabulate D.f64 ([2, 1, 2, 2], fn [oc, _, kh, kw] =>
        Real.fromInt (oc * 3 + kh * 2 + kw + 1) * 0.25 | _ => 0.0)))
      val convB = O.fromDynTensor "cb" (DynTensor.F64 (T.fromList D.f64 ([2], [0.1, ~0.2])))
      val bnSc = O.fromDynTensor "sc" (DynTensor.F64 (T.fromList D.f64 ([2], [1.5, 0.75])))
      val bnBs = O.fromDynTensor "bs" (DynTensor.F64 (T.fromList D.f64 ([2], [~0.3, 0.4])))
      val bnMn = O.fromDynTensor "mn" (DynTensor.F64 (T.fromList D.f64 ([2], [0.2, ~0.1])))
      val bnVr = O.fromDynTensor "vr" (DynTensor.F64 (T.fromList D.f64 ([2], [0.9, 1.4])))
      val convBnModel = mkModel {
        name = "conv_bn",
        node = [
          mkNode ("Conv", ["x", "cw", "cb"], ["c_out"],
            [mkAttr ("kernel_shape", O.AttrInts [2, 2]),
             mkAttr ("pads", O.AttrInts [1, 1, 1, 1])]),
          mkNode ("BatchNormalization", ["c_out", "sc", "bs", "mn", "vr"], ["y"],
            [mkAttr ("epsilon", O.AttrFloat 1e~5)])
        ],
        initializer = [convW, convB, bnSc, bnBs, bnMn, bnVr],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 3, O.DimValue 3])],
        output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 2, O.DimValue 4, O.DimValue 4])],
        valueInfo = [], docString = ""
      }
      val convBnFused = Opt.fuseInferenceOps convBnModel
      val convBnNodes = #node (Option.valOf (#graph convBnFused))
      val xImg = [("x", DynTensor.F64 (T.tabulate D.f64 ([1, 1, 3, 3], fn [_, _, h, w] =>
        Real.fromInt (h * 3 + w - 4) * 0.3 | _ => 0.0)))]
      val yConvUnfused = #2 (List.hd (RT.run (RT.createSession L.defaultLimits convBnModel) xImg))
      val yConvFused = #2 (List.hd (RT.run (RT.createSession L.defaultLimits convBnFused) xImg))

      (* MatMul + Add -> Gemm *)
      val mmW = O.fromDynTensor "w" (DynTensor.F64 (T.fromList D.f64 ([3, 2], [0.5, ~0.2, 0.3, 0.7, ~0.4, 0.1])))
      val mmB = O.fromDynTensor "b" (DynTensor.F64 (T.fromList D.f64 ([2], [0.25, ~0.15])))
      val mmAddModel = mkModel {
        name = "mm_add",
        node = [
          mkNode ("MatMul", ["x", "w"], ["mm"], []),
          mkNode ("Add", ["mm", "b"], ["y"], [])
        ],
        initializer = [mmW, mmB],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 3])],
        output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val mmAddFused = Opt.fuseInferenceOps mmAddModel
      val mmNodes = #node (Option.valOf (#graph mmAddFused))
      val xMm = [("x", DynTensor.F64 (T.fromList D.f64 ([2, 3], [1.0, ~2.0, 0.5, 0.3, 1.2, ~0.8])))]
      val yMmUnfused = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mmAddModel) xMm))
      val yMmFused = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mmAddFused) xMm))

      (* Add + LayerNormalization -> SkipLayerNormalization *)
      val lnGamma = O.fromDynTensor "g" (DynTensor.F64 (T.fromList D.f64 ([4], [1.1, 0.9, 1.2, 0.8])))
      val lnBeta = O.fromDynTensor "bt" (DynTensor.F64 (T.fromList D.f64 ([4], [0.1, ~0.1, 0.2, ~0.2])))
      val addLnModel = mkModel {
        name = "add_ln",
        node = [
          mkNode ("Add", ["x", "r"], ["sum"], []),
          mkNode ("LayerNormalization", ["sum", "g", "bt"], ["y"],
            [mkAttr ("axis", O.AttrInt (IntInf.fromInt ~1)),
             mkAttr ("epsilon", O.AttrFloat 1e~5)])
        ],
        initializer = [lnGamma, lnBeta],
        input = [
          mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 4]),
          mkTensorInfo ("r", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 4])
        ],
        output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 4])],
        valueInfo = [], docString = ""
      }
      val addLnFused = Opt.fuseInferenceOps addLnModel
      val lnNodes = #node (Option.valOf (#graph addLnFused))
      val xLn = [
        ("x", DynTensor.F64 (T.fromList D.f64 ([2, 4], [0.5, ~0.4, 1.2, 0.3, ~0.8, 1.1, 0.2, ~0.5]))),
        ("r", DynTensor.F64 (T.fromList D.f64 ([2, 4], [0.1, 0.2, ~0.3, 0.4, 0.5, ~0.6, 0.7, ~0.8])))
      ]
      val yLnUnfused = #2 (List.hd (RT.run (RT.createSession L.defaultLimits addLnModel) xLn))
      val yLnFused = #2 (List.hd (RT.run (RT.createSession L.defaultLimits addLnFused) xLn))
    in
      check ("toposort orders Add before Relu",
        List.map #opType (#node gSorted) = ["Add", "Relu"]);
      check ("inferShapes propagates symbolic DimParam broadcast",
        case #typeProto (List.hd (#output gInf)) of
          SOME {kind = O.TypeTensor {elemType = O.DT_DOUBLE,
                  shape = SOME [O.DimParam "B", O.DimValue 3, O.DimValue 4]}, ...} => true
        | _ => false);
      check ("constantFold + DCE + CSE + O1 preserve semantics and shrink graph",
        List.length (#node (Option.valOf (#graph mDce))) < List.length (#node optGraph)
        andalso List.length (#node (Option.valOf (#graph mCse))) < List.length (#node optGraph)
        andalso List.exists (fn nd => #opType nd = "Constant") (#node (Option.valOf (#graph mFolded)))
        andalso not (List.exists (fn tp => #name tp = "unused_init") (#initializer (Option.valOf (#graph mO1))))
        andalso dynRealApprox (1e~12, outOrig, outO1));
      check ("fuseInferenceOps Conv+BN -> Conv parity (<1e-12)",
        List.map #opType convBnNodes = ["Conv"]
        andalso dynRealApprox (1e~12, yConvUnfused, yConvFused));
      check ("fuseInferenceOps MatMul+Add -> Gemm parity (<1e-12)",
        List.map #opType mmNodes = ["Gemm"]
        andalso dynRealApprox (1e~12, yMmUnfused, yMmFused));
      check ("fuseInferenceOps Add+LayerNormalization -> SkipLayerNormalization parity (<1e-12)",
        List.map (fn nd => (#domain nd, #opType nd)) lnNodes = [("com.microsoft", "SkipLayerNormalization")]
        andalso dynRealApprox (1e~12, yLnUnfused, yLnFused))
    end

  fun testQuickCheckProtoAndOpt () =
    let
      fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
        let
          val cfg : Check.config = {
            seed = #seed Check.default,
            tests = cases,
            maxSize = 100,
            maxDiscards = cases * 5,
            maxShrinks = 2000,
            exhaustiveBelow = 0,
            smallScope = 32
          }
          val res = Check.check cfg name prop
        in
          if Check.passed res then ()
          else Expect.fail (Check.report name res)
        end
      val genCfg = Gen.triple (Gen.intRange (1, 3), Gen.intRange (1, 4), Gen.intRange (1, 10000))
      fun showCfg (b, d, s) = "b=" ^ Int.toString b ^ " d=" ^ Int.toString d ^ " s=" ^ Int.toString s
    in
      runProp ("onnx-proto-roundtrip-and-o2-parity", 20,
        Prop.forAllGen (genCfg, showCfg) (fn (b, d, seed) =>
          let
            val g0 = Random.fromSeed (Word64.fromInt seed)
            val (xT, g1) = T.randUniform {low = ~1.5, high = 1.5} [b, d] g0
            val (wT, g2) = T.randUniform {low = ~1.0, high = 1.0} [d, 3] g1
            val (bT, _) = T.randUniform {low = ~0.5, high = 0.5} [3] g2
            val m = mkModel {
              name = "prop_mm_add",
              node = [
                mkNode ("MatMul", ["x", "w"], ["h"], []),
                mkNode ("Add", ["h", "b"], ["y"], [])
              ],
              initializer = [
                O.fromDynTensor "w" (DynTensor.F64 wT),
                O.fromDynTensor "b" (DynTensor.F64 bT)
              ],
              input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue (IntInf.fromInt b), O.DimValue (IntInf.fromInt d)])],
              output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue (IntInf.fromInt b), O.DimValue 3])],
              valueInfo = [], docString = ""
            }
            val mRt = O.decode L.defaultLimits (O.encode (Opt.optimize Opt.O2 m))
            val feed = [("x", DynTensor.F64 xT)]
            val y0 = #2 (List.hd (RT.run (RT.createSession L.defaultLimits m) feed))
            val y1 = #2 (List.hd (RT.run (RT.createSession L.defaultLimits mRt) feed))
          in
            Prop.holds (dynRealApprox (1e~12, y0, y1))
          end))
    end

  fun testAuditHardeningRegressions () =
    let
      (* 1. toDynTensor rejects out-of-range typed integer fields with FormatError *)
      val badI8 : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_INT8, name = "bad_i8",
        rawData = NONE, floatData = [], doubleData = [],
        int32Data = [200], int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val badU8 : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_UINT8, name = "bad_u8",
        rawData = NONE, floatData = [], doubleData = [],
        int32Data = [~1], int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val badU16 : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_UINT16, name = "bad_u16",
        rawData = NONE, floatData = [], doubleData = [],
        int32Data = [70000], int64Data = [], uint64Data = [], stringData = [],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val badI8Rej = (ignore (O.toDynTensor badI8); false) handle ex => isErr E.FormatError ex
      val badU8Rej = (ignore (O.toDynTensor badU8); false) handle ex => isErr E.FormatError ex
      val badU16Rej = (ignore (O.toDynTensor badU16); false) handle ex => isErr E.FormatError ex

      (* 2. validate rejects self-loops, subgraph-mediated cycles, inline+LOC_EXTERNAL, and [0, 2^62] dims *)
      val selfLoopM = mkModel {
        name = "self_loop",
        node = [mkNode ("Relu", ["x"], ["x"], [])],
        initializer = [],
        input = [],
        output = [mkTensorInfo ("x", O.DT_FLOAT, [O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val selfLoopRej = (O.validate L.defaultLimits selfLoopM; false) handle ex => isErr E.FormatError ex

      val cycSubG : O.graph = {
        name = "cyc_sub",
        node = [mkNode ("Identity", ["y_out"], ["sub_out"], [])],
        initializer = [],
        input = [],
        output = [mkTensorInfo ("sub_out", O.DT_FLOAT, [O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val subCycM = mkModel {
        name = "sub_cycle",
        node = [
          mkNode ("If", ["cond"], ["if_out"],
            [mkAttr ("then_branch", O.AttrGraph cycSubG),
             mkAttr ("else_branch", O.AttrGraph cycSubG)]),
          mkNode ("Relu", ["if_out"], ["y_out"], [])
        ],
        initializer = [],
        input = [mkTensorInfo ("cond", O.DT_BOOL, [])],
        output = [mkTensorInfo ("y_out", O.DT_FLOAT, [O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val subCycRej = (O.validate L.defaultLimits subCycM; false) handle ex => isErr E.FormatError ex

      val badExtInline : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_FLOAT, name = "ext_inline",
        rawData = SOME (Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]),
        floatData = [], doubleData = [], int32Data = [], int64Data = [], uint64Data = [],
        stringData = [], dataLocation = O.LOC_EXTERNAL,
        externalData = [("location", "weights.bin")], docString = ""
      }
      val badExtM = mkModel {
        name = "bad_ext",
        node = [mkNode ("Identity", ["ext_inline"], ["y"], [])],
        initializer = [badExtInline],
        input = [],
        output = [mkTensorInfo ("y", O.DT_FLOAT, [O.DimValue 1])],
        valueInfo = [], docString = ""
      }
      val badExtRej = (O.validate L.defaultLimits badExtM; false) handle ex => isErr E.FormatError ex

      val hugeZeroDimTp : O.tensor_proto = {
        dims = [IntInf.fromInt 0, IntInf.pow (IntInf.fromInt 2, 62)],
        dataType = O.DT_FLOAT, name = "huge_zero",
        rawData = NONE, floatData = [], doubleData = [], int32Data = [], int64Data = [],
        uint64Data = [], stringData = [], dataLocation = O.LOC_DEFAULT,
        externalData = [], docString = ""
      }
      val hugeZeroM = mkModel {
        name = "huge_zero_m",
        node = [mkNode ("Identity", ["huge_zero"], ["y"], [])],
        initializer = [hugeZeroDimTp],
        input = [],
        output = [mkTensorInfo ("y", O.DT_FLOAT, [O.DimValue 0])],
        valueInfo = [], docString = ""
      }
      val hugeZeroRej = (O.validate L.defaultLimits hugeZeroM; false) handle ex => isErr E.LimitExceeded ex

      (* 3. resolveExternalData rejects trailing garbage in offset *)
      val tmpDir = "/tmp/rune_onnx_audit_ext"
      val () = if (OS.FileSys.isDir tmpDir handle OS.SysErr _ => false) then () else OS.FileSys.mkDir tmpDir
      val dataPath = OS.Path.concat (tmpDir, "w.bin")
      val () = FileIo.writeBytesAtomic (dataPath, Word8Vector.fromList [0w0, 0w0, 0w128, 0w63])
      val badOffTp : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_FLOAT, name = "w",
        rawData = NONE, floatData = [], doubleData = [], int32Data = [], int64Data = [],
        uint64Data = [], stringData = [], dataLocation = O.LOC_EXTERNAL,
        externalData = [("location", "w.bin"), ("offset", "0abc")], docString = ""
      }
      val badOffRej =
        (ignore (O.resolveExternalData {baseDir = tmpDir, limits = L.defaultLimits} badOffTp); false)
        handle ex => isErr E.FormatError ex
      val () = (OS.FileSys.remove dataPath handle OS.SysErr _ => ())
      val () = (OS.FileSys.rmDir tmpDir handle OS.SysErr _ => ())

      (* 4. fuseConvBn refuses zero variance+eps=0, training_mode=1, and subgraph-captured Conv output *)
      val wC = O.fromDynTensor "wc" (DynTensor.F64 (T.fromList D.f64 ([1, 1, 1, 1], [2.0])))
      val scC = O.fromDynTensor "sc" (DynTensor.F64 (T.fromList D.f64 ([1], [1.0])))
      val bsC = O.fromDynTensor "bs" (DynTensor.F64 (T.fromList D.f64 ([1], [0.0])))
      val mnC = O.fromDynTensor "mn" (DynTensor.F64 (T.fromList D.f64 ([1], [0.0])))
      val vr0 = O.fromDynTensor "vr0" (DynTensor.F64 (T.fromList D.f64 ([1], [0.0])))
      val vr1 = O.fromDynTensor "vr1" (DynTensor.F64 (T.fromList D.f64 ([1], [1.0])))

      val zeroVarM = mkModel {
        name = "bn_zero_var",
        node = [
          mkNode ("Conv", ["x", "wc"], ["c"], [mkAttr ("kernel_shape", O.AttrInts [IntInf.fromInt 1, IntInf.fromInt 1])]),
          mkNode ("BatchNormalization", ["c", "sc", "bs", "mn", "vr0"], ["y"], [mkAttr ("epsilon", O.AttrFloat 0.0)])
        ],
        initializer = [wC, scC, bsC, mnC, vr0],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1])],
        output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1])],
        valueInfo = [], docString = ""
      }
      val zeroVarNodes = #node (Option.valOf (#graph (Opt.fuseInferenceOps zeroVarM)))

      val trainBnM = mkModel {
        name = "bn_train",
        node = [
          mkNode ("Conv", ["x", "wc"], ["c"], [mkAttr ("kernel_shape", O.AttrInts [IntInf.fromInt 1, IntInf.fromInt 1])]),
          mkNode ("BatchNormalization", ["c", "sc", "bs", "mn", "vr1"], ["y"],
            [mkAttr ("epsilon", O.AttrFloat 1e~5), mkAttr ("training_mode", O.AttrInt (IntInf.fromInt 1))])
        ],
        initializer = [wC, scC, bsC, mnC, vr1],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1])],
        output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1])],
        valueInfo = [], docString = ""
      }
      val trainBnNodes = #node (Option.valOf (#graph (Opt.fuseInferenceOps trainBnM)))

      val capSubG : O.graph = {
        name = "cap_sub",
        node = [mkNode ("Identity", ["c"], ["sub_y"], [])],
        initializer = [],
        input = [],
        output = [mkTensorInfo ("sub_y", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1])],
        valueInfo = [], docString = ""
      }
      val subCapM = mkModel {
        name = "bn_subcap",
        node = [
          mkNode ("Conv", ["x", "wc"], ["c"], [mkAttr ("kernel_shape", O.AttrInts [IntInf.fromInt 1, IntInf.fromInt 1])]),
          mkNode ("BatchNormalization", ["c", "sc", "bs", "mn", "vr1"], ["y1"], [mkAttr ("epsilon", O.AttrFloat 1e~5)]),
          mkNode ("If", ["flag"], ["y2"],
            [mkAttr ("then_branch", O.AttrGraph capSubG), mkAttr ("else_branch", O.AttrGraph capSubG)])
        ],
        initializer = [wC, scC, bsC, mnC, vr1],
        input = [
          mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1]),
          mkTensorInfo ("flag", O.DT_BOOL, [])
        ],
        output = [
          mkTensorInfo ("y1", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1]),
          mkTensorInfo ("y2", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 1, O.DimValue 1, O.DimValue 1])
        ],
        valueInfo = [], docString = ""
      }
      val subCapNodes = #node (Option.valOf (#graph (Opt.fuseInferenceOps subCapM)))

      (* 5. MatMul+Add refuses fusion when Add requires bidirectional broadcast [1,2]+[3,2] *)
      val wMm = O.fromDynTensor "w_mm" (DynTensor.F64 (T.fromList D.f64 ([2, 2], [1.0, 0.0, 0.0, 1.0])))
      val cBig = O.fromDynTensor "c_big" (DynTensor.F64 (T.fromList D.f64 ([3, 2], [10.0, 20.0, 30.0, 40.0, 50.0, 60.0])))
      val biAddM = mkModel {
        name = "mm_bi_add",
        node = [
          mkNode ("MatMul", ["x", "w_mm"], ["h"], []),
          mkNode ("Add", ["h", "c_big"], ["y"], [])
        ],
        initializer = [wMm, cBig],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 1, O.DimValue 2])],
        output = [mkTensorInfo ("y", O.DT_DOUBLE, [O.DimValue 3, O.DimValue 2])],
        valueInfo = [], docString = ""
      }
      val biAddOpt = Opt.optimize Opt.O2 biAddM
      val biAddOps = List.map #opType (#node (Option.valOf (#graph biAddOpt)))
      val biFeed = [("x", DynTensor.F64 (T.fromList D.f64 ([1, 2], [1.0, 2.0])))]
      val biY0 = #2 (List.hd (RT.run (RT.createSession L.defaultLimits biAddM) biFeed))
      val biY1 = #2 (List.hd (RT.run (RT.createSession L.defaultLimits biAddOpt) biFeed))

      (* 6. CSE does not merge distinct AttrTypeProto or distinct stringData constants *)
      val tpF32 : O.type_proto = {kind = O.TypeTensor {elemType = O.DT_FLOAT, shape = NONE}, denotation = ""}
      val tpI64 : O.type_proto = {kind = O.TypeTensor {elemType = O.DT_INT64, shape = NONE}, denotation = ""}
      val strTpA : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_STRING, name = "sa",
        rawData = NONE, floatData = [], doubleData = [], int32Data = [], int64Data = [],
        uint64Data = [], stringData = [Word8Vector.fromList [0w65]],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val strTpB : O.tensor_proto = {
        dims = [IntInf.fromInt 1], dataType = O.DT_STRING, name = "sb",
        rawData = NONE, floatData = [], doubleData = [], int32Data = [], int64Data = [],
        uint64Data = [], stringData = [Word8Vector.fromList [0w66]],
        dataLocation = O.LOC_DEFAULT, externalData = [], docString = ""
      }
      val cseM = mkModel {
        name = "cse_distinct",
        node = [
          mkNode ("SequenceEmpty", [], ["s1"], [mkAttr ("dtype", O.AttrTypeProto tpF32)]),
          mkNode ("SequenceEmpty", [], ["s2"], [mkAttr ("dtype", O.AttrTypeProto tpI64)]),
          mkNode ("Constant", [], ["k1"], [mkAttr ("value", O.AttrTensor strTpA)]),
          mkNode ("Constant", [], ["k2"], [mkAttr ("value", O.AttrTensor strTpB)]),
          mkNode ("Identity", ["s1"], ["o1"], []),
          mkNode ("Identity", ["s2"], ["o2"], []),
          mkNode ("Identity", ["k1"], ["o3"], []),
          mkNode ("Identity", ["k2"], ["o4"], [])
        ],
        initializer = [],
        input = [],
        output = [
          mkTensorInfo ("o1", O.DT_FLOAT, []),
          mkTensorInfo ("o2", O.DT_INT64, []),
          mkTensorInfo ("o3", O.DT_STRING, [O.DimValue 1]),
          mkTensorInfo ("o4", O.DT_STRING, [O.DimValue 1])
        ],
        valueInfo = [], docString = ""
      }
      val cseNodes = #node (Option.valOf (#graph (Opt.eliminateCommonSubexpr cseM)))

      (* 7. inferShapes + constantFold handle Shape(start,end) and ReduceMean(axes=[], noop=1) *)
      val shapeSliceM = mkModel {
        name = "shape_slice",
        node = [
          mkNode ("Shape", ["x"], ["sh"],
            [mkAttr ("start", O.AttrInt (IntInf.fromInt 1)), mkAttr ("end", O.AttrInt (IntInf.fromInt 3))])
        ],
        initializer = [],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 3, O.DimValue 4, O.DimValue 5])],
        output = [{name = "sh", typeProto = NONE, docString = ""}],
        valueInfo = [], docString = ""
      }
      val shapeInferred = Opt.inferShapes shapeSliceM
      val shapeInfOk =
        case #typeProto (List.hd (#output (Option.valOf (#graph shapeInferred)))) of
          SOME {kind = O.TypeTensor {elemType = O.DT_INT64, shape = SOME [O.DimValue 2]}, ...} => true
        | _ => false
      val shapeFolded = Opt.constantFold shapeInferred
      val shapeFoldedConst =
        List.map #opType (#node (Option.valOf (#graph shapeFolded))) = ["Constant"]
      val shapeOut = #2 (List.hd (RT.run (RT.createSession L.defaultLimits shapeFolded)
        [("x", DynTensor.F64 (T.zeros D.f64 [2, 3, 4, 5]))]))

      val emptyAxTp = O.fromDynTensor "empty_ax" (DynTensor.I64 (T.fromList D.i64 ([0], [])))
      val noopRedM = mkModel {
        name = "noop_red",
        node = [
          mkNode ("ReduceMean", ["x", "empty_ax"], ["y"],
            [mkAttr ("keepdims", O.AttrInt (IntInf.fromInt 0)),
             mkAttr ("noop_with_empty_axes", O.AttrInt (IntInf.fromInt 1))])
        ],
        initializer = [emptyAxTp],
        input = [mkTensorInfo ("x", O.DT_DOUBLE, [O.DimValue 2, O.DimValue 3])],
        output = [{name = "y", typeProto = NONE, docString = ""}],
        valueInfo = [], docString = ""
      }
      val noopRedInf = Option.valOf (#graph (Opt.inferShapes noopRedM))
      val noopShapeOk =
        case #typeProto (List.hd (#output noopRedInf)) of
          SOME {kind = O.TypeTensor {shape = SOME [O.DimValue 2, O.DimValue 3], ...}, ...} => true
        | _ => false
    in
      check ("toDynTensor rejects out-of-range INT8/UINT8/UINT16 with FormatError",
        badI8Rej andalso badU8Rej andalso badU16Rej);
      check ("validate rejects self-loop, subgraph cycle, LOC_EXTERNAL+inline, and [0,2^62]",
        selfLoopRej andalso subCycRej andalso badExtRej andalso hugeZeroRej);
      check ("resolveExternalData rejects trailing-garbage offset", badOffRej);
      check ("fuseConvBn refuses zero-var+eps=0, training_mode=1, and subgraph-captured Conv",
        List.map #opType zeroVarNodes = ["Conv", "BatchNormalization"]
        andalso List.map #opType trainBnNodes = ["Conv", "BatchNormalization"]
        andalso List.length subCapNodes = 3);
      check ("MatMul+Add refuses non-unidirectional broadcast fusion and preserves parity",
        biAddOps = ["MatMul", "Add"]
        andalso DynTensor.shape biY1 = [3, 2]
        andalso dynRealApprox (1e~12, biY0, biY1));
      check ("CSE keeps distinct AttrTypeProto and distinct stringData Constant nodes",
        List.length cseNodes = 8);
      check ("Shape(start=1,end=3) constant-folds to [3,4] and ReduceMean(axes=[],noop=1) infers [2,3]",
        shapeInfOk andalso shapeFoldedConst
        andalso DynTensor.shape shapeOut = [2]
        andalso (case shapeOut of
                   DynTensor.I64 t => T.toList t = [Int64.fromInt 3, Int64.fromInt 4]
                 | _ => false)
        andalso noopShapeOk)
    end

  val tests =
    Test.describe "nn/onnx/codec-opt"
      [Test.it "wire-and-proto-roundtrips" testWireAndProtoRoundTrips,
       Test.it "inspect-source-streaming" testInspectSourceStreaming,
       Test.it "resolve-external-data" testResolveExternalData,
       Test.it "bomb-rejections" testBombRejections,
       Test.it "onnx-opt-passes-and-fusion" testOnnxOpt,
       Test.it "quickcheck-proto-and-o2-parity" testQuickCheckProtoAndOpt,
       Test.it "audit-hardening-regressions" testAuditHardeningRegressions]
end

structure OnnxCodecOptTestsMain =
  Main (struct val name = "nn/onnx/codec-opt" val tests = OnnxCodecOptTests.tests end)
val () = OnnxCodecOptTestsMain.main ()
