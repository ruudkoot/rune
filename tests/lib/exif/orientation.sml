(* libraries: test/unit *)
(* Exif orientation (1..8), DPI / ResolutionUnit (inch and cm, GCD reduction,
   zero-denominator safety), and common camera metadata helpers. *)
structure ExifOrientationTests =
struct
  val check = Expect.that

  fun isExifError (Exif.ExifError _) = true
    | isExifError _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testAll8Orientations () =
    List.app (fn n =>
      let
        val ex = Exif.setOrientation (Exif.empty, n)
        val le = Exif.parse (Exif.toBytes Exif.LittleEndian ex)
        val be = Exif.parse (Exif.toBytes Exif.BigEndian ex)
        val app1 = Exif.parseApp1 (Exif.toApp1Bytes Exif.BigEndian ex)
        val s = Int.toString n
      in
        check ("orientation " ^ s ^ " immediate", Exif.orientation ex = SOME n);
        check ("orientation " ^ s ^ " raw SHORT tag",
          Exif.lookup (ex, Exif.Ifd0, 0x0112) = SOME (Exif.Shorts (Vector.fromList [n])));
        check ("orientation " ^ s ^ " round-trip LE", Exif.orientation le = SOME n);
        check ("orientation " ^ s ^ " round-trip BE", Exif.orientation be = SOME n);
        check ("orientation " ^ s ^ " round-trip APP1", Exif.orientation app1 = SOME n)
      end) [1, 2, 3, 4, 5, 6, 7, 8]

  fun testInvalidOrientations () =
    (List.app (fn bad =>
       Expect.raises ("setOrientation rejects " ^ Int.toString bad, isExifError,
         fn () => Exif.setOrientation (Exif.empty, bad))) [~1, 0, 9, 100];
     let
       val raw0 = Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x0112, value = Exif.Shorts (Vector.fromList [0])})
       val raw9 = Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x0112, value = Exif.Shorts (Vector.fromList [9])})
       val rawEmpty = Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x0112, value = Exif.Shorts (Vector.fromList [])})
       val rawWrongType = Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x0112, value = Exif.Ascii "6"})
     in
       check ("orientation returns NONE on raw 0", Exif.orientation raw0 = NONE);
       check ("orientation returns NONE on raw 9", Exif.orientation raw9 = NONE);
       check ("orientation returns NONE on empty Shorts", Exif.orientation rawEmpty = NONE);
       check ("orientation returns NONE on wrong tag type", Exif.orientation rawWrongType = NONE);
       check ("orientation returns NONE on empty", Exif.orientation Exif.empty = NONE)
     end)

  fun testDpiAndResolutionUnit () =
    let
      val e300 = Exif.setDpi (Exif.empty, {x = 300.0, y = 300.0})
      val eFrac = Exif.setDpi (Exif.empty, {x = 72.5, y = 96.25})
      val eHighPrec = Exif.setDpi (Exif.empty, {x = 300.1234, y = 144.0005})
      val eCm =
        Exif.set (
          Exif.set (
            Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x011A, value = Exif.Rationals (Vector.fromList [(0w100, 0w1)])}),
            {ifd = Exif.Ifd0, tag = 0x011B, value = Exif.Rationals (Vector.fromList [(0w200, 0w1)])}),
          {ifd = Exif.Ifd0, tag = 0x0128, value = Exif.Shorts (Vector.fromList [3])})
      val eDefaultUnit = Exif.remove (e300, Exif.Ifd0, 0x0128)
      val eNoUnit = Exif.set (e300, {ifd = Exif.Ifd0, tag = 0x0128, value = Exif.Shorts (Vector.fromList [1])})
      val eZeroDenX = Exif.set (e300, {ifd = Exif.Ifd0, tag = 0x011A, value = Exif.Rationals (Vector.fromList [(0w300, 0w0)])})
      val eZeroDenY = Exif.set (e300, {ifd = Exif.Ifd0, tag = 0x011B, value = Exif.Rationals (Vector.fromList [(0w300, 0w0)])})
      val eMissingY = Exif.remove (e300, Exif.Ifd0, 0x011B)
    in
      check ("300 DPI reduces to (300, 1)",
        Exif.lookup (e300, Exif.Ifd0, 0x011A) = SOME (Exif.Rationals (Vector.fromList [(0w300, 0w1)])));
      check ("setDpi sets ResolutionUnit = 2",
        Exif.lookup (e300, Exif.Ifd0, 0x0128) = SOME (Exif.Shorts (Vector.fromList [2])));
      check ("72.5 reduces to (145, 2) and 96.25 to (385, 4)",
        Exif.lookup (eFrac, Exif.Ifd0, 0x011A) = SOME (Exif.Rationals (Vector.fromList [(0w145, 0w2)])) andalso
        Exif.lookup (eFrac, Exif.Ifd0, 0x011B) = SOME (Exif.Rationals (Vector.fromList [(0w385, 0w4)])));
      check ("dpi reads fractional DPI accurately after BE round-trip",
        case Exif.dpi (Exif.parse (Exif.toBytes Exif.BigEndian eHighPrec)) of
          SOME {x, y} => approx (x, 300.1234, 1e~6) andalso approx (y, 144.0005, 1e~6)
        | NONE => false);
      check ("dpi preserves very small positive fractional DPI",
        case Exif.dpi (Exif.setDpi (Exif.empty, {x = 0.00005, y = 0.0001})) of
          SOME {x, y} => approx (x, 0.00005, 1e~9) andalso approx (y, 0.0001, 1e~9)
        | NONE => false);
      check ("dpi converts ResolutionUnit=3 (px/cm) by * 2.54",
        case Exif.dpi eCm of
          SOME {x, y} => approx (x, 254.0, 1e~9) andalso approx (y, 508.0, 1e~9)
        | NONE => false);
      check ("dpi defaults to unit 2 when 0x0128 absent",
        case Exif.dpi eDefaultUnit of
          SOME {x, y} => approx (x, 300.0, 1e~9) andalso approx (y, 300.0, 1e~9)
        | NONE => false);
      check ("dpi returns NONE on ResolutionUnit=1 (no unit)", not (Option.isSome (Exif.dpi eNoUnit)));
      check ("dpi safely returns NONE on zero X denominator", not (Option.isSome (Exif.dpi eZeroDenX)));
      check ("dpi safely returns NONE on zero Y denominator", not (Option.isSome (Exif.dpi eZeroDenY)));
      check ("dpi returns NONE when YResolution missing", not (Option.isSome (Exif.dpi eMissingY)));
      Expect.raises ("setDpi rejects 0.0", isExifError,
        fn () => Exif.setDpi (Exif.empty, {x = 0.0, y = 72.0}));
      Expect.raises ("setDpi rejects negative", isExifError,
        fn () => Exif.setDpi (Exif.empty, {x = 72.0, y = ~1.0}));
      Expect.raises ("setDpi rejects +inf", isExifError,
        fn () => Exif.setDpi (Exif.empty, {x = Real.posInf, y = 72.0}));
      Expect.raises ("setDpi rejects NaN", isExifError,
        fn () => Exif.setDpi (Exif.empty, {x = 72.0, y = 0.0 / 0.0}))
    end

  fun testCameraStringHelpers () =
    let
      val ex =
        Exif.set (
          Exif.set (
            Exif.set (
              Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "Rune Optics"}),
              {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Ascii "Model Mk II"}),
            {ifd = Exif.Ifd0, tag = 0x0131, value = Exif.Ascii "Rune Exif 2.32"}),
          {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 17:30:00"})
      val rt = Exif.parseApp1 (Exif.toApp1Bytes Exif.LittleEndian ex)
    in
      check ("make round-trip", Exif.make rt = SOME "Rune Optics");
      check ("model round-trip", Exif.model rt = SOME "Model Mk II");
      check ("software round-trip", Exif.software rt = SOME "Rune Exif 2.32");
      check ("dateTimeOriginal round-trip", Exif.dateTimeOriginal rt = SOME "2026:12:07 17:30:00");
      check ("absent helpers return NONE",
        Exif.make Exif.empty = NONE andalso
        Exif.model Exif.empty = NONE andalso
        Exif.software Exif.empty = NONE andalso
        Exif.dateTimeOriginal Exif.empty = NONE)
    end

  val tests =
    Test.describe "exif/orientation"
      [Test.it "all-8-orientations" testAll8Orientations,
       Test.it "invalid-orientations" testInvalidOrientations,
       Test.it "dpi-and-resolution-unit" testDpiAndResolutionUnit,
       Test.it "camera-string-helpers" testCameraStringHelpers]
end

structure ExifOrientationMain =
  Main (struct val name = "exif/orientation" val tests = ExifOrientationTests.tests end)
val () = ExifOrientationMain.main ()
