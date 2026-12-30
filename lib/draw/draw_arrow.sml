(* Catalog of Graphviz, TikZ, UML, and ER arrowheads, Graphviz arrowhead spec
   parser, and tip-aligned geometric placement with exact shaft trimming. *)

(* Implements: DRAW_ARROW *)
structure DrawArrow :> DRAW_ARROW =
struct
  structure G = Geom2d
  structure P = DrawPath

  datatype primitive =
      ArrowNormal
    | ArrowInv
    | ArrowDot
    | ArrowBox
    | ArrowCrow
    | ArrowDiamond
    | ArrowTee
    | ArrowVee
    | ArrowCurve
    | ArrowIcurve
    | ArrowNone
    | TikzStealth
    | TikzLatex
    | TikzBarbed
    | TikzTo
    | UmlGeneralization
    | UmlComposition
    | UmlAggregation
    | ErOne
    | ErMany
    | ErZeroOrOne
    | ErZeroOrMany

  datatype side = SideBoth | SideLeft | SideRight
  datatype fill_mode = Filled | Open

  type head_part = {
    prim : primitive,
    side : side,
    fill : fill_mode
  }

  type spec = head_part list

  fun asciiLower (s : string) : string =
    String.map (fn c =>
      if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun parseGraphvizSpec (raw : string) : spec =
    let
      val s = asciiLower (trimAscii raw)
      val n = String.size s

      fun matchAt (i : int, p : string) : bool =
        let val m = String.size p
        in
          i + m <= n andalso String.substring (s, i, m) = p
        end

      val shapeTable : (string * primitive * fill_mode option) list = [
        ("invempty", ArrowInv, SOME Open),
        ("diamond", ArrowDiamond, NONE),
        ("icurve", ArrowIcurve, NONE),
        ("normal", ArrowNormal, NONE),
        ("empty", ArrowNormal, SOME Open),
        ("curve", ArrowCurve, NONE),
        ("crow", ArrowCrow, NONE),
        ("none", ArrowNone, NONE),
        ("open", ArrowVee, SOME Open),
        ("inv", ArrowInv, NONE),
        ("dot", ArrowDot, NONE),
        ("box", ArrowBox, NONE),
        ("tee", ArrowTee, NONE),
        ("vee", ArrowVee, NONE)
      ]

      fun findShape (i : int) : (primitive * fill_mode option * int) option =
        let
          fun go [] = NONE
            | go ((nm, pr, fOpt) :: rest) =
                if matchAt (i, nm) then SOME (pr, fOpt, i + String.size nm)
                else go rest
        in
          go shapeTable
        end

      fun parseMods (i : int, f : fill_mode, sd : side) : fill_mode * side * int =
        if i >= n then (f, sd, i)
        else
          case String.sub (s, i) of
            #"o" =>
              if matchAt (i, "open") then (f, sd, i)
              else parseMods (i + 1, Open, sd)
          | #"l" => parseMods (i + 1, f, SideLeft)
          | #"r" => parseMods (i + 1, f, SideRight)
          | _ => (f, sd, i)

      fun parseAll (i : int, count : int, acc : spec) : spec =
        if i >= n orelse count >= 4 then List.rev acc
        else
          let
            val (f0, sd0, j) = parseMods (i, Filled, SideBoth)
          in
            case findShape j of
              SOME (prim, fOverride, nextI) =>
                let
                  val fill = case fOverride of SOME fv => fv | NONE => f0
                  val part : head_part = {prim = prim, side = sd0, fill = fill}
                in
                  parseAll (nextI, count + 1, part :: acc)
                end
            | NONE => List.rev acc
          end
    in
      if n = 0 then [] else parseAll (0, 0, [])
    end

  fun polyNode (fill : fill_mode, pts : G.point list, style : P.stroke_style, color : Color.t)
      : Draw.node =
    let
      val cs = P.polygon (Vector.fromList pts)
    in
      if List.null cs then Draw.Empty
      else
        case fill of
          Filled => Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid color}
        | Open => Draw.Stroke {contours = cs, style = style, paint = Draw.Solid color}
    end

  fun strokeLinesNode (lines : G.point list list, style : P.stroke_style, color : Color.t)
      : Draw.node =
    let
      val cs = List.concat (List.map (fn pts => P.polyline (Vector.fromList pts)) lines)
    in
      if List.null cs then Draw.Empty
      else Draw.Stroke {contours = cs, style = style, paint = Draw.Solid color}
    end

  fun circleSegs (cx : real, cy : real, r : real, sd : side) : G.segment list list =
    let
      val kappa = 4.0 / 3.0 * (Math.sqrt 2.0 - 1.0)
      val k = kappa * r
      val pR = G.pt (cx + r, cy)
      val pB = G.pt (cx, cy + r)
      val pL = G.pt (cx - r, cy)
      val pT = G.pt (cx, cy - r)
      val qTopRight = G.SegCubic (pT, G.pt (cx + k, cy - r), G.pt (cx + r, cy - k), pR)
      val qTopLeft = G.SegCubic (pL, G.pt (cx - r, cy - k), G.pt (cx - k, cy - r), pT)
      val qBotRight = G.SegCubic (pR, G.pt (cx + r, cy + k), G.pt (cx + k, cy + r), pB)
      val qBotLeft = G.SegCubic (pB, G.pt (cx - k, cy + r), G.pt (cx - r, cy + k), pL)
    in
      case sd of
        SideBoth => [[qTopRight, qBotRight, qBotLeft, qTopLeft]]
      | SideLeft => [[qTopLeft, qTopRight, G.SegLine (pR, pL)]]
      | SideRight => [[G.SegLine (pL, pR), qBotRight, qBotLeft]]
    end

  fun arcCupSegs (x0 : real, xMid : real, halfW : real, sd : side) : G.segment list list =
    let
      val pTop = G.pt (x0, ~halfW)
      val pBot = G.pt (x0, halfW)
      val pMid = G.pt (xMid, 0.0)
      val ctrlX = 2.0 * xMid - x0
      val topHalf = G.SegQuad (pTop, G.pt (ctrlX, ~0.5 * halfW), pMid)
      val botHalf = G.SegQuad (pMid, G.pt (ctrlX, 0.5 * halfW), pBot)
    in
      case sd of
        SideBoth => [[topHalf, botHalf]]
      | SideLeft => [[topHalf]]
      | SideRight => [[botHalf]]
    end

  fun placeOnePart (cx : real, sz : real, sw : real, color : Color.t, part : head_part)
      : Draw.node * real =
    let
      val style : P.stroke_style = {
        widthPt = sw,
        cap = P.CapRound,
        join = P.JoinMiter 4.0,
        dash = [],
        dashOffset = 0.0
      }
      val roundStyle : P.stroke_style = {
        widthPt = sw,
        cap = P.CapRound,
        join = P.JoinRound,
        dash = [],
        dashOffset = 0.0
      }
      val sd = #side part
      val fl = #fill part
    in
      case #prim part of
        ArrowNone => (Draw.Empty, 0.0)
      | ArrowNormal =>
          let
            val l = sz
            val w = 0.35 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - l, w)]
              | SideLeft => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - l, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx - l, 0.0), G.pt (cx - l, w)]
          in
            (polyNode (fl, pts, style, color), l)
          end
      | ArrowInv =>
          let
            val l = sz
            val w = 0.35 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, ~w), G.pt (cx, w), G.pt (cx - l, 0.0)]
              | SideLeft => [G.pt (cx, ~w), G.pt (cx, 0.0), G.pt (cx - l, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx, w), G.pt (cx - l, 0.0)]
          in
            (polyNode (fl, pts, style, color), l)
          end
      | ArrowDot =>
          let
            val r = 0.4 * sz
            val cs = circleSegs (cx - r, 0.0, r, sd)
            val node =
              case fl of
                Filled => Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid color}
              | Open => Draw.Stroke {contours = cs, style = roundStyle, paint = Draw.Solid color}
          in
            (node, 2.0 * r)
          end
      | ArrowBox =>
          let
            val l = 0.8 * sz
            val w = 0.4 * sz
            val yMin = case sd of SideRight => 0.0 | _ => ~w
            val yMax = case sd of SideLeft => 0.0 | _ => w
            val cs = P.rect {minX = cx - l, minY = yMin, maxX = cx, maxY = yMax}
            val node =
              case fl of
                Filled => Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid color}
              | Open => Draw.Stroke {contours = cs, style = style, paint = Draw.Solid color}
          in
            (node, l)
          end
      | ArrowCrow =>
          let
            val l = sz
            val w = 0.45 * sz
            val lines =
              case sd of
                SideBoth => [[G.pt (cx, ~w), G.pt (cx - l, 0.0), G.pt (cx, w)]]
              | SideLeft => [[G.pt (cx, ~w), G.pt (cx - l, 0.0)]]
              | SideRight => [[G.pt (cx - l, 0.0), G.pt (cx, w)]]
          in
            (strokeLinesNode (lines, roundStyle, color), l)
          end
      | ArrowDiamond =>
          let
            val l = 1.2 * sz
            val w = 0.45 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, 0.0), G.pt (cx - 0.5 * l, ~w), G.pt (cx - l, 0.0), G.pt (cx - 0.5 * l, w)]
              | SideLeft => [G.pt (cx, 0.0), G.pt (cx - 0.5 * l, ~w), G.pt (cx - l, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx - l, 0.0), G.pt (cx - 0.5 * l, w)]
          in
            (polyNode (fl, pts, style, color), l)
          end
      | ArrowTee =>
          let
            val xBar = cx - 0.2 * sz
            val w = 0.5 * sz
            val y0 = case sd of SideRight => 0.0 | _ => ~w
            val y1 = case sd of SideLeft => 0.0 | _ => w
            val barStyle : P.stroke_style = {
              widthPt = Real.max (sw, 0.14 * sz),
              cap = P.CapButt,
              join = P.JoinMiter 4.0,
              dash = [],
              dashOffset = 0.0
            }
            val barNode = strokeLinesNode ([[G.pt (xBar, y0), G.pt (xBar, y1)]], barStyle, color)
          in
            (barNode, 0.4 * sz)
          end
      | ArrowVee =>
          let
            val l = sz
            val w = 0.42 * sz
            val notch = 0.65 * l
          in
            case fl of
              Filled =>
                let
                  val pts =
                    case sd of
                      SideBoth => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - notch, 0.0), G.pt (cx - l, w)]
                    | SideLeft => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - notch, 0.0)]
                    | SideRight => [G.pt (cx, 0.0), G.pt (cx - notch, 0.0), G.pt (cx - l, w)]
                in
                  (polyNode (Filled, pts, style, color), notch)
                end
            | Open =>
                let
                  val lines =
                    case sd of
                      SideBoth => [[G.pt (cx - l, ~w), G.pt (cx, 0.0), G.pt (cx - l, w)]]
                    | SideLeft => [[G.pt (cx - l, ~w), G.pt (cx, 0.0)]]
                    | SideRight => [[G.pt (cx, 0.0), G.pt (cx - l, w)]]
                in
                  (strokeLinesNode (lines, roundStyle, color), 0.15 * sz)
                end
          end
      | ArrowCurve =>
          let
            val l = 0.42 * sz
            val w = 0.45 * sz
            val cs = arcCupSegs (cx - l, cx, w, sd)
          in
            (Draw.Stroke {contours = cs, style = roundStyle, paint = Draw.Solid color}, l)
          end
      | ArrowIcurve =>
          let
            val l = 0.42 * sz
            val w = 0.45 * sz
            val cs = arcCupSegs (cx, cx - l, w, sd)
          in
            (Draw.Stroke {contours = cs, style = roundStyle, paint = Draw.Solid color}, l)
          end
      | TikzStealth =>
          let
            val l = 1.1 * sz
            val notch = 0.78 * sz
            val w = 0.42 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - notch, 0.0), G.pt (cx - l, w)]
              | SideLeft => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - notch, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx - notch, 0.0), G.pt (cx - l, w)]
          in
            (polyNode (fl, pts, roundStyle, color), notch)
          end
      | TikzLatex =>
          let
            val l = 1.2 * sz
            val back = 1.05 * sz
            val w = 0.40 * sz
            val tip = G.pt (cx, 0.0)
            val topWing = G.pt (cx - l, ~w)
            val botWing = G.pt (cx - l, w)
            val notch = G.pt (cx - back, 0.0)
            val topSide = G.SegCubic (tip, G.pt (cx - 0.35 * l, ~0.08 * w), G.pt (cx - 0.75 * l, ~0.35 * w), topWing)
            val backTop = G.SegLine (topWing, notch)
            val backBot = G.SegLine (notch, botWing)
            val botSide = G.SegCubic (botWing, G.pt (cx - 0.75 * l, 0.35 * w), G.pt (cx - 0.35 * l, 0.08 * w), tip)
            val cs =
              case sd of
                SideBoth => [[topSide, backTop, backBot, botSide]]
              | SideLeft => [[topSide, backTop, G.SegLine (notch, tip)]]
              | SideRight => [[G.SegLine (tip, notch), backBot, botSide]]
            val node =
              case fl of
                Filled => Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid color}
              | Open => Draw.Stroke {contours = cs, style = roundStyle, paint = Draw.Solid color}
          in
            (node, back)
          end
      | TikzBarbed =>
          let
            val l = 0.9 * sz
            val w = 0.45 * sz
            val tip = G.pt (cx, 0.0)
            val topWing = G.pt (cx - l, ~w)
            val botWing = G.pt (cx - l, w)
            val topArc = G.SegQuad (topWing, G.pt (cx - 0.3 * l, ~0.12 * w), tip)
            val botArc = G.SegQuad (tip, G.pt (cx - 0.3 * l, 0.12 * w), botWing)
            val cs =
              case sd of
                SideBoth => [[topArc, botArc]]
              | SideLeft => [[topArc]]
              | SideRight => [[botArc]]
          in
            (Draw.Stroke {contours = cs, style = roundStyle, paint = Draw.Solid color}, 0.1 * sz)
          end
      | TikzTo =>
          let
            val l = 0.65 * sz
            val w = 0.42 * sz
            val tip = G.pt (cx, 0.0)
            val topWing = G.pt (cx - l, ~w)
            val botWing = G.pt (cx - l, w)
            val topArc = G.SegQuad (topWing, G.pt (cx - 0.55 * l, ~0.06 * w), tip)
            val botArc = G.SegQuad (tip, G.pt (cx - 0.55 * l, 0.06 * w), botWing)
            val cs =
              case sd of
                SideBoth => [[topArc, botArc]]
              | SideLeft => [[topArc]]
              | SideRight => [[botArc]]
          in
            (Draw.Stroke {contours = cs, style = roundStyle, paint = Draw.Solid color}, 0.08 * sz)
          end
      | UmlGeneralization =>
          let
            val l = 1.2 * sz
            val w = 0.5 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - l, w)]
              | SideLeft => [G.pt (cx, 0.0), G.pt (cx - l, ~w), G.pt (cx - l, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx - l, 0.0), G.pt (cx - l, w)]
          in
            (polyNode (Open, pts, style, color), l)
          end
      | UmlComposition =>
          let
            val l = 1.4 * sz
            val w = 0.45 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, 0.0), G.pt (cx - 0.5 * l, ~w), G.pt (cx - l, 0.0), G.pt (cx - 0.5 * l, w)]
              | SideLeft => [G.pt (cx, 0.0), G.pt (cx - 0.5 * l, ~w), G.pt (cx - l, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx - l, 0.0), G.pt (cx - 0.5 * l, w)]
          in
            (polyNode (Filled, pts, style, color), l)
          end
      | UmlAggregation =>
          let
            val l = 1.4 * sz
            val w = 0.45 * sz
            val pts =
              case sd of
                SideBoth => [G.pt (cx, 0.0), G.pt (cx - 0.5 * l, ~w), G.pt (cx - l, 0.0), G.pt (cx - 0.5 * l, w)]
              | SideLeft => [G.pt (cx, 0.0), G.pt (cx - 0.5 * l, ~w), G.pt (cx - l, 0.0)]
              | SideRight => [G.pt (cx, 0.0), G.pt (cx - l, 0.0), G.pt (cx - 0.5 * l, w)]
          in
            (polyNode (Open, pts, style, color), l)
          end
      | ErOne =>
          let
            val xBar = cx - 0.35 * sz
            val w = 0.42 * sz
            val y0 = case sd of SideRight => 0.0 | _ => ~w
            val y1 = case sd of SideLeft => 0.0 | _ => w
            val lines = [
              [G.pt (xBar, y0), G.pt (xBar, y1)],
              [G.pt (cx - 0.7 * sz, 0.0), G.pt (cx, 0.0)]
            ]
          in
            (strokeLinesNode (lines, roundStyle, color), 0.7 * sz)
          end
      | ErMany =>
          let
            val l = 0.7 * sz
            val w = 0.45 * sz
            val base = G.pt (cx - l, 0.0)
            val lines =
              case sd of
                SideBoth => [[base, G.pt (cx, ~w)], [base, G.pt (cx, 0.0)], [base, G.pt (cx, w)]]
              | SideLeft => [[base, G.pt (cx, ~w)], [base, G.pt (cx, 0.0)]]
              | SideRight => [[base, G.pt (cx, 0.0)], [base, G.pt (cx, w)]]
          in
            (strokeLinesNode (lines, roundStyle, color), l)
          end
      | ErZeroOrOne =>
          let
            val r = 0.24 * sz
            val circCx = cx - 0.85 * sz
            val xBar = cx - 0.3 * sz
            val w = 0.42 * sz
            val y0 = case sd of SideRight => 0.0 | _ => ~w
            val y1 = case sd of SideLeft => 0.0 | _ => w
            val circCs = circleSegs (circCx, 0.0, r, sd)
            val linesCs = [
              [G.SegLine (G.pt (xBar, y0), G.pt (xBar, y1))],
              [G.SegLine (G.pt (circCx + r, 0.0), G.pt (cx, 0.0))]
            ]
          in
            (Draw.Stroke {contours = circCs @ linesCs, style = roundStyle, paint = Draw.Solid color},
             0.85 * sz + r)
          end
      | ErZeroOrMany =>
          let
            val r = 0.24 * sz
            val circCx = cx - 1.05 * sz
            val forkX = cx - 0.7 * sz
            val w = 0.45 * sz
            val circCs = circleSegs (circCx, 0.0, r, sd)
            val base = G.pt (forkX, 0.0)
            val forkLines =
              case sd of
                SideBoth => [[base, G.pt (cx, ~w)], [base, G.pt (cx, 0.0)], [base, G.pt (cx, w)]]
              | SideLeft => [[base, G.pt (cx, ~w)], [base, G.pt (cx, 0.0)]]
              | SideRight => [[base, G.pt (cx, 0.0)], [base, G.pt (cx, w)]]
            val stem = [G.pt (circCx + r, 0.0), base]
            val lineCs = List.concat (List.map (fn pts => P.polyline (Vector.fromList pts)) (stem :: forkLines))
          in
            (Draw.Stroke {contours = circCs @ lineCs, style = roundStyle, paint = Draw.Solid color},
             1.05 * sz + r)
          end
    end

  fun transformNode (m : G.matrix, n : Draw.node) : Draw.node =
    case n of
      Draw.Empty => Draw.Empty
    | Draw.Fill {contours, rule, paint} =>
        Draw.Fill {contours = G.transformContours (m, contours), rule = rule, paint = paint}
    | Draw.Stroke {contours, style, paint} =>
        Draw.Stroke {contours = G.transformContours (m, contours), style = style, paint = paint}
    | Draw.FillAndStroke {contours, rule, fill, style, stroke} =>
        Draw.FillAndStroke {
          contours = G.transformContours (m, contours),
          rule = rule, fill = fill, style = style, stroke = stroke
        }
    | Draw.Group ns => Draw.Group (List.map (fn c => transformNode (m, c)) ns)
    | other => Draw.Transform (m, other)

  fun takeMax (0, _) = []
    | takeMax (_, []) = []
    | takeMax (k, x :: xs) = x :: takeMax (k - 1, xs)

  fun placeArrow {spec, tip, tangentAngleRad, sizePt, strokeWidthPt, color} =
    if not (G.isFinitePoint tip) orelse not (Real.isFinite tangentAngleRad)
       orelse List.null spec then
      {node = Draw.Empty, trimDistPt = 0.0}
    else
      let
        val sz =
          if Real.isFinite sizePt andalso sizePt > 0.0 andalso Real.isFinite (2.0 * sizePt) then
            sizePt
          else 10.0
        val sw =
          if Real.isFinite strokeWidthPt andalso strokeWidthPt > 0.0
             andalso Real.isFinite (2.0 * strokeWidthPt) then
            strokeWidthPt
          else 1.0
        fun step ([], cx, accNodes) = (List.rev accNodes, Real.max (0.0, ~cx))
          | step (part :: rest, cx, accNodes) =
              let
                val (nd, adv) = placeOnePart (cx, sz, sw, color, part)
                val acc' = case nd of Draw.Empty => accNodes | _ => nd :: accNodes
              in
                step (rest, cx - adv, acc')
              end
        val (localNodes, trimDist) = step (takeMax (4, spec), 0.0, [])
        val m = G.mul (G.translate (#x tip, #y tip), G.rotateRad tangentAngleRad)
        val combined =
          case localNodes of
            [] => Draw.Empty
          | [single] => transformNode (m, single)
          | many => transformNode (m, Draw.Group many)
      in
        {node = combined, trimDistPt = trimDist}
      end
end
