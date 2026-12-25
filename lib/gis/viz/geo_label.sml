(* Cartographic label placement: `polylabel` polygon anchors, curved path
   text via `DrawTextPath`, and greedy + simulated-annealing collision-free
   2D label layout with soft text halos (docs/plans/lib/gis.md, M17).

   Implements: GEO_LABEL *)
structure GeoLabel :> GEO_LABEL =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure G2 = Geom2d
  structure DP = DrawPath

  type label_style = {
    fontSizePt : real,
    color : Color.t,
    haloColor : Color.t option,
    haloWidthPt : real,
    typeface : FontBook.typeface_pair option,
    paddingPt : real
  }

  type point_label_req = {
    text : string,
    anchor : G2.point,
    priority : real,
    offsetPt : real,
    style : label_style option
  }

  type placed_label = {
    text : string,
    origin : G2.point,
    anchor : G2.point,
    bbox : G2.box,
    node : Draw.node
  }

  type layout_options = {
    book : FontBook.t,
    theme : VizTheme.t,
    defaultStyle : label_style,
    bounds : G2.box option,
    annealIterations : int,
    seed : Word64.word
  }

  fun defaultStyle (theme : VizTheme.t) : label_style = {
    fontSizePt = #smallSizePt theme,
    color = #foreground theme,
    haloColor = SOME (Color.withAlpha 0.88 (#background theme)),
    haloWidthPt = 1.4,
    typeface = SOME (#typeface theme),
    paddingPt = 1.5
  }

  fun defaultLayoutOptions {book : FontBook.t, theme : VizTheme.t} : layout_options =
    let
      val defaultSeed : Word64.word = 0wx6A09E667F3BCC909
    in
      {
        book = book,
        theme = theme,
        defaultStyle = defaultStyle theme,
        bounds = NONE,
        annealIterations = 240,
        seed = defaultSeed
      }
    end

  fun haloNode {haloColor, haloWidthPt, node} : Draw.node =
    if not (Real.isFinite haloWidthPt) orelse haloWidthPt <= 0.0 then node
    else VizText.haloNode {haloColor = haloColor, haloWidthPt = haloWidthPt, node = node}

  (* ---- Polygon anchors via GeoTopo.polylabel ---- *)

  fun polygonAnchor {tolerance : real, geometry : G.t} : G.coord option =
    if not (Real.isFinite tolerance) orelse tolerance <= 0.0 then
      E.fail (E.InvalidGeometry, "GeoLabel.polygonAnchor: tolerance must be finite and positive")
    else
      case GT.polylabel (tolerance, geometry) of
        SOME c => SOME c
      | NONE =>
          (case #geom geometry of
             G.Polygon _ => GT.pointOnSurface geometry
           | G.MultiPolygon _ => GT.pointOnSurface geometry
           | _ => NONE)

  fun screenPolygonAnchor {tolerancePt : real,
                           exterior : G2.point vector,
                           holes : G2.point vector vector} : G2.point option =
    if not (Real.isFinite tolerancePt) orelse tolerancePt <= 0.0 then
      E.fail (E.InvalidGeometry, "GeoLabel.screenPolygonAnchor: tolerancePt must be finite and positive")
    else if Vector.length exterior < 3 then NONE
    else
      let
        fun closeVec (pts : G2.point vector) : G.coord vector =
          let
            val n = Vector.length pts
          in
            if n = 0 then Vector.fromList []
            else
              let
                val p0 = Vector.sub (pts, 0)
                val pL = Vector.sub (pts, n - 1)
                val isClosed = Real.abs (#x p0 - #x pL) < 1.0e~9 andalso Real.abs (#y p0 - #y pL) < 1.0e~9
                val cs = Vector.map G.fromGeom2dPoint pts
              in
                if isClosed then cs
                else Vector.tabulate (n + 1, fn i =>
                  if i < n then Vector.sub (cs, i) else Vector.sub (cs, 0))
              end
          end
        val polyG = G.polygon {
          exterior = closeVec exterior,
          holes = Vector.map closeVec holes
        }
      in
        Option.map G.toGeom2dPoint (polygonAnchor {tolerance = tolerancePt, geometry = polyG})
      end

  (* ---- Layout helpers ---- *)

  fun effectiveTheme (theme : VizTheme.t, st : label_style) : VizTheme.t =
    case #typeface st of
      NONE => theme
    | SOME tf => {
        name = #name theme,
        background = #background theme,
        surface = #surface theme,
        foreground = #foreground theme,
        mutedForeground = #mutedForeground theme,
        borderColor = #borderColor theme,
        typeface = tf,
        titleSizePt = #titleSizePt theme,
        subtitleSizePt = #subtitleSizePt theme,
        labelSizePt = #labelSizePt theme,
        smallSizePt = #smallSizePt theme,
        palette = #palette theme,
        colormap = #colormap theme,
        divergingColormap = #divergingColormap theme
      }

  fun clampFontSize (st : label_style) : real =
    Real.max (4.0, Real.min (72.0, if Real.isFinite (#fontSizePt st) then #fontSizePt st else 8.0))

  fun layoutPara (book : FontBook.t, theme : VizTheme.t, st : label_style,
                  align : FontLayout.align, text : string) : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = effectiveTheme (theme, st),
      sizePt = clampFontSize st,
      maxWidthPt = NONE,
      align = align,
      tabularNums = true
    } text

  (* 9 candidate placement slots around anchor (0 = TopRight preferred, 8 = Center) *)
  fun makeCandidates (anchor : G2.point, off : real, w : real, h : real, pad : real)
      : VizLabel.candidate vector =
    let
      val ax = #x anchor
      val ay = #y anchor
      val d = Real.max (0.0, off)
      val dDiag = 0.7071 * d
      fun mk (ox, oy, pen) : VizLabel.candidate =
        let
          val b : G2.box = {
            minX = ox - pad,
            minY = oy - pad,
            maxX = ox + w + pad,
            maxY = oy + h + pad
          }
        in
          {origin = G2.pt (ox, oy), bbox = b, penalty = pen}
        end
    in
      Vector.fromList [
        mk (ax + dDiag, ay - h - dDiag, 0.0),          (* 0: TopRight *)
        mk (ax - w - dDiag, ay - h - dDiag, 0.4),      (* 1: TopLeft *)
        mk (ax + dDiag, ay + dDiag, 0.6),              (* 2: BottomRight *)
        mk (ax - w - dDiag, ay + dDiag, 0.9),          (* 3: BottomLeft *)
        mk (ax + d, ay - 0.5 * h, 1.1),                (* 4: MidRight *)
        mk (ax - w - d, ay - 0.5 * h, 1.3),            (* 5: MidLeft *)
        mk (ax - 0.5 * w, ay - h - d, 1.5),            (* 6: TopCenter *)
        mk (ax - 0.5 * w, ay + d, 1.7),                (* 7: BottomCenter *)
        mk (ax - 0.5 * w, ay - 0.5 * h, 2.2)           (* 8: Center *)
      ]
    end

  fun sortByPriorityDesc (items : (int * point_label_req) list) : (int * point_label_req) list =
    ListSort.sort (fn ((idxA, reqA), (idxB, reqB)) =>
      let
        val pa = if Real.isFinite (#priority reqA) then #priority reqA else ~1.0e30
        val pb = if Real.isFinite (#priority reqB) then #priority reqB else ~1.0e30
      in
        case Real.compare (pb, pa) of
          EQUAL => Int.compare (idxA, idxB)
        | ord => ord
      end) items

  fun placeLabels (opts : layout_options) (reqs : point_label_req list)
      : {placed : placed_label list, dropped : point_label_req list, node : Draw.node} =
    if List.null reqs then {placed = [], dropped = [], node = Draw.Empty}
    else
      let
        val indexed = List.tabulate (List.length reqs, fn i => (i, List.nth (reqs, i)))
        val (validIndexed, invalidIndexed) =
          List.partition (fn (_, r) =>
            G2.isFinitePoint (#anchor r) andalso String.size (#text r) > 0) indexed
        val sorted = sortByPriorityDesc validIndexed
        val m = List.length sorted
      in
        if m = 0 then {placed = [], dropped = reqs, node = Draw.Empty}
        else
          let
            val reqVec = Vector.fromList sorted
            val prepared = Vector.map (fn (_, r) =>
              let
                val st = Option.getOpt (#style r, #defaultStyle opts)
                val effTh = effectiveTheme (#theme opts, st)
                val sz = clampFontSize st
                val pad = Real.max (0.0, if Real.isFinite (#paddingPt st) then #paddingPt st else 1.5)
                val para = layoutPara (#book opts, #theme opts, st, FontLayout.AlignLeft, #text r)
                val w = Real.max (1.0, #widthPt para)
                val h = Real.max (1.0, #heightPt para)
                val off = if Real.isFinite (#offsetPt r) then #offsetPt r else 3.0
                val cands = makeCandidates (#anchor r, off, w, h, pad)
              in
                {req = r, style = st, effTheme = effTh, fontSizePt = sz, cands = cands}
              end) reqVec

            val vizItems = Vector.tabulate (m, fn i =>
              let
                val prep = Vector.sub (prepared, i)
                val prio = #priority (#req prep)
              in
                {
                  id = i,
                  priority = if Real.isFinite prio then prio else ~1.0e30,
                  candidates = #cands prep
                } : VizLabel.item
              end)

            val vizOpts : VizLabel.options = {
              obstacles = Vector.fromList [],
              bounds = #bounds opts,
              paddingPt = 0.0,
              annealIterations = #annealIterations opts,
              seed = #seed opts,
              allowDrop = true
            }

            val placements = VizLabel.place vizOpts vizItems
            val placedMask = Array.array (m, false)

            val placed = List.map (fn (pl : VizLabel.placement) =>
              let
                val idx = #id pl
                val () = Array.update (placedMask, idx, true)
                val prep = Vector.sub (prepared, idx)
                val r = #req prep
                val st = #style prep
                val rawNd = VizText.drawText {
                  book = #book opts,
                  theme = #effTheme prep,
                  sizePt = #fontSizePt prep,
                  color = #color st,
                  origin = #origin pl,
                  anchorX = 0.0,
                  anchorY = 0.0,
                  maxWidthPt = NONE,
                  align = FontLayout.AlignLeft,
                  tabularNums = true
                } (#text r)
                val nd =
                  case #haloColor st of
                    NONE => rawNd
                  | SOME hc => haloNode {haloColor = hc, haloWidthPt = #haloWidthPt st, node = rawNd}
              in
                {
                  text = #text r,
                  origin = #origin pl,
                  anchor = #anchor r,
                  bbox = #bbox pl,
                  node = nd
                } : placed_label
              end) placements

            fun collectDropped (i, acc) =
              if i >= m then List.rev acc
              else if Array.sub (placedMask, i) then collectDropped (i + 1, acc)
              else collectDropped (i + 1, #req (Vector.sub (prepared, i)) :: acc)

            val dropped = collectDropped (0, []) @ List.map #2 invalidIndexed
            val nodes = List.map #node placed
            val grp =
              case nodes of
                [] => Draw.Empty
              | [single] => single
              | many => Draw.Group many
          in
            {placed = placed, dropped = dropped, node = grp}
          end
      end

  (* ---- Curved river, road, and contour labels via DrawTextPath ---- *)

  fun placeAlongPath {book : FontBook.t,
                      theme : VizTheme.t,
                      path : G2.segment list,
                      text : string,
                      style : label_style,
                      align : FontLayout.align,
                      normalOffsetPt : real,
                      upright : bool} : Draw.node =
    if List.null path orelse String.size text = 0 then Draw.Empty
    else
      let
        val para = layoutPara (book, theme, style, align, text)
        val rawNd = DrawTextPath.placeParagraphAlongPath {
          path = path,
          paragraph = para,
          paint = Draw.Solid (#color style),
          align = align,
          normalOffsetPt = normalOffsetPt,
          upright = upright
        }
      in
        case #haloColor style of
          NONE => rawNd
        | SOME hc => haloNode {haloColor = hc, haloWidthPt = #haloWidthPt style, node = rawNd}
      end

  fun placeAlongPoints {book : FontBook.t,
                        theme : VizTheme.t,
                        points : G2.point vector,
                        text : string,
                        style : label_style,
                        align : FontLayout.align,
                        normalOffsetPt : real,
                        upright : bool} : Draw.node =
    if Vector.length points < 2 orelse String.size text = 0 then Draw.Empty
    else
      let
        val path =
          case DP.polyline points of
            [] => []
          | segs :: _ => segs
      in
        placeAlongPath {
          book = book,
          theme = theme,
          path = path,
          text = text,
          style = style,
          align = align,
          normalOffsetPt = normalOffsetPt,
          upright = upright
        }
      end
end
