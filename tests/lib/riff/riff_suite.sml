(* libraries: test/unit binary encoding riff *)
(* Unit tests for lib/riff: RIFF32, RIFX32, EBU Tech 3306 RF64/ds64, LIST/INFO
   with UTF-8/Windows-1252 decoding, strict vs lenient alignment, and surgical
   chunk editing (docs/plans/lib/audio.md, M1 & M9). *)
structure RiffSuiteTests =
struct
  val check = Expect.that

  fun testRiff32Rifx32AndRf64 () =
    let
      val c1 = {fourcc = "fmt ", data = Word8Vector.fromList [0w1, 0w2, 0w3]} (* odd length -> pad byte! *)
      val c2 = {fourcc = "data", data = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]}

      val b32 = Riff.encode {kind = Riff.Riff32, formType = "WAVE", ds64 = NONE, chunks = [c1, c2]}
      val d32 = Riff.parse Riff.strictLimits b32

      val bBe = Riff.encode {kind = Riff.Rifx32, formType = "TEST", ds64 = NONE, chunks = [c1, c2]}
      val dBe = Riff.parse Riff.strictLimits bBe

      val ds : Riff.ds64 = {
        riffSize = IntInf.fromInt 0, dataSize = IntInf.fromInt 0,
        sampleCount = IntInf.fromInt 123456, table = [("XTRA", IntInf.fromInt 9999999999)]
      }
      val b64 = Riff.encode {kind = Riff.Rf64, formType = "WAVE", ds64 = SOME ds, chunks = [c1, c2]}
      val h64 = Riff.inspectHeader b64
      val d64 = Riff.parse Riff.strictLimits b64
    in
      check ("RIFF32 odd-length pad byte roundtrips strictly",
             #kind d32 = Riff.Riff32 andalso #formType d32 = "WAVE" andalso #chunks d32 = [c1, c2]);
      check ("RIFX32 big-endian container roundtrips strictly",
             #kind dBe = Riff.Rifx32 andalso #formType dBe = "TEST" andalso #chunks dBe = [c1, c2]);
      check ("RF64 ds64 header, sampleCount64, and extra 64-bit table roundtrip strictly",
             #kind h64 = Riff.Rf64
             andalso (case #ds64 d64 of
                        SOME d => #sampleCount d = IntInf.fromInt 123456
                                  andalso #table d = [("XTRA", IntInf.fromInt 9999999999)]
                      | NONE => false)
             andalso #chunks d64 = [c1, c2])
    end

  fun testInfoAndSurgicalEdit () =
    let
      val info : Riff.info = {
        name = SOME "Nocturne", artist = SOME "Chopin", product = SOME "Op. 9",
        created = SOME "2026-12-16", comment = SOME "Studio master", genre = SOME "Classical",
        software = SOME "Rune lib/riff", copyright = SOME "Public Domain",
        engineer = SOME "Alice", technician = NONE, source = NONE, subject = NONE,
        keywords = NONE, medium = NONE, track = SOME "2", commissioned = NONE,
        extra = [("ICUS", "custom")]
      }
      val infoChunk = Option.valOf (Riff.encodeInfo info)
      val rtInfo = Riff.parseInfo (#data infoChunk)

      (* Missing final pad byte rejected in Strict mode, accepted in Lenient mode *)
      val oddChunk = {fourcc = "ODD ", data = Byte.stringToBytes "abc"}
      val rawGood = Riff.encode {kind = Riff.Riff32, formType = "TEST", ds64 = NONE, chunks = [oddChunk]}
      val trimmed = Word8VectorSlice.vector (Word8VectorSlice.slice (rawGood, 0, SOME (Word8Vector.length rawGood - 1)))
      val strictFails = (ignore (Riff.parse Riff.strictLimits trimmed); false) handle Riff.RiffError _ => true
      val lenientDoc = Riff.parse Riff.defaultLimits trimmed

      val cs1 = Riff.replaceChunk ({fourcc = "ODD ", data = Byte.stringToBytes "xyz1"}, #chunks lenientDoc)
      val cs2 = Riff.appendChunk ({fourcc = "END ", data = Byte.stringToBytes "ok"}, cs1)
    in
      check ("LIST/INFO metadata roundtrips all standard and extra fields",
             rtInfo = info);
      check ("Strict rejects missing trailing pad byte while Lenient recovers cleanly",
             strictFails andalso length (#chunks lenientDoc) = 1);
      check ("Surgical replaceChunk and appendChunk preserve chunk order",
             length cs2 = 2 andalso Option.isSome (Riff.findChunk ("END ", cs2)))
    end

  fun raisesCode (label : string, expected : Riff.error_code, f : unit -> 'a) : unit =
    Expect.raises (label, fn Riff.RiffError {code, ...} => code = expected | _ => false,
      fn () => ignore (f ()))

  fun mkNestedList (depth : int) : Riff.raw_chunk =
    if depth <= 1 then
      Riff.encodeListChunk Binary.LittleEndian ("LEAF", [{fourcc = "VAL ", data = Byte.stringToBytes "ok"}])
    else
      Riff.encodeListChunk Binary.LittleEndian ("NEST", [mkNestedList (depth - 1)])

  fun testAuditRegressions () =
    let
      val limDepth2 : Riff.limits = {
        mode = Riff.Strict,
        maxFileBytes = 1048576,
        maxChunkBytes = 1048576,
        maxChunks = 256,
        maxDepth = 2
      }
      val limDepth0 : Riff.limits = {
        mode = Riff.Strict,
        maxFileBytes = 1048576,
        maxChunkBytes = 1048576,
        maxChunks = 256,
        maxDepth = 0
      }

      (* 1. Nesting depth enforcement on scanChunks / parse / parseListChunks *)
      val nest2 = Riff.encode {kind = Riff.Riff32, formType = "TEST", ds64 = NONE, chunks = [mkNestedList 2]}
      val nest3 = Riff.encode {kind = Riff.Riff32, formType = "TEST", ds64 = NONE, chunks = [mkNestedList 3]}
      val deepList = Riff.encode {kind = Riff.Riff32, formType = "TEST", ds64 = NONE, chunks = [mkNestedList 40]}
      val flatDoc = Riff.encode {kind = Riff.Riff32, formType = "TEST", ds64 = NONE,
                                 chunks = [{fourcc = "DATA", data = Byte.stringToBytes "abcd"}]}

      val dOk = Riff.parse limDepth2 nest2
      val dFlat = Riff.parse limDepth0 flatDoc

      (* 2. Strict mode rejects missing pad byte inside LIST sub-chunks *)
      val oddList = Riff.encodeListChunk Binary.LittleEndian ("INFO", [{fourcc = "INAM", data = Byte.stringToBytes "abc"}])
      val trimmedListPayload =
        Word8VectorSlice.vector (Word8VectorSlice.slice (#data oddList, 0, SOME (Word8Vector.length (#data oddList) - 1)))
      val (_, lenSubs) = Riff.parseListChunks Riff.defaultLimits Binary.LittleEndian trimmedListPayload

      (* 3. Strict mode rejects declaredSize < 4 (smaller than 4-byte formType) *)
      val badDeclSize = Word8Vector.fromList [
        0wx52, 0wx49, 0wx46, 0wx46, (* RIFF *)
        0wx02, 0wx00, 0wx00, 0wx00, (* declaredSize = 2 < 4 *)
        0wx57, 0wx41, 0wx56, 0wx45, (* WAVE *)
        0wx4A, 0wx55, 0wx4E, 0wx4B, 0wx00, 0wx00, 0wx00, 0wx00
      ]
      val lenientBadDecl = Riff.parse Riff.defaultLimits badDeclSize

      (* 4. RF64 ds64 validation & truncated ds64 size near 2^32 - 1 (overflow check) *)
      val hugeDs64Hdr = Word8Vector.fromList [
        0wx52, 0wx46, 0wx36, 0wx34, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx57, 0wx41, 0wx56, 0wx45,
        0wx64, 0wx73, 0wx36, 0wx34, 0wxFF, 0wxFF, 0wxFF, 0wxFF
      ]

      (* 5. Negative limits rejected *)
      val negLim : Riff.limits = {
        mode = Riff.Strict, maxFileBytes = ~1, maxChunkBytes = 100, maxChunks = 10, maxDepth = 4
      }

      (* 6. Many extra INFO fields preserve order in O(n) *)
      val manyExtras = List.tabulate (50, fn i =>
        ("X" ^ (if i < 10 then "00" else "0") ^ Int.toString i, "val-" ^ Int.toString i))
      val extraInfo : Riff.info = {
        name = NONE, artist = NONE, product = NONE, created = NONE, comment = NONE,
        genre = NONE, software = NONE, copyright = NONE, engineer = NONE, technician = NONE,
        source = NONE, subject = NONE, keywords = NONE, medium = NONE, track = NONE,
        commissioned = NONE, extra = manyExtras
      }
      val extraRt = Riff.parseInfo (#data (Option.valOf (Riff.encodeInfo extraInfo)))

      (* 7. Nested chunk count bomb across LIST containers hits maxChunks *)
      val smallChunkLim : Riff.limits = {
        mode = Riff.Strict, maxFileBytes = 1048576, maxChunkBytes = 1048576, maxChunks = 5, maxDepth = 16
      }
      val listWith6Subs = Riff.encodeListChunk Binary.LittleEndian ("BOMB",
        List.tabulate (6, fn _ => {fourcc = "JUNK", data = Word8Vector.fromList [0w0, 0w0]}))
      val listBombDoc = Riff.encode {kind = Riff.Riff32, formType = "TEST", ds64 = NONE, chunks = [listWith6Subs]}
    in
      check ("depth=2 LIST accepted at maxDepth=2", length (#chunks dOk) = 1);
      check ("flat RIFF accepted at maxDepth=0", length (#chunks dFlat) = 1);
      raisesCode ("depth=3 LIST rejected at maxDepth=2", Riff.LimitExceeded,
        fn () => Riff.parse limDepth2 nest3);
      raisesCode ("depth=40 LIST bomb rejected at defaultLimits maxDepth=16", Riff.LimitExceeded,
        fn () => Riff.parse Riff.defaultLimits deepList);
      raisesCode ("maxDepth=0 rejects top-level LIST", Riff.LimitExceeded,
        fn () => Riff.parse limDepth0 nest2);
      raisesCode ("parseListChunks rejects maxDepth=0", Riff.LimitExceeded,
        fn () => Riff.parseListChunks limDepth0 Binary.LittleEndian (#data (mkNestedList 1)));
      raisesCode ("parseListChunks rejects nested LIST exceeding maxDepth=1", Riff.LimitExceeded,
        fn () => Riff.parseListChunks {mode = Riff.Strict, maxFileBytes = 1048576, maxChunkBytes = 1048576, maxChunks = 64, maxDepth = 1}
                                      Binary.LittleEndian (#data (mkNestedList 2)));
      raisesCode ("Strict parseListChunks rejects missing odd pad byte", Riff.InvalidChunk,
        fn () => Riff.parseListChunks Riff.strictLimits Binary.LittleEndian trimmedListPayload);
      check ("Lenient parseListChunks recovers missing odd pad byte", length lenSubs = 1);
      raisesCode ("Strict rejects declaredSize < 4", Riff.InvalidHeader,
        fn () => Riff.parse Riff.strictLimits badDeclSize);
      check ("Lenient tolerates declaredSize < 4", length (#chunks lenientBadDecl) = 1);
      raisesCode ("RF64 huge ds64 chunk size rejected without overflow", Riff.TruncatedData,
        fn () => Riff.inspectHeader hugeDs64Hdr);
      raisesCode ("encodeDs64 rejects negative size", Riff.InvalidDs64,
        fn () => Riff.encodeDs64 {riffSize = IntInf.fromInt ~1, dataSize = IntInf.fromInt 0, sampleCount = IntInf.fromInt 0, table = []});
      raisesCode ("negative limits rejected", Riff.LimitExceeded,
        fn () => Riff.scanChunks negLim flatDoc);
      raisesCode ("nested LIST chunk count bomb hits maxChunks", Riff.LimitExceeded,
        fn () => Riff.parse smallChunkLim listBombDoc);
      raisesCode ("invalid 3-char FourCC rejected", Riff.InvalidFourcc,
        fn () => Riff.encode {kind = Riff.Riff32, formType = "WAV", ds64 = NONE, chunks = []});
      check ("parseInfo preserves 50 extra tags in order", #extra extraRt = manyExtras)
    end

  val tests =
    Test.describe "riff/riff_suite"
      [Test.it "riff32-rifx32-and-rf64" testRiff32Rifx32AndRf64,
       Test.it "info-and-surgical-edit" testInfoAndSurgicalEdit,
       Test.it "audit-regressions" testAuditRegressions]
end

structure RiffSuiteMain = Main (struct val name = "riff/riff_suite" val tests = RiffSuiteTests.tests end)
val () = RiffSuiteMain.main ()
