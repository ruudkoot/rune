(* Tier-2 polymorphic typed ggraph and Gephi aesthetic projection layer over
   VizScale, VizLegend, VizFigure, and lib/graph analytics (M19).

   Implements: GRAPH_VIZ_STAT *)
structure GraphVizStat :> GRAPH_VIZ_STAT =
struct
  structure G = Geom2d

  datatype edge_geom_kind =
      EdgeLink
    | EdgeArc
    | EdgeFan
    | EdgeBend
    | EdgeDiagonal
    | EdgeElbow
    | EdgeBundle
    | EdgeLoop

  datatype community_method =
      CommLouvain
    | CommLeiden
    | CommLabelProp

  datatype centrality_method =
      CentDegree
    | CentPageRank
    | CentBetweenness
    | CentCloseness
    | CentEigenvector

  datatype 'a color_aes =
      ColorNone
    | ColorCat of ('a -> string)
    | ColorCont of {colormap : (real * Color.t) list, label : string option, value : 'a -> real}
    | ColorCommunity of community_method

  datatype 'n size_aes =
      SizeNone
    | SizeField of ('n -> real)
    | SizeCentrality of centrality_method

  type ('n, 'e) t = {
    base : ('n, 'e) GraphViz.diagram,
    nodeColor : 'n color_aes,
    nodeSize : 'n size_aes,
    nodeShape : ('n -> string) option,
    nodeLabel : ('n -> string) option,
    edgeColor : 'e color_aes,
    edgeWidth : ('e -> real) option,
    edgeDash : ('e -> string) option,
    edgeGeomKind : edge_geom_kind option
  }

  val shapeCycle : GraphShape.t vector = Vector.fromList [
    GraphShape.Circle,
    GraphShape.RoundedBox,
    GraphShape.Diamond,
    GraphShape.Triangle,
    GraphShape.Hexagon,
    GraphShape.Box
  ]

  val dashCycle : real list vector = Vector.fromList [
    [],
    [5.0, 3.0],
    [1.8, 2.6],
    [6.0, 2.5, 1.8, 2.5]
  ]

  val maxFacets : int = 64

  fun fromDiagram (d : ('n, 'e) GraphViz.diagram) : ('n, 'e) t = {
    base = d,
    nodeColor = ColorNone,
    nodeSize = SizeNone,
    nodeShape = NONE,
    nodeLabel = NONE,
    edgeColor = ColorNone,
    edgeWidth = NONE,
    edgeDash = NONE,
    edgeGeomKind = NONE
  }

  fun fromGraph (g : ('n, 'e) Graph.t) : ('n, 'e) t =
    fromDiagram (GraphViz.diagram g)

  fun nodeColorBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = ColorCat f, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun nodeColorContinuous {colormap, label, value} (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st,
    nodeColor = ColorCont {colormap = colormap, label = label, value = value},
    nodeSize = #nodeSize st, nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun nodeSizeBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = SizeField f,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun nodeShapeBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = SOME f, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun nodeLabelBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = SOME f,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun edgeColorBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = ColorCat f, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun edgeColorContinuous {colormap, value} (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = ColorCont {colormap = colormap, label = NONE, value = value},
    edgeWidth = #edgeWidth st, edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun edgeWidthBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = SOME f,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun edgeDashBy f (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = SOME f, edgeGeomKind = #edgeGeomKind st
  }

  fun edgeGeom k (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = SOME k
  }

  fun colorByCommunity m (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = ColorCommunity m, nodeSize = #nodeSize st,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun sizeByCentrality m (st : ('n, 'e) t) : ('n, 'e) t = {
    base = #base st, nodeColor = #nodeColor st, nodeSize = SizeCentrality m,
    nodeShape = #nodeShape st, nodeLabel = #nodeLabel st,
    edgeColor = #edgeColor st, edgeWidth = #edgeWidth st,
    edgeDash = #edgeDash st, edgeGeomKind = #edgeGeomKind st
  }

  fun visualizeBy {nodeColor, nodeSize, nodeShape, nodeLabel, edgeColor, edgeWidth, edgeDash, edgeGeom = eg} d =
    {
      base = d,
      nodeColor = case nodeColor of SOME f => ColorCat f | NONE => ColorNone,
      nodeSize = case nodeSize of SOME f => SizeField f | NONE => SizeNone,
      nodeShape = nodeShape,
      nodeLabel = nodeLabel,
      edgeColor = case edgeColor of SOME f => ColorCat f | NONE => ColorNone,
      edgeWidth = edgeWidth,
      edgeDash = edgeDash,
      edgeGeomKind = eg
    }

  fun indexCategories (items : string list) : int StringMap.map * string list =
    let
      fun go ([], m, revKeys, _) = (m, List.rev revKeys)
        | go (k :: rest, m, revKeys, idx) =
            if StringMap.member (m, k) then go (rest, m, revKeys, idx)
            else go (rest, StringMap.insert (m, k, idx), k :: revKeys, idx + 1)
    in
      go (items, StringMap.empty, [], 0)
    end

  fun minMaxFinite (xs : real list, defLo : real, defHi : real) : real * real =
    let
      val fin = List.filter Real.isFinite xs
    in
      case fin of
        [] => (defLo, defHi)
      | x0 :: rest =>
          let
            val lo = List.foldl Real.min x0 rest
            val hi = List.foldl Real.max x0 rest
            val span = hi - lo
          in
            if Real.isFinite span andalso span <= 1.0e~12 * Real.max (1.0, Real.abs lo) then
              let
                val pad = Real.max (0.5, 1.0e~6 * Real.abs lo)
                val lo' = lo - pad
                val hi' = hi + pad
              in
                if Real.isFinite lo' andalso Real.isFinite hi' andalso hi' > lo' then (lo', hi')
                else (defLo, defHi)
              end
            else (lo, hi)
          end
    end

  fun takeIndexed (maxN : int, xs : 'a list) : (int * 'a) list =
    let
      fun go (_ : int, [] : 'a list, acc : (int * 'a) list) : (int * 'a) list = List.rev acc
        | go (i : int, y :: ys, acc) =
            if i >= maxN then List.rev acc
            else go (i + 1, ys, (i, y) :: acc)
    in
      go (0, xs, [])
    end

  fun paletteColor (th : GraphTheme.t, idx : int) : Color.t =
    let val pal = #palette (#base th)
    in
      if Vector.length pal = 0 then #nodeFill th
      else Vector.sub (pal, idx mod Vector.length pal)
    end

  fun toDiagram (st : ('n, 'e) t) : ('n, 'e) GraphViz.diagram =
    let
      val d0 = #base st
      val g = GraphViz.graphOf d0
      val th = GraphViz.themeOf d0
      val nodes = Graph.nodes g
      val edges = Graph.edges g
      val legEntriesR = ref ([] : VizLegend.entry list)
      val cbOptR = ref (NONE : VizLegend.colorbar_spec option)
      val szLegOptR = ref (NONE : VizLegend.size_legend_spec option)

      (* 1. Node Color *)
      val d1 =
        case #nodeColor st of
          ColorNone => d0
        | ColorCat f =>
            let
              val keys = List.map (fn (_, nd) => f nd) nodes
              val (kMap, uniq) = indexCategories keys
              val () = List.app (fn (idx, k) =>
                legEntriesR := {
                  label = k, color = paletteColor (th, idx),
                  dash = [], isPatch = true,
                  marker = VizLegend.MarkerCircle, tagId = 0
                } :: !legEntriesR) (takeIndexed (12, uniq))
            in
              GraphViz.withNodeFill (fn (_, nd) =>
                let val idx = Option.getOpt (StringMap.find (kMap, f nd), 0)
                in Color.withAlpha 0.85 (paletteColor (th, idx)) end) d0
            end
        | ColorCont {colormap, label, value} =>
            let
              val vals = List.map (fn (_, nd) => value nd) nodes
              val (lo, hi) = minMaxFinite (vals, 0.0, 1.0)
              val cs = VizScale.Sequential colormap
              val () = cbOptR := SOME {
                colorScale = cs, minVal = lo, maxVal = hi,
                label = label, orientation = VizLegend.Vertical
              }
            in
              GraphViz.withNodeFill (fn (_, nd) =>
                let val v = value nd
                in
                  if Real.isFinite v then VizScale.sampleColor (cs, (lo, hi)) v
                  else #nodeFill th
                end) d0
            end
        | ColorCommunity meth =>
            if Graph.nodeCount g = 0 then d0
            else
              let
                val {csr, nodeToDense, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
                val vw = GraphCsr.undirectedView (GraphCsr.fullView csr)
                val part =
                  case meth of
                    CommLouvain => GraphCommunity.louvain GraphCommunity.defaultCommunity vw
                  | CommLeiden => GraphCommunity.leiden GraphCommunity.defaultLeiden vw
                  | CommLabelProp => GraphCommunity.labelPropagation {maxIter = 40, seed = 0w1, weighted = false} vw
                val commVec = #communityOf part
                val nShow = Int.min (10, #count part)
                val () = List.app (fn c =>
                  legEntriesR := {
                    label = "C" ^ Int.toString c,
                    color = paletteColor (th, c),
                    dash = [], isPatch = true,
                    marker = VizLegend.MarkerCircle, tagId = 0
                  } :: !legEntriesR) (List.tabulate (nShow, fn i => i))
              in
                GraphViz.withNodeFill (fn (uid, _) =>
                  let
                    val dIdx = nodeToDense uid
                    val c =
                      if dIdx >= 0 andalso dIdx < Vector.length commVec then
                        Int.max (0, Vector.sub (commVec, dIdx))
                      else 0
                  in
                    Color.withAlpha 0.85 (paletteColor (th, c))
                  end) d0
              end

      (* 2. Node Size *)
      val d2 =
        case #nodeSize st of
          SizeNone => d1
        | SizeField f =>
            let
              val vals = List.map (fn (_, nd) => f nd) nodes
              val (lo, hi) = minMaxFinite (vals, 1.0, 10.0)
              val rRange = (10.0, 24.0)
              val mid = 0.5 * lo + 0.5 * hi
              val () = szLegOptR := SOME {
                sizeScale = VizScale.AreaLinear,
                domain = (lo, hi),
                radiusRangePt = rRange,
                values = [lo, mid, hi],
                title = SOME "Node size",
                fillColor = Color.withAlpha 0.35 (#nodeStroke th),
                strokeColor = #nodeStroke th
              }
            in
              GraphViz.withNodeSize (fn (_, nd) =>
                let
                  val v = f nd
                  val r =
                    if Real.isFinite v then VizScale.sampleSize (VizScale.AreaLinear, (lo, hi), rRange) v
                    else 12.0
                in
                  {width = 2.0 * r, height = 2.0 * r}
                end) d1
            end
        | SizeCentrality meth =>
            if Graph.nodeCount g = 0 then d1
            else
              let
                val {csr, nodeToDense, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
                val vw = GraphCsr.fullView csr
                val uVw = GraphCsr.undirectedView vw
                val scores =
                  case meth of
                    CentDegree => Vector.map Real.fromInt (GraphCentrality.degree GraphCentrality.TotalDegree uVw)
                  | CentPageRank => #scores (GraphCentrality.pageRank GraphCentrality.defaultPagerank vw)
                  | CentBetweenness => #nodes (GraphCentrality.betweennessExact {normalized = true, weighted = false} vw)
                  | CentCloseness => GraphCentrality.closenessExact {normalized = true, weighted = false, harmonic = true} vw
                  | CentEigenvector => #scores (GraphCentrality.eigenvectorCentrality GraphCentrality.defaultEigen uVw)
                val vals = List.tabulate (Vector.length scores, fn i => Vector.sub (scores, i))
                val (lo, hi) = minMaxFinite (vals, 0.0, 1.0)
                val rRange = (10.0, 24.0)
                val mid = 0.5 * lo + 0.5 * hi
                val titleStr =
                  case meth of
                    CentDegree => "Degree"
                  | CentPageRank => "PageRank"
                  | CentBetweenness => "Betweenness"
                  | CentCloseness => "Closeness"
                  | CentEigenvector => "Eigenvector"
                val () = szLegOptR := SOME {
                  sizeScale = VizScale.AreaLinear,
                  domain = (lo, hi),
                  radiusRangePt = rRange,
                  values = [lo, mid, hi],
                  title = SOME titleStr,
                  fillColor = Color.withAlpha 0.35 (#nodeStroke th),
                  strokeColor = #nodeStroke th
                }
              in
                GraphViz.withNodeSize (fn (uid, _) =>
                  let
                    val dIdx = nodeToDense uid
                    val v =
                      if dIdx >= 0 andalso dIdx < Vector.length scores then Vector.sub (scores, dIdx)
                      else lo
                    val r0 =
                      if Real.isFinite v then VizScale.sampleSize (VizScale.AreaLinear, (lo, hi), rRange) v
                      else 12.0
                    val r = if Real.isFinite r0 andalso r0 > 0.0 then r0 else 12.0
                  in
                    {width = 2.0 * r, height = 2.0 * r}
                  end) d1
              end

      (* 3. Node Shape *)
      val d3 =
        case #nodeShape st of
          NONE => d2
        | SOME f =>
            let
              val keys = List.map (fn (_, nd) => f nd) nodes
              val (kMap, _) = indexCategories keys
            in
              GraphViz.withNodeShape (fn (_, nd) =>
                let val idx = Option.getOpt (StringMap.find (kMap, f nd), 0)
                in Vector.sub (shapeCycle, idx mod Vector.length shapeCycle) end) d2
            end

      (* 4. Node Label *)
      val d4 =
        case #nodeLabel st of
          NONE => d3
        | SOME f => GraphViz.withNodeLabel (fn (_, nd) => SOME (f nd)) d3

      (* 5. Edge Color *)
      val d5 =
        case #edgeColor st of
          ColorNone => d4
        | ColorCat f =>
            let
              val keys = List.map (fn (_, info) => f (#data info)) edges
              val (kMap, uniq) = indexCategories keys
              val () = List.app (fn (idx, k) =>
                legEntriesR := {
                  label = k, color = paletteColor (th, idx),
                  dash = [], isPatch = false,
                  marker = VizLegend.MarkerNone, tagId = 0
                } :: !legEntriesR) (takeIndexed (10, uniq))
            in
              GraphViz.withEdgeColor (fn (_, ed) =>
                let val idx = Option.getOpt (StringMap.find (kMap, f ed), 0)
                in paletteColor (th, idx) end) d4
            end
        | ColorCont {colormap, value, ...} =>
            let
              val vals = List.map (fn (_, info) => value (#data info)) edges
              val (lo, hi) = minMaxFinite (vals, 0.0, 1.0)
              val cs = VizScale.Sequential colormap
            in
              GraphViz.withEdgeColor (fn (_, ed) =>
                let val v = value ed
                in
                  if Real.isFinite v then VizScale.sampleColor (cs, (lo, hi)) v
                  else #edgeStroke th
                end) d4
            end
        | ColorCommunity _ => d4

      (* 6. Edge Width *)
      val d6 =
        case #edgeWidth st of
          NONE => d5
        | SOME f =>
            let
              val vals = List.map (fn (_, info) => f (#data info)) edges
              val (lo, hi) = minMaxFinite (vals, 1.0, 2.0)
              val span = hi - lo
              val halfSpan = 0.5 * hi - 0.5 * lo
            in
              GraphViz.withEdgeWidth (fn (_, ed) =>
                let
                  val v = f ed
                  val t0 =
                    if not (Real.isFinite v) orelse hi <= lo then 0.5
                    else if Real.isFinite span andalso span > 0.0 andalso Real.isFinite (v - lo) then
                      (v - lo) / span
                    else if Real.isFinite halfSpan andalso halfSpan > 0.0 then
                      (0.5 * v - 0.5 * lo) / halfSpan
                    else 0.5
                  val t = if Real.isFinite t0 then Real.max (0.0, Real.min (1.0, t0)) else 0.5
                in
                  0.8 + 2.8 * t
                end) d5
            end

      (* 7. Edge Dash *)
      val d7 =
        case #edgeDash st of
          NONE => d6
        | SOME f =>
            let
              val keys = List.map (fn (_, info) => f (#data info)) edges
              val (kMap, _) = indexCategories keys
            in
              GraphViz.withEdgeDash (fn (_, ed) =>
                let val idx = Option.getOpt (StringMap.find (kMap, f ed), 0)
                in Vector.sub (dashCycle, idx mod Vector.length dashCycle) end) d6
            end

      (* 8. Edge Geom *)
      val d8 =
        case #edgeGeomKind st of
          NONE => d7
        | SOME kind =>
            (case kind of
               EdgeLink => GraphViz.withRouting (GraphRoute.withMode GraphRoute.RouteStraight GraphRoute.defaultOptions) d7
             | EdgeArc => GraphViz.withRouting (GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions) d7
             | EdgeFan => GraphViz.withRouting (GraphRoute.withMode GraphRoute.RouteParallelFan GraphRoute.defaultOptions) d7
             | EdgeBend =>
                 let
                   val r0 = GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions
                   val c : GraphRoute.curved_options = {
                     inAngleDeg = NONE, outAngleDeg = NONE,
                     bendLeftDeg = SOME 32.0, bendRightDeg = NONE, looseness = 1.2
                   }
                 in
                   GraphViz.withRouting {
                     mode = #mode r0, curved = c, edgeCurve = #edgeCurve r0,
                     selfLoop = #selfLoop r0, edgeSelfLoop = #edgeSelfLoop r0,
                     fanSpacingPt = #fanSpacingPt r0, obstaclePaddingPt = #obstaclePaddingPt r0,
                     portStubPt = #portStubPt r0, bendPenaltyPt = #bendPenaltyPt r0,
                     crossingPenaltyPt = #crossingPenaltyPt r0, splineTension = #splineTension r0,
                     clipEndpoints = #clipEndpoints r0, edgePorts = #edgePorts r0, limits = #limits r0
                   } d7
                 end
             | EdgeDiagonal => GraphViz.withRouting (GraphRoute.withMode GraphRoute.RouteFunnelSpline GraphRoute.defaultOptions) d7
             | EdgeElbow => GraphViz.withRouting (GraphRoute.withMode GraphRoute.RouteOrthoChannel GraphRoute.defaultOptions) d7
             | EdgeBundle => GraphViz.withBundling GraphRoute.defaultHolten d7
             | EdgeLoop => GraphViz.withRouting (GraphRoute.withMode GraphRoute.RouteSelfLoop GraphRoute.defaultOptions) d7)

      (* 9. Attach accumulated legends *)
      val legList = List.rev (!legEntriesR)
      val d9 = if List.null legList then d8 else GraphViz.withLegend legList d8
      val d10 = case !cbOptR of SOME cb => GraphViz.withColorbar cb d9 | NONE => d9
      val d11 = case !szLegOptR of SOME sz => GraphViz.withSizeLegend sz d10 | NONE => d10
    in
      d11
    end

  fun groupNodesStable (keyFn : 'n -> string, g : ('n, 'e) Graph.t)
                       : (string * Graph.node_id list) list =
    let
      val keysRev = ref ([] : string list)
      val buckets = ref (StringMap.empty : Graph.node_id list ref StringMap.map)
      val cntR = ref 0
      val () = List.app (fn (uid, nd) =>
        let val k = keyFn nd
        in
          case StringMap.find (!buckets, k) of
            SOME r => r := uid :: !r
          | NONE =>
              if !cntR < maxFacets then (
                cntR := !cntR + 1;
                keysRev := k :: !keysRev;
                buckets := StringMap.insert (!buckets, k, ref [uid])
              ) else ()
        end) (Graph.nodes g)
    in
      List.map (fn k =>
        case StringMap.find (!buckets, k) of
          SOME r => (k, List.rev (!r))
        | NONE => (k, [])) (List.rev (!keysRev))
    end

  fun groupEdgesStable (keyFn : 'e -> string, g : ('n, 'e) Graph.t)
                       : (string * Graph.edge_id list) list =
    let
      val keysRev = ref ([] : string list)
      val buckets = ref (StringMap.empty : Graph.edge_id list ref StringMap.map)
      val cntR = ref 0
      val () = List.app (fn (eid, info) =>
        let val k = keyFn (#data info)
        in
          case StringMap.find (!buckets, k) of
            SOME r => r := eid :: !r
          | NONE =>
              if !cntR < maxFacets then (
                cntR := !cntR + 1;
                keysRev := k :: !keysRev;
                buckets := StringMap.insert (!buckets, k, ref [eid])
              ) else ()
        end) (Graph.edges g)
    in
      List.map (fn k =>
        case StringMap.find (!buckets, k) of
          SOME r => (k, List.rev (!r))
        | NONE => (k, [])) (List.rev (!keysRev))
    end

  fun filterLayoutByIds (nodeSet : IntSet.set, edgeSet : IntSet.set, lay : GraphGeom.layout)
                        : GraphGeom.layout =
    let
      val ns = Vector.fromList (List.filter (fn n : GraphGeom.node_geom =>
        IntSet.member (nodeSet, #node n)) (List.tabulate (Vector.length (#nodes lay), fn i => Vector.sub (#nodes lay, i))))
      val es = Vector.fromList (List.filter (fn e : GraphGeom.edge_geom =>
        IntSet.member (edgeSet, #edge e)) (List.tabulate (Vector.length (#edges lay), fn i => Vector.sub (#edges lay, i))))
      val ps = Vector.fromList (List.filter (fn p : GraphGeom.port_geom =>
        IntSet.member (nodeSet, #node p)) (List.tabulate (Vector.length (#ports lay), fn i => Vector.sub (#ports lay, i))))
    in
      GraphGeom.makeLayout {
        nodes = ns,
        ports = ps,
        clusters = Vector.fromList [],
        edges = es,
        labels = Vector.fromList []
      }
    end

  fun replaceGraph (d : ('n, 'e) GraphViz.diagram, gSub : ('n, 'e) Graph.t,
                    fixedLayOpt : GraphGeom.layout option, title : string)
                   : ('n, 'e) GraphViz.diagram =
    let
      val d1 = GraphViz.diagram gSub
      val d2 = GraphViz.withTheme (GraphViz.themeOf d) d1
      val d3 = GraphViz.withTitle title d2
      val d4 = GraphViz.withSizePt (200.0, 160.0) d3
    in
      case fixedLayOpt of
        SOME lay => GraphViz.withLayout (GraphViz.LayoutFixed lay) d4
      | NONE => GraphViz.withLayout (GraphViz.layoutEngineOf d) d4
    end

  fun applyVisualCallbacks (st : ('n, 'e) t, gFull : ('n, 'e) Graph.t,
                            dSub : ('n, 'e) GraphViz.diagram,
                            keepEdgeGeom : bool) : ('n, 'e) GraphViz.diagram =
    let
      val _ = gFull
      val stSub : ('n, 'e) t = {
        base = dSub,
        nodeColor =
          case #nodeColor st of
            ColorCommunity _ => ColorNone
          | x => x,
        nodeSize =
          case #nodeSize st of
            SizeCentrality _ => SizeNone
          | x => x,
        nodeShape = #nodeShape st,
        nodeLabel = #nodeLabel st,
        edgeColor = #edgeColor st,
        edgeWidth = #edgeWidth st,
        edgeDash = #edgeDash st,
        edgeGeomKind = if keepEdgeGeom then #edgeGeomKind st else NONE
      }
    in
      toDiagram stSub
    end

  fun facetNodes {by, cols, sharedLayout} (st : ('n, 'e) t) : VizFigure.t =
    let
      val dFull = toDiagram st
      val gFull = GraphViz.graphOf dFull
      val groups = groupNodesStable (by, gFull)
      val c = Int.max (1, Int.min (16, cols))
    in
      if List.null groups then
        VizFigure.single (GraphViz.toPanel dFull)
      else
        let
          val fullLayOpt =
            if sharedLayout then
              SOME (#layout (GraphViz.compile (FontBook.default ()) dFull))
            else NONE
          val panels = List.map (fn (key, uids) =>
            let
              val gSub = Graph.subgraph (gFull, uids)
              val nSet = List.foldl (fn (u, s) => IntSet.add (s, u)) IntSet.empty uids
              val eSet = List.foldl (fn ((eid, _), s) => IntSet.add (s, eid)) IntSet.empty (Graph.edges gSub)
              val layOpt = Option.map (fn fl => filterLayoutByIds (nSet, eSet, fl)) fullLayOpt
              val dSub = applyVisualCallbacks (st, gFull, replaceGraph (dFull, gSub, layOpt, key), not sharedLayout)
            in
              VizFigure.single (GraphViz.toPanel dSub)
            end) groups
          val n = List.length panels
          val rows = (n + c - 1) div c
        in
          VizFigure.grid {rows = rows, cols = c, gapPt = 10.0} panels
        end
    end

  fun facetEdges {by, cols, sharedLayout} (st : ('n, 'e) t) : VizFigure.t =
    let
      val dFull = toDiagram st
      val gFull = GraphViz.graphOf dFull
      val groups = groupEdgesStable (by, gFull)
      val c = Int.max (1, Int.min (16, cols))
    in
      if List.null groups then
        VizFigure.single (GraphViz.toPanel dFull)
      else
        let
          val fullLayOpt =
            if sharedLayout then
              SOME (#layout (GraphViz.compile (FontBook.default ()) dFull))
            else NONE
          val nSetAll = List.foldl (fn (u, s) => IntSet.add (s, u)) IntSet.empty (Graph.nodeIds gFull)
          val panels = List.map (fn (key, eids) =>
            let
              val eSet = List.foldl (fn (e, s) => IntSet.add (s, e)) IntSet.empty eids
              val gSub = Graph.filterEdges (fn (eid, _) => IntSet.member (eSet, eid)) gFull
              val layOpt = Option.map (fn fl => filterLayoutByIds (nSetAll, eSet, fl)) fullLayOpt
              val dSub = applyVisualCallbacks (st, gFull, replaceGraph (dFull, gSub, layOpt, key), not sharedLayout)
            in
              VizFigure.single (GraphViz.toPanel dSub)
            end) groups
          val n = List.length panels
          val rows = (n + c - 1) div c
        in
          VizFigure.grid {rows = rows, cols = c, gapPt = 10.0} panels
        end
    end

  fun toPanel (st : ('n, 'e) t) : VizFigure.panel =
    GraphViz.toPanel (toDiagram st)

  fun toFigure (st : ('n, 'e) t) : VizFigure.t =
    VizFigure.single (toPanel st)

  fun toDraw (book : FontBook.t) (st : ('n, 'e) t) : Draw.scene =
    GraphViz.toDraw book (toDiagram st)

  fun toImage (book : FontBook.t, opts : VizText.image_options) (st : ('n, 'e) t) : Image.t =
    VizFigure.toImage (book, opts) (toFigure st)
end
