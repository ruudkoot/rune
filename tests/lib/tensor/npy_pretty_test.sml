(* libraries: test/unit binary io pretty rational tensor tensor/io *)
(* Black-box acceptance tests for TensorNpy (.npy v1.0/v2.0/v3.0, all 15
   unboxed dtypes, 0-D, zero-size, FOrder, BigEndian, ByteSource/ByteSink
   streaming, inspectHeader/inspectSource, malformed/bomb rejections) and
   TensorPretty (alignment, threshold/edgeItems ellipsis, showShape/showDtype/
   unicode, DynTensor formatting). *)
structure TensorNpyPrettyTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16
  structure T = Tensor
  structure DT = DynTensor
  structure Npy = TensorNpy
  structure TP = TensorPretty
  structure Q = Rational

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun r32 x = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun mkNpyWithVersion (maj : int, minV : int, dictStr : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val preLen = if maj = 1 then 10 else 12
      val rawLen = String.size dictStr + 1 (* + newline *)
      val rem = (preLen + rawLen) mod 64
      val pad = if rem = 0 then 0 else 64 - rem
      val hdrLen = rawLen + pad
      val hdrStr = dictStr ^ CharVector.tabulate (pad, fn _ => #" ") ^ "\n"
      val out = Word8Array.array (preLen + hdrLen + Word8Vector.length payload, 0w0)
      val magic = [0wx93, 0wx4E, 0wx55, 0wx4D, 0wx50, 0wx59]
      val () = ListPair.app (fn (i, b) => Word8Array.update (out, i, b)) ([0, 1, 2, 3, 4, 5], magic)
      val () = Word8Array.update (out, 6, Word8.fromInt maj)
      val () = Word8Array.update (out, 7, Word8.fromInt minV)
      val () =
        if maj = 1 then Binary.setU16LE (out, 8, hdrLen)
        else Binary.setU32LE (out, 8, Word32.fromInt hdrLen)
      val hdrBytes = Byte.stringToBytes hdrStr
      val () = Word8Array.copyVec {src = hdrBytes, dst = out, di = preLen}
      val () = Word8Array.copyVec {src = payload, dst = out, di = preLen + hdrLen}
    in
      Word8Array.vector out
    end

  fun testNpyAll15DtypesAndModes () =
    let
      val lim = E.defaultLimits
      fun roundTripDyn (label, dyn : DT.t) =
        let
          val enc = Npy.encode dyn
          val hdr = Npy.inspectHeader lim enc
          val dec = Npy.decode lim enc
        in
          check (label ^ " dtype & shape",
            #dtype hdr = DT.dtypeId dyn
            andalso #shape hdr = DT.shape dyn
            andalso DT.dtypeId dec = DT.dtypeId dyn
            andalso DT.shape dec = DT.shape dyn);
          dec
        end

      val tF64 = T.fromList D.f64 ([2, 2], [1.25, ~2.5, 0.0, 42.5])
      val tF32 = T.fromList D.f32 ([2], [r32 1.5, r32 ~3.25])
      val tF16 = T.fromList D.f16 ([2], [F16.fromReal 1.5, F16.fromReal ~0.25])
      val tBF16 = T.fromList D.bf16 ([2], [BF16.fromReal 2.0, BF16.fromReal ~8.0])
      val tC128 = T.fromList D.c128 ([2], [{re = 1.0, im = ~2.0}, {re = 3.5, im = 4.0}])
      val tC64 = T.fromList D.c64 ([1], [{re = r32 2.0, im = r32 ~1.0}])
      val tI64 = T.fromList D.i64 ([2], List.map Int64.fromInt [~1000000000, 999999999])
      val tI32 = T.fromList D.i32 ([2], List.map Int32.fromInt [~123456, 654321])
      val tI16 = T.fromList D.i16 ([2], List.map Int16.fromInt [~30000, 12345])
      val tI8 = T.fromList D.i8 ([2], List.map Int8.fromInt [~128, 127])
      val tU64 = T.fromList D.u64 ([2], [0w0, 0wxCAFEBABE])
      val tU32 = T.fromList D.u32 ([2], [0w1, 0wxDEADBEEF])
      val tU16 = T.fromList D.u16 ([2], [0w0, 0w65535])
      val tU8 = T.fromList D.u8 ([3], [0w0, 0w127, 0w255])
      val tBool = T.fromList D.bool ([3], [true, false, true])

      val dF64 = Npy.decodeAs lim D.f64 (Npy.encodeTyped tF64)
      val dF32 = DT.unpackExn D.f32 (roundTripDyn ("F32", DT.pack tF32))
      val dF16 = DT.unpackExn D.f16 (roundTripDyn ("F16", DT.pack tF16))
      val dBF16 = DT.unpackExn D.bf16 (roundTripDyn ("BF16", DT.pack tBF16))
      val dC128 = DT.unpackExn D.c128 (roundTripDyn ("C128", DT.pack tC128))
      val dC64 = DT.unpackExn D.c64 (roundTripDyn ("C64", DT.pack tC64))
      val dI64 = DT.unpackExn D.i64 (roundTripDyn ("I64", DT.pack tI64))
      val dI32 = DT.unpackExn D.i32 (roundTripDyn ("I32", DT.pack tI32))
      val dI16 = DT.unpackExn D.i16 (roundTripDyn ("I16", DT.pack tI16))
      val dI8 = DT.unpackExn D.i8 (roundTripDyn ("I8", DT.pack tI8))
      val dU64 = DT.unpackExn D.u64 (roundTripDyn ("U64", DT.pack tU64))
      val dU32 = DT.unpackExn D.u32 (roundTripDyn ("U32", DT.pack tU32))
      val dU16 = DT.unpackExn D.u16 (roundTripDyn ("U16", DT.pack tU16))
      val dU8 = DT.unpackExn D.u8 (roundTripDyn ("U8", DT.pack tU8))
      val dBool = DT.unpackExn D.bool (roundTripDyn ("Bool", DT.pack tBool))

      (* 0-D scalar & zero-size *)
      val s0 = T.scalar D.f64 ~7.5
      val s0Dec = Npy.decodeAs lim D.f64 (Npy.encodeTyped s0)
      val zEmpty = T.zeros D.i32 [2, 0, 3]
      val zEmptyDec = Npy.decodeAs lim D.i32 (Npy.encodeTyped zEmpty)

      (* FOrder preservation *)
      val fOrdSrc = T.asOrder T.FOrder (T.fromList D.i64 ([2, 3], List.map Int64.fromInt [1, 2, 3, 4, 5, 6]))
      val fOrdBytes = Npy.encodeTyped fOrdSrc
      val fOrdHdr = Npy.inspectHeader lim fOrdBytes
      val fOrdDec = Npy.decodeAs lim D.i64 fOrdBytes

      (* v2.0 & v3.0 headers + BigEndian >f8, >i4, >c16 *)
      val beF64 = BinaryFloat.encodeF64 (Binary.BigEndian, ~3.5)
      val npyV2 = mkNpyWithVersion (2, 0, "{'descr': '>f8', 'fortran_order': False, 'shape': (1,), }", beF64)
      val decV2 = Npy.decodeAs lim D.f64 npyV2

      val beI32Arr = Word8Array.array (8, 0w0)
      val () = Binary.setI32BE (beI32Arr, 0, ~42)
      val () = Binary.setI32BE (beI32Arr, 4, 123456)
      val npyV3 = mkNpyWithVersion (3, 0, "{'descr': '>i4', 'fortran_order': False, 'shape': (2,), }", Word8Array.vector beI32Arr)
      val decV3 = Npy.decodeAs lim D.i32 npyV3

      val beC16 = Word8Vector.concat [
        BinaryFloat.encodeF64 (Binary.BigEndian, 1.5),
        BinaryFloat.encodeF64 (Binary.BigEndian, ~2.25)
      ]
      val npyBeC16 = mkNpyWithVersion (1, 0, "{'descr': '>c16', 'fortran_order': False, 'shape': (1,), }", beC16)
      val decBeC16 = Npy.decodeAs lim D.c128 npyBeC16
    in
      check ("all 15 unboxed dtypes values preserved",
        ListPair.all Real.== (T.toList dF64, T.toList tF64)
        andalso ListPair.all Real32.== (T.toList dF32, T.toList tF32)
        andalso T.toList dF16 = T.toList tF16
        andalso T.toList dBF16 = T.toList tBF16
        andalso ListPair.all (fn (a, b) => Real.== (#re a, #re b) andalso Real.== (#im a, #im b))
                             (T.toList dC128, T.toList tC128)
        andalso ListPair.all (fn (a, b) => Real32.== (#re a, #re b) andalso Real32.== (#im a, #im b))
                             (T.toList dC64, T.toList tC64)
        andalso T.toList dI64 = T.toList tI64
        andalso T.toList dI32 = T.toList tI32
        andalso T.toList dI16 = T.toList tI16
        andalso T.toList dI8 = T.toList tI8
        andalso T.toList dU64 = T.toList tU64
        andalso T.toList dU32 = T.toList tU32
        andalso T.toList dU16 = T.toList tU16
        andalso T.toList dU8 = T.toList tU8
        andalso T.toList dBool = T.toList tBool);
      check ("0-D scalar and zero-size round-trip",
        T.shape s0Dec = [] andalso Real.== (T.item s0Dec, ~7.5)
        andalso T.shape zEmptyDec = [2, 0, 3] andalso T.isEmpty zEmptyDec);
      check ("FOrder preserved in .npy",
        #fortranOrder fOrdHdr andalso T.isFContiguous fOrdDec
        andalso T.toList fOrdDec = T.toList fOrdSrc);
      check ("v2.0 >f8, v3.0 >i4, >c16 decoded accurately",
        #version (Npy.inspectHeader lim npyV2) = (2, 0)
        andalso Real.== (T.item decV2, ~3.5)
        andalso #version (Npy.inspectHeader lim npyV3) = (3, 0)
        andalso T.toList decV3 = [Int32.fromInt ~42, Int32.fromInt 123456]
        andalso Real.== (#re (T.item decBeC16), 1.5)
        andalso Real.== (#im (T.item decBeC16), ~2.25))
    end

  fun testNpyStreamingAndErrors () =
    let
      val lim = E.defaultLimits
      val t = T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val (sink, getBytes) = ByteSink.toBytes ()
      val () = Npy.writeSink (sink, DT.pack t)
      val () = ByteSink.close sink
      val streamed = getBytes ()
      val src1 = ByteSource.fromBytes streamed
      val hdrSrc = Npy.inspectSource lim src1
      val decSrc = Npy.readSource lim src1
      val () = ByteSource.close src1

      (* writeFile / readFile *)
      val tmpPath = "/tmp/rune_tensor_npy_test.npy"
      val () = Npy.writeFile (tmpPath, DT.pack t)
      val fileDec = Npy.readFile lim tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()

      (* Error cases *)
      val badMagic = Byte.stringToBytes "NOTNUMPY0000"
      val badOverflow = mkNpyWithVersion (1, 0, "{'descr': '<f8', 'fortran_order': False, 'shape': (1000000000, 1000000000), }", Word8Vector.fromList [])
      val badNegDim = mkNpyWithVersion (1, 0, "{'descr': '<f8', 'fortran_order': False, 'shape': (-5,), }", Word8Vector.fromList [])
      val badDtype = mkNpyWithVersion (1, 0, "{'descr': '<U10', 'fortran_order': False, 'shape': (1,), }", Word8Vector.fromList [])
      val truncData = mkNpyWithVersion (1, 0, "{'descr': '<f8', 'fortran_order': False, 'shape': (4,), }", Word8Vector.fromList [0w1, 0w2])
    in
      check ("ByteSink/ByteSource inspectSource & readSource round-trip",
        #shape hdrSrc = [2, 3] andalso #dtype hdrSrc = D.F64
        andalso ListPair.all Real.== (T.toList (DT.unpackExn D.f64 decSrc), T.toList t));
      check ("writeFile / readFile round-trip",
        ListPair.all Real.== (T.toList (DT.unpackExn D.f64 fileDec), T.toList t));
      expectErr ("decodeAs wrong dtype raises DtypeMismatch", E.DtypeMismatch,
        fn () => Npy.decodeAs lim D.i32 streamed);
      expectErr ("encode boxed Rational raises UnsupportedDtype", E.UnsupportedDtype,
        fn () => Npy.encodeTyped (T.scalar D.rational Q.one));
      expectErr ("bad magic raises InvalidFormat", E.InvalidFormat,
        fn () => Npy.decode lim badMagic);
      expectErr ("shape overflow raises LimitExceeded", E.LimitExceeded,
        fn () => Npy.inspectHeader lim badOverflow);
      expectErr ("negative dim raises InvalidFormat", E.InvalidFormat,
        fn () => Npy.inspectHeader lim badNegDim);
      expectErr ("unsupported dtype string raises UnsupportedDtype", E.UnsupportedDtype,
        fn () => Npy.inspectHeader lim badDtype);
      expectErr ("truncated payload raises InvalidFormat", E.InvalidFormat,
        fn () => Npy.decode lim truncData)
    end

  fun testTensorPretty () =
    let
      val small = T.fromList D.i64 ([2, 3], List.map Int64.fromInt [1, 200, 3, 40, 5, 6])
      val sSmall = TP.toString small
      val big = T.arangeInt {start = 0, stop = 100, step = 1}
      val optsEll = {
        precision = 4, threshold = 10, edgeItems = 2, lineWidth = 80,
        suppressSmall = false, showShape = true, showDtype = true, unicode = true
      }
      val sBig = TP.toStringWith optsEll big
      val optsNoMeta = {
        precision = 2, threshold = 100, edgeItems = 2, lineWidth = 80,
        suppressSmall = true, showShape = false, showDtype = false, unicode = false
      }
      val sNoMeta = TP.toStringWith optsNoMeta (T.scalar D.f64 3.14159)
      val sDyn = TP.dynToString (DT.pack (T.zeros D.f16 [0]))
      val doc1 = TP.doc TP.defaultOptions small
      val doc2 = TP.docDyn TP.defaultOptions (DT.pack small)
    in
      check ("small tensor formatted with shape/dtype",
        String.isSubstring "200" sSmall
        andalso String.isSubstring "shape=[2, 3]" sSmall
        andalso String.isSubstring "int64" sSmall);
      check ("threshold/edgeItems triggers ... ellipsis",
        String.isSubstring "..." sBig
        andalso String.isSubstring "99" sBig
        andalso not (String.isSubstring "50" sBig));
      check ("showShape=false showDtype=false scalar",
        not (String.isSubstring "shape=" sNoMeta)
        andalso not (String.isSubstring "float64" sNoMeta)
        andalso String.isSubstring "3.14" sNoMeta);
      check ("dynToString empty F16 & Pretty.toString",
        String.isSubstring "float16" sDyn
        andalso Pretty.render 80 doc1 = Pretty.render 80 doc2);
      (* Regression: huge 1-D, adversarial high-rank [2]^16, huge edgeItems,
         and custom Boxed formatter preserving ~ characters verbatim *)
      let
        val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
        val huge1d = T.broadcastTo (T.scalar D.f64 1.5, [100000])
        val sHuge1d = TP.toString huge1d
        val hiRankShp = List.tabulate (16, fn _ => 2)
        val hiRank = T.broadcastTo (T.scalar D.i64 (Int64.fromInt 7), hiRankShp)
        val sHiRank = TP.toString hiRank
        val optsHugeEdge = {
          precision = 2, threshold = 10, edgeItems = maxI, lineWidth = 80,
          suppressSmall = true, showShape = true, showDtype = true, unicode = false
        }
        val sHugeEdge = TP.toStringWith optsHugeEdge (T.zeros D.f64 [15])
        val tildeDt = D.boxed {
          name = "TildeTag", zero = "a~b", exact = false,
          ring = NONE, field = NONE, ord = NONE,
          toString = fn s => s
        }
        val sBox0 = TP.toString (T.scalar tildeDt "x~y")
        val sBox1 = TP.toString (T.fromList tildeDt ([2], ["p~q", "r~s"]))
      in
        check ("huge 1-D broadcast summarizes without materializing all elements",
          String.isSubstring "..." sHuge1d andalso String.size sHuge1d < 500);
        check ("adversarial high-rank [2]^16 summarizes in bounded O(rank) time",
          String.isSubstring "..." sHiRank
          andalso String.isSubstring "7" sHiRank
          andalso String.size sHiRank < 500);
        check ("huge edgeItems avoids 2*e Int overflow",
          String.isSubstring "0.00" sHugeEdge);
        check ("custom Boxed formatter preserves ~ characters verbatim",
          String.isSubstring "x~y" sBox0
          andalso String.isSubstring "p~q" sBox1
          andalso String.isSubstring "r~s" sBox1)
      end
    end

  val tests =
    Test.describe "tensor/npy_pretty"
      [Test.it "npy-all-15-dtypes-and-versions" testNpyAll15DtypesAndModes,
       Test.it "npy-streaming-and-errors" testNpyStreamingAndErrors,
       Test.it "tensor-pretty-formatting" testTensorPretty]
end

structure TensorNpyPrettyTestsMain =
  Main (struct val name = "tensor/npy_pretty" val tests = TensorNpyPrettyTests.tests end)
val () = TensorNpyPrettyTestsMain.main ()
