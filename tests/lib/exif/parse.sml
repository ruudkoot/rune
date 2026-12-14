(* libraries: test/unit *)
(* Exif binary parsing tests: little-endian ('II') and big-endian ('MM')
   headers, all 10 TIFF field types (inline and out-of-line), zero-count
   fields, ASCII trailing-NUL trimming, full 5-IFD traversal (Ifd0, Ifd1,
   ExifIfd, GpsIfd, InteropIfd), TIFF type 13 pointers, unknown-type skipping,
   APP1 framing, and camera tag helpers. *)
structure ExifParseTests =
struct
  val check = Expect.that

  fun u16Bytes (Exif.LittleEndian, n) = [n mod 256, (n div 256) mod 256]
    | u16Bytes (Exif.BigEndian, n) = [(n div 256) mod 256, n mod 256]

  fun u32Bytes (Exif.LittleEndian, w : Word32.word) =
        [Word32.toInt (Word32.andb (w, 0wxFF)),
         Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)),
         Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)),
         Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))]
    | u32Bytes (Exif.BigEndian, w : Word32.word) =
        [Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)),
         Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)),
         Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)),
         Word32.toInt (Word32.andb (w, 0wxFF))]

  fun u32i (order, n) = u32Bytes (order, Word32.fromInt n)

  fun headerBytes (order, ifd0Off) =
    let
      val bom = case order of Exif.LittleEndian => [0x49, 0x49] | Exif.BigEndian => [0x4D, 0x4D]
    in
      bom @ u16Bytes (order, 42) @ u32i (order, ifd0Off)
    end

  fun entryBytes (order, tag, fieldType, count, valOrOff4) =
    u16Bytes (order, tag) @ u16Bytes (order, fieldType) @ u32i (order, count) @ valOrOff4

  fun pad4 bs =
    case List.length bs of
      0 => [0, 0, 0, 0]
    | 1 => bs @ [0, 0, 0]
    | 2 => bs @ [0, 0]
    | 3 => bs @ [0]
    | _ => List.take (bs, 4)

  fun toVec bs = Word8Vector.fromList (List.map Word8.fromInt bs)

  fun strBytes s =
    List.tabulate (String.size s, fn i => Char.ord (String.sub (s, i)))

  fun testInlineLeftAlignment () =
    List.app (fn order =>
      let
        val tagName = case order of Exif.LittleEndian => "II" | Exif.BigEndian => "MM"
        (* IFD0 at offset 8 with 9 inline entries (<= 4 bytes each):
           - tag 0x0001: BYTE count 3 -> [0x10, 0x20, 0xFF]
           - tag 0x0002: ASCII count 4 -> "R98\0"
           - tag 0x0003: SHORT count 1 -> [6] (left-aligned!)
           - tag 0x0004: SHORT count 2 -> [1, 65535]
           - tag 0x0005: LONG count 1 -> [0xDEADBEEF]
           - tag 0x0006: SBYTE count 3 -> [~128, ~1, 127]
           - tag 0x0007: UNDEFINED count 4 -> [0x30, 0x32, 0x33, 0x32]
           - tag 0x0008: SSHORT count 2 -> [~32768, 32767]
           - tag 0x0009: SLONG count 1 -> [~2147483648] *)
        val entries = List.concat [
          entryBytes (order, 0x0001, 1, 3, pad4 [0x10, 0x20, 0xFF]),
          entryBytes (order, 0x0002, 2, 4, strBytes "R98" @ [0]),
          entryBytes (order, 0x0003, 3, 1, pad4 (u16Bytes (order, 6))),
          entryBytes (order, 0x0004, 3, 2, u16Bytes (order, 1) @ u16Bytes (order, 65535)),
          entryBytes (order, 0x0005, 4, 1, u32Bytes (order, 0wxDEADBEEF)),
          entryBytes (order, 0x0006, 6, 3, pad4 [0x80, 0xFF, 0x7F]),
          entryBytes (order, 0x0007, 7, 4, [0x30, 0x32, 0x33, 0x32]),
          entryBytes (order, 0x0008, 8, 2, u16Bytes (order, 0x8000) @ u16Bytes (order, 0x7FFF)),
          entryBytes (order, 0x0009, 9, 1, u32Bytes (order, 0wx80000000))
        ]
        val raw = toVec (headerBytes (order, 8) @ u16Bytes (order, 9) @ entries @ u32i (order, 0))
        val ex = Exif.parse raw
      in
        check (tagName ^ " byteOrder", Exif.byteOrder ex = order);
        check (tagName ^ " inline Bytes",
          Exif.lookup (ex, Exif.Ifd0, 0x0001) = SOME (Exif.Bytes (toVec [0x10, 0x20, 0xFF])));
        check (tagName ^ " inline Ascii",
          Exif.lookup (ex, Exif.Ifd0, 0x0002) = SOME (Exif.Ascii "R98"));
        check (tagName ^ " inline single Short",
          Exif.lookup (ex, Exif.Ifd0, 0x0003) = SOME (Exif.Shorts (Vector.fromList [6])));
        check (tagName ^ " inline 2 Shorts",
          Exif.lookup (ex, Exif.Ifd0, 0x0004) = SOME (Exif.Shorts (Vector.fromList [1, 65535])));
        check (tagName ^ " inline Long",
          Exif.lookup (ex, Exif.Ifd0, 0x0005) = SOME (Exif.Longs (Vector.fromList [0wxDEADBEEF])));
        check (tagName ^ " inline SBytes",
          Exif.lookup (ex, Exif.Ifd0, 0x0006) = SOME (Exif.SBytes (Vector.fromList [~128, ~1, 127])));
        check (tagName ^ " inline Undefined",
          Exif.lookup (ex, Exif.Ifd0, 0x0007) = SOME (Exif.Undefined (toVec [0x30, 0x32, 0x33, 0x32])));
        check (tagName ^ " inline SShorts",
          Exif.lookup (ex, Exif.Ifd0, 0x0008) = SOME (Exif.SShorts (Vector.fromList [~32768, 32767])));
        check (tagName ^ " inline SLong Int32.minInt",
          Exif.lookup (ex, Exif.Ifd0, 0x0009) =
            SOME (Exif.SLongs (Vector.fromList [valOf Int32.minInt])))
      end) [Exif.LittleEndian, Exif.BigEndian]

  fun testOutOfLineAll10Types () =
    List.app (fn order =>
      let
        val tagName = case order of Exif.LittleEndian => "II" | Exif.BigEndian => "MM"
        (* Build raw TIFF with 10 out-of-line entries starting after IFD0 directory.
           Header: 8 bytes. IFD0: 2 + 10*12 + 4 = 126 bytes -> data starts at 134. *)
        val p1 = [1, 2, 3, 4, 5] (* 5B -> pad to 6 *)
        val p2 = strBytes "Canon EOS" @ [0, 0] (* 11B with 2 trailing NULs -> pad to 12 *)
        val p3 = u16Bytes (order, 10) @ u16Bytes (order, 20) @ u16Bytes (order, 65535) (* 6B *)
        val p4 = u32Bytes (order, 0w0) @ u32Bytes (order, 0wxFFFFFFFF) (* 8B *)
        val p5 = u32Bytes (order, 0w300) @ u32Bytes (order, 0w1) (* 8B *)
        val p6 = [0x80, 0xFE, 0xFF, 0x00, 0x7F] (* 5B -> pad to 6 *)
        val p7 = [0xDE, 0xAD, 0xBE, 0xEF, 0x42] (* 5B -> pad to 6 *)
        val p8 = u16Bytes (order, 0x8000) @ u16Bytes (order, 0xFFFF) @ u16Bytes (order, 0x7FFF) (* 6B *)
        val p9 = u32Bytes (order, 0wx80000000) @ u32Bytes (order, 0wxFFFFFFFF) @ u32Bytes (order, 0wx7FFFFFFF) (* 12B *)
        val p10 = u32Bytes (order, 0wxFFFFFFFB) @ u32Bytes (order, 0w2) (* -5 / 2, 8B *)

        val o1 = 134
        val o2 = o1 + 6
        val o3 = o2 + 12
        val o4 = o3 + 6
        val o5 = o4 + 8
        val o6 = o5 + 8
        val o7 = o6 + 6
        val o8 = o7 + 6
        val o9 = o8 + 6
        val o10 = o9 + 12

        val entries = List.concat [
          entryBytes (order, 0x0100, 1, 5, u32i (order, o1)),
          entryBytes (order, 0x010F, 2, 11, u32i (order, o2)),
          entryBytes (order, 0x0101, 3, 3, u32i (order, o3)),
          entryBytes (order, 0x0102, 4, 2, u32i (order, o4)),
          entryBytes (order, 0x011A, 5, 1, u32i (order, o5)),
          entryBytes (order, 0x0103, 6, 5, u32i (order, o6)),
          entryBytes (order, 0x0104, 7, 5, u32i (order, o7)),
          entryBytes (order, 0x0105, 8, 3, u32i (order, o8)),
          entryBytes (order, 0x0106, 9, 3, u32i (order, o9)),
          entryBytes (order, 0x0107, 10, 1, u32i (order, o10))
        ]
        val dataArea = List.concat [
          p1 @ [0],
          p2 @ [0],
          p3, p4, p5,
          p6 @ [0],
          p7 @ [0],
          p8, p9, p10
        ]
        val raw = toVec (headerBytes (order, 8) @ u16Bytes (order, 10) @ entries @ u32i (order, 0) @ dataArea)
        val ex = Exif.parse raw
      in
        check (tagName ^ " ool Bytes",
          Exif.lookup (ex, Exif.Ifd0, 0x0100) = SOME (Exif.Bytes (toVec [1, 2, 3, 4, 5])));
        check (tagName ^ " ool Ascii trims multiple NULs",
          Exif.make ex = SOME "Canon EOS");
        check (tagName ^ " ool Shorts",
          Exif.lookup (ex, Exif.Ifd0, 0x0101) = SOME (Exif.Shorts (Vector.fromList [10, 20, 65535])));
        check (tagName ^ " ool Longs",
          Exif.lookup (ex, Exif.Ifd0, 0x0102) = SOME (Exif.Longs (Vector.fromList [0w0, 0wxFFFFFFFF])));
        check (tagName ^ " ool Rationals",
          Exif.lookup (ex, Exif.Ifd0, 0x011A) = SOME (Exif.Rationals (Vector.fromList [(0w300, 0w1)])));
        check (tagName ^ " ool SBytes",
          Exif.lookup (ex, Exif.Ifd0, 0x0103) = SOME (Exif.SBytes (Vector.fromList [~128, ~2, ~1, 0, 127])));
        check (tagName ^ " ool Undefined",
          Exif.lookup (ex, Exif.Ifd0, 0x0104) = SOME (Exif.Undefined (toVec [0xDE, 0xAD, 0xBE, 0xEF, 0x42])));
        check (tagName ^ " ool SShorts",
          Exif.lookup (ex, Exif.Ifd0, 0x0105) = SOME (Exif.SShorts (Vector.fromList [~32768, ~1, 32767])));
        check (tagName ^ " ool SLongs extremes",
          Exif.lookup (ex, Exif.Ifd0, 0x0106) =
            SOME (Exif.SLongs (Vector.fromList [valOf Int32.minInt, ~1, valOf Int32.maxInt])));
        check (tagName ^ " ool SRationals negative",
          Exif.lookup (ex, Exif.Ifd0, 0x0107) =
            SOME (Exif.SRationals (Vector.fromList [(~5, 2)])))
      end) [Exif.LittleEndian, Exif.BigEndian]

  fun testAsciiAndZeroCountAndUnknownType () =
    let
      val order = Exif.LittleEndian
      (* Offset 16 (non-8 IFD0 start with 8 pad bytes).
         6 entries:
         - 0x010F: ASCII count 5 without trailing NUL ("ABCDE") at data offset
         - 0x0110: ASCII count 2 all NUL ("\0\0") inline -> ""
         - 0x0131: ASCII count 0 inline -> ""
         - 0x0200: ASCII count 6 with embedded NUL ("a\0b\0\0\0") -> "a\0b"
         - 0x0201: SHORT count 0 inline -> #[]
         - 0x0202: unknown type 99 count 1 -> skipped per TIFF 6.0 *)
      val ifd0Off = 16
      val dataOff = ifd0Off + 2 + 6 * 12 + 4 (* 94 *)
      val entries = List.concat [
        entryBytes (order, 0x010F, 2, 5, u32i (order, dataOff)),
        entryBytes (order, 0x0110, 2, 2, [0, 0, 0, 0]),
        entryBytes (order, 0x0131, 2, 0, [0, 0, 0, 0]),
        entryBytes (order, 0x0200, 2, 6, u32i (order, dataOff + 6)),
        entryBytes (order, 0x0201, 3, 0, [0, 0, 0, 0]),
        entryBytes (order, 0x0202, 99, 1, [1, 2, 3, 4])
      ]
      val raw = toVec (
        headerBytes (order, ifd0Off) @
        [0, 0, 0, 0, 0, 0, 0, 0] @
        u16Bytes (order, 6) @ entries @ u32i (order, 0) @
        strBytes "ABCDE" @ [0] @
        [Char.ord #"a", 0, Char.ord #"b", 0, 0, 0])
      val ex = Exif.parse raw
    in
      check ("ASCII without trailing NUL", Exif.make ex = SOME "ABCDE");
      check ("ASCII all NUL -> empty", Exif.model ex = SOME "");
      check ("ASCII count 0 -> empty", Exif.software ex = SOME "");
      check ("ASCII keeps embedded NUL and strips trailing NULs",
        Exif.lookup (ex, Exif.Ifd0, 0x0200) = SOME (Exif.Ascii "a\000b"));
      check ("Shorts count 0 -> empty vector",
        Exif.lookup (ex, Exif.Ifd0, 0x0201) = SOME (Exif.Shorts (Vector.fromList [])));
      check ("unknown field type 99 skipped",
        Exif.lookup (ex, Exif.Ifd0, 0x0202) = NONE);
      check ("5 entries kept after skipping unknown type",
        List.length (Exif.entries ex) = 5)
    end

  fun testFull5IfdHierarchyAndApp1 () =
    List.app (fn order =>
      let
        val tagName = case order of Exif.LittleEndian => "II" | Exif.BigEndian => "MM"
        (* Build IFD0 -> ExifIfd (using type 13 IFD pointer!) -> InteropIfd,
           IFD0 -> GpsIfd, and IFD0.nextIfd -> Ifd1.
           IFD0 at 8: 3 entries (0x0112, 0x8769, 0x8825) -> 2 + 36 + 4 = 42 -> ends 50
           ExifIfd at 50: 2 entries (0x9003 out-of-line 20B, 0xA005) -> 2 + 24 + 4 = 30 -> data at 80..100
           InteropIfd at 100: 1 entry (0x0001 "R98\0") -> 18 -> ends 118
           GpsIfd at 118: 1 entry (0x0001 "N\0") -> 18 -> ends 136
           Ifd1 at 136: 1 entry (0x0103 Compression=6) -> 18 -> ends 154 *)
        val ifd0 =
          u16Bytes (order, 3) @
          entryBytes (order, 0x0112, 3, 1, pad4 (u16Bytes (order, 6))) @
          entryBytes (order, 0x8769, 13, 1, u32i (order, 50)) @
          entryBytes (order, 0x8825, 4, 1, u32i (order, 118)) @
          u32i (order, 136)
        val exifIfd =
          u16Bytes (order, 2) @
          entryBytes (order, 0x9003, 2, 20, u32i (order, 80)) @
          entryBytes (order, 0xA005, 4, 1, u32i (order, 100)) @
          u32i (order, 0) @
          strBytes "2026:12:07 15:30:00" @ [0]
        val interopIfd =
          u16Bytes (order, 1) @
          entryBytes (order, 0x0001, 2, 4, strBytes "R98" @ [0]) @
          u32i (order, 0)
        val gpsIfd =
          u16Bytes (order, 1) @
          entryBytes (order, 0x0001, 2, 2, pad4 (strBytes "N" @ [0])) @
          u32i (order, 0)
        val ifd1 =
          u16Bytes (order, 1) @
          entryBytes (order, 0x0103, 3, 1, pad4 (u16Bytes (order, 6))) @
          u32i (order, 0)
        val tiff = toVec (headerBytes (order, 8) @ ifd0 @ exifIfd @ interopIfd @ gpsIfd @ ifd1)
        val app1 = Word8Vector.concat [Byte.stringToBytes "Exif\000\000", tiff]
        val ex1 = Exif.parse tiff
        val ex2 = Exif.parseApp1 app1
      in
        check (tagName ^ " parseApp1 matches parse", Exif.entries ex1 = Exif.entries ex2);
        check (tagName ^ " orientation from Ifd0", Exif.orientation ex1 = SOME 6);
        check (tagName ^ " dateTimeOriginal from ExifIfd (type 13 ptr)",
          Exif.dateTimeOriginal ex1 = SOME "2026:12:07 15:30:00");
        check (tagName ^ " InteropIfd tag 0x0001",
          Exif.lookup (ex1, Exif.InteropIfd, 0x0001) = SOME (Exif.Ascii "R98"));
        check (tagName ^ " GpsIfd tag 0x0001",
          Exif.lookup (ex1, Exif.GpsIfd, 0x0001) = SOME (Exif.Ascii "N"));
        check (tagName ^ " Ifd1 tag 0x0103",
          Exif.lookup (ex1, Exif.Ifd1, 0x0103) = SOME (Exif.Shorts (Vector.fromList [6])));
        check (tagName ^ " pointer tag 0x8769 omitted",
          Exif.lookup (ex1, Exif.Ifd0, 0x8769) = NONE);
        check (tagName ^ " pointer tag 0x8825 omitted",
          Exif.lookup (ex1, Exif.Ifd0, 0x8825) = NONE);
        check (tagName ^ " pointer tag 0xA005 omitted",
          Exif.lookup (ex1, Exif.ExifIfd, 0xA005) = NONE);
        check (tagName ^ " exactly 5 logical entries",
          List.length (Exif.entries ex1) = 5)
      end) [Exif.LittleEndian, Exif.BigEndian]

  val tests =
    Test.describe "exif/parse"
      [Test.it "inline-left-alignment" testInlineLeftAlignment,
       Test.it "out-of-line-all-10-types" testOutOfLineAll10Types,
       Test.it "ascii-zero-count-unknown-type" testAsciiAndZeroCountAndUnknownType,
       Test.it "full-5-ifd-hierarchy-and-app1" testFull5IfdHierarchyAndApp1]
end

structure ExifParseMain =
  Main (struct val name = "exif/parse" val tests = ExifParseTests.tests end)
val () = ExifParseMain.main ()
