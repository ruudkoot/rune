(* M22 capped-heap bomb-resistance proof for lib/graphviz:
   verifies coincident-node / zero-distance NaN force blowup guards, Barnes-Hut
   coincident-point subdivision cap (maxQuadtreeDepth = 32), Sugiyama long-edge
   dummy-node explosion (maxDummyNodes), orthogonal crossing/channel caps,
   coincident overlap removal, and oversized canvas/DPI rasterization limits
   inside a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216)
   without OOM or stack overflow. *)
structure GraphVizBombBound =
struct
  structure G2 = Geom2d
  structure GF = GraphForce
  structure GL = GraphLayered
  structure GO = GraphOrtho
  structure GR = GraphRoute
  structure GV = GraphViz
  structure GV3 = GraphViz3d

  val nan : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0

  fun raisesGraphCode (label : string, expected : GraphError.error_code, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn GraphError.GraphError {code, ...} => code = expected | _ => false
    }

  fun raisesRasterLimit (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn DrawRaster.RasterLimitError _ => true | _ => false
    }

  fun allFiniteLayout (lay : GraphGeom.layout) : bool =
    Real.isFinite (#widthPt lay) andalso Real.isFinite (#heightPt lay)
    andalso Vector.all (fn (ng : GraphGeom.node_geom) =>
      G2.isFinitePoint (#center ng)
      andalso Real.isFinite (#minX (#box ng))
      andalso Real.isFinite (#maxY (#box ng))) (#nodes lay)
    andalso Vector.all (fn (eg : GraphGeom.edge_geom) =>
      List.all G2.isFiniteSegment (#segments eg)) (#edges lay)

  fun mkOptsWithAlg (alg : GF.algorithm, initPos, lim : GraphVizLimits.limits) : GF.options = {
    algorithm = alg,
    maxIterations = 25,
    tol = #tol GF.defaultOptions,
    seed = #seed GF.defaultOptions,
    edgeWeight = #edgeWeight GF.defaultOptions,
    defaultNodeSize = #defaultNodeSize GF.defaultOptions,
    defaultNodeShape = #defaultNodeShape GF.defaultOptions,
    nodeSize = #nodeSize GF.defaultOptions,
    nodeShape = #nodeShape GF.defaultOptions,
    initialPositions = initPos,
    warmStart = NONE,
    pinned = #pinned GF.defaultOptions,
    pinnedPositions = [],
    hierarchy = NONE,
    limits = lim,
    stress = GF.defaultStress,
    pivotMds = GF.defaultPivotMds,
    cola = GF.defaultCola,
    spectral = GF.defaultSpectral,
    fr = GF.defaultFr,
    sfdp = GF.defaultSfdp,
    fmmm = GF.defaultFmmm,
    forceAtlas2 = GF.defaultForceAtlas2,
    openOrd = GF.defaultOpenOrd,
    clusterOrganic = GF.defaultClusterOrganic
  }

  (* ---- 1. Coincident-node / zero-distance NaN force blowup guards ---- *)

  fun testBomb1CoincidentAndNanSoftening () : bool =
    let
      val g = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (12, fn i => i),
        edges = List.tabulate (11, fn i => (i, i + 1, ())) @ [(0, 11, ()), (2, 8, ())]
      }
      val allZeroPos = SOME (List.tabulate (12, fn i => (i, G2.pt (0.0, 0.0))))
      val algs = [
        GF.FruchtermanReingold,
        GF.YifanHuSfdp,
        GF.Fmmm,
        GF.ForceAtlas2,
        GF.StressMajorization,
        GF.KamadaKawai,
        GF.IpsepCola
      ]
      val finiteAll =
        List.all (fn alg =>
          let val lay = GF.layout (mkOptsWithAlg (alg, allZeroPos, GraphVizLimits.defaultLimits)) g
          in Vector.length (#nodes lay) = 12 andalso allFiniteLayout lay end) algs

      val badSoftLim : GraphVizLimits.limits = {
        maxNodes = 1000, maxEdges = 1000, maxDummyNodes = 1000,
        maxQuadtreeDepth = 32, maxCrossings = 100, maxIterations = 100,
        minSoftening = 0.0
      }
      val nanSoftLim : GraphVizLimits.limits = {
        maxNodes = 1000, maxEdges = 1000, maxDummyNodes = 1000,
        maxQuadtreeDepth = 32, maxCrossings = 100, maxIterations = 100,
        minSoftening = nan
      }
    in
      finiteAll
      andalso raisesGraphCode ("graphviz-zero-softening", GraphError.InvalidArgument, fn () =>
        GF.layout (mkOptsWithAlg (GF.FruchtermanReingold, allZeroPos, badSoftLim)) g)
      andalso raisesGraphCode ("graphviz-nan-softening", GraphError.InvalidArgument, fn () =>
        GF.layout (mkOptsWithAlg (GF.FruchtermanReingold, allZeroPos, nanSoftLim)) g)
    end

  (* ---- 2. Barnes-Hut coincident-point maxQuadtreeDepth = 32 ---- *)

  fun testBomb2BarnesHutCoincident () : bool =
    let
      val bodies = Vector.tabulate (300, fn i =>
        {id = i, pos = G2.pt (42.0, 42.0), mass = 1.0})
      val qt = Geom2dSpatial.buildQuadtree {quadrupole = true} bodies
      val (fx, fy) = Geom2dSpatial.foldForces
        {theta = 0.8, softening = #minSoftening GraphVizLimits.defaultLimits}
        qt (G2.pt (42.0, 42.0))
        (fn (fnNode, (ax, ay)) =>
          let
            val dx = 42.0 - #x (#pos fnNode)
            val dy = 42.0 - #y (#pos fnNode)
            val d2 = #distSq fnNode
          in
            (ax + dx * #mass fnNode / d2, ay + dy * #mass fnNode / d2)
          end) (0.0, 0.0)

      val g100 = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (100, fn i => i),
        edges = List.tabulate (99, fn i => (i, i + 1, ()))
      }
      val coinc100 = SOME (List.tabulate (100, fn i => (i, G2.pt (10.0, 10.0))))
      val layFmmm = GF.layout (mkOptsWithAlg (GF.Fmmm, coinc100, GraphVizLimits.defaultLimits)) g100
      val layFa2 = GF.layout (mkOptsWithAlg (GF.ForceAtlas2, coinc100, GraphVizLimits.defaultLimits)) g100
    in
      Real.isFinite fx andalso Real.isFinite fy
      andalso Vector.length (#nodes layFmmm) = 100 andalso allFiniteLayout layFmmm
      andalso Vector.length (#nodes layFa2) = 100 andalso allFiniteLayout layFa2
    end

  (* ---- 3. Sugiyama long-edge dummy-node explosion (maxDummyNodes) ---- *)

  fun testBomb3SugiyamaDummyExplosion () : bool =
    let
      fun mkLongSkipDag (n : int, skipCount : int) =
        let
          val chain = List.tabulate (n - 1, fn i => (i, i + 1, ()))
          val skips = List.tabulate (skipCount, fn _ => (0, n - 1, ()))
        in
          Graph.fromEdges Graph.Directed {
            nodes = List.tabulate (n, fn i => i),
            edges = chain @ skips
          }
        end
      val dagTight = mkLongSkipDag (120, 40)
      val tightLim : GraphVizLimits.limits = {
        maxNodes = 10000, maxEdges = 10000, maxDummyNodes = 500,
        maxQuadtreeDepth = 32, maxCrossings = 10000, maxIterations = 1000,
        minSoftening = 1.0e~4
      }
      val tightOpts : GL.options = {
        rankdir = #rankdir GL.defaultOptions,
        cycleBreaker = #cycleBreaker GL.defaultOptions,
        rankAssigner = GL.RankLongestPath,
        crossingMinimizer = #crossingMinimizer GL.defaultOptions,
        coordAssigner = #coordAssigner GL.defaultOptions,
        edgeRouter = #edgeRouter GL.defaultOptions,
        nodesepPt = #nodesepPt GL.defaultOptions,
        ranksepPt = #ranksepPt GL.defaultOptions,
        clusterPaddingPt = #clusterPaddingPt GL.defaultOptions,
        defaultNodeSize = #defaultNodeSize GL.defaultOptions,
        defaultNodeShape = #defaultNodeShape GL.defaultOptions,
        nodeSize = #nodeSize GL.defaultOptions,
        nodeShape = #nodeShape GL.defaultOptions,
        nodePorts = #nodePorts GL.defaultOptions,
        edgePorts = #edgePorts GL.defaultOptions,
        rankConstraints = #rankConstraints GL.defaultOptions,
        hierarchy = #hierarchy GL.defaultOptions,
        hyperedges = #hyperedges GL.defaultOptions,
        swimlaneOrientation = #swimlaneOrientation GL.defaultOptions,
        swimlanes = #swimlanes GL.defaultOptions,
        limits = tightLim,
        crossingPasses = #crossingPasses GL.defaultOptions,
        phaseHooks = #phaseHooks GL.defaultOptions
      }

      (* Exceeds defaultLimits.maxDummyNodes = 500000 via 1500 * 400 = ~600k dummies *)
      val dagDefaultBomb = mkLongSkipDag (1500, 400)
      val fastDefOpts : GL.options = {
        rankdir = #rankdir GL.defaultOptions,
        cycleBreaker = GL.CycleDfs,
        rankAssigner = GL.RankLongestPath,
        crossingMinimizer = #crossingMinimizer GL.defaultOptions,
        coordAssigner = #coordAssigner GL.defaultOptions,
        edgeRouter = #edgeRouter GL.defaultOptions,
        nodesepPt = #nodesepPt GL.defaultOptions,
        ranksepPt = #ranksepPt GL.defaultOptions,
        clusterPaddingPt = #clusterPaddingPt GL.defaultOptions,
        defaultNodeSize = #defaultNodeSize GL.defaultOptions,
        defaultNodeShape = #defaultNodeShape GL.defaultOptions,
        nodeSize = #nodeSize GL.defaultOptions,
        nodeShape = #nodeShape GL.defaultOptions,
        nodePorts = #nodePorts GL.defaultOptions,
        edgePorts = #edgePorts GL.defaultOptions,
        rankConstraints = #rankConstraints GL.defaultOptions,
        hierarchy = #hierarchy GL.defaultOptions,
        hyperedges = #hyperedges GL.defaultOptions,
        swimlaneOrientation = #swimlaneOrientation GL.defaultOptions,
        swimlanes = #swimlanes GL.defaultOptions,
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = #crossingPasses GL.defaultOptions,
        phaseHooks = #phaseHooks GL.defaultOptions
      }
    in
      raisesGraphCode ("sugiyama-tight-maxDummyNodes", GraphError.LimitExceeded, fn () =>
        GL.layout tightOpts dagTight)
      andalso raisesGraphCode ("sugiyama-default-500k-maxDummyNodes", GraphError.LimitExceeded, fn () =>
        GL.layout fastDefOpts dagDefaultBomb)
    end

  (* ---- 4. Orthogonal crossing/channel caps & coincident overlap removal ---- *)

  fun testBomb4OrthoChannelAndOverlap () : bool =
    let
      val k10 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 10))
      val smallCrossLim : GraphVizLimits.limits = {
        maxNodes = 1000, maxEdges = 1000, maxDummyNodes = 1000,
        maxQuadtreeDepth = 32, maxCrossings = 3, maxIterations = 1000,
        minSoftening = 1.0e~4
      }
      val orthoOpts : GO.options = {
        algorithm = GO.OrthoTamassia,
        compactor = GO.CompactFlow,
        gridStepPt = 18.0,
        nodesepPt = 14.0,
        ranksepPt = 20.0,
        defaultNodeSize = {width = 16.0, height = 16.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 16.0, height = 16.0},
        nodeShape = fn _ => GraphShape.Box,
        initialPos = NONE,
        limits = smallCrossLim
      }

      (* Coincident node boxes under RouteOrthoChannel, RouteOrthoBus, and GraphOverlap *)
      val g20 = Graph.fromEdges Graph.Directed {
        nodes = List.tabulate (20, fn i => i),
        edges = List.tabulate (19, fn i => (i, i + 1, ()))
      }
      val coincLay = GraphGeom.makeLayout {
        nodes = Vector.tabulate (20, fn i => {
          node = i,
          box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 14.0},
          center = G2.pt (10.0, 7.0),
          shape = GraphShape.Box
        }),
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val layOrthoCh = GR.routeEdges (GR.withMode GR.RouteOrthoChannel GR.defaultOptions) (g20, coincLay)
      val layOrthoBus = GR.routeEdges (GR.withMode GR.RouteOrthoBus GR.defaultOptions) (g20, coincLay)
      val layPrism = GraphOverlap.removeOverlaps
        (GraphOverlap.withAlgorithm GraphOverlap.OverlapPrism GraphOverlap.defaultOptions) coincLay
      val layVpsc = GraphOverlap.removeOverlaps
        (GraphOverlap.withAlgorithm GraphOverlap.OverlapVpsc GraphOverlap.defaultOptions) coincLay

      val tinyRouteLim : GraphVizLimits.limits = {
        maxNodes = 5, maxEdges = 5, maxDummyNodes = 10,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 10,
        minSoftening = 1.0e~4
      }
      val tightRouteOpts : GR.options = {
        mode = GR.RouteOrthoChannel,
        curved = #curved GR.defaultOptions,
        edgeCurve = #edgeCurve GR.defaultOptions,
        selfLoop = #selfLoop GR.defaultOptions,
        edgeSelfLoop = #edgeSelfLoop GR.defaultOptions,
        fanSpacingPt = #fanSpacingPt GR.defaultOptions,
        obstaclePaddingPt = #obstaclePaddingPt GR.defaultOptions,
        portStubPt = #portStubPt GR.defaultOptions,
        bendPenaltyPt = #bendPenaltyPt GR.defaultOptions,
        crossingPenaltyPt = #crossingPenaltyPt GR.defaultOptions,
        splineTension = #splineTension GR.defaultOptions,
        clipEndpoints = #clipEndpoints GR.defaultOptions,
        edgePorts = #edgePorts GR.defaultOptions,
        limits = tinyRouteLim
      }
    in
      raisesGraphCode ("ortho-k10-maxCrossings", GraphError.LimitExceeded, fn () =>
        GO.layout orthoOpts k10)
      andalso raisesGraphCode ("route-ortho-maxNodes", GraphError.LimitExceeded, fn () =>
        GR.routeEdges tightRouteOpts (g20, coincLay))
      andalso allFiniteLayout layOrthoCh
      andalso allFiniteLayout layOrthoBus
      andalso allFiniteLayout layPrism
      andalso allFiniteLayout layVpsc
      andalso Real.<= (LayoutMetrics.nodeOverlapArea layPrism, 1.0e~6)
      andalso Real.<= (LayoutMetrics.nodeOverlapArea layVpsc, 1.0e~6)
    end

  (* ---- 5. Oversized canvas / DPI rasterization & invalid scene limits ---- *)

  fun testBomb5CanvasDpiRasterLimits () : bool =
    let
      val book = FontBook.default ()
      val dSmall = GV.chain () [0, 1, 2]
      val g3 = GV.graphOf dSmall
      val d3 = GV3.diagram3d g3
    in
      raisesRasterLimit ("graphviz-gigapixel-100k", fn () =>
        GV.toImage (book, {dpi = 72.0, supersample = 1}) (GV.withSizePt (100000.0, 100000.0) dSmall))
      andalso raisesRasterLimit ("graphviz-huge-dpi-1e8", fn () =>
        GV.toImage (book, {dpi = 1.0e8, supersample = 1}) (GV.withSizePt (100.0, 100.0) dSmall))
      andalso raisesRasterLimit ("graphviz3d-gigapixel-100k", fn () =>
        GV3.toImage (book, {dpi = 72.0, supersample = 1}) (GV3.withSizePt (100000.0, 100000.0) d3))
      andalso raisesGraphCode ("graphviz-zero-size", GraphError.InvalidArgument, fn () =>
        GV.compile book (GV.withSizePt (0.0, 100.0) dSmall))
      andalso raisesGraphCode ("graphviz-nan-size", GraphError.InvalidArgument, fn () =>
        GV.compile book (GV.withSizePt (nan, 100.0) dSmall))
      andalso raisesGraphCode ("graphviz-inf-size", GraphError.InvalidArgument, fn () =>
        GV.compile book (GV.withSizePt (posInf, 100.0) dSmall))
      andalso raisesGraphCode ("graphviz3d-nan-size", GraphError.InvalidArgument, fn () =>
        GV3.compile book (GV3.withSizePt (nan, 100.0) d3))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "graphviz-bomb-bound",
      checks = [
        ("coincident-nan-softening", testBomb1CoincidentAndNanSoftening),
        ("barnes-hut-coincident", testBomb2BarnesHutCoincident),
        ("sugiyama-dummy-explosion", testBomb3SugiyamaDummyExplosion),
        ("ortho-channel-overlap", testBomb4OrthoChannelAndOverlap),
        ("canvas-dpi-raster-limits", testBomb5CanvasDpiRasterLimits)
      ]
    }
end

val () = GraphVizBombBound.main ()
