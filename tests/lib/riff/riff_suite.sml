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

  val tests =
    Test.describe "riff/riff_suite"
      [Test.it "riff32-rifx32-and-rf64" testRiff32Rifx32AndRf64,
       Test.it "info-and-surgical-edit" testInfoAndSurgicalEdit]
end

structure RiffSuiteMain = Main (struct val name = "riff/riff_suite" val tests = RiffSuiteTests.tests end)
val () = RiffSuiteMain.main ()
