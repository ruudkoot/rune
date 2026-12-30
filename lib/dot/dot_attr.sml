(* Typed Graphviz DOT attribute catalog and X11 / ColorBrewer resolution.

   Implements: DOT_ATTR *)
structure DotAttr :> DOT_ATTR =
struct
  datatype rankdir = RankTB | RankBT | RankLR | RankRL

  datatype splines_mode =
      SplinesNone
    | SplinesLine
    | SplinesPolyline
    | SplinesCurved
    | SplinesOrtho
    | SplinesSpline
    | SplinesCompound

  datatype overlap_mode =
      OverlapTrue
    | OverlapFalse
    | OverlapScale
    | OverlapPrism
    | OverlapVoronoi
    | OverlapCompress
    | OverlapCustom of string

  datatype dir_type = DirForward | DirBack | DirBoth | DirNone

  datatype shape_kind =
      ShapeBox | ShapePolygon | ShapeEllipse | ShapeOval | ShapeCircle
    | ShapePoint | ShapeEgg | ShapeTriangle | ShapePlaintext | ShapePlain
    | ShapeDiamond | ShapeTrapezium | ShapeParallelogram | ShapeHouse
    | ShapePentagon | ShapeHexagon | ShapeSeptagon | ShapeOctagon
    | ShapeDoublecircle | ShapeDoubleoctagon | ShapeTripleoctagon
    | ShapeInvtriangle | ShapeInvtrapezium | ShapeInvhouse
    | ShapeMdiamond | ShapeMsquare | ShapeMcircle
    | ShapeRect | ShapeRectangle | ShapeSquare | ShapeStar | ShapeNone
    | ShapeUnderline | ShapeCylinder | ShapeNote | ShapeTab | ShapeFolder
    | ShapeBox3d | ShapeComponent
    | ShapeRecord | ShapeMrecord
    | ShapeCustom of string

  datatype style_item =
      StyleSolid | StyleDashed | StyleDotted | StyleBold | StyleInvis
    | StyleFilled | StyleStriped | StyleWedged | StyleDiagonals
    | StyleRounded | StyleRadial | StyleTapered
    | StyleCustom of string

  type point2 = {x : real, y : real}
  type rect = {llx : real, lly : real, urx : real, ury : real}
  type spline_pos = {startPt : point2 option, endPt : point2 option, points : point2 list}

  datatype label_text =
      TextLabel of string
    | HtmlLabel of DotHtml.html_label

  type graph_attrs = {
    layout : string option,
    rankdir : rankdir option,
    splines : splines_mode option,
    overlap : overlap_mode option,
    nodesep : real option,
    ranksep : real option,
    sep : (real * real) option,
    pad : (real * real) option,
    margin : (real * real) option,
    bgcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    fontcolor : Color.t option,
    label : label_text option,
    bb : rect option,
    lp : point2 option,
    compound : bool option,
    concentrate : bool option,
    raw : DotAst.attr list
  }

  type node_attrs = {
    shape : shape_kind option,
    style : style_item list,
    color : Color.t option,
    fillcolor : Color.t option,
    fontcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    label : label_text option,
    pos : point2 option,
    width : real option,
    height : real option,
    margin : (real * real) option,
    penwidth : real option,
    group : string option,
    rects : rect list,
    raw : DotAst.attr list
  }

  type edge_attrs = {
    style : style_item list,
    color : Color.t option,
    fillcolor : Color.t option,
    fontcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    label : label_text option,
    headlabel : label_text option,
    taillabel : label_text option,
    xlabel : label_text option,
    arrowhead : string option,
    arrowtail : string option,
    arrowsize : real option,
    dir : dir_type option,
    penwidth : real option,
    constraint : bool option,
    minlen : int option,
    weight : real option,
    lhead : string option,
    ltail : string option,
    samehead : string option,
    sametail : string option,
    tailport : string option,
    headport : string option,
    pos : spline_pos option,
    lp : point2 option,
    raw : DotAst.attr list
  }

  type cluster_attrs = {
    style : style_item list,
    color : Color.t option,
    fillcolor : Color.t option,
    bgcolor : Color.t option,
    fontcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    label : label_text option,
    bb : rect option,
    lp : point2 option,
    pencolor : Color.t option,
    penwidth : real option,
    raw : DotAst.attr list
  }

  (* ---- X11 additional color table (sorted lowercase) ---- *)

  val x11Extra : (string * int * int * int) vector = Vector.fromList [
    ("antiquewhite1", 255, 239, 219), ("antiquewhite2", 238, 223, 204),
    ("antiquewhite3", 205, 192, 176), ("antiquewhite4", 139, 131, 120),
    ("aquamarine1", 127, 255, 212), ("aquamarine2", 118, 238, 198),
    ("aquamarine3", 102, 205, 170), ("aquamarine4", 69, 139, 116),
    ("azure1", 240, 255, 255), ("azure2", 224, 238, 238),
    ("azure3", 193, 205, 205), ("azure4", 131, 139, 139),
    ("bisque1", 255, 228, 196), ("bisque2", 238, 213, 183),
    ("bisque3", 205, 183, 158), ("bisque4", 139, 125, 107),
    ("blue1", 0, 0, 255), ("blue2", 0, 0, 238),
    ("blue3", 0, 0, 205), ("blue4", 0, 0, 139),
    ("brown1", 255, 64, 64), ("brown2", 238, 59, 59),
    ("brown3", 205, 51, 51), ("brown4", 139, 35, 35),
    ("burlywood1", 255, 211, 155), ("burlywood2", 238, 197, 145),
    ("burlywood3", 205, 170, 125), ("burlywood4", 139, 115, 85),
    ("cadetblue1", 152, 245, 255), ("cadetblue2", 142, 229, 238),
    ("cadetblue3", 122, 197, 205), ("cadetblue4", 83, 134, 139),
    ("chartreuse1", 127, 255, 0), ("chartreuse2", 118, 238, 0),
    ("chartreuse3", 102, 205, 0), ("chartreuse4", 69, 139, 0),
    ("chocolate1", 255, 127, 36), ("chocolate2", 238, 118, 33),
    ("chocolate3", 205, 102, 29), ("chocolate4", 139, 69, 19),
    ("coral1", 255, 114, 86), ("coral2", 238, 106, 80),
    ("coral3", 205, 91, 69), ("coral4", 139, 62, 47),
    ("cornsilk1", 255, 248, 220), ("cornsilk2", 238, 232, 205),
    ("cornsilk3", 205, 200, 177), ("cornsilk4", 139, 136, 120),
    ("cyan1", 0, 255, 255), ("cyan2", 0, 238, 238),
    ("cyan3", 0, 205, 205), ("cyan4", 0, 139, 139),
    ("darkgoldenrod1", 255, 185, 15), ("darkgoldenrod2", 238, 173, 14),
    ("darkgoldenrod3", 205, 149, 12), ("darkgoldenrod4", 139, 101, 8),
    ("darkolivegreen1", 202, 255, 112), ("darkolivegreen2", 188, 238, 104),
    ("darkolivegreen3", 162, 205, 90), ("darkolivegreen4", 110, 139, 61),
    ("darkorange1", 255, 127, 0), ("darkorange2", 238, 118, 0),
    ("darkorange3", 205, 102, 0), ("darkorange4", 139, 69, 0),
    ("darkorchid1", 191, 62, 255), ("darkorchid2", 178, 58, 238),
    ("darkorchid3", 154, 50, 205), ("darkorchid4", 104, 34, 139),
    ("darkseagreen1", 193, 255, 193), ("darkseagreen2", 180, 238, 180),
    ("darkseagreen3", 155, 205, 155), ("darkseagreen4", 105, 139, 105),
    ("darkslategray1", 151, 255, 255), ("darkslategray2", 141, 238, 238),
    ("darkslategray3", 121, 205, 205), ("darkslategray4", 82, 139, 139),
    ("deeppink1", 255, 20, 147), ("deeppink2", 238, 18, 137),
    ("deeppink3", 205, 16, 118), ("deeppink4", 139, 10, 80),
    ("deepskyblue1", 0, 191, 255), ("deepskyblue2", 0, 178, 238),
    ("deepskyblue3", 0, 154, 205), ("deepskyblue4", 0, 104, 139),
    ("dodgerblue1", 30, 144, 255), ("dodgerblue2", 28, 134, 238),
    ("dodgerblue3", 24, 116, 205), ("dodgerblue4", 16, 78, 139),
    ("firebrick1", 255, 48, 48), ("firebrick2", 238, 44, 44),
    ("firebrick3", 205, 38, 38), ("firebrick4", 139, 26, 26),
    ("gold1", 255, 215, 0), ("gold2", 238, 201, 0),
    ("gold3", 205, 173, 0), ("gold4", 139, 117, 0),
    ("goldenrod1", 255, 193, 37), ("goldenrod2", 238, 180, 34),
    ("goldenrod3", 205, 155, 29), ("goldenrod4", 139, 105, 20),
    ("green1", 0, 255, 0), ("green2", 0, 238, 0),
    ("green3", 0, 205, 0), ("green4", 0, 139, 0),
    ("honeydew1", 240, 255, 240), ("honeydew2", 224, 238, 224),
    ("honeydew3", 193, 205, 193), ("honeydew4", 131, 139, 131),
    ("hotpink1", 255, 110, 180), ("hotpink2", 238, 106, 167),
    ("hotpink3", 205, 96, 144), ("hotpink4", 139, 58, 98),
    ("indianred1", 255, 106, 106), ("indianred2", 238, 99, 99),
    ("indianred3", 205, 85, 85), ("indianred4", 139, 58, 58),
    ("ivory1", 255, 255, 240), ("ivory2", 238, 238, 224),
    ("ivory3", 205, 205, 193), ("ivory4", 139, 139, 131),
    ("khaki1", 255, 246, 143), ("khaki2", 238, 230, 133),
    ("khaki3", 205, 198, 115), ("khaki4", 139, 134, 78),
    ("lavenderblush1", 255, 240, 245), ("lavenderblush2", 238, 224, 229),
    ("lavenderblush3", 205, 193, 197), ("lavenderblush4", 139, 131, 134),
    ("lemonchiffon1", 255, 250, 205), ("lemonchiffon2", 238, 233, 191),
    ("lemonchiffon3", 205, 201, 165), ("lemonchiffon4", 139, 137, 112),
    ("lightblue1", 191, 239, 255), ("lightblue2", 178, 223, 238),
    ("lightblue3", 154, 192, 205), ("lightblue4", 104, 131, 139),
    ("lightcyan1", 224, 255, 255), ("lightcyan2", 209, 238, 238),
    ("lightcyan3", 180, 205, 205), ("lightcyan4", 122, 139, 139),
    ("lightgoldenrod", 238, 221, 130),
    ("lightgoldenrod1", 255, 236, 139), ("lightgoldenrod2", 238, 220, 130),
    ("lightgoldenrod3", 205, 190, 112), ("lightgoldenrod4", 139, 129, 76),
    ("lightpink1", 255, 174, 185), ("lightpink2", 238, 162, 173),
    ("lightpink3", 205, 140, 149), ("lightpink4", 139, 95, 101),
    ("lightsalmon1", 255, 160, 122), ("lightsalmon2", 238, 149, 114),
    ("lightsalmon3", 205, 129, 98), ("lightsalmon4", 139, 87, 66),
    ("lightskyblue1", 176, 226, 255), ("lightskyblue2", 164, 211, 238),
    ("lightskyblue3", 141, 182, 205), ("lightskyblue4", 96, 123, 139),
    ("lightsteelblue1", 202, 225, 255), ("lightsteelblue2", 188, 210, 238),
    ("lightsteelblue3", 162, 181, 205), ("lightsteelblue4", 110, 123, 139),
    ("lightyellow1", 255, 255, 224), ("lightyellow2", 238, 238, 209),
    ("lightyellow3", 205, 205, 180), ("lightyellow4", 139, 139, 122),
    ("magenta1", 255, 0, 255), ("magenta2", 238, 0, 238),
    ("magenta3", 205, 0, 205), ("magenta4", 139, 0, 139),
    ("maroon1", 255, 52, 179), ("maroon2", 238, 48, 167),
    ("maroon3", 205, 41, 144), ("maroon4", 139, 28, 98),
    ("mediumorchid1", 224, 102, 255), ("mediumorchid2", 209, 95, 238),
    ("mediumorchid3", 180, 82, 205), ("mediumorchid4", 122, 55, 139),
    ("mediumpurple1", 171, 130, 255), ("mediumpurple2", 159, 121, 238),
    ("mediumpurple3", 137, 104, 205), ("mediumpurple4", 93, 71, 139),
    ("mistyrose1", 255, 228, 225), ("mistyrose2", 238, 213, 210),
    ("mistyrose3", 205, 183, 181), ("mistyrose4", 139, 125, 123),
    ("navajowhite1", 255, 222, 173), ("navajowhite2", 238, 207, 161),
    ("navajowhite3", 205, 179, 139), ("navajowhite4", 139, 121, 94),
    ("olivedrab1", 192, 255, 62), ("olivedrab2", 179, 238, 58),
    ("olivedrab3", 154, 205, 50), ("olivedrab4", 105, 139, 34),
    ("orange1", 255, 165, 0), ("orange2", 238, 154, 0),
    ("orange3", 205, 133, 0), ("orange4", 139, 90, 0),
    ("orangered1", 255, 69, 0), ("orangered2", 238, 64, 0),
    ("orangered3", 205, 55, 0), ("orangered4", 139, 37, 0),
    ("orchid1", 255, 131, 250), ("orchid2", 238, 122, 233),
    ("orchid3", 205, 105, 201), ("orchid4", 139, 71, 137),
    ("palegreen1", 154, 255, 154), ("palegreen2", 144, 238, 144),
    ("palegreen3", 124, 205, 124), ("palegreen4", 84, 139, 84),
    ("paleturquoise1", 187, 255, 255), ("paleturquoise2", 174, 238, 238),
    ("paleturquoise3", 150, 205, 205), ("paleturquoise4", 102, 139, 139),
    ("palevioletred1", 255, 130, 171), ("palevioletred2", 238, 121, 159),
    ("palevioletred3", 205, 104, 137), ("palevioletred4", 139, 71, 93),
    ("peachpuff1", 255, 218, 185), ("peachpuff2", 238, 203, 173),
    ("peachpuff3", 205, 175, 149), ("peachpuff4", 139, 119, 101),
    ("pink1", 255, 181, 197), ("pink2", 238, 169, 184),
    ("pink3", 205, 145, 158), ("pink4", 139, 99, 108),
    ("plum1", 255, 187, 255), ("plum2", 238, 174, 238),
    ("plum3", 205, 150, 205), ("plum4", 139, 102, 139),
    ("purple1", 155, 48, 255), ("purple2", 145, 44, 238),
    ("purple3", 125, 38, 205), ("purple4", 85, 26, 139),
    ("red1", 255, 0, 0), ("red2", 238, 0, 0),
    ("red3", 205, 0, 0), ("red4", 139, 0, 0),
    ("rosybrown1", 255, 193, 193), ("rosybrown2", 238, 180, 180),
    ("rosybrown3", 205, 155, 155), ("rosybrown4", 139, 105, 105),
    ("royalblue1", 72, 118, 255), ("royalblue2", 67, 110, 238),
    ("royalblue3", 58, 95, 205), ("royalblue4", 39, 64, 139),
    ("salmon1", 255, 140, 105), ("salmon2", 238, 130, 98),
    ("salmon3", 205, 112, 84), ("salmon4", 139, 76, 57),
    ("seagreen1", 84, 255, 159), ("seagreen2", 78, 238, 148),
    ("seagreen3", 67, 205, 128), ("seagreen4", 46, 139, 87),
    ("seashell1", 255, 245, 238), ("seashell2", 238, 229, 222),
    ("seashell3", 205, 197, 191), ("seashell4", 139, 134, 130),
    ("sienna1", 255, 130, 71), ("sienna2", 238, 121, 66),
    ("sienna3", 205, 104, 57), ("sienna4", 139, 71, 38),
    ("skyblue1", 135, 206, 255), ("skyblue2", 126, 192, 238),
    ("skyblue3", 108, 166, 205), ("skyblue4", 74, 112, 139),
    ("slateblue1", 131, 111, 255), ("slateblue2", 122, 103, 238),
    ("slateblue3", 105, 89, 205), ("slateblue4", 71, 60, 139),
    ("slategray1", 198, 226, 255), ("slategray2", 185, 211, 238),
    ("slategray3", 159, 182, 205), ("slategray4", 108, 123, 139),
    ("snow1", 255, 250, 250), ("snow2", 238, 233, 233),
    ("snow3", 205, 201, 201), ("snow4", 139, 137, 137),
    ("springgreen1", 0, 255, 127), ("springgreen2", 0, 238, 118),
    ("springgreen3", 0, 205, 102), ("springgreen4", 0, 139, 69),
    ("steelblue1", 99, 184, 255), ("steelblue2", 92, 172, 238),
    ("steelblue3", 79, 148, 205), ("steelblue4", 54, 100, 139),
    ("tan1", 255, 165, 79), ("tan2", 238, 154, 73),
    ("tan3", 205, 133, 63), ("tan4", 139, 90, 43),
    ("thistle1", 255, 225, 255), ("thistle2", 238, 210, 238),
    ("thistle3", 205, 181, 205), ("thistle4", 139, 123, 139),
    ("tomato1", 255, 99, 71), ("tomato2", 238, 92, 66),
    ("tomato3", 205, 79, 57), ("tomato4", 139, 54, 38),
    ("turquoise1", 0, 245, 255), ("turquoise2", 0, 229, 238),
    ("turquoise3", 0, 197, 205), ("turquoise4", 0, 134, 139),
    ("violetred1", 255, 62, 150), ("violetred2", 238, 58, 140),
    ("violetred3", 205, 50, 120), ("violetred4", 139, 34, 82),
    ("webgray", 128, 128, 128), ("webgreen", 0, 128, 0),
    ("webgrey", 128, 128, 128), ("webmaroon", 128, 0, 0),
    ("webpurple", 128, 0, 128),
    ("wheat1", 255, 231, 186), ("wheat2", 238, 216, 174),
    ("wheat3", 205, 186, 150), ("wheat4", 139, 126, 102),
    ("x11gray", 190, 190, 190), ("x11green", 0, 255, 0),
    ("x11grey", 190, 190, 190), ("x11maroon", 176, 48, 96),
    ("x11purple", 160, 32, 240),
    ("yellow1", 255, 255, 0), ("yellow2", 238, 238, 0),
    ("yellow3", 205, 205, 0), ("yellow4", 139, 139, 0)
  ]

  fun lookupX11Extra (name : string) : Color.t option =
    let
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, r, g, b) = Vector.sub (x11Extra, mid)
          in
            case String.compare (name, k) of
              EQUAL => SOME (Color.fromRgb8 (r, g, b))
            | LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
          end
    in
      bsearch (0, Vector.length x11Extra - 1)
    end

  fun parseStrictInt (s : string) : int option =
    let
      val t = Ascii.trim s
      val len = String.size t
      fun allDigits i =
        i < len andalso
        let fun go j = j >= len orelse (Ascii.isDigit (String.sub (t, j)) andalso go (j + 1))
        in go i end
      val valid =
        if len = 0 then false
        else
          let val c0 = String.sub (t, 0)
          in if c0 = #"-" orelse c0 = #"+" then allDigits 1 else allDigits 0 end
    in
      if not valid then NONE
      else (Int.fromString t handle Overflow => NONE)
    end

  fun parseStrictReal (s : string) : real option =
    let
      val t = Ascii.trim s
      val len = String.size t
      fun scanDigits i =
        if i < len andalso Ascii.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      val valid =
        if len = 0 then false
        else
          let
            val i0 = if String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+" then 1 else 0
            val i1 = scanDigits i0
            val hasInt = i1 > i0
            val (i2, hasFrac) =
              if i1 < len andalso String.sub (t, i1) = #"." then
                let val j = scanDigits (i1 + 1) in (j, j > i1 + 1) end
              else (i1, false)
          in
            if not (hasInt orelse hasFrac) then false
            else if i2 = len then true
            else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
              let
                val i3 =
                  if i2 + 1 < len andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"+")
                  then i2 + 2 else i2 + 1
                val i4 = scanDigits i3
              in i4 > i3 andalso i4 = len end
            else false
          end
    in
      if not valid then NONE
      else
        case (Real.fromString t handle Overflow => NONE) of
          SOME v => if Real.isFinite v then SOME v else NONE
        | NONE => NONE
    end

  fun lookupX11Gray (name : string) : Color.t option =
    let
      val suffixOpt =
        if Ascii.startsWith {prefix = "gray", text = name} then
          SOME (String.extract (name, 4, NONE))
        else if Ascii.startsWith {prefix = "grey", text = name} then
          SOME (String.extract (name, 4, NONE))
        else NONE
    in
      case suffixOpt of
        NONE => NONE
      | SOME "" => NONE
      | SOME suf =>
          case parseStrictInt suf of
            SOME pct =>
              if pct >= 0 andalso pct <= 100 andalso Int.toString pct = suf then
                let val v = Real.round (Real.fromInt pct * 255.0 / 100.0)
                in SOME (Color.fromRgb8 (v, v, v)) end
              else NONE
          | NONE => NONE
    end

  fun resolveX11 (name : string) : Color.t option =
    let val lower = Ascii.toLower (Ascii.trim name)
    in
      if lower = "none" orelse lower = "transparent" then SOME Color.transparent
      else if lower = "gray" orelse lower = "grey" then SOME (Color.fromRgb8 (190, 190, 190))
      else if lower = "maroon" then SOME (Color.fromRgb8 (176, 48, 96))
      else if lower = "purple" then SOME (Color.fromRgb8 (160, 32, 240))
      else if lower = "green" then SOME (Color.fromRgb8 (0, 255, 0))
      else
        case lookupX11Extra lower of
          SOME c => SOME c
        | NONE =>
            case lookupX11Gray lower of
              SOME c => SOME c
            | NONE => Color.named lower
    end

  (* ---- ColorBrewer 2.0 palettes (sorted by scheme name) ---- *)

  val brewerSchemes : (string * string vector) vector = Vector.fromList [
    ("accent3", Vector.fromList ["#7fc97f", "#beaed4", "#fdc086"]),
    ("accent4", Vector.fromList ["#7fc97f", "#beaed4", "#fdc086", "#ffff99"]),
    ("accent5", Vector.fromList ["#7fc97f", "#beaed4", "#fdc086", "#ffff99", "#386cb0"]),
    ("accent6", Vector.fromList ["#7fc97f", "#beaed4", "#fdc086", "#ffff99", "#386cb0", "#f0027f"]),
    ("accent7", Vector.fromList ["#7fc97f", "#beaed4", "#fdc086", "#ffff99", "#386cb0", "#f0027f", "#bf5b17"]),
    ("accent8", Vector.fromList ["#7fc97f", "#beaed4", "#fdc086", "#ffff99", "#386cb0", "#f0027f", "#bf5b17", "#666666"]),
    ("blues3", Vector.fromList ["#deebf7", "#9ecae1", "#3182bd"]),
    ("blues4", Vector.fromList ["#eff3ff", "#bdd7e7", "#6baed6", "#2171b5"]),
    ("blues5", Vector.fromList ["#eff3ff", "#bdd7e7", "#6baed6", "#3182bd", "#08519c"]),
    ("blues6", Vector.fromList ["#eff3ff", "#c6dbef", "#9ecae1", "#6baed6", "#3182bd", "#08519c"]),
    ("blues7", Vector.fromList ["#eff3ff", "#c6dbef", "#9ecae1", "#6baed6", "#4292c6", "#2171b5", "#084594"]),
    ("blues8", Vector.fromList ["#f7fbff", "#deebf7", "#c6dbef", "#9ecae1", "#6baed6", "#4292c6", "#2171b5", "#084594"]),
    ("blues9", Vector.fromList ["#f7fbff", "#deebf7", "#c6dbef", "#9ecae1", "#6baed6", "#4292c6", "#2171b5", "#08519c", "#08306b"]),
    ("brbg3", Vector.fromList ["#d8b365", "#f5f5f5", "#5ab4ac"]),
    ("brbg4", Vector.fromList ["#a6611a", "#dfc27d", "#80cdc1", "#018571"]),
    ("brbg5", Vector.fromList ["#a6611a", "#dfc27d", "#f5f5f5", "#80cdc1", "#018571"]),
    ("brbg6", Vector.fromList ["#8c510a", "#d8b365", "#f6e8c3", "#c7eae5", "#5ab4ac", "#01665e"]),
    ("brbg7", Vector.fromList ["#8c510a", "#d8b365", "#f6e8c3", "#f5f5f5", "#c7eae5", "#5ab4ac", "#01665e"]),
    ("brbg8", Vector.fromList ["#8c510a", "#bf812d", "#dfc27d", "#f6e8c3", "#c7eae5", "#80cdc1", "#35978f", "#01665e"]),
    ("brbg9", Vector.fromList ["#8c510a", "#bf812d", "#dfc27d", "#f6e8c3", "#f5f5f5", "#c7eae5", "#80cdc1", "#35978f", "#01665e"]),
    ("brbg10", Vector.fromList ["#543005", "#8c510a", "#bf812d", "#dfc27d", "#f6e8c3", "#c7eae5", "#80cdc1", "#35978f", "#01665e", "#003c30"]),
    ("brbg11", Vector.fromList ["#543005", "#8c510a", "#bf812d", "#dfc27d", "#f6e8c3", "#f5f5f5", "#c7eae5", "#80cdc1", "#35978f", "#01665e", "#003c30"]),
    ("bugn3", Vector.fromList ["#e5f5f9", "#99d8c9", "#2ca25f"]),
    ("bugn4", Vector.fromList ["#edf8fb", "#b2e2e2", "#66c2a4", "#238b45"]),
    ("bugn5", Vector.fromList ["#edf8fb", "#b2e2e2", "#66c2a4", "#2ca25f", "#006d2c"]),
    ("bugn6", Vector.fromList ["#edf8fb", "#ccece6", "#99d8c9", "#66c2a4", "#2ca25f", "#006d2c"]),
    ("bugn7", Vector.fromList ["#edf8fb", "#ccece6", "#99d8c9", "#66c2a4", "#41ae76", "#238b45", "#005824"]),
    ("bugn8", Vector.fromList ["#f7fcfd", "#e5f5f9", "#ccece6", "#99d8c9", "#66c2a4", "#41ae76", "#238b45", "#005824"]),
    ("bugn9", Vector.fromList ["#f7fcfd", "#e5f5f9", "#ccece6", "#99d8c9", "#66c2a4", "#41ae76", "#238b45", "#006d2c", "#00441b"]),
    ("bupu3", Vector.fromList ["#e0ecf4", "#9ebcda", "#8856a7"]),
    ("bupu4", Vector.fromList ["#edf8fb", "#b3cde3", "#8c96c6", "#88419d"]),
    ("bupu5", Vector.fromList ["#edf8fb", "#b3cde3", "#8c96c6", "#8856a7", "#810f7c"]),
    ("bupu6", Vector.fromList ["#edf8fb", "#bfd3e6", "#9ebcda", "#8c96c6", "#8856a7", "#810f7c"]),
    ("bupu7", Vector.fromList ["#edf8fb", "#bfd3e6", "#9ebcda", "#8c96c6", "#8c6bb1", "#88419d", "#6e016b"]),
    ("bupu8", Vector.fromList ["#f7fcfd", "#e0ecf4", "#bfd3e6", "#9ebcda", "#8c96c6", "#8c6bb1", "#88419d", "#6e016b"]),
    ("bupu9", Vector.fromList ["#f7fcfd", "#e0ecf4", "#bfd3e6", "#9ebcda", "#8c96c6", "#8c6bb1", "#88419d", "#810f7c", "#4d004b"]),
    ("dark23", Vector.fromList ["#1b9e77", "#d95f02", "#7570b3"]),
    ("dark24", Vector.fromList ["#1b9e77", "#d95f02", "#7570b3", "#e7298a"]),
    ("dark25", Vector.fromList ["#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e"]),
    ("dark26", Vector.fromList ["#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e", "#e6ab02"]),
    ("dark27", Vector.fromList ["#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e", "#e6ab02", "#a6761d"]),
    ("dark28", Vector.fromList ["#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e", "#e6ab02", "#a6761d", "#666666"]),
    ("gnbu3", Vector.fromList ["#e0f3db", "#a8ddb5", "#43a2ca"]),
    ("gnbu4", Vector.fromList ["#f0f9e8", "#bae4bc", "#7bccc4", "#2b8cbe"]),
    ("gnbu5", Vector.fromList ["#f0f9e8", "#bae4bc", "#7bccc4", "#43a2ca", "#0868ac"]),
    ("gnbu6", Vector.fromList ["#f0f9e8", "#ccebc5", "#a8ddb5", "#7bccc4", "#43a2ca", "#0868ac"]),
    ("gnbu7", Vector.fromList ["#f0f9e8", "#ccebc5", "#a8ddb5", "#7bccc4", "#4eb3d3", "#2b8cbe", "#08589e"]),
    ("gnbu8", Vector.fromList ["#f7fcf0", "#e0f3db", "#ccebc5", "#a8ddb5", "#7bccc4", "#4eb3d3", "#2b8cbe", "#08589e"]),
    ("gnbu9", Vector.fromList ["#f7fcf0", "#e0f3db", "#ccebc5", "#a8ddb5", "#7bccc4", "#4eb3d3", "#2b8cbe", "#0868ac", "#084081"]),
    ("greens3", Vector.fromList ["#e5f5e0", "#a1d99b", "#31a354"]),
    ("greens4", Vector.fromList ["#edf8e9", "#bae4b3", "#74c476", "#238b45"]),
    ("greens5", Vector.fromList ["#edf8e9", "#bae4b3", "#74c476", "#31a354", "#006d2c"]),
    ("greens6", Vector.fromList ["#edf8e9", "#c7e9c0", "#a1d99b", "#74c476", "#31a354", "#006d2c"]),
    ("greens7", Vector.fromList ["#edf8e9", "#c7e9c0", "#a1d99b", "#74c476", "#41ab5d", "#238b45", "#005a32"]),
    ("greens8", Vector.fromList ["#f7fcf5", "#e5f5e0", "#c7e9c0", "#a1d99b", "#74c476", "#41ab5d", "#238b45", "#005a32"]),
    ("greens9", Vector.fromList ["#f7fcf5", "#e5f5e0", "#c7e9c0", "#a1d99b", "#74c476", "#41ab5d", "#238b45", "#006d2c", "#00441b"]),
    ("greys3", Vector.fromList ["#f0f0f0", "#bdbdbd", "#636363"]),
    ("greys4", Vector.fromList ["#f7f7f7", "#cccccc", "#969696", "#525252"]),
    ("greys5", Vector.fromList ["#f7f7f7", "#cccccc", "#969696", "#636363", "#252525"]),
    ("greys6", Vector.fromList ["#f7f7f7", "#d9d9d9", "#bdbdbd", "#969696", "#636363", "#252525"]),
    ("greys7", Vector.fromList ["#f7f7f7", "#d9d9d9", "#bdbdbd", "#969696", "#737373", "#525252", "#252525"]),
    ("greys8", Vector.fromList ["#ffffff", "#f0f0f0", "#d9d9d9", "#bdbdbd", "#969696", "#737373", "#525252", "#252525"]),
    ("greys9", Vector.fromList ["#ffffff", "#f0f0f0", "#d9d9d9", "#bdbdbd", "#969696", "#737373", "#525252", "#252525", "#000000"]),
    ("oranges3", Vector.fromList ["#fee6ce", "#fdae6b", "#e6550d"]),
    ("oranges4", Vector.fromList ["#feedde", "#fdbe85", "#fd8d3c", "#d94701"]),
    ("oranges5", Vector.fromList ["#feedde", "#fdbe85", "#fd8d3c", "#e6550d", "#a63603"]),
    ("oranges6", Vector.fromList ["#feedde", "#fdd0a2", "#fdae6b", "#fd8d3c", "#e6550d", "#a63603"]),
    ("oranges7", Vector.fromList ["#feedde", "#fdd0a2", "#fdae6b", "#fd8d3c", "#f16913", "#d94801", "#8c2d04"]),
    ("oranges8", Vector.fromList ["#fff5eb", "#fee6ce", "#fdd0a2", "#fdae6b", "#fd8d3c", "#f16913", "#d94801", "#8c2d04"]),
    ("oranges9", Vector.fromList ["#fff5eb", "#fee6ce", "#fdd0a2", "#fdae6b", "#fd8d3c", "#f16913", "#d94801", "#a63603", "#7f2704"]),
    ("orrd3", Vector.fromList ["#fee8c8", "#fdbb84", "#e34a33"]),
    ("orrd4", Vector.fromList ["#fef0d9", "#fdcc8a", "#fc8d59", "#d7301f"]),
    ("orrd5", Vector.fromList ["#fef0d9", "#fdcc8a", "#fc8d59", "#e34a33", "#b30000"]),
    ("orrd6", Vector.fromList ["#fef0d9", "#fdd49e", "#fdbb84", "#fc8d59", "#e34a33", "#b30000"]),
    ("orrd7", Vector.fromList ["#fef0d9", "#fdd49e", "#fdbb84", "#fc8d59", "#ef6548", "#d7301f", "#990000"]),
    ("orrd8", Vector.fromList ["#fff7ec", "#fee8c8", "#fdd49e", "#fdbb84", "#fc8d59", "#ef6548", "#d7301f", "#990000"]),
    ("orrd9", Vector.fromList ["#fff7ec", "#fee8c8", "#fdd49e", "#fdbb84", "#fc8d59", "#ef6548", "#d7301f", "#b30000", "#7f0000"]),
    ("paired3", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a"]),
    ("paired4", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c"]),
    ("paired5", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99"]),
    ("paired6", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c"]),
    ("paired7", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c", "#fdbf6f"]),
    ("paired8", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c", "#fdbf6f", "#ff7f00"]),
    ("paired9", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c", "#fdbf6f", "#ff7f00", "#cab2d6"]),
    ("paired10", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c", "#fdbf6f", "#ff7f00", "#cab2d6", "#6a3d9a"]),
    ("paired11", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c", "#fdbf6f", "#ff7f00", "#cab2d6", "#6a3d9a", "#ffff99"]),
    ("paired12", Vector.fromList ["#a6cee3", "#1f78b4", "#b2df8a", "#33a02c", "#fb9a99", "#e31a1c", "#fdbf6f", "#ff7f00", "#cab2d6", "#6a3d9a", "#ffff99", "#b15928"]),
    ("pastel13", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5"]),
    ("pastel14", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5", "#decbe4"]),
    ("pastel15", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5", "#decbe4", "#fed9a6"]),
    ("pastel16", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5", "#decbe4", "#fed9a6", "#ffffcc"]),
    ("pastel17", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5", "#decbe4", "#fed9a6", "#ffffcc", "#e5d8bd"]),
    ("pastel18", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5", "#decbe4", "#fed9a6", "#ffffcc", "#e5d8bd", "#fddaec"]),
    ("pastel19", Vector.fromList ["#fbb4ae", "#b3cde3", "#ccebc5", "#decbe4", "#fed9a6", "#ffffcc", "#e5d8bd", "#fddaec", "#f2f2f2"]),
    ("pastel23", Vector.fromList ["#b3e2cd", "#fdcdac", "#cbd5e8"]),
    ("pastel24", Vector.fromList ["#b3e2cd", "#fdcdac", "#cbd5e8", "#f4cae4"]),
    ("pastel25", Vector.fromList ["#b3e2cd", "#fdcdac", "#cbd5e8", "#f4cae4", "#e6f5c9"]),
    ("pastel26", Vector.fromList ["#b3e2cd", "#fdcdac", "#cbd5e8", "#f4cae4", "#e6f5c9", "#fff2ae"]),
    ("pastel27", Vector.fromList ["#b3e2cd", "#fdcdac", "#cbd5e8", "#f4cae4", "#e6f5c9", "#fff2ae", "#f1e2cc"]),
    ("pastel28", Vector.fromList ["#b3e2cd", "#fdcdac", "#cbd5e8", "#f4cae4", "#e6f5c9", "#fff2ae", "#f1e2cc", "#cccccc"]),
    ("piyg3", Vector.fromList ["#e9a3c9", "#f7f7f7", "#a1d76a"]),
    ("piyg4", Vector.fromList ["#d01c8b", "#f1b6da", "#b8e186", "#4dac26"]),
    ("piyg5", Vector.fromList ["#d01c8b", "#f1b6da", "#f7f7f7", "#b8e186", "#4dac26"]),
    ("piyg6", Vector.fromList ["#c51b7d", "#e9a3c9", "#fde0ef", "#e6f5d0", "#a1d76a", "#4d9221"]),
    ("piyg7", Vector.fromList ["#c51b7d", "#e9a3c9", "#fde0ef", "#f7f7f7", "#e6f5d0", "#a1d76a", "#4d9221"]),
    ("piyg8", Vector.fromList ["#c51b7d", "#de77ae", "#f1b6da", "#fde0ef", "#e6f5d0", "#b8e186", "#7fbc41", "#4d9221"]),
    ("piyg9", Vector.fromList ["#c51b7d", "#de77ae", "#f1b6da", "#fde0ef", "#f7f7f7", "#e6f5d0", "#b8e186", "#7fbc41", "#4d9221"]),
    ("piyg10", Vector.fromList ["#8e0152", "#c51b7d", "#de77ae", "#f1b6da", "#fde0ef", "#e6f5d0", "#b8e186", "#7fbc41", "#4d9221", "#276419"]),
    ("piyg11", Vector.fromList ["#8e0152", "#c51b7d", "#de77ae", "#f1b6da", "#fde0ef", "#f7f7f7", "#e6f5d0", "#b8e186", "#7fbc41", "#4d9221", "#276419"]),
    ("prgn3", Vector.fromList ["#af8dc3", "#f7f7f7", "#7fbf7b"]),
    ("prgn4", Vector.fromList ["#7b3294", "#c2a5cf", "#a6dba0", "#008837"]),
    ("prgn5", Vector.fromList ["#7b3294", "#c2a5cf", "#f7f7f7", "#a6dba0", "#008837"]),
    ("prgn6", Vector.fromList ["#762a83", "#af8dc3", "#e7d4e8", "#d9f0d3", "#7fbf7b", "#1b7837"]),
    ("prgn7", Vector.fromList ["#762a83", "#af8dc3", "#e7d4e8", "#f7f7f7", "#d9f0d3", "#7fbf7b", "#1b7837"]),
    ("prgn8", Vector.fromList ["#762a83", "#9970ab", "#c2a5cf", "#e7d4e8", "#d9f0d3", "#a6dba0", "#5aae61", "#1b7837"]),
    ("prgn9", Vector.fromList ["#762a83", "#9970ab", "#c2a5cf", "#e7d4e8", "#f7f7f7", "#d9f0d3", "#a6dba0", "#5aae61", "#1b7837"]),
    ("prgn10", Vector.fromList ["#40004b", "#762a83", "#9970ab", "#c2a5cf", "#e7d4e8", "#d9f0d3", "#a6dba0", "#5aae61", "#1b7837", "#00441b"]),
    ("prgn11", Vector.fromList ["#40004b", "#762a83", "#9970ab", "#c2a5cf", "#e7d4e8", "#f7f7f7", "#d9f0d3", "#a6dba0", "#5aae61", "#1b7837", "#00441b"]),
    ("pubu3", Vector.fromList ["#ece7f2", "#a6bddb", "#2b8cbe"]),
    ("pubu4", Vector.fromList ["#f1eef6", "#bdc9e1", "#74a9cf", "#0570b0"]),
    ("pubu5", Vector.fromList ["#f1eef6", "#bdc9e1", "#74a9cf", "#2b8cbe", "#045a8d"]),
    ("pubu6", Vector.fromList ["#f1eef6", "#d0d1e6", "#a6bddb", "#74a9cf", "#2b8cbe", "#045a8d"]),
    ("pubu7", Vector.fromList ["#f1eef6", "#d0d1e6", "#a6bddb", "#74a9cf", "#3690c0", "#0570b0", "#034e7b"]),
    ("pubu8", Vector.fromList ["#fff7fb", "#ece7f2", "#d0d1e6", "#a6bddb", "#74a9cf", "#3690c0", "#0570b0", "#034e7b"]),
    ("pubu9", Vector.fromList ["#fff7fb", "#ece7f2", "#d0d1e6", "#a6bddb", "#74a9cf", "#3690c0", "#0570b0", "#045a8d", "#023858"]),
    ("pubugn3", Vector.fromList ["#ece2f0", "#a6bddb", "#1c9099"]),
    ("pubugn4", Vector.fromList ["#f6eff7", "#bdc9e1", "#67a9cf", "#02818a"]),
    ("pubugn5", Vector.fromList ["#f6eff7", "#bdc9e1", "#67a9cf", "#1c9099", "#016c59"]),
    ("pubugn6", Vector.fromList ["#f6eff7", "#d0d1e6", "#a6bddb", "#67a9cf", "#1c9099", "#016c59"]),
    ("pubugn7", Vector.fromList ["#f6eff7", "#d0d1e6", "#a6bddb", "#67a9cf", "#3690c0", "#02818a", "#016450"]),
    ("pubugn8", Vector.fromList ["#fff7fb", "#ece2f0", "#d0d1e6", "#a6bddb", "#67a9cf", "#3690c0", "#02818a", "#016450"]),
    ("pubugn9", Vector.fromList ["#fff7fb", "#ece2f0", "#d0d1e6", "#a6bddb", "#67a9cf", "#3690c0", "#02818a", "#016c59", "#014636"]),
    ("puor3", Vector.fromList ["#f1a340", "#f7f7f7", "#998ec3"]),
    ("puor4", Vector.fromList ["#e66101", "#fdb863", "#b2abd2", "#5e3c99"]),
    ("puor5", Vector.fromList ["#e66101", "#fdb863", "#f7f7f7", "#b2abd2", "#5e3c99"]),
    ("puor6", Vector.fromList ["#b35806", "#f1a340", "#fee0b6", "#d8daeb", "#998ec3", "#542788"]),
    ("puor7", Vector.fromList ["#b35806", "#f1a340", "#fee0b6", "#f7f7f7", "#d8daeb", "#998ec3", "#542788"]),
    ("puor8", Vector.fromList ["#b35806", "#e08214", "#fdb863", "#fee0b6", "#d8daeb", "#b2abd2", "#8073ac", "#542788"]),
    ("puor9", Vector.fromList ["#b35806", "#e08214", "#fdb863", "#fee0b6", "#f7f7f7", "#d8daeb", "#b2abd2", "#8073ac", "#542788"]),
    ("puor10", Vector.fromList ["#7f3b08", "#b35806", "#e08214", "#fdb863", "#fee0b6", "#d8daeb", "#b2abd2", "#8073ac", "#542788", "#2d004b"]),
    ("puor11", Vector.fromList ["#7f3b08", "#b35806", "#e08214", "#fdb863", "#fee0b6", "#f7f7f7", "#d8daeb", "#b2abd2", "#8073ac", "#542788", "#2d004b"]),
    ("purd3", Vector.fromList ["#e7e1ef", "#c994c7", "#dd1c77"]),
    ("purd4", Vector.fromList ["#f1eef6", "#d7b5d8", "#df65b0", "#ce1256"]),
    ("purd5", Vector.fromList ["#f1eef6", "#d7b5d8", "#df65b0", "#dd1c77", "#980043"]),
    ("purd6", Vector.fromList ["#f1eef6", "#d4b9da", "#c994c7", "#df65b0", "#dd1c77", "#980043"]),
    ("purd7", Vector.fromList ["#f1eef6", "#d4b9da", "#c994c7", "#df65b0", "#e7298a", "#ce1256", "#91003f"]),
    ("purd8", Vector.fromList ["#f7f4f9", "#e7e1ef", "#d4b9da", "#c994c7", "#df65b0", "#e7298a", "#ce1256", "#91003f"]),
    ("purd9", Vector.fromList ["#f7f4f9", "#e7e1ef", "#d4b9da", "#c994c7", "#df65b0", "#e7298a", "#ce1256", "#980043", "#67001f"]),
    ("purples3", Vector.fromList ["#efedf5", "#bcbddc", "#756bb1"]),
    ("purples4", Vector.fromList ["#f2f0f7", "#cbc9e2", "#9e9ac8", "#6a51a3"]),
    ("purples5", Vector.fromList ["#f2f0f7", "#cbc9e2", "#9e9ac8", "#756bb1", "#54278f"]),
    ("purples6", Vector.fromList ["#f2f0f7", "#dadaeb", "#bcbddc", "#9e9ac8", "#756bb1", "#54278f"]),
    ("purples7", Vector.fromList ["#f2f0f7", "#dadaeb", "#bcbddc", "#9e9ac8", "#807dba", "#6a51a3", "#4a1486"]),
    ("purples8", Vector.fromList ["#fcfbfd", "#efedf5", "#dadaeb", "#bcbddc", "#9e9ac8", "#807dba", "#6a51a3", "#4a1486"]),
    ("purples9", Vector.fromList ["#fcfbfd", "#efedf5", "#dadaeb", "#bcbddc", "#9e9ac8", "#807dba", "#6a51a3", "#54278f", "#3f007d"]),
    ("rdbu3", Vector.fromList ["#ef8a62", "#f7f7f7", "#67a9cf"]),
    ("rdbu4", Vector.fromList ["#ca0020", "#f4a582", "#92c5de", "#0571b0"]),
    ("rdbu5", Vector.fromList ["#ca0020", "#f4a582", "#f7f7f7", "#92c5de", "#0571b0"]),
    ("rdbu6", Vector.fromList ["#b2182b", "#ef8a62", "#fddbc7", "#d1e5f0", "#67a9cf", "#2166ac"]),
    ("rdbu7", Vector.fromList ["#b2182b", "#ef8a62", "#fddbc7", "#f7f7f7", "#d1e5f0", "#67a9cf", "#2166ac"]),
    ("rdbu8", Vector.fromList ["#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#d1e5f0", "#92c5de", "#4393c3", "#2166ac"]),
    ("rdbu9", Vector.fromList ["#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#f7f7f7", "#d1e5f0", "#92c5de", "#4393c3", "#2166ac"]),
    ("rdbu10", Vector.fromList ["#67001f", "#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#d1e5f0", "#92c5de", "#4393c3", "#2166ac", "#053061"]),
    ("rdbu11", Vector.fromList ["#67001f", "#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#f7f7f7", "#d1e5f0", "#92c5de", "#4393c3", "#2166ac", "#053061"]),
    ("rdgy3", Vector.fromList ["#ef8a62", "#ffffff", "#999999"]),
    ("rdgy4", Vector.fromList ["#ca0020", "#f4a582", "#bababa", "#404040"]),
    ("rdgy5", Vector.fromList ["#ca0020", "#f4a582", "#ffffff", "#bababa", "#404040"]),
    ("rdgy6", Vector.fromList ["#b2182b", "#ef8a62", "#fddbc7", "#e0e0e0", "#999999", "#4d4d4d"]),
    ("rdgy7", Vector.fromList ["#b2182b", "#ef8a62", "#fddbc7", "#ffffff", "#e0e0e0", "#999999", "#4d4d4d"]),
    ("rdgy8", Vector.fromList ["#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#e0e0e0", "#bababa", "#878787", "#4d4d4d"]),
    ("rdgy9", Vector.fromList ["#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#ffffff", "#e0e0e0", "#bababa", "#878787", "#4d4d4d"]),
    ("rdgy10", Vector.fromList ["#67001f", "#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#e0e0e0", "#bababa", "#878787", "#4d4d4d", "#1a1a1a"]),
    ("rdgy11", Vector.fromList ["#67001f", "#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#ffffff", "#e0e0e0", "#bababa", "#878787", "#4d4d4d", "#1a1a1a"]),
    ("rdpu3", Vector.fromList ["#fde0dd", "#fa9fb5", "#c51b8a"]),
    ("rdpu4", Vector.fromList ["#feebe2", "#fbb4b9", "#f768a1", "#ae017e"]),
    ("rdpu5", Vector.fromList ["#feebe2", "#fbb4b9", "#f768a1", "#c51b8a", "#7a0177"]),
    ("rdpu6", Vector.fromList ["#feebe2", "#fcc5c0", "#fa9fb5", "#f768a1", "#c51b8a", "#7a0177"]),
    ("rdpu7", Vector.fromList ["#feebe2", "#fcc5c0", "#fa9fb5", "#f768a1", "#dd3497", "#ae017e", "#7a0177"]),
    ("rdpu8", Vector.fromList ["#fff7f3", "#fde0dd", "#fcc5c0", "#fa9fb5", "#f768a1", "#dd3497", "#ae017e", "#7a0177"]),
    ("rdpu9", Vector.fromList ["#fff7f3", "#fde0dd", "#fcc5c0", "#fa9fb5", "#f768a1", "#dd3497", "#ae017e", "#7a0177", "#49006a"]),
    ("rdylbu3", Vector.fromList ["#fc8d59", "#ffffbf", "#91bfdb"]),
    ("rdylbu4", Vector.fromList ["#d7191c", "#fdae61", "#abd9e9", "#2c7bb6"]),
    ("rdylbu5", Vector.fromList ["#d7191c", "#fdae61", "#ffffbf", "#abd9e9", "#2c7bb6"]),
    ("rdylbu6", Vector.fromList ["#d73027", "#fc8d59", "#fee090", "#e0f3f8", "#91bfdb", "#4575b4"]),
    ("rdylbu7", Vector.fromList ["#d73027", "#fc8d59", "#fee090", "#ffffbf", "#e0f3f8", "#91bfdb", "#4575b4"]),
    ("rdylbu8", Vector.fromList ["#d73027", "#f46d43", "#fdae61", "#fee090", "#e0f3f8", "#abd9e9", "#74add1", "#4575b4"]),
    ("rdylbu9", Vector.fromList ["#d73027", "#f46d43", "#fdae61", "#fee090", "#ffffbf", "#e0f3f8", "#abd9e9", "#74add1", "#4575b4"]),
    ("rdylbu10", Vector.fromList ["#a50026", "#d73027", "#f46d43", "#fdae61", "#fee090", "#e0f3f8", "#abd9e9", "#74add1", "#4575b4", "#313695"]),
    ("rdylbu11", Vector.fromList ["#a50026", "#d73027", "#f46d43", "#fdae61", "#fee090", "#ffffbf", "#e0f3f8", "#abd9e9", "#74add1", "#4575b4", "#313695"]),
    ("rdylgn3", Vector.fromList ["#fc8d59", "#ffffbf", "#91cf60"]),
    ("rdylgn4", Vector.fromList ["#d7191c", "#fdae61", "#a6d96a", "#1a9641"]),
    ("rdylgn5", Vector.fromList ["#d7191c", "#fdae61", "#ffffbf", "#a6d96a", "#1a9641"]),
    ("rdylgn6", Vector.fromList ["#d73027", "#fc8d59", "#fee08b", "#d9ef8b", "#91cf60", "#1a9850"]),
    ("rdylgn7", Vector.fromList ["#d73027", "#fc8d59", "#fee08b", "#ffffbf", "#d9ef8b", "#91cf60", "#1a9850"]),
    ("rdylgn8", Vector.fromList ["#d73027", "#f46d43", "#fdae61", "#fee08b", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850"]),
    ("rdylgn9", Vector.fromList ["#d73027", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850"]),
    ("rdylgn10", Vector.fromList ["#a50026", "#d73027", "#f46d43", "#fdae61", "#fee08b", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850", "#006837"]),
    ("rdylgn11", Vector.fromList ["#a50026", "#d73027", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#d9ef8b", "#a6d96a", "#66bd63", "#1a9850", "#006837"]),
    ("reds3", Vector.fromList ["#fee0d2", "#fc9272", "#de2d26"]),
    ("reds4", Vector.fromList ["#fee5d9", "#fcae91", "#fb6a4a", "#cb181d"]),
    ("reds5", Vector.fromList ["#fee5d9", "#fcae91", "#fb6a4a", "#de2d26", "#a50f15"]),
    ("reds6", Vector.fromList ["#fee5d9", "#fcbba1", "#fc9272", "#fb6a4a", "#de2d26", "#a50f15"]),
    ("reds7", Vector.fromList ["#fee5d9", "#fcbba1", "#fc9272", "#fb6a4a", "#ef3b2c", "#cb181d", "#99000d"]),
    ("reds8", Vector.fromList ["#fff5f0", "#fee0d2", "#fcbba1", "#fc9272", "#fb6a4a", "#ef3b2c", "#cb181d", "#99000d"]),
    ("reds9", Vector.fromList ["#fff5f0", "#fee0d2", "#fcbba1", "#fc9272", "#fb6a4a", "#ef3b2c", "#cb181d", "#a50f15", "#67000d"]),
    ("set13", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a"]),
    ("set14", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3"]),
    ("set15", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3", "#ff7f00"]),
    ("set16", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3", "#ff7f00", "#ffff33"]),
    ("set17", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3", "#ff7f00", "#ffff33", "#a65628"]),
    ("set18", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3", "#ff7f00", "#ffff33", "#a65628", "#f781bf"]),
    ("set19", Vector.fromList ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3", "#ff7f00", "#ffff33", "#a65628", "#f781bf", "#999999"]),
    ("set23", Vector.fromList ["#66c2a5", "#fc8d62", "#8da0cb"]),
    ("set24", Vector.fromList ["#66c2a5", "#fc8d62", "#8da0cb", "#e78ac3"]),
    ("set25", Vector.fromList ["#66c2a5", "#fc8d62", "#8da0cb", "#e78ac3", "#a6d854"]),
    ("set26", Vector.fromList ["#66c2a5", "#fc8d62", "#8da0cb", "#e78ac3", "#a6d854", "#ffd92f"]),
    ("set27", Vector.fromList ["#66c2a5", "#fc8d62", "#8da0cb", "#e78ac3", "#a6d854", "#ffd92f", "#e5c494"]),
    ("set28", Vector.fromList ["#66c2a5", "#fc8d62", "#8da0cb", "#e78ac3", "#a6d854", "#ffd92f", "#e5c494", "#b3b3b3"]),
    ("set33", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada"]),
    ("set34", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072"]),
    ("set35", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3"]),
    ("set36", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462"]),
    ("set37", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462", "#b3de69"]),
    ("set38", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462", "#b3de69", "#fccde5"]),
    ("set39", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462", "#b3de69", "#fccde5", "#d9d9d9"]),
    ("set310", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462", "#b3de69", "#fccde5", "#d9d9d9", "#bc80bd"]),
    ("set311", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462", "#b3de69", "#fccde5", "#d9d9d9", "#bc80bd", "#ccebc5"]),
    ("set312", Vector.fromList ["#8dd3c7", "#ffffb3", "#bebada", "#fb8072", "#80b1d3", "#fdb462", "#b3de69", "#fccde5", "#d9d9d9", "#bc80bd", "#ccebc5", "#ffed6f"]),
    ("spectral3", Vector.fromList ["#fc8d59", "#ffffbf", "#99d594"]),
    ("spectral4", Vector.fromList ["#d7191c", "#fdae61", "#abdda4", "#2b83ba"]),
    ("spectral5", Vector.fromList ["#d7191c", "#fdae61", "#ffffbf", "#abdda4", "#2b83ba"]),
    ("spectral6", Vector.fromList ["#d53e4f", "#fc8d59", "#fee08b", "#e6f598", "#99d594", "#3288bd"]),
    ("spectral7", Vector.fromList ["#d53e4f", "#fc8d59", "#fee08b", "#ffffbf", "#e6f598", "#99d594", "#3288bd"]),
    ("spectral8", Vector.fromList ["#d53e4f", "#f46d43", "#fdae61", "#fee08b", "#e6f598", "#abdda4", "#66c2a5", "#3288bd"]),
    ("spectral9", Vector.fromList ["#d53e4f", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#e6f598", "#abdda4", "#66c2a5", "#3288bd"]),
    ("spectral10", Vector.fromList ["#9e0142", "#d53e4f", "#f46d43", "#fdae61", "#fee08b", "#e6f598", "#abdda4", "#66c2a5", "#3288bd", "#5e4fa2"]),
    ("spectral11", Vector.fromList ["#9e0142", "#d53e4f", "#f46d43", "#fdae61", "#fee08b", "#ffffbf", "#e6f598", "#abdda4", "#66c2a5", "#3288bd", "#5e4fa2"]),
    ("ylgn3", Vector.fromList ["#f7fcb9", "#addd8e", "#31a354"]),
    ("ylgn4", Vector.fromList ["#ffffcc", "#c2e699", "#78c679", "#238443"]),
    ("ylgn5", Vector.fromList ["#ffffcc", "#c2e699", "#78c679", "#31a354", "#006837"]),
    ("ylgn6", Vector.fromList ["#ffffcc", "#d9f0a3", "#addd8e", "#78c679", "#31a354", "#006837"]),
    ("ylgn7", Vector.fromList ["#ffffcc", "#d9f0a3", "#addd8e", "#78c679", "#41ab5d", "#238443", "#005a32"]),
    ("ylgn8", Vector.fromList ["#ffffe5", "#f7fcb9", "#d9f0a3", "#addd8e", "#78c679", "#41ab5d", "#238443", "#005a32"]),
    ("ylgn9", Vector.fromList ["#ffffe5", "#f7fcb9", "#d9f0a3", "#addd8e", "#78c679", "#41ab5d", "#238443", "#006837", "#004529"]),
    ("ylgnbu3", Vector.fromList ["#edf8b1", "#7fcdbb", "#2c7fb8"]),
    ("ylgnbu4", Vector.fromList ["#ffffcc", "#a1dab4", "#41b6c4", "#225ea8"]),
    ("ylgnbu5", Vector.fromList ["#ffffcc", "#a1dab4", "#41b6c4", "#2c7fb8", "#253494"]),
    ("ylgnbu6", Vector.fromList ["#ffffcc", "#c7e9b4", "#7fcdbb", "#41b6c4", "#2c7fb8", "#253494"]),
    ("ylgnbu7", Vector.fromList ["#ffffcc", "#c7e9b4", "#7fcdbb", "#41b6c4", "#1d91c0", "#225ea8", "#0c2c84"]),
    ("ylgnbu8", Vector.fromList ["#ffffd9", "#edf8b1", "#c7e9b4", "#7fcdbb", "#41b6c4", "#1d91c0", "#225ea8", "#0c2c84"]),
    ("ylgnbu9", Vector.fromList ["#ffffd9", "#edf8b1", "#c7e9b4", "#7fcdbb", "#41b6c4", "#1d91c0", "#225ea8", "#253494", "#081d58"]),
    ("ylorbr3", Vector.fromList ["#fff7bc", "#fec44f", "#d95f0e"]),
    ("ylorbr4", Vector.fromList ["#ffffd4", "#fed98e", "#fe9929", "#cc4c02"]),
    ("ylorbr5", Vector.fromList ["#ffffd4", "#fed98e", "#fe9929", "#d95f0e", "#993404"]),
    ("ylorbr6", Vector.fromList ["#ffffd4", "#fee391", "#fec44f", "#fe9929", "#d95f0e", "#993404"]),
    ("ylorbr7", Vector.fromList ["#ffffd4", "#fee391", "#fec44f", "#fe9929", "#ec7014", "#cc4c02", "#8c2d04"]),
    ("ylorbr8", Vector.fromList ["#ffffe5", "#fff7bc", "#fee391", "#fec44f", "#fe9929", "#ec7014", "#cc4c02", "#8c2d04"]),
    ("ylorbr9", Vector.fromList ["#ffffe5", "#fff7bc", "#fee391", "#fec44f", "#fe9929", "#ec7014", "#cc4c02", "#993404", "#662506"]),
    ("ylorrd3", Vector.fromList ["#ffeda0", "#feb24c", "#f03b20"]),
    ("ylorrd4", Vector.fromList ["#ffffb2", "#fecc5c", "#fd8d3c", "#e31a1c"]),
    ("ylorrd5", Vector.fromList ["#ffffb2", "#fecc5c", "#fd8d3c", "#f03b20", "#bd0026"]),
    ("ylorrd6", Vector.fromList ["#ffffb2", "#fed976", "#feb24c", "#fd8d3c", "#f03b20", "#bd0026"]),
    ("ylorrd7", Vector.fromList ["#ffffb2", "#fed976", "#feb24c", "#fd8d3c", "#fc4e2a", "#e31a1c", "#b10026"]),
    ("ylorrd8", Vector.fromList ["#ffffcc", "#ffeda0", "#fed976", "#feb24c", "#fd8d3c", "#fc4e2a", "#e31a1c", "#b10026"]),
    ("ylorrd9", Vector.fromList ["#ffffcc", "#ffeda0", "#fed976", "#feb24c", "#fd8d3c", "#fc4e2a", "#e31a1c", "#bd0026", "#800026"])
  ]

  val sortedBrewer : (string * string vector) vector =
    VectorSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) brewerSchemes

  fun resolveColorScheme (scheme : string) (idx : int) : Color.t option =
    let
      val key = Ascii.toLower (Ascii.trim scheme)
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, vec) = Vector.sub (sortedBrewer, mid)
          in
            case String.compare (key, k) of
              EQUAL =>
                if idx >= 1 andalso idx <= Vector.length vec then
                  Color.fromHex (Vector.sub (vec, idx - 1))
                else NONE
            | LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
          end
    in
      bsearch (0, Vector.length sortedBrewer - 1)
    end

  fun hsvToColor (hNorm : real, sNorm : real, vNorm : real) : Color.t =
    let
      fun clamp01 x = if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x
      val h = clamp01 hNorm * 360.0
      val s = clamp01 sNorm
      val v = clamp01 vNorm
      val c = v * s
      val x = c * (1.0 - Real.abs (Real.rem (h / 60.0, 2.0) - 1.0))
      val m = v - c
      val (r1, g1, b1) =
        if h < 60.0 then (c, x, 0.0)
        else if h < 120.0 then (x, c, 0.0)
        else if h < 180.0 then (0.0, c, x)
        else if h < 240.0 then (0.0, x, c)
        else if h < 300.0 then (x, 0.0, c)
        else (c, 0.0, x)
    in
      Color.fromSrgb {r = r1 + m, g = g1 + m, b = b1 + m, a = 1.0}
    end

  fun splitTokens (s : string) : string list =
    String.tokens (fn c => Ascii.isSpace c orelse c = #",") s

  fun parseHsv (s : string) : Color.t option =
    case splitTokens s of
      [hs, ss, vs] =>
        (case (parseStrictReal hs, parseStrictReal ss, parseStrictReal vs) of
           (SOME h, SOME sat, SOME v) => SOME (hsvToColor (h, sat, v))
         | _ => NONE)
    | _ => NONE

  fun resolveInScheme (schemeOpt : string option) (rawSpec : string) : Color.t option =
    let
      val spec = Ascii.trim rawSpec
    in
      if spec = "" then NONE
      else if String.sub (spec, 0) = #"#" then
        Color.fromHex spec
      else if String.sub (spec, 0) = #"/" then
        let
          val rest = String.extract (spec, 1, NONE)
        in
          case String.fields (fn c => c = #"/") rest of
            [sch, nm] =>
              let val schL = Ascii.toLower sch
              in
                if schL = "" orelse schL = "x11" then resolveX11 nm
                else if schL = "svg" then Color.named (Ascii.toLower nm)
                else
                  case parseStrictInt nm of
                    SOME idx => resolveColorScheme schL idx
                  | NONE => NONE
              end
          | _ => NONE
        end
      else
        case parseHsv spec of
          SOME c => SOME c
        | NONE =>
            case schemeOpt of
              SOME sch =>
                let val schL = Ascii.toLower (Ascii.trim sch)
                in
                  if schL = "" orelse schL = "x11" then resolveX11 spec
                  else if schL = "svg" then Color.named (Ascii.toLower spec)
                  else
                    case parseStrictInt spec of
                      SOME idx => resolveColorScheme schL idx
                    | NONE => resolveX11 spec
                end
            | NONE => resolveX11 spec
    end

  fun resolveColor schemeOpt spec =
    let
      (* If color list like "red;0.5:blue;0.5", resolve first non-empty entry's color *)
      fun firstNonEmpty [] = spec
        | firstNonEmpty (x :: xs) =
            let val t = Ascii.trim x
            in if t = "" then firstNonEmpty xs else t end
      val entry = firstNonEmpty (String.fields (fn c => c = #":") spec)
      val primary =
        case String.fields (fn c => c = #";") entry of
          first :: _ => first
        | [] => entry
    in
      resolveInScheme schemeOpt primary
    end

  (* ---- Geometry & basic value parsers ---- *)

  fun parseRealStrict (ctx, s) =
    case parseStrictReal s of
      SOME v => v
    | NONE => DotError.fail (DotError.AttrError, "invalid real for " ^ ctx ^ ": '" ^ s ^ "'")

  fun parsePos (s : string) : point2 option =
    let
      val trimmed = Ascii.trim s
      val clean =
        if String.size trimmed > 0 andalso String.sub (trimmed, String.size trimmed - 1) = #"!" then
          String.substring (trimmed, 0, String.size trimmed - 1)
        else trimmed
    in
      case String.fields (fn c => c = #",") clean of
        [xs, ys] =>
          (case (parseStrictReal xs, parseStrictReal ys) of
             (SOME x, SOME y) => SOME {x = x, y = y}
           | _ => NONE)
      | _ => NONE
    end

  fun parseRect (s : string) : rect option =
    case String.fields (fn c => c = #",") (Ascii.trim s) of
      [a, b, c, d] =>
        (case (parseStrictReal a, parseStrictReal b, parseStrictReal c, parseStrictReal d) of
           (SOME llx, SOME lly, SOME urx, SOME ury) =>
             SOME {llx = llx, lly = lly, urx = urx, ury = ury}
         | _ => NONE)
    | _ => NONE

  fun parseMargin (s : string) : (real * real) option =
    case String.fields (fn c => c = #",") (Ascii.trim s) of
      [xs] =>
        (case parseStrictReal xs of
           SOME x => SOME (x, x)
         | NONE => NONE)
    | [xs, ys] =>
        (case (parseStrictReal xs, parseStrictReal ys) of
           (SOME x, SOME y) => SOME (x, y)
         | _ => NONE)
    | _ => NONE

  fun parseSplinePos (s : string) : spline_pos option =
    let
      val toks = String.tokens Ascii.isSpace s
      fun loop ([], sp, ep, pts) =
            if List.null pts andalso not (Option.isSome sp) andalso not (Option.isSome ep) then NONE
            else SOME {startPt = sp, endPt = ep, points = List.rev pts}
        | loop (tok :: rest, sp, ep, pts) =
            if Ascii.startsWith {prefix = "s,", text = tok} then
              case parsePos (String.extract (tok, 2, NONE)) of
                SOME p => loop (rest, SOME p, ep, pts)
              | NONE => NONE
            else if Ascii.startsWith {prefix = "e,", text = tok} then
              case parsePos (String.extract (tok, 2, NONE)) of
                SOME p => loop (rest, sp, SOME p, pts)
              | NONE => NONE
            else
              case parsePos tok of
                SOME p => loop (rest, sp, ep, p :: pts)
              | NONE => NONE
    in
      loop (toks, NONE, NONE, [])
    end

  fun parseBoolStr (ctx, s) =
    case Ascii.toLower (Ascii.trim s) of
      "true" => true
    | "1" => true
    | "yes" => true
    | "false" => false
    | "0" => false
    | "no" => false
    | _ => DotError.fail (DotError.AttrError, "invalid bool for " ^ ctx ^ ": '" ^ s ^ "'")

  fun parseRankdir s =
    case Ascii.toUpper (Ascii.trim s) of
      "TB" => RankTB
    | "BT" => RankBT
    | "LR" => RankLR
    | "RL" => RankRL
    | _ => DotError.fail (DotError.AttrError, "invalid rankdir '" ^ s ^ "'")

  fun parseSplines s =
    case Ascii.toLower (Ascii.trim s) of
      "none" => SplinesNone
    | "" => SplinesNone
    | "false" => SplinesNone
    | "line" => SplinesLine
    | "polyline" => SplinesPolyline
    | "curved" => SplinesCurved
    | "ortho" => SplinesOrtho
    | "spline" => SplinesSpline
    | "true" => SplinesSpline
    | "compound" => SplinesCompound
    | _ => DotError.fail (DotError.AttrError, "invalid splines '" ^ s ^ "'")

  fun parseOverlap s =
    case Ascii.toLower (Ascii.trim s) of
      "true" => OverlapTrue
    | "false" => OverlapFalse
    | "scale" => OverlapScale
    | "prism" => OverlapPrism
    | "voronoi" => OverlapVoronoi
    | "compress" => OverlapCompress
    | other => OverlapCustom other

  fun parseDir s =
    case Ascii.toLower (Ascii.trim s) of
      "forward" => DirForward
    | "back" => DirBack
    | "both" => DirBoth
    | "none" => DirNone
    | _ => DotError.fail (DotError.AttrError, "invalid dir '" ^ s ^ "'")

  fun parseShape s =
    case Ascii.toLower (Ascii.trim s) of
      "box" => ShapeBox | "polygon" => ShapePolygon | "ellipse" => ShapeEllipse
    | "oval" => ShapeOval | "circle" => ShapeCircle | "point" => ShapePoint
    | "egg" => ShapeEgg | "triangle" => ShapeTriangle | "plaintext" => ShapePlaintext
    | "plain" => ShapePlain | "diamond" => ShapeDiamond | "trapezium" => ShapeTrapezium
    | "parallelogram" => ShapeParallelogram | "house" => ShapeHouse | "pentagon" => ShapePentagon
    | "hexagon" => ShapeHexagon | "septagon" => ShapeSeptagon | "octagon" => ShapeOctagon
    | "doublecircle" => ShapeDoublecircle | "doubleoctagon" => ShapeDoubleoctagon
    | "tripleoctagon" => ShapeTripleoctagon | "invtriangle" => ShapeInvtriangle
    | "invtrapezium" => ShapeInvtrapezium | "invhouse" => ShapeInvhouse
    | "mdiamond" => ShapeMdiamond | "msquare" => ShapeMsquare | "mcircle" => ShapeMcircle
    | "rect" => ShapeRect | "rectangle" => ShapeRectangle | "square" => ShapeSquare
    | "star" => ShapeStar | "none" => ShapeNone | "underline" => ShapeUnderline
    | "cylinder" => ShapeCylinder | "note" => ShapeNote | "tab" => ShapeTab
    | "folder" => ShapeFolder | "box3d" => ShapeBox3d | "component" => ShapeComponent
    | "record" => ShapeRecord | "Mrecord" => ShapeMrecord | "mrecord" => ShapeMrecord
    | other => ShapeCustom other

  fun parseStyleList s =
    let
      val parts = String.tokens (fn c => c = #"," orelse Ascii.isSpace c) s
      fun one p =
        case Ascii.toLower p of
          "solid" => StyleSolid | "dashed" => StyleDashed | "dotted" => StyleDotted
        | "bold" => StyleBold | "invis" => StyleInvis | "filled" => StyleFilled
        | "striped" => StyleStriped | "wedged" => StyleWedged | "diagonals" => StyleDiagonals
        | "rounded" => StyleRounded | "radial" => StyleRadial | "tapered" => StyleTapered
        | other => StyleCustom other
    in
      List.map one parts
    end

  fun parseLabelId (id : DotAst.id) : label_text =
    case id of
      DotAst.Html s => HtmlLabel (DotHtml.parse s)
    | _ => TextLabel (DotAst.idValue id)

  fun findColorScheme (attrs : DotAst.attr list) : string option =
    List.foldl (fn ({name, value}, acc) =>
      if Ascii.toLower (DotAst.idValue name) = "colorscheme" then SOME (DotAst.idValue value) else acc)
      NONE attrs

  val defaultGraphAttrs : graph_attrs = {
    layout = NONE, rankdir = NONE, splines = NONE, overlap = NONE,
    nodesep = NONE, ranksep = NONE, sep = NONE, pad = NONE, margin = NONE,
    bgcolor = NONE, colorscheme = NONE, fontname = NONE, fontsize = NONE,
    fontcolor = NONE, label = NONE, bb = NONE, lp = NONE,
    compound = NONE, concentrate = NONE, raw = []
  }

  val defaultNodeAttrs : node_attrs = {
    shape = NONE, style = [], color = NONE, fillcolor = NONE, fontcolor = NONE,
    colorscheme = NONE, fontname = NONE, fontsize = NONE, label = NONE,
    pos = NONE, width = NONE, height = NONE, margin = NONE, penwidth = NONE,
    group = NONE, rects = [], raw = []
  }

  val defaultEdgeAttrs : edge_attrs = {
    style = [], color = NONE, fillcolor = NONE, fontcolor = NONE,
    colorscheme = NONE, fontname = NONE, fontsize = NONE, label = NONE,
    headlabel = NONE, taillabel = NONE, xlabel = NONE,
    arrowhead = NONE, arrowtail = NONE, arrowsize = NONE, dir = NONE,
    penwidth = NONE, constraint = NONE, minlen = NONE, weight = NONE,
    lhead = NONE, ltail = NONE, samehead = NONE, sametail = NONE,
    tailport = NONE, headport = NONE, pos = NONE, lp = NONE, raw = []
  }

  val defaultClusterAttrs : cluster_attrs = {
    style = [], color = NONE, fillcolor = NONE, bgcolor = NONE, fontcolor = NONE,
    colorscheme = NONE, fontname = NONE, fontsize = NONE, label = NONE,
    bb = NONE, lp = NONE, pencolor = NONE, penwidth = NONE, raw = []
  }

  fun mergeRaw (base : DotAst.attr list, delta : DotAst.attr list) : DotAst.attr list =
    if List.null delta then base
    else if List.length base + List.length delta <= 16 then
      let
        fun updateOne (a as {name, value = _}, acc) =
          let
            val k = Ascii.toLower (DotAst.idValue name)
            fun rep ([], revAcc) = List.rev (a :: revAcc)
              | rep ((x as {name = xn, ...}) :: xs, revAcc) =
                  if Ascii.toLower (DotAst.idValue xn) = k then
                    List.revAppend (revAcc, a :: xs)
                  else rep (xs, x :: revAcc)
          in
            rep (acc, [])
          end
      in
        List.foldl updateOne base delta
      end
    else
      let
        val tbl : DotAst.attr StringTable.table = StringTable.new (List.length base + List.length delta)
        val order : string list ref = ref []
        fun put (a as {name, value = _}) =
          let val k = Ascii.toLower (DotAst.idValue name)
          in
            (case StringTable.find (tbl, k) of
               SOME _ => ()
             | NONE => order := k :: !order);
            StringTable.insert (tbl, k, a)
          end
        val () = List.app put base
        val () = List.app put delta
      in
        List.mapPartial (fn k => StringTable.find (tbl, k)) (List.rev (!order))
      end

  fun mergeGraphAttrs (base : graph_attrs, delta : DotAst.attr list) : graph_attrs =
    let
      val scheme0 =
        case findColorScheme delta of
          SOME s => SOME s
        | NONE => #colorscheme base
      fun reqColor (ctx, v) =
        case resolveColor scheme0 v of
          SOME c => SOME c
        | NONE => DotError.fail (DotError.AttrError, "unknown color '" ^ v ^ "' for " ^ ctx)
      fun step ({name, value}, ga : graph_attrs) : graph_attrs =
        let
          val k = Ascii.toLower (DotAst.idValue name)
          val v = DotAst.idValue value
        in
          case k of
            "layout" => {layout = SOME v, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "rankdir" => {layout = #layout ga, rankdir = SOME (parseRankdir v), splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "splines" => {layout = #layout ga, rankdir = #rankdir ga, splines = SOME (parseSplines v), overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "overlap" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = SOME (parseOverlap v),
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "nodesep" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = SOME (parseRealStrict ("nodesep", v)), ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "ranksep" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = SOME (parseRealStrict ("ranksep", v)), sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "sep" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = parseMargin v, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "pad" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = parseMargin v, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "margin" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = parseMargin v,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "bgcolor" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = reqColor ("bgcolor", v), colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "colorscheme" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = SOME v, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "fontname" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = SOME v, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "fontsize" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = SOME (parseRealStrict ("fontsize", v)),
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "fontcolor" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = reqColor ("fontcolor", v), label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "label" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = SOME (parseLabelId value), bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "bb" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = parseRect v, lp = #lp ga,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "lp" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = parsePos v,
              compound = #compound ga, concentrate = #concentrate ga, raw = #raw ga}
          | "compound" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = SOME (parseBoolStr ("compound", v)), concentrate = #concentrate ga, raw = #raw ga}
          | "concentrate" => {layout = #layout ga, rankdir = #rankdir ga, splines = #splines ga, overlap = #overlap ga,
              nodesep = #nodesep ga, ranksep = #ranksep ga, sep = #sep ga, pad = #pad ga, margin = #margin ga,
              bgcolor = #bgcolor ga, colorscheme = #colorscheme ga, fontname = #fontname ga, fontsize = #fontsize ga,
              fontcolor = #fontcolor ga, label = #label ga, bb = #bb ga, lp = #lp ga,
              compound = #compound ga, concentrate = SOME (parseBoolStr ("concentrate", v)), raw = #raw ga}
          | _ => ga
        end
      val updated = List.foldl step base delta
    in
      {layout = #layout updated, rankdir = #rankdir updated, splines = #splines updated,
       overlap = #overlap updated, nodesep = #nodesep updated, ranksep = #ranksep updated,
       sep = #sep updated, pad = #pad updated, margin = #margin updated,
       bgcolor = #bgcolor updated, colorscheme = #colorscheme updated,
       fontname = #fontname updated, fontsize = #fontsize updated, fontcolor = #fontcolor updated,
       label = #label updated, bb = #bb updated, lp = #lp updated,
       compound = #compound updated, concentrate = #concentrate updated,
       raw = mergeRaw (#raw base, delta)}
    end

  fun parseGraphAttrs attrs = mergeGraphAttrs (defaultGraphAttrs, attrs)

  fun mergeNodeAttrs (base : node_attrs, delta : DotAst.attr list) : node_attrs =
    let
      val scheme0 =
        case findColorScheme delta of
          SOME s => SOME s
        | NONE => #colorscheme base
      fun reqColor (ctx, v) =
        case resolveColor scheme0 v of
          SOME c => SOME c
        | NONE => DotError.fail (DotError.AttrError, "unknown color '" ^ v ^ "' for " ^ ctx)
      fun parseRects s =
        List.mapPartial parseRect (String.tokens Ascii.isSpace s)
      fun step ({name, value}, na : node_attrs) : node_attrs =
        let
          val k = Ascii.toLower (DotAst.idValue name)
          val v = DotAst.idValue value
        in
          case k of
            "shape" => {shape = SOME (parseShape v), style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "style" => {shape = #shape na, style = parseStyleList v, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "color" => {shape = #shape na, style = #style na, color = reqColor ("color", v), fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "fillcolor" => {shape = #shape na, style = #style na, color = #color na, fillcolor = reqColor ("fillcolor", v),
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "fontcolor" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = reqColor ("fontcolor", v), colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "colorscheme" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = SOME v, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "fontname" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = SOME v, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "fontsize" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = SOME (parseRealStrict ("fontsize", v)),
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "label" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = SOME (parseLabelId value), pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "pos" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = parsePos v, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "width" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = SOME (parseRealStrict ("width", v)), height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "height" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = SOME (parseRealStrict ("height", v)), margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "margin" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = parseMargin v,
              penwidth = #penwidth na, group = #group na, rects = #rects na, raw = #raw na}
          | "penwidth" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = SOME (parseRealStrict ("penwidth", v)), group = #group na, rects = #rects na, raw = #raw na}
          | "group" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = SOME v, rects = #rects na, raw = #raw na}
          | "rects" => {shape = #shape na, style = #style na, color = #color na, fillcolor = #fillcolor na,
              fontcolor = #fontcolor na, colorscheme = #colorscheme na, fontname = #fontname na, fontsize = #fontsize na,
              label = #label na, pos = #pos na, width = #width na, height = #height na, margin = #margin na,
              penwidth = #penwidth na, group = #group na, rects = parseRects v, raw = #raw na}
          | _ => na
        end
      val updated = List.foldl step base delta
    in
      {shape = #shape updated, style = #style updated, color = #color updated,
       fillcolor = #fillcolor updated, fontcolor = #fontcolor updated,
       colorscheme = #colorscheme updated, fontname = #fontname updated,
       fontsize = #fontsize updated, label = #label updated, pos = #pos updated,
       width = #width updated, height = #height updated, margin = #margin updated,
       penwidth = #penwidth updated, group = #group updated, rects = #rects updated,
       raw = mergeRaw (#raw base, delta)}
    end

  fun parseNodeAttrs attrs = mergeNodeAttrs (defaultNodeAttrs, attrs)

  fun mergeEdgeAttrs (base : edge_attrs, delta : DotAst.attr list) : edge_attrs =
    let
      val scheme0 =
        case findColorScheme delta of
          SOME s => SOME s
        | NONE => #colorscheme base
      fun reqColor (ctx, v) =
        case resolveColor scheme0 v of
          SOME c => SOME c
        | NONE => DotError.fail (DotError.AttrError, "unknown color '" ^ v ^ "' for " ^ ctx)
      fun parseIntStrict (ctx, s) =
        case parseStrictInt s of
          SOME n => n
        | NONE => DotError.fail (DotError.AttrError, "invalid int for " ^ ctx ^ ": '" ^ s ^ "'")
      fun step ({name, value}, ea : edge_attrs) : edge_attrs =
        let
          val k = Ascii.toLower (DotAst.idValue name)
          val v = DotAst.idValue value
        in
          case k of
            "style" => {style = parseStyleList v, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "color" => {style = #style ea, color = reqColor ("color", v), fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "fillcolor" => {style = #style ea, color = #color ea, fillcolor = reqColor ("fillcolor", v), fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "fontcolor" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = reqColor ("fontcolor", v),
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "colorscheme" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = SOME v, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "fontname" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = SOME v, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "fontsize" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = SOME (parseRealStrict ("fontsize", v)), label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "label" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = SOME (parseLabelId value),
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "headlabel" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = SOME (parseLabelId value), taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "taillabel" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = SOME (parseLabelId value), xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "xlabel" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = SOME (parseLabelId value),
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "arrowhead" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = SOME v, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "arrowtail" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = SOME v, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "arrowsize" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = SOME (parseRealStrict ("arrowsize", v)), dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "dir" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = SOME (parseDir v),
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "penwidth" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = SOME (parseRealStrict ("penwidth", v)), constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "constraint" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = SOME (parseBoolStr ("constraint", v)), minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "minlen" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = SOME (parseIntStrict ("minlen", v)), weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "weight" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = SOME (parseRealStrict ("weight", v)),
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "lhead" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = SOME v, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "ltail" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = SOME v, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "samehead" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = SOME v, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "sametail" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = SOME v,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "tailport" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = SOME v, headport = #headport ea, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "headport" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = SOME v, pos = #pos ea, lp = #lp ea, raw = #raw ea}
          | "pos" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = parseSplinePos v, lp = #lp ea, raw = #raw ea}
          | "lp" => {style = #style ea, color = #color ea, fillcolor = #fillcolor ea, fontcolor = #fontcolor ea,
              colorscheme = #colorscheme ea, fontname = #fontname ea, fontsize = #fontsize ea, label = #label ea,
              headlabel = #headlabel ea, taillabel = #taillabel ea, xlabel = #xlabel ea,
              arrowhead = #arrowhead ea, arrowtail = #arrowtail ea, arrowsize = #arrowsize ea, dir = #dir ea,
              penwidth = #penwidth ea, constraint = #constraint ea, minlen = #minlen ea, weight = #weight ea,
              lhead = #lhead ea, ltail = #ltail ea, samehead = #samehead ea, sametail = #sametail ea,
              tailport = #tailport ea, headport = #headport ea, pos = #pos ea, lp = parsePos v, raw = #raw ea}
          | _ => ea
        end
      val updated = List.foldl step base delta
    in
      {style = #style updated, color = #color updated, fillcolor = #fillcolor updated,
       fontcolor = #fontcolor updated, colorscheme = #colorscheme updated,
       fontname = #fontname updated, fontsize = #fontsize updated, label = #label updated,
       headlabel = #headlabel updated, taillabel = #taillabel updated, xlabel = #xlabel updated,
       arrowhead = #arrowhead updated, arrowtail = #arrowtail updated, arrowsize = #arrowsize updated,
       dir = #dir updated, penwidth = #penwidth updated, constraint = #constraint updated,
       minlen = #minlen updated, weight = #weight updated, lhead = #lhead updated, ltail = #ltail updated,
       samehead = #samehead updated, sametail = #sametail updated,
       tailport = #tailport updated, headport = #headport updated,
       pos = #pos updated, lp = #lp updated, raw = mergeRaw (#raw base, delta)}
    end

  fun parseEdgeAttrs attrs = mergeEdgeAttrs (defaultEdgeAttrs, attrs)

  fun parseClusterAttrs attrs =
    let
      val scheme0 = findColorScheme attrs
      fun reqColor (ctx, v) =
        case resolveColor scheme0 v of
          SOME c => SOME c
        | NONE => DotError.fail (DotError.AttrError, "unknown color '" ^ v ^ "' for " ^ ctx)
      fun step ({name, value}, ca : cluster_attrs) : cluster_attrs =
        let
          val k = Ascii.toLower (DotAst.idValue name)
          val v = DotAst.idValue value
        in
          case k of
            "style" => {style = parseStyleList v, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "color" => {style = #style ca, color = reqColor ("color", v), fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "fillcolor" => {style = #style ca, color = #color ca, fillcolor = reqColor ("fillcolor", v), bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "bgcolor" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = reqColor ("bgcolor", v),
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "fontcolor" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = reqColor ("fontcolor", v), colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "pencolor" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = reqColor ("pencolor", v), penwidth = #penwidth ca, raw = #raw ca}
          | "colorscheme" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = SOME v, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "fontname" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = SOME v, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "fontsize" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = SOME (parseRealStrict ("fontsize", v)),
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "label" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = SOME (parseLabelId value), bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "bb" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = parseRect v, lp = #lp ca, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "lp" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = parsePos v, pencolor = #pencolor ca, penwidth = #penwidth ca, raw = #raw ca}
          | "penwidth" => {style = #style ca, color = #color ca, fillcolor = #fillcolor ca, bgcolor = #bgcolor ca,
              fontcolor = #fontcolor ca, colorscheme = #colorscheme ca, fontname = #fontname ca, fontsize = #fontsize ca,
              label = #label ca, bb = #bb ca, lp = #lp ca, pencolor = #pencolor ca, penwidth = SOME (parseRealStrict ("penwidth", v)), raw = #raw ca}
          | _ => ca
        end
      val updated = List.foldl step defaultClusterAttrs attrs
    in
      {style = #style updated, color = #color updated, fillcolor = #fillcolor updated,
       bgcolor = #bgcolor updated, fontcolor = #fontcolor updated,
       colorscheme = #colorscheme updated, fontname = #fontname updated,
       fontsize = #fontsize updated, label = #label updated,
       bb = #bb updated, lp = #lp updated, pencolor = #pencolor updated,
       penwidth = #penwidth updated, raw = attrs}
    end

  (* ---- Encoding back to DotAst.attr list ---- *)

  fun fmtReal x =
    let
      val s = Real.toString x
      val n = String.size s
      fun fix i acc =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (s, i)
          in fix (i + 1) ((if c = #"~" then "-" else String.str c) :: acc) end
    in
      fix 0 []
    end

  fun shapeToStr ShapeBox = "box"
    | shapeToStr ShapePolygon = "polygon"
    | shapeToStr ShapeEllipse = "ellipse"
    | shapeToStr ShapeOval = "oval"
    | shapeToStr ShapeCircle = "circle"
    | shapeToStr ShapePoint = "point"
    | shapeToStr ShapeEgg = "egg"
    | shapeToStr ShapeTriangle = "triangle"
    | shapeToStr ShapePlaintext = "plaintext"
    | shapeToStr ShapePlain = "plain"
    | shapeToStr ShapeDiamond = "diamond"
    | shapeToStr ShapeTrapezium = "trapezium"
    | shapeToStr ShapeParallelogram = "parallelogram"
    | shapeToStr ShapeHouse = "house"
    | shapeToStr ShapePentagon = "pentagon"
    | shapeToStr ShapeHexagon = "hexagon"
    | shapeToStr ShapeSeptagon = "septagon"
    | shapeToStr ShapeOctagon = "octagon"
    | shapeToStr ShapeDoublecircle = "doublecircle"
    | shapeToStr ShapeDoubleoctagon = "doubleoctagon"
    | shapeToStr ShapeTripleoctagon = "tripleoctagon"
    | shapeToStr ShapeInvtriangle = "invtriangle"
    | shapeToStr ShapeInvtrapezium = "invtrapezium"
    | shapeToStr ShapeInvhouse = "invhouse"
    | shapeToStr ShapeMdiamond = "mdiamond"
    | shapeToStr ShapeMsquare = "msquare"
    | shapeToStr ShapeMcircle = "mcircle"
    | shapeToStr ShapeRect = "rect"
    | shapeToStr ShapeRectangle = "rectangle"
    | shapeToStr ShapeSquare = "square"
    | shapeToStr ShapeStar = "star"
    | shapeToStr ShapeNone = "none"
    | shapeToStr ShapeUnderline = "underline"
    | shapeToStr ShapeCylinder = "cylinder"
    | shapeToStr ShapeNote = "note"
    | shapeToStr ShapeTab = "tab"
    | shapeToStr ShapeFolder = "folder"
    | shapeToStr ShapeBox3d = "box3d"
    | shapeToStr ShapeComponent = "component"
    | shapeToStr ShapeRecord = "record"
    | shapeToStr ShapeMrecord = "Mrecord"
    | shapeToStr (ShapeCustom s) = s

  fun styleToStr StyleSolid = "solid"
    | styleToStr StyleDashed = "dashed"
    | styleToStr StyleDotted = "dotted"
    | styleToStr StyleBold = "bold"
    | styleToStr StyleInvis = "invis"
    | styleToStr StyleFilled = "filled"
    | styleToStr StyleStriped = "striped"
    | styleToStr StyleWedged = "wedged"
    | styleToStr StyleDiagonals = "diagonals"
    | styleToStr StyleRounded = "rounded"
    | styleToStr StyleRadial = "radial"
    | styleToStr StyleTapered = "tapered"
    | styleToStr (StyleCustom s) = s

  fun labelToId (TextLabel s) = DotAst.Quoted s
    | labelToId (HtmlLabel h) = DotAst.Html (DotHtml.toString h)

  fun fmtPt ({x, y} : point2) = fmtReal x ^ "," ^ fmtReal y
  fun fmtRect ({llx, lly, urx, ury} : rect) =
    fmtReal llx ^ "," ^ fmtReal lly ^ "," ^ fmtReal urx ^ "," ^ fmtReal ury

  fun fmtSpline ({startPt, endPt, points} : spline_pos) =
    let
      val parts =
        (case startPt of SOME p => ["s," ^ fmtPt p] | NONE => [])
        @ (case endPt of SOME p => ["e," ^ fmtPt p] | NONE => [])
        @ List.map fmtPt points
    in
      String.concatWith " " parts
    end

  fun fmtInt (n : int) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Int.toString n)

  fun fmtPair (x : real, y : real) : string = fmtReal x ^ "," ^ fmtReal y

  fun overlapToStr OverlapTrue = "true"
    | overlapToStr OverlapFalse = "false"
    | overlapToStr OverlapScale = "scale"
    | overlapToStr OverlapPrism = "prism"
    | overlapToStr OverlapVoronoi = "voronoi"
    | overlapToStr OverlapCompress = "compress"
    | overlapToStr (OverlapCustom s) = s

  fun graphAttrsToAst (ga : graph_attrs) : DotAst.attr list =
    if not (List.null (#raw ga)) then #raw ga
    else
      let
        fun add (k, SOME v, acc) = DotAst.attr (k, v) :: acc
          | add (_, NONE, acc) = acc
        val a0 = []
        val a1 = add ("layout", Option.map DotAst.Ident (#layout ga), a0)
        val a2 = add ("rankdir", Option.map (fn r => DotAst.Ident (case r of RankTB => "TB" | RankBT => "BT" | RankLR => "LR" | RankRL => "RL")) (#rankdir ga), a1)
        val a3 = add ("splines", Option.map (fn s => DotAst.Ident (case s of SplinesNone => "none" | SplinesLine => "line" | SplinesPolyline => "polyline" | SplinesCurved => "curved" | SplinesOrtho => "ortho" | SplinesSpline => "true" | SplinesCompound => "compound")) (#splines ga), a2)
        val a4 = add ("overlap", Option.map (DotAst.Ident o overlapToStr) (#overlap ga), a3)
        val a5 = add ("nodesep", Option.map (DotAst.Numeral o fmtReal) (#nodesep ga), a4)
        val a6 = add ("ranksep", Option.map (DotAst.Numeral o fmtReal) (#ranksep ga), a5)
        val a7 = add ("sep", Option.map (DotAst.Quoted o fmtPair) (#sep ga), a6)
        val a8 = add ("pad", Option.map (DotAst.Quoted o fmtPair) (#pad ga), a7)
        val a9 = add ("margin", Option.map (DotAst.Quoted o fmtPair) (#margin ga), a8)
        val a10 = add ("bgcolor", Option.map (DotAst.Quoted o Color.toHex) (#bgcolor ga), a9)
        val a11 = add ("colorscheme", Option.map DotAst.Quoted (#colorscheme ga), a10)
        val a12 = add ("fontname", Option.map DotAst.Quoted (#fontname ga), a11)
        val a13 = add ("fontsize", Option.map (DotAst.Numeral o fmtReal) (#fontsize ga), a12)
        val a14 = add ("fontcolor", Option.map (DotAst.Quoted o Color.toHex) (#fontcolor ga), a13)
        val a15 = add ("label", Option.map labelToId (#label ga), a14)
        val a16 = add ("bb", Option.map (DotAst.Quoted o fmtRect) (#bb ga), a15)
        val a17 = add ("lp", Option.map (DotAst.Quoted o fmtPt) (#lp ga), a16)
        val a18 = add ("compound", Option.map (fn b => DotAst.Ident (if b then "true" else "false")) (#compound ga), a17)
        val a19 = add ("concentrate", Option.map (fn b => DotAst.Ident (if b then "true" else "false")) (#concentrate ga), a18)
      in
        List.rev a19
      end

  fun nodeAttrsToAst (na : node_attrs) : DotAst.attr list =
    if not (List.null (#raw na)) then #raw na
    else
      let
        fun add (k, SOME v, acc) = DotAst.attr (k, v) :: acc
          | add (_, NONE, acc) = acc
        val a0 = []
        val a1 = add ("label", Option.map labelToId (#label na), a0)
        val a2 = add ("shape", Option.map (DotAst.Ident o shapeToStr) (#shape na), a1)
        val a3 =
          if List.null (#style na) then a2
          else DotAst.attr ("style", DotAst.Quoted (String.concatWith "," (List.map styleToStr (#style na)))) :: a2
        val a4 = add ("color", Option.map (DotAst.Quoted o Color.toHex) (#color na), a3)
        val a5 = add ("fillcolor", Option.map (DotAst.Quoted o Color.toHex) (#fillcolor na), a4)
        val a6 = add ("fontcolor", Option.map (DotAst.Quoted o Color.toHex) (#fontcolor na), a5)
        val a7 = add ("colorscheme", Option.map DotAst.Quoted (#colorscheme na), a6)
        val a8 = add ("fontname", Option.map DotAst.Quoted (#fontname na), a7)
        val a9 = add ("fontsize", Option.map (DotAst.Numeral o fmtReal) (#fontsize na), a8)
        val a10 = add ("pos", Option.map (DotAst.Quoted o fmtPt) (#pos na), a9)
        val a11 = add ("width", Option.map (DotAst.Numeral o fmtReal) (#width na), a10)
        val a12 = add ("height", Option.map (DotAst.Numeral o fmtReal) (#height na), a11)
        val a13 = add ("margin", Option.map (DotAst.Quoted o fmtPair) (#margin na), a12)
        val a14 = add ("penwidth", Option.map (DotAst.Numeral o fmtReal) (#penwidth na), a13)
        val a15 = add ("group", Option.map DotAst.Quoted (#group na), a14)
        val a16 =
          if List.null (#rects na) then a15
          else DotAst.attr ("rects", DotAst.Quoted (String.concatWith " " (List.map fmtRect (#rects na)))) :: a15
      in
        List.rev a16
      end

  fun edgeAttrsToAst (ea : edge_attrs) : DotAst.attr list =
    if not (List.null (#raw ea)) then #raw ea
    else
      let
        fun add (k, SOME v, acc) = DotAst.attr (k, v) :: acc
          | add (_, NONE, acc) = acc
        val a0 = []
        val a1 = add ("label", Option.map labelToId (#label ea), a0)
        val a2 = add ("headlabel", Option.map labelToId (#headlabel ea), a1)
        val a3 = add ("taillabel", Option.map labelToId (#taillabel ea), a2)
        val a4 = add ("xlabel", Option.map labelToId (#xlabel ea), a3)
        val a5 =
          if List.null (#style ea) then a4
          else DotAst.attr ("style", DotAst.Quoted (String.concatWith "," (List.map styleToStr (#style ea)))) :: a4
        val a6 = add ("color", Option.map (DotAst.Quoted o Color.toHex) (#color ea), a5)
        val a7 = add ("fillcolor", Option.map (DotAst.Quoted o Color.toHex) (#fillcolor ea), a6)
        val a8 = add ("fontcolor", Option.map (DotAst.Quoted o Color.toHex) (#fontcolor ea), a7)
        val a9 = add ("colorscheme", Option.map DotAst.Quoted (#colorscheme ea), a8)
        val a10 = add ("fontname", Option.map DotAst.Quoted (#fontname ea), a9)
        val a11 = add ("fontsize", Option.map (DotAst.Numeral o fmtReal) (#fontsize ea), a10)
        val a12 = add ("arrowhead", Option.map DotAst.Ident (#arrowhead ea), a11)
        val a13 = add ("arrowtail", Option.map DotAst.Ident (#arrowtail ea), a12)
        val a14 = add ("arrowsize", Option.map (DotAst.Numeral o fmtReal) (#arrowsize ea), a13)
        val a15 = add ("dir", Option.map (fn d => DotAst.Ident (case d of DirForward => "forward" | DirBack => "back" | DirBoth => "both" | DirNone => "none")) (#dir ea), a14)
        val a16 = add ("penwidth", Option.map (DotAst.Numeral o fmtReal) (#penwidth ea), a15)
        val a17 = add ("constraint", Option.map (fn b => DotAst.Ident (if b then "true" else "false")) (#constraint ea), a16)
        val a18 = add ("minlen", Option.map (DotAst.Numeral o fmtInt) (#minlen ea), a17)
        val a19 = add ("weight", Option.map (DotAst.Numeral o fmtReal) (#weight ea), a18)
        val a20 = add ("lhead", Option.map DotAst.Quoted (#lhead ea), a19)
        val a21 = add ("ltail", Option.map DotAst.Quoted (#ltail ea), a20)
        val a22 = add ("samehead", Option.map DotAst.Quoted (#samehead ea), a21)
        val a23 = add ("sametail", Option.map DotAst.Quoted (#sametail ea), a22)
        val a24 = add ("tailport", Option.map DotAst.Quoted (#tailport ea), a23)
        val a25 = add ("headport", Option.map DotAst.Quoted (#headport ea), a24)
        val a26 = add ("pos", Option.map (DotAst.Quoted o fmtSpline) (#pos ea), a25)
        val a27 = add ("lp", Option.map (DotAst.Quoted o fmtPt) (#lp ea), a26)
      in
        List.rev a27
      end

  fun clusterAttrsToAst (ca : cluster_attrs) : DotAst.attr list =
    if not (List.null (#raw ca)) then #raw ca
    else
      let
        fun add (k, SOME v, acc) = DotAst.attr (k, v) :: acc
          | add (_, NONE, acc) = acc
        val a0 = []
        val a1 = add ("label", Option.map labelToId (#label ca), a0)
        val a2 =
          if List.null (#style ca) then a1
          else DotAst.attr ("style", DotAst.Quoted (String.concatWith "," (List.map styleToStr (#style ca)))) :: a1
        val a3 = add ("color", Option.map (DotAst.Quoted o Color.toHex) (#color ca), a2)
        val a4 = add ("fillcolor", Option.map (DotAst.Quoted o Color.toHex) (#fillcolor ca), a3)
        val a5 = add ("bgcolor", Option.map (DotAst.Quoted o Color.toHex) (#bgcolor ca), a4)
        val a6 = add ("fontcolor", Option.map (DotAst.Quoted o Color.toHex) (#fontcolor ca), a5)
        val a7 = add ("colorscheme", Option.map DotAst.Quoted (#colorscheme ca), a6)
        val a8 = add ("fontname", Option.map DotAst.Quoted (#fontname ca), a7)
        val a9 = add ("fontsize", Option.map (DotAst.Numeral o fmtReal) (#fontsize ca), a8)
        val a10 = add ("bb", Option.map (DotAst.Quoted o fmtRect) (#bb ca), a9)
        val a11 = add ("lp", Option.map (DotAst.Quoted o fmtPt) (#lp ca), a10)
        val a12 = add ("pencolor", Option.map (DotAst.Quoted o Color.toHex) (#pencolor ca), a11)
        val a13 = add ("penwidth", Option.map (DotAst.Numeral o fmtReal) (#penwidth ca), a12)
      in
        List.rev a13
      end

  fun expandLabel {label, nodeName, edgeName, graphName, tailName, headName} =
    let
      val n = String.size label
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (label, i)
          in
            if c = #"\\" andalso i + 1 < n then
              let val d = String.sub (label, i + 1)
              in
                case d of
                  #"N" => (CharBuf.pushString (buf, nodeName); loop (i + 2))
                | #"E" => (CharBuf.pushString (buf, edgeName); loop (i + 2))
                | #"G" => (CharBuf.pushString (buf, graphName); loop (i + 2))
                | #"T" => (CharBuf.pushString (buf, tailName); loop (i + 2))
                | #"H" => (CharBuf.pushString (buf, headName); loop (i + 2))
                | #"L" => (CharBuf.pushString (buf, label); loop (i + 2))
                | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (i + 2))
                | #"\"" => (CharBuf.pushChar (buf, #"\""); loop (i + 2))
                | _ => (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, d); loop (i + 2))
              end
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end
end
