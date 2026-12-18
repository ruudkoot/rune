(* libraries: test/unit binary encoding calendar *)
(* Arj core: Apache Commons Compress bla.arj / bla.unix.arj golden tests,
   Methods 0-4, fallbackToStore, text mode CRLF normalization, CP437 / Win1252,
   SFX stub scanning with decoys, limits profiles, validate/verifyAll,
   Pretty.doc listing, and reproducible determinism. *)
structure ArjCoreTests =
struct
  val check = Expect.that

  val blaArjB64 =
    "YOorACILAQsQAAIAAHkHQwB5B0MAAAAAAAAAAAAAAAAAAAAAAABibGEuYXJqAAC8v0BTAABg6jkA" ^
    "LgsBCxAAAABavkY5HgAAAB4AAADu0ZsbAAAgAAAAAAAAANRwB0PUcAdDAAAAAHRlc3QxLnhtbAAA" ^
    "dftZBQAAPD94bWwgdmVyc2lvbj0iMS4wIj8+CjxlbXB0eS8+YOo5AC4LAQsQAAAAWr5GOR8AAAAf" ^
    "AAAAPVJ+dQAAIAAAAAAAAADUcAdD1HAHQwAAAAB0ZXN0Mi54bWwAAJgYMWcAADw/eG1sIHZlcnNp" ^
    "b249IjEuMCI/Pgo8ZW1wdHkvPgpg6gAA"

  val blaUnixArjB64 =
    "YOowACILAQIQAAIEaMVaUmjFWlIAAAAAAAAAAAAAAAAAAAAAAABibGEudW5peC5hcmoAANONOLMA" ^
    "AGDqOQAuCwECEAAAaDyI6kgeAAAAHgAAAO7RmxsAALQRAAAAAAAAL8VaUgTFWlIAAAAAdGVzdDEu" ^
    "eG1sAAC1FQ7WAAA8P3htbCB2ZXJzaW9uPSIxLjAiPz4KPGVtcHR5Lz5g6jkALgsBAhAAAGg8iOpI" ^
    "HwAAAB8AAAA9Un51AAC0EQAAAAAAAC/FWlIExVpSAAAAAHRlc3QyLnhtbAAAWPZmtAAAPD94bWwg" ^
    "dmVyc2lvbj0iMS4wIj8+CjxlbXB0eS8+CmDqAAA="

  fun decodeB64 s = Option.valOf (Base64.decodeWith Base64.standardLenient s)

  fun testCommonsBlaFixtures () =
    let
      val bla = decodeB64 blaArjB64
      val blaUnix = decodeB64 blaUnixArjB64
      val exp1 = "<?xml version=\"1.0\"?>\n<empty/>"
      val exp2 = "<?xml version=\"1.0\"?>\n<empty/>\n"

      val aDos = Arj.openBytes bla
      val () = check ("bla.arj entryCount=2", Arj.entryCount aDos = 2)
      val e1 = Arj.entryAt (aDos, 0)
      val e2 = Arj.entryAt (aDos, 1)
      val () = check ("bla.arj e1 name", #name e1 = "test1.xml")
      val () = check ("bla.arj e1 content", Byte.bytesToString (Arj.readEntry (aDos, e1)) = exp1)
      val () = check ("bla.arj e2 content", Byte.bytesToString (Arj.readEntry (aDos, e2)) = exp2)
      val () = check ("bla.arj DOS time 2008-10-06 23:50:52",
        #mtimeDos e1 = SOME (DateTime.makePlain (CivilDate.fromYmd {year = 2008, month = 10, day = 6},
                                                 TimeOfDay.fromHms {hour = 23, minute = 50, second = 52})))
      val () = check ("bla.arj unixMode is NONE", #unixMode e1 = NONE)
      val () = Arj.close aDos

      val aUnix = Arj.openBytes blaUnix
      val () = check ("bla.unix.arj entryCount=2", Arj.entryCount aUnix = 2)
      val u1 = Arj.entryAt (aUnix, 0)
      val u2 = Arj.entryAt (aUnix, 1)
      val () = check ("bla.unix.arj u1 content", Byte.bytesToString (Arj.readEntry (aUnix, u1)) = exp1)
      val () = check ("bla.unix.arj u2 content", Byte.bytesToString (Arj.readEntry (aUnix, u2)) = exp2)
      val () = check ("bla.unix.arj unixMode 0664",
        case #unixMode u1 of SOME m => Word32.andb (m, 0wx0FFF) = 0wx01B4 | NONE => false)
      val expUtc = DateTime.instantFromUtcPlain
        (DateTime.makePlain (CivilDate.fromYmd {year = 2008, month = 10, day = 6},
                             TimeOfDay.fromHms {hour = 21, minute = 50, second = 52}))
      val () = check ("bla.unix.arj UTC time 2008-10-06 21:50:52", #mtimeUtc u1 = SOME expUtc)
      val () = Arj.close aUnix
    in () end

  fun testAllMethodsTextModeAndEncodings () =
    let
      val big = Byte.stringToBytes (String.concat (List.tabulate (200, fn _ => "ARJ method test payload 0123456789\n")))
      fun mkH (nm, m, ft) : Arj.entry_header = {
        name = nm, fileType = ft, method = SOME m, mtime = NONE, atime = NONE, ctime = NONE,
        dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [],
        firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE
      }
      val specs = [
        {header = mkH ("m0.bin", ArjFormat.Store, ArjFormat.Binary), data = big},
        {header = mkH ("m1.bin", ArjFormat.CompressedMost, ArjFormat.Binary), data = big},
        {header = mkH ("m2.bin", ArjFormat.Compressed, ArjFormat.Binary), data = big},
        {header = mkH ("m3.bin", ArjFormat.CompressedFaster, ArjFormat.Binary), data = big},
        {header = mkH ("m4.bin", ArjFormat.CompressedFastest, ArjFormat.Binary), data = big},
        {header = mkH ("readme.txt", ArjFormat.CompressedMost, ArjFormat.Text), data = Byte.stringToBytes "line1\r\nline2\r\n"}
      ]
      val raw = Arj.createBytes Arj.defaultWriteOptions specs
      val a = Arj.openBytes raw
      val () = check ("6 entries created", Arj.entryCount a = 6)
      val () = check ("verifyAll clean", null (Arj.verifyAll a))
      val () = check ("validate valid", #valid (Arj.validate a))
      val () = check ("text mode CRLF -> LF", Arj.readEntryText (a, Arj.entryAt (a, 5)) = "line1\nline2\n")
      val listing = Arj.formatListing a
      val () = check ("Pretty listing contains names",
        String.isSubstring "m1.bin" listing andalso String.isSubstring "Method4" listing)
      val () = Arj.close a

      (* CP437 vs Windows-1252 (ANSICP_FLAG) *)
      val cafe = "caf\195\169.txt"
      val cp437Bytes = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader cafe, data = Byte.stringToBytes "ok"}]
      val aCp = Arj.openBytes cp437Bytes
      val () = check ("CP437 roundtrip cafe", #name (Arj.entryAt (aCp, 0)) = cafe)
      val () = Arj.close aCp

      val ansiOpts : Arj.write_options = {
        archiveName = "ansi.arj", comment = "euro \226\130\172", defaultMethod = ArjFormat.CompressedMost,
        fallbackToStore = true, hostOs = ArjFormat.Win32, encoding = Encoding.Windows1252,
        ansiCodepage = true, emitR9Timestamps = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false, encryption = NONE,
        passwordModifier = NONE, protectionFactor = NONE, maxStreamBufferBytes = 1048576
      }
      val euroName = "price_\226\130\172.txt"
      val ansiBytes = Arj.createBytes ansiOpts [{header = Arj.makeEntryHeader euroName, data = Byte.stringToBytes "10"}]
      val aAnsi = Arj.openBytes ansiBytes
      val () = check ("ANSICP flag set", #ansiCodepage (#flags (Arj.mainHeader aAnsi)))
      val () = check ("Win1252 euro filename", #name (Arj.entryAt (aAnsi, 0)) = euroName)
      val () = check ("Win1252 euro comment", Arj.comment aAnsi = "euro \226\130\172")
      val () = Arj.close aAnsi
    in () end

  fun testSfxDecoysAndReproducible () =
    let
      val bla = decodeB64 blaArjB64
      (* Craft bad-CRC decoy main header matching Apache Commons Compress testSelfExtractingArchive *)
      val decoyHdr =
        let
          val b = ByteBuf.new 40
          val () = ByteBuf.pushU16LE (b, ArjFormat.headerId)
          val () = ByteBuf.pushU16LE (b, 32)
          val () = ByteBuf.pushIntByte (b, 30)
          fun pad 0 = () | pad k = (ByteBuf.pushIntByte (b, if k = 26 then 2 else 0); pad (k - 1))
          val () = pad 31
          val () = ByteBuf.pushU32LE (b, 0wxDEADBEEF) (* wrong CRC *)
        in ByteBuf.toVector b end
      val sfxStubs = [
        Byte.stringToBytes "MZstub-bytes-here",
        ArjFormat.endOfArchiveMarker,
        Word8Vector.concat [Byte.stringToBytes "MZ", ArjFormat.endOfArchiveMarker, decoyHdr, Byte.stringToBytes "pad"]
      ]
      val () = List.app (fn stub =>
        let
          val combined = Word8Vector.concat [stub, bla]
          val a = Arj.openBytes combined
          val () = check ("SFX entryCount=2", Arj.entryCount a = 2)
          val () = check ("SFX prefixLength exact", Arj.prefixLength a = IntInf.fromInt (Word8Vector.length stub))
          val () = check ("SFX prefixBytes exact", Arj.prefixBytes a = stub)
          val () = Arj.close a
          val strictOpts = {limits = Arj.strictLimits, encodingOverride = NONE, textErrorMode = Encoding.Strict, normalizeTextMode = false}
        in
          Expect.raises ("strictLimits rejects SFX prefix",
            fn Arj.ArjError _ => true | _ => false,
            fn () => ignore (Arj.openBytesWith strictOpts combined))
        end) sfxStubs

      (* Reproducible determinism regardless of input order *)
      val s1 = [{header = Arj.makeEntryHeader "z.txt", data = Byte.stringToBytes "zeta"},
                {header = Arj.makeEntryHeader "a.txt", data = Byte.stringToBytes "alpha"}]
      val s2 = List.rev s1
      val r1 = Arj.createBytes Arj.reproducibleWriteOptions s1
      val r2 = Arj.createBytes Arj.reproducibleWriteOptions s2
    in
      check ("reproducible builds bit-for-bit identical", r1 = r2)
    end

  val tests =
    Test.describe "arj/core" [
      Test.it "commons-compress-bla-fixtures" testCommonsBlaFixtures,
      Test.it "methods-text-mode-and-encodings" testAllMethodsTextModeAndEncodings,
      Test.it "sfx-decoys-and-reproducible" testSfxDecoysAndReproducible
    ]
end

structure ArjCoreMain =
  Main (struct val name = "arj/core" val tests = ArjCoreTests.tests end)
val () = ArjCoreMain.main ()
