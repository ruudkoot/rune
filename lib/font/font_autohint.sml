(* FreeType-style horizontal blue-zone and stem auto-hinter (HintAutoGrid).
   Extracts baseline, x-height, cap-height, and descender alignment zones from
   reference glyphs (H, O, x, o, p), snaps zones to integer pixel boundaries,
   and piecewise-linearly warps outline Y coordinates while preserving proportions. *)
structure FontAutohint =
struct
  structure G = Geom2d

  type blue_zones = {
    descender : real,
    baseline : real,
    xHeight : real,
    capHeight : real
  }

  fun glyphYBounds (font : OpenType.font, cp : int) : (real * real) option =
    case OpenType.glyphId (font, cp) of
      NONE => NONE
    | SOME gid =>
        (let val out = OpenTypeOutline.glyphOutline (font, gid)
         in
           case #bbox out of
             G.Box b => SOME (#minY b, #maxY b)
           | G.EmptyBox => NONE
         end
         handle OpenType.OpenTypeError _ => NONE)

  fun extractBlueZones (font : OpenType.font) : blue_zones =
    let
      val m = OpenType.metrics font
      val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
      val xh =
        case glyphYBounds (font, Char.ord #"x") of
          SOME (_, hi) => hi
        | NONE =>
            (case #xHeight m of
               SOME v => if v > 0 then Real.fromInt v else upm * 0.5
             | NONE => upm * 0.5)
      val ch =
        case glyphYBounds (font, Char.ord #"H") of
          SOME (_, hi) => hi
        | NONE =>
            (case #capHeight m of
               SOME v => if v > 0 then Real.fromInt v else upm * 0.7
             | NONE => upm * 0.7)
      val desc =
        case glyphYBounds (font, Char.ord #"p") of
          SOME (lo, _) => if lo < ~10.0 then lo else Real.fromInt (#descender m)
        | NONE => Real.fromInt (#descender m)
    in
      {
        descender = Real.min (~(upm * 0.1), desc),
        baseline = 0.0,
        xHeight = Real.max (upm * 0.25, xh),
        capHeight = Real.max (Real.max (upm * 0.4, xh + 10.0), ch)
      }
    end

  fun roundReal (x : real) : real =
    Real.fromInt (Real.round x)

  (* Build piecewise-linear Y-axis grid-fitting transform in pixel units (Y-up). *)
  fun makeYMapper (zones : blue_zones, scale : real) : real -> real =
    let
      val d0 = #descender zones * scale
      val b0 = #baseline zones * scale
      val x0 = #xHeight zones * scale
      val c0 = #capHeight zones * scale

      val d1 = roundReal d0
      val b1 = roundReal b0
      val x1 = Real.max (b1 + 1.0, roundReal x0)
      val c1 = Real.max (x1 + 1.0, roundReal c0)

      fun lerp (y, a0, a1, t0, t1) =
        if Real.abs (a1 - a0) < 1.0e~6 then t0 + (y - a0)
        else t0 + (y - a0) * (t1 - t0) / (a1 - a0)
    in
      fn y =>
        if y <= d0 then d1 + (y - d0)
        else if y <= b0 then lerp (y, d0, b0, d1, b1)
        else if y <= x0 then lerp (y, b0, x0, b1, x1)
        else if y <= c0 then lerp (y, x0, c0, x1, c1)
        else c1 + (y - c0)
    end

  (* Hint scaled pixel-space contours (Y-up) by snapping blue zones and horizontal stems. *)
  fun hintContoursPx (font : OpenType.font, sizePx : real, contours : G.segment list list)
      : G.segment list list =
    let
      val m = OpenType.metrics font
      val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
      val scale = sizePx / upm
      val zones = extractBlueZones font
      val mapY = makeYMapper (zones, scale)

      fun mapPt (p : G.point) : G.point =
        G.pt (#x p, mapY (#y p))

      fun mapSeg (G.SegLine (p0, p1)) =
            let
              val q0 = mapPt p0
              val q1 = mapPt p1
            in
              (* Snap pure horizontal stems tightly to integer pixel boundaries *)
              if Real.abs (#y q0 - #y q1) < 0.08 then
                let val sy = roundReal ((#y q0 + #y q1) * 0.5)
                in G.SegLine (G.pt (#x q0, sy), G.pt (#x q1, sy)) end
              else G.SegLine (q0, q1)
            end
        | mapSeg (G.SegQuad (p0, p1, p2)) =
            G.SegQuad (mapPt p0, mapPt p1, mapPt p2)
        | mapSeg (G.SegCubic (p0, p1, p2, p3)) =
            G.SegCubic (mapPt p0, mapPt p1, mapPt p2, mapPt p3)
        | mapSeg (G.SegArc a) =
            let val cubics = G.arcToCubics a
            in
              case cubics of
                (p0, p1, p2, p3) :: _ => G.SegCubic (mapPt p0, mapPt p1, mapPt p2, mapPt p3)
              | [] => G.SegLine (mapPt (#from a), mapPt (#to a))
            end
    in
      List.map (List.map mapSeg) contours
    end
end
