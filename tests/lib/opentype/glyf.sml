(* libraries: test/unit unicode compress geom2d *)
(* OpenType M4 tests: TrueType loca (short & long) and glyf decoding:
   empty glyphs, simple glyphs with RLE REPEAT_FLAG & bytecode instruction skip,
   consecutive off-curve midpoint insertion (incl. contour starting off-curve and
   all-off-curve rings), and recursive F2Dot14 composite glyphs (scale, 2x2 affine,
   scaled/unscaled offsets, and point-matched alignment). *)
structure OpenTypeGlyfTests =
struct
  val check = Expect.that

  fun u8 n = [Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF)))]
  fun u16 n =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
  fun u32 n =
    let val w = Word32.fromInt n
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))] end

  fun approx (eps, a, b) = Real.abs (a - b) <= eps

  fun pad4 (bytes : Word8.word list) : Word8.word list =
    let val r = List.length bytes mod 4
    in if r = 0 then bytes else bytes @ List.tabulate (4 - r, fn _ => 0w0 : Word8.word) end

  fun patchU16 (v, off, n) =
    let val bs = u16 n
    in Word8Vector.tabulate (Word8Vector.length v, fn i =>
         if i = off then List.nth (bs, 0)
         else if i = off + 1 then List.nth (bs, 1)
         else Word8Vector.sub (v, i)) end

  fun makeFontWithRawGlyphs (glyphs : Word8.word list list, longLoca : bool) : OpenType.font =
    let
      val n = List.length glyphs
      val base = OpenTypeOutline.createTrueType {
        familyName = "GlyfTest", styleName = "Regular", postScriptName = "GlyfTest-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (n, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = if i = 0 then [] else [64 + i],
          advanceWidth = 600, lsb = 0, contours = []
        })
      }
      fun pack ([], cur, offAcc, dataAcc) =
            (List.rev (cur :: offAcc), Word8Vector.fromList (List.concat (List.rev dataAcc)))
        | pack (g :: rest, cur, offAcc, dataAcc) =
            let val p = if List.null g then [] else pad4 g
            in pack (rest, cur + List.length p, cur :: offAcc, p :: dataAcc) end
      val (offs, glyfBytes) = pack (glyphs, 0, [], [])
      val locaBytes =
        Word8Vector.fromList (List.concat (List.map (fn o' => if longLoca then u32 o' else u16 (o' div 2)) offs))
      val head = patchU16 (Option.valOf (OpenType.rawTable (base, "head")), 50, if longLoca then 1 else 0)
      val f1 = OpenType.withRawTable (OpenType.withRawTable (OpenType.withRawTable (base, "head", head),
                                                             "loca", locaBytes), "glyf", glyfBytes)
    in
      OpenType.parse (OpenType.toBytes f1)
    end

  (* Build a raw simple glyph with explicit (x, y, onCurve) points and optional dummy instructions *)
  fun rawSimpleGlyph (pts : (int * int * bool) list, instrBytes : Word8.word list, useRepeat : bool) =
    let
      val n = List.length pts
      (* Encode with simple 16-bit deltas or uniform flags when testing REPEAT_FLAG *)
      val (flags, xs, ys) =
        if useRepeat then
          (* All points have identical flag: ON_CURVE = 0x01, 16-bit signed dx/dy *)
          let
            fun deltas ([], _, _, xa, ya) = (List.rev xa, List.rev ya)
              | deltas ((x, y, _) :: r, px, py, xa, ya) =
                  deltas (r, x, y, u16 (x - px) :: xa, u16 (y - py) :: ya)
            val (xl, yl) = deltas (pts, 0, 0, [], [])
          in
            ([0wx09, Word8.fromInt (n - 1)], List.concat xl, List.concat yl)
          end
        else
          let
            fun enc ([], _, _, fa, xa, ya) = (List.rev fa, List.concat (List.rev xa), List.concat (List.rev ya))
              | enc ((x, y, on) :: r, px, py, fa, xa, ya) =
                  let val fl = if on then 0w1 else 0w0
                  in enc (r, x, y, fl :: fa, u16 (x - px) :: xa, u16 (y - py) :: ya) end
          in
            enc (pts, 0, 0, [], [], [])
          end
    in
      List.concat [
        u16 1, u16 0, u16 0, u16 500, u16 500, (* header *)
        u16 (n - 1),                           (* endPtsOfContours *)
        u16 (List.length instrBytes),          (* instructionLength *)
        instrBytes,
        flags, xs, ys
      ]
    end

  fun testSimpleContoursAndOffCurve () =
    let
      (* GID 0: empty *)
      val g0 = []
      (* GID 1: square with RLE REPEAT_FLAG + 5 bytes of hinting instructions *)
      val g1 = rawSimpleGlyph ([(0, 0, true), (200, 0, true), (200, 300, true), (0, 300, true)],
                               [0wxB0, 0w1, 0w2, 0w3, 0w4], true)
      (* GID 2: all-off-curve 4-point diamond -> 4 closed SegQuad curves!
         Control points at (0,0), (200,0), (200,200), (0,200) -> midpoints at (100,0), (200,100), (100,200), (0,100).
         Exact quadratic bbox is [50, 150]? Wait: x(t) for (0,100)->(0,0)->(100,0) has minX at t=0 -> 0?
         Let's check: p0=(0,100), c=(0,0), p2=(100,0) -> x(t) = (1-t)^2*0 + 2(1-t)t*0 + t^2*100 -> minX = 0!
         And maxX = 200, minY = 0, maxY = 200! Wait: symmetric midpoints touch 0..200 at t=0/1?
         Wait: p0=(100,0), c=(200,0), p2=(200,100) -> maxX = 200 at t=1!
         Let's test (0,100), (100,200), (200,100), (100,0) all off-curve!
         Midpoints: (50,150), (150,150), (150,50), (50,50).
         Top quad: (50,150) --ctrl(100,200)--> (150,150): y(0.5) = 0.25*150 + 0.5*200 + 0.25*150 = 175.0!
         Exact tight bbox is [25, 175] x [25, 175]! *)
      val g2 = rawSimpleGlyph ([(0, 100, false), (100, 200, false), (200, 100, false), (100, 0, false)], [], false)
      (* GID 3: contour starting off-curve, ending on-curve: off(100,200), on(200,0), on(0,0)
         -> SegQuad((0,0), (100,200), (200,0)) + SegLine((200,0), (0,0)) -> exact maxY = 100.0! *)
      val g3 = rawSimpleGlyph ([(100, 200, false), (200, 0, true), (0, 0, true)], [], false)

      fun verifyAll f =
        let
          val o0 = OpenTypeOutline.glyphOutline (f, 0)
          val () = check ("empty glyph has empty contours and EmptyBox",
                          List.null (#contours o0) andalso
                          (case #bbox o0 of Geom2d.EmptyBox => true | _ => false))
          val o1 = OpenTypeOutline.glyphOutline (f, 1)
          val () = check ("RLE + instructions square has 1 contour, 4 segments",
                          List.length (#contours o1) = 1 andalso List.length (List.hd (#contours o1)) = 4)
          val () = check ("square tight bbox = [0,200]x[0,300]",
                          case #bbox o1 of
                            Geom2d.Box b => approx (1.0e~6, #minX b, 0.0) andalso approx (1.0e~6, #maxX b, 200.0)
                                            andalso approx (1.0e~6, #minY b, 0.0) andalso approx (1.0e~6, #maxY b, 300.0)
                          | _ => false)
          val o2 = OpenTypeOutline.glyphOutline (f, 2)
          val () = check ("all-off-curve 4-point contour expands to 4 SegQuad",
                          List.length (#contours o2) = 1 andalso
                          List.length (List.hd (#contours o2)) = 4 andalso
                          List.all (fn Geom2d.SegQuad _ => true | _ => false) (List.hd (#contours o2)))
          val () = check ("all-off-curve exact analytical bbox = [25,175]x[25,175]",
                          case #bbox o2 of
                            Geom2d.Box b => approx (1.0e~6, #minX b, 25.0) andalso approx (1.0e~6, #maxX b, 175.0)
                                            andalso approx (1.0e~6, #minY b, 25.0) andalso approx (1.0e~6, #maxY b, 175.0)
                          | _ => false)
          val o3 = OpenTypeOutline.glyphOutline (f, 3)
          val () = check ("start-off-curve contour tight maxY = 100.0",
                          case #bbox o3 of
                            Geom2d.Box b => approx (1.0e~6, #minX b, 0.0) andalso approx (1.0e~6, #maxX b, 200.0)
                                            andalso approx (1.0e~6, #minY b, 0.0) andalso approx (1.0e~6, #maxY b, 100.0)
                          | _ => false)
        in () end

      val () = verifyAll (makeFontWithRawGlyphs ([g0, g1, g2, g3], false))
      val () = verifyAll (makeFontWithRawGlyphs ([g0, g1, g2, g3], true))
    in
      ()
    end

  fun testCompositeTransformsAndPointMatching () =
    let
      (* GID 0: empty; GID 1: rectangle [0,100] x [0,200] *)
      val g0 = []
      val g1 = rawSimpleGlyph ([(0, 0, true), (100, 0, true), (100, 200, true), (0, 200, true)], [], false)
      (* GID 2: composite referencing GID 1 twice:
         Comp A: identity, dx=50, dy=0 -> [50,150]x[0,200]
         Comp B: 2x2 F2Dot14: xscale=0.5 (8192), scale01=0, scale10=0.5 (8192), yscale=1.0 (16384), dx=0, dy=100
           x' = 0.5*x + 0.5*y + 0 -> corners (0,0)->0, (100,0)->50, (100,200)->150, (0,200)->100 -> [0,150]
           y' = 0*x + 1.0*y + 100 -> [100,300]
         Combined bbox: [0,150] x [0,300]! *)
      val g2 = List.concat [
        u16 65535, u16 0, u16 0, u16 150, u16 300,
        (* Comp A: MORE_COMPONENTS (0x20) | ARGS_ARE_XY_VALUES (0x02) | ARG_1_AND_2_ARE_WORDS (0x01) = 0x23 *)
        u16 0x0023, u16 1, u16 50, u16 0,
        (* Comp B: WE_HAVE_A_TWO_BY_TWO (0x80) | ARGS_ARE_XY_VALUES (0x02) | ARG_1_AND_2_ARE_WORDS (0x01) = 0x83 *)
        u16 0x0083, u16 1, u16 0, u16 100,
        u16 8192, u16 0, u16 8192, u16 16384
      ]
      (* GID 3: composite using point-matching (ARGS_ARE_XY_VALUES = 0):
         Comp A: GID 1 at (0,0) -> pts 0=(0,0), 1=(100,0), 2=(100,200), 3=(0,200)
         Comp B: GID 1 matching parent pt 2 (100,200) to component pt 0 (0,0) -> shifts Comp B to [100,200]x[200,400]! *)
      val g3 = List.concat [
        u16 65535, u16 0, u16 0, u16 200, u16 400,
        u16 0x0022, u16 1, u8 0, u8 0,    (* MORE_COMPONENTS | XY_VALUES (8-bit args 0, 0) *)
        u16 0x0000, u16 1, u8 2, u8 0     (* point matching: parent pt 2 = comp pt 0 *)
      ]
      (* GID 4: nested composite referencing GID 2 with uniform scale 0.5 (8192) and SCALED_COMPONENT_OFFSET (0x800):
         dx = 100, dy = 200 -> scaled offset = (50, 100).
         GID 2 bbox [0,150]x[0,300] scaled 0.5 -> [0,75]x[0,150] + (50,100) -> [50,125]x[100,250]! *)
      val g4 = List.concat [
        u16 65535, u16 50, u16 100, u16 125, u16 250,
        (* SCALED_COMPONENT_OFFSET (0x800) | WE_HAVE_A_SCALE (0x08) | XY (0x02) | WORDS (0x01) = 0x080B *)
        u16 0x080B, u16 2, u16 100, u16 200, u16 8192
      ]

      val f = makeFontWithRawGlyphs ([g0, g1, g2, g3, g4], false)
      val o2 = OpenTypeOutline.glyphOutline (f, 2)
      val () = check ("composite 2x2 has 2 contours", List.length (#contours o2) = 2)
      val () = check ("composite 2x2 exact bbox [0,150]x[0,300]",
                      case #bbox o2 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 0.0) andalso approx (1.0e~4, #maxX b, 150.0)
                                        andalso approx (1.0e~4, #minY b, 0.0) andalso approx (1.0e~4, #maxY b, 300.0)
                      | _ => false)

      val o3 = OpenTypeOutline.glyphOutline (f, 3)
      val () = check ("point-matched composite bbox [0,200]x[0,400]",
                      case #bbox o3 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 0.0) andalso approx (1.0e~4, #maxX b, 200.0)
                                        andalso approx (1.0e~4, #minY b, 0.0) andalso approx (1.0e~4, #maxY b, 400.0)
                      | _ => false)

      val o4 = OpenTypeOutline.glyphOutline (f, 4)
      val () = check ("nested scaled-offset composite bbox [50,125]x[100,250]",
                      case #bbox o4 of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 50.0) andalso approx (1.0e~4, #maxX b, 125.0)
                                        andalso approx (1.0e~4, #minY b, 100.0) andalso approx (1.0e~4, #maxY b, 250.0)
                      | _ => false)
    in
      ()
    end

  val tests =
    Test.describe "opentype/glyf"
      [Test.it "simple-contours-rle-and-offcurve" testSimpleContoursAndOffCurve,
       Test.it "composite-f2dot14-and-point-matching" testCompositeTransformsAndPointMatching]
end

structure OpenTypeGlyfTestsMain =
  Main (struct val name = "opentype/glyf" val tests = OpenTypeGlyfTests.tests end)
val () = OpenTypeGlyfTestsMain.main ()
