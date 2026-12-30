(* libraries: test/unit binary encoding calendar checksum archive compress *)
(* ArjFormat: main & local header codecs, version-aware flags, DOS/Unix
   timestamps, DUAL_NAME_FLAG, extended headers ('U'/'O'/'o'/'E'/unknown),
   and Apache Commons Compress truncation & small-header edge cases. *)
structure ArjFormatTests =
struct
  val check = Expect.that

  val blaArjB64 =
    "YOorACILAQsQAAIAAHkHQwB5B0MAAAAAAAAAAAAAAAAAAAAAAABibGEuYXJqAAC8v0BTAABg6jkA" ^
    "LgsBCxAAAABavkY5HgAAAB4AAADu0ZsbAAAgAAAAAAAAANRwB0PUcAdDAAAAAHRlc3QxLnhtbAAA" ^
    "dftZBQAAPD94bWwgdmVyc2lvbj0iMS4wIj8+CjxlbXB0eS8+YOo5AC4LAQsQAAAAWr5GOR8AAAAf" ^
    "AAAAPVJ+dQAAIAAAAAAAAADUcAdD1HAHQwAAAAB0ZXN0Mi54bWwAAJgYMWcAADw/eG1sIHZlcnNp" ^
    "b249IjEuMCI/Pgo8ZW1wdHkvPgpg6gAA"

  fun decodeB64 s = Option.valOf (Base64.decodeWith Base64.standardLenient s)

  fun testFlagsAndVersions () =
    let
      val fOld = ArjFormat.parseMainFlags {raw = 0wx02, archiverVer = 4}
      val fNew = ArjFormat.parseMainFlags {raw = 0wx02, archiverVer = 11}
      val f32 = ArjFormat.parseMainFlags {raw = 0wx02, archiverVer = 102}
      val fAll = ArjFormat.parseMainFlags {raw = 0wxFF, archiverVer = 11}
      val lf = ArjFormat.parseLocalFlags 0wxAD
    in
      check ("ver 4 bit 0x02 is OLD_SECURED", #oldSecured fOld andalso not (#ansiCodepage fOld));
      check ("ver 11 bit 0x02 is ANSICODEPAGE", #ansiCodepage fNew andalso not (#oldSecured fNew));
      check ("ver 102 bit 0x02 is ANSICODEPAGE", #ansiCodepage f32 andalso not (#oldSecured f32));
      check ("ver 11 all flags", #garbled fAll andalso #volume fAll andalso #arjProtect fAll andalso
                                 #pathSym fAll andalso #backup fAll andalso #secured fAll andalso #dualName fAll);
      check ("local flags decode", #garbled lf andalso #volume lf andalso #extFile lf andalso #backup lf andalso #dualName lf);
      check ("usesUnixTimestamps Unix ver 11", ArjFormat.usesUnixTimestamps {hostOs = ArjFormat.Unix, archiverVer = 11});
      check ("usesUnixTimestamps Dos ver 11 false", not (ArjFormat.usesUnixTimestamps {hostOs = ArjFormat.Dos, archiverVer = 11}));
      check ("usesUnixTimestamps Unix ver 6 false", not (ArjFormat.usesUnixTimestamps {hostOs = ArjFormat.Unix, archiverVer = 6}))
    end

  fun testExtendedHeaders () =
    let
      val longTarget = String.concat (List.tabulate (12, fn _ => "subdir/")) ^ "leaf.txt"
      val cases = [
        ArjFormat.ExtUnixSpecial ArjFormat.UxFifo,
        ArjFormat.ExtUnixSpecial (ArjFormat.UxHardlink "orig.txt"),
        ArjFormat.ExtUnixSpecial (ArjFormat.UxSymlink "../rel.txt"),
        ArjFormat.ExtUnixSpecial (ArjFormat.UxSymlink longTarget), (* triggers 2-byte size >= 31 *)
        ArjFormat.ExtUnixSpecial (ArjFormat.UxBlockDev (Word8Vector.fromList [0wx08, 0wx01, 0wx00, 0wx00])),
        ArjFormat.ExtUnixSpecial (ArjFormat.UxCharDev (Word8Vector.fromList [0wx01, 0wx03, 0wx00, 0wx00])),
        ArjFormat.ExtOwnerName {user = "ruud", group = NONE},
        ArjFormat.ExtOwnerName {user = "ruud", group = SOME "staff"},
        ArjFormat.ExtOwnerNumeric {uid = 0w1000, gid = 0w100},
        ArjFormat.ExtOs2Ea {method = 0, uncompressedSize = 4, data = Byte.stringToBytes "EA01"},
        ArjFormat.ExtUnknown {id = 0wx58, data = Byte.stringToBytes "custom-vendor-blob"}
      ]
      fun checkOne eh =
        let
          val (id, payload) = ArjFormat.encodeExtHeader eh
          val dec = ArjFormat.decodeExtHeader (id, payload)
        in
          check ("ext header roundtrip", dec = eh)
        end
    in
      List.app checkOne cases
    end

  fun testDualNameAndHeaderRoundTrip () =
    let
      val exts = [
        ArjFormat.ExtOwnerName {user = "alice", group = SOME "dev"},
        ArjFormat.ExtOwnerNumeric {uid = 0w501, gid = 0w20},
        ArjFormat.ExtUnknown {id = 0wx5A, data = Byte.stringToBytes "opaque"}
      ]
      val hdr : Arj.entry_header = {
        name = "docs/spec.txt",
        fileType = ArjFormat.Binary,
        method = SOME ArjFormat.CompressedMost,
        mtime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)),
        atime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000100, 0)),
        ctime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1699999000, 0)),
        dosTime = NONE,
        fileMode = SOME 0wx81ED,
        comment = "entry note",
        extendedHeaders = exts,
        firstChapter = 0,
        lastChapter = 0,
        encryption = NONE,
        passwordModifier = NONE
      }
      val raw = Arj.createBytes Arj.defaultWriteOptions [{header = hdr, data = Byte.stringToBytes "hello R9 extended headers"}]
      val a = Arj.openBytes raw
      val e = Arj.entryAt (a, 0)
    in
      check ("R9 atime preserved", #atimeUtc e = #atime hdr);
      check ("R9 ctime preserved", #ctimeUtc e = #ctime hdr);
      check ("ownerName parsed", #ownerName e = SOME {user = "alice", group = SOME "dev"});
      check ("ownerNumeric parsed", #ownerNumeric e = SOME {uid = 0w501, gid = 0w20});
      check ("all 3 extended headers preserved", List.length (#extendedHeaders e) = 3);
      check ("comment preserved", #comment e = "entry note");
      Arj.close a
    end

  (* Mirrors Apache Commons Compress ArjArchiveInputStreamTest *)
  fun testCommonsBoundaryTruncations () =
    let
      val bla = decodeB64 blaArjB64
      (* Truncated main header cut points from ArjArchiveInputStreamTest *)
      val mainCuts = [0, 2, 3, 4, 5, 0x26, 0x2F, 0x30, 0x33, 0x34]
      (* Truncated local header cut points from ArjArchiveInputStreamTest *)
      val localCuts = [0x35, 0x37, 0x38, 0x39, 0x3A, 0x67, 0x72, 0x73, 0x76, 0x77, 0x78, 0x95]
      fun expectReject bytes =
        (let val a = Arj.openBytes bytes
         in List.app (fn e => ignore (Arj.readEntry (a, e))) (Arj.entries a); Arj.close a; false end)
        handle Arj.ArjError _ => true
      val () = List.app (fn cut =>
        check ("truncated main cut " ^ Int.toString cut,
          expectReject (Word8VectorSlice.vector (Word8VectorSlice.slice (bla, 0, SOME cut))))) mainCuts
      val () = List.app (fn cut =>
        check ("truncated local cut " ^ Int.toString cut,
          expectReject (Word8VectorSlice.vector (Word8VectorSlice.slice (bla, 0, SOME cut))))) localCuts
      (* Small first_hdr_size (0, 1, 10, 29) with valid CRC-32 must be rejected *)
      fun mkSmallMain sz =
        let
          val basic = Word8Array.array (sz + 2, 0w0)
          val () = if sz + 2 > 0 then Word8Array.update (basic, 0, Word8.fromInt sz) else ()
          val () = if sz + 2 > 6 then Word8Array.update (basic, 6, 0w2) else ()
          val bVec = Word8Array.vector basic
          val crc = Crc32.compute bVec
          val out = ByteBuf.new 64
          val () = ByteBuf.pushU16LE (out, ArjFormat.headerId)
          val () = ByteBuf.pushU16LE (out, sz + 2)
          val () = ByteBuf.pushBytes (out, bVec)
          val () = ByteBuf.pushU32LE (out, crc)
          val () = ByteBuf.pushU16LE (out, 0)
        in ByteBuf.toVector out end
      val () = List.app (fn sz =>
        check ("reject small first_hdr_size=" ^ Int.toString sz, expectReject (mkSmallMain sz))) [0, 1, 10, 29]
      (* Missing main header (starts directly with 0x60 0xEA 0x00 0x00) *)
      val () = check ("reject missing main header", expectReject ArjFormat.endOfArchiveMarker)
    in
      ()
    end

  fun testHeaderBoundsAndExtGuards () =
    let
      val hugeName = CharVector.tabulate (2700, fn _ => #"a")
      val () = Expect.raises ("createBytes rejects >2600-byte local header",
        fn Arj.ArjError {kind = Arj.HeaderLimitExceeded, ...} => true | _ => false,
        fn () => ignore (Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader hugeName, data = Word8Vector.fromList []}]))
      val () = Expect.raises ("parseMainHeaderBasic rejects short buffer cleanly",
        fn Fail _ => true | _ => false,
        fn () => ignore (ArjFormat.parseMainHeaderBasic {
          basicBytes = Word8Vector.fromList [0w30, 0w11, 0w1],
          headerCrc32 = 0w0,
          extendedHeaders = [],
          encodingOverride = NONE,
          textErrorMode = Encoding.Strict
        }))
      val truncUx = ArjFormat.decodeExtHeader (0wx55, Word8Vector.fromList [0wx5F, 0wx01])
    in
      check ("truncated 'U' extended header with sz0=31 falls back to ExtUnknown",
        case truncUx of ArjFormat.ExtUnknown _ => true | _ => false)
    end

  val tests =
    Test.describe "arj/format" [
      Test.it "flags-and-versions" testFlagsAndVersions,
      Test.it "extended-headers" testExtendedHeaders,
      Test.it "r9-headers-and-owners" testDualNameAndHeaderRoundTrip,
      Test.it "commons-compress-boundary-truncations" testCommonsBoundaryTruncations,
      Test.it "header-bounds-and-ext-guards" testHeaderBoundsAndExtGuards
    ]
end

structure ArjFormatMain =
  Main (struct val name = "arj/format" val tests = ArjFormatTests.tests end)
val () = ArjFormatMain.main ()
