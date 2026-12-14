(* libraries: test/unit *)
(* Exif serialization tests: deterministic ascending tag sorting, 2-byte aligned
   out-of-line payloads and IFD offsets, automatic sub-IFD pointer generation
   (including InteropIfd-only auto-creating ExifIfd), Ifd1 linking, cross-endian
   re-serialization, set/remove/lookup semantics, and all 10 TIFF types. *)
structure ExifWriteTests =
struct
  val check = Expect.that

  fun readU16 (Exif.LittleEndian, v, off) =
        Word8.toInt (Word8Vector.sub (v, off)) + Word8.toInt (Word8Vector.sub (v, off + 1)) * 256
    | readU16 (Exif.BigEndian, v, off) =
        Word8.toInt (Word8Vector.sub (v, off)) * 256 + Word8.toInt (Word8Vector.sub (v, off + 1))

  fun readU32Int (Exif.LittleEndian, v, off) =
        Word8.toInt (Word8Vector.sub (v, off)) +
        Word8.toInt (Word8Vector.sub (v, off + 1)) * 256 +
        Word8.toInt (Word8Vector.sub (v, off + 2)) * 65536 +
        Word8.toInt (Word8Vector.sub (v, off + 3)) * 16777216
    | readU32Int (Exif.BigEndian, v, off) =
        Word8.toInt (Word8Vector.sub (v, off)) * 16777216 +
        Word8.toInt (Word8Vector.sub (v, off + 1)) * 65536 +
        Word8.toInt (Word8Vector.sub (v, off + 2)) * 256 +
        Word8.toInt (Word8Vector.sub (v, off + 3))

  fun elemSize 1 = 1 | elemSize 2 = 1 | elemSize 3 = 2 | elemSize 4 = 4 | elemSize 5 = 8
    | elemSize 6 = 1 | elemSize 7 = 1 | elemSize 8 = 2 | elemSize 9 = 4 | elemSize 10 = 8
    | elemSize _ = 1

  (* Verify an IFD at `ifdOff` has strictly ascending tags and even offsets. *)
  fun verifyIfdLayout (order, bytes, ifdOff) =
    let
      val evenIfd = ifdOff mod 2 = 0
      val count = readU16 (order, bytes, ifdOff)
      fun go (i, prevTag, ok) =
        if i >= count then ok
        else
          let
            val eoff = ifdOff + 2 + i * 12
            val tag = readU16 (order, bytes, eoff)
            val ftype = readU16 (order, bytes, eoff + 2)
            val vcnt = readU32Int (order, bytes, eoff + 4)
            val totalB = vcnt * elemSize ftype
            val tagSorted = tag > prevTag
            val offAligned =
              if totalB > 4 then (readU32Int (order, bytes, eoff + 8)) mod 2 = 0
              else true
            val subOk =
              if tag = 0x8769 orelse tag = 0x8825 orelse tag = 0xA005 then
                verifyIfdLayout (order, bytes, readU32Int (order, bytes, eoff + 8))
              else true
          in
            go (i + 1, tag, ok andalso tagSorted andalso offAligned andalso subOk)
          end
      val nextOff = readU32Int (order, bytes, ifdOff + 2 + count * 12)
      val nextOk = if nextOff = 0 then true else verifyIfdLayout (order, bytes, nextOff)
    in
      evenIfd andalso go (0, ~1, true) andalso nextOk
    end

  fun testEmptySerialization () =
    let
      val le = Exif.toBytes Exif.LittleEndian Exif.empty
      val be = Exif.toBytes Exif.BigEndian Exif.empty
      val app1Le = Exif.toApp1Bytes Exif.LittleEndian Exif.empty
      val app1Be = Exif.toApp1Bytes Exif.BigEndian Exif.empty
    in
      check ("empty LE is 14 bytes",
        le = Word8Vector.fromList [0wx49, 0wx49, 0wx2A, 0wx00, 0w8, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0]);
      check ("empty BE is 14 bytes",
        be = Word8Vector.fromList [0wx4D, 0wx4D, 0wx00, 0wx2A, 0w0, 0w0, 0w0, 0w8, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0]);
      check ("empty APP1 LE is 20 bytes", Word8Vector.length app1Le = 20);
      check ("empty APP1 BE is 20 bytes", Word8Vector.length app1Be = 20);
      check ("parse empty LE", Exif.entries (Exif.parse le) = [] andalso Exif.byteOrder (Exif.parse le) = Exif.LittleEndian);
      check ("parseApp1 empty BE", Exif.entries (Exif.parseApp1 app1Be) = [] andalso Exif.byteOrder (Exif.parseApp1 app1Be) = Exif.BigEndian)
    end

  fun testSortingAlignmentAndDeterminism () =
    let
      (* Insert out-of-order tags with odd-length out-of-line payloads across all 5 IFDs. *)
      val eList : Exif.entry list = [
        {ifd = Exif.Ifd0, tag = 0x0131, value = Exif.Ascii "Rune1"},       (* 6B -> even *)
        {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "Abcdef"},      (* 7B -> odd, needs pad! *)
        {ifd = Exif.Ifd0, tag = 0x0112, value = Exif.Shorts (Vector.fromList [1])},
        {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Bytes (Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5])}, (* 5B -> odd! *)
        {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 01:02:03"}, (* 20B *)
        {ifd = Exif.ExifIfd, tag = 0x829A, value = Exif.Rationals (Vector.fromList [(0w1, 0w125)])},
        {ifd = Exif.ExifIfd, tag = 0x9286, value = Exif.Undefined (Byte.stringToBytes "ASCII\000\000\000odd")}, (* 11B -> odd! *)
        {ifd = Exif.InteropIfd, tag = 0x0002, value = Exif.Undefined (Byte.stringToBytes "0100")},
        {ifd = Exif.InteropIfd, tag = 0x0001, value = Exif.Ascii "R98"},
        {ifd = Exif.GpsIfd, tag = 0x0002, value = Exif.Rationals (Vector.fromList [(0w52, 0w1), (0w22, 0w1), (0w4321, 0w100)])},
        {ifd = Exif.GpsIfd, tag = 0x0001, value = Exif.Ascii "N"},
        {ifd = Exif.Ifd1, tag = 0x0201, value = Exif.Longs (Vector.fromList [0w1234])},
        {ifd = Exif.Ifd1, tag = 0x0103, value = Exif.Shorts (Vector.fromList [6])}
      ]
      val exFwd = List.foldl (fn (e, acc) => Exif.set (acc, e)) Exif.empty eList
      val exRev = List.foldl (fn (e, acc) => Exif.set (acc, e)) Exif.empty (List.rev eList)
    in
      List.app (fn order =>
        let
          val nm = case order of Exif.LittleEndian => "II" | Exif.BigEndian => "MM"
          val bFwd = Exif.toBytes order exFwd
          val bRev = Exif.toBytes order exRev
          val parsed = Exif.parse bFwd
          val reser = Exif.toBytes order parsed
        in
          check (nm ^ " insertion-order independent", bFwd = bRev);
          check (nm ^ " strictly ascending tags and 2-byte aligned offsets",
            verifyIfdLayout (order, bFwd, 8));
          check (nm ^ " parse round-trip preserves all 13 entries",
            Exif.entries parsed = Exif.entries exFwd);
          check (nm ^ " re-serialization byte-for-byte identical", reser = bFwd)
        end) [Exif.LittleEndian, Exif.BigEndian]
    end

  fun testInteropOnlyAutoCreatesExifIfd () =
    let
      val ex = Exif.set (Exif.empty, {ifd = Exif.InteropIfd, tag = 0x0001, value = Exif.Ascii "R98"})
    in
      List.app (fn order =>
        let
          val bytes = Exif.toBytes order ex
          val parsed = Exif.parse bytes
        in
          check ("InteropIfd-only round-trips",
            Exif.lookup (parsed, Exif.InteropIfd, 0x0001) = SOME (Exif.Ascii "R98") andalso
            List.length (Exif.entries parsed) = 1);
          check ("InteropIfd-only layout valid", verifyIfdLayout (order, bytes, 8))
        end) [Exif.LittleEndian, Exif.BigEndian]
    end

  fun testAll10TypesCrossEndian () =
    let
      val ex0 =
        List.foldl (fn (e, acc) => Exif.set (acc, e)) Exif.empty [
          {ifd = Exif.Ifd0, tag = 0x0010, value = Exif.Bytes (Word8Vector.fromList [0w0, 0w1, 0w127, 0w128, 0w255])},
          {ifd = Exif.Ifd0, tag = 0x0011, value = Exif.Ascii "Hello, Exif 2.32!"},
          {ifd = Exif.Ifd0, tag = 0x0012, value = Exif.Shorts (Vector.fromList [0, 1, 32767, 65535])},
          {ifd = Exif.Ifd0, tag = 0x0013, value = Exif.Longs (Vector.fromList [0w0, 0w1, 0wx80000000, 0wxFFFFFFFF])},
          {ifd = Exif.Ifd0, tag = 0x0014, value = Exif.Rationals (Vector.fromList [(0w1, 0w3), (0wxFFFFFFFF, 0w100)])},
          {ifd = Exif.Ifd0, tag = 0x0015, value = Exif.SBytes (Vector.fromList [~128, ~1, 0, 1, 127])},
          {ifd = Exif.Ifd0, tag = 0x0016, value = Exif.Undefined (Word8Vector.fromList [0wxFF, 0w0, 0wxAA, 0wx55, 0w7])},
          {ifd = Exif.Ifd0, tag = 0x0017, value = Exif.SShorts (Vector.fromList [~32768, ~1, 0, 1, 32767])},
          {ifd = Exif.Ifd0, tag = 0x0018, value = Exif.SLongs (Vector.fromList [valOf Int32.minInt, ~1, 0, 1, valOf Int32.maxInt])},
          {ifd = Exif.Ifd0, tag = 0x0019, value = Exif.SRationals (Vector.fromList [(valOf Int32.minInt, 1), (~7, ~3), (valOf Int32.maxInt, 100)])}
        ]
      val le1 = Exif.toBytes Exif.LittleEndian ex0
      val pLe = Exif.parse le1
      val be1 = Exif.toBytes Exif.BigEndian pLe
      val pBe = Exif.parse be1
      val le2 = Exif.toBytes Exif.LittleEndian pBe
    in
      check ("LE -> parse preserves all 10 types", Exif.entries pLe = Exif.entries ex0);
      check ("LE -> BE -> parse preserves all 10 types", Exif.entries pBe = Exif.entries ex0);
      check ("LE -> BE -> LE is byte-for-byte identical", le1 = le2);
      check ("BE byteOrder updated", Exif.byteOrder pBe = Exif.BigEndian)
    end

  fun testSetRemoveAndByteOrderPreservation () =
    let
      val baseBe = Exif.parse (Exif.toBytes Exif.BigEndian Exif.empty)
      val e1 = Exif.set (baseBe, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "MakerA"})
      val e2 = Exif.set (e1, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "MakerB"})
      val e3 = Exif.remove (e2, Exif.Ifd0, 0x010F)
      val e4 = Exif.remove (e3, Exif.ExifIfd, 0x9003)
    in
      check ("set preserves BigEndian byteOrder", Exif.byteOrder e1 = Exif.BigEndian);
      check ("set replaces existing (ifd, tag)", Exif.make e2 = SOME "MakerB" andalso List.length (Exif.entries e2) = 1);
      check ("remove deletes entry and preserves byteOrder",
        Exif.make e3 = NONE andalso Exif.entries e3 = [] andalso Exif.byteOrder e3 = Exif.BigEndian);
      check ("remove absent tag is no-op", Exif.entries e4 = [])
    end

  val tests =
    Test.describe "exif/write"
      [Test.it "empty-serialization" testEmptySerialization,
       Test.it "sorting-alignment-and-determinism" testSortingAlignmentAndDeterminism,
       Test.it "interop-only-auto-creates-exif-ifd" testInteropOnlyAutoCreatesExifIfd,
       Test.it "all-10-types-cross-endian" testAll10TypesCrossEndian,
       Test.it "set-remove-and-byte-order" testSetRemoveAndByteOrderPreservation]
end

structure ExifWriteMain =
  Main (struct val name = "exif/write" val tests = ExifWriteTests.tests end)
val () = ExifWriteMain.main ()
