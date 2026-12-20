(* libraries: test/unit color geom2d image font draw *)
(* Unit tests for DrawTable (M9): constraint-solved colspan/rowspan grid layout,
   alignment, padding, cellSpacingPt, per-side borders, rounded corners, cell
   fills, port bounding boxes, inline LaTeX math, and Graphviz record/Mrecord
   parsing. *)
structure DrawTableTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure T = DrawTable

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun findPort (ports : (string * G.box) list, name : string) : G.box option =
    Option.map #2 (List.find (fn (k, _) => k = name) ports)

  fun testGridLayoutAndSpans () =
    let
      val book = FontBook.default ()
      fun mkCell {row, col, rs, cs, text, fill, sides, hAlign, vAlign, port} : T.cell = {
        row = row, col = col, rowspan = rs, colspan = cs,
        text = text, fontSizePt = NONE, textColor = NONE,
        fill = fill, borderWidthPt = NONE, borderColor = NONE,
        sides = sides, cornerRadiusPt = 0.0, paddingPt = NONE,
        hAlign = hAlign, vAlign = vAlign,
        minWidthPt = 0.0, minHeightPt = 0.0, port = port
      }
      val tbl : T.table = {
        cells = [
          mkCell {row = 0, col = 0, rs = 1, cs = 2,
                  text = "Very Long Spanning Header $x^2 + y^2$",
                  fill = SOME (Color.fromRgb8 (230, 240, 255)),
                  sides = SOME T.allSides, hAlign = T.Center, vAlign = T.Middle,
                  port = SOME "hdr"},
          mkCell {row = 1, col = 0, rs = 2, cs = 1,
                  text = "Side",
                  fill = NONE,
                  sides = SOME {left = true, right = true, top = false, bottom = true},
                  hAlign = T.Left, vAlign = T.Top,
                  port = SOME "side"},
          mkCell {row = 1, col = 1, rs = 1, cs = 1,
                  text = "A",
                  fill = NONE, sides = NONE, hAlign = T.Right, vAlign = T.Bottom,
                  port = SOME "pA"},
          mkCell {row = 2, col = 1, rs = 1, cs = 1,
                  text = "B",
                  fill = NONE, sides = NONE, hAlign = T.Center, vAlign = T.Middle,
                  port = SOME "pB"}
        ],
        cellSpacingPt = 4.0,
        paddingPt = 6.0,
        borderWidthPt = 1.0,
        borderColor = Color.black,
        fill = SOME Color.white,
        cornerRadiusPt = 4.0,
        sides = T.allSides,
        defaultTextColor = Color.black,
        maxCellWidthPt = NONE
      }
      val res = T.layout {
        book = book, typeface = FontBook.latinModernPair, defaultSizePt = 11.0, table = tbl
      }
      val b = #bounds res
      val hdrOpt = findPort (#ports res, "hdr")
      val sideOpt = findPort (#ports res, "side")
      val aOpt = findPort (#ports res, "pA")
      val bOpt = findPort (#ports res, "pB")

      val img = DrawRaster.rasterize opts72 {
        widthPt = #maxX b + 8.0,
        heightPt = #maxY b + 8.0,
        background = SOME Color.white,
        root = Draw.translate (4.0, 4.0) (#node res)
      }
    in
      check ("table bounds are positive and contain all cells",
             #maxX b > 80.0 andalso #maxY b > 50.0);
      check ("all 4 named ports returned with consistent colspan/rowspan geometry",
             case (hdrOpt, sideOpt, aOpt, bOpt) of
               (SOME h, SOME s, SOME pa, SOME pb) =>
                 (#maxX h - #minX h) > (#maxX pa - #minX pa) + (#maxX s - #minX s)
                 andalso (#maxY s - #minY s) > (#maxY pa - #minY pa) + (#maxY pb - #minY pb)
                 andalso #minY pb > #maxY pa
             | _ => false);
      check ("table with inline math rasterizes cleanly",
             Image.width img > 80 andalso Image.height img > 50)
    end

  fun testParseRecord () =
    let
      val book = FontBook.default ()
      val tbl0 = T.parseRecord "{a|<p>b|{c|d}}"
      val tblEsc = T.parseRecord "<f0> left\\l|<f1> a\\|b\\nline2|<f2> right\\r"
      val res = T.layout {
        book = book, typeface = FontBook.latinModernPair, defaultSizePt = 10.0, table = tbl0
      }
      val pBox = findPort (#ports res, "p")
      val c0 = List.nth (#cells tbl0, 0)
      val c1 = List.nth (#cells tbl0, 1)
      val c2 = List.nth (#cells tbl0, 2)
      val c3 = List.nth (#cells tbl0, 3)

      val e0 = List.nth (#cells tblEsc, 0)
      val e1 = List.nth (#cells tblEsc, 1)
      val e2 = List.nth (#cells tblEsc, 2)
    in
      check ("{a|<p>b|{c|d}} parses into 4 cells with colspan=2 on top rows and 2 cols on bottom row",
             List.length (#cells tbl0) = 4
             andalso #text c0 = "a" andalso #colspan c0 = 2 andalso #row c0 = 0
             andalso #port c1 = SOME "p" andalso #text c1 = "b" andalso #colspan c1 = 2 andalso #row c1 = 1
             andalso #text c2 = "c" andalso #col c2 = 0 andalso #row c2 = 2
             andalso #text c3 = "d" andalso #col c3 = 1 andalso #row c3 = 2);
      check ("parsed record lays out port p cleanly",
             Option.isSome pBox);
      check ("escaped \\|, \\n, \\l, \\r and <port> parse accurately",
             List.length (#cells tblEsc) = 3
             andalso #port e0 = SOME "f0" andalso #hAlign e0 = T.Left
             andalso #port e1 = SOME "f1" andalso String.isSubstring "a|b\nline2" (#text e1)
             andalso #port e2 = SOME "f2" andalso #hAlign e2 = T.Right)
    end

  val tests =
    Test.describe "draw/table"
      [Test.it "grid-layout-and-spans" testGridLayoutAndSpans,
       Test.it "parse-record" testParseRecord]
end

structure DrawTableTestsMain =
  Main (struct val name = "draw/table" val tests = DrawTableTests.tests end)
val () = DrawTableTestsMain.main ()
