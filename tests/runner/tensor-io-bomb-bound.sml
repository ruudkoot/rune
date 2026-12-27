(* Permanent 16 MiB capped-heap DoS bomb-resistance proof for `lib/tensor/io`
   (`TensorBundle`), verifying truncated/huge header lengths, excessive JSON
   metadata depth/size, tensor count (`maxEntries`) overflow, overlapping and
   out-of-bounds safetensors spans, and `maxBytes` / `maxElements` caps under:
     bin/runevm --heap-size 16777216 --heap-limit 16777216 *)
structure TensorIoBombBound =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure TB = TensorBundle

  val lim = E.defaultLimits

  val spec : TB.format_spec = {
    magic = "RML1",
    version = 1,
    formatName = "RML"
  }

  fun expectCode (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.TensorError {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun mkBundleRaw (magic : string, version : int,
                   jsonLenOverride : IntInf.int option,
                   stLenOverride : IntInf.int option,
                   jsonBytes : Word8Vector.vector,
                   stBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdr = Word8Array.array (24, 0w0)
      val mBytes = Byte.stringToBytes magic
      fun copyMagic i =
        if i >= 4 orelse i >= Word8Vector.length mBytes then ()
        else (Word8Array.update (hdr, i, Word8Vector.sub (mBytes, i)); copyMagic (i + 1))
      val () = copyMagic 0
      val () = Binary.setU32LE (hdr, 4, Word32.fromInt version)
      val () = Binary.setU64LE (hdr, 8,
        case jsonLenOverride of SOME n => n | NONE => IntInf.fromInt (Word8Vector.length jsonBytes))
      val () = Binary.setU64LE (hdr, 16,
        case stLenOverride of SOME n => n | NONE => IntInf.fromInt (Word8Vector.length stBytes))
    in
      Word8Vector.concat [Word8Array.vector hdr, jsonBytes, stBytes]
    end

  fun mkSafetensorsRaw (hdrLenOverride : IntInf.int option,
                        hdrJson : string,
                        payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdrBytes = Byte.stringToBytes hdrJson
      val lenArr = Word8Array.array (8, 0w0)
      val () = Binary.setU64LE (lenArr, 0,
        case hdrLenOverride of SOME n => n | NONE => IntInf.fromInt (Word8Vector.length hdrBytes))
    in
      Word8Vector.concat [Word8Array.vector lenArr, hdrBytes, payload]
    end

  (* ---- 1. Truncated / huge header lengths & O(1) virtual inspectSource ---- *)

  fun testHeaderLengthBombs () : bool =
    let
      val okJson = Byte.stringToBytes "{\"ok\":true}"
      val trunc0 = Word8Vector.fromList []
      val trunc12 = Word8Vector.tabulate (12, fn _ => 0w0)
      val trunc23 = Word8Vector.tabulate (23, fn _ => 0w0)
      val badMagic = mkBundleRaw ("BAD!", 1, NONE, NONE, okJson, Word8Vector.fromList [])
      val badVersion = mkBundleRaw ("RML1", 99, NONE, NONE, okJson, Word8Vector.fromList [])
      val zeroJson = mkBundleRaw ("RML1", 1, SOME (IntInf.fromInt 0), NONE, Word8Vector.fromList [], Word8Vector.fromList [])
      val hugeJsonLen = mkBundleRaw ("RML1", 1, SOME (IntInf.fromInt 0x7FFFFFFF), SOME (IntInf.fromInt 0),
                                     okJson, Word8Vector.fromList [])
      val hugeStLen = mkBundleRaw ("RML1", 1, NONE, SOME (IntInf.<< (IntInf.fromInt 1, 0w40)),
                                   okJson, Word8Vector.fromList [])
      val mismatchTrailing = Word8Vector.concat [
        mkBundleRaw ("RML1", 1, NONE, NONE, okJson, Word8Vector.fromList []),
        Word8Vector.fromList [0w1, 0w2]
      ]
      val badSpecMagic : TB.format_spec = {magic = "AB", version = 1, formatName = "bad"}
      val badSpecVer : TB.format_spec = {magic = "RML1", version = 0, formatName = "bad"}

      (* Virtual 64 MiB bundle ByteSource: inspectSource reads ONLY first 24 bytes *)
      val virtualJson = IntInf.fromInt 1024
      val virtualSt = IntInf.fromInt (64 * 1024 * 1024)
      val virtualTotal = IntInf.+ (IntInf.fromInt 24, IntInf.+ (virtualJson, virtualSt))
      val vHdrVec =
        let
          val arr = Word8Array.array (24, 0w0)
          val () = ListPair.app (fn (i, c) => Word8Array.update (arr, i, Word8.fromInt (Char.ord c)))
                                ([0, 1, 2, 3], String.explode "RML1")
          val () = Binary.setU32LE (arr, 4, Word32.fromInt 1)
          val () = Binary.setU64LE (arr, 8, virtualJson)
          val () = Binary.setU64LE (arr, 16, virtualSt)
        in
          Word8Array.vector arr
        end
      val vSrc = ByteSource.fromReader {
        size = virtualTotal,
        readAt = fn (off, n) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt n), IntInf.fromInt 24) then
            raise Fail "inspectSource read past 24-byte header!"
          else
            Word8VectorSlice.vector (Word8VectorSlice.slice (vHdrVec, IntInf.toInt off, SOME n)),
        close = fn () => ()
      }
      val vHdr = TB.inspectSource spec lim vSrc
      val tightByteLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = IntInf.fromInt 1048576,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val inspectTightOk = expectCode ("bundle-inspect-64mib-tight-maxBytes", [E.LimitExceeded],
        fn () => TB.inspectSource spec tightByteLim vSrc)
      val () = ByteSource.close vSrc
    in
      #magic vHdr = "RML1"
      andalso #version vHdr = 1
      andalso #safetensorsBytes vHdr = virtualSt
      andalso inspectTightOk
      andalso expectCode ("bundle-spec-bad-magic", [E.InvalidFormat],
        fn () => TB.encode badSpecMagic {meta = Json.Null, tensors = []})
      andalso expectCode ("bundle-spec-bad-version", [E.InvalidFormat],
        fn () => TB.encode badSpecVer {meta = Json.Null, tensors = []})
      andalso expectCode ("bundle-trunc-0", [E.InvalidFormat], fn () => TB.decode spec lim trunc0)
      andalso expectCode ("bundle-trunc-12", [E.InvalidFormat], fn () => TB.decode spec lim trunc12)
      andalso expectCode ("bundle-trunc-23", [E.InvalidFormat], fn () => TB.decode spec lim trunc23)
      andalso expectCode ("bundle-bad-magic", [E.InvalidFormat], fn () => TB.decode spec lim badMagic)
      andalso expectCode ("bundle-bad-version", [E.InvalidFormat], fn () => TB.decode spec lim badVersion)
      andalso expectCode ("bundle-zero-json-len", [E.InvalidFormat], fn () => TB.decode spec lim zeroJson)
      andalso expectCode ("bundle-2gib-json-len", [E.LimitExceeded], fn () => TB.decode spec lim hugeJsonLen)
      andalso expectCode ("bundle-1tib-st-len", [E.LimitExceeded], fn () => TB.decode spec lim hugeStLen)
      andalso expectCode ("bundle-trailing-mismatch", [E.InvalidFormat], fn () => TB.decode spec lim mismatchTrailing)
    end

  (* ---- 2. Excessive JSON metadata depth / size ---- *)

  fun testJsonMetadataBombs () : bool =
    let
      val deepJson =
        BombHarness.repeatStr ("[", 600) ^ "0" ^ BombHarness.repeatStr ("]", 600)
      val deepBundle = mkBundleRaw ("RML1", 1, NONE, NONE, Byte.stringToBytes deepJson, Word8Vector.fromList [])
      val malformedBundle = mkBundleRaw ("RML1", 1, NONE, NONE, Byte.stringToBytes "{\"a\": [1, 2", Word8Vector.fromList [])
      val bigJsonStr = "{\"pad\":\"" ^ BombHarness.repeatStr ("x", 4096) ^ "\"}"
      val bigJsonBundle = mkBundleRaw ("RML1", 1, NONE, NONE, Byte.stringToBytes bigJsonStr, Word8Vector.fromList [])
      val tightLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = IntInf.fromInt 1024,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
    in
      expectCode ("bundle-json-depth-600", [E.LimitExceeded], fn () => TB.decode spec lim deepBundle)
      andalso expectCode ("bundle-json-malformed", [E.InvalidFormat], fn () => TB.decode spec lim malformedBundle)
      andalso expectCode ("bundle-json-over-maxBytes", [E.LimitExceeded], fn () => TB.decode spec tightLim bigJsonBundle)
    end

  (* ---- 3. Tensor count overflow, shape/element caps, and maxBytes caps ---- *)

  fun testCountsAndResourceCaps () : bool =
    let
      val smallMeta = Json.Object [("model", Json.String "linear")]
      val t15 = List.tabulate (15, fn i => ("t" ^ Int.toString i, DT.pack (T.zeros D.u8 [2])))
      val bundle15 = TB.encode spec {meta = smallMeta, tensors = t15}
      val tightEntriesLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = #maxBytes lim,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = 10,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val tightElemsLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = IntInf.fromInt 20,
        maxBytes = #maxBytes lim,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val tightBytesLim : E.limits = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = IntInf.fromInt 128,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val bundle100f64 = TB.encode spec {
        meta = smallMeta,
        tensors = [("w", DT.pack (T.zeros D.f64 [100]))]
      }
      val okJson = Byte.stringToBytes "{\"ok\":true}"
      val stShapeOverflow = mkSafetensorsRaw (NONE,
        "{\"x\":{\"dtype\":\"F64\",\"shape\":[1000000000,1000000000],\"data_offsets\":[0,8]}}",
        Word8Vector.tabulate (8, fn _ => 0w0))
      val bundleShapeOverflow = mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stShapeOverflow)

      val ones40 = String.concatWith "," (List.tabulate (40, fn _ => "1"))
      val stRank40 = mkSafetensorsRaw (NONE,
        "{\"x\":{\"dtype\":\"U8\",\"shape\":[" ^ ones40 ^ "],\"data_offsets\":[0,1]}}",
        Word8Vector.fromList [0w0])
      val bundleRank40 = mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stRank40)

      val stHugeHdr = mkSafetensorsRaw (SOME (IntInf.fromInt 0x40000000), "{}", Word8Vector.fromList [])
      val bundleStHugeHdr = mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stHugeHdr)
    in
      expectCode ("bundle-maxEntries-15-over-10", [E.LimitExceeded],
        fn () => TB.decode spec tightEntriesLim bundle15)
      andalso expectCode ("bundle-maxElements-30-over-20", [E.LimitExceeded],
        fn () => TB.decode spec tightElemsLim bundle15)
      andalso expectCode ("bundle-maxElements-100-over-20", [E.LimitExceeded],
        fn () => TB.decode spec tightElemsLim bundle100f64)
      andalso expectCode ("bundle-maxBytes-over-128", [E.LimitExceeded],
        fn () => TB.decode spec tightBytesLim bundle100f64)
      andalso expectCode ("bundle-st-shape-overflow", [E.LimitExceeded],
        fn () => TB.decode spec lim bundleShapeOverflow)
      andalso expectCode ("bundle-st-rank-40", [E.LimitExceeded],
        fn () => TB.decode spec lim bundleRank40)
      andalso expectCode ("bundle-st-1gib-header", [E.LimitExceeded],
        fn () => TB.decode spec lim bundleStHugeHdr)
    end

  (* ---- 4. Overlapping / out-of-bounds / gap / mismatch entry spans ---- *)

  fun testEntrySpanBombs () : bool =
    let
      val okJson = Byte.stringToBytes "{\"ok\":true}"
      val stOverlap = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[0,4]},\"b\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[2,6]}}",
        Word8Vector.tabulate (6, fn _ => 0w0))
      val stOob = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[8],\"data_offsets\":[0,8]}}",
        Word8Vector.tabulate (4, fn _ => 0w0))
      val stGap = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[0,2]},\"b\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[4,6]}}",
        Word8Vector.tabulate (6, fn _ => 0w0))
      val stMismatch = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"F64\",\"shape\":[2,2],\"data_offsets\":[0,8]}}",
        Word8Vector.tabulate (8, fn _ => 0w0))
      val stNegOff = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[-4,0]}}",
        Word8Vector.tabulate (4, fn _ => 0w0))
    in
      expectCode ("bundle-st-overlapping-spans", [E.InvalidFormat],
        fn () => TB.decode spec lim (mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stOverlap)))
      andalso expectCode ("bundle-st-oob-span", [E.InvalidFormat],
        fn () => TB.decode spec lim (mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stOob)))
      andalso expectCode ("bundle-st-gap-span", [E.InvalidFormat],
        fn () => TB.decode spec lim (mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stGap)))
      andalso expectCode ("bundle-st-shape-span-mismatch", [E.InvalidFormat],
        fn () => TB.decode spec lim (mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stMismatch)))
      andalso expectCode ("bundle-st-negative-offset", [E.InvalidFormat],
        fn () => TB.decode spec lim (mkBundleRaw ("RML1", 1, NONE, NONE, okJson, stNegOff)))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "tensor-io-bomb-bound",
      checks = [
        ("header-length-bombs-and-o1-inspect", testHeaderLengthBombs),
        ("json-metadata-depth-and-size-bombs", testJsonMetadataBombs),
        ("counts-and-maxBytes-maxElements-caps", testCountsAndResourceCaps),
        ("overlapping-oob-entry-spans", testEntrySpanBombs)
      ]
    }
end

val () = TensorIoBombBound.main ()
