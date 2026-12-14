(* libraries: test/unit test/property *)
(* Exif QuickCheck property laws:
   1. Exact round-trip isomorphism for LittleEndian ('II') and BigEndian ('MM')
      across all 5 IFDs and all 10 TIFF field types (inline and out-of-line).
   2. APP1 framing round-trip isomorphism in both byte orders.
   3. Serialization idempotence and insertion-order determinism.
   4. Set/lookup/remove map laws and orientation/DPI helper round-trips. *)
structure ExifPropsTests =
struct
  val check = Expect.that

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261207, tests = testsN, maxSize = 32,
        maxDiscards = 100, maxShrinks = 30, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  val genByteOrder : Exif.byte_order Gen.gen =
    Gen.elements (Vector.fromList [Exif.LittleEndian, Exif.BigEndian])

  val genIfd : Exif.ifd_kind Gen.gen =
    Gen.elements (Vector.fromList [Exif.Ifd0, Exif.Ifd1, Exif.ExifIfd, Exif.GpsIfd, Exif.InteropIfd])

  (* Avoid reserved auto-generated sub-IFD pointer tags on their parent IFDs. *)
  fun genTagFor ifd =
    Gen.map (fn t =>
      case (ifd, t) of
        (Exif.Ifd0, 0x8769) => 0x876A
      | (Exif.Ifd0, 0x8825) => 0x8826
      | (Exif.ExifIfd, 0xA005) => 0xA006
      | _ => t)
      (Gen.oneOf [
        Gen.intRange (1, 30),
        Gen.intRange (0x0100, 0x013F),
        Gen.intRange (0x8290, 0x82AF),
        Gen.intRange (0x9000, 0x9020),
        Gen.intRange (0x0000, 0xFFFF)
      ])

  val genWord8 : Word8.word Gen.gen =
    Gen.map Word8.fromInt (Gen.intRange (0, 255))

  val genWord32 : Word32.word Gen.gen =
    Gen.bind (Gen.intRange (0, 65535)) (fn hi =>
      Gen.map (fn lo =>
        Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo))
        (Gen.intRange (0, 65535)))

  val genInt32 : Int32.int Gen.gen =
    Gen.oneOf [
      Gen.elements (Vector.fromList [valOf Int32.minInt, ~65536, ~1, 0, 1, 65536, valOf Int32.maxInt]),
      Gen.bind (Gen.intRange (~32768, 32767)) (fn hi =>
        Gen.map (fn lo =>
          Int32.+ (Int32.* (Int32.fromInt hi, 65536), Int32.fromInt lo))
          (Gen.intRange (0, 65535)))
    ]

  val genAsciiStr : string Gen.gen =
    Gen.map (fn cs => String.implode cs)
      (Gen.listOf (Gen.intRange (0, 18))
        (Gen.map Char.chr (Gen.intRange (32, 126))))

  val genValue : Exif.value Gen.gen =
    Gen.oneOf [
      Gen.map (Exif.Bytes o Word8Vector.fromList) (Gen.listOf (Gen.intRange (0, 10)) genWord8),
      Gen.map Exif.Ascii genAsciiStr,
      Gen.map (Exif.Shorts o Vector.fromList) (Gen.listOf (Gen.intRange (0, 6)) (Gen.intRange (0, 65535))),
      Gen.map (Exif.Longs o Vector.fromList) (Gen.listOf (Gen.intRange (0, 4)) genWord32),
      Gen.map (Exif.Rationals o Vector.fromList)
        (Gen.listOf (Gen.intRange (0, 3)) (Gen.pair (genWord32, genWord32))),
      Gen.map (Exif.SBytes o Vector.fromList) (Gen.listOf (Gen.intRange (0, 10)) (Gen.intRange (~128, 127))),
      Gen.map (Exif.Undefined o Word8Vector.fromList) (Gen.listOf (Gen.intRange (0, 10)) genWord8),
      Gen.map (Exif.SShorts o Vector.fromList) (Gen.listOf (Gen.intRange (0, 6)) (Gen.intRange (~32768, 32767))),
      Gen.map (Exif.SLongs o Vector.fromList) (Gen.listOf (Gen.intRange (0, 4)) genInt32),
      Gen.map (Exif.SRationals o Vector.fromList)
        (Gen.listOf (Gen.intRange (0, 3)) (Gen.pair (genInt32, genInt32)))
    ]

  val genEntry : Exif.entry Gen.gen =
    Gen.bind genIfd (fn ifd =>
      Gen.bind (genTagFor ifd) (fn tag =>
        Gen.map (fn v => {ifd = ifd, tag = tag, value = v}) genValue))

  val genEntryList : Exif.entry list Gen.gen =
    Gen.listOf (Gen.intRange (0, 18)) genEntry

  fun buildExif es =
    List.foldl (fn (e, acc) => Exif.set (acc, e)) Exif.empty es

  fun showEntries es = "entries(n=" ^ Int.toString (List.length es) ^ ")"

  val arbEntryList : Exif.entry list Arb.arb = {
    gen = genEntryList,
    show = showEntries,
    co = fn es => Co.int (List.length es),
    eq = NONE
  }

  val arbOrderAndEntries : (Exif.byte_order * Exif.entry list) Arb.arb = {
    gen = Gen.pair (genByteOrder, genEntryList),
    show = fn (ord, es) =>
      (case ord of Exif.LittleEndian => "II:" | Exif.BigEndian => "MM:") ^ showEntries es,
    co = fn (_, es) => Co.int (List.length es),
    eq = NONE
  }

  fun lawRoundTripLittleEndian () =
    runProp ("roundtrip-little-endian", 150,
      Prop.forAll arbEntryList (fn es =>
        let
          val ex = buildExif es
          val bytes = Exif.toBytes Exif.LittleEndian ex
          val parsed = Exif.parse bytes
        in
          Prop.holds (
            Exif.byteOrder parsed = Exif.LittleEndian andalso
            Exif.entries parsed = Exif.entries ex)
        end))

  fun lawRoundTripBigEndian () =
    runProp ("roundtrip-big-endian", 150,
      Prop.forAll arbEntryList (fn es =>
        let
          val ex = buildExif es
          val bytes = Exif.toBytes Exif.BigEndian ex
          val parsed = Exif.parse bytes
        in
          Prop.holds (
            Exif.byteOrder parsed = Exif.BigEndian andalso
            Exif.entries parsed = Exif.entries ex)
        end))

  fun lawApp1AndIdempotence () =
    runProp ("app1-roundtrip-and-idempotence", 150,
      Prop.forAll arbOrderAndEntries (fn (order, es) =>
        let
          val ex = buildExif es
          val app1 = Exif.toApp1Bytes order ex
          val parsed = Exif.parseApp1 app1
          val app1Again = Exif.toApp1Bytes order parsed
        in
          Prop.holds (
            Exif.byteOrder parsed = order andalso
            Exif.entries parsed = Exif.entries ex andalso
            app1Again = app1)
        end))

  fun lawOrderIndependence () =
    runProp ("insertion-order-determinism", 120,
      Prop.forAll arbOrderAndEntries (fn (order, es) =>
        let
          (* Deduplicate by (ifd, tag) keeping last so fwd and rev hold the same map. *)
          val ex1 = buildExif es
          val unique = Exif.entries ex1
          val exRev = buildExif (List.rev unique)
        in
          Prop.holds (Exif.toBytes order ex1 = Exif.toBytes order exRev)
        end))

  fun lawHelpersAndMapOps () =
    let
      val genHelperCase =
        Gen.bind genByteOrder (fn order =>
          Gen.bind (Gen.intRange (1, 8)) (fn orient =>
            Gen.bind (Gen.intRange (10, 2400)) (fn xTenths =>
              Gen.bind (Gen.intRange (10, 2400)) (fn yTenths =>
                Gen.map (fn es => (order, orient, xTenths, yTenths, es)) genEntryList))))
      val arbHelperCase = {
        gen = genHelperCase,
        show = fn (_, o1, x, y, _) =>
          "orient=" ^ Int.toString o1 ^ ",x=" ^ Int.toString x ^ ",y=" ^ Int.toString y,
        co = fn (_, o1, _, _, _) => Co.int o1,
        eq = NONE
      }
    in
      runProp ("helpers-and-remove-roundtrip", 120,
        Prop.forAll arbHelperCase (fn (order, orient, xTenths, yTenths, es) =>
          let
            val xd = Real.fromInt xTenths / 10.0
            val yd = Real.fromInt yTenths / 10.0
            val ex0 = buildExif es
            val ex1 = Exif.setOrientation (Exif.setDpi (ex0, {x = xd, y = yd}), orient)
            val rt = Exif.parse (Exif.toBytes order ex1)
            val orientOk = Exif.orientation rt = SOME orient
            val dpiOk =
              case Exif.dpi rt of
                SOME {x, y} => Real.abs (x - xd) <= 1e~4 andalso Real.abs (y - yd) <= 1e~4
              | NONE => false
            val removed = Exif.remove (rt, Exif.Ifd0, 0x0112)
            val removeOk = Exif.orientation removed = NONE
          in
            Prop.holds (orientOk andalso dpiOk andalso removeOk)
          end))
    end

  val tests =
    Test.describe "exif/props"
      [Test.it "roundtrip-little-endian" lawRoundTripLittleEndian,
       Test.it "roundtrip-big-endian" lawRoundTripBigEndian,
       Test.it "app1-roundtrip-and-idempotence" lawApp1AndIdempotence,
       Test.it "insertion-order-determinism" lawOrderIndependence,
       Test.it "helpers-and-remove-roundtrip" lawHelpersAndMapOps]
end

structure ExifPropsMain =
  Main (struct val name = "exif/props" val tests = ExifPropsTests.tests end)
val () = ExifPropsMain.main ()
