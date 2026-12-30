(* libraries: test/unit test/property random io binary tensor nn nn/llm *)
(* Black-box acceptance & QuickCheck tests for GgufQuant (all 24 ggml_type
   layouts, quantize/dequantize, fused vecDot/vecDotQuant/matVec/matMul parity
   vs Blas, TQ1_0/TQ2_0 ternary exactness, and NnBackend hook) and Gguf (v2 LE,
   v3 LE, v3 BE across all 13 KV types, alignment, O(header) streaming
   inspectSource, and bomb limits). *)
structure LlmGgufQuantTests =
struct
  structure GQ = GgufQuant
  structure G = Gguf
  structure E = NnError
  structure L = NnLimits
  structure B = NnBackend
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r32To64 (x : Real32.real) : real = Real32.toLarge x

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
    | isErr _ _ = false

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

  fun testAll24GgmlTypesAndFusedKernels () =
    let
      val allTypes = [
        (GQ.F32, 1, 4, false), (GQ.F16, 1, 2, false), (GQ.BF16, 1, 2, false), (GQ.F64, 1, 8, false),
        (GQ.I8, 1, 1, false), (GQ.I16, 1, 2, false), (GQ.I32, 1, 4, false), (GQ.I64, 1, 8, false),
        (GQ.Q4_0, 32, 18, true), (GQ.Q4_1, 32, 20, true),
        (GQ.Q5_0, 32, 22, true), (GQ.Q5_1, 32, 24, true),
        (GQ.Q8_0, 32, 34, true), (GQ.Q8_1, 32, 36, true),
        (GQ.Q2_K, 256, 84, true), (GQ.Q3_K, 256, 110, true),
        (GQ.Q4_K, 256, 144, true), (GQ.Q5_K, 256, 176, true),
        (GQ.Q6_K, 256, 210, true), (GQ.Q8_K, 256, 292, true),
        (GQ.IQ4_NL, 32, 18, true), (GQ.IQ4_XS, 256, 136, true),
        (GQ.TQ1_0, 256, 54, true), (GQ.TQ2_0, 256, 66, true)
      ]
      val () = List.app (fn (qt, bs, bb, isQ) =>
        let
          val id = GQ.typeToId qt
          val nm = GQ.typeName qt
        in
          check ("GgufQuant metadata " ^ nm,
            GQ.idToType id = qt
            andalso GQ.parseTypeName nm = SOME qt
            andalso GQ.parseTypeName (String.map Char.toLower nm) = SOME qt
            andalso GQ.blockSize qt = bs
            andalso GQ.blockBytes qt = bb
            andalso GQ.isQuantized qt = isQ
            andalso GQ.rowBytes qt 256 = (256 div bs) * bb
            andalso GQ.tensorBytes qt [2, 256] = IntInf.fromInt (2 * (256 div bs) * bb))
        end) allTypes

      (* Weight matrix [3, 256] & input activations [2, 256] / [256] *)
      val wF32 = T.tabulate D.f32 ([3, 256], fn [r, c] =>
        r32 (Math.sin (Real.fromInt (r * 17 + c) * 0.05) * 2.0) | _ => r32 0.0)
      val xVec = T.tabulate D.f32 ([256], fn [c] =>
        r32 (Math.cos (Real.fromInt c * 0.07) * 0.5) | _ => r32 0.0)
      val xMat = T.tabulate D.f32 ([2, 256], fn [r, c] =>
        r32 (Math.sin (Real.fromInt (r * 11 + c) * 0.04) * 0.5) | _ => r32 0.0)

      val quantTypes = [
        (GQ.F32, 1.0e~4, 1.0e~4),
        (GQ.F16, 1.0e~2, 1.0e~2),
        (GQ.BF16, 5.0e~2, 5.0e~2),
        (GQ.F64, 1.0e~4, 1.0e~4),
        (GQ.Q4_0, 0.25, 0.5),
        (GQ.Q4_1, 0.25, 0.5),
        (GQ.Q5_0, 0.15, 0.35),
        (GQ.Q5_1, 0.15, 0.35),
        (GQ.Q8_0, 0.05, 0.15),
        (GQ.Q8_1, 0.05, 0.15),
        (GQ.Q2_K, 0.55, 1.2),
        (GQ.Q3_K, 0.35, 0.8),
        (GQ.Q4_K, 0.25, 0.5),
        (GQ.Q5_K, 0.15, 0.35),
        (GQ.Q6_K, 0.08, 0.2),
        (GQ.Q8_K, 0.05, 0.15),
        (GQ.IQ4_NL, 0.30, 0.6),
        (GQ.IQ4_XS, 0.30, 0.6)
      ]
      val () = List.app (fn (qt, maxElemErr, maxDotErr) =>
        let
          val qw = GQ.quantize qt wF32
          val dq32 = GQ.dequantizeF32 qw
          val dq64 = GQ.dequantizeF64 qw
          val row0 = GQ.dequantizeRowF32 qt (#bytes qw, 0, 256)
          val row0_64 = GQ.dequantizeRowF64 qt (#bytes qw, 0, 256)

          (* Compare fused matVec / matMul / vecDot against Blas over dequantized weights *)
          val wRow0 = {qtype = qt, shape = [256],
                       bytes = Word8VectorSlice.vector (Word8VectorSlice.slice (#bytes qw, 0, SOME (GQ.rowBytes qt 256)))}
          val dFused = GQ.vecDot (wRow0, xVec)
          val xQ80 = GQ.quantize GQ.Q8_0 xVec
          val dQuant = GQ.vecDotQuant (wRow0, xQ80)
          val dRef = r32To64 (Blas.dot (row0, xVec))

          val mvFused = GQ.matVec (qw, xVec)
          val mvRef = Blas.mv (dq32, xVec)
          val mmFused = GQ.matMul (qw, xMat)
          val mmRef = Blas.matmul (xMat, T.transpose dq32)

          val elemDiff =
            ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
              0.0 (T.toList wF32, T.toList dq32)
          val mvDiff =
            ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
              0.0 (T.toList mvFused, T.toList mvRef)
          val mmDiff =
            ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
              0.0 (T.toList mmFused, T.toList mmRef)
          val dq64Diff =
            ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - b)))
              0.0 (T.toList dq32, T.toList dq64)
          val quantDotTol = Real.max (maxDotErr, 0.15)
        in
          check ("GgufQuant " ^ GQ.typeName qt ^ " roundtrip & fused parity",
            T.shape dq32 = [3, 256]
            andalso T.shape row0_64 = [256]
            andalso elemDiff <= maxElemErr
            andalso dq64Diff <= 1.0e~6
            andalso approx (maxDotErr, dFused, dRef)
            andalso approx (quantDotTol, dQuant, dRef)
            andalso mvDiff <= maxDotErr
            andalso mmDiff <= maxDotErr)
        end) quantTypes

      (* TQ1_0 & TQ2_0 exact ternary {-1, 0, +1} round-trip + fused matVec *)
      val wTern = T.tabulate D.f32 ([2, 256], fn [r, c] =>
        let val m = (r * 3 + c) mod 3
        in r32 (if m = 0 then ~1.0 else if m = 1 then 0.0 else 1.0) end
        | _ => r32 0.0)
      val () = List.app (fn tq =>
        let
          val qt = GQ.quantize tq wTern
          val dq = GQ.dequantizeF32 qt
          val maxErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                         0.0 (T.toList wTern, T.toList dq)
          val mvF = GQ.matVec (qt, xVec)
          val mvR = Blas.mv (dq, xVec)
          val mvErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                        0.0 (T.toList mvF, T.toList mvR)
        in
          check ("GgufQuant ternary " ^ GQ.typeName tq ^ " exact {-1,0,+1}",
            maxErr < 1.0e~4 andalso mvErr < 0.15)
        end) [GQ.TQ1_0, GQ.TQ2_0]

      (* Backend hooks #qgemv and #qgemm *)
      val hookCalls = ref 0
      val qHook : B.backend = {
        name = "q-hook",
        conv2dForward = fn _ => NONE,
        sdpaForward = fn _ => NONE,
        qgemv = fn _ => (hookCalls := !hookCalls + 1; NONE),
        qgemm = fn _ => (hookCalls := !hookCalls + 1; NONE),
        onnxEvalNode = fn _ => NONE
      }
      val q8w = GQ.quantize GQ.Q8_0 wF32
      val () = B.withBackend qHook (fn () =>
        (ignore (GQ.matVec (q8w, xVec));
         ignore (GQ.matMul (q8w, xMat))))
    in
      check ("NnBackend qgemv/qgemm hooks consulted", !hookCalls = 2)
    end

  fun testGgufEncodeDecodeStreamingAndBombs () =
    let
      val allKv = [
        ("k.u8", G.KvUInt8 250),
        ("k.i8", G.KvInt8 ~42),
        ("k.u16", G.KvUInt16 65000),
        ("k.i16", G.KvInt16 ~12345),
        ("k.u32", G.KvUInt32 (Word32.fromInt 123456)),
        ("k.i32", G.KvInt32 (Int32.fromInt ~98765)),
        ("k.f32", G.KvFloat32 (r32 3.25)),
        ("k.bool", G.KvBool true),
        ("k.str", G.KvString "hello-gguf"),
        ("k.arr_str", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a", G.KvString "b"]}),
        ("k.arr_i32", G.KvArray {elemType = G.KvTypeInt32, items = [G.KvInt32 (Int32.fromInt 7), G.KvInt32 (Int32.fromInt 9)]}),
        ("k.u64", G.KvUInt64 (IntInf.fromInt 9000000)),
        ("k.i64", G.KvInt64 (IntInf.fromInt ~9000000)),
        ("k.f64", G.KvFloat64 6.5),
        ("general.alignment", G.KvUInt32 (Word32.fromInt 64))
      ]
      val tF32 = GQ.quantize GQ.F32 (T.fromList D.f32 ([2, 4], List.tabulate (8, fn i => r32 (Real.fromInt i * 0.5))))
      val tQ80 = GQ.quantize GQ.Q8_0 (T.tabulate D.f32 ([2, 32], fn [r, c] => r32 (Real.fromInt (r * 7 - c) * 0.1) | _ => r32 0.0))
      val tF16 = GQ.quantize GQ.F16 (T.fromList D.f32 ([4], List.map r32 [1.0, ~2.0, 3.0, ~4.0]))
      val tBF16 = GQ.quantize GQ.BF16 (T.fromList D.f32 ([4], List.map r32 [0.5, ~1.5, 2.5, ~3.5]))
      val payload = {
        metadata = allKv,
        tensors = [("w.f32", tF32), ("w.q8", tQ80), ("w.f16", tF16), ("w.bf16", tBF16)]
      }

      val modes = [
        ("v2-LE", {version = 2, order = Binary.LittleEndian, alignment = 64}),
        ("v3-LE", {version = 3, order = Binary.LittleEndian, alignment = 64}),
        ("v3-BE", {version = 3, order = Binary.BigEndian, alignment = 64})
      ]
      val () = List.app (fn (tag, opts) =>
        let
          val bytes = G.encodeWith opts payload
          val src = ByteSource.fromBytes bytes
          val hdr = G.inspectSource L.defaultLimits src
          val dec32 = G.decodeTensorF32 L.defaultLimits src hdr "w.f32"
          val dec64 = G.decodeTensorF64 L.defaultLimits src hdr "w.q8"
          val decF16 = G.decodeTensorF32 L.defaultLimits src hdr "w.f16"
          val decBF16 = G.decodeTensorF32 L.defaultLimits src hdr "w.bf16"
          val dqQ8 = GQ.dequantizeF64 tQ80
          val q8Diff = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (a - b)))
                         0.0 (T.toList dec64, T.toList dqQ8)
        in
          check ("Gguf " ^ tag ^ " all 13 KV types + tensors round-trip",
            #version hdr = #version opts
            andalso #order hdr = #order opts
            andalso #alignment hdr = 64
            andalso IntInf.mod (#dataOffset hdr, IntInf.fromInt 64) = IntInf.fromInt 0
            andalso G.getInt hdr "k.u8" = SOME 250
            andalso G.getInt hdr "k.i8" = SOME ~42
            andalso G.getInt hdr "k.u16" = SOME 65000
            andalso G.getInt hdr "k.i16" = SOME ~12345
            andalso G.getInt hdr "k.u32" = SOME 123456
            andalso G.getInt hdr "k.i32" = SOME ~98765
            andalso approx (1.0e~6, Option.valOf (G.getReal hdr "k.f32"), 3.25)
            andalso G.getBool hdr "k.bool" = SOME true
            andalso G.getString hdr "k.str" = SOME "hello-gguf"
            andalso G.getStringArray hdr "k.arr_str" = SOME ["a", "b"]
            andalso G.getIntArray hdr "k.arr_i32" = SOME [7, 9]
            andalso G.getIntInf hdr "k.u64" = SOME (IntInf.fromInt 9000000)
            andalso G.getIntInf hdr "k.i64" = SOME (IntInf.fromInt ~9000000)
            andalso approx (1.0e~12, Option.valOf (G.getReal hdr "k.f64"), 6.5)
            andalso T.shape dec32 = [2, 4]
            andalso T.shape decF16 = [4]
            andalso T.shape decBF16 = [4]
            andalso q8Diff < 1.0e~9)
        end) modes

      (* Streaming O(header) test on a 1 GiB virtual ByteSource: payload never read *)
      val smallHdrBytes = G.encode {metadata = [("general.name", G.KvString "stream-test")], tensors = [("w.f32", tF32)]}
      val hdrLen = Word8Vector.length smallHdrBytes
      val touchedBeyond = ref false
      val virtualSrc = ByteSource.fromReader {
        size = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt (1024 * 1024)),
        readAt = (fn (off, len) =>
          let
            val offI = IntInf.toInt off
          in
            if offI >= hdrLen then touchedBeyond := true else ();
            Word8Vector.tabulate (len, fn i =>
              let val p = offI + i
              in if p < hdrLen then Word8Vector.sub (smallHdrBytes, p) else 0w0 end)
          end),
        close = fn () => ()
      }
      val hdrStream = G.inspectSource L.defaultLimits virtualSrc

      (* File write/read round-trip *)
      val tmpGguf = "/tmp/test_gguf_rw.gguf"
      val () = G.writeFileWith {version = 3, order = Binary.LittleEndian, alignment = 64} (tmpGguf, payload)
      val hdrFile = G.readHeaderFile L.defaultLimits tmpGguf
      val fileF32 = G.decodeTensorF32 L.defaultLimits (ByteSource.fromFile tmpGguf) hdrFile "w.f32"
      val () = OS.FileSys.remove tmpGguf handle _ => ()

      (* Bomb limit checks *)
      val tightLim : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 1, maxNodes = 10,
        maxTensorBytes = IntInf.fromInt 16, maxHeaderBytes = 64,
        maxStringBytes = 8, maxElements = IntInf.fromInt 4,
        maxEntries = 2, maxRank = 1, maxArrayLen = 1,
        maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
      }
      val srcFull = ByteSource.fromBytes
        (G.encodeWith {version = 3, order = Binary.LittleEndian, alignment = 64} payload)
      (* 3D flat-block Q8_0 conv weights [8, 80, 3] (1920 elems, divisible by 32) *)
      val convW = T.tabulate D.f32 ([8, 80, 3], fn [oC, iC, k] =>
        r32 (Real.fromInt (oC * 7 + iC - k * 3) * 0.02) | _ => r32 0.0)
      val convQt = GQ.quantize GQ.Q8_0 convW
      val convGgufBytes = G.encode {metadata = [], tensors = [("conv1.weight", convQt)]}
      val convSrc = ByteSource.fromBytes convGgufBytes
      val convHdr = G.inspectSource L.defaultLimits convSrc
      val convDec = G.decodeTensorF32 L.defaultLimits convSrc convHdr "conv1.weight"
      val convErr =
        ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
          0.0 (T.toList convW, T.toList convDec)
    in
      check ("inspectSource O(header) on 1 GiB virtual source does not read payload",
        not (!touchedBeyond)
        andalso G.getString hdrStream "general.name" = SOME "stream-test");
      check ("writeFileWith & readHeaderFile round-trip",
        T.shape fileF32 = [2, 4] andalso Option.isSome (G.findTensor hdrFile "w.q8"));
      check ("3D Q8_0 [8, 80, 3] flat block alignment round-trip",
        T.shape convDec = [8, 80, 3]
        andalso GQ.tensorBytes GQ.Q8_0 [8, 80, 3] = IntInf.fromInt (60 * 34)
        andalso convErr < 0.03);
      Expect.raises ("rowBytes still requires row alignment", isErr E.ShapeMismatch,
        fn () => ignore (GQ.rowBytes GQ.Q8_0 3));
      Expect.raises ("tensorBytes rejects non-divisible total elements", isErr E.ShapeMismatch,
        fn () => ignore (GQ.tensorBytes GQ.Q8_0 [3, 7, 5]));
      Expect.raises ("maxHeaderBytes bomb", isErr E.LimitExceeded,
        fn () => ignore (G.inspectSource tightLim srcFull));
      Expect.raises ("maxEntries bomb", isErr E.LimitExceeded,
        fn () => ignore (G.inspectSource {
          maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
          maxTensorBytes = IntInf.fromInt 10000, maxHeaderBytes = 100000,
          maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
          maxEntries = 2, maxRank = 8, maxArrayLen = 100,
          maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
        } srcFull));
      Expect.raises ("maxRank bomb", isErr E.LimitExceeded,
        fn () => ignore (G.inspectSource {
          maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
          maxTensorBytes = IntInf.fromInt 10000, maxHeaderBytes = 100000,
          maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
          maxEntries = 100, maxRank = 1, maxArrayLen = 100,
          maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
        } srcFull));
      Expect.raises ("maxArrayLen bomb", isErr E.LimitExceeded,
        fn () => ignore (G.inspectSource {
          maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
          maxTensorBytes = IntInf.fromInt 10000, maxHeaderBytes = 100000,
          maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
          maxEntries = 100, maxRank = 8, maxArrayLen = 1,
          maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
        } srcFull));
      Expect.raises ("invalid magic raises FormatError", isErr E.FormatError,
        fn () => ignore (G.inspectSource L.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "NOPE0000"))))
    end

  fun testQuickCheckQuantErrorBounds () =
    runProp ("gguf-quant-q80-error-bound", 40,
      Prop.forAllGen (Gen.intRange (1, 10000), Int.toString) (fn seed =>
        let
          val g0 = Random.fromSeed (Word64.fromInt seed)
          val (x64, _) = T.randUniform {low = ~1.0, high = 1.0} [2, 32] g0
          val x32 = T.cast D.f32 x64
          val qt = GQ.quantize GQ.Q8_0 x32
          val dq = GQ.dequantizeF32 qt
          val maxErr = ListPair.foldl (fn (a, b, mx) => Real.max (mx, Real.abs (r32To64 a - r32To64 b)))
                         0.0 (T.toList x32, T.toList dq)
        in
          Prop.holds (maxErr <= 0.02)
        end))

  fun testAuditHardeningRegressions () =
    let
      (* 1. Huge finite values (> FP16 max) quantize/dequantize without NaN across all block formats *)
      val hugeVec = T.tabulate D.f32 ([256], fn [i] =>
        if i = 0 then r32 1.0e6 else if i = 1 then r32 ~1.0e6 else r32 (Real.fromInt (i mod 7) * 100.0)
        | _ => r32 0.0)
      val allBlockTypes = [
        GQ.Q4_0, GQ.Q4_1, GQ.Q5_0, GQ.Q5_1, GQ.Q8_0, GQ.Q8_1,
        GQ.Q2_K, GQ.Q3_K, GQ.Q4_K, GQ.Q5_K, GQ.Q6_K, GQ.Q8_K,
        GQ.IQ4_NL, GQ.IQ4_XS, GQ.TQ1_0, GQ.TQ2_0
      ]
      val () = List.app (fn qt =>
        let
          val q = GQ.quantize qt hugeVec
          val dq = GQ.dequantizeF64 q
          val allFin = List.all Real.isFinite (T.toList dq)
        in
          check ("GgufQuant huge finite values stay finite for " ^ GQ.typeName qt, allFin)
        end) allBlockTypes

      (* 2. NaN inputs produce finite blocks and neutral 0 for NaN in Q4_0/Q5_0/Q3_K/Q6_K *)
      val nan32 = r32 (0.0 / 0.0)
      val nanBlock = T.tabulate D.f32 ([256], fn [i] =>
        if i = 0 then nan32 else if i = 1 then r32 4.0 else r32 0.0
        | _ => r32 0.0)
      val allNanBlock = T.tabulate D.f32 ([32], fn _ => nan32)
      val dqQ40Nan = GQ.dequantizeF64 (GQ.quantize GQ.Q4_0 nanBlock)
      val dqQ50Nan = GQ.dequantizeF64 (GQ.quantize GQ.Q5_0 nanBlock)
      val dqQ3kNan = GQ.dequantizeF64 (GQ.quantize GQ.Q3_K nanBlock)
      val dqQ6kNan = GQ.dequantizeF64 (GQ.quantize GQ.Q6_K nanBlock)
      val dqQ41AllNan = GQ.dequantizeF64 (GQ.quantize GQ.Q4_1 allNanBlock)
      val dqQ51AllNan = GQ.dequantizeF64 (GQ.quantize GQ.Q5_1 allNanBlock)

      (* 3. I32 / I64 quantize on 1e300 saturates without giant IntInf blowup *)
      val huge64 = T.fromList D.f64 ([2], [1.0e300, ~1.0e300])
      val dqI32 = GQ.dequantizeF64 (GQ.quantizeF64 GQ.I32 huge64)
      val dqI64 = GQ.dequantizeF64 (GQ.quantizeF64 GQ.I64 huge64)

      (* 4. Empty wrong-type GGUF arrays return NONE for mismatched typed getters *)
      val emptyArrBytes = G.encode {
        metadata = [
          ("empty.str", G.KvArray {elemType = G.KvTypeString, items = []}),
          ("empty.bool", G.KvArray {elemType = G.KvTypeBool, items = []}),
          ("empty.i32", G.KvArray {elemType = G.KvTypeInt32, items = []}),
          ("empty.f32", G.KvArray {elemType = G.KvTypeFloat32, items = []})
        ],
        tensors = []
      }
      val emptyArrHdr = G.inspectSource L.defaultLimits (ByteSource.fromBytes emptyArrBytes)

      (* 5. Nested GGUF_TYPE_ARRAY bomb exceeds cumulative maxArrayLen and maxMetadataDepth *)
      val inner3 = G.KvArray {elemType = G.KvTypeUInt8, items = [G.KvUInt8 1, G.KvUInt8 2, G.KvUInt8 3]}
      val nested2d = G.KvArray {elemType = G.KvTypeArray, items = [inner3, inner3, inner3]}
      val nestedBytes = G.encode {
        metadata = [("nested.bomb", nested2d)],
        tensors = []
      }
      val nestedSrc = ByteSource.fromBytes nestedBytes
      val limNestedArr : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
        maxTensorBytes = IntInf.fromInt 10000, maxHeaderBytes = 100000,
        maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
        maxEntries = 100, maxRank = 8, maxArrayLen = 5,
        maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
      }
      val limNestedDepth : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 1, maxNodes = 10,
        maxTensorBytes = IntInf.fromInt 10000, maxHeaderBytes = 100000,
        maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
        maxEntries = 100, maxRank = 8, maxArrayLen = 100,
        maxTokens = 10, maxMerges = 10, maxKvSeqLen = 10
      }

      (* 6. Malformed raw GGUF with non-power-of-two general.alignment = 3 *)
      val badAlignBuf = ByteBuf.new 128
      val () = ByteBuf.pushString (badAlignBuf, "GGUF")
      val () = ByteBuf.pushU32 Binary.LittleEndian (badAlignBuf, 0w3)
      val () = ByteBuf.pushU64 Binary.LittleEndian (badAlignBuf, IntInf.fromInt 0)
      val () = ByteBuf.pushU64 Binary.LittleEndian (badAlignBuf, IntInf.fromInt 1)
      val alignKey = "general.alignment"
      val () = ByteBuf.pushU64 Binary.LittleEndian (badAlignBuf, IntInf.fromInt (String.size alignKey))
      val () = ByteBuf.pushString (badAlignBuf, alignKey)
      val () = ByteBuf.pushU32 Binary.LittleEndian (badAlignBuf, 0w4) (* KvTypeUInt32 *)
      val () = ByteBuf.pushU32 Binary.LittleEndian (badAlignBuf, 0w3) (* invalid alignment 3 *)
      val badAlignBytes = ByteBuf.toVector badAlignBuf

      (* 7. Malformed raw GGUF with overlapping tensor spans *)
      val ovBuf = ByteBuf.new 256
      val () = ByteBuf.pushString (ovBuf, "GGUF")
      val () = ByteBuf.pushU32 Binary.LittleEndian (ovBuf, 0w3)
      val () = ByteBuf.pushU64 Binary.LittleEndian (ovBuf, IntInf.fromInt 2)
      val () = ByteBuf.pushU64 Binary.LittleEndian (ovBuf, IntInf.fromInt 0)
      fun pushTensorDesc (nm, off) =
        (ByteBuf.pushU64 Binary.LittleEndian (ovBuf, IntInf.fromInt (String.size nm));
         ByteBuf.pushString (ovBuf, nm);
         ByteBuf.pushU32 Binary.LittleEndian (ovBuf, 0w1);
         ByteBuf.pushU64 Binary.LittleEndian (ovBuf, IntInf.fromInt 16); (* 64 bytes of F32 *)
         ByteBuf.pushU32 Binary.LittleEndian (ovBuf, 0w0); (* F32 *)
         ByteBuf.pushU64 Binary.LittleEndian (ovBuf, IntInf.fromInt off))
      val () = pushTensorDesc ("t0", 0)
      val () = pushTensorDesc ("t1", 32) (* overlaps t0 [0, 64) *)
      val () = ByteBuf.padAlign (ovBuf, 32)
      val () = ByteBuf.pushBytes (ovBuf, Word8Vector.tabulate (128, fn _ => 0w0))
      val ovBytes = ByteBuf.toVector ovBuf
    in
      check ("NaN elements stay finite and neutral in Q4_0/Q5_0/Q3_K/Q6_K/Q4_1/Q5_1",
        List.all Real.isFinite (T.toList dqQ40Nan)
        andalso Real.== (hd (T.toList dqQ40Nan), 0.0)
        andalso List.all Real.isFinite (T.toList dqQ50Nan)
        andalso Real.== (hd (T.toList dqQ50Nan), 0.0)
        andalso List.all Real.isFinite (T.toList dqQ3kNan)
        andalso List.all Real.isFinite (T.toList dqQ6kNan)
        andalso List.all Real.isFinite (T.toList dqQ41AllNan)
        andalso List.all Real.isFinite (T.toList dqQ51AllNan));
      check ("I32/I64 quantizeF64 on 1e300 saturates cleanly",
        List.all Real.isFinite (T.toList dqI32)
        andalso List.all Real.isFinite (T.toList dqI64)
        andalso Real.== (hd (T.toList dqI32), 2147483647.0));
      check ("Gguf empty array getters respect elemType",
        G.getStringArray emptyArrHdr "empty.str" = SOME []
        andalso not (Option.isSome (G.getIntArray emptyArrHdr "empty.str"))
        andalso not (Option.isSome (G.getRealArray emptyArrHdr "empty.str"))
        andalso not (Option.isSome (G.getIntArray emptyArrHdr "empty.bool"))
        andalso not (Option.isSome (G.getRealArray emptyArrHdr "empty.bool"))
        andalso G.getIntArray emptyArrHdr "empty.i32" = SOME []
        andalso (case G.getRealArray emptyArrHdr "empty.i32" of SOME [] => true | _ => false)
        andalso not (Option.isSome (G.getIntArray emptyArrHdr "empty.f32"))
        andalso (case G.getRealArray emptyArrHdr "empty.f32" of SOME [] => true | _ => false));
      Expect.raises ("dequantizeRowF32 huge byteOffset raises FormatError not Overflow",
        isErr E.FormatError,
        fn () => ignore (GQ.dequantizeRowF32 GQ.F32 (Word8Vector.tabulate (16, fn _ => 0w0), 1073741820, 4)));
      Expect.raises ("nested GGUF_TYPE_ARRAY cumulative maxArrayLen bomb raises LimitExceeded",
        isErr E.LimitExceeded,
        fn () => ignore (G.inspectSource limNestedArr nestedSrc));
      Expect.raises ("nested GGUF_TYPE_ARRAY maxMetadataDepth bomb raises LimitExceeded",
        isErr E.LimitExceeded,
        fn () => ignore (G.inspectSource limNestedDepth nestedSrc));
      Expect.raises ("non-power-of-two GGUF alignment raises FormatError",
        isErr E.FormatError,
        fn () => ignore (G.inspectSource L.defaultLimits (ByteSource.fromBytes badAlignBytes)));
      Expect.raises ("overlapping GGUF tensor spans raises FormatError",
        isErr E.FormatError,
        fn () => ignore (G.inspectSource L.defaultLimits (ByteSource.fromBytes ovBytes)))
    end

  val tests =
    Test.describe "llm/gguf-quant"
      [Test.it "all-24-ggml-types-and-fused-kernels" testAll24GgmlTypesAndFusedKernels,
       Test.it "gguf-v2-v3-le-be-streaming-and-bombs" testGgufEncodeDecodeStreamingAndBombs,
       Test.it "quickcheck-quant-error-bounds" testQuickCheckQuantErrorBounds,
       Test.it "audit-hardening-regressions" testAuditHardeningRegressions]
end

structure LlmGgufQuantTestsMain =
  Main (struct val name = "llm/gguf-quant" val tests = LlmGgufQuantTests.tests end)
val () = LlmGgufQuantTestsMain.main ()
