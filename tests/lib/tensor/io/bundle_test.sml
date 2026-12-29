(* libraries: test/unit binary io json tensor tensor/io *)
(* Black-box acceptance tests for TensorBundle (24-byte container header +
   RFC 8785 JCS canonical JSON + embedded .safetensors, empty tensors,
   O(1)-memory inspectSource, readFile/writeAtomic, and malformed/bomb rejections). *)
structure TensorBundleTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure TB = TensorBundle

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  val spec : TB.format_spec = {
    magic = "TST1",
    version = 1,
    formatName = ".tst"
  }

  fun mkRawBundle (magic : string, version : int, jsonBytes : Word8Vector.vector, stBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdr = Word8Array.array (24, 0w0)
      val mBytes = Byte.stringToBytes magic
      val () =
        let fun cp i = if i >= 4 orelse i >= Word8Vector.length mBytes then ()
                       else (Word8Array.update (hdr, i, Word8Vector.sub (mBytes, i)); cp (i + 1))
        in cp 0 end
      val () = Binary.setU32LE (hdr, 4, Word32.fromInt version)
      val () = Binary.setU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length jsonBytes))
      val () = Binary.setU64LE (hdr, 16, IntInf.fromInt (Word8Vector.length stBytes))
    in
      Word8Vector.concat [Word8Array.vector hdr, jsonBytes, stBytes]
    end

  fun testRoundTripAndEmptyTensors () =
    let
      val lim = E.defaultLimits
      val meta = Json.Object [
        ("z_key", Json.String "hello"),
        ("a_num", Json.int 42),
        ("nested", Json.Array [Json.Bool true, Json.Null])
      ]
      val tW = T.fromList D.f64 ([2, 2], [1.0, ~2.5, 3.25, 4.0])
      val tI = T.fromList D.i32 ([3], List.map Int32.fromInt [10, ~20, 30])
      val enc = TB.encode spec {meta = meta, tensors = [("w", DT.pack tW), ("idx", DT.pack tI)]}

      val src = ByteSource.fromBytes enc
      val hdr = TB.inspectSource spec lim src
      val () = ByteSource.close src
      val dec = TB.decode spec lim enc

      fun findTensor (nm, xs) =
        case List.find (fn (k, _) => k = nm) xs of
          SOME (_, v) => v
        | NONE => Expect.fail ("missing tensor " ^ nm)

      (* Empty tensors = 0 safetensors bytes *)
      val encEmpty = TB.encode spec {meta = meta, tensors = []}
      val srcEmpty = ByteSource.fromBytes encEmpty
      val hdrEmpty = TB.inspectSource spec lim srcEmpty
      val () = ByteSource.close srcEmpty
      val decEmpty = TB.decode spec lim encEmpty

      (* writeAtomic / readFile roundtrip *)
      val tmpPath = OS.FileSys.tmpName () ^ ".tst"
      val () = TB.writeAtomic spec (tmpPath, {meta = meta, tensors = [("w", DT.pack tW)]})
      val decFile = TB.readFile spec lim tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()
    in
      check ("inspectSource header matches magic, version, and total length",
        #magic hdr = "TST1"
        andalso #version hdr = 1
        andalso IntInf.> (#jsonBytes hdr, IntInf.fromInt 0)
        andalso IntInf.> (#safetensorsBytes hdr, IntInf.fromInt 0)
        andalso IntInf.+ (IntInf.fromInt 24, IntInf.+ (#jsonBytes hdr, #safetensorsBytes hdr))
                = IntInf.fromInt (Word8Vector.length enc));
      check ("decode preserves canonical JSON meta and tensor values",
        Json.equal (#meta dec, meta)
        andalso List.length (#tensors dec) = 2
        andalso ListPair.all Real.== (T.toList (DT.unpackExn D.f64 (findTensor ("w", #tensors dec))), T.toList tW)
        andalso T.toList (DT.unpackExn D.i32 (findTensor ("idx", #tensors dec))) = T.toList tI);
      check ("empty tensors uses 0 safetensors bytes and decodes to []",
        #safetensorsBytes hdrEmpty = IntInf.fromInt 0
        andalso Json.equal (#meta decEmpty, meta)
        andalso List.null (#tensors decEmpty));
      check ("writeAtomic and readFile roundtrip",
        Json.equal (#meta decFile, meta)
        andalso List.length (#tensors decFile) = 1
        andalso ListPair.all Real.== (T.toList (DT.unpackExn D.f64 (findTensor ("w", #tensors decFile))), T.toList tW))
    end

  fun testStreamingInspectO1AndRejections () =
    let
      val lim = E.defaultLimits
      (* Virtual 64 MiB source: only first 24 bytes may be read by inspectSource *)
      val virtualJson = IntInf.fromInt 1024
      val virtualSt = IntInf.fromInt (64 * 1024 * 1024)
      val virtualTotal = IntInf.+ (IntInf.fromInt 24, IntInf.+ (virtualJson, virtualSt))
      val hdrArr = Word8Array.array (24, 0w0)
      val () = ListPair.app (fn (i, c) => Word8Array.update (hdrArr, i, Word8.fromInt (Char.ord c)))
                            ([0, 1, 2, 3], String.explode "TST1")
      val () = Binary.setU32LE (hdrArr, 4, Word32.fromInt 1)
      val () = Binary.setU64LE (hdrArr, 8, virtualJson)
      val () = Binary.setU64LE (hdrArr, 16, virtualSt)
      val hdrVec = Word8Array.vector hdrArr
      val vSrc = ByteSource.fromReader {
        size = virtualTotal,
        readAt = fn (off, n) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt n), IntInf.fromInt 24) then
            raise Fail "inspectSource read beyond 24-byte header"
          else
            Word8VectorSlice.vector (Word8VectorSlice.slice (hdrVec, IntInf.toInt off, SOME n)),
        close = fn () => ()
      }
      val vHdr = TB.inspectSource spec lim vSrc
      val () = ByteSource.close vSrc

      val goodJson = Byte.stringToBytes "{\"ok\":true}"
      val badMagic = mkRawBundle ("BAD!", 1, goodJson, Word8Vector.fromList [])
      val badVer = mkRawBundle ("TST1", 2, goodJson, Word8Vector.fromList [])
      val zeroJson = mkRawBundle ("TST1", 1, Word8Vector.fromList [], Word8Vector.fromList [])
      val truncated = Word8VectorSlice.vector (Word8VectorSlice.slice (badMagic, 0, SOME 12))
      val trailing = Word8Vector.concat [mkRawBundle ("TST1", 1, goodJson, Word8Vector.fromList []), Word8Vector.fromList [0w1]]
      val badJson = mkRawBundle ("TST1", 1, Byte.stringToBytes "{bad json", Word8Vector.fromList [])

      (* Tight maxBytes limit *)
      val tightLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = IntInf.fromInt 40,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val validSmall = TB.encode spec {
        meta = Json.Object [("payload", Json.String "012345678901234567890123456789")],
        tensors = []
      }

      (* Deep JSON bomb (> 512 depth) *)
      val deepStr = String.concat (List.tabulate (600, fn _ => "[")) ^ "0" ^ String.concat (List.tabulate (600, fn _ => "]"))
      val deepBomb = mkRawBundle ("TST1", 1, Byte.stringToBytes deepStr, Word8Vector.fromList [])

      (* Safetensors shape-overflow bomb inside bundle *)
      val stBombHdr = Byte.stringToBytes "{\"x\":{\"dtype\":\"F64\",\"shape\":[1000000000,1000000000],\"data_offsets\":[0,8]}}"
      val stLenBuf = Word8Array.array (8, 0w0)
      val () = Binary.setU64LE (stLenBuf, 0, IntInf.fromInt (Word8Vector.length stBombHdr))
      val stBombPayload = Word8Vector.concat [Word8Array.vector stLenBuf, stBombHdr, Word8Vector.tabulate (8, fn _ => 0w0)]
      val bundleWithStBomb = mkRawBundle ("TST1", 1, goodJson, stBombPayload)

      (* Invalid specs *)
      val badSpecMagic : TB.format_spec = {magic = "AB", version = 1, formatName = "bad"}
      val badSpecVer : TB.format_spec = {magic = "TST1", version = 0, formatName = "bad"}
      val zeroMaxLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = IntInf.fromInt 0,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
    in
      check ("inspectSource runs in O(1) memory on >64 MiB source",
        #magic vHdr = "TST1" andalso #safetensorsBytes vHdr = virtualSt);
      expectErr ("invalid spec magic rejected", E.InvalidFormat,
        fn () => TB.encode badSpecMagic {meta = Json.Null, tensors = []});
      expectErr ("invalid spec version rejected", E.InvalidFormat,
        fn () => TB.encode badSpecVer {meta = Json.Null, tensors = []});
      expectErr ("invalid limits (maxBytes=0) rejected with LimitExceeded", E.LimitExceeded,
        fn () => TB.decode spec zeroMaxLim validSmall);
      expectErr ("short header rejected with InvalidFormat", E.InvalidFormat,
        fn () => TB.decode spec lim truncated);
      expectErr ("bad magic rejected with InvalidFormat", E.InvalidFormat,
        fn () => TB.decode spec lim badMagic);
      expectErr ("wrong version rejected with InvalidFormat", E.InvalidFormat,
        fn () => TB.decode spec lim badVer);
      expectErr ("zero jsonBytes rejected with InvalidFormat", E.InvalidFormat,
        fn () => TB.decode spec lim zeroJson);
      expectErr ("length mismatch / trailing bytes rejected with InvalidFormat", E.InvalidFormat,
        fn () => TB.decode spec lim trailing);
      expectErr ("malformed JSON rejected with InvalidFormat", E.InvalidFormat,
        fn () => TB.decode spec lim badJson);
      expectErr ("exceeding maxBytes rejected with LimitExceeded", E.LimitExceeded,
        fn () => TB.decode spec tightLim validSmall);
      expectErr ("deep JSON nesting rejected with LimitExceeded", E.LimitExceeded,
        fn () => TB.decode spec lim deepBomb);
      expectErr ("embedded safetensors shape bomb rejected", E.LimitExceeded,
        fn () => TB.decode spec lim bundleWithStBomb)
    end

  val tests =
    Test.describe "tensor/io/bundle"
      [Test.it "roundtrip-and-empty-tensors" testRoundTripAndEmptyTensors,
       Test.it "streaming-inspect-o1-and-rejections" testStreamingInspectO1AndRejections]
end

structure TensorBundleTestsMain =
  Main (struct val name = "tensor/io/bundle" val tests = TensorBundleTests.tests end)
val () = TensorBundleTestsMain.main ()
