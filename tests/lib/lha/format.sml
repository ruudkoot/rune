(* libraries: test/unit binary unicode encoding calendar archive *)
(* Unit tests for LhaFormat: Header Levels 0-3, all 15 extended header types,
   0x00 common CRC-16, Level-1 skip_size, Level-2 padding, Shift_JIS 0x5C
   filename preservation, and Unix -lhd- S_IFLNK symlinks. *)
structure LhaFormatTests =
struct
  val check = Expect.that

  fun hexBytes (s : string) : Word8Vector.vector =
    Byte.stringToBytes (Option.valOf (Hex.decodeString s))

  fun testMethodOsLevelCodecs () =
    let
      val methods = [
        (LhaFormat.Lh0, "-lh0-"), (LhaFormat.Lh1, "-lh1-"), (LhaFormat.Lh4, "-lh4-"),
        (LhaFormat.Lh5, "-lh5-"), (LhaFormat.Lh6, "-lh6-"), (LhaFormat.Lh7, "-lh7-"),
        (LhaFormat.Lhx, "-lhx-"), (LhaFormat.Lk7, "-lk7-"), (LhaFormat.Lhd, "-lhd-"),
        (LhaFormat.Lzs, "-lzs-"), (LhaFormat.Lz4, "-lz4-"), (LhaFormat.Lz5, "-lz5-"),
        (LhaFormat.Pm0, "-pm0-"), (LhaFormat.Pm2, "-pm2-")
      ]
      val oses = [
        LhaFormat.Generic, LhaFormat.MsDos, LhaFormat.Os2, LhaFormat.Os9,
        LhaFormat.Os68k, LhaFormat.Human68k, LhaFormat.Unix, LhaFormat.MacOs,
        LhaFormat.Windows95, LhaFormat.WindowsNt, LhaFormat.Amiga, LhaFormat.Atari,
        LhaFormat.Lhark
      ]
    in
      List.app (fn (m, tag) =>
        (check ("methodToTag " ^ tag, LhaFormat.methodToTag m = tag);
         check ("methodFromTag " ^ tag, LhaFormat.methodFromTag tag = m);
         check ("isKnownMethodTag " ^ tag, LhaFormat.isKnownMethodTag tag))) methods;
      check ("unknown method", LhaFormat.methodFromTag "-zzz-" = LhaFormat.UnknownMethod "-zzz-");
      check ("unknown not known", not (LhaFormat.isKnownMethodTag "-zzz-"));
      List.app (fn os =>
        check ("hostOs roundtrip " ^ LhaFormat.hostOsName os,
               LhaFormat.hostOsFromByte (LhaFormat.hostOsToByte os) = os)) oses;
      check ("levels 0..3",
             LhaFormat.levelFromInt 0 = SOME LhaFormat.Level0 andalso
             LhaFormat.levelFromInt 1 = SOME LhaFormat.Level1 andalso
             LhaFormat.levelFromInt 2 = SOME LhaFormat.Level2 andalso
             LhaFormat.levelFromInt 3 = SOME LhaFormat.Level3 andalso
             LhaFormat.levelFromInt 4 = NONE);
      check ("codepages",
             LhaFormat.codepageToEncoding 932 = SOME Encoding.ShiftJis andalso
             LhaFormat.codepageToEncoding 65001 = SOME Encoding.Utf8 andalso
             LhaFormat.codepageToEncoding 437 = SOME Encoding.Cp437)
    end

  fun testHeaderLevelsAndExtHeaders () =
    let
      val tM = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000000)
      val tA = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000100)
      val tC = Option.valOf (ArchiveTime.unixU32ToInstant 0w1699999900)
      fun mkHdr lvl : LhaFormat.header = {
        level = lvl,
        method = LhaFormat.Lh5,
        hostOs = LhaFormat.Unix,
        kind = LhaFormat.File,
        name = "sub/dir/report.txt",
        rawFilename = Word8Vector.fromList [],
        rawDirectory = Word8Vector.fromList [],
        comment = if lvl = LhaFormat.Level0 then "" else "header note",
        compressedSize = IntInf.fromInt 1234,
        uncompressedSize = IntInf.fromInt 5678,
        crc16 = 0wxABCD,
        commonCrc16 = NONE,
        dosAttrs = 0wx20,
        mtimeDos = SOME (DateTime.instantToUtcPlain tM),
        mtimeUtc = SOME tM,
        atimeUtc = if lvl = LhaFormat.Level0 then NONE else SOME tA,
        ctimeUtc = if lvl = LhaFormat.Level0 then NONE else SOME tC,
        unixMode = SOME 0wx81ED,
        uid = SOME 1001,
        gid = SOME 1002,
        userName = if lvl = LhaFormat.Level0 then NONE else SOME "alice",
        groupName = if lvl = LhaFormat.Level0 then NONE else SOME "staff",
        codepage = if lvl = LhaFormat.Level0 then NONE else SOME 65001,
        extendedHeaders =
          if lvl = LhaFormat.Level0 then []
          else [LhaFormat.ExtFileSizes64 {compressedSize = IntInf.fromInt 1234, uncompressedSize = IntInf.fromInt 5678},
                LhaFormat.ExtUnknown {id = 0wx7E, data = Byte.stringToBytes "opaque"}]
      }
      fun checkLevel lvl =
        let
          val h0 = mkHdr lvl
          val raw = LhaFormat.encodeHeader {header = h0, encoding = Encoding.Utf8}
          val h1 = LhaFormat.parseRawHeader {
            rawBytes = raw,
            defaultEncoding = Encoding.Utf8,
            encodingOverride = NONE,
            textErrorMode = Encoding.Strict,
            normalizeDosCase = false
          }
        in
          check ("level roundtrip", #level h1 = lvl);
          check ("method roundtrip", #method h1 = LhaFormat.Lh5);
          check ("name roundtrip", #name h1 = "sub/dir/report.txt");
          check ("compressedSize roundtrip (incl Level 1 skip_size!)",
                 #compressedSize h1 = IntInf.fromInt 1234);
          check ("uncompressedSize roundtrip", #uncompressedSize h1 = IntInf.fromInt 5678);
          check ("crc16 roundtrip", #crc16 h1 = 0wxABCD);
          check ("unixMode roundtrip", #unixMode h1 = SOME 0wx81ED);
          check ("uid/gid roundtrip (0x51 GID before UID)",
                 #uid h1 = SOME 1001 andalso #gid h1 = SOME 1002);
          if lvl <> LhaFormat.Level0 then
            (check ("commonCrc16 present", Option.isSome (#commonCrc16 h1));
             check ("comment roundtrip", #comment h1 = "header note");
             check ("user/group roundtrip", #userName h1 = SOME "alice" andalso #groupName h1 = SOME "staff");
             check ("codepage roundtrip", #codepage h1 = SOME 65001);
             check ("Windows FILETIME roundtrip",
                    #ctimeUtc h1 = SOME tC andalso #atimeUtc h1 = SOME tA);
             check ("ExtUnknown preserved",
                    List.exists (fn LhaFormat.ExtUnknown {id = 0wx7E, data} => Byte.bytesToString data = "opaque" | _ => false)
                                (#extendedHeaders h1)))
          else ()
        end
    in
      List.app checkLevel [LhaFormat.Level0, LhaFormat.Level1, LhaFormat.Level2, LhaFormat.Level3]
    end

  fun testShiftJisTrail5cAndSymlink () =
    let
      (* U+8868 (0x95 0x5C), U+7533 (0x90 0x5C), U+80FD (0x94 0x5C), U+5341 (0x8F 0x5C) *)
      val sjisName = Utf8.implode [0x8868, 0x7533, 0x2F, 0x80FD, 0x5341, 0x2E, 0x74, 0x78, 0x74]
      fun checkSjis lvl =
        let
          val h0 : LhaFormat.header = {
            level = lvl, method = LhaFormat.Lh0, hostOs = LhaFormat.MsDos,
            kind = LhaFormat.File, name = sjisName,
            rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
            comment = "", compressedSize = IntInf.fromInt 0, uncompressedSize = IntInf.fromInt 0,
            crc16 = 0w0, commonCrc16 = NONE, dosAttrs = 0wx20,
            mtimeDos = SOME ArchiveTime.dosEpoch, mtimeUtc = NONE, atimeUtc = NONE, ctimeUtc = NONE,
            unixMode = NONE, uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
            codepage = SOME 932, extendedHeaders = []
          }
          val raw = LhaFormat.encodeHeader {header = h0, encoding = Encoding.ShiftJis}
          val h1 = LhaFormat.parseRawHeader {
            rawBytes = raw,
            defaultEncoding = Encoding.ShiftJis,
            encodingOverride = NONE,
            textErrorMode = Encoding.Strict,
            normalizeDosCase = false
          }
        in
          check ("Shift_JIS 0x5C kanji preserved intact", #name h1 = sjisName)
        end
      (* Unix -lhd- S_IFLNK symlink roundtrip across Levels 0, 1, 2, 3 *)
      fun checkSym lvl =
        let
          val h0 : LhaFormat.header = {
            level = lvl, method = LhaFormat.Lhd, hostOs = LhaFormat.Unix,
            kind = LhaFormat.Symlink "../target/file.txt", name = "links/cur",
            rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
            comment = "", compressedSize = IntInf.fromInt 0, uncompressedSize = IntInf.fromInt 0,
            crc16 = 0w0, commonCrc16 = NONE, dosAttrs = 0wx20,
            mtimeDos = SOME ArchiveTime.dosEpoch, mtimeUtc = ArchiveTime.unixU32ToInstant 0w1700000000,
            atimeUtc = NONE, ctimeUtc = NONE,
            unixMode = SOME 0wxA1FF, uid = SOME 1000, gid = SOME 1000,
            userName = NONE, groupName = NONE, codepage = NONE, extendedHeaders = []
          }
          val raw = LhaFormat.encodeHeader {header = h0, encoding = Encoding.Utf8}
          val h1 = LhaFormat.parseRawHeader {
            rawBytes = raw,
            defaultEncoding = Encoding.Utf8,
            encodingOverride = NONE,
            textErrorMode = Encoding.Strict,
            normalizeDosCase = false
          }
        in
          check ("symlink name roundtrip", #name h1 = "links/cur");
          check ("symlink target preserves slashes", #kind h1 = LhaFormat.Symlink "../target/file.txt")
        end
      (* Corrupt 0x00 common CRC-16 must raise Fail *)
      val h2Good = LhaFormat.encodeHeader {
        header = {
          level = LhaFormat.Level2, method = LhaFormat.Lh0, hostOs = LhaFormat.Unix,
          kind = LhaFormat.File, name = "a.txt",
          rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
          comment = "", compressedSize = IntInf.fromInt 0, uncompressedSize = IntInf.fromInt 0,
          crc16 = 0w0, commonCrc16 = NONE, dosAttrs = 0wx20,
          mtimeDos = NONE, mtimeUtc = NONE, atimeUtc = NONE, ctimeUtc = NONE,
          unixMode = NONE, uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
          codepage = NONE, extendedHeaders = []
        },
        encoding = Encoding.Utf8
      }
      val h2Bad = Word8Vector.tabulate (Word8Vector.length h2Good, fn i =>
        if i = 27 then Word8.xorb (Word8Vector.sub (h2Good, i), 0wxFF) else Word8Vector.sub (h2Good, i))
      val crcRejected =
        (ignore (LhaFormat.parseRawHeader {
           rawBytes = h2Bad, defaultEncoding = Encoding.Utf8, encodingOverride = NONE,
           textErrorMode = Encoding.Strict, normalizeDosCase = false}); false)
        handle Fail _ => true
    in
      List.app checkSjis [LhaFormat.Level0, LhaFormat.Level1, LhaFormat.Level2, LhaFormat.Level3];
      List.app checkSym [LhaFormat.Level0, LhaFormat.Level1, LhaFormat.Level2, LhaFormat.Level3];
      check ("corrupt 0x00 common CRC-16 rejected", crcRejected)
    end

  fun testAuthenticQuirks () =
    let
      (* Official libarchive CP932 fixture with 0x46=932 and 0x95 0x5C (U+8868).txt *)
      val cp932 = hexBytes
        "4d002d6c68302d080000000800000029a4834d200219484d070046a40300000b00018abf8e9a2e7478741b0041347080249ae5cb0174aae9319ae5cb0174aae9319ae5cb01060000d1230700008abf8e9a82a982c84b002d6c68302d04000000040000003ca4834d2002e85b4d070046a4030000090001955c2e7478741b00419a6513369ae5cb01a0eb113d9ae5cb01a0eb113d9ae5cb01060000ec2d0700006c69737400"
      val aCp = Lha.openBytes cp932
      val e0 = Lha.entryAt (aCp, 0)
      val e1 = Lha.entryAt (aCp, 1)
      (* OS-9/68k off-by-2 Level-2 header fixture from lhasa/lha_osk_201/h2_subdir.lzh *)
      val oskH2 = hexBytes
        "31002d6c68642d0000000000000000d0202c4c200200004b050050bfff070051000000000a0002737562646972ff030001000039002d6c68642d0000000000000000d0202c4c200200004b050050bfff07005100000000120002737562646972ff73756264697232ff030001000042002d6c68302d0c0000000c000000608f3d4b200278974b050050270007005100000000120002737562646972ff73756264697232ff0c000168656c6c6f2e747874000068656c6c6f20776f726c640a00"
      val aOsk = Lha.openBytes oskH2
      (* Amiga LHA 1.22 Level-2 missing trailing 0xFF in 0x02 directory *)
      val amigaH2 = hexBytes
        "41002d6c68302d0c0000000c0000006eb3a61302027897410c000168656c6c6f2e747874110002737562646972ff7375626469723205004002000500009ab5000068656c6c6f20776f726c640a00"
      val aAmiga = Lha.openBytes amigaH2
    in
      check ("cp932 entry 0 = U+6F22 U+5B57 .txt",
             #name e0 = Utf8.implode [0x6F22, 0x5B57, 0x2E, 0x74, 0x78, 0x74]);
      check ("cp932 entry 1 = U+8868 .txt (0x5C trail byte intact!)",
             #name e1 = Utf8.implode [0x8868, 0x2E, 0x74, 0x78, 0x74]);
      check ("cp932 entry 1 payload = list", Byte.bytesToString (Lha.readEntry (aCp, e1)) = "list");
      check ("OS-9/68k off-by-2 Level-2 parsed 3 entries", Lha.entryCount aOsk = 3);
      check ("OS-9/68k entry 2 payload", Byte.bytesToString (Lha.readEntry (aOsk, Lha.entryAt (aOsk, 2))) = "hello world\n");
      check ("Amiga 1.22 missing trailing 0xFF", #name (Lha.entryAt (aAmiga, 0)) = "subdir/subdir2/hello.txt");
      check ("Amiga 1.22 payload", Byte.bytesToString (Lha.readEntry (aAmiga, Lha.entryAt (aAmiga, 0))) = "hello world\n")
    end

  fun testSecurityAndFormatEdgeCases () =
    let
      fun expectFail f = (ignore (f ()); false) handle Fail _ => true
      fun parseRaw v = LhaFormat.parseRawHeader {
        rawBytes = v, defaultEncoding = Encoding.Utf8, encodingOverride = NONE,
        textErrorMode = Encoding.Strict, normalizeDosCase = false
      }

      (* 1. Leading 0xFF in 0x02 ExtDirectory preserves leading "/" -> AbsolutePath *)
      val absRaw =
        let
          (* Build Level 2 header with 0x02 = [0xFF, 'e', 't', 'c', 0xFF] and 0x01 = "passwd" *)
          val b = ByteBuf.new 48
          val ext02 = Word8Vector.fromList [0wxFF, 0wx65, 0wx74, 0wx63, 0wxFF]
          val ext01 = Byte.stringToBytes "passwd"
          val totalSz = 24 + (3 + Word8Vector.length ext02) + (3 + Word8Vector.length ext01) + 2
        in
          ByteBuf.pushU16LE (b, totalSz);
          ByteBuf.pushString (b, "-lh0-");
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushIntByte (b, 0x20);
          ByteBuf.pushIntByte (b, 2);
          ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushIntByte (b, Char.ord #"U");
          ByteBuf.pushU16LE (b, 3 + Word8Vector.length ext02);
          ByteBuf.pushIntByte (b, 0x02);
          ByteBuf.pushBytes (b, ext02);
          ByteBuf.pushU16LE (b, 3 + Word8Vector.length ext01);
          ByteBuf.pushIntByte (b, 0x01);
          ByteBuf.pushBytes (b, ext01);
          ByteBuf.pushU16LE (b, 0);
          ByteBuf.toVector b
        end
      val absHdr = parseRaw absRaw

      (* 2. Level 3 extended header length 0xFFFFFFFF (integer overflow attack) rejected cleanly *)
      val l3Overflow =
        let val b = ByteBuf.new 40
        in
          ByteBuf.pushU16LE (b, 4);
          ByteBuf.pushString (b, "-lh0-");
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushIntByte (b, 0x20);
          ByteBuf.pushIntByte (b, 3);
          ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushIntByte (b, Char.ord #"U");
          ByteBuf.pushU32LE (b, 0w36);
          ByteBuf.pushU32LE (b, 0wxFFFFFFFF);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.toVector b
        end

      (* 3. Unterminated Level 2 extended header chain rejected *)
      val l2Unterm =
        let val b = ByteBuf.new 32
        in
          ByteBuf.pushU16LE (b, 28);
          ByteBuf.pushString (b, "-lh0-");
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushIntByte (b, 0x20);
          ByteBuf.pushIntByte (b, 2);
          ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushIntByte (b, Char.ord #"U");
          ByteBuf.pushU16LE (b, 4); (* 24 + 4 = 28, leaves 0 bytes for 0x0000 terminator! *)
          ByteBuf.pushIntByte (b, 0x01);
          ByteBuf.pushIntByte (b, Char.ord #"a");
          ByteBuf.toVector b
        end

      (* 4. Level 1 skip_size > 4 GiB rejected on encode (no silent 32-bit wrap) *)
      val hugeCompHdr : LhaFormat.header = {
        level = LhaFormat.Level1, method = LhaFormat.Lh0, hostOs = LhaFormat.Unix,
        kind = LhaFormat.File, name = "huge.bin",
        rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
        comment = "",
        compressedSize = IntInf.<< (IntInf.fromInt 1, 0w32),
        uncompressedSize = IntInf.<< (IntInf.fromInt 1, 0w32),
        crc16 = 0w0, commonCrc16 = NONE, dosAttrs = 0wx20,
        mtimeDos = NONE, mtimeUtc = NONE, atimeUtc = NONE, ctimeUtc = NONE,
        unixMode = NONE, uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
        codepage = NONE, extendedHeaders = []
      }

      (* 5. ExtDosAttrs (0x40) roundtrips on Level 2 *)
      val dosAttrHdr : LhaFormat.header = {
        level = LhaFormat.Level2, method = LhaFormat.Lh0, hostOs = LhaFormat.MsDos,
        kind = LhaFormat.File, name = "ro.txt",
        rawFilename = Word8Vector.fromList [], rawDirectory = Word8Vector.fromList [],
        comment = "", compressedSize = IntInf.fromInt 0, uncompressedSize = IntInf.fromInt 0,
        crc16 = 0w0, commonCrc16 = NONE, dosAttrs = 0wx21,
        mtimeDos = NONE, mtimeUtc = NONE, atimeUtc = NONE, ctimeUtc = NONE,
        unixMode = NONE, uid = NONE, gid = NONE, userName = NONE, groupName = NONE,
        codepage = NONE, extendedHeaders = [LhaFormat.ExtDosAttrs 0wx21]
      }
      val dosAttrRound = parseRaw (LhaFormat.encodeHeader {header = dosAttrHdr, encoding = Encoding.Utf8})

      (* 6. Modern Level 2 header with hostOs = Os68k roundtrips through Lha.openBytes *)
      val os68kOpts : Lha.write_options = {
        headerLevel = LhaFormat.Level2, defaultMethod = LhaFormat.Lh0, fallbackToStore = false,
        hostOs = LhaFormat.Os68k, encoding = Encoding.Utf8, emitCodepage = false,
        emitWindowsTimestamps = false, emit64BitSizes = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false, maxStreamBufferBytes = 65536
      }
      val os68kArch = Lha.createBytes os68kOpts [
        {header = Lha.makeEntryHeader "osk.txt", data = Byte.stringToBytes "modern-os68k"}
      ]
      val aOs68k = Lha.openBytes os68kArch
    in
      check ("leading 0xFF in 0x02 preserves absolute path",
             #name absHdr = "/etc/passwd" andalso
             ArchivePath.validateSafePath (#name absHdr) = ArchivePath.UnsafePath ArchivePath.AbsolutePath);
      check ("Level 3 0xFFFFFFFF extLen rejected cleanly", expectFail (fn () => parseRaw l3Overflow));
      check ("unterminated Level 2 extended header chain rejected", expectFail (fn () => parseRaw l2Unterm));
      check ("Level 1 skip_size > 4 GiB rejected on encode",
             expectFail (fn () => LhaFormat.encodeHeader {header = hugeCompHdr, encoding = Encoding.Utf8}));
      check ("ExtDosAttrs (0x40) roundtrip on Level 2", #dosAttrs dosAttrRound = 0wx21);
      check ("modern hostOs = Os68k Level 2 roundtrip",
             Lha.entryCount aOs68k = 1 andalso
             Lha.readEntryText (aOs68k, Lha.entryAt (aOs68k, 0)) = "modern-os68k")
    end

  val tests =
    Test.describe "lha/format" [
      Test.it "method-os-level-codecs" testMethodOsLevelCodecs,
      Test.it "header-levels-0-3-and-ext-headers" testHeaderLevelsAndExtHeaders,
      Test.it "shift-jis-0x5c-and-symlinks" testShiftJisTrail5cAndSymlink,
      Test.it "authentic-cp932-osk-amiga-quirks" testAuthenticQuirks,
      Test.it "security-and-format-edge-cases" testSecurityAndFormatEdgeCases
    ]
end

structure LhaFormatMain = Main (struct val name = "lha/format" val tests = LhaFormatTests.tests end)
val () = LhaFormatMain.main ()
