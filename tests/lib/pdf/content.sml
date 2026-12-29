(* libraries: test/unit test/property random geom2d color *)
(* PDF M7 Content Stream tests: all 62 typed op_code variants + RawOp,
   BI..ID..EI inline images, Geom2d line/quad/cubic/arc conversion,
   Color fill/stroke helpers, lossless parse(serialize ops) = ops, and
   QuickCheck property laws. *)
structure PdfContentTests =
struct
  val check = Expect.that

  fun expectError (label : string, expected : PdfCos.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle PdfCos.PdfError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun realClose (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0e~5 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun realsClose (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys andalso ListPair.all realClose (xs, ys)

  fun matClose (m1 : Geom2d.matrix, m2 : Geom2d.matrix) : bool =
    realClose (#a m1, #a m2) andalso realClose (#b m1, #b m2)
    andalso realClose (#c m1, #c m2) andalso realClose (#d m1, #d m2)
    andalso realClose (#e m1, #e m2) andalso realClose (#f m1, #f m2)

  fun cosEqual (a : PdfCos.obj, b : PdfCos.obj) : bool =
    case (a, b) of
      (PdfCos.Null, PdfCos.Null) => true
    | (PdfCos.Bool x, PdfCos.Bool y) => x = y
    | (PdfCos.Int x, PdfCos.Int y) => x = y
    | (PdfCos.Real x, PdfCos.Real y) => realClose (x, y)
    | (PdfCos.Real x, PdfCos.Int y) => realClose (x, Real.fromInt y)
    | (PdfCos.Int x, PdfCos.Real y) => realClose (Real.fromInt x, y)
    | (PdfCos.Str x, PdfCos.Str y) => x = y
    | (PdfCos.Name x, PdfCos.Name y) => x = y
    | (PdfCos.Array x, PdfCos.Array y) =>
        Vector.length x = Vector.length y
        andalso List.all (fn i => cosEqual (Vector.sub (x, i), Vector.sub (y, i)))
                  (List.tabulate (Vector.length x, fn i => i))
    | (PdfCos.Dict x, PdfCos.Dict y) =>
        List.length x = List.length y
        andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso cosEqual (v1, v2)) (x, y)
    | _ => false

  fun tjEqual (PdfContent.TjText a, PdfContent.TjText b) = a = b
    | tjEqual (PdfContent.TjAdjust a, PdfContent.TjAdjust b) = realClose (a, b)
    | tjEqual _ = false

  fun opEqual (a : PdfContent.op_code, b : PdfContent.op_code) : bool =
    case (a, b) of
      (PdfContent.Save, PdfContent.Save) => true
    | (PdfContent.Restore, PdfContent.Restore) => true
    | (PdfContent.ConcatMatrix m1, PdfContent.ConcatMatrix m2) => matClose (m1, m2)
    | (PdfContent.SetLineWidth x, PdfContent.SetLineWidth y) => realClose (x, y)
    | (PdfContent.SetLineCap x, PdfContent.SetLineCap y) => x = y
    | (PdfContent.SetLineJoin x, PdfContent.SetLineJoin y) => x = y
    | (PdfContent.SetMiterLimit x, PdfContent.SetMiterLimit y) => realClose (x, y)
    | (PdfContent.SetDash (a1, p1), PdfContent.SetDash (a2, p2)) =>
        realsClose (a1, a2) andalso realClose (p1, p2)
    | (PdfContent.SetRenderingIntent x, PdfContent.SetRenderingIntent y) => x = y
    | (PdfContent.SetFlatness x, PdfContent.SetFlatness y) => realClose (x, y)
    | (PdfContent.SetExtGState x, PdfContent.SetExtGState y) => x = y
    | (PdfContent.MoveTo (x1, y1), PdfContent.MoveTo (x2, y2)) =>
        realClose (x1, x2) andalso realClose (y1, y2)
    | (PdfContent.LineTo (x1, y1), PdfContent.LineTo (x2, y2)) =>
        realClose (x1, x2) andalso realClose (y1, y2)
    | (PdfContent.CurveTo (a1, b1, c1, d1, e1, f1), PdfContent.CurveTo (a2, b2, c2, d2, e2, f2)) =>
        realsClose ([a1, b1, c1, d1, e1, f1], [a2, b2, c2, d2, e2, f2])
    | (PdfContent.CurveToV (a1, b1, c1, d1), PdfContent.CurveToV (a2, b2, c2, d2)) =>
        realsClose ([a1, b1, c1, d1], [a2, b2, c2, d2])
    | (PdfContent.CurveToY (a1, b1, c1, d1), PdfContent.CurveToY (a2, b2, c2, d2)) =>
        realsClose ([a1, b1, c1, d1], [a2, b2, c2, d2])
    | (PdfContent.Rect (a1, b1, c1, d1), PdfContent.Rect (a2, b2, c2, d2)) =>
        realsClose ([a1, b1, c1, d1], [a2, b2, c2, d2])
    | (PdfContent.ClosePath, PdfContent.ClosePath) => true
    | (PdfContent.Stroke, PdfContent.Stroke) => true
    | (PdfContent.CloseStroke, PdfContent.CloseStroke) => true
    | (PdfContent.Fill, PdfContent.Fill) => true
    | (PdfContent.FillEvenOdd, PdfContent.FillEvenOdd) => true
    | (PdfContent.FillStroke, PdfContent.FillStroke) => true
    | (PdfContent.FillStrokeEvenOdd, PdfContent.FillStrokeEvenOdd) => true
    | (PdfContent.CloseFillStroke, PdfContent.CloseFillStroke) => true
    | (PdfContent.CloseFillStrokeEvenOdd, PdfContent.CloseFillStrokeEvenOdd) => true
    | (PdfContent.EndPath, PdfContent.EndPath) => true
    | (PdfContent.Clip, PdfContent.Clip) => true
    | (PdfContent.ClipEvenOdd, PdfContent.ClipEvenOdd) => true
    | (PdfContent.SetFillGray x, PdfContent.SetFillGray y) => realClose (x, y)
    | (PdfContent.SetStrokeGray x, PdfContent.SetStrokeGray y) => realClose (x, y)
    | (PdfContent.SetFillRgb (r1, g1, b1), PdfContent.SetFillRgb (r2, g2, b2)) =>
        realsClose ([r1, g1, b1], [r2, g2, b2])
    | (PdfContent.SetStrokeRgb (r1, g1, b1), PdfContent.SetStrokeRgb (r2, g2, b2)) =>
        realsClose ([r1, g1, b1], [r2, g2, b2])
    | (PdfContent.SetFillCmyk (c1, m1, y1, k1), PdfContent.SetFillCmyk (c2, m2, y2, k2)) =>
        realsClose ([c1, m1, y1, k1], [c2, m2, y2, k2])
    | (PdfContent.SetStrokeCmyk (c1, m1, y1, k1), PdfContent.SetStrokeCmyk (c2, m2, y2, k2)) =>
        realsClose ([c1, m1, y1, k1], [c2, m2, y2, k2])
    | (PdfContent.SetFillColorSpace x, PdfContent.SetFillColorSpace y) => x = y
    | (PdfContent.SetStrokeColorSpace x, PdfContent.SetStrokeColorSpace y) => x = y
    | (PdfContent.SetFillColorN (c1, n1), PdfContent.SetFillColorN (c2, n2)) =>
        realsClose (c1, c2) andalso n1 = n2
    | (PdfContent.SetStrokeColorN (c1, n1), PdfContent.SetStrokeColorN (c2, n2)) =>
        realsClose (c1, c2) andalso n1 = n2
    | (PdfContent.PaintShading x, PdfContent.PaintShading y) => x = y
    | (PdfContent.PaintXObject x, PdfContent.PaintXObject y) => x = y
    | (PdfContent.InlineImage {dict = d1, data = b1}, PdfContent.InlineImage {dict = d2, data = b2}) =>
        b1 = b2 andalso cosEqual (PdfCos.Dict d1, PdfCos.Dict d2)
    | (PdfContent.BeginText, PdfContent.BeginText) => true
    | (PdfContent.EndText, PdfContent.EndText) => true
    | (PdfContent.SetCharSpacing x, PdfContent.SetCharSpacing y) => realClose (x, y)
    | (PdfContent.SetWordSpacing x, PdfContent.SetWordSpacing y) => realClose (x, y)
    | (PdfContent.SetHorizScale x, PdfContent.SetHorizScale y) => realClose (x, y)
    | (PdfContent.SetLeading x, PdfContent.SetLeading y) => realClose (x, y)
    | (PdfContent.SetFont (f1, s1), PdfContent.SetFont (f2, s2)) =>
        f1 = f2 andalso realClose (s1, s2)
    | (PdfContent.SetTextRenderMode x, PdfContent.SetTextRenderMode y) => x = y
    | (PdfContent.SetTextRise x, PdfContent.SetTextRise y) => realClose (x, y)
    | (PdfContent.MoveText (x1, y1), PdfContent.MoveText (x2, y2)) =>
        realClose (x1, x2) andalso realClose (y1, y2)
    | (PdfContent.MoveTextSetLeading (x1, y1), PdfContent.MoveTextSetLeading (x2, y2)) =>
        realClose (x1, x2) andalso realClose (y1, y2)
    | (PdfContent.SetTextMatrix m1, PdfContent.SetTextMatrix m2) => matClose (m1, m2)
    | (PdfContent.NextLine, PdfContent.NextLine) => true
    | (PdfContent.ShowText x, PdfContent.ShowText y) => x = y
    | (PdfContent.NextLineShowText x, PdfContent.NextLineShowText y) => x = y
    | (PdfContent.NextLineSpacingShowText (a1, b1, s1), PdfContent.NextLineSpacingShowText (a2, b2, s2)) =>
        realClose (a1, a2) andalso realClose (b1, b2) andalso s1 = s2
    | (PdfContent.ShowTextAdjusted xs, PdfContent.ShowTextAdjusted ys) =>
        List.length xs = List.length ys andalso ListPair.all tjEqual (xs, ys)
    | (PdfContent.BeginMarked x, PdfContent.BeginMarked y) => x = y
    | (PdfContent.BeginMarkedProps (t1, p1), PdfContent.BeginMarkedProps (t2, p2)) =>
        t1 = t2 andalso cosEqual (p1, p2)
    | (PdfContent.EndMarked, PdfContent.EndMarked) => true
    | (PdfContent.RawOp (n1, a1), PdfContent.RawOp (n2, a2)) =>
        n1 = n2 andalso List.length a1 = List.length a2 andalso ListPair.all cosEqual (a1, a2)
    | _ => false

  fun opsEqual (xs : PdfContent.op_code list, ys : PdfContent.op_code list) : bool =
    List.length xs = List.length ys andalso ListPair.all opEqual (xs, ys)

  fun testAllOperatorsRoundTrip () =
    let
      val m1 : Geom2d.matrix = {a = 1.5, b = 0.25, c = ~0.25, d = 1.5, e = 10.0, f = ~20.5}
      val m2 : Geom2d.matrix = {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 72.0, f = 720.0}
      val allOps : PdfContent.op_code list = [
        PdfContent.Save,
        PdfContent.ConcatMatrix m1,
        PdfContent.SetLineWidth 2.5,
        PdfContent.SetLineCap 1,
        PdfContent.SetLineJoin 2,
        PdfContent.SetMiterLimit 4.0,
        PdfContent.SetDash ([3.0, 1.5], 0.5),
        PdfContent.SetRenderingIntent "RelativeColorimetric",
        PdfContent.SetFlatness 0.5,
        PdfContent.SetExtGState "GS1",
        PdfContent.MoveTo (10.0, 20.0),
        PdfContent.LineTo (30.0, 40.0),
        PdfContent.CurveTo (1.0, 2.0, 3.0, 4.0, 5.0, 6.0),
        PdfContent.CurveToV (7.0, 8.0, 9.0, 10.0),
        PdfContent.CurveToY (11.0, 12.0, 13.0, 14.0),
        PdfContent.Rect (0.0, 0.0, 100.0, 50.0),
        PdfContent.ClosePath,
        PdfContent.Stroke,
        PdfContent.CloseStroke,
        PdfContent.Fill,
        PdfContent.FillEvenOdd,
        PdfContent.FillStroke,
        PdfContent.FillStrokeEvenOdd,
        PdfContent.CloseFillStroke,
        PdfContent.CloseFillStrokeEvenOdd,
        PdfContent.EndPath,
        PdfContent.Clip,
        PdfContent.ClipEvenOdd,
        PdfContent.SetFillGray 0.25,
        PdfContent.SetStrokeGray 0.75,
        PdfContent.SetFillRgb (0.1, 0.2, 0.3),
        PdfContent.SetStrokeRgb (0.4, 0.5, 0.6),
        PdfContent.SetFillCmyk (0.1, 0.2, 0.3, 0.4),
        PdfContent.SetStrokeCmyk (0.5, 0.4, 0.3, 0.2),
        PdfContent.SetFillColorSpace "CS1",
        PdfContent.SetStrokeColorSpace "CS2",
        PdfContent.SetFillColorN ([0.5, 0.25], NONE),
        PdfContent.SetFillColorN ([0.1], SOME "Pat1"),
        PdfContent.SetFillColorN ([], SOME "PatOnly"),
        PdfContent.SetStrokeColorN ([0.75], NONE),
        PdfContent.SetStrokeColorN ([0.2, 0.8], SOME "Pat2"),
        PdfContent.PaintShading "Sh1",
        PdfContent.PaintXObject "Im1",
        PdfContent.InlineImage {
          dict = [("W", PdfCos.Int 2), ("H", PdfCos.Int 2),
                  ("BPC", PdfCos.Int 8), ("CS", PdfCos.Name "G")],
          data = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]
        },
        PdfContent.BeginText,
        PdfContent.SetCharSpacing 0.5,
        PdfContent.SetWordSpacing 1.25,
        PdfContent.SetHorizScale 95.0,
        PdfContent.SetLeading 14.0,
        PdfContent.SetFont ("F1", 12.0),
        PdfContent.SetTextRenderMode 2,
        PdfContent.SetTextRise ~1.5,
        PdfContent.MoveText (10.0, ~14.0),
        PdfContent.MoveTextSetLeading (0.0, ~16.0),
        PdfContent.SetTextMatrix m2,
        PdfContent.NextLine,
        PdfContent.ShowText (Byte.stringToBytes "Hello"),
        PdfContent.NextLineShowText (Byte.stringToBytes "Line 2"),
        PdfContent.NextLineSpacingShowText (1.0, 0.2, Byte.stringToBytes "Line 3"),
        PdfContent.ShowTextAdjusted [
          PdfContent.TjText (Byte.stringToBytes "A"),
          PdfContent.TjAdjust ~120.0,
          PdfContent.TjText (Byte.stringToBytes "V"),
          PdfContent.TjAdjust 45.5,
          PdfContent.TjText (Byte.stringToBytes "A")
        ],
        PdfContent.EndText,
        PdfContent.BeginMarked "Artifact",
        PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 7)]),
        PdfContent.BeginMarkedProps ("Span", PdfCos.Name "Prop1"),
        PdfContent.EndMarked,
        PdfContent.RawOp ("BX", []),
        PdfContent.RawOp ("d0", [PdfCos.Int 500, PdfCos.Int 0]),
        PdfContent.RawOp ("EX", []),
        PdfContent.Restore
      ]
      val serialized = PdfContent.serialize allOps
      val parsed = PdfContent.parse serialized
      val () = check ("all 63 op_code kinds round-trip losslessly", opsEqual (parsed, allOps))
    in () end

  fun testSynonymsCompactAndInlineImages () =
    let
      (* Obsolete F, sc, SC, compact delimiters without spaces, comments *)
      val compact = Byte.stringToBytes
        ("F 0.5 sc 0.2 0.3 SC % comment\nBT(Hi)Tj(Next)' 1 2(Sp)\"[(A)-50(B)]TJ ET")
      val ops = PdfContent.parse compact
      val expected = [
        PdfContent.Fill,
        PdfContent.SetFillColorN ([0.5], NONE),
        PdfContent.SetStrokeColorN ([0.2, 0.3], NONE),
        PdfContent.BeginText,
        PdfContent.ShowText (Byte.stringToBytes "Hi"),
        PdfContent.NextLineShowText (Byte.stringToBytes "Next"),
        PdfContent.NextLineSpacingShowText (1.0, 2.0, Byte.stringToBytes "Sp"),
        PdfContent.ShowTextAdjusted [
          PdfContent.TjText (Byte.stringToBytes "A"),
          PdfContent.TjAdjust ~50.0,
          PdfContent.TjText (Byte.stringToBytes "B")
        ],
        PdfContent.EndText
      ]
      val () = check ("synonyms F/sc/SC and compact tokenization", opsEqual (ops, expected))

      (* Inline image whose raw uncompressed pixel data literally contains "\nEI\n"! *)
      val trickyPixels = Byte.stringToBytes "AB\nEI\nCD" (* 8 bytes = 8x1 Gray8 *)
      val imgOps = [
        PdfContent.Save,
        PdfContent.InlineImage {
          dict = [("W", PdfCos.Int 8), ("H", PdfCos.Int 1),
                  ("BPC", PdfCos.Int 8), ("CS", PdfCos.Name "G")],
          data = trickyPixels
        },
        PdfContent.Restore
      ]
      val () = check ("inline image with embedded \\nEI\\n in uncompressed pixels",
                      opsEqual (PdfContent.parse (PdfContent.serialize imgOps), imgOps))

      (* Inline image with explicit PDF 2.0 /L containing arbitrary binary + EI *)
      val binPixels = Word8Vector.concat [
        Word8Vector.fromList [0w0, 0wxFF, 0w10],
        Byte.stringToBytes " EI ",
        Word8Vector.fromList [0wx80, 0wx01]
      ]
      val imgLenOps = [
        PdfContent.InlineImage {
          dict = [("W", PdfCos.Int 3), ("H", PdfCos.Int 3), ("BPC", PdfCos.Int 8),
                  ("CS", PdfCos.Name "G"), ("F", PdfCos.Name "Fl"),
                  ("L", PdfCos.Int (Word8Vector.length binPixels))],
          data = binPixels
        },
        PdfContent.EndPath
      ]
      val () = check ("inline image with PDF 2.0 /L and binary EI bytes",
                      opsEqual (PdfContent.parse (PdfContent.serialize imgLenOps), imgLenOps))

      (* Empty inline image data *)
      val emptyImgOps = [
        PdfContent.InlineImage {dict = [("W", PdfCos.Int 0), ("H", PdfCos.Int 0)],
                                data = Word8Vector.fromList []},
        PdfContent.Save
      ]
      val () = check ("empty inline image round-trip",
                      opsEqual (PdfContent.parse (PdfContent.serialize emptyImgOps), emptyImgOps))
    in () end

  fun testGeom2dAndColorBuilders () =
    let
      (* Contiguous line + quad + cubic chain -> single MoveTo *)
      val p0 = Geom2d.pt (0.0, 0.0)
      val p1 = Geom2d.pt (10.0, 0.0)
      val q1 = Geom2d.pt (13.0, 6.0)
      val p2 = Geom2d.pt (16.0, 0.0)
      val c1 = Geom2d.pt (18.0, 5.0)
      val c2 = Geom2d.pt (22.0, 5.0)
      val p3 = Geom2d.pt (24.0, 0.0)
      val p4 = Geom2d.pt (50.0, 50.0)
      val p5 = Geom2d.pt (60.0, 50.0)
      val ops = PdfContent.fromGeom2dSegments [
        Geom2d.SegLine (p0, p1),
        Geom2d.SegQuad (p1, q1, p2),
        Geom2d.SegCubic (p2, c1, c2, p3),
        Geom2d.SegLine (p4, p5) (* disjoint -> new MoveTo *)
      ]
      val expectedOps = [
        PdfContent.MoveTo (0.0, 0.0),
        PdfContent.LineTo (10.0, 0.0),
        PdfContent.CurveTo (12.0, 4.0, 14.0, 4.0, 16.0, 0.0),
        PdfContent.CurveTo (18.0, 5.0, 22.0, 5.0, 24.0, 0.0),
        PdfContent.MoveTo (50.0, 50.0),
        PdfContent.LineTo (60.0, 50.0)
      ]
      val () = check ("fromGeom2dSegments chains contiguous & elevates quad",
                      opsEqual (ops, expectedOps))

      (* Elliptical arc -> MoveTo + >= 2 CurveTo cubics ending at exact endpoint *)
      val arcOps = PdfContent.fromGeom2dSegments [
        Geom2d.SegArc {
          from = Geom2d.pt (10.0, 0.0),
          rx = 10.0, ry = 10.0,
          xAxisRotationDeg = 0.0,
          largeArc = false, sweep = true,
          to = Geom2d.pt (0.0, 10.0)
        }
      ]
      val () = check ("fromGeom2dSegments arc produces MoveTo + CurveTo chain",
                      case arcOps of
                        PdfContent.MoveTo (x0, y0) :: rest =>
                          realClose (x0, 10.0) andalso realClose (y0, 0.0)
                          andalso List.length rest >= 2
                          andalso List.all (fn PdfContent.CurveTo _ => true | _ => false) rest
                          andalso (case List.last rest of
                                     PdfContent.CurveTo (_, _, _, _, ex, ey) =>
                                       realClose (ex, 0.0) andalso realClose (ey, 10.0)
                                   | _ => false)
                      | _ => false)

      (* Degenerate zero-length arc -> empty ops *)
      val degArc = PdfContent.fromGeom2dSegments [
        Geom2d.SegArc {
          from = Geom2d.pt (5.0, 5.0), rx = 10.0, ry = 10.0,
          xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
          to = Geom2d.pt (5.0, 5.0)
        }
      ]
      val () = check ("degenerate arc produces []", List.null degArc)

      (* setFillColor and setStrokeColor with sRGB and out-of-gamut clamping *)
      val () = check ("setFillColor rgb8",
                      opEqual (PdfContent.setFillColor (Color.fromRgb8 (255, 0, 128)),
                               PdfContent.SetFillRgb (1.0, 0.0, 128.0 / 255.0)))
      val wide = Color.fromSrgb {r = 1.5, g = ~0.3, b = 0.5, a = 0.8}
      val () = check ("setStrokeColor clamps extended sRGB to [0, 1]",
                      opEqual (PdfContent.setStrokeColor wide,
                               PdfContent.SetStrokeRgb (1.0, 0.0, 0.5)))
    in () end

  fun testSyntaxErrors () =
    let
      val () = expectError ("wrong arity for m", PdfCos.SyntaxError,
                            fn () => PdfContent.parse (Byte.stringToBytes "10 m"))
      val () = expectError ("wrong type for Tf", PdfCos.SyntaxError,
                            fn () => PdfContent.parse (Byte.stringToBytes "12 12 Tf"))
      val () = expectError ("trailing operands without op", PdfCos.SyntaxError,
                            fn () => PdfContent.parse (Byte.stringToBytes "1 2 3"))
      val () = expectError ("unterminated inline image", PdfCos.TruncatedData,
                            fn () => PdfContent.parse (Byte.stringToBytes "BI /W 2 /H 2"))
    in () end

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun lawContentRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (1, 15), Gen.intRange (~5000, 5000), Gen.intRange (0, 20000))
      fun show (nOps, v, seed) =
        "nOps=" ^ Int.toString nOps ^ " v=" ^ Int.toString v ^ " seed=" ^ Int.toString seed
      fun mkOp (k, v, seed) : PdfContent.op_code =
        let
          val x = Real.fromInt ((v + k * 37) mod 10000) / 100.0
          val y = Real.fromInt ((seed - k * 53) mod 10000) / 100.0
          val tag = (seed + k * 13) mod 14
        in
          case tag of
            0 => PdfContent.Save
          | 1 => PdfContent.Restore
          | 2 => PdfContent.MoveTo (x, y)
          | 3 => PdfContent.LineTo (x, y)
          | 4 => PdfContent.CurveTo (x, y, x + 1.0, y - 1.0, x + 2.0, y + 2.0)
          | 5 => PdfContent.SetDash ([Real.abs x + 1.0, Real.abs y + 0.5], Real.abs x)
          | 6 => PdfContent.SetFillRgb (0.25, 0.5, 0.75)
          | 7 => PdfContent.SetFont ("F" ^ Int.toString (k + 1), Real.abs x + 1.0)
          | 8 => PdfContent.ShowText (Byte.stringToBytes ("txt(" ^ Int.toString k ^ ")"))
          | 9 => PdfContent.ShowTextAdjusted [
                   PdfContent.TjText (Byte.stringToBytes "ab"),
                   PdfContent.TjAdjust x,
                   PdfContent.TjText (Byte.stringToBytes "cd")
                 ]
          | 10 => PdfContent.BeginMarkedProps ("Span", PdfCos.Dict [("MCID", PdfCos.Int k)])
          | 11 => PdfContent.EndMarked
          | 12 => PdfContent.ConcatMatrix {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = x, f = y}
          | _ => PdfContent.RawOp ("CustomOp", [PdfCos.Int k, PdfCos.Name ("N" ^ Int.toString k)])
        end
    in
      runProp ("content-stream-roundtrip", 150,
        Prop.forAllGen (gen, show) (fn (nOps, v, seed) =>
          let
            val ops = List.tabulate (nOps, fn k => mkOp (k, v, seed))
            val bytes = PdfContent.serialize ops
            val parsed = PdfContent.parse bytes
          in
            Prop.holds (opsEqual (parsed, ops))
          end))
    end

  fun testAuditHardening () =
    let
      (* 1. Graphics state stack (q/Q) depth cap: > 256 -> LimitExceeded, 256 -> OK *)
      val tooDeepQ = Byte.stringToBytes (String.concat (List.tabulate (260, fn _ => "q ")))
      val () = expectError ("260 nested q ops -> LimitExceeded", PdfCos.LimitExceeded,
                            fn () => PdfContent.parse tooDeepQ)
      val okQ = Byte.stringToBytes (
        String.concat (List.tabulate (256, fn _ => "q "))
        ^ String.concat (List.tabulate (256, fn _ => "Q ")))
      val () = check ("256 balanced q/Q parses cleanly",
                      List.length (PdfContent.parse okQ) = 512)

      (* 2. Inline image huge dimensions / /L near Int.maxInt must not raise Overflow *)
      val hugeImgDims = Byte.stringToBytes
        "BI /W 1000000000 /H 1000000000 /BPC 8 /CS /RGB ID\nABC\nEI"
      val () = check ("inline image huge W*H does not overflow",
                      case PdfContent.parse hugeImgDims of
                        [PdfContent.InlineImage {data, ...}] => Byte.bytesToString data = "ABC"
                      | _ => false)
      val hugeLen =
        case Int.maxInt of
          SOME m => Int.toString m
        | NONE => "1073741823"
      val hugeImgLen = Byte.stringToBytes ("BI /W 1 /H 1 /L " ^ hugeLen ^ " ID\nA\nEI")
      val () = expectError ("inline image /L = Int.maxInt -> SyntaxError (no Overflow)",
                            PdfCos.SyntaxError,
                            fn () => PdfContent.parse hugeImgLen)

      (* 3. RawOp content-stream injection attempts rejected on serialize *)
      val () = expectError ("RawOp with whitespace/newline rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.RawOp ("Tj\n(pwn) Tj", [])])
      val () = expectError ("RawOp empty name rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.RawOp ("", [])])
      val () = expectError ("RawOp delimiter '/' rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.RawOp ("A/B", [])])
      val () = expectError ("RawOp keyword 'true' rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.RawOp ("true", [])])
      val () = expectError ("RawOp numeric token '123' rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.RawOp ("123", [])])
      val () = expectError ("empty SetFillColorN rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.SetFillColorN ([], NONE)])
      val () = expectError ("empty SetStrokeColorN rejected", PdfCos.SyntaxError,
                            fn () => PdfContent.serialize [PdfContent.SetStrokeColorN ([], NONE)])
    in () end

  val tests =
    Test.describe "pdf/content"
      [Test.it "all-operators-roundtrip" testAllOperatorsRoundTrip,
       Test.it "synonyms-compact-and-inline-images" testSynonymsCompactAndInlineImages,
       Test.it "geom2d-and-color-builders" testGeom2dAndColorBuilders,
       Test.it "syntax-errors" testSyntaxErrors,
       Test.it "audit-hardening" testAuditHardening,
       Test.it "law-content-roundtrip" lawContentRoundTrip]
end

structure PdfContentTestsMain =
  Main (struct val name = "pdf/content" val tests = PdfContentTests.tests end)
val () = PdfContentTestsMain.main ()
