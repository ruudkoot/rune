(* Pure-SML embedded geometric sans-serif text and math OpenType fallback font.
   Synthesizes crisp vector outlines via OpenTypeOutline.createTrueType covering
   printable ASCII, Latin-1 accents, Greek, math operators/relations/arrows,
   extensible delimiters, and Unicode Math Italic/Bold symbols, and attaches a
   valid ISO/IEC 14496-22 section 6.3.6 MATH binary table via OpenType.withRawTable. *)
structure FontBuiltin =
struct
  structure G = Geom2d

  type pt = real * real

  (* Emit a closed polygon contour from vertices (CW for TrueType outer loops). *)
  fun polyContour (pts : pt list) : G.segment list =
    case pts of
      [] => []
    | [_] => []
    | p0 :: _ =>
        let
          fun go [] = []
            | go [(x, y)] = [G.SegLine (G.pt (x, y), G.pt p0)]
            | go ((x0, y0) :: (rest as ((x1, y1) :: _))) =
                G.SegLine (G.pt (x0, y0), G.pt (x1, y1)) :: go rest
        in go pts end

  (* TrueType outer loop = CW; hole = CCW. *)
  fun rectCW (x0 : real, y0 : real, x1 : real, y1 : real) : G.segment list =
    polyContour [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]

  fun rectCCW (x0 : real, y0 : real, x1 : real, y1 : real) : G.segment list =
    polyContour [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]

  (* Stroke a line segment (x0,y0)->(x1,y1) with width w into a closed CW quad. *)
  fun strokeSeg (w : real) ((x0, y0) : pt, (x1, y1) : pt) : G.segment list =
    let
      val dx = x1 - x0
      val dy = y1 - y0
      val len = Math.sqrt (dx * dx + dy * dy)
      val hw = w * 0.5
    in
      if len < 1.0e~6 then
        rectCW (x0 - hw, y0 - hw, x0 + hw, y0 + hw)
      else
        let
          val nx = ~dy / len * hw
          val ny = dx / len * hw
          val ex = dx / len * (hw * 0.35)
          val ey = dy / len * (hw * 0.35)
          val ax = x0 - ex
          val ay = y0 - ey
          val bx = x1 + ex
          val by = y1 + ey
        in
          (* CW orientation: (ax+nx,ay+ny) -> (bx+nx,by+ny) -> (bx-nx,by-ny) -> (ax-nx,ay-ny) *)
          polyContour [(ax + nx, ay + ny), (bx + nx, by + ny),
                       (bx - nx, by - ny), (ax - nx, ay - ny)]
        end
    end

  fun strokePath (w : real) (pts : pt list) : G.segment list list =
    case pts of
      [] => []
    | [_] => []
    | p0 :: (rest as (p1 :: _)) =>
        strokeSeg w (p0, p1) :: strokePath w rest

  fun strokeList (w : real) (segs : (pt * pt) list) : G.segment list list =
    List.map (strokeSeg w) segs

  (* Generate a regular N-gon ring centered at (cx, cy) with radii (rx, ry),
     outer CW and inner hole CCW for clean bowls (O, 0, o, c, etc.). *)
  fun ellipsePts (cx : real, cy : real, rx : real, ry : real,
                  n : int, a0 : real, a1 : real) : pt list =
    List.tabulate (n + 1, fn i =>
      let val a = a0 + (a1 - a0) * Real.fromInt i / Real.fromInt n
      in (cx + rx * Math.cos a, cy + ry * Math.sin a) end)

  fun ringContours (cx : real, cy : real, rx : real, ry : real, w : real)
      : G.segment list list =
    let
      val n = 16
      val twoPi = 2.0 * Math.pi
      val outer =
        List.tabulate (n, fn i =>
          let val a = ~(twoPi * Real.fromInt i / Real.fromInt n)
          in (cx + rx * Math.cos a, cy + ry * Math.sin a) end)
      val irx = Real.max (10.0, rx - w)
      val iry = Real.max (10.0, ry - w)
      val inner =
        List.tabulate (n, fn i =>
          let val a = twoPi * Real.fromInt i / Real.fromInt n
          in (cx + irx * Math.cos a, cy + iry * Math.sin a) end)
    in
      [polyContour outer, polyContour inner]
    end

  fun arcStroke (w : real, cx : real, cy : real, rx : real, ry : real,
                 deg0 : real, deg1 : real, steps : int) : G.segment list list =
    let
      val rad = Math.pi / 180.0
      val pts = ellipsePts (cx, cy, rx, ry, steps, deg0 * rad, deg1 * rad)
    in
      strokePath w pts
    end

  fun dotContour (cx : real, cy : real, r : real) : G.segment list =
    let
      val n = 8
      val twoPi = 2.0 * Math.pi
      val pts =
        List.tabulate (n, fn i =>
          let val a = ~(twoPi * Real.fromInt i / Real.fromInt n)
          in (cx + r * Math.cos a, cy + r * Math.sin a) end)
    in polyContour pts end

  (* Transform contours by an affine matrix (used for italic slant, accents, variants). *)
  fun xformContours (m : G.matrix) (cs : G.segment list list) : G.segment list list =
    List.map (List.map (fn seg => G.transformSegment (m, seg))) cs

  fun slantContours (deg : real) (cs : G.segment list list) : G.segment list list =
    xformContours (G.skewXDeg deg) cs

  fun shiftContours (dx : real, dy : real) (cs : G.segment list list) : G.segment list list =
    xformContours (G.translate (dx, dy)) cs

  fun scaleContours (sx : real, sy : real) (cs : G.segment list list) : G.segment list list =
    xformContours (G.scale (sx, sy)) cs

  (* ---- Geometric glyph design library on 1000 UPM grid ----
     capHeight = 700, xHeight = 520, descender = ~180, baseline = 0 *)
  val sw : real = 74.0

  fun mkGlyph (name : string, cps : int list, adv : int, cs : G.segment list list)
      : OpenTypeOutline.glyph_spec =
    let
      fun segMinX (G.SegLine (p0, p1)) = Real.min (#x p0, #x p1)
        | segMinX (G.SegQuad (p0, p1, p2)) = Real.min (#x p0, Real.min (#x p1, #x p2))
        | segMinX (G.SegCubic (p0, p1, p2, p3)) =
            Real.min (Real.min (#x p0, #x p1), Real.min (#x p2, #x p3))
        | segMinX (G.SegArc a) = Real.min (#x (#from a), #x (#to a))
      val lsb =
        case cs of
          [] => 0
        | _ =>
            let
              val mx =
                List.foldl (fn (c, acc) =>
                  List.foldl (fn (s, a) => Real.min (a, segMinX s)) acc c)
                  1.0e9 cs
            in
              if mx > 1.0e8 then 0 else Real.round mx
            end
    in
      {name = name, codepoints = cps, advanceWidth = adv, lsb = lsb, contours = cs}
    end

  (* Uppercase A..Z contours + advance *)
  fun upperSpec (c : char) : int * G.segment list list =
    let val st = strokeList sw
        val sp = strokePath sw
    in
      case c of
        #"A" => (640, st [((70.0, 0.0), (320.0, 700.0)), ((320.0, 700.0), (570.0, 0.0)),
                          ((160.0, 230.0), (480.0, 230.0))])
      | #"B" => (620, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (370.0, 700.0)),
                          ((100.0, 360.0), (380.0, 360.0)), ((100.0, 0.0), (390.0, 0.0))]
                      @ arcStroke (sw, 370.0, 530.0, 150.0, 170.0, ~90.0, 90.0, 8)
                      @ arcStroke (sw, 390.0, 180.0, 160.0, 180.0, ~90.0, 90.0, 8))
      | #"C" => (620, arcStroke (sw, 350.0, 350.0, 240.0, 330.0, 45.0, 315.0, 14))
      | #"D" => (640, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (310.0, 700.0)),
                          ((100.0, 0.0), (310.0, 0.0))]
                      @ arcStroke (sw, 310.0, 350.0, 250.0, 350.0, ~90.0, 90.0, 10))
      | #"E" => (560, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (480.0, 700.0)),
                          ((100.0, 360.0), (440.0, 360.0)), ((100.0, 0.0), (490.0, 0.0))])
      | #"F" => (540, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (470.0, 700.0)),
                          ((100.0, 360.0), (430.0, 360.0))])
      | #"G" => (660, arcStroke (sw, 360.0, 350.0, 250.0, 330.0, 45.0, 360.0, 14)
                      @ st [((360.0, 340.0), (610.0, 340.0)), ((610.0, 340.0), (610.0, 0.0))])
      | #"H" => (660, st [((100.0, 0.0), (100.0, 700.0)), ((560.0, 0.0), (560.0, 700.0)),
                          ((100.0, 360.0), (560.0, 360.0))])
      | #"I" => (320, st [((160.0, 0.0), (160.0, 700.0)), ((70.0, 700.0), (250.0, 700.0)),
                          ((70.0, 0.0), (250.0, 0.0))])
      | #"J" => (500, st [((360.0, 700.0), (360.0, 180.0))]
                      @ arcStroke (sw, 220.0, 180.0, 140.0, 170.0, 180.0, 360.0, 8))
      | #"K" => (620, st [((100.0, 0.0), (100.0, 700.0)), ((530.0, 700.0), (120.0, 340.0)),
                          ((220.0, 420.0), (550.0, 0.0))])
      | #"L" => (540, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 0.0), (470.0, 0.0))])
      | #"M" => (760, sp [(100.0, 0.0), (100.0, 700.0), (380.0, 160.0),
                          (660.0, 700.0), (660.0, 0.0)])
      | #"N" => (660, sp [(100.0, 0.0), (100.0, 700.0), (560.0, 0.0), (560.0, 700.0)])
      | #"O" => (680, ringContours (340.0, 350.0, 260.0, 355.0, sw))
      | #"P" => (600, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (350.0, 700.0)),
                          ((100.0, 350.0), (350.0, 350.0))]
                      @ arcStroke (sw, 350.0, 525.0, 170.0, 175.0, ~90.0, 90.0, 8))
      | #"Q" => (680, ringContours (340.0, 350.0, 260.0, 355.0, sw)
                      @ st [((410.0, 170.0), (620.0, ~50.0))])
      | #"R" => (620, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (350.0, 700.0)),
                          ((100.0, 350.0), (350.0, 350.0)), ((340.0, 350.0), (550.0, 0.0))]
                      @ arcStroke (sw, 350.0, 525.0, 170.0, 175.0, ~90.0, 90.0, 8))
      | #"S" => (580, arcStroke (sw, 290.0, 525.0, 190.0, 165.0, 25.0, 270.0, 10)
                      @ arcStroke (sw, 290.0, 185.0, 200.0, 175.0, ~155.0, 90.0, 10))
      | #"T" => (580, st [((290.0, 0.0), (290.0, 700.0)), ((50.0, 700.0), (530.0, 700.0))])
      | #"U" => (660, st [((100.0, 700.0), (100.0, 240.0)), ((560.0, 700.0), (560.0, 240.0))]
                      @ arcStroke (sw, 330.0, 240.0, 230.0, 230.0, 180.0, 360.0, 10))
      | #"V" => (620, sp [(70.0, 700.0), (310.0, 0.0), (550.0, 700.0)])
      | #"W" => (840, sp [(60.0, 700.0), (230.0, 0.0), (420.0, 560.0),
                          (610.0, 0.0), (780.0, 700.0)])
      | #"X" => (600, st [((80.0, 0.0), (520.0, 700.0)), ((80.0, 700.0), (520.0, 0.0))])
      | #"Y" => (600, st [((70.0, 700.0), (300.0, 340.0)), ((530.0, 700.0), (300.0, 340.0)),
                          ((300.0, 340.0), (300.0, 0.0))])
      | #"Z" => (580, sp [(80.0, 700.0), (500.0, 700.0), (80.0, 0.0), (500.0, 0.0)])
      | _ => (500, [])
    end

  (* Lowercase a..z contours + advance *)
  fun lowerSpec (c : char) : int * G.segment list list =
    let val st = strokeList sw
        val sp = strokePath sw
    in
      case c of
        #"a" => (540, arcStroke (sw, 260.0, 400.0, 165.0, 115.0, 0.0, 150.0, 8)
                      @ st [((425.0, 400.0), (425.0, 0.0))]
                      @ ringContours (260.0, 145.0, 165.0, 145.0, sw))
      | #"b" => (560, st [((100.0, 0.0), (100.0, 730.0))]
                      @ ringContours (290.0, 260.0, 190.0, 255.0, sw))
      | #"c" => (500, arcStroke (sw, 280.0, 260.0, 190.0, 240.0, 40.0, 320.0, 12))
      | #"d" => (560, st [((460.0, 0.0), (460.0, 730.0))]
                      @ ringContours (270.0, 260.0, 190.0, 255.0, sw))
      | #"e" => (540, arcStroke (sw, 275.0, 260.0, 195.0, 240.0, 0.0, 325.0, 14)
                      @ st [((80.0, 265.0), (470.0, 265.0))])
      | #"f" => (340, st [((155.0, 0.0), (155.0, 580.0)), ((50.0, 500.0), (300.0, 500.0))]
                      @ arcStroke (sw, 255.0, 580.0, 100.0, 140.0, 60.0, 180.0, 6))
      | #"g" => (560, ringContours (270.0, 260.0, 190.0, 250.0, sw)
                      @ st [((460.0, 510.0), (460.0, ~60.0))]
                      @ arcStroke (sw, 270.0, ~60.0, 190.0, 130.0, 210.0, 360.0, 8))
      | #"h" => (560, st [((100.0, 0.0), (100.0, 730.0)), ((460.0, 0.0), (460.0, 340.0))]
                      @ arcStroke (sw, 280.0, 340.0, 180.0, 170.0, 0.0, 180.0, 8))
      | #"i" => (260, st [((130.0, 0.0), (130.0, 510.0))] @ [dotContour (130.0, 650.0, 48.0)])
      | #"j" => (280, st [((170.0, 510.0), (170.0, ~70.0))]
                      @ arcStroke (sw, 80.0, ~70.0, 90.0, 110.0, 210.0, 360.0, 6)
                      @ [dotContour (170.0, 650.0, 48.0)])
      | #"k" => (520, st [((100.0, 0.0), (100.0, 730.0)), ((450.0, 510.0), (110.0, 230.0)),
                          ((210.0, 310.0), (470.0, 0.0))])
      | #"l" => (260, st [((130.0, 0.0), (130.0, 730.0))])
      | #"m" => (820, st [((100.0, 0.0), (100.0, 510.0)), ((410.0, 0.0), (410.0, 360.0)),
                          ((720.0, 0.0), (720.0, 360.0))]
                      @ arcStroke (sw, 255.0, 360.0, 155.0, 150.0, 0.0, 180.0, 8)
                      @ arcStroke (sw, 565.0, 360.0, 155.0, 150.0, 0.0, 180.0, 8))
      | #"n" => (560, st [((100.0, 0.0), (100.0, 510.0)), ((460.0, 0.0), (460.0, 340.0))]
                      @ arcStroke (sw, 280.0, 340.0, 180.0, 170.0, 0.0, 180.0, 8))
      | #"o" => (560, ringContours (280.0, 260.0, 200.0, 260.0, sw))
      | #"p" => (560, st [((100.0, ~180.0), (100.0, 510.0))]
                      @ ringContours (290.0, 260.0, 190.0, 255.0, sw))
      | #"q" => (560, st [((460.0, ~180.0), (460.0, 510.0))]
                      @ ringContours (270.0, 260.0, 190.0, 255.0, sw))
      | #"r" => (360, st [((100.0, 0.0), (100.0, 510.0))]
                      @ arcStroke (sw, 250.0, 350.0, 150.0, 160.0, 60.0, 180.0, 6))
      | #"s" => (480, arcStroke (sw, 240.0, 385.0, 150.0, 120.0, 20.0, 270.0, 8)
                      @ arcStroke (sw, 240.0, 135.0, 160.0, 125.0, ~160.0, 90.0, 8))
      | #"t" => (360, st [((160.0, 110.0), (160.0, 680.0)), ((50.0, 500.0), (300.0, 500.0))]
                      @ arcStroke (sw, 250.0, 110.0, 90.0, 100.0, 180.0, 300.0, 6))
      | #"u" => (560, st [((100.0, 510.0), (100.0, 170.0)), ((460.0, 510.0), (460.0, 0.0))]
                      @ arcStroke (sw, 280.0, 170.0, 180.0, 160.0, 180.0, 360.0, 8))
      | #"v" => (520, sp [(60.0, 510.0), (260.0, 0.0), (460.0, 510.0)])
      | #"w" => (740, sp [(60.0, 510.0), (200.0, 0.0), (370.0, 420.0),
                          (540.0, 0.0), (680.0, 510.0)])
      | #"x" => (520, st [((70.0, 0.0), (450.0, 510.0)), ((70.0, 510.0), (450.0, 0.0))])
      | #"y" => (520, st [((60.0, 510.0), (260.0, 10.0)), ((460.0, 510.0), (140.0, ~180.0))])
      | #"z" => (480, sp [(70.0, 510.0), (410.0, 510.0), (70.0, 0.0), (410.0, 0.0)])
      | _ => (500, [])
    end

  (* Tabular digits 0..9 (uniform 560 advance) *)
  fun digitSpec (c : char) : int * G.segment list list =
    let val st = strokeList sw
        val sp = strokePath sw
    in
      case c of
        #"0" => (560, ringContours (280.0, 350.0, 200.0, 345.0, sw))
      | #"1" => (560, st [((290.0, 0.0), (290.0, 690.0)), ((140.0, 560.0), (290.0, 690.0)),
                          ((140.0, 0.0), (440.0, 0.0))])
      | #"2" => (560, arcStroke (sw, 280.0, 515.0, 180.0, 175.0, ~25.0, 170.0, 10)
                      @ sp [(445.0, 440.0), (90.0, 0.0), (470.0, 0.0)])
      | #"3" => (560, arcStroke (sw, 270.0, 520.0, 180.0, 165.0, ~90.0, 150.0, 10)
                      @ arcStroke (sw, 270.0, 180.0, 190.0, 175.0, ~150.0, 90.0, 10))
      | #"4" => (560, st [((380.0, 0.0), (380.0, 690.0)), ((380.0, 690.0), (80.0, 220.0)),
                          ((80.0, 220.0), (490.0, 220.0))])
      | #"5" => (560, sp [(440.0, 690.0), (130.0, 690.0), (110.0, 390.0)]
                      @ arcStroke (sw, 270.0, 205.0, 195.0, 195.0, ~150.0, 130.0, 10))
      | #"6" => (560, ringContours (280.0, 210.0, 195.0, 205.0, sw)
                      @ arcStroke (sw, 310.0, 410.0, 220.0, 280.0, 50.0, 200.0, 10))
      | #"7" => (560, sp [(80.0, 690.0), (470.0, 690.0), (210.0, 0.0)])
      | #"8" => (560, ringContours (280.0, 525.0, 165.0, 165.0, sw)
                      @ ringContours (280.0, 180.0, 195.0, 180.0, sw))
      | #"9" => (560, ringContours (280.0, 480.0, 195.0, 205.0, sw)
                      @ arcStroke (sw, 250.0, 280.0, 220.0, 280.0, ~130.0, 20.0, 10))
      | _ => (560, [])
    end

  fun buildAccentMark (kind : string, cx : real, topY : real) : G.segment list list =
    let val st = strokeList (sw * 0.78)
        val sp = strokePath (sw * 0.78)
    in
      case kind of
        "acute" => st [((cx - 40.0, topY + 60.0), (cx + 80.0, topY + 180.0))]
      | "grave" => st [((cx + 40.0, topY + 60.0), (cx - 80.0, topY + 180.0))]
      | "hat"   => sp [(cx - 120.0, topY + 50.0), (cx, topY + 170.0), (cx + 120.0, topY + 50.0)]
      | "tilde" => sp [(cx - 130.0, topY + 80.0), (cx - 45.0, topY + 140.0),
                       (cx + 45.0, topY + 70.0), (cx + 130.0, topY + 130.0)]
      | "ddot"  => [dotContour (cx - 75.0, topY + 110.0, 42.0),
                    dotContour (cx + 75.0, topY + 110.0, 42.0)]
      | "dot"   => [dotContour (cx, topY + 110.0, 44.0)]
      | "ring"  => ringContours (cx, topY + 120.0, 75.0, 75.0, 38.0)
      | "bar"   => st [((cx - 140.0, topY + 100.0), (cx + 140.0, topY + 100.0))]
      | "vec"   => st [((cx - 130.0, topY + 110.0), (cx + 130.0, topY + 110.0)),
                       ((cx + 60.0, topY + 165.0), (cx + 135.0, topY + 110.0)),
                       ((cx + 60.0, topY + 55.0), (cx + 135.0, topY + 110.0))]
      | "cedilla" => sp [(cx, ~10.0), (cx - 20.0, ~90.0), (cx + 55.0, ~130.0), (cx - 35.0, ~170.0)]
      | _ => []
    end

  fun buildAllGlyphs () : OpenTypeOutline.glyph_spec list =
    let
      val st = strokeList sw
      val sp = strokePath sw
      val thinSt = strokeList (sw * 0.82)
      val thinSp = strokePath (sw * 0.82)

      (* Printable ASCII punctuation & symbols *)
      val asciiPunct : OpenTypeOutline.glyph_spec list = [
        mkGlyph ("space", [0x20, 0x00A0], 280, []),
        mkGlyph ("exclam", [0x21], 280, st [((140.0, 190.0), (140.0, 700.0))] @ [dotContour (140.0, 50.0, 48.0)]),
        mkGlyph ("quotedbl", [0x22], 380, st [((120.0, 480.0), (120.0, 700.0)), ((260.0, 480.0), (260.0, 700.0))]),
        mkGlyph ("numbersign", [0x23], 580, st [((180.0, 0.0), (240.0, 700.0)), ((360.0, 0.0), (420.0, 700.0)),
                                                ((60.0, 230.0), (500.0, 230.0)), ((80.0, 470.0), (520.0, 470.0))]),
        mkGlyph ("dollar", [0x24], 560, arcStroke (sw, 280.0, 505.0, 175.0, 145.0, 25.0, 270.0, 8)
                                      @ arcStroke (sw, 280.0, 195.0, 185.0, 155.0, ~155.0, 90.0, 8)
                                      @ st [((280.0, ~70.0), (280.0, 760.0))]),
        mkGlyph ("percent", [0x25], 760, st [((140.0, 0.0), (620.0, 700.0))]
                                       @ ringContours (180.0, 550.0, 110.0, 110.0, 55.0)
                                       @ ringContours (580.0, 150.0, 110.0, 110.0, 55.0)),
        mkGlyph ("ampersand", [0x26], 660, ringContours (270.0, 540.0, 120.0, 130.0, 62.0)
                                         @ ringContours (260.0, 190.0, 170.0, 175.0, 66.0)
                                         @ st [((240.0, 430.0), (580.0, 0.0))]),
        mkGlyph ("quotesingle", [0x27, 0x2019], 220, st [((110.0, 480.0), (110.0, 700.0))]),
        mkGlyph ("parenleft", [0x28], 340, arcStroke (sw * 0.9, 320.0, 270.0, 220.0, 460.0, 125.0, 235.0, 12)),
        mkGlyph ("parenright", [0x29], 340, arcStroke (sw * 0.9, 20.0, 270.0, 220.0, 460.0, ~55.0, 55.0, 12)),
        mkGlyph ("asterisk", [0x2A], 460, st [((230.0, 320.0), (230.0, 680.0)),
                                              ((80.0, 410.0), (380.0, 590.0)),
                                              ((80.0, 590.0), (380.0, 410.0))]),
        mkGlyph ("plus", [0x2B], 580, st [((80.0, 250.0), (500.0, 250.0)), ((290.0, 40.0), (290.0, 460.0))]),
        mkGlyph ("comma", [0x2C], 280, [dotContour (140.0, 50.0, 48.0)] @ st [((150.0, 50.0), (95.0, ~120.0))]),
        mkGlyph ("hyphen", [0x2D], 360, st [((60.0, 260.0), (300.0, 260.0))]),
        mkGlyph ("period", [0x2E], 260, [dotContour (130.0, 50.0, 48.0)]),
        mkGlyph ("slash", [0x2F], 420, st [((70.0, ~80.0), (350.0, 740.0))]),
        mkGlyph ("colon", [0x3A], 280, [dotContour (140.0, 50.0, 48.0), dotContour (140.0, 420.0, 48.0)]),
        mkGlyph ("semicolon", [0x3B], 280, [dotContour (140.0, 50.0, 48.0), dotContour (140.0, 420.0, 48.0)]
                                         @ st [((150.0, 50.0), (95.0, ~120.0))]),
        mkGlyph ("less", [0x3C], 580, sp [(480.0, 470.0), (90.0, 250.0), (480.0, 30.0)]),
        mkGlyph ("equal", [0x3D], 580, st [((80.0, 340.0), (500.0, 340.0)), ((80.0, 160.0), (500.0, 160.0))]),
        mkGlyph ("greater", [0x3E], 580, sp [(100.0, 470.0), (490.0, 250.0), (100.0, 30.0)]),
        mkGlyph ("question", [0x3F], 520, arcStroke (sw, 260.0, 530.0, 170.0, 165.0, ~60.0, 170.0, 10)
                                        @ st [((260.0, 370.0), (260.0, 190.0))]
                                        @ [dotContour (260.0, 50.0, 48.0)]),
        mkGlyph ("at", [0x40], 780, ringContours (390.0, 350.0, 150.0, 160.0, 55.0)
                                  @ arcStroke (58.0, 390.0, 350.0, 300.0, 310.0, ~30.0, 300.0, 16)),
        mkGlyph ("bracketleft", [0x5B], 320, sp [(260.0, 720.0), (100.0, 720.0), (100.0, ~160.0), (260.0, ~160.0)]),
        mkGlyph ("backslash", [0x5C], 420, st [((70.0, 740.0), (350.0, ~80.0))]),
        mkGlyph ("bracketright", [0x5D], 320, sp [(60.0, 720.0), (220.0, 720.0), (220.0, ~160.0), (60.0, ~160.0)]),
        mkGlyph ("asciicircum", [0x5E, 0x02C6, 0x0302], 500, sp [(90.0, 480.0), (250.0, 700.0), (410.0, 480.0)]),
        mkGlyph ("underscore", [0x5F], 520, st [((30.0, ~110.0), (490.0, ~110.0))]),
        mkGlyph ("grave", [0x60, 0x2018], 280, st [((90.0, 700.0), (200.0, 520.0))]),
        mkGlyph ("braceleft", [0x7B], 360, sp [(290.0, 720.0), (180.0, 680.0), (180.0, 340.0),
                                               (80.0, 280.0), (180.0, 220.0), (180.0, ~120.0), (290.0, ~160.0)]),
        mkGlyph ("bar", [0x7C], 280, st [((140.0, ~160.0), (140.0, 720.0))]),
        mkGlyph ("braceright", [0x7D], 360, sp [(70.0, 720.0), (180.0, 680.0), (180.0, 340.0),
                                                (280.0, 280.0), (180.0, 220.0), (180.0, ~120.0), (70.0, ~160.0)]),
        mkGlyph ("asciitilde", [0x7E, 0x02DC, 0x0303, 0x223C], 580,
                 sp [(80.0, 250.0), (190.0, 350.0), (390.0, 170.0), (500.0, 270.0)])
      ]

      val digits =
        List.tabulate (10, fn d =>
          let
            val ch = Char.chr (48 + d)
            val (adv, cs) = digitSpec ch
            val names = ["zero","one","two","three","four","five","six","seven","eight","nine"]
          in mkGlyph (List.nth (names, d), [48 + d], adv, cs) end)

      val uppers =
        List.tabulate (26, fn i =>
          let
            val ch = Char.chr (65 + i)
            val (adv, cs) = upperSpec ch
          in mkGlyph (String.str ch, [65 + i], adv, cs) end)

      val lowers =
        List.tabulate (26, fn i =>
          let
            val ch = Char.chr (97 + i)
            val (adv, cs) = lowerSpec ch
          in mkGlyph (String.str ch, [97 + i], adv, cs) end)

      (* Dotless i and j (for math accents / dtls) *)
      val dotlessIJ = [
        mkGlyph ("dotlessi", [0x0131], 260, st [((130.0, 0.0), (130.0, 510.0))]),
        mkGlyph ("dotlessj", [0x0237], 280, st [((170.0, 510.0), (170.0, ~70.0))]
                                          @ arcStroke (sw, 80.0, ~70.0, 90.0, 110.0, 210.0, 360.0, 6))
      ]

      (* Key Latin-1 accented letters and typography *)
      fun accentedUpper (name, cp, baseCh, accKind) =
        let val (adv, cs) = upperSpec baseCh
        in mkGlyph (name, [cp], adv, cs @ buildAccentMark (accKind, Real.fromInt adv * 0.5, 700.0)) end

      fun accentedLower (name, cp, baseCh, accKind) =
        let
          val (adv, cs) =
            if baseCh = #"i" then (260, st [((130.0, 0.0), (130.0, 510.0))])
            else lowerSpec baseCh
        in mkGlyph (name, [cp], adv, cs @ buildAccentMark (accKind, Real.fromInt adv * 0.5, 510.0)) end

      val latin1Accents = [
        accentedUpper ("Agrave", 0x00C0, #"A", "grave"),
        accentedUpper ("Aacute", 0x00C1, #"A", "acute"),
        accentedUpper ("Acircumflex", 0x00C2, #"A", "hat"),
        accentedUpper ("Atilde", 0x00C3, #"A", "tilde"),
        accentedUpper ("Adieresis", 0x00C4, #"A", "ddot"),
        accentedUpper ("Aring", 0x00C5, #"A", "ring"),
        accentedUpper ("Ccedilla", 0x00C7, #"C", "cedilla"),
        accentedUpper ("Egrave", 0x00C8, #"E", "grave"),
        accentedUpper ("Eacute", 0x00C9, #"E", "acute"),
        accentedUpper ("Ecircumflex", 0x00CA, #"E", "hat"),
        accentedUpper ("Edieresis", 0x00CB, #"E", "ddot"),
        accentedUpper ("Iacute", 0x00CD, #"I", "acute"),
        accentedUpper ("Ntilde", 0x00D1, #"N", "tilde"),
        accentedUpper ("Oacute", 0x00D3, #"O", "acute"),
        accentedUpper ("Odieresis", 0x00D6, #"O", "ddot"),
        accentedUpper ("Uacute", 0x00DA, #"U", "acute"),
        accentedUpper ("Udieresis", 0x00DC, #"U", "ddot"),
        accentedLower ("agrave", 0x00E0, #"a", "grave"),
        accentedLower ("aacute", 0x00E1, #"a", "acute"),
        accentedLower ("acircumflex", 0x00E2, #"a", "hat"),
        accentedLower ("atilde", 0x00E3, #"a", "tilde"),
        accentedLower ("adieresis", 0x00E4, #"a", "ddot"),
        accentedLower ("aring", 0x00E5, #"a", "ring"),
        accentedLower ("ccedilla", 0x00E7, #"c", "cedilla"),
        accentedLower ("egrave", 0x00E8, #"e", "grave"),
        accentedLower ("eacute", 0x00E9, #"e", "acute"),
        accentedLower ("ecircumflex", 0x00EA, #"e", "hat"),
        accentedLower ("edieresis", 0x00EB, #"e", "ddot"),
        accentedLower ("iacute", 0x00ED, #"i", "acute"),
        accentedLower ("ntilde", 0x00F1, #"n", "tilde"),
        accentedLower ("oacute", 0x00F3, #"o", "acute"),
        accentedLower ("odieresis", 0x00F6, #"o", "ddot"),
        accentedLower ("uacute", 0x00FA, #"u", "acute"),
        accentedLower ("udieresis", 0x00FC, #"u", "ddot"),
        mkGlyph ("germandbls", [0x00DF], 580,
                 st [((110.0, 0.0), (110.0, 560.0))]
                 @ arcStroke (sw, 260.0, 560.0, 150.0, 145.0, ~45.0, 180.0, 8)
                 @ arcStroke (sw, 310.0, 190.0, 175.0, 190.0, ~130.0, 100.0, 8)),
        mkGlyph ("degree", [0x00B0], 380, ringContours (190.0, 580.0, 110.0, 110.0, 52.0)),
        mkGlyph ("macron", [0x00AF, 0x0304], 500, st [((70.0, 620.0), (430.0, 620.0))]),
        mkGlyph ("dieresis", [0x00A8, 0x0308], 420, [dotContour (130.0, 620.0, 44.0), dotContour (290.0, 620.0, 44.0)]),
        mkGlyph ("dotaccent", [0x02D9, 0x0307], 320, [dotContour (160.0, 620.0, 46.0)]),
        mkGlyph ("vecaccent", [0x20D7], 500, buildAccentMark ("vec", 250.0, 530.0)),
        mkGlyph ("endash", [0x2013], 520, st [((40.0, 260.0), (480.0, 260.0))]),
        mkGlyph ("emdash", [0x2014], 880, st [((40.0, 260.0), (840.0, 260.0))]),
        mkGlyph ("ellipsis", [0x2026], 720, [dotContour (120.0, 50.0, 46.0), dotContour (360.0, 50.0, 46.0), dotContour (600.0, 50.0, 46.0)]),
        mkGlyph ("prime", [0x2032], 260, st [((90.0, 430.0), (190.0, 720.0))])
      ]

      (* Math operators, relations, arrows, symbols *)
      val mathSymbols = [
        mkGlyph ("minus", [0x2212], 580, st [((80.0, 250.0), (500.0, 250.0))]),
        mkGlyph ("plusminus", [0x00B1], 580, st [((80.0, 320.0), (500.0, 320.0)), ((290.0, 120.0), (290.0, 520.0)),
                                                 ((80.0, 40.0), (500.0, 40.0))]),
        mkGlyph ("minusplus", [0x2213], 580, st [((80.0, 500.0), (500.0, 500.0)), ((80.0, 220.0), (500.0, 220.0)),
                                                 ((290.0, 20.0), (290.0, 420.0))]),
        mkGlyph ("multiply", [0x00D7], 580, st [((110.0, 70.0), (470.0, 430.0)), ((110.0, 430.0), (470.0, 70.0))]),
        mkGlyph ("divide", [0x00F7], 580, st [((80.0, 250.0), (500.0, 250.0))]
                                        @ [dotContour (290.0, 430.0, 52.0), dotContour (290.0, 70.0, 52.0)]),
        mkGlyph ("lessequal", [0x2264], 580, sp [(480.0, 530.0), (90.0, 340.0), (480.0, 150.0)]
                                           @ st [((90.0, 30.0), (480.0, 30.0))]),
        mkGlyph ("greaterequal", [0x2265], 580, sp [(100.0, 530.0), (490.0, 340.0), (100.0, 150.0)]
                                              @ st [((100.0, 30.0), (490.0, 30.0))]),
        mkGlyph ("notequal", [0x2260], 580, st [((80.0, 340.0), (500.0, 340.0)), ((80.0, 160.0), (500.0, 160.0)),
                                                ((160.0, 0.0), (420.0, 520.0))]),
        mkGlyph ("approxequal", [0x2248], 580,
                 sp [(80.0, 330.0), (190.0, 420.0), (390.0, 270.0), (500.0, 360.0)]
                 @ sp [(80.0, 150.0), (190.0, 240.0), (390.0, 90.0), (500.0, 180.0)]),
        mkGlyph ("equivalence", [0x2261], 580, st [((80.0, 420.0), (500.0, 420.0)),
                                                   ((80.0, 250.0), (500.0, 250.0)),
                                                   ((80.0, 80.0), (500.0, 80.0))]),
        mkGlyph ("proportional", [0x221D], 640, ringContours (230.0, 260.0, 140.0, 150.0, 62.0)
                                              @ sp [(350.0, 260.0), (560.0, 410.0)]
                                              @ sp [(350.0, 260.0), (560.0, 110.0)]),
        mkGlyph ("infinity", [0x221E], 780, ringContours (220.0, 260.0, 155.0, 155.0, 64.0)
                                          @ ringContours (560.0, 260.0, 155.0, 155.0, 64.0)),
        mkGlyph ("partialdiff", [0x2202], 560, ringContours (265.0, 215.0, 185.0, 210.0, 66.0)
                                             @ arcStroke (66.0, 285.0, 420.0, 175.0, 260.0, ~10.0, 140.0, 10)),
        mkGlyph ("nabla", [0x2207], 680, sp [(70.0, 670.0), (610.0, 670.0), (340.0, 0.0), (70.0, 670.0)]),
        mkGlyph ("forall", [0x2200], 640, st [((70.0, 700.0), (320.0, 0.0)), ((320.0, 0.0), (570.0, 700.0)),
                                              ((160.0, 450.0), (480.0, 450.0))]),
        mkGlyph ("exists", [0x2203], 560, st [((460.0, 0.0), (460.0, 700.0)), ((80.0, 700.0), (460.0, 700.0)),
                                              ((120.0, 350.0), (460.0, 350.0)), ((80.0, 0.0), (460.0, 0.0))]),
        mkGlyph ("emptyset", [0x2205], 600, ringContours (300.0, 330.0, 210.0, 250.0, 64.0)
                                          @ st [((110.0, 0.0), (490.0, 660.0))]),
        mkGlyph ("element", [0x2208], 580, arcStroke (sw, 340.0, 260.0, 220.0, 230.0, 90.0, 270.0, 10)
                                         @ st [((340.0, 490.0), (490.0, 490.0)),
                                               ((120.0, 260.0), (490.0, 260.0)),
                                               ((340.0, 30.0), (490.0, 30.0))]),
        mkGlyph ("notelement", [0x2209], 580, arcStroke (sw, 340.0, 260.0, 220.0, 230.0, 90.0, 270.0, 10)
                                            @ st [((340.0, 490.0), (490.0, 490.0)),
                                                  ((120.0, 260.0), (490.0, 260.0)),
                                                  ((340.0, 30.0), (490.0, 30.0)),
                                                  ((160.0, ~20.0), (420.0, 540.0))]),
        mkGlyph ("subset", [0x2282], 580, arcStroke (sw, 330.0, 260.0, 210.0, 210.0, 90.0, 270.0, 10)
                                        @ st [((330.0, 470.0), (490.0, 470.0)), ((330.0, 50.0), (490.0, 50.0))]),
        mkGlyph ("supset", [0x2283], 580, arcStroke (sw, 250.0, 260.0, 210.0, 210.0, ~90.0, 90.0, 10)
                                        @ st [((90.0, 470.0), (250.0, 470.0)), ((90.0, 50.0), (250.0, 50.0))]),
        mkGlyph ("subseteq", [0x2286], 580, arcStroke (sw, 330.0, 310.0, 200.0, 180.0, 90.0, 270.0, 10)
                                          @ st [((330.0, 490.0), (490.0, 490.0)), ((330.0, 130.0), (490.0, 130.0)),
                                                ((120.0, 20.0), (490.0, 20.0))]),
        mkGlyph ("supseteq", [0x2287], 580, arcStroke (sw, 250.0, 310.0, 200.0, 180.0, ~90.0, 90.0, 10)
                                          @ st [((90.0, 490.0), (250.0, 490.0)), ((90.0, 130.0), (250.0, 130.0)),
                                                ((90.0, 20.0), (460.0, 20.0))]),
        mkGlyph ("union", [0x222A, 0x22C3], 600, st [((110.0, 530.0), (110.0, 210.0)), ((490.0, 530.0), (490.0, 210.0))]
                                               @ arcStroke (sw, 300.0, 210.0, 190.0, 190.0, 180.0, 360.0, 10)),
        mkGlyph ("intersection", [0x2229, 0x22C2], 600, st [((110.0, 20.0), (110.0, 340.0)), ((490.0, 20.0), (490.0, 340.0))]
                                                      @ arcStroke (sw, 300.0, 340.0, 190.0, 190.0, 0.0, 180.0, 10)),
        mkGlyph ("cdot", [0x22C5, 0x00B7], 300, [dotContour (150.0, 250.0, 52.0)]),
        mkGlyph ("circ", [0x2218], 440, ringContours (220.0, 260.0, 135.0, 135.0, 56.0)),
        mkGlyph ("oplus", [0x2295], 640, ringContours (320.0, 260.0, 240.0, 240.0, 56.0)
                                       @ thinSt [((100.0, 260.0), (540.0, 260.0)), ((320.0, 40.0), (320.0, 480.0))]),
        mkGlyph ("otimes", [0x2297], 640, ringContours (320.0, 260.0, 240.0, 240.0, 56.0)
                                        @ thinSt [((160.0, 100.0), (480.0, 420.0)), ((160.0, 420.0), (480.0, 100.0))]),
        mkGlyph ("logicalnot", [0x00AC], 580, sp [(80.0, 320.0), (490.0, 320.0), (490.0, 120.0)]),
        mkGlyph ("logicaland", [0x2227], 580, sp [(90.0, 40.0), (290.0, 480.0), (490.0, 40.0)]),
        mkGlyph ("logicalor", [0x2228], 580, sp [(90.0, 480.0), (290.0, 40.0), (490.0, 480.0)]),
        mkGlyph ("arrowleft", [0x2190], 780, st [((110.0, 250.0), (700.0, 250.0))]
                                           @ sp [(260.0, 400.0), (90.0, 250.0), (260.0, 100.0)]),
        mkGlyph ("arrowright", [0x2192], 780, st [((80.0, 250.0), (670.0, 250.0))]
                                            @ sp [(520.0, 400.0), (690.0, 250.0), (520.0, 100.0)]),
        mkGlyph ("arrowboth", [0x2194], 840, st [((110.0, 250.0), (730.0, 250.0))]
                                           @ sp [(250.0, 390.0), (90.0, 250.0), (250.0, 110.0)]
                                           @ sp [(590.0, 390.0), (750.0, 250.0), (590.0, 110.0)]),
        mkGlyph ("arrowdblleft", [0x21D0], 820, thinSt [((180.0, 320.0), (740.0, 320.0)), ((180.0, 180.0), (740.0, 180.0))]
                                              @ thinSp [(300.0, 430.0), (90.0, 250.0), (300.0, 70.0)]),
        mkGlyph ("arrowdblright", [0x21D2], 820, thinSt [((80.0, 320.0), (640.0, 320.0)), ((80.0, 180.0), (640.0, 180.0))]
                                               @ thinSp [(520.0, 430.0), (730.0, 250.0), (520.0, 70.0)]),
        mkGlyph ("arrowdblboth", [0x21D4], 860, thinSt [((180.0, 320.0), (680.0, 320.0)), ((180.0, 180.0), (680.0, 180.0))]
                                              @ thinSp [(280.0, 420.0), (90.0, 250.0), (280.0, 80.0)]
                                              @ thinSp [(580.0, 420.0), (770.0, 250.0), (580.0, 80.0)]),
        mkGlyph ("mapsto", [0x21A6], 780, st [((90.0, 130.0), (90.0, 370.0)), ((90.0, 250.0), (670.0, 250.0))]
                                        @ sp [(520.0, 400.0), (690.0, 250.0), (520.0, 100.0)]),
        mkGlyph ("summation", [0x2211], 780, sp [(700.0, 760.0), (80.0, 760.0), (420.0, 280.0),
                                                 (80.0, ~200.0), (700.0, ~200.0)]),
        mkGlyph ("product", [0x220F], 780, st [((120.0, ~200.0), (120.0, 760.0)), ((660.0, ~200.0), (660.0, 760.0)),
                                               ((60.0, 760.0), (720.0, 760.0))]),
        mkGlyph ("integral", [0x222B], 460, st [((230.0, ~140.0), (230.0, 680.0))]
                                          @ arcStroke (sw, 310.0, 680.0, 80.0, 100.0, 30.0, 180.0, 6)
                                          @ arcStroke (sw, 150.0, ~140.0, 80.0, 100.0, 210.0, 360.0, 6)),
        mkGlyph ("dblintegral", [0x222C], 740,
                 st [((200.0, ~140.0), (200.0, 680.0)), ((500.0, ~140.0), (500.0, 680.0))]
                 @ arcStroke (sw, 280.0, 680.0, 80.0, 100.0, 30.0, 180.0, 6)
                 @ arcStroke (sw, 120.0, ~140.0, 80.0, 100.0, 210.0, 360.0, 6)
                 @ arcStroke (sw, 580.0, 680.0, 80.0, 100.0, 30.0, 180.0, 6)
                 @ arcStroke (sw, 420.0, ~140.0, 80.0, 100.0, 210.0, 360.0, 6)),
        mkGlyph ("contourintegral", [0x222E], 500,
                 st [((250.0, ~140.0), (250.0, 680.0))]
                 @ arcStroke (sw, 330.0, 680.0, 80.0, 100.0, 30.0, 180.0, 6)
                 @ arcStroke (sw, 170.0, ~140.0, 80.0, 100.0, 210.0, 360.0, 6)
                 @ ringContours (250.0, 270.0, 150.0, 150.0, 56.0)),
        mkGlyph ("radical", [0x221A], 620, sp [(60.0, 320.0), (140.0, 360.0), (270.0, ~40.0), (580.0, 760.0)]),
        mkGlyph ("langle", [0x27E8], 360, sp [(290.0, 720.0), (90.0, 280.0), (290.0, ~160.0)]),
        mkGlyph ("rangle", [0x27E9], 360, sp [(70.0, 720.0), (270.0, 280.0), (70.0, ~160.0)]),
        mkGlyph ("lfloor", [0x230A], 320, sp [(100.0, 720.0), (100.0, ~160.0), (260.0, ~160.0)]),
        mkGlyph ("rfloor", [0x230B], 320, sp [(220.0, 720.0), (220.0, ~160.0), (60.0, ~160.0)]),
        mkGlyph ("lceil", [0x2308], 320, sp [(260.0, 720.0), (100.0, 720.0), (100.0, ~160.0)]),
        mkGlyph ("rceil", [0x2309], 320, sp [(60.0, 720.0), (220.0, 720.0), (220.0, ~160.0)]),
        mkGlyph ("dblbar", [0x2016], 400, thinSt [((120.0, ~160.0), (120.0, 720.0)), ((280.0, ~160.0), (280.0, 720.0))])
      ]

      (* Greek uppercase U+0391..U+03A9 and lowercase U+03B1..U+03C9 *)
      val greekUpper = [
        mkGlyph ("Alpha", [0x0391], 640, #2 (upperSpec #"A")),
        mkGlyph ("Beta", [0x0392], 620, #2 (upperSpec #"B")),
        mkGlyph ("Gamma", [0x0393], 540, st [((100.0, 0.0), (100.0, 700.0)), ((100.0, 700.0), (480.0, 700.0))]),
        mkGlyph ("Delta", [0x0394], 660, sp [(70.0, 0.0), (330.0, 700.0), (590.0, 0.0), (70.0, 0.0)]),
        mkGlyph ("Epsilon", [0x0395], 560, #2 (upperSpec #"E")),
        mkGlyph ("Zeta", [0x0396], 580, #2 (upperSpec #"Z")),
        mkGlyph ("Eta", [0x0397], 660, #2 (upperSpec #"H")),
        mkGlyph ("Theta", [0x0398], 680, ringContours (340.0, 350.0, 260.0, 355.0, sw)
                                       @ st [((170.0, 350.0), (510.0, 350.0))]),
        mkGlyph ("Iota", [0x0399], 320, #2 (upperSpec #"I")),
        mkGlyph ("Kappa", [0x039A], 620, #2 (upperSpec #"K")),
        mkGlyph ("Lambda", [0x039B], 640, sp [(70.0, 0.0), (320.0, 700.0), (570.0, 0.0)]),
        mkGlyph ("Mu", [0x039C], 760, #2 (upperSpec #"M")),
        mkGlyph ("Nu", [0x039D], 660, #2 (upperSpec #"N")),
        mkGlyph ("Xi", [0x039E], 580, st [((80.0, 700.0), (500.0, 700.0)), ((130.0, 350.0), (450.0, 350.0)),
                                          ((80.0, 0.0), (500.0, 0.0))]),
        mkGlyph ("Omicron", [0x039F], 680, #2 (upperSpec #"O")),
        mkGlyph ("Pi", [0x03A0], 680, st [((110.0, 0.0), (110.0, 700.0)), ((570.0, 0.0), (570.0, 700.0)),
                                          ((60.0, 700.0), (620.0, 700.0))]),
        mkGlyph ("Rho", [0x03A1], 600, #2 (upperSpec #"P")),
        mkGlyph ("Sigma", [0x03A3], 600, sp [(520.0, 700.0), (80.0, 700.0), (330.0, 350.0), (80.0, 0.0), (520.0, 0.0)]),
        mkGlyph ("Tau", [0x03A4], 580, #2 (upperSpec #"T")),
        mkGlyph ("Upsilon", [0x03A5], 600, #2 (upperSpec #"Y")),
        mkGlyph ("Phi", [0x03A6], 700, ringContours (350.0, 350.0, 240.0, 210.0, 66.0)
                                     @ st [((350.0, 0.0), (350.0, 700.0))]),
        mkGlyph ("Chi", [0x03A7], 600, #2 (upperSpec #"X")),
        mkGlyph ("Psi", [0x03A8], 700, st [((350.0, 0.0), (350.0, 700.0)),
                                           ((110.0, 700.0), (110.0, 410.0)), ((590.0, 700.0), (590.0, 410.0))]
                                     @ arcStroke (sw, 350.0, 410.0, 240.0, 200.0, 180.0, 360.0, 10)),
        mkGlyph ("Omega", [0x03A9], 720, arcStroke (sw, 360.0, 380.0, 250.0, 300.0, ~45.0, 225.0, 14)
                                       @ st [((70.0, 0.0), (240.0, 0.0)), ((480.0, 0.0), (650.0, 0.0))])
      ]

      val greekLower = [
        mkGlyph ("alpha", [0x03B1, 0x1D6FC], 580,
                 ringContours (245.0, 250.0, 175.0, 220.0, 66.0)
                 @ st [((490.0, 470.0), (390.0, 0.0)), ((390.0, 440.0), (490.0, 0.0))]),
        mkGlyph ("beta", [0x03B2, 0x1D6FD], 560,
                 st [((110.0, ~180.0), (110.0, 560.0))]
                 @ arcStroke (68.0, 270.0, 540.0, 160.0, 150.0, ~90.0, 180.0, 8)
                 @ arcStroke (68.0, 290.0, 195.0, 180.0, 190.0, ~150.0, 90.0, 8)),
        mkGlyph ("gamma", [0x03B3, 0x1D6FE], 520,
                 sp [(70.0, 510.0), (260.0, 0.0), (450.0, 510.0)]
                 @ st [((260.0, 0.0), (260.0, ~180.0))]),
        mkGlyph ("delta", [0x03B4, 0x1D6FF], 540,
                 ringContours (270.0, 220.0, 185.0, 215.0, 66.0)
                 @ sp [(260.0, 435.0), (140.0, 610.0), (270.0, 710.0), (430.0, 650.0)]),
        mkGlyph ("epsilon", [0x03B5, 0x03F5, 0x1D700, 0x1D716], 480,
                 arcStroke (68.0, 280.0, 260.0, 180.0, 230.0, 40.0, 320.0, 12)
                 @ st [((110.0, 260.0), (390.0, 260.0))]),
        mkGlyph ("zeta", [0x03B6, 0x1D701], 480,
                 sp [(110.0, 670.0), (410.0, 670.0), (110.0, 210.0), (260.0, 30.0), (400.0, ~110.0)]),
        mkGlyph ("eta", [0x03B7, 0x1D702], 560,
                 st [((100.0, 0.0), (100.0, 510.0)), ((450.0, ~180.0), (450.0, 340.0))]
                 @ arcStroke (sw, 275.0, 340.0, 175.0, 165.0, 0.0, 180.0, 8)),
        mkGlyph ("theta", [0x03B8, 0x03D1, 0x1D703, 0x1D717], 560,
                 ringContours (280.0, 350.0, 195.0, 340.0, 66.0)
                 @ st [((110.0, 350.0), (450.0, 350.0))]),
        mkGlyph ("iota", [0x03B9, 0x1D704], 300,
                 st [((140.0, 110.0), (140.0, 510.0))]
                 @ arcStroke (68.0, 210.0, 110.0, 70.0, 95.0, 180.0, 310.0, 6)),
        mkGlyph ("kappa", [0x03BA, 0x1D705], 520,
                 st [((100.0, 0.0), (100.0, 510.0)), ((450.0, 510.0), (120.0, 240.0)),
                     ((210.0, 310.0), (470.0, 0.0))]),
        mkGlyph ("lambda", [0x03BB, 0x1D706], 540,
                 st [((120.0, 710.0), (460.0, 0.0)), ((290.0, 360.0), (80.0, 0.0))]),
        mkGlyph ("mu", [0x03BC, 0x1D707], 580,
                 st [((110.0, ~180.0), (110.0, 510.0)), ((460.0, 0.0), (460.0, 510.0))]
                 @ arcStroke (sw, 285.0, 175.0, 175.0, 165.0, 180.0, 360.0, 8)),
        mkGlyph ("nu", [0x03BD, 0x1D708], 520, #2 (lowerSpec #"v")),
        mkGlyph ("xi", [0x03BE, 0x1D709], 480,
                 sp [(120.0, 690.0), (400.0, 690.0), (160.0, 430.0), (380.0, 350.0),
                     (130.0, 160.0), (340.0, 20.0), (300.0, ~140.0)]),
        mkGlyph ("omicron", [0x03BF, 0x1D70A], 560, #2 (lowerSpec #"o")),
        mkGlyph ("pi", [0x03C0, 0x1D70B], 580,
                 st [((60.0, 500.0), (520.0, 500.0)), ((170.0, 0.0), (170.0, 500.0)),
                     ((410.0, 0.0), (410.0, 500.0))]),
        mkGlyph ("rho", [0x03C1, 0x1D70C], 540,
                 st [((105.0, ~180.0), (105.0, 260.0))]
                 @ ringContours (285.0, 260.0, 180.0, 240.0, 68.0)),
        mkGlyph ("sigma", [0x03C3, 0x03C2, 0x1D70E], 580,
                 ringContours (265.0, 255.0, 185.0, 240.0, 68.0)
                 @ st [((265.0, 495.0), (520.0, 495.0))]),
        mkGlyph ("tau", [0x03C4, 0x1D70F], 480,
                 st [((60.0, 500.0), (430.0, 500.0)), ((240.0, 100.0), (240.0, 500.0))]
                 @ arcStroke (68.0, 310.0, 100.0, 70.0, 90.0, 180.0, 320.0, 6)),
        mkGlyph ("upsilon", [0x03C5, 0x1D710], 540, #2 (lowerSpec #"u")),
        mkGlyph ("phi", [0x03C6, 0x03D5, 0x1D711, 0x1D719], 620,
                 ringContours (310.0, 260.0, 215.0, 230.0, 66.0)
                 @ st [((310.0, ~180.0), (310.0, 680.0))]),
        mkGlyph ("chi", [0x03C7, 0x1D712], 540,
                 st [((80.0, ~160.0), (460.0, 520.0)), ((80.0, 520.0), (460.0, ~160.0))]),
        mkGlyph ("psi", [0x03C8, 0x1D713], 640,
                 st [((320.0, ~180.0), (320.0, 680.0)),
                     ((100.0, 510.0), (100.0, 240.0)), ((540.0, 510.0), (540.0, 240.0))]
                 @ arcStroke (68.0, 320.0, 240.0, 220.0, 220.0, 180.0, 360.0, 10)),
        mkGlyph ("omega", [0x03C9, 0x1D714], 720,
                 arcStroke (68.0, 210.0, 250.0, 140.0, 235.0, 130.0, 360.0, 10)
                 @ arcStroke (68.0, 510.0, 250.0, 140.0, 235.0, 180.0, 410.0, 10)
                 @ st [((360.0, 120.0), (360.0, 440.0))])
      ]

      (* Unicode Mathematical Italic letters (U+1D434..U+1D467, U+210E for h) *)
      val mathItalicUppers =
        List.tabulate (26, fn i =>
          let
            val ch = Char.chr (65 + i)
            val (adv, cs) = upperSpec ch
          in
            mkGlyph ("mathit_" ^ String.str ch, [0x1D434 + i], adv + 40, slantContours 12.0 cs)
          end)

      val mathItalicLowers =
        List.tabulate (26, fn i =>
          let
            val ch = Char.chr (97 + i)
            val cp = if i = 7 then 0x210E else 0x1D44E + i
            val (adv, cs) = lowerSpec ch
          in
            mkGlyph ("mathit_" ^ String.str ch, [cp], adv + 30, slantContours 12.0 cs)
          end)

      (* Unicode Mathematical Bold letters (U+1D400..U+1D433) *)
      val mathBoldUppers =
        List.tabulate (26, fn i =>
          let
            val ch = Char.chr (65 + i)
            val (adv, cs) = upperSpec ch
          in
            mkGlyph ("mathbf_" ^ String.str ch, [0x1D400 + i], adv + 40,
                     cs @ shiftContours (30.0, 0.0) cs)
          end)

      val mathBoldLowers =
        List.tabulate (26, fn i =>
          let
            val ch = Char.chr (97 + i)
            val (adv, cs) = lowerSpec ch
          in
            mkGlyph ("mathbf_" ^ String.str ch, [0x1D41A + i], adv + 35,
                     cs @ shiftContours (26.0, 0.0) cs)
          end)

      (* Blackboard bold R, N, Z, Q, C *)
      val blackboard = [
        mkGlyph ("bb_R", [0x211D], 680, #2 (upperSpec #"R") @ st [((175.0, 0.0), (175.0, 700.0))]),
        mkGlyph ("bb_N", [0x2115], 700, #2 (upperSpec #"N") @ st [((175.0, 0.0), (175.0, 700.0))]),
        mkGlyph ("bb_Z", [0x2124], 640, #2 (upperSpec #"Z") @ st [((170.0, 0.0), (540.0, 700.0))]),
        mkGlyph ("bb_Q", [0x211A], 700, #2 (upperSpec #"Q") @ st [((210.0, 100.0), (210.0, 600.0))]),
        mkGlyph ("bb_C", [0x2102], 660, #2 (upperSpec #"C") @ st [((210.0, 120.0), (210.0, 580.0))])
      ]

      (* Extensible delimiter size variants & assembly parts (unmapped GIDs referenced by MATH) *)
      val extVariants = [
        mkGlyph ("parenleft.s1", [], 400, arcStroke (sw * 0.85, 380.0, 270.0, 270.0, 720.0, 125.0, 235.0, 14)),
        mkGlyph ("parenleft.s2", [], 460, arcStroke (sw * 0.85, 440.0, 270.0, 320.0, 1050.0, 125.0, 235.0, 16)),
        mkGlyph ("parenright.s1", [], 400, arcStroke (sw * 0.85, 20.0, 270.0, 270.0, 720.0, ~55.0, 55.0, 14)),
        mkGlyph ("parenright.s2", [], 460, arcStroke (sw * 0.85, 20.0, 270.0, 320.0, 1050.0, ~55.0, 55.0, 16)),
        mkGlyph ("bracketleft.s1", [], 360, sp [(300.0, 960.0), (110.0, 960.0), (110.0, ~420.0), (300.0, ~420.0)]),
        mkGlyph ("bracketleft.s2", [], 400, sp [(340.0, 1260.0), (110.0, 1260.0), (110.0, ~720.0), (340.0, ~720.0)]),
        mkGlyph ("bracketright.s1", [], 360, sp [(60.0, 960.0), (250.0, 960.0), (250.0, ~420.0), (60.0, ~420.0)]),
        mkGlyph ("bracketright.s2", [], 400, sp [(60.0, 1260.0), (290.0, 1260.0), (290.0, ~720.0), (60.0, ~720.0)]),
        mkGlyph ("braceleft.s1", [], 420, sp [(340.0, 960.0), (210.0, 910.0), (210.0, 350.0),
                                              (90.0, 270.0), (210.0, 190.0), (210.0, ~370.0), (340.0, ~420.0)]),
        mkGlyph ("braceright.s1", [], 420, sp [(80.0, 960.0), (210.0, 910.0), (210.0, 350.0),
                                               (330.0, 270.0), (210.0, 190.0), (210.0, ~370.0), (80.0, ~420.0)]),
        mkGlyph ("radical.s1", [], 720, sp [(60.0, 480.0), (160.0, 520.0), (310.0, ~180.0), (680.0, 1180.0)]),
        mkGlyph ("radical.s2", [], 820, sp [(60.0, 620.0), (180.0, 660.0), (360.0, ~300.0), (780.0, 1650.0)]),
        mkGlyph ("summation.d", [], 1020, sp [(920.0, 960.0), (100.0, 960.0), (540.0, 270.0),
                                              (100.0, ~420.0), (920.0, ~420.0)]),
        mkGlyph ("product.d", [], 1020, st [((180.0, ~420.0), (180.0, 960.0)), ((840.0, ~420.0), (840.0, 960.0)),
                                            ((80.0, 960.0), (940.0, 960.0))]),
        mkGlyph ("integral.d", [], 600, st [((300.0, ~340.0), (300.0, 880.0))]
                                      @ arcStroke (sw, 400.0, 880.0, 100.0, 130.0, 30.0, 180.0, 6)
                                      @ arcStroke (sw, 200.0, ~340.0, 100.0, 130.0, 210.0, 360.0, 6)),
        (* Extensible assembly parts for vertical parentheses / brackets *)
        mkGlyph ("parenleft.top", [], 400, arcStroke (sw * 0.85, 360.0, 0.0, 220.0, 550.0, 120.0, 180.0, 8)),
        mkGlyph ("parenleft.ext", [], 400, st [((140.0, 0.0), (140.0, 600.0))]),
        mkGlyph ("parenleft.bot", [], 400, arcStroke (sw * 0.85, 360.0, 550.0, 220.0, 550.0, 180.0, 240.0, 8)),
        mkGlyph ("parenright.top", [], 400, arcStroke (sw * 0.85, 40.0, 0.0, 220.0, 550.0, 0.0, 60.0, 8)),
        mkGlyph ("parenright.ext", [], 400, st [((260.0, 0.0), (260.0, 600.0))]),
        mkGlyph ("parenright.bot", [], 400, arcStroke (sw * 0.85, 40.0, 550.0, 220.0, 550.0, ~60.0, 0.0, 8)),
        mkGlyph ("bracketleft.top", [], 360, sp [(300.0, 550.0), (110.0, 550.0), (110.0, 0.0)]),
        mkGlyph ("bracketleft.ext", [], 360, st [((110.0, 0.0), (110.0, 600.0))]),
        mkGlyph ("bracketleft.bot", [], 360, sp [(110.0, 550.0), (110.0, 0.0), (300.0, 0.0)]),
        mkGlyph ("bracketright.top", [], 360, sp [(60.0, 550.0), (250.0, 550.0), (250.0, 0.0)]),
        mkGlyph ("bracketright.ext", [], 360, st [((250.0, 0.0), (250.0, 600.0))]),
        mkGlyph ("bracketright.bot", [], 360, sp [(250.0, 550.0), (250.0, 0.0), (60.0, 0.0)])
      ]
    in
      asciiPunct @ digits @ uppers @ lowers @ dotlessIJ @ latin1Accents
      @ mathSymbols @ greekUpper @ greekLower
      @ mathItalicUppers @ mathItalicLowers
      @ mathBoldUppers @ mathBoldLowers
      @ blackboard @ extVariants
    end

  fun buildDefaultFont () : OpenType.font =
    let
      val glyphs = buildAllGlyphs ()
      val baseFont = OpenTypeOutline.createTrueType {
        familyName = "Rune Sans",
        styleName = "Regular",
        postScriptName = "RuneSans-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 100,
        glyphs = glyphs
      }
      (* Helper to look up GID by post glyph name *)
      val nG = OpenType.glyphCount baseFont
      fun findGidByName (nm : string) : int option =
        let
          fun lp g =
            if g >= nG then NONE
            else if OpenType.glyphName (baseFont, g) = SOME nm then SOME g
            else lp (g + 1)
        in lp 0 end

      fun gidOfCp cp = OpenType.glyphId (baseFont, cp)

      (* Build italic corrections for math italics and integrals *)
      val italicCorrs =
        List.mapPartial (fn cp =>
          case gidOfCp cp of
            SOME g => SOME (g, 55)
          | NONE => NONE)
          (List.tabulate (26, fn i => 0x1D434 + i)
           @ List.tabulate (26, fn i => if i = 7 then 0x210E else 0x1D44E + i))
        @ (case gidOfCp 0x222B of SOME g => [(g, 110)] | NONE => [])
        @ (case findGidByName "integral.d" of SOME g => [(g, 160)] | NONE => [])

      (* Top accent attachment centers *)
      val topAccents =
        List.mapPartial (fn cp =>
          case gidOfCp cp of
            SOME g =>
              let val hm = OpenType.horizontalMetric (baseFont, g)
              in SOME (g, #advanceWidth hm div 2) end
          | NONE => NONE)
          (List.tabulate (26, fn i => 97 + i)
           @ List.tabulate (26, fn i => 65 + i)
           @ List.tabulate (26, fn i => 0x1D434 + i)
           @ List.tabulate (26, fn i => if i = 7 then 0x210E else 0x1D44E + i))

      (* Vertical constructions for extensible delimiters and display operators *)
      fun makeVarEntry (baseCp, varSpecs, asmSpecs) =
        case gidOfCp baseCp of
          NONE => NONE
        | SOME bg =>
            let
              val vars =
                (bg, 900)
                :: List.mapPartial (fn (nm, adv) =>
                     Option.map (fn g => (g, adv)) (findGidByName nm)) varSpecs
              val parts =
                List.mapPartial (fn (nm, sc, ec, fa, ext) =>
                  Option.map (fn g => (g, sc, ec, fa, ext)) (findGidByName nm)) asmSpecs
            in
              SOME (bg, vars, parts)
            end

      val vertVars = List.mapPartial makeVarEntry [
        (0x28, [("parenleft.s1", 1380), ("parenleft.s2", 1980)],
               [("parenleft.bot", 0, 120, 550, false),
                ("parenleft.ext", 120, 120, 600, true),
                ("parenleft.top", 120, 0, 550, false)]),
        (0x29, [("parenright.s1", 1380), ("parenright.s2", 1980)],
               [("parenright.bot", 0, 120, 550, false),
                ("parenright.ext", 120, 120, 600, true),
                ("parenright.top", 120, 0, 550, false)]),
        (0x5B, [("bracketleft.s1", 1380), ("bracketleft.s2", 1980)],
               [("bracketleft.bot", 0, 120, 550, false),
                ("bracketleft.ext", 120, 120, 600, true),
                ("bracketleft.top", 120, 0, 550, false)]),
        (0x5D, [("bracketright.s1", 1380), ("bracketright.s2", 1980)],
               [("bracketright.bot", 0, 120, 550, false),
                ("bracketright.ext", 120, 120, 600, true),
                ("bracketright.top", 120, 0, 550, false)]),
        (0x7B, [("braceleft.s1", 1380)], []),
        (0x7D, [("braceright.s1", 1380)], []),
        (0x221A, [("radical.s1", 1360), ("radical.s2", 1950)], []),
        (0x2211, [("summation.d", 1380)], []),
        (0x220F, [("product.d", 1380)], []),
        (0x222B, [("integral.d", 1420)], [])
      ]

      val mathBytes = FontOtTables.buildMathTable {
        constants = FontOtTables.fallbackMathConstants 1000,
        italicsCorrections = italicCorrs,
        topAccents = topAccents,
        vertVariants = vertVars,
        minConnectorOverlap = 40
      }

      (* Patch OS/2 sxHeight=520 and sCapHeight=700 to match actual outline geometry *)
      val withOs2 =
        case OpenType.rawTable (baseFont, "OS/2") of
          SOME os2 =>
            if Word8Vector.length os2 >= 90 then
              let
                val patched = Word8Vector.tabulate (Word8Vector.length os2, fn i =>
                  if i = 86 then 0w2 (* 520 >> 8 = 2 *)
                  else if i = 87 then 0w8 (* 520 & 255 = 8 *)
                  else if i = 88 then 0w2 (* 700 >> 8 = 2 *)
                  else if i = 89 then 0w188 (* 700 & 255 = 188 *)
                  else Word8Vector.sub (os2, i))
              in OpenType.withRawTable (baseFont, "OS/2", patched) end
            else baseFont
        | NONE => baseFont
    in
      OpenType.withRawTable (withOs2, "MATH", mathBytes)
    end

  val cachedFont : OpenType.font option ref = ref NONE

  fun defaultFont () : OpenType.font =
    case !cachedFont of
      SOME f => f
    | NONE =>
        let val f = buildDefaultFont ()
        in cachedFont := SOME f; f end
end
