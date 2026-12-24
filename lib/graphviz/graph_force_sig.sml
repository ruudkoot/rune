(* Force-directed, stress majorization, spectral, constrained, and multilevel
   2D graph layout engines with steppable incremental state, warm-starting,
   and pinned nodes.

   Area: Graphics *)
signature GRAPH_FORCE =
sig
  (* ---- Types and algorithms ---- *)

  (* Force-directed, stress, spectral, and multilevel layout algorithms. *)
  datatype algorithm =
      KamadaKawai         (* Neato-style Kamada-Kawai spring model via damped 2x2 Newton sweeps. *)
    | StressMajorization  (* Gansner-Koren-North stress majorization via `SparseKrylov`/`SparseChol`. *)
    | PivotMds            (* Brandes-Pich landmark PivotMDS spectral distance projection. *)
    | IpsepCola           (* IPSep-CoLa stress majorization with VPSC separation constraints. *)
    | SpectralHall        (* Hall spectral layout via smallest Laplacian eigenvectors. *)
    | FruchtermanReingold (* Classic Fruchterman-Reingold force layout (exact or Barnes-Hut). *)
    | YifanHuSfdp         (* Yifan Hu / sfdp multilevel layout with Barnes-Hut and adaptive cooling. *)
    | Fmmm                (* OGDF Fast Multipole Multilevel Method with quadrupole expansion. *)
    | ForceAtlas2         (* Gephi ForceAtlas2 with LinLog, hub dissuasion, and adaptive swing speed. *)
    | OpenOrd             (* Five-stage simulated annealing layout with edge cutting. *)
    | ClusterOrganic      (* Cluster-aware organic layout respecting GraphHierarchy nesting. *)

  (* Sparse linear solver backend for stress majorization. *)
  datatype linear_solver =
      SolveCg        (* Jacobi-preconditioned Conjugate Gradient (`SparseKrylov.cg`). *)
    | SolveSparseSym (* Direct AMD + sparse Cholesky factorization (`SparseChol.solve`). *)

  (* Declarative placement constraint for IPSep-CoLa (`IpsepCola`). *)
  datatype constraint =
      SepX of {left : Graph.node_id, right : Graph.node_id, gap : real}   (* Enforce `x_left + gap <= x_right`. *)
    | SepY of {top : Graph.node_id, bottom : Graph.node_id, gap : real}   (* Enforce `y_top + gap <= y_bottom`. *)
    | AlignX of Graph.node_id list                                        (* Align listed nodes on one vertical line. *)
    | AlignY of Graph.node_id list                                        (* Align listed nodes on one horizontal line. *)

  (* Simulated-annealing phase in OpenOrd (`OpenOrd`). *)
  datatype openord_stage =
      StageLiquid    (* High-temperature initial expansion phase. *)
    | StageExpansion (* Cluster separation phase with edge cutting. *)
    | StageCooldown  (* Rapid cooling phase with edge cutting. *)
    | StageCrunch    (* Cluster compaction phase with relaxed edge cutting. *)
    | StageSimmer    (* Final low-temperature local refinement phase. *)
    | StageDone      (* Annealing schedule completed. *)

  (* Configuration for Kamada-Kawai and Stress Majorization (`KamadaKawai`, `StressMajorization`). *)
  type stress_options = {
    edgeLengthPt : real,
    weightAlpha : real,
    linearSolver : linear_solver,
    solverTol : real,
    disconnectedGapPt : real
  }

  (* Configuration for Brandes-Pich PivotMDS (`PivotMds`). *)
  type pivot_mds_options = {
    pivots : int,
    edgeLengthPt : real,
    refineIterations : int
  }

  (* Configuration for IPSep-CoLa constrained stress majorization (`IpsepCola`). *)
  type cola_options = {
    edgeLengthPt : real,
    constraints : constraint list,
    preventOverlap : bool,
    nodePaddingPt : real,
    clusterPaddingPt : real,
    linearSolver : linear_solver
  }

  (* Configuration for Hall spectral layout (`SpectralHall`). *)
  type spectral_options = {
    normalized : bool,
    scalePt : real,
    eigenTol : real,
    eigenMaxIter : int
  }

  (* Configuration for Fruchterman-Reingold (`FruchtermanReingold`). *)
  type fr_options = {
    idealLengthPt : real,
    initialTempPt : real,
    coolingRate : real,
    barnesHut : bool,
    theta : real,
    gravity : real
  }

  (* Configuration for Yifan Hu / sfdp multilevel layout (`YifanHuSfdp`). *)
  type sfdp_options = {
    idealLengthPt : real,
    coarsenTargetNodes : int,
    coarsenMaxLevels : int,
    barnesHutTheta : real,
    repulsionExponent : real,
    adaptiveStep : real,
    stepFactor : real
  }

  (* Configuration for OGDF Fast Multipole Multilevel Method (`Fmmm`). *)
  type fmmm_options = {
    idealLengthPt : real,
    coarsenTargetNodes : int,
    coarsenMaxLevels : int,
    barnesHutTheta : real,
    useQuadrupole : bool,
    springStrength : real,
    repulsionStrength : real
  }

  (* Configuration for Gephi ForceAtlas2 (`ForceAtlas2`). *)
  type force_atlas2_options = {
    scalingRatio : real,
    gravity : real,
    strongGravity : bool,
    linLog : bool,
    dissuadeHubs : bool,
    edgeWeightInfluence : real,
    preventOverlap : bool,
    nodePaddingPt : real,
    barnesHut : bool,
    barnesHutTheta : real,
    jitterTolerance : real,
    speedRatio : real
  }

  (* Configuration for OpenOrd simulated annealing (`OpenOrd`). *)
  type openord_options = {
    idealLengthPt : real,
    edgeCut : real,
    liquidFrac : real,
    expansionFrac : real,
    cooldownFrac : real,
    crunchFrac : real,
    simmerFrac : real
  }

  (* Configuration for cluster-aware organic layout (`ClusterOrganic`). *)
  type cluster_organic_options = {
    idealLengthPt : real,
    intraClusterScale : real,
    interClusterScale : real,
    clusterGravity : real,
    clusterRepulsion : real,
    clusterPaddingPt : real,
    barnesHut : bool,
    barnesHutTheta : real
  }

  (* Complete configuration record for force-directed, stress, and multilevel layout. *)
  type options = {
    algorithm : algorithm,
    maxIterations : int,
    tol : real,
    seed : Word64.word,
    edgeWeight : Graph.edge_id -> real option,
    defaultNodeSize : Geom2d.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> Geom2d.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    initialPositions : (Graph.node_id * Geom2d.point) list option,
    warmStart : GraphGeom.layout option,
    pinned : Graph.node_id -> bool,
    pinnedPositions : (Graph.node_id * Geom2d.point) list,
    hierarchy : GraphHierarchy.t option,
    limits : GraphVizLimits.limits,
    stress : stress_options,
    pivotMds : pivot_mds_options,
    cola : cola_options,
    spectral : spectral_options,
    fr : fr_options,
    sfdp : sfdp_options,
    fmmm : fmmm_options,
    forceAtlas2 : force_atlas2_options,
    openOrd : openord_options,
    clusterOrganic : cluster_organic_options
  }

  (* Opaque immutable steppable state for any `GraphForce` solver. *)
  type state

  (* Detailed layout result including final geometry, iteration count, and energy.

     Figure: Stress Majorization and ForceAtlas2 layouts on a 12-node barbell-ring graph.

         let
           val _ = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = List.tabulate (12, fn i => i),
             edges = [
               (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 5, ()), (5, 0, ()),
               (0, 3, ()), (1, 4, ()), (2, 5, ()),
               (6, 7, ()), (7, 8, ()), (8, 9, ()), (9, 10, ()), (10, 11, ()), (11, 6, ()),
               (6, 9, ()), (7, 10, ()), (8, 11, ()),
               (2, 6, ()), (5, 9, ())
             ]
           }
           val oStress = withAlgorithm StressMajorization defaultOptions
           val oFa2 = withAlgorithm ForceAtlas2 defaultOptions
           val l1 = GraphGeom.fitToBox ({minX = 16.0, minY = 16.0, maxX = 186.0, maxY = 186.0},
             {marginPt = 8.0, preserveAspect = true}) (layout oStress g)
           val l2 = GraphGeom.fitToBox ({minX = 214.0, minY = 16.0, maxX = 384.0, maxY = 186.0},
             {marginPt = 8.0, preserveAspect = true}) (layout oFa2 g)
           fun renderLay (lay : GraphGeom.layout, fillCol, strokeCol) =
             let
               val edgesN = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {
                   contours = [#segments eg],
                   style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                   paint = Draw.Solid (Color.fromRgb8 (110, 125, 145))
                 } :: acc) [] (#edges lay)
               val nodesN = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = GraphShape.Circle,
                   box = #box ng,
                   fill = SOME (Draw.Solid fillCol),
                   stroke = SOME (Draw.Solid strokeCol),
                   strokeStyle = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
                 } :: acc) [] (#nodes lay)
             in
               Draw.Group (edgesN @ nodesN)
             end
         in
           {
             widthPt = 400.0,
             heightPt = 202.0,
             background = SOME Color.white,
             root = Draw.Group [
               renderLay (l1, Color.fromRgb8 (230, 240, 255), Color.fromRgb8 (40, 80, 145)),
               renderLay (l2, Color.fromRgb8 (255, 238, 224), Color.fromRgb8 (175, 85, 35))
             ]
           }
         end *)
  type result = {
    layout : GraphGeom.layout,
    iterations : int,
    energy : real,
    converged : bool,
    openOrdStage : openord_stage option
  }

  (* ---- Defaults ---- *)

  (* Default stress and Kamada-Kawai options using `SolveCg` and `edgeLengthPt = 50.0`.

     Example: `Real.== (#edgeLengthPt defaultStress, 50.0) andalso #linearSolver defaultStress = SolveCg` *)
  val defaultStress : stress_options

  (* Default PivotMDS options using 50 landmarks and `edgeLengthPt = 50.0`.

     Figure: Comparison of `PivotMds` spectral projection and `YifanHuSfdp` multilevel layout on a 4 x 4 lattice.

         let
           val book = FontBook.default ()
           val rows = 4
           val cols = 4
           val nodes = List.tabulate (rows * cols, fn i => i)
           val hEdges = List.concat (List.tabulate (rows, fn r =>
             List.tabulate (cols - 1, fn c => (r * cols + c, r * cols + c + 1, ()))))
           val vEdges = List.concat (List.tabulate (rows - 1, fn r =>
             List.tabulate (cols, fn c => (r * cols + c, (r + 1) * cols + c, ()))))
           val g = Graph.fromEdges Graph.Undirected {nodes = nodes, edges = hEdges @ vEdges}
           val lMds = layout (withAlgorithm PivotMds defaultOptions) g
           val lSfdp = layout (withAlgorithm YifanHuSfdp defaultOptions) g
           fun drawOne (px, title, lay0 : GraphGeom.layout, fillCol, strokeCol) =
             let
               val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 178.0}, {marginPt = 8.0, preserveAspect = true}) lay0
               val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
                 Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (115, 130, 150))} :: acc) [] (#edges lay)
               val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
                 GraphShape.render {
                   shape = GraphShape.Circle, box = #box ng,
                   fill = SOME (Draw.Solid fillCol), stroke = SOME (Draw.Solid strokeCol), strokeStyle = sty
                 } :: acc) [] (#nodes lay)
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } title
               val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
             in
               Draw.Group (lbl :: (es @ ns))
             end
         in
           {
             widthPt = 398.0,
             heightPt = 188.0,
             background = SOME Color.white,
             root = Draw.Group [
               drawOne (10.0, "PivotMDS (4x4 Mesh)", lMds, Color.fromRgb8 (230, 240, 255), Color.fromRgb8 (40, 80, 145)),
               drawOne (204.0, "Yifan Hu / sfdp Multilevel", lSfdp, Color.fromRgb8 (232, 248, 238), Color.fromRgb8 (40, 125, 75))
             ]
           }
         end

     Example: `#pivots defaultPivotMds = 50 andalso #refineIterations defaultPivotMds = 0` *)
  val defaultPivotMds : pivot_mds_options

  (* Default IPSep-CoLa options with overlap prevention enabled and `edgeLengthPt = 50.0`.

     Figure: `IpsepCola` constrained stress layout enforcing `AlignY` tiers and `SepY`/`SepX` separation constraints.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (1, 4, ()), (2, 5, ()), (4, 5, ())]
           }
           val cOpts : cola_options = {
             edgeLengthPt = 42.0,
             constraints = [
               AlignY [1, 2],
               AlignY [4, 5],
               SepY {top = 0, bottom = 1, gap = 36.0},
               SepY {top = 1, bottom = 4, gap = 36.0},
               SepX {left = 1, right = 2, gap = 42.0}
             ],
             preventOverlap = true,
             nodePaddingPt = 8.0,
             clusterPaddingPt = 10.0,
             linearSolver = SolveCg
           }
           val opts : options = {
             algorithm = IpsepCola,
             maxIterations = #maxIterations defaultOptions,
             tol = #tol defaultOptions,
             seed = #seed defaultOptions,
             edgeWeight = #edgeWeight defaultOptions,
             defaultNodeSize = #defaultNodeSize defaultOptions,
             defaultNodeShape = GraphShape.RoundedBox,
             nodeSize = #nodeSize defaultOptions,
             nodeShape = fn _ => GraphShape.RoundedBox,
             initialPositions = NONE,
             warmStart = NONE,
             pinned = fn _ => false,
             pinnedPositions = [],
             hierarchy = NONE,
             limits = GraphVizLimits.defaultLimits,
             stress = defaultStress,
             pivotMds = defaultPivotMds,
             cola = cOpts,
             spectral = defaultSpectral,
             fr = defaultFr,
             sfdp = defaultSfdp,
             fmmm = defaultFmmm,
             forceAtlas2 = defaultForceAtlas2,
             openOrd = defaultOpenOrd,
             clusterOrganic = defaultClusterOrganic
           }
           val lay0 = layout opts g
           val lay = GraphGeom.fitToBox ({minX = 24.0, minY = 26.0, maxX = 336.0, maxY = 176.0}, {marginPt = 8.0, preserveAspect = true}) lay0
           val sty = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (85, 105, 135))} :: acc) [] (#edges lay)
           val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = #shape ng, box = #box ng,
               fill = SOME (Draw.Solid (Color.fromRgb8 (242, 236, 254))),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (95, 55, 155))),
               strokeStyle = sty
             } :: acc) [] (#nodes lay)
           val p = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
           } "IPSep-CoLa Constrained Layout (AlignY + SepY + SepX)"
           val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
         in
           {
             widthPt = 360.0,
             heightPt = 186.0,
             background = SOME Color.white,
             root = Draw.Group (lbl :: (es @ ns))
           }
         end

     Example: `#preventOverlap defaultCola andalso List.null (#constraints defaultCola)` *)
  val defaultCola : cola_options

  (* Default Hall spectral layout options using normalized Laplacian eigenvectors.

     Example: `#normalized defaultSpectral andalso Real.== (#scalePt defaultSpectral, 200.0)` *)
  val defaultSpectral : spectral_options

  (* Default Fruchterman-Reingold options with `idealLengthPt = 45.0` and Barnes-Hut enabled.

     Example: `#barnesHut defaultFr andalso Real.== (#idealLengthPt defaultFr, 45.0)` *)
  val defaultFr : fr_options

  (* Default Yifan Hu / sfdp multilevel options with adaptive step cooling.

     Example: `#coarsenTargetNodes defaultSfdp = 20 andalso Real.== (#idealLengthPt defaultSfdp, 45.0)` *)
  val defaultSfdp : sfdp_options

  (* Default OGDF FMMM options with quadrupole multipole expansion enabled.

     Example: `#useQuadrupole defaultFmmm andalso #coarsenTargetNodes defaultFmmm = 20` *)
  val defaultFmmm : fmmm_options

  (* Default Gephi ForceAtlas2 options with Barnes-Hut and adaptive swing speed.

     Example: `#barnesHut defaultForceAtlas2 andalso not (#linLog defaultForceAtlas2)` *)
  val defaultForceAtlas2 : force_atlas2_options

  (* Default 5-stage OpenOrd simulated-annealing options with `edgeCut = 0.8`.

     Example: `Real.== (#edgeCut defaultOpenOrd, 0.8) andalso Real.== (#idealLengthPt defaultOpenOrd, 45.0)` *)
  val defaultOpenOrd : openord_options

  (* Default cluster-aware organic options respecting `GraphHierarchy.t`.

     Figure: `ClusterOrganic` layout tightening intra-cluster cohesion across three hierarchical communities.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Undirected {
             nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8],
             edges = [
               (0, 1, ()), (1, 2, ()), (2, 0, ()),
               (3, 4, ()), (4, 5, ()), (5, 3, ()),
               (6, 7, ()), (7, 8, ()), (8, 6, ()),
               (2, 3, ()), (5, 6, ()), (8, 0, ())
             ]
           }
           val h = GraphHierarchy.fromTree {
             root = 0,
             children = fn 0 => [1, 2, 3] | _ => [],
             nodeCluster = fn u => 1 + (u div 3),
             clusterCount = 4,
             nodeCount = 9
           }
           val opts : options = {
             algorithm = ClusterOrganic,
             maxIterations = #maxIterations defaultOptions,
             tol = #tol defaultOptions,
             seed = 0w7,
             edgeWeight = #edgeWeight defaultOptions,
             defaultNodeSize = {width = 18.0, height = 18.0},
             defaultNodeShape = GraphShape.Circle,
             nodeSize = fn _ => {width = 18.0, height = 18.0},
             nodeShape = fn _ => GraphShape.Circle,
             initialPositions = NONE,
             warmStart = NONE,
             pinned = fn _ => false,
             pinnedPositions = [],
             hierarchy = SOME h,
             limits = GraphVizLimits.defaultLimits,
             stress = defaultStress,
             pivotMds = defaultPivotMds,
             cola = defaultCola,
             spectral = defaultSpectral,
             fr = defaultFr,
             sfdp = defaultSfdp,
             fmmm = defaultFmmm,
             forceAtlas2 = defaultForceAtlas2,
             openOrd = defaultOpenOrd,
             clusterOrganic = defaultClusterOrganic
           }
           val lay0 = layout opts g
           val lay = GraphGeom.fitToBox ({minX = 20.0, minY = 26.0, maxX = 340.0, maxY = 184.0}, {marginPt = 8.0, preserveAspect = true}) lay0
           val pal = #palette VizTheme.publication
           val clusNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
             if #cluster cg = 0 then acc
             else
               let val col = Vector.sub (pal, (#cluster cg) mod Vector.length pal)
               in
                 Draw.FillAndStroke {
                   contours = DrawPath.roundedRect (#box cg, 6.0, 6.0),
                   rule = Draw.NonZero,
                   fill = Draw.Solid (Color.withAlpha 0.14 col),
                   style = {widthPt = 0.9, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [3.0, 2.0], dashOffset = 0.0},
                   stroke = Draw.Solid col
                 } :: acc
               end) [] (#clusters lay)
           val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (95, 110, 130))} :: acc) [] (#edges lay)
           val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             let val col = Vector.sub (pal, (1 + (#node ng div 3)) mod Vector.length pal)
             in
               GraphShape.render {
                 shape = GraphShape.Circle, box = #box ng,
                 fill = SOME (Draw.Solid col), stroke = SOME (Draw.Solid Color.white), strokeStyle = sty
               } :: acc
             end) [] (#nodes lay)
           val p = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
           } "Cluster-Aware Organic Layout"
           val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
         in
           {
             widthPt = 360.0,
             heightPt = 194.0,
             background = SOME Color.white,
             root = Draw.Group (lbl :: (clusNodes @ es @ ns))
           }
         end

     Example: `#barnesHut defaultClusterOrganic andalso #intraClusterScale defaultClusterOrganic < #interClusterScale defaultClusterOrganic` *)
  val defaultClusterOrganic : cluster_organic_options

  (* Default `GraphForce` options selecting `StressMajorization` and `maxIterations = 200`.

     Example: `#algorithm defaultOptions = StressMajorization andalso #maxIterations defaultOptions = 200` *)
  val defaultOptions : options

  (* `withAlgorithm alg opts` returns `opts` with `#algorithm` set to `alg`.

     Example: `#algorithm (withAlgorithm YifanHuSfdp defaultOptions) = YifanHuSfdp` *)
  val withAlgorithm : algorithm -> options -> options

  (* ---- Steppable incremental solver API ---- *)

  (* `init opts g` validates `opts` and `g` and creates the initial solver `state`.

     Raises: `GraphError.GraphError` on invalid options, negative sizes, infeasible constraints, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val st = init defaultOptions g in iteration st = 0 end` *)
  val init : options -> ('n, 'e) Graph.t -> state

  (* `step st` advances solver state `st` by one deterministic iteration (no-op if converged).

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val st = step (init defaultOptions g) in iteration st <= 1 end` *)
  val step : state -> state

  (* `stepN (st, k)` advances solver state `st` by up to `k` iterations, stopping when converged.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `k < 0`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val st = stepN (init defaultOptions g, 5) in Vector.length (positions st) = 3 end` *)
  val stepN : state * int -> state

  (* `energy st` returns the current non-negative layout energy or stress objective of `st`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} in energy (init defaultOptions g) >= 0.0 end` *)
  val energy : state -> real

  (* `converged st` returns `true` iff `st` has reached convergence or its iteration budget.

     Example: `converged (init defaultOptions (Graph.empty Graph.Undirected))` *)
  val converged : state -> bool

  (* `iteration st` returns the number of steps completed so far by `st`.

     Example: `iteration (init defaultOptions (Graph.empty Graph.Undirected)) = 0` *)
  val iteration : state -> int

  (* `positions st` returns the current `(node_id, center)` positions for all vertices in `st`.

     Example: `Vector.length (positions (init defaultOptions (Graph.empty Graph.Undirected))) = 0` *)
  val positions : state -> (Graph.node_id * Geom2d.point) vector

  (* `snapshot st` materializes the current solver state `st` as a resolved `GraphGeom.layout`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val lay = snapshot (init defaultOptions g) in Vector.length (#nodes lay) = 2 end` *)
  val snapshot : state -> GraphGeom.layout

  (* `resultOfState st` extracts the full `result` summary for solver state `st`.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val r = resultOfState (init defaultOptions g) in #iterations r = 0 end` *)
  val resultOfState : state -> result

  (* ---- High-level monolithic layout entry points ---- *)

  (* `layout opts g` runs the configured solver to convergence and returns a resolved `GraphGeom.layout`.

     Raises: `GraphError.GraphError` on invalid options, negative sizes, infeasible constraints, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` runs the configured solver to convergence and returns `result`.

     Raises: `GraphError.GraphError` on invalid options, negative sizes, infeasible constraints, or exceeded limits.

     Example: `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val r = layoutWithResult defaultOptions g in #iterations r >= 0 andalso Vector.length (#nodes (#layout r)) = 3 end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result
end
