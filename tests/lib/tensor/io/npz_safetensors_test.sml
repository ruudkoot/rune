(* libraries: test/unit binary io zip json tensor tensor/io *)
(* Black-box acceptance tests for TensorNpz (listNames, compressed/uncompressed
   round-trips, ZIP bomb/entry-limit rejections) and TensorSafetensors
   (inspectHeader, inspectSource, decode/encode across F64/F32/F16/BF16/ints/
   Bool/0-size, metadata preservation, and strict header/offset rejections). *)
structure TensorNpzSafetensorsTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16
  structure T = Tensor
  structure DT = DynTensor
  structure Npz = TensorNpz
  structure ST = TensorSafetensors

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun expectAnyTensorErr (label, codes, f) =
    Expect.raises (label,
      fn E.TensorError {code, ...} => List.exists (fn c => c = code) codes | _ => false, f)

  fun r32 x = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun mkSafetensorsRaw (hdrJson : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdrBytes = Byte.stringToBytes hdrJson
      val hdrLen = Word8Vector.length hdrBytes
      val out = Word8Array.array (8 + hdrLen + Word8Vector.length payload, 0w0)
      val () = Binary.setU64LEW (out, 0, Word64.fromInt hdrLen)
      val () = Word8Array.copyVec {src = hdrBytes, dst = out, di = 8}
      val () = Word8Array.copyVec {src = payload, dst = out, di = 8 + hdrLen}
    in
      Word8Array.vector out
    end

  fun testNpzRoundTripsAndBombs () =
    let
      val lim = E.defaultLimits
      val a = T.fromList D.f64 ([2, 2], [1.5, ~2.5, 3.0, 4.5])
      val b = T.fromList D.i32 ([3], List.map Int32.fromInt [10, ~20, 30])
      val c = T.fromList D.bool ([2, 1], [true, false])
      val items = [("weights", DT.pack a), ("indices", DT.pack b), ("mask", DT.pack c)]

      val rawStore = Npz.encode {compress = false} items
      val rawDefl = Npz.encode {compress = true} items
      val namesStore = Npz.listNames lim rawStore
      val namesDefl = Npz.listNames lim rawDefl
      val decStore = Npz.decode lim rawStore
      val decDefl = Npz.decode lim rawDefl

      val tmpPath = "/tmp/rune_tensor_npz_test.npz"
      val () = Npz.writeFile {compress = true} (tmpPath, items)
      val decFile = Npz.readFile lim tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()

      (* Tight limits for bomb / entry-limit rejection *)
      val tightLim = {
        maxRank = #maxRank lim,
        maxElements = IntInf.fromInt 1000,
        maxBytes = IntInf.fromInt 1024,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = 2,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      (* Highly compressible 8000-byte zeros array encoded as deflated .npz *)
      val bigZeroNpz = Npz.encode {compress = true} [("zeros", DT.pack (T.zeros D.u8 [8000]))]
    in
      check ("listNames strips .npy and matches order",
        namesStore = ["weights", "indices", "mask"]
        andalso namesDefl = ["weights", "indices", "mask"]);
      check ("Store & Deflate round-trips preserve values",
        List.length decStore = 3 andalso List.length decDefl = 3
        andalso ListPair.all Real.== (T.toList (DT.unpackExn D.f64 (#2 (List.nth (decStore, 0)))), T.toList a)
        andalso T.toList (DT.unpackExn D.i32 (#2 (List.nth (decDefl, 1)))) = T.toList b
        andalso T.toList (DT.unpackExn D.bool (#2 (List.nth (decDefl, 2)))) = T.toList c
        andalso List.length decFile = 3);
      expectErr ("exceeding maxEntries raises LimitExceeded", E.LimitExceeded,
        fn () => Npz.listNames tightLim rawStore);
      expectAnyTensorErr ("deflate ZIP bomb exceeding maxBytes rejected", [E.LimitExceeded, E.InvalidFormat],
        fn () => Npz.decode tightLim bigZeroNpz);
      expectErr ("corrupt non-ZIP raises InvalidFormat", E.InvalidFormat,
        fn () => Npz.decode lim (Byte.stringToBytes "NOT_A_ZIP_ARCHIVE"))
    end

  fun testSafetensorsRoundTripsAndStrictValidation () =
    let
      val lim = E.defaultLimits
      val meta = [("format", "pt"), ("author", "rune")]
      val tF64 = T.fromList D.f64 ([2, 2], [1.0, ~2.5, 3.25, 4.0])
      val tF32 = T.fromList D.f32 ([2], [r32 0.5, r32 ~1.5])
      val tF16 = T.fromList D.f16 ([2], [F16.fromReal 1.0, F16.fromReal ~0.5])
      val tBF16 = T.fromList D.bf16 ([2], [BF16.fromReal 2.0, BF16.fromReal ~4.0])
      val tI64 = T.fromList D.i64 ([2], List.map Int64.fromInt [~99, 100])
      val tU8 = T.fromList D.u8 ([3], [0w1, 0w2, 0w255])
      val tBool = T.fromList D.bool ([2], [true, false])
      val tEmpty = T.zeros D.f32 [2, 0, 3]
      val tScalar = T.scalar D.i32 (Int32.fromInt 77)

      val items = [
        ("f64", DT.pack tF64), ("f32", DT.pack tF32), ("f16", DT.pack tF16),
        ("bf16", DT.pack tBF16), ("i64", DT.pack tI64), ("u8", DT.pack tU8),
        ("bool", DT.pack tBool), ("empty", DT.pack tEmpty), ("scalar", DT.pack tScalar)
      ]
      val enc = ST.encode {metadata = meta, tensors = items}
      val hdr = ST.inspectHeader lim enc
      val src = ByteSource.fromBytes enc
      val hdrSrc = ST.inspectSource lim src
      val () = ByteSource.close src
      val dec = ST.decode lim enc

      val tmpPath = "/tmp/rune_tensor_st_test.safetensors"
      val () = ST.writeFile (tmpPath, {metadata = meta, tensors = items})
      val decFile = ST.readFile lim tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()

      fun findTensor (name, xs) =
        case List.find (fn (k, _) => k = name) xs of
          SOME (_, v) => v
        | NONE => Expect.fail ("missing tensor " ^ name)

      (* Adversarial / malformed safetensors *)
      (* 1. 1 GiB header size *)
      val oneGibArr = Word8Array.array (16, 0w0)
      val () = Binary.setU64LEW (oneGibArr, 0, 0wx40000000)
      val oneGibBytes = Word8Array.vector oneGibArr
      (* 2. Overlapping offsets *)
      val overlapBytes = mkSafetensorsRaw (
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[0,4]},\"b\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[2,6]}}",
        Word8Vector.tabulate (6, fn _ => 0w0))
      (* 3. Gap between spans *)
      val gapBytes = mkSafetensorsRaw (
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[0,2]},\"b\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[4,6]}}",
        Word8Vector.tabulate (6, fn _ => 0w0))
      (* 4. Trailing unindexed bytes *)
      val trailBytes = mkSafetensorsRaw (
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[0,2]}}",
        Word8Vector.tabulate (5, fn _ => 0w0))
      (* 5. Shape vs span size mismatch *)
      val mismatchBytes = mkSafetensorsRaw (
        "{\"a\":{\"dtype\":\"F32\",\"shape\":[2,2],\"data_offsets\":[0,8]}}",
        Word8Vector.tabulate (8, fn _ => 0w0))
      (* 6. Negative dim *)
      val negDimBytes = mkSafetensorsRaw (
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[-2],\"data_offsets\":[0,2]}}",
        Word8Vector.tabulate (2, fn _ => 0w0))
    in
      check ("inspectHeader & inspectSource match metadata & entry count",
        #metadata hdr = meta andalso #metadata hdrSrc = meta
        andalso List.length (#entries hdr) = 9
        andalso List.length (#entries hdrSrc) = 9);
      check ("decode preserves all dtypes (F64/F32/F16/BF16/I64/U8/Bool/empty/scalar) & metadata",
        #metadata dec = meta andalso #metadata decFile = meta
        andalso ListPair.all Real.== (T.toList (DT.unpackExn D.f64 (findTensor ("f64", #tensors dec))), T.toList tF64)
        andalso ListPair.all Real32.== (T.toList (DT.unpackExn D.f32 (findTensor ("f32", #tensors dec))), T.toList tF32)
        andalso T.toList (DT.unpackExn D.f16 (findTensor ("f16", #tensors dec))) = T.toList tF16
        andalso T.toList (DT.unpackExn D.bf16 (findTensor ("bf16", #tensors dec))) = T.toList tBF16
        andalso T.toList (DT.unpackExn D.i64 (findTensor ("i64", #tensors dec))) = T.toList tI64
        andalso T.toList (DT.unpackExn D.u8 (findTensor ("u8", #tensors dec))) = T.toList tU8
        andalso T.toList (DT.unpackExn D.bool (findTensor ("bool", #tensors dec))) = T.toList tBool
        andalso T.shape (DT.unpackExn D.f32 (findTensor ("empty", #tensors dec))) = [2, 0, 3]
        andalso T.item (DT.unpackExn D.i32 (findTensor ("scalar", #tensors dec))) = Int32.fromInt 77);
      expectErr ("1 GiB header rejected with LimitExceeded", E.LimitExceeded,
        fn () => ST.inspectHeader lim oneGibBytes);
      expectErr ("overlapping offsets rejected with InvalidFormat", E.InvalidFormat,
        fn () => ST.inspectHeader lim overlapBytes);
      expectErr ("gap between spans rejected with InvalidFormat", E.InvalidFormat,
        fn () => ST.inspectHeader lim gapBytes);
      expectErr ("trailing unindexed bytes rejected with InvalidFormat", E.InvalidFormat,
        fn () => ST.inspectHeader lim trailBytes);
      expectErr ("shape-vs-byte-length mismatch rejected with InvalidFormat", E.InvalidFormat,
        fn () => ST.inspectHeader lim mismatchBytes);
      expectErr ("negative dim rejected with InvalidFormat", E.InvalidFormat,
        fn () => ST.inspectHeader lim negDimBytes)
    end

  val tests =
    Test.describe "tensor/io/npz_safetensors"
      [Test.it "npz-roundtrips-and-bombs" testNpzRoundTripsAndBombs,
       Test.it "safetensors-roundtrips-and-strict-validation" testSafetensorsRoundTripsAndStrictValidation]
end

structure TensorNpzSafetensorsTestsMain =
  Main (struct val name = "tensor/io/npz_safetensors" val tests = TensorNpzSafetensorsTests.tests end)
val () = TensorNpzSafetensorsTestsMain.main ()
