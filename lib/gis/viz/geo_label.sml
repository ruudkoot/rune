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
    else Draw.labelHalo {haloColor = haloColor, haloWidthPt = haloWidthPt, node = node}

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

  fun layoutPara (book : FontBook.t, theme : VizTheme.t, st : label_style,
                  align : FontLayout.align, text : string) : FontLayout.paragraph =
    let
      val sz = Real.max (4.0, Real.min (72.0, if Real.isFinite (#fontSizePt st) then #fontSizePt st else 8.0))
      val tf = Option.getOpt (#typeface st, #typeface theme)
      val opts : FontLayout.paragraph_options = {
        book = book,
        typeface = tf,
        sizePt = sz,
        maxWidthPt = NONE,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = align,
        tabularNums = true
      }
    in
      FontLayout.layoutParagraph opts text
      handle _ => {lines = [], widthPt = 0.0, heightPt = sz, firstBaselineYPt = sz * 0.8}
    end

  fun boxesOverlap (a : G2.box, b : G2.box) : bool =
    #minX a < #maxX b andalso #maxX a > #minX b
    andalso #minY a < #maxY b andalso #maxY a > #minY b

  fun overlapArea (a : G2.box, b : G2.box) : real =
    let
      val ox = Real.min (#maxX a, #maxX b) - Real.max (#minX a, #minX b)
      val oy = Real.min (#maxY a, #maxY b) - Real.max (#minY a, #minY b)
    in
      if ox > 0.0 andalso oy > 0.0 then ox * oy else 0.0
    end

  fun oobArea (boundsOpt : G2.box option, b : G2.box) : real =
    case boundsOpt of
      NONE => 0.0
    | SOME bd =>
        let
          val bArea = Real.max (0.0, (#maxX b - #minX b) * (#maxY b - #minY b))
          val inArea = overlapArea (bd, b)
        in
          Real.max (0.0, bArea - inArea)
        end

  fun insideBounds (boundsOpt : G2.box option, b : G2.box) : bool =
    case boundsOpt of
      NONE => true
    | SOME bd =>
        #minX b >= #minX bd andalso #maxX b <= #maxX bd
        andalso #minY b >= #minY bd andalso #maxY b <= #maxY bd

  (* 9 candidate placement slots around anchor (0 = TopRight preferred, 8 = Center) *)
  fun makeCandidates (anchor : G2.point, off : real, w : real, h : real, pad : real)
      : {origin : G2.point, box : G2.box, prefCost : real} vector =
    let
      val ax = #x anchor
      val ay = #y anchor
      val d = Real.max (0.0, off)
      val dDiag = 0.7071 * d
      fun mk (ox, oy, cost) =
        let
          val b : G2.box = {
            minX = ox - pad,
            minY = oy - pad,
            maxX = ox + w + pad,
            maxY = oy + h + pad
          }
        in
          {origin = G2.pt (ox, oy), box = b, prefCost = cost}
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
    let
      fun insert (x as (idxX, reqX), []) = [x]
        | insert (x as (idxX, reqX), (y as (idxY, reqY)) :: ys) =
            let
              val px = #priority reqX
              val py = #priority reqY
            in
              if px > py orelse (Real.== (px, py) andalso idxX < idxY)
              then x :: y :: ys
              else y :: insert (x, ys)
            end
    in
      List.foldl insert [] items
    end

  fun placeLabels (opts : layout_options) (reqs : point_label_req list)
      : {placed : placed_label list, dropped : point_label_req list, node : Draw.node} =
    if List.null reqs then {placed = [], dropped = [], node = Draw.Empty}
    else
      let
        val indexed = List.tabulate (List.length reqs, fn i => (i, List.nth (reqs, i)))
        val sorted = sortByPriorityDesc indexed
        val validReqs = List.filter (fn (_, r) =>
          G2.isFinitePoint (#anchor r) andalso String.size (#text r) > 0) sorted
        val m = List.length validReqs
      in
        if m = 0 then {placed = [], dropped = reqs, node = Draw.Empty}
        else
          let
            val reqVec = Vector.fromList validReqs
            val prepared = Vector.map (fn (_, r) =>
              let
                val st = Option.getOpt (#style r, #defaultStyle opts)
                val pad = Real.max (0.0, if Real.isFinite (#paddingPt st) then #paddingPt st else 1.5)
                val para = layoutPara (#book opts, #theme opts, st, FontLayout.AlignLeft, #text r)
                val w = Real.max (1.0, #widthPt para)
                val h = Real.max (1.0, #heightPt para)
                val off = if Real.isFinite (#offsetPt r) then #offsetPt r else 3.0
                val cands = makeCandidates (#anchor r, off, w, h, pad)
              in
                {req = r, style = st, para = para, cands = cands}
              end) reqVec

            (* Current slot index for each item in 0..m-1 *)
            val slots = Array.array (m, 0)
            val boundsOpt = #bounds opts

            fun slotCost (i : int, slotIdx : int, placedCount : int) : real =
              let
                val itemI = Vector.sub (prepared, i)
                val candI = Vector.sub (#cands itemI, slotIdx)
                val boxI = #box candI
                val oob = 100.0 * oobArea (boundsOpt, boxI)
                fun sumOv (j, acc) =
                  if j >= placedCount then acc
                  else if j = i then sumOv (j + 1, acc)
                  else
                    let
                      val itemJ = Vector.sub (prepared, j)
                      val boxJ = #box (Vector.sub (#cands itemJ, Array.sub (slots, j)))
                    in
                      sumOv (j + 1, acc + overlapArea (boxI, boxJ))
                    end
              in
                #prefCost candI + oob + 25.0 * sumOv (0, 0.0)
              end

            (* Phase 1: Greedy priority initialization *)
            fun greedyInit i =
              if i >= m then ()
              else
                let
                  val nCands = Vector.length (#cands (Vector.sub (prepared, i)))
                  fun bestSlot (k, bestK, bestC) =
                    if k >= nCands then bestK
                    else
                      let val c = slotCost (i, k, i)
                      in if c < bestC then bestSlot (k + 1, k, c) else bestSlot (k + 1, bestK, bestC) end
                  val chosen = bestSlot (1, 0, slotCost (i, 0, i))
                in
                  Array.update (slots, i, chosen);
                  greedyInit (i + 1)
                end
            val () = greedyInit 0

            (* Phase 2: Deterministic simulated annealing refinement *)
            val nIter = Int.max (0, Int.min (5000, #annealIterations opts))
            fun anneal (iter, rng, temp) =
              if iter >= nIter orelse m <= 1 then ()
              else
                let
                  val (idx, rng1) = Random.int (0, m - 1) rng
                  val nCands = Vector.length (#cands (Vector.sub (prepared, idx)))
                  val oldSlot = Array.sub (slots, idx)
                  val (newSlot, rng2) = Random.int (0, nCands - 1) rng1
                in
                  if newSlot = oldSlot then anneal (iter + 1, rng2, temp * 0.985)
                  else
                    let
                      val eOld = slotCost (idx, oldSlot, m)
                      val eNew = slotCost (idx, newSlot, m)
                      val dE = eNew - eOld
                      val (u, rng3) = Random.real rng2
                      val accept = dE <= 0.0 orelse (temp > 1.0e~6 andalso u < Math.exp (~dE / temp))
                    in
                      if accept then Array.update (slots, idx, newSlot) else ();
                      anneal (iter + 1, rng3, temp * 0.985)
                    end
                end
            val () = anneal (0, Random.fromSeed (#seed opts), 40.0)

            (* Phase 3: Strict collision-free acceptance in descending priority order *)
            val acceptedBoxes = ref ([] : G2.box list)
            val placedRev = ref ([] : placed_label list)
            val droppedRev = ref ([] : point_label_req list)
            val nodesRev = ref ([] : Draw.node list)

            fun finalize i =
              if i >= m then ()
              else
                let
                  val item = Vector.sub (prepared, i)
                  val r = #req item
                  val st = #style item
                  val cands = #cands item
                  val nCands = Vector.length cands
                  val chosenSlot = Array.sub (slots, i)
                  fun fitsBox b =
                    insideBounds (boundsOpt, b)
                    andalso not (List.exists (fn ab => boxesOverlap (b, ab)) (!acceptedBoxes))
                  (* Prefer annealed slot if collision-free; otherwise try remaining slots *)
                  val finalCandOpt =
                    let val c0 = Vector.sub (cands, chosenSlot)
                    in
                      if fitsBox (#box c0) then SOME c0
                      else
                        let
                          fun tryK k =
                            if k >= nCands then NONE
                            else
                              let val ck = Vector.sub (cands, k)
                              in if fitsBox (#box ck) then SOME ck else tryK (k + 1) end
                        in
                          tryK 0
                        end
                    end
                in
                  (case finalCandOpt of
                     NONE => droppedRev := r :: !droppedRev
                   | SOME cand =>
                       let
                         val rawNd = Draw.Paragraph {
                           origin = #origin cand,
                           paragraph = #para item,
                           paint = Draw.Solid (#color st)
                         }
                         val nd =
                           case #haloColor st of
                             NONE => rawNd
                           | SOME hc => haloNode {haloColor = hc, haloWidthPt = #haloWidthPt st, node = rawNd}
                         val pl : placed_label = {
                           text = #text r,
                           origin = #origin cand,
                           anchor = #anchor r,
                           bbox = #box cand,
                           node = nd
                         }
                       in
                         acceptedBoxes := #box cand :: !acceptedBoxes;
                         placedRev := pl :: !placedRev;
                         nodesRev := nd :: !nodesRev
                       end);
                  finalize (i + 1)
                end
            val () = finalize 0

            val emptyReqs = List.map #2 (List.filter (fn (_, r) =>
              not (G2.isFinitePoint (#anchor r) andalso String.size (#text r) > 0)) sorted)
            val placed = List.rev (!placedRev)
            val dropped = List.rev (!droppedRev) @ emptyReqs
            val grp =
              case List.rev (!nodesRev) of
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
