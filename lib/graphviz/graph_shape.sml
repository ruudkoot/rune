(* Complete vector node-shape catalog supporting Graphviz polygons,
   synthetic-biology glyphs, flowchart and UML symbols, DrawTable-backed
   records, custom DrawPath/Draw.node shapes, and exact ray clipping.

   Implements: GRAPH_SHAPE *)
structure GraphShape :> GRAPH_SHAPE =
struct
  structure G = Geom2d
  structure P = DrawPath

  datatype t =
      Box
    | Ellipse
    | Circle
    | Diamond
    | Triangle
    | Pentagon
    | Hexagon
    | Septagon
    | Octagon
    | Parallelogram
    | Trapezium
    | House
    | InvHouse
    | InvTriangle
    | Star
    | DoubleCircle
    | DoubleOctagon
    | TripleOctagon
    | MDiamond
    | MSquare
    | MCircle
    | Plaintext
    | Plain
    | Point
    | Egg
    | Cylinder
    | Note
    | Tab
    | Folder
    | Box3d
    | Component
    | Promoter
    | Cds
    | Terminator
    | Utr
    | PrimerSite
    | RestrictionSite
    | FivePOverhang
    | ThreePOverhang
    | NOverhang
    | Assembly
    | Signature
    | Insulator
    | RiboSite
    | RnaStab
    | ProteaseSite
    | ProteinStab
    | RPromoter
    | RArrow
    | LArrow
    | LPromoter
    | Record
    | MRecord
    | UmlClass
    | FlowchartProcess
    | FlowchartDecision
    | FlowchartIo
    | FlowchartDb
    | RoundedBox
    | Stadium
    | Pill
    | Polygon of {
        sides : int,
        skew : real,
        distortion : real,
        orientationDeg : real,
        peripheries : int
      }
    | CustomContours of G.segment list list
    | CustomDraw of {
        bounds : G.box,
        node : Draw.node,
        contours : G.segment list list
      }

  val allNamedShapes : (string * t) list = [
    ("box", Box),
    ("ellipse", Ellipse),
    ("circle", Circle),
    ("diamond", Diamond),
    ("triangle", Triangle),
    ("pentagon", Pentagon),
    ("hexagon", Hexagon),
    ("septagon", Septagon),
    ("octagon", Octagon),
    ("parallelogram", Parallelogram),
    ("trapezium", Trapezium),
    ("house", House),
    ("invhouse", InvHouse),
    ("invtriangle", InvTriangle),
    ("star", Star),
    ("doublecircle", DoubleCircle),
    ("doubleoctagon", DoubleOctagon),
    ("tripleoctagon", TripleOctagon),
    ("Mdiamond", MDiamond),
    ("Msquare", MSquare),
    ("Mcircle", MCircle),
    ("plaintext", Plaintext),
    ("plain", Plain),
    ("point", Point),
    ("egg", Egg),
    ("cylinder", Cylinder),
    ("note", Note),
    ("tab", Tab),
    ("folder", Folder),
    ("box3d", Box3d),
    ("component", Component),
    ("promoter", Promoter),
    ("cds", Cds),
    ("terminator", Terminator),
    ("utr", Utr),
    ("primersite", PrimerSite),
    ("restrictionsite", RestrictionSite),
    ("fivepoverhang", FivePOverhang),
    ("threepoverhang", ThreePOverhang),
    ("noverhang", NOverhang),
    ("assembly", Assembly),
    ("signature", Signature),
    ("insulator", Insulator),
    ("ribosite", RiboSite),
    ("rnastab", RnaStab),
    ("proteasesite", ProteaseSite),
    ("proteinstab", ProteinStab),
    ("rpromoter", RPromoter),
    ("rarrow", RArrow),
    ("larrow", LArrow),
    ("lpromoter", LPromoter),
    ("record", Record),
    ("Mrecord", MRecord),
    ("umlClass", UmlClass),
    ("flowchartProcess", FlowchartProcess),
    ("flowchartDecision", FlowchartDecision),
    ("flowchartIo", FlowchartIo),
    ("flowchartDb", FlowchartDb),
    ("roundedBox", RoundedBox),
    ("stadium", Stadium),
    ("pill", Pill)
  ]

  fun fromName (s : string) : t option =
    case List.find (fn (nm, _) => nm = s) allNamedShapes of
      SOME (_, shp) => SOME shp
    | NONE =>
        (case s of
           "rect" => SOME Box
         | "rectangle" => SOME Box
         | "square" => SOME Box
         | "oval" => SOME Ellipse
         | "none" => SOME Plaintext
         | "polygon" => SOME (Polygon {sides = 4, skew = 0.0, distortion = 0.0, orientationDeg = 0.0, peripheries = 1})
         | _ => NONE)

  fun toName (s : t) : string =
    case s of
      Box => "box"
    | Ellipse => "ellipse"
    | Circle => "circle"
    | Diamond => "diamond"
    | Triangle => "triangle"
    | Pentagon => "pentagon"
    | Hexagon => "hexagon"
    | Septagon => "septagon"
    | Octagon => "octagon"
    | Parallelogram => "parallelogram"
    | Trapezium => "trapezium"
    | House => "house"
    | InvHouse => "invhouse"
    | InvTriangle => "invtriangle"
    | Star => "star"
    | DoubleCircle => "doublecircle"
    | DoubleOctagon => "doubleoctagon"
    | TripleOctagon => "tripleoctagon"
    | MDiamond => "Mdiamond"
    | MSquare => "Msquare"
    | MCircle => "Mcircle"
    | Plaintext => "plaintext"
    | Plain => "plain"
    | Point => "point"
    | Egg => "egg"
    | Cylinder => "cylinder"
    | Note => "note"
    | Tab => "tab"
    | Folder => "folder"
    | Box3d => "box3d"
    | Component => "component"
    | Promoter => "promoter"
    | Cds => "cds"
    | Terminator => "terminator"
    | Utr => "utr"
    | PrimerSite => "primersite"
    | RestrictionSite => "restrictionsite"
    | FivePOverhang => "fivepoverhang"
    | ThreePOverhang => "threepoverhang"
    | NOverhang => "noverhang"
    | Assembly => "assembly"
    | Signature => "signature"
    | Insulator => "insulator"
    | RiboSite => "ribosite"
    | RnaStab => "rnastab"
    | ProteaseSite => "proteasesite"
    | ProteinStab => "proteinstab"
    | RPromoter => "rpromoter"
    | RArrow => "rarrow"
    | LArrow => "larrow"
    | LPromoter => "lpromoter"
    | Record => "record"
    | MRecord => "Mrecord"
    | UmlClass => "umlClass"
    | FlowchartProcess => "flowchartProcess"
    | FlowchartDecision => "flowchartDecision"
    | FlowchartIo => "flowchartIo"
    | FlowchartDb => "flowchartDb"
    | RoundedBox => "roundedBox"
    | Stadium => "stadium"
    | Pill => "pill"
    | Polygon _ => "polygon"
    | CustomContours _ => "custom"
    | CustomDraw _ => "custom"

  fun customPath (cs : G.segment list list) : t =
    CustomContours cs

  fun customNode {node, contours} : t =
    let
      val b =
        case G.contoursBounds contours of
          G.Box bx => bx
        | G.EmptyBox =>
            (case Draw.bounds node of
               G.Box bx => bx
             | G.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 1.0, maxY = 1.0})
    in
      CustomDraw {bounds = b, node = node, contours = contours}
    end

  (* ---- Box geometry helpers ---- *)

  fun isFiniteBox (b : G.box) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)

  fun finiteOr (def : real, x : real) : real =
    if Real.isFinite x then x else def

  fun normalizeBox (b : G.box) : G.box =
    let
      val ax = finiteOr (0.0, #minX b)
      val bx = finiteOr (0.0, #maxX b)
      val ay = finiteOr (0.0, #minY b)
      val by = finiteOr (0.0, #maxY b)
      val x0 = Real.min (ax, bx)
      val x1 = Real.max (ax, bx)
      val y0 = Real.min (ay, by)
      val y1 = Real.max (ay, by)
    in
      {minX = x0, minY = y0, maxX = x1, maxY = y1}
    end

  fun boxMetrics (b0 : G.box) =
    let
      val b = normalizeBox b0
      val cx = 0.5 * #minX b + 0.5 * #maxX b
      val cy = 0.5 * #minY b + 0.5 * #maxY b
      val w = Real.max (1.0e~6, #maxX b - #minX b)
      val h = Real.max (1.0e~6, #maxY b - #minY b)
    in
      {box = b, cx = cx, cy = cy, w = w, h = h, rx = 0.5 * w, ry = 0.5 * h}
    end

  fun relPt (b : G.box, u : real, v : real) : G.point =
    G.pt (#minX b + u * (#maxX b - #minX b),
          #minY b + v * (#maxY b - #minY b))

  fun polyFromRel (b : G.box, pts : (real * real) list) : G.segment list list =
    P.polygon (Vector.fromList (List.map (fn (u, v) => relPt (b, u, v)) pts))

  fun openFromRel (b : G.box, pts : (real * real) list) : G.segment list list =
    P.polyline (Vector.fromList (List.map (fn (u, v) => relPt (b, u, v)) pts))

  val maxPolygonSides = 4096

  fun regularPolygon (b : G.box, sides : int, startAngleDeg : real, skew : real, distortion : real)
      : G.segment list list =
    let
      val k = Int.min (maxPolygonSides, Int.max (3, sides))
      val {cx, cy, rx, ry, ...} = boxMetrics b
      val theta0 = finiteOr (0.0, startAngleDeg) * Math.pi / 180.0
      val sk = finiteOr (0.0, skew)
      val dist = finiteOr (0.0, distortion)
      val step = 2.0 * Math.pi / Real.fromInt k
      fun vert i =
        let
          val ang = theta0 + Real.fromInt i * step
          val ux = Math.cos ang
          val uy = Math.sin ang
          (* Apply Graphviz distortion (horizontal taper with y) and skew (x shift with -y). *)
          val ux' = ux * (1.0 - dist * uy) - sk * uy
        in
          G.pt (cx + rx * ux', cy + ry * uy)
        end
    in
      P.polygon (Vector.tabulate (k, vert))
    end

  fun insetBox (b : G.box, d : real) : G.box =
    let
      val {w, h, ...} = boxMetrics b
      val dClamped = Real.min (d, 0.38 * Real.min (w, h))
    in
      G.padBox (~dClamped) (normalizeBox b)
    end

  fun boxToBoxMatrix (src : G.box, dst : G.box) : G.matrix =
    let
      val s = boxMetrics src
      val d = boxMetrics dst
      val sx = #w d / #w s
      val sy = #h d / #h s
      val tx = #minX (#box d) - sx * #minX (#box s)
      val ty = #minY (#box d) - sy * #minY (#box s)
    in
      {a = sx, b = 0.0, c = 0.0, d = sy, e = tx, f = ty}
    end

  fun starContours (b : G.box) : G.segment list list =
    let
      val {cx, cy, rx, ry, ...} = boxMetrics b
      val innerRatio = 0.38196601125
      val start = ~Math.pi / 2.0
      val step = Math.pi / 5.0
      fun vert i =
        let
          val ang = start + Real.fromInt i * step
          val f = if i mod 2 = 0 then 1.0 else innerRatio
        in
          G.pt (cx + f * rx * Math.cos ang, cy + f * ry * Math.sin ang)
        end
    in
      P.polygon (Vector.tabulate (10, vert))
    end

  fun eggContours (b : G.box) : G.segment list list =
    let
      val {cx, cy, rx, ry, ...} = boxMetrics b
      val topY = cy - ry
      val botY = cy + ry
      val wMid = rx
      val k = 0.5522847498
      val pTop = G.pt (cx, topY)
      val pRight = G.pt (cx + wMid, cy + 0.14 * ry)
      val pBot = G.pt (cx, botY)
      val pLeft = G.pt (cx - wMid, cy + 0.14 * ry)
      val builder =
        P.closePath
          (P.cubicTo (G.pt (cx - wMid, cy - 0.55 * ry), G.pt (cx - 0.55 * wMid, topY), pTop)
            (P.cubicTo (G.pt (cx - k * wMid, botY), G.pt (cx - wMid, cy + 0.65 * ry), pLeft)
              (P.cubicTo (G.pt (cx + wMid, cy + 0.65 * ry), G.pt (cx + k * wMid, botY), pBot)
                (P.cubicTo (G.pt (cx + 0.55 * wMid, topY), G.pt (cx + wMid, cy - 0.55 * ry), pRight)
                  (P.moveTo pTop P.empty)))))
    in
      P.build builder
    end

  fun cylinderOuter (b : G.box) : G.segment list list =
    let
      val {minX, minY, maxX, maxY} = normalizeBox b
      val {rx, h, ...} = boxMetrics b
      val ryCap = Real.min (0.18 * h, 0.28 * rx)
      val yTop = minY + ryCap
      val yBot = maxY - ryCap
      val pLT = G.pt (minX, yTop)
      val pRT = G.pt (maxX, yTop)
      val pRB = G.pt (maxX, yBot)
      val pLB = G.pt (minX, yBot)
      val topArc = G.SegArc {
        from = pLT, rx = rx, ry = ryCap, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = pRT
      }
      val botArc = G.SegArc {
        from = pRB, rx = rx, ry = ryCap, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = pLB
      }
    in
      [[topArc, G.SegLine (pRT, pRB), botArc, G.SegLine (pLB, pLT)]]
    end

  fun cylinderDetail (b : G.box) : G.segment list list =
    let
      val {minX, minY, maxX, maxY} = normalizeBox b
      val {rx, h, ...} = boxMetrics b
      val ryCap = Real.min (0.18 * h, 0.28 * rx)
      val yTop = minY + ryCap
      val _ = maxY
    in
      [[G.SegArc {
          from = G.pt (minX, yTop), rx = rx, ry = ryCap, xAxisRotationDeg = 0.0,
          largeArc = false, sweep = false, to = G.pt (maxX, yTop)
        }]]
    end

  fun squareOrCircleBox (b : G.box) : G.box =
    let
      val {cx, cy, w, h, ...} = boxMetrics b
      val r = 0.5 * Real.min (w, h)
    in
      {minX = cx - r, minY = cy - r, maxX = cx + r, maxY = cy + r}
    end

  fun mDiamondDetail (b : G.box) : G.segment list list =
    let
      val t = 0.16
    in
      openFromRel (b, [(0.5 - t, t), (0.5 + t, t)])
      @ openFromRel (b, [(1.0 - t, 0.5 - t), (1.0 - t, 0.5 + t)])
      @ openFromRel (b, [(0.5 + t, 1.0 - t), (0.5 - t, 1.0 - t)])
      @ openFromRel (b, [(t, 0.5 + t), (t, 0.5 - t)])
    end

  fun mSquareDetail (b : G.box) : G.segment list list =
    let val d = 0.18
    in
      openFromRel (b, [(0.0, d), (d, 0.0)])
      @ openFromRel (b, [(1.0 - d, 0.0), (1.0, d)])
      @ openFromRel (b, [(1.0, 1.0 - d), (1.0 - d, 1.0)])
      @ openFromRel (b, [(d, 1.0), (0.0, 1.0 - d)])
    end

  fun mCircleDetail (b0 : G.box) : G.segment list list =
    let
      val b = squareOrCircleBox b0
      val {cx, cy, rx, ...} = boxMetrics b
      val yFrac = 0.65
      val dx = rx * Math.sqrt (Real.max (0.0, 1.0 - yFrac * yFrac))
      val yOff = rx * yFrac
    in
      [[G.SegLine (G.pt (cx - dx, cy - yOff), G.pt (cx + dx, cy - yOff))],
       [G.SegLine (G.pt (cx - dx, cy + yOff), G.pt (cx + dx, cy + yOff))]]
    end

  fun outerContours (shape : t, rawBox : G.box) : G.segment list list =
    let
      val b = normalizeBox rawBox
      val {cx, cy, rx, ry, w, h, ...} = boxMetrics b
      val rMin = Real.min (rx, ry)
    in
      case shape of
        Box => P.rect b
      | FlowchartProcess => P.rect b
      | Record => P.rect b
      | UmlClass => P.rect b
      | Plaintext => P.rect b
      | Plain => P.rect b
      | RoundedBox =>
          let val r = Real.min (8.0, 0.28 * Real.min (w, h))
          in P.roundedRect (b, r, r) end
      | MRecord =>
          let val r = Real.min (8.0, 0.28 * Real.min (w, h))
          in P.roundedRect (b, r, r) end
      | Stadium => P.roundedRect (b, rMin, rMin)
      | Pill => P.roundedRect (b, rMin, rMin)
      | Ellipse => P.ellipse (G.pt (cx, cy), rx, ry)
      | Circle => P.circle (G.pt (cx, cy), rMin)
      | DoubleCircle => P.circle (G.pt (cx, cy), rMin)
      | MCircle => P.circle (G.pt (cx, cy), rMin)
      | Point => P.circle (G.pt (cx, cy), Real.max (1.5, Real.min (4.0, rMin)))
      | Diamond => polyFromRel (b, [(0.5, 0.0), (1.0, 0.5), (0.5, 1.0), (0.0, 0.5)])
      | FlowchartDecision => polyFromRel (b, [(0.5, 0.0), (1.0, 0.5), (0.5, 1.0), (0.0, 0.5)])
      | MDiamond => polyFromRel (b, [(0.5, 0.0), (1.0, 0.5), (0.5, 1.0), (0.0, 0.5)])
      | MSquare => P.rect b
      | Triangle => polyFromRel (b, [(0.5, 0.0), (1.0, 1.0), (0.0, 1.0)])
      | InvTriangle => polyFromRel (b, [(0.0, 0.0), (1.0, 0.0), (0.5, 1.0)])
      | Pentagon => regularPolygon (b, 5, ~90.0, 0.0, 0.0)
      | Hexagon => regularPolygon (b, 6, 0.0, 0.0, 0.0)
      | Septagon => regularPolygon (b, 7, ~90.0, 0.0, 0.0)
      | Octagon => regularPolygon (b, 8, 22.5, 0.0, 0.0)
      | DoubleOctagon => regularPolygon (b, 8, 22.5, 0.0, 0.0)
      | TripleOctagon => regularPolygon (b, 8, 22.5, 0.0, 0.0)
      | Parallelogram => polyFromRel (b, [(0.18, 0.0), (1.0, 0.0), (0.82, 1.0), (0.0, 1.0)])
      | FlowchartIo => polyFromRel (b, [(0.18, 0.0), (1.0, 0.0), (0.82, 1.0), (0.0, 1.0)])
      | Trapezium => polyFromRel (b, [(0.18, 0.0), (0.82, 0.0), (1.0, 1.0), (0.0, 1.0)])
      | House => polyFromRel (b, [(0.5, 0.0), (1.0, 0.35), (1.0, 1.0), (0.0, 1.0), (0.0, 0.35)])
      | InvHouse => polyFromRel (b, [(0.0, 0.0), (1.0, 0.0), (1.0, 0.65), (0.5, 1.0), (0.0, 0.65)])
      | Star => starContours b
      | Egg => eggContours b
      | Cylinder => cylinderOuter b
      | FlowchartDb => cylinderOuter b
      | Note => polyFromRel (b, [(0.0, 0.0), (0.80, 0.0), (1.0, 0.22), (1.0, 1.0), (0.0, 1.0)])
      | Tab => polyFromRel (b, [(0.0, 0.0), (0.36, 0.0), (0.42, 0.16), (1.0, 0.16), (1.0, 1.0), (0.0, 1.0)])
      | Folder => polyFromRel (b, [(0.0, 0.08), (0.06, 0.0), (0.38, 0.0), (0.44, 0.16), (1.0, 0.16), (1.0, 1.0), (0.0, 1.0)])
      | Box3d => polyFromRel (b, [(0.0, 0.18), (0.16, 0.0), (1.0, 0.0), (1.0, 0.82), (0.84, 1.0), (0.0, 1.0)])
      | Component =>
          polyFromRel (b, [(0.12, 0.0), (1.0, 0.0), (1.0, 1.0), (0.12, 1.0),
                           (0.12, 0.82), (0.0, 0.82), (0.0, 0.62), (0.12, 0.62),
                           (0.12, 0.38), (0.0, 0.38), (0.0, 0.18), (0.12, 0.18)])
      | Cds => polyFromRel (b, [(0.0, 0.12), (0.68, 0.12), (1.0, 0.5), (0.68, 0.88), (0.0, 0.88)])
      | RArrow => polyFromRel (b, [(0.0, 0.28), (0.62, 0.28), (0.62, 0.06), (1.0, 0.5), (0.62, 0.94), (0.62, 0.72), (0.0, 0.72)])
      | LArrow => polyFromRel (b, [(1.0, 0.28), (0.38, 0.28), (0.38, 0.06), (0.0, 0.5), (0.38, 0.94), (0.38, 0.72), (1.0, 0.72)])
      | Promoter =>
          polyFromRel (b, [(0.12, 0.92), (0.12, 0.24), (0.68, 0.24), (0.68, 0.06),
                           (1.0, 0.32), (0.68, 0.58), (0.68, 0.40), (0.28, 0.40), (0.28, 0.92)])
      | RPromoter =>
          polyFromRel (b, [(0.12, 0.92), (0.12, 0.24), (0.68, 0.24), (0.68, 0.06),
                           (1.0, 0.32), (0.68, 0.58), (0.68, 0.40), (0.28, 0.40), (0.28, 0.92)])
      | LPromoter =>
          polyFromRel (b, [(0.88, 0.92), (0.88, 0.24), (0.32, 0.24), (0.32, 0.06),
                           (0.0, 0.32), (0.32, 0.58), (0.32, 0.40), (0.72, 0.40), (0.72, 0.92)])
      | Terminator =>
          polyFromRel (b, [(0.08, 0.08), (0.92, 0.08), (0.92, 0.28), (0.58, 0.28),
                           (0.58, 0.92), (0.42, 0.92), (0.42, 0.28), (0.08, 0.28)])
      | Utr =>
          let
            val {minX, minY, maxX, maxY} = b
            val midX = minX + 0.5 * w
            val rArc = 0.5 * h
            val pTL = G.pt (minX, minY + 0.08 * h)
            val pTR = G.pt (midX, minY + 0.08 * h)
            val pBR = G.pt (midX, maxY - 0.08 * h)
            val pBL = G.pt (minX, maxY - 0.08 * h)
            val arc = G.SegArc {
              from = pTR, rx = maxX - midX, ry = 0.42 * h, xAxisRotationDeg = 0.0,
              largeArc = false, sweep = true, to = pBR
            }
            val _ = rArc
          in
            [[G.SegLine (pTL, pTR), arc, G.SegLine (pBR, pBL), G.SegLine (pBL, pTL)]]
          end
      | PrimerSite =>
          polyFromRel (b, [(0.05, 0.55), (0.68, 0.55), (0.58, 0.20), (1.0, 0.70), (0.05, 0.70)])
      | RestrictionSite =>
          polyFromRel (b, [(0.20, 0.08), (0.80, 0.08), (0.80, 0.24), (0.58, 0.24),
                           (0.58, 0.76), (0.80, 0.76), (0.80, 0.92), (0.20, 0.92),
                           (0.20, 0.76), (0.42, 0.76), (0.42, 0.24), (0.20, 0.24)])
      | FivePOverhang =>
          polyFromRel (b, [(0.0, 0.16), (0.95, 0.16), (0.95, 0.50), (0.50, 0.50), (0.50, 0.84), (0.0, 0.84)])
      | ThreePOverhang =>
          polyFromRel (b, [(0.0, 0.16), (0.50, 0.16), (0.50, 0.50), (0.95, 0.50), (0.95, 0.84), (0.0, 0.84)])
      | NOverhang =>
          polyFromRel (b, [(0.15, 0.16), (0.85, 0.16), (0.85, 0.50), (1.0, 0.50),
                           (1.0, 0.84), (0.0, 0.84), (0.0, 0.50), (0.15, 0.50)])
      | Assembly =>
          polyFromRel (b, [(0.0, 0.18), (0.44, 0.18), (0.50, 0.0), (0.56, 0.18),
                           (1.0, 0.18), (1.0, 0.82), (0.56, 0.82), (0.50, 1.0),
                           (0.44, 0.82), (0.0, 0.82)])
      | Signature => P.rect b
      | Insulator => P.rect b
      | RiboSite =>
          polyFromRel (b, [(0.42, 0.92), (0.42, 0.54), (0.26, 0.42), (0.26, 0.18),
                           (0.42, 0.06), (0.58, 0.06), (0.74, 0.18), (0.74, 0.42),
                           (0.58, 0.54), (0.58, 0.92)])
      | RnaStab =>
          polyFromRel (b, [(0.42, 0.92), (0.42, 0.46), (0.24, 0.34), (0.24, 0.12),
                           (0.76, 0.12), (0.76, 0.34), (0.58, 0.46), (0.58, 0.92)])
      | ProteaseSite =>
          polyFromRel (b, [(0.42, 0.92), (0.42, 0.48), (0.22, 0.28), (0.32, 0.18),
                           (0.50, 0.36), (0.68, 0.18), (0.78, 0.28), (0.58, 0.48), (0.58, 0.92)])
      | ProteinStab =>
          polyFromRel (b, [(0.42, 0.92), (0.42, 0.48), (0.26, 0.36), (0.26, 0.18),
                           (0.40, 0.06), (0.60, 0.06), (0.74, 0.18), (0.74, 0.36),
                           (0.58, 0.48), (0.58, 0.92)])
      | Polygon {sides, skew, distortion, orientationDeg, ...} =>
          regularPolygon (b, sides, orientationDeg, skew, distortion)
      | CustomContours segs =>
          (case G.contoursBounds segs of
             G.EmptyBox => []
           | G.Box srcB => G.transformContours (boxToBoxMatrix (srcB, b), segs))
      | CustomDraw {bounds, contours, ...} =>
          if List.null contours then P.rect b
          else G.transformContours (boxToBoxMatrix (bounds, b), contours)
    end

  fun detailContours (shape : t, rawBox : G.box) : G.segment list list =
    let
      val b = normalizeBox rawBox
      val {cx, cy, rx, ry, w, h, ...} = boxMetrics b
      val rMin = Real.min (rx, ry)
    in
      case shape of
        DoubleCircle =>
          let val gap = Real.min (4.5, 0.22 * rMin)
          in P.circle (G.pt (cx, cy), Real.max (1.0, rMin - gap)) end
      | DoubleOctagon =>
          let val b2 = insetBox (b, Real.min (4.5, 0.15 * Real.min (w, h)))
          in regularPolygon (b2, 8, 22.5, 0.0, 0.0) end
      | TripleOctagon =>
          let
            val m = Real.min (w, h)
            val b2 = insetBox (b, Real.min (4.0, 0.11 * m))
            val b3 = insetBox (b, Real.min (8.0, 0.22 * m))
          in
            regularPolygon (b2, 8, 22.5, 0.0, 0.0)
            @ regularPolygon (b3, 8, 22.5, 0.0, 0.0)
          end
      | MDiamond => mDiamondDetail b
      | MSquare => mSquareDetail b
      | MCircle => mCircleDetail b
      | Cylinder => cylinderDetail b
      | FlowchartDb => cylinderDetail b
      | Note => openFromRel (b, [(0.80, 0.0), (0.80, 0.22), (1.0, 0.22)])
      | Tab => openFromRel (b, [(0.0, 0.16), (0.42, 0.16)])
      | Folder => openFromRel (b, [(0.0, 0.16), (0.44, 0.16)])
      | Box3d =>
          openFromRel (b, [(0.0, 0.18), (0.84, 0.18), (0.84, 1.0)])
          @ openFromRel (b, [(0.84, 0.18), (1.0, 0.0)])
      | Component =>
          openFromRel (b, [(0.12, 0.18), (0.24, 0.18), (0.24, 0.38), (0.12, 0.38)])
          @ openFromRel (b, [(0.12, 0.62), (0.24, 0.62), (0.24, 0.82), (0.12, 0.82)])
      | Signature =>
          openFromRel (b, [(0.15, 0.78), (0.85, 0.78)])
          @ openFromRel (b, [(0.22, 0.25), (0.55, 0.62)])
          @ openFromRel (b, [(0.55, 0.25), (0.22, 0.62)])
      | Insulator =>
          P.rect (insetBox (b, Real.min (4.5, 0.20 * Real.min (w, h))))
      | UmlClass =>
          openFromRel (b, [(0.0, 0.34), (1.0, 0.34)])
          @ openFromRel (b, [(0.0, 0.67), (1.0, 0.67)])
      | Polygon {sides, skew, distortion, orientationDeg, peripheries} =>
          if peripheries <= 1 then []
          else
            let
              val k = Int.min (peripheries, 4)
              val step = Real.min (4.0, 0.25 * Real.min (w, h) / Real.fromInt k)
              fun loop i =
                if i >= k then []
                else
                  let val bi = insetBox (b, Real.fromInt i * step)
                  in regularPolygon (bi, sides, orientationDeg, skew, distortion) @ loop (i + 1) end
            in
              loop 1
            end
      | _ => []
    end

  fun allContours (s : t, b : G.box) : G.segment list list =
    outerContours (s, b) @ detailContours (s, b)

  fun render {shape, box, fill, stroke, strokeStyle} : Draw.node =
    let
      val b = normalizeBox box
    in
      case shape of
        Plaintext => Draw.Empty
      | Plain => Draw.Empty
      | CustomDraw {bounds, node, ...} =>
          Draw.Transform (boxToBoxMatrix (bounds, b), node)
      | _ =>
          let
            val outer = outerContours (shape, b)
            val details = detailContours (shape, b)
            val mainNode =
              case (fill, stroke) of
                (NONE, NONE) => Draw.Empty
              | (SOME f, NONE) => Draw.Fill {contours = outer, rule = Draw.NonZero, paint = f}
              | (NONE, SOME st) => Draw.Stroke {contours = outer, style = strokeStyle, paint = st}
              | (SOME f, SOME st) =>
                  Draw.FillAndStroke {
                    contours = outer, rule = Draw.NonZero,
                    fill = f, style = strokeStyle, stroke = st
                  }
            val detNodes =
              if List.null details then []
              else
                case stroke of
                  SOME st => [Draw.Stroke {contours = details, style = strokeStyle, paint = st}]
                | NONE => []
          in
            case (mainNode, detNodes) of
              (Draw.Empty, []) => Draw.Empty
            | (n, []) => n
            | (Draw.Empty, [d]) => d
            | (n, ds) => Draw.Group (n :: ds)
          end
    end

  fun splitTopLevelBars (s : string) : string list =
    let
      val n = String.size s
      fun go (i, depth, start, acc) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" andalso i + 1 < n then go (i + 2, depth, start, acc)
            else if c = #"{" then go (i + 1, depth + 1, start, acc)
            else if c = #"}" then go (i + 1, Int.max (0, depth - 1), start, acc)
            else if c = #"|" andalso depth = 0 then
              go (i + 1, depth, i + 1, String.substring (s, start, i - start) :: acc)
            else go (i + 1, depth, start, acc)
          end
    in
      go (0, 0, 0, [])
    end

  fun stripOuterBraces (s : string) : string =
    let
      val n = String.size s
    in
      if n >= 2 andalso String.sub (s, 0) = #"{" andalso String.sub (s, n - 1) = #"}" then
        let
          fun enclosesAll (i, depth) =
            if i >= n - 1 then depth = 1
            else
              let val c = String.sub (s, i)
              in
                if c = #"\\" andalso i + 1 < n - 1 then enclosesAll (i + 2, depth)
                else if c = #"{" then enclosesAll (i + 1, depth + 1)
                else if c = #"}" then
                  if depth <= 1 then false
                  else enclosesAll (i + 1, depth - 1)
                else enclosesAll (i + 1, depth)
              end
        in
          if enclosesAll (1, 1) then String.substring (s, 1, n - 2)
          else s
        end
      else s
    end

  fun makeUmlTable (label : string, fill : Color.t option, stroke : Color.t,
                    strokeWidthPt : real, textColor : Color.t) : DrawTable.table =
    let
      val parts = splitTopLevelBars (stripOuterBraces label)
      val nonEmptyParts = if List.null parts then [label] else parts
      fun mkCell (idx, txt) =
        {
          row = idx, col = 0, rowspan = 1, colspan = 1,
          text = txt,
          fontSizePt = NONE,
          textColor = NONE,
          fill = NONE,
          borderWidthPt = SOME strokeWidthPt,
          borderColor = SOME stroke,
          sides = SOME {
            left = false, right = false,
            top = idx > 0, bottom = false
          },
          cornerRadiusPt = 0.0,
          paddingPt = SOME 5.0,
          hAlign = if idx = 0 then DrawTable.Center else DrawTable.Left,
          vAlign = DrawTable.Middle,
          minWidthPt = 40.0,
          minHeightPt = 0.0,
          port = if idx = 0 then SOME "header" else SOME ("compartment" ^ Int.toString idx)
        }
      fun buildCells (_, [], acc) = List.rev acc
        | buildCells (i, x :: xs, acc) = buildCells (i + 1, xs, mkCell (i, x) :: acc)
    in
      {
        cells = buildCells (0, nonEmptyParts, []),
        cellSpacingPt = 0.0,
        paddingPt = 5.0,
        borderWidthPt = strokeWidthPt,
        borderColor = stroke,
        fill = fill,
        cornerRadiusPt = 0.0,
        sides = DrawTable.allSides,
        defaultTextColor = textColor,
        maxCellWidthPt = NONE
      }
    end

  fun layoutTableShape {shape, book, typeface, fontSizePt, label, fill, stroke, strokeWidthPt, textColor} =
    let
      val tbl0 =
        case shape of
          UmlClass => makeUmlTable (label, fill, stroke, strokeWidthPt, textColor)
        | _ =>
            let
              val parsed = DrawTable.parseRecord label
              val cr = case shape of MRecord => 6.0 | _ => 0.0
            in
              {
                cells = #cells parsed,
                cellSpacingPt = 0.0,
                paddingPt = #paddingPt parsed,
                borderWidthPt = strokeWidthPt,
                borderColor = stroke,
                fill = fill,
                cornerRadiusPt = cr,
                sides = DrawTable.allSides,
                defaultTextColor = textColor,
                maxCellWidthPt = NONE
              }
            end
      val res = DrawTable.layout {
        book = book,
        typeface = typeface,
        defaultSizePt = fontSizePt,
        table = tbl0
      }
      val b = #bounds res
      val sz : G.size = {width = #maxX b - #minX b, height = #maxY b - #minY b}
      val cs =
        case shape of
          MRecord => P.roundedRect (b, #cornerRadiusPt tbl0, #cornerRadiusPt tbl0)
        | _ => P.rect b
    in
      {node = #node res, size = sz, contours = cs, ports = #ports res}
    end

  fun safeUnitDir (d : G.vec) : G.vec option =
    if not (Real.isFinite (#dx d) andalso Real.isFinite (#dy d)) then NONE
    else
      let
        val m = Real.max (Real.abs (#dx d), Real.abs (#dy d))
      in
        if not (Real.isFinite m) orelse m <= 1.0e~12 then NONE
        else
          let
            val sx = #dx d / m
            val sy = #dy d / m
            val inv = 1.0 / Math.sqrt (sx * sx + sy * sy)
          in
            if Real.isFinite inv then SOME (G.vec (sx * inv, sy * inv))
            else NONE
          end
      end

  fun clipRay {shape, box, origin, dir} : G.point option =
    if not (isFiniteBox box) orelse not (G.isFinitePoint origin) then NONE
    else
      case safeUnitDir dir of
        NONE => NONE
      | SOME uDir =>
          let
            val b = normalizeBox box
            val cs = outerContours (shape, b)
            val cs' = if List.null cs then P.rect b else cs
          in
            Geom2dMesh.rayIntersectShape {origin = origin, dir = uDir, contours = cs'}
          end

  fun clipEdge {srcShape, srcBox, dstShape, dstBox} : G.point * G.point =
    let
      val cSrc = G.boxCenter (normalizeBox srcBox)
      val cDst = G.boxCenter (normalizeBox dstBox)
    in
      if not (isFiniteBox srcBox) orelse not (isFiniteBox dstBox) then (cSrc, cDst)
      else
        let
          val d = G.subPt (cDst, cSrc)
          val m = Real.max (Real.abs (#dx d), Real.abs (#dy d))
        in
          if not (Real.isFinite m) orelse m <= 1.0e~9 then (cSrc, cDst)
          else
            let
              val pSrc = getOpt (clipRay {shape = srcShape, box = srcBox, origin = cSrc, dir = d}, cSrc)
              val pDst = getOpt (clipRay {shape = dstShape, box = dstBox, origin = cDst, dir = G.negVec d}, cDst)
            in
              (pSrc, pDst)
            end
        end
    end

  fun clipSegmentToShape {shape, box, insidePt, outsidePt} : G.point =
    if not (isFiniteBox box) orelse not (G.isFinitePoint insidePt) orelse not (G.isFinitePoint outsidePt) then
      if G.isFinitePoint insidePt then insidePt else G.boxCenter (normalizeBox box)
    else
      let
        val d = G.subPt (outsidePt, insidePt)
        val m = Real.max (Real.abs (#dx d), Real.abs (#dy d))
      in
        if not (Real.isFinite m) orelse m <= 1.0e~9 then insidePt
        else getOpt (clipRay {shape = shape, box = box, origin = insidePt, dir = d}, insidePt)
      end

  fun containsPoint (shape : t, rawBox : G.box, pt : G.point) : bool =
    if not (isFiniteBox rawBox) orelse not (G.isFinitePoint pt) then false
    else
      let
        val b = normalizeBox rawBox
        val mayExceedBox =
          case shape of
            Polygon {skew, distortion, ...} =>
              Real.!= (finiteOr (0.0, skew), 0.0) orelse Real.!= (finiteOr (0.0, distortion), 0.0)
          | Point => true
          | _ => false
      in
        if not mayExceedBox andalso not (G.containsPoint (b, pt)) then false
        else
          let
            val cs = outerContours (shape, b)
          in
            if List.null cs then G.containsPoint (b, pt)
            else
              let
                val edges = G.flattenContours (0.25, cs)
                val onBoundary = List.exists (fn (p0, p1) => G.pointToSegDistSq (pt, p0, p1) <= 1.0e~12) edges
              in
                onBoundary orelse G.windingNumber (pt, edges) <> 0
              end
          end
      end
end
