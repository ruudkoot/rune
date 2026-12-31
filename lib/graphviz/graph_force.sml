(* Force-directed, stress majorization, spectral, constrained, and multilevel
   2D graph layout engines with steppable incremental state, warm-starting,
   and pinned nodes.

   Implements: GRAPH_FORCE *)
structure GraphForce :> GRAPH_FORCE =
struct
  structure G = Geom2d

  (* ---- Public types ---- *)

  datatype algorithm =
      KamadaKawai
    | StressMajorization
    | PivotMds
    | IpsepCola
    | SpectralHall
    | FruchtermanReingold
    | YifanHuSfdp
    | Fmmm
    | ForceAtlas2
    | OpenOrd
    | ClusterOrganic

  datatype linear_solver =
      SolveCg
    | SolveSparseSym

  datatype constraint =
      SepX of {left : Graph.node_id, right : Graph.node_id, gap : real}
    | SepY of {top : Graph.node_id, bottom : Graph.node_id, gap : real}
    | AlignX of Graph.node_id list
    | AlignY of Graph.node_id list

  datatype openord_stage =
      StageLiquid
    | StageExpansion
    | StageCooldown
    | StageCrunch
    | StageSimmer
    | StageDone

  type stress_options = {
    edgeLengthPt : real,
    weightAlpha : real,
    linearSolver : linear_solver,
    solverTol : real,
    disconnectedGapPt : real
  }

  type pivot_mds_options = {
    pivots : int,
    edgeLengthPt : real,
    refineIterations : int
  }

  type cola_options = {
    edgeLengthPt : real,
    constraints : constraint list,
    preventOverlap : bool,
    nodePaddingPt : real,
    clusterPaddingPt : real,
    linearSolver : linear_solver
  }

  type spectral_options = {
    normalized : bool,
    scalePt : real,
    eigenTol : real,
    eigenMaxIter : int
  }

  type fr_options = {
    idealLengthPt : real,
    initialTempPt : real,
    coolingRate : real,
    barnesHut : bool,
    theta : real,
    gravity : real
  }

  type sfdp_options = {
    idealLengthPt : real,
    coarsenTargetNodes : int,
    coarsenMaxLevels : int,
    barnesHutTheta : real,
    repulsionExponent : real,
    adaptiveStep : real,
    stepFactor : real
  }

  type fmmm_options = {
    idealLengthPt : real,
    coarsenTargetNodes : int,
    coarsenMaxLevels : int,
    barnesHutTheta : real,
    useQuadrupole : bool,
    springStrength : real,
    repulsionStrength : real
  }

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

  type openord_options = {
    idealLengthPt : real,
    edgeCut : real,
    liquidFrac : real,
    expansionFrac : real,
    cooldownFrac : real,
    crunchFrac : real,
    simmerFrac : real
  }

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

  type options = {
    algorithm : algorithm,
    maxIterations : int,
    tol : real,
    seed : Word64.word,
    edgeWeight : Graph.edge_id -> real option,
    defaultNodeSize : G.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> G.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    initialPositions : (Graph.node_id * G.point) list option,
    warmStart : GraphGeom.layout option,
    pinned : Graph.node_id -> bool,
    pinnedPositions : (Graph.node_id * G.point) list,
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

  type result = {
    layout : GraphGeom.layout,
    iterations : int,
    energy : real,
    converged : bool,
    openOrdStage : openord_stage option
  }

  (* ---- Default configurations ---- *)

  val defaultStress : stress_options = {
    edgeLengthPt = 50.0,
    weightAlpha = 2.0,
    linearSolver = SolveCg,
    solverTol = 1.0e~8,
    disconnectedGapPt = 80.0
  }

  val defaultPivotMds : pivot_mds_options = {
    pivots = 50,
    edgeLengthPt = 50.0,
    refineIterations = 0
  }

  val defaultCola : cola_options = {
    edgeLengthPt = 50.0,
    constraints = [],
    preventOverlap = true,
    nodePaddingPt = 8.0,
    clusterPaddingPt = 14.0,
    linearSolver = SolveCg
  }

  val defaultSpectral : spectral_options = {
    normalized = true,
    scalePt = 200.0,
    eigenTol = 1.0e~8,
    eigenMaxIter = 800
  }

  val defaultFr : fr_options = {
    idealLengthPt = 45.0,
    initialTempPt = 0.0,
    coolingRate = 0.95,
    barnesHut = true,
    theta = 0.8,
    gravity = 0.02
  }

  val defaultSfdp : sfdp_options = {
    idealLengthPt = 45.0,
    coarsenTargetNodes = 20,
    coarsenMaxLevels = 16,
    barnesHutTheta = 0.8,
    repulsionExponent = 1.0,
    adaptiveStep = 0.9,
    stepFactor = 1.0
  }

  val defaultFmmm : fmmm_options = {
    idealLengthPt = 45.0,
    coarsenTargetNodes = 20,
    coarsenMaxLevels = 16,
    barnesHutTheta = 0.7,
    useQuadrupole = true,
    springStrength = 1.0,
    repulsionStrength = 1.0
  }

  val defaultForceAtlas2 : force_atlas2_options = {
    scalingRatio = 30.0,
    gravity = 1.0,
    strongGravity = false,
    linLog = false,
    dissuadeHubs = false,
    edgeWeightInfluence = 1.0,
    preventOverlap = false,
    nodePaddingPt = 4.0,
    barnesHut = true,
    barnesHutTheta = 1.2,
    jitterTolerance = 1.0,
    speedRatio = 1.0
  }

  val defaultOpenOrd : openord_options = {
    idealLengthPt = 45.0,
    edgeCut = 0.8,
    liquidFrac = 0.25,
    expansionFrac = 0.25,
    cooldownFrac = 0.25,
    crunchFrac = 0.15,
    simmerFrac = 0.10
  }

  val defaultClusterOrganic : cluster_organic_options = {
    idealLengthPt = 45.0,
    intraClusterScale = 0.75,
    interClusterScale = 1.8,
    clusterGravity = 0.35,
    clusterRepulsion = 1.5,
    clusterPaddingPt = 16.0,
    barnesHut = true,
    barnesHutTheta = 0.8
  }

  val defaultOptions : options = {
    algorithm = StressMajorization,
    maxIterations = 200,
    tol = 1.0e~4,
    seed = 0w1,
    edgeWeight = fn _ => NONE,
    defaultNodeSize = {width = 28.0, height = 28.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 28.0, height = 28.0},
    nodeShape = fn _ => GraphShape.Circle,
    initialPositions = NONE,
    warmStart = NONE,
    pinned = fn _ => false,
    pinnedPositions = [],
    hierarchy = NONE,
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

  fun withAlgorithm (alg : algorithm) (opts : options) : options = {
    algorithm = alg,
    maxIterations = #maxIterations opts,
    tol = #tol opts,
    seed = #seed opts,
    edgeWeight = #edgeWeight opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPositions = #initialPositions opts,
    warmStart = #warmStart opts,
    pinned = #pinned opts,
    pinnedPositions = #pinnedPositions opts,
    hierarchy = #hierarchy opts,
    limits = #limits opts,
    stress = #stress opts,
    pivotMds = #pivotMds opts,
    cola = #cola opts,
    spectral = #spectral opts,
    fr = #fr opts,
    sfdp = #sfdp opts,
    fmmm = #fmmm opts,
    forceAtlas2 = #forceAtlas2 opts,
    openOrd = #openOrd opts,
    clusterOrganic = #clusterOrganic opts
  }

  (* ---- Internal context and solver state ---- *)

  type edge_rec = {
    eid : Graph.edge_id,
    u : int,
    v : int,
    weight : real
  }

  type simple_edge = {
    u : int,
    v : int,
    weight : real
  }

  type context = {
    n : int,
    m : int,
    nodeIds : Graph.node_id vector,
    nodeToDense : Graph.node_id -> int option,
    nodeSizes : G.size vector,
    nodeShapes : GraphShape.t vector,
    nodeRadii : real vector,
    pinned : bool vector,
    pinX : real vector,
    pinY : real vector,
    hasAnyPinned : bool,
    rawEdges : edge_rec vector,
    simpleEdges : simple_edge vector,
    adj : (int * real) list vector,
    csr : GraphCsr.t,
    opts : options,
    clusterOf : int vector,
    clusterCount : int,
    clusterPaddingPt : real
  }

  type ml_level = {
    csr : GraphCsr.t,
    masses : real vector,
    edges : simple_edge vector,
    idealLen : real,
    perLevelMaxIter : int,
    fineToCoarse : int vector
  }

  type cola_prepared = {
    repX : int vector,
    repY : int vector,
    numGroupsX : int,
    numGroupsY : int,
    sepX : {left : int, right : int, gap : real} list,
    sepY : {top : int, bottom : int, gap : real} list,
    topoRankX : int vector,
    topoRankY : int vector,
    groupPinX : (real option) vector,
    groupPinY : (real option) vector,
    overlapTargets : bool
  }

  datatype engine_state =
      StKamadaKawai of {
        distMat : real vector,
        stiffMat : real vector,
        targetMat : real vector,
        edgeLen : real
      }
    | StStressMaj of {
        distMat : real vector,
        weightMat : real vector,
        targetMat : real vector,
        lwMat : SparseMat.f64,
        freeIndices : int vector,
        origToFree : int vector
      }
    | StPivotMds of {
        pivots : int vector,
        pivDist : real vector,
        cMat : real vector,
        projected : bool,
        refineLeft : int,
        localPairs : (int * int * real * real) vector,
        lwLocal : SparseMat.f64,
        freeIndices : int vector,
        origToFree : int vector
      }
    | StCola of {
        distMat : real vector,
        weightMat : real vector,
        targetMat : real vector,
        diagWeight : real vector,
        prepared : cola_prepared
      }
    | StSpectral of {
        solved : bool
      }
    | StFr of {
        temp : real
      }
    | StMultilevel of {
        isFmmm : bool,
        levels : ml_level vector,
        curLevel : int,
        curX : real vector,
        curY : real vector,
        levelIter : int,
        stepSize : real,
        progress : int,
        prevEnergy : real
      }
    | StForceAtlas2 of {
        degrees : real vector,
        prevFx : real vector,
        prevFy : real vector,
        globalSpeed : real
      }
    | StOpenOrd of {
        stage : openord_stage,
        edgeCuts : real vector,
        rng : Random.gen,
        liquidEnd : int,
        expEnd : int,
        coolEnd : int,
        crunchEnd : int,
        simmerEnd : int
      }
    | StClusterOrganic of {
        temp : real
      }

  datatype state = State of {
    ctx : context,
    x : real vector,
    y : real vector,
    iter : int,
    curEnergy : real,
    isConverged : bool,
    eng : engine_state
  }

  (* ---- Numeric and deterministic tie-breaking helpers ---- *)

  val twoPi = 2.0 * Math.pi

  fun failArg msg = GraphError.fail (GraphError.InvalidArgument, msg)

  fun checkFinitePos (name : string, v : real) : unit =
    if not (Real.isFinite v) orelse v <= 0.0 then
      failArg (name ^ " must be finite and positive")
    else ()

  fun checkFiniteNonNeg (name : string, v : real) : unit =
    if not (Real.isFinite v) orelse v < 0.0 then
      failArg (name ^ " must be finite and non-negative")
    else ()

  (* Deterministic antisymmetric unit vector for coincident nodes (i <> j). *)
  fun pairUnitDir (i : int, j : int) : real * real =
    let
      val (a, b, sgn) = if i < j then (i, j, 1.0) else (j, i, ~1.0)
      val a' = a mod 1021
      val b' = b mod 1021
      val h = ((a' * 73 + b' * 179 + 17) mod 1021 + 1021) mod 1021
      val ang = twoPi * Real.fromInt h / 1021.0
    in
      (sgn * Math.cos ang, sgn * Math.sin ang)
    end

  fun nodeNudgeDir (i : int) : real * real =
    let
      val i' = i mod 4099
      val h = ((i' * 265443 + 37) mod 4099 + 4099) mod 4099
      val ang = twoPi * Real.fromInt h / 4099.0
    in
      (Math.cos ang, Math.sin ang)
    end

  fun safeHypot (dx : real, dy : real) : real =
    if not (Real.isFinite dx andalso Real.isFinite dy) then Real.posInf
    else
      let
        val ax = Real.abs dx
        val ay = Real.abs dy
        val m = Real.max (ax, ay)
      in
        if m <= 0.0 then 0.0
        else if m <= 1.0e100 andalso m >= 1.0e~100 then
          Math.sqrt (dx * dx + dy * dy)
        else
          let val sx = ax / m val sy = ay / m
          in m * Math.sqrt (sx * sx + sy * sy) end
      end

  (* Separates coincident unpinned nodes deterministically in O(n log n + k) so
     Barnes-Hut quadtrees never collapse multiple distinct nodes into one point. *)
  fun separateCoincident (n : int, pinned : bool vector, minSoft : real,
                          xArr : real array, yArr : real array) : unit =
    if n <= 1 then ()
    else
      let
        val eps = minSoft * 0.25
        val xOrig = Array.vector xArr
        val yOrig = Array.vector yArr
        val order = Array.tabulate (n, fn i => i)
        val () = ArraySort.sort (fn (i, j) =>
          case Real.compare (Vector.sub (xOrig, i), Vector.sub (xOrig, j)) of
            EQUAL =>
              (case Real.compare (Vector.sub (yOrig, i), Vector.sub (yOrig, j)) of
                 EQUAL => Int.compare (i, j)
               | ord => ord)
          | ord => ord) order
        val moved = Array.array (n, false)
        val dupCount = ref 0
        fun nudge (u : int) =
          let
            val k = !dupCount + 1
            val () = dupCount := k
            val rad = minSoft * (1.0 + 0.05 * Real.fromInt k)
            val (ux, uy) = nodeNudgeDir u
          in
            Array.update (xArr, u, Array.sub (xArr, u) + rad * ux);
            Array.update (yArr, u, Array.sub (yArr, u) + rad * uy);
            Array.update (moved, u, true)
          end
        fun scan idx =
          if idx + 1 >= n then ()
          else
            let
              val i = Array.sub (order, idx)
            in
              if Array.sub (moved, i) then scan (idx + 1)
              else
                let
                  val xi = Vector.sub (xOrig, i)
                  val yi = Vector.sub (yOrig, i)
                  val pi = Vector.sub (pinned, i)
                  fun inner jdx =
                    if jdx >= n then ()
                    else
                      let
                        val j = Array.sub (order, jdx)
                        val xj = Vector.sub (xOrig, j)
                      in
                        if xj - xi > eps then ()
                        else
                          (if not (Array.sub (moved, j))
                              andalso Real.abs (Vector.sub (yOrig, j) - yi) <= eps
                           then
                             if not (Vector.sub (pinned, j)) then nudge j
                             else if not pi andalso not (Array.sub (moved, i)) then nudge i
                             else ()
                           else ();
                           inner (jdx + 1))
                      end
                in
                  inner (idx + 1);
                  scan (idx + 1)
                end
            end
      in
        scan 0
      end

  fun maxVecDiff (n : int, pinned : bool vector,
                  x0 : real vector, y0 : real vector,
                  x1 : real array, y1 : real array) : real =
    let
      fun loop (i, mx) =
        if i >= n then mx
        else if Vector.sub (pinned, i) then loop (i + 1, mx)
        else
          let
            val dx = Array.sub (x1, i) - Vector.sub (x0, i)
            val dy = Array.sub (y1, i) - Vector.sub (y0, i)
            val d = Math.sqrt (dx * dx + dy * dy)
          in
            loop (i + 1, Real.max (mx, d))
          end
    in
      loop (0, 0.0)
    end

  fun clampDisp (dx : real, dy : real, maxStep : real) : real * real =
    if not (Real.isFinite dx) orelse not (Real.isFinite dy)
       orelse not (Real.isFinite maxStep) orelse maxStep <= 0.0
    then (0.0, 0.0)
    else
      let
        val m = Real.max (Real.abs dx, Real.abs dy)
      in
        if m <= 1.0e100 andalso m >= 1.0e~100 then
          let val d2 = dx * dx + dy * dy
          in
            if d2 <= 1.0e~30 then (0.0, 0.0)
            else
              let val d = Math.sqrt d2
              in
                if d <= maxStep then (dx, dy)
                else (dx * (maxStep / d), dy * (maxStep / d))
              end
          end
        else if m <= 1.0e~15 then (0.0, 0.0)
        else
          let
            val sx = dx / m
            val sy = dy / m
            val r = Math.sqrt (sx * sx + sy * sy)
            val d = m * r
          in
            if Real.isFinite d andalso d <= maxStep then (dx, dy)
            else (sx * (maxStep / r), sy * (maxStep / r))
          end
      end

  (* ---- Validation and context construction ---- *)

  fun validateOptions (opts : options) : unit =
    let
      val () = GraphVizLimits.validate (#limits opts)
      val () =
        if #maxIterations opts < 0 then failArg "maxIterations must be non-negative"
        else if #maxIterations opts > #maxIterations (#limits opts) then
          GraphError.fail (GraphError.LimitExceeded, "maxIterations exceeds limits")
        else ()
      val () = checkFiniteNonNeg ("tol", #tol opts)
      val () =
        let val sz = #defaultNodeSize opts
        in
          checkFiniteNonNeg ("defaultNodeSize.width", #width sz);
          checkFiniteNonNeg ("defaultNodeSize.height", #height sz)
        end
      val () =
        case #algorithm opts of
          KamadaKawai =>
            (checkFinitePos ("stress.edgeLengthPt", #edgeLengthPt (#stress opts));
             checkFiniteNonNeg ("stress.weightAlpha", #weightAlpha (#stress opts));
             checkFinitePos ("stress.solverTol", #solverTol (#stress opts));
             checkFinitePos ("stress.disconnectedGapPt", #disconnectedGapPt (#stress opts)))
        | StressMajorization =>
            (checkFinitePos ("stress.edgeLengthPt", #edgeLengthPt (#stress opts));
             checkFiniteNonNeg ("stress.weightAlpha", #weightAlpha (#stress opts));
             checkFinitePos ("stress.solverTol", #solverTol (#stress opts));
             checkFinitePos ("stress.disconnectedGapPt", #disconnectedGapPt (#stress opts)))
        | PivotMds =>
            (if #pivots (#pivotMds opts) < 1 then failArg "pivotMds.pivots must be >= 1" else ();
             if #refineIterations (#pivotMds opts) < 0 then failArg "pivotMds.refineIterations must be >= 0" else ();
             checkFinitePos ("pivotMds.edgeLengthPt", #edgeLengthPt (#pivotMds opts)))
        | IpsepCola =>
            (checkFinitePos ("cola.edgeLengthPt", #edgeLengthPt (#cola opts));
             checkFiniteNonNeg ("cola.nodePaddingPt", #nodePaddingPt (#cola opts));
             checkFiniteNonNeg ("cola.clusterPaddingPt", #clusterPaddingPt (#cola opts)))
        | SpectralHall =>
            (checkFinitePos ("spectral.scalePt", #scalePt (#spectral opts));
             checkFinitePos ("spectral.eigenTol", #eigenTol (#spectral opts));
             if #eigenMaxIter (#spectral opts) < 1 then failArg "spectral.eigenMaxIter must be >= 1" else ())
        | FruchtermanReingold =>
            (checkFinitePos ("fr.idealLengthPt", #idealLengthPt (#fr opts));
             checkFiniteNonNeg ("fr.initialTempPt", #initialTempPt (#fr opts));
             if not (Real.isFinite (#coolingRate (#fr opts)))
                orelse #coolingRate (#fr opts) <= 0.0
                orelse #coolingRate (#fr opts) > 1.0
             then failArg "fr.coolingRate must be in (0, 1]"
             else ();
             checkFiniteNonNeg ("fr.theta", #theta (#fr opts));
             checkFiniteNonNeg ("fr.gravity", #gravity (#fr opts)))
        | YifanHuSfdp =>
            (checkFinitePos ("sfdp.idealLengthPt", #idealLengthPt (#sfdp opts));
             if #coarsenTargetNodes (#sfdp opts) < 1 then failArg "sfdp.coarsenTargetNodes must be >= 1" else ();
             if #coarsenMaxLevels (#sfdp opts) < 0 then failArg "sfdp.coarsenMaxLevels must be >= 0" else ();
             checkFiniteNonNeg ("sfdp.barnesHutTheta", #barnesHutTheta (#sfdp opts));
             checkFinitePos ("sfdp.repulsionExponent", #repulsionExponent (#sfdp opts));
             if not (Real.isFinite (#adaptiveStep (#sfdp opts)))
                orelse #adaptiveStep (#sfdp opts) <= 0.0
                orelse #adaptiveStep (#sfdp opts) >= 1.0
             then failArg "sfdp.adaptiveStep must be in (0, 1)"
             else ();
             checkFinitePos ("sfdp.stepFactor", #stepFactor (#sfdp opts)))
        | Fmmm =>
            (checkFinitePos ("fmmm.idealLengthPt", #idealLengthPt (#fmmm opts));
             if #coarsenTargetNodes (#fmmm opts) < 1 then failArg "fmmm.coarsenTargetNodes must be >= 1" else ();
             if #coarsenMaxLevels (#fmmm opts) < 0 then failArg "fmmm.coarsenMaxLevels must be >= 0" else ();
             checkFiniteNonNeg ("fmmm.barnesHutTheta", #barnesHutTheta (#fmmm opts));
             checkFiniteNonNeg ("fmmm.springStrength", #springStrength (#fmmm opts));
             checkFiniteNonNeg ("fmmm.repulsionStrength", #repulsionStrength (#fmmm opts)))
        | ForceAtlas2 =>
            (checkFinitePos ("forceAtlas2.scalingRatio", #scalingRatio (#forceAtlas2 opts));
             checkFiniteNonNeg ("forceAtlas2.gravity", #gravity (#forceAtlas2 opts));
             checkFiniteNonNeg ("forceAtlas2.edgeWeightInfluence", #edgeWeightInfluence (#forceAtlas2 opts));
             checkFiniteNonNeg ("forceAtlas2.nodePaddingPt", #nodePaddingPt (#forceAtlas2 opts));
             checkFiniteNonNeg ("forceAtlas2.barnesHutTheta", #barnesHutTheta (#forceAtlas2 opts));
             checkFinitePos ("forceAtlas2.jitterTolerance", #jitterTolerance (#forceAtlas2 opts));
             checkFinitePos ("forceAtlas2.speedRatio", #speedRatio (#forceAtlas2 opts)))
        | OpenOrd =>
            (checkFinitePos ("openOrd.idealLengthPt", #idealLengthPt (#openOrd opts));
             if not (Real.isFinite (#edgeCut (#openOrd opts)))
                orelse #edgeCut (#openOrd opts) < 0.0
                orelse #edgeCut (#openOrd opts) > 1.0
             then failArg "openOrd.edgeCut must be in [0, 1]"
             else ();
             checkFiniteNonNeg ("openOrd.liquidFrac", #liquidFrac (#openOrd opts));
             checkFiniteNonNeg ("openOrd.expansionFrac", #expansionFrac (#openOrd opts));
             checkFiniteNonNeg ("openOrd.cooldownFrac", #cooldownFrac (#openOrd opts));
             checkFiniteNonNeg ("openOrd.crunchFrac", #crunchFrac (#openOrd opts));
             checkFiniteNonNeg ("openOrd.simmerFrac", #simmerFrac (#openOrd opts)))
        | ClusterOrganic =>
            (checkFinitePos ("clusterOrganic.idealLengthPt", #idealLengthPt (#clusterOrganic opts));
             checkFinitePos ("clusterOrganic.intraClusterScale", #intraClusterScale (#clusterOrganic opts));
             checkFinitePos ("clusterOrganic.interClusterScale", #interClusterScale (#clusterOrganic opts));
             checkFiniteNonNeg ("clusterOrganic.clusterGravity", #clusterGravity (#clusterOrganic opts));
             checkFiniteNonNeg ("clusterOrganic.clusterRepulsion", #clusterRepulsion (#clusterOrganic opts));
             checkFiniteNonNeg ("clusterOrganic.clusterPaddingPt", #clusterPaddingPt (#clusterOrganic opts));
             checkFiniteNonNeg ("clusterOrganic.barnesHutTheta", #barnesHutTheta (#clusterOrganic opts)))
    in
      ()
    end

  fun buildContext (opts : options, g : ('n, 'e) Graph.t) : context * real vector * real vector =
    let
      val () = validateOptions opts
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (#limits opts, n)
      val () = GraphVizLimits.checkEdges (#limits opts, m)

      val nodeIdsList = Graph.nodeIds g
      val nodeIds = Vector.fromList nodeIdsList
      val idMap =
        let
          fun ins (idx, [], acc) = acc
            | ins (idx, u :: us, acc) = ins (idx + 1, us, IntMap.insert (acc, u, idx))
        in
          ins (0, nodeIdsList, IntMap.empty)
        end
      fun nodeToDense u = IntMap.find (idMap, u)

      val nodeSizes = Vector.tabulate (n, fn i =>
        let
          val u = Vector.sub (nodeIds, i)
          val sz = #nodeSize opts u
        in
          checkFiniteNonNeg ("nodeSize.width", #width sz);
          checkFiniteNonNeg ("nodeSize.height", #height sz);
          sz
        end)

      val nodeShapes = Vector.tabulate (n, fn i => #nodeShape opts (Vector.sub (nodeIds, i)))
      val nodeRadii = Vector.tabulate (n, fn i =>
        let val sz = Vector.sub (nodeSizes, i)
        in 0.5 * Math.sqrt (#width sz * #width sz + #height sz * #height sz) end)

      val rawEdgesList =
        List.map (fn (eid, info) =>
          let
            val w =
              case #edgeWeight opts eid of
                SOME v => (checkFinitePos ("edgeWeight", v); v)
              | NONE => 1.0
            val u = valOf (nodeToDense (#src info))
            val v = valOf (nodeToDense (#dst info))
          in
            {eid = eid, u = u, v = v, weight = w}
          end) (Graph.edges g)
      val rawEdges = Vector.fromList rawEdgesList

      (* Deduplicate undirected simple edges (ignoring self-loops). *)
      val simpleEdgesList =
        let
          val pairs = ref ([] : (int * int * real) list)
          val () = List.app (fn {u, v, weight, ...} =>
            if u <> v then
              let val (a, b) = if u < v then (u, v) else (v, u)
              in pairs := (a, b, weight) :: !pairs end
            else ()) rawEdgesList
          val sorted = ListSort.sort (fn ((a1, b1, _), (a2, b2, _)) =>
            case Int.compare (a1, a2) of
              EQUAL => Int.compare (b1, b2)
            | ord => ord) (!pairs)
          fun merge ([], acc) = List.rev acc
            | merge ((a, b, w) :: tl, []) = merge (tl, [{u = a, v = b, weight = w}])
            | merge ((a, b, w) :: tl, (top as {u = a0, v = b0, weight = w0}) :: acc) =
                if a = a0 andalso b = b0 then
                  merge (tl, {u = a0, v = b0, weight = w0 + w} :: acc)
                else
                  merge (tl, {u = a, v = b, weight = w} :: top :: acc)
        in
          merge (sorted, [])
        end
      val simpleEdges = Vector.fromList simpleEdgesList

      val adjArr = Array.array (n, [] : (int * real) list)
      val () = List.app (fn {u, v, weight} =>
        (Array.update (adjArr, u, (v, weight) :: Array.sub (adjArr, u));
         Array.update (adjArr, v, (u, weight) :: Array.sub (adjArr, v)))) simpleEdgesList
      val adj = Vector.tabulate (n, fn i => List.rev (Array.sub (adjArr, i)))

      val csr =
        GraphCsr.fromEdges {
          direction = GraphCsr.Undirected,
          nodeCount = n,
          edges = List.map (fn {u, v, weight} =>
            {src = u, dst = v, weight = weight, directed = false}) simpleEdgesList
        }

      (* Initial positions & pinning *)
      val xArr = Array.array (n, 0.0)
      val yArr = Array.array (n, 0.0)
      val hasPos = Array.array (n, false)
      val pinArr = Array.tabulate (n, fn i => #pinned opts (Vector.sub (nodeIds, i)))

      val () =
        case #warmStart opts of
          NONE => ()
        | SOME lay =>
            Vector.app (fn ng =>
              case nodeToDense (#node ng) of
                SOME i =>
                  let val c = #center ng
                  in
                    if G.isFinitePoint c then
                      (Array.update (xArr, i, #x c);
                       Array.update (yArr, i, #y c);
                       Array.update (hasPos, i, true))
                    else ()
                  end
              | NONE => ()) (#nodes lay)

      val () =
        case #initialPositions opts of
          NONE => ()
        | SOME lst =>
            List.app (fn (u, p) =>
              if not (G.isFinitePoint p) then failArg "non-finite point in initialPositions"
              else
                case nodeToDense u of
                  SOME i =>
                    (Array.update (xArr, i, #x p);
                     Array.update (yArr, i, #y p);
                     Array.update (hasPos, i, true))
                | NONE => ()) lst

      val () =
        List.app (fn (u, p) =>
          if not (G.isFinitePoint p) then failArg "non-finite point in pinnedPositions"
          else
            case nodeToDense u of
              SOME i =>
                (Array.update (xArr, i, #x p);
                 Array.update (yArr, i, #y p);
                 Array.update (hasPos, i, true);
                 Array.update (pinArr, i, true))
            | NONE => ()) (#pinnedPositions opts)

      (* Fill unplaced nodes with deterministic golden-angle phyllotaxis spiral *)
      val baseScale =
        case #algorithm opts of
          KamadaKawai => #edgeLengthPt (#stress opts)
        | StressMajorization => #edgeLengthPt (#stress opts)
        | PivotMds => #edgeLengthPt (#pivotMds opts)
        | IpsepCola => #edgeLengthPt (#cola opts)
        | SpectralHall => #scalePt (#spectral opts) * 0.2
        | FruchtermanReingold => #idealLengthPt (#fr opts)
        | YifanHuSfdp => #idealLengthPt (#sfdp opts)
        | Fmmm => #idealLengthPt (#fmmm opts)
        | ForceAtlas2 => #scalingRatio (#forceAtlas2 opts)
        | OpenOrd => #idealLengthPt (#openOrd opts)
        | ClusterOrganic => #idealLengthPt (#clusterOrganic opts)

      val () =
        let
          val (sumX, sumY, cnt) =
            let
              fun acc (i, sx, sy, c) =
                if i >= n then (sx, sy, c)
                else if Array.sub (hasPos, i) then
                  acc (i + 1, sx + Array.sub (xArr, i), sy + Array.sub (yArr, i), c + 1)
                else acc (i + 1, sx, sy, c)
            in acc (0, 0.0, 0.0, 0) end
          val cx = if cnt > 0 then sumX / Real.fromInt cnt else 0.0
          val cy = if cnt > 0 then sumY / Real.fromInt cnt else 0.0
          val golden = 2.39996322972865332
          fun fill i =
            if i >= n then ()
            else
              (if not (Array.sub (hasPos, i)) then
                 let
                   val r = 0.6 * baseScale * Math.sqrt (Real.fromInt i + 0.5)
                   val ang = Real.fromInt i * golden
                 in
                   Array.update (xArr, i, cx + r * Math.cos ang);
                   Array.update (yArr, i, cy + r * Math.sin ang)
                 end
               else ();
               fill (i + 1))
        in
          fill 0
        end

      val pinned = Array.vector pinArr
      val hasAnyPinned = Vector.exists (fn b => b) pinned
      val pinX = Array.vector xArr
      val pinY = Array.vector yArr

      (* Cluster metadata from optional hierarchy *)
      val (clusterOf, clusterCount, clusterPaddingPt) =
        case #hierarchy opts of
          NONE => (Vector.tabulate (n, fn _ => 0), if n > 0 then 1 else 0, #clusterPaddingPt (#clusterOrganic opts))
        | SOME h =>
            let
              val cc = GraphHierarchy.clusterCount h
              val hn = GraphHierarchy.nodeCount h
              val co = Vector.tabulate (n, fn i =>
                let val u = Vector.sub (nodeIds, i)
                in
                  if u >= 0 andalso u < hn then GraphHierarchy.nodeCluster (h, u)
                  else 0
                end)
              val pad =
                case #algorithm opts of
                  IpsepCola => #clusterPaddingPt (#cola opts)
                | _ => #clusterPaddingPt (#clusterOrganic opts)
            in
              (co, cc, pad)
            end

      val ctx : context = {
        n = n,
        m = m,
        nodeIds = nodeIds,
        nodeToDense = nodeToDense,
        nodeSizes = nodeSizes,
        nodeShapes = nodeShapes,
        nodeRadii = nodeRadii,
        pinned = pinned,
        pinX = pinX,
        pinY = pinY,
        hasAnyPinned = hasAnyPinned,
        rawEdges = rawEdges,
        simpleEdges = simpleEdges,
        adj = adj,
        csr = csr,
        opts = opts,
        clusterOf = clusterOf,
        clusterCount = clusterCount,
        clusterPaddingPt = clusterPaddingPt
      }
    in
      (ctx, pinX, pinY)
    end

  (* ---- Layout materialization ---- *)

  fun buildNodeBox (cx : real, cy : real, sz : G.size) : G.box =
    let
      val hw = 0.5 * #width sz
      val hh = 0.5 * #height sz
    in
      {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh}
    end

  fun buildClusters (ctx : context, nodeBoxes : G.box vector) : GraphGeom.cluster_geom vector =
    case #hierarchy (#opts ctx) of
      NONE => Vector.fromList []
    | SOME h =>
        let
          val cc = GraphHierarchy.clusterCount h
          val n = #n ctx
          val pad = #clusterPaddingPt ctx
        in
          if cc = 0 then Vector.fromList []
          else
            let
              val boxes = Array.array (cc, G.EmptyBox)
              (* Map direct nodes into clusters *)
              val () =
                let
                  fun addNodes i =
                    if i >= n then ()
                    else
                      let
                        val cid = Vector.sub (#clusterOf ctx, i)
                        val nb = G.Box (Vector.sub (nodeBoxes, i))
                      in
                        if cid >= 0 andalso cid < cc then
                          Array.update (boxes, cid, G.unionBBox (Array.sub (boxes, cid), nb))
                        else ();
                        addNodes (i + 1)
                      end
                in
                  addNodes 0
                end
              (* Process clusters in descending depth order bottom-up *)
              val order = Array.tabulate (cc, fn c => c)
              val () = ArraySort.sort (fn (a, b) =>
                Int.compare (GraphHierarchy.depth (h, b), GraphHierarchy.depth (h, a))) order
              val () =
                let
                  fun foldUp idx =
                    if idx >= cc then ()
                    else
                      let
                        val c = Array.sub (order, idx)
                        val padded = G.padBBox pad (Array.sub (boxes, c))
                        val () = Array.update (boxes, c, padded)
                      in
                        (case GraphHierarchy.parent (h, c) of
                           SOME p =>
                             Array.update (boxes, p, G.unionBBox (Array.sub (boxes, p), padded))
                         | NONE => ());
                        foldUp (idx + 1)
                      end
                in
                  foldUp 0
                end
              val out = ref ([] : GraphGeom.cluster_geom list)
              val () =
                let
                  fun collect c =
                    if c < 0 then ()
                    else
                      (case Array.sub (boxes, c) of
                         G.EmptyBox => ()
                       | G.Box b =>
                           let
                             val lp = G.pt (0.5 * (#minX b + #maxX b), #minY b + 0.5 * pad)
                           in
                             out := {cluster = c, box = b, labelPos = SOME lp} :: !out
                           end;
                       collect (c - 1))
                in
                  collect (cc - 1)
                end
            in
              Vector.fromList (!out)
            end
        end

  fun buildLayout (ctx : context, x : real vector, y : real vector) : GraphGeom.layout =
    let
      val n = #n ctx
    in
      if n = 0 then GraphGeom.emptyLayout
      else
        let
          val nodeBoxes = Vector.tabulate (n, fn i =>
            buildNodeBox (Vector.sub (x, i), Vector.sub (y, i), Vector.sub (#nodeSizes ctx, i)))
          val nodes = Vector.tabulate (n, fn i =>
            let
              val px = Vector.sub (x, i)
              val py = Vector.sub (y, i)
            in
              {
                node = Vector.sub (#nodeIds ctx, i),
                box = Vector.sub (nodeBoxes, i),
                center = G.pt (px, py),
                shape = Vector.sub (#nodeShapes ctx, i)
              }
            end)
          val edges = Vector.map (fn {eid, u, v, ...} =>
            let
              val bu = Vector.sub (nodeBoxes, u)
              val su = Vector.sub (#nodeShapes ctx, u)
              val cu = G.pt (Vector.sub (x, u), Vector.sub (y, u))
            in
              if u = v then
                let
                  val sz = Vector.sub (#nodeSizes ctx, u)
                  val rx = Real.max (12.0, 0.5 * #width sz + 14.0)
                  val ry = Real.max (12.0, 0.5 * #height sz + 14.0)
                  val p0 = G.pt (#x cu + 0.5 * #width sz, #y cu)
                  val p1 = G.pt (#x cu + rx, #y cu - ry)
                  val p2 = G.pt (#x cu, #y cu - ry * 1.3)
                  val p3 = G.pt (#x cu, #y cu - 0.5 * #height sz)
                in
                  {
                    edge = eid,
                    segments = [G.SegCubic (p0, p1, p2, p3)],
                    bendPoints = [p1, p2],
                    junctionPoints = [],
                    srcPort = NONE,
                    dstPort = NONE
                  }
                end
              else
                let
                  val bv = Vector.sub (nodeBoxes, v)
                  val sv = Vector.sub (#nodeShapes ctx, v)
                  val (p0, p1) = GraphShape.clipEdge {srcShape = su, srcBox = bu, dstShape = sv, dstBox = bv}
                in
                  {
                    edge = eid,
                    segments = [G.SegLine (p0, p1)],
                    bendPoints = [],
                    junctionPoints = [],
                    srcPort = NONE,
                    dstPort = NONE
                  }
                end
            end) (#rawEdges ctx)
          val clusters = buildClusters (ctx, nodeBoxes)
        in
          GraphGeom.makeLayout {
            nodes = nodes,
            ports = Vector.fromList [],
            clusters = clusters,
            edges = edges,
            labels = Vector.fromList []
          }
        end
    end

  (* ---- Graph distance helpers (BFS / Dijkstra / Pivot selection) ---- *)

  fun isWeightedGraph (ctx : context) : bool =
    Vector.exists (fn {weight, ...} => Real.abs (weight - 1.0) > 1.0e~12) (#simpleEdges ctx)

  fun ssspRow (n : int, adj : (int * real) list vector, weighted : bool, src : int) : real array =
    let
      val dist = Array.array (n, Real.posInf)
      val () = Array.update (dist, src, 0.0)
    in
      if not weighted then
        let
          val q = Array.array (n, 0)
          val head = ref 0
          val tail = ref 1
          val () = Array.update (q, 0, src)
          fun bfs () =
            if !head >= !tail then ()
            else
              let
                val u = Array.sub (q, !head)
                val () = head := !head + 1
                val du = Array.sub (dist, u) + 1.0
                val () = List.app (fn (v, _) =>
                  if not (Real.isFinite (Array.sub (dist, v))) then
                    (Array.update (dist, v, du);
                     Array.update (q, !tail, v);
                     tail := !tail + 1)
                  else ()) (Vector.sub (adj, u))
              in
                bfs ()
              end
          val () = bfs ()
        in
          dist
        end
      else
        let
          (* Binary min-heap for Dijkstra *)
          val heapD = Array.array (Int.max (16, n * 2), 0.0)
          val heapV = Array.array (Int.max (16, n * 2), 0)
          val hRef = ref (heapD, heapV, 0)
          fun push (d, v) =
            let
              val (hdArr, hvArr, sz) = !hRef
              val cap = Array.length hdArr
              val (hdArr', hvArr') =
                if sz < cap then (hdArr, hvArr)
                else
                  let
                    val nc = cap * 2
                    val nd = Array.array (nc, 0.0)
                    val nv = Array.array (nc, 0)
                    fun cp i = if i >= sz then () else
                          (Array.update (nd, i, Array.sub (hdArr, i));
                           Array.update (nv, i, Array.sub (hvArr, i));
                           cp (i + 1))
                  in cp 0; (nd, nv) end
              fun siftUp i =
                if i <= 0 then (Array.update (hdArr', 0, d); Array.update (hvArr', 0, v))
                else
                  let val p = (i - 1) div 2
                      val pd = Array.sub (hdArr', p)
                  in
                    if d < pd then
                      (Array.update (hdArr', i, pd);
                       Array.update (hvArr', i, Array.sub (hvArr', p));
                       siftUp p)
                    else
                      (Array.update (hdArr', i, d); Array.update (hvArr', i, v))
                  end
            in
              siftUp sz;
              hRef := (hdArr', hvArr', sz + 1)
            end
          fun pop () =
            let val (hdArr, hvArr, sz) = !hRef
            in
              if sz = 0 then NONE
              else
                let
                  val topD = Array.sub (hdArr, 0)
                  val topV = Array.sub (hvArr, 0)
                  val last = sz - 1
                  val () = hRef := (hdArr, hvArr, last)
                in
                  if last > 0 then
                    let
                      val ld = Array.sub (hdArr, last)
                      val lv = Array.sub (hvArr, last)
                      fun siftDown i =
                        let val l = 2 * i + 1 val r = l + 1
                        in
                          if l >= last then (Array.update (hdArr, i, ld); Array.update (hvArr, i, lv))
                          else
                            let
                              val dl = Array.sub (hdArr, l)
                              val (bi, bd) =
                                if r < last andalso Array.sub (hdArr, r) < dl then (r, Array.sub (hdArr, r))
                                else (l, dl)
                            in
                              if bd < ld then
                                (Array.update (hdArr, i, bd);
                                 Array.update (hvArr, i, Array.sub (hvArr, bi));
                                 siftDown bi)
                              else
                                (Array.update (hdArr, i, ld); Array.update (hvArr, i, lv))
                            end
                        end
                    in siftDown 0 end
                  else ();
                  SOME (topD, topV)
                end
            end
          val () = push (0.0, src)
          fun loop () =
            case pop () of
              NONE => ()
            | SOME (du, u) =>
                (if du <= Array.sub (dist, u) + 1.0e~12 then
                   List.app (fn (v, w) =>
                     let val nd = du + w
                     in
                       if nd < Array.sub (dist, v) then
                         (Array.update (dist, v, nd); push (nd, v))
                       else ()
                     end) (Vector.sub (adj, u))
                 else ();
                 loop ())
          val () = loop ()
        in
          dist
        end
    end

  fun computeApspMatrix (ctx : context, fallbackScale : real) : real vector * real =
    let
      val n = #n ctx
      val () =
        if n > 4096 then
          GraphError.fail (GraphError.LimitExceeded,
            "dense all-pairs shortest paths exceeds 4096-node memory limit")
        else ()
      val adj = #adj ctx
      val weighted = isWeightedGraph ctx
      val mat = Array.array (n * n, 0.0)
      val maxFin = ref 0.0
      val () =
        let
          fun fillRow i =
            if i >= n then ()
            else
              let
                val row = ssspRow (n, adj, weighted, i)
                fun wr j =
                  if j >= n then ()
                  else
                    let val d = Array.sub (row, j)
                    in
                      if Real.isFinite d then
                        (Array.update (mat, i * n + j, d);
                         if d > !maxFin then maxFin := d else ())
                      else
                        Array.update (mat, i * n + j, Real.posInf);
                      wr (j + 1)
                    end
              in
                wr 0;
                fillRow (i + 1)
              end
        in
          fillRow 0
        end
      val discD = Real.max (fallbackScale, Real.max (1.0, !maxFin) * 1.5)
      val () =
        let
          fun fix k =
            if k >= n * n then ()
            else
              (if not (Real.isFinite (Array.sub (mat, k))) then
                 Array.update (mat, k, discD)
               else ();
               fix (k + 1))
        in
          fix 0
        end
    in
      (Array.vector mat, discD)
    end

  (* ---- Kamada-Kawai solver ---- *)

  fun initKamadaKawai (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val n = #n ctx
      val sopts = #stress (#opts ctx)
      val edgeLen = #edgeLengthPt sopts
      val discRatio = Real.max (1.5, #disconnectedGapPt sopts / edgeLen)
      val (distMat, _) = computeApspMatrix (ctx, discRatio)
      val stiffMat = Array.array (n * n, 0.0)
      val targetMat = Array.array (n * n, 0.0)
      val minSoft = #minSoftening (#limits (#opts ctx))
      val () =
        let
          fun fill i =
            if i >= n then ()
            else
              let
                fun fillJ j =
                  if j >= n then ()
                  else
                    (if i <> j then
                       let
                         val d = Real.max (minSoft, Vector.sub (distMat, i * n + j))
                         val l = edgeLen * d
                         val k = 1.0 / (d * d)
                       in
                         Array.update (targetMat, i * n + j, l);
                         Array.update (stiffMat, i * n + j, k)
                       end
                     else ();
                     fillJ (j + 1))
              in
                fillJ 0;
                fill (i + 1)
              end
        in
          fill 0
        end
      val stiffV = Array.vector stiffMat
      val targetV = Array.vector targetMat
      fun calcEnergy () =
        let
          fun lpI (i, acc) =
            if i >= n then acc
            else
              let
                val xi = Vector.sub (x, i)
                val yi = Vector.sub (y, i)
                fun lpJ (j, a) =
                  if j >= n then a
                  else
                    let
                      val dx = xi - Vector.sub (x, j)
                      val dy = yi - Vector.sub (y, j)
                      val dist = Math.sqrt (dx * dx + dy * dy)
                      val diff = dist - Vector.sub (targetV, i * n + j)
                    in
                      lpJ (j + 1, a + 0.5 * Vector.sub (stiffV, i * n + j) * diff * diff)
                    end
              in
                lpI (i + 1, lpJ (i + 1, acc))
              end
        in
          lpI (0, 0.0)
        end
    in
      (StKamadaKawai {distMat = distMat, stiffMat = stiffV, targetMat = targetV, edgeLen = edgeLen},
       calcEnergy ())
    end

  fun kkEnergy (n : int, stiff : real vector, target : real vector,
                x : real array, y : real array) : real =
    let
      fun lpI (i, acc) =
        if i >= n then acc
        else
          let
            val xi = Array.sub (x, i)
            val yi = Array.sub (y, i)
            fun lpJ (j, a) =
              if j >= n then a
              else
                let
                  val dx = xi - Array.sub (x, j)
                  val dy = yi - Array.sub (y, j)
                  val dist = Math.sqrt (dx * dx + dy * dy)
                  val diff = dist - Vector.sub (target, i * n + j)
                in
                  lpJ (j + 1, a + 0.5 * Vector.sub (stiff, i * n + j) * diff * diff)
                end
          in
            lpI (i + 1, lpJ (i + 1, acc))
          end
    in
      lpI (0, 0.0)
    end

  fun stepKamadaKawai (ctx : context, x0 : real vector, y0 : real vector,
                       iter : int, stiff : real vector, target : real vector,
                       distMat : real vector, edgeLen : real) =
    let
      val n = #n ctx
      val pinned = #pinned ctx
      val minSoft = #minSoftening (#limits (#opts ctx))
      val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
      val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
      val () = separateCoincident (n, pinned, minSoft, xArr, yArr)

      fun localEnergy (m : int, mx : real, my : real) : real =
        let
          fun lp (j, acc) =
            if j >= n then acc
            else if j = m then lp (j + 1, acc)
            else
              let
                val dx = mx - Array.sub (xArr, j)
                val dy = my - Array.sub (yArr, j)
                val d = Math.sqrt (dx * dx + dy * dy)
                val diff = d - Vector.sub (target, m * n + j)
              in
                lp (j + 1, acc + 0.5 * Vector.sub (stiff, m * n + j) * diff * diff)
              end
        in
          lp (0, 0.0)
        end

      fun sweepVertex m =
        if m >= n then ()
        else if Vector.sub (pinned, m) then sweepVertex (m + 1)
        else
          let
            fun innerNewton (k, mx, my) =
              if k >= 4 then (mx, my)
              else
                let
                  fun accum (j, gx, gy, hxx, hxy, hyy) =
                    if j >= n then (gx, gy, hxx, hxy, hyy)
                    else if j = m then accum (j + 1, gx, gy, hxx, hxy, hyy)
                    else
                      let
                        val dx0 = mx - Array.sub (xArr, j)
                        val dy0 = my - Array.sub (yArr, j)
                        val d2 = dx0 * dx0 + dy0 * dy0
                        val (dx, dy, d) =
                          if d2 < minSoft * minSoft then
                            let val (ux, uy) = pairUnitDir (m, j)
                            in (minSoft * ux, minSoft * uy, minSoft) end
                          else
                            (dx0, dy0, Math.sqrt d2)
                        val kij = Vector.sub (stiff, m * n + j)
                        val lij = Vector.sub (target, m * n + j)
                        val invD = 1.0 / d
                        val invD3 = invD * invD * invD
                        val factor = 1.0 - lij * invD
                        val gx' = gx + kij * dx * factor
                        val gy' = gy + kij * dy * factor
                        val hxx' = hxx + kij * (1.0 - lij * (dy * dy) * invD3)
                        val hyy' = hyy + kij * (1.0 - lij * (dx * dx) * invD3)
                        val hxy' = hxy + kij * lij * dx * dy * invD3
                      in
                        accum (j + 1, gx', gy', hxx', hxy', hyy')
                      end
                  val (gx, gy, hxx0, hxy, hyy0) = accum (0, 0.0, 0.0, 0.0, 0.0, 0.0)
                  val gNorm = safeHypot (gx, gy)
                in
                  if not (Real.isFinite gNorm) orelse gNorm <= 1.0e~10 then (mx, my)
                  else
                    let
                      (* Ensure positive-definite damped 2x2 Hessian *)
                      val hxx = Real.max (1.0e~6, hxx0)
                      val hyy = Real.max (1.0e~6, hyy0)
                      val trace = hxx + hyy
                      val det0 = hxx * hyy - hxy * hxy
                      val (a11, a22) =
                        if Real.isFinite det0 andalso det0 > 1.0e~8 * trace * trace then (hxx, hyy)
                        else
                          let val shift = Real.abs hxy + 0.1 * trace + 1.0e~4
                          in (hxx + shift, hyy + shift) end
                      val det = a11 * a22 - hxy * hxy
                      val (stepX, stepY) =
                        if not (Real.isFinite det) orelse det <= 1.0e~30 then (~gx, ~gy)
                        else (~(a22 * gx - hxy * gy) / det, ~(~hxy * gx + a11 * gy) / det)
                      val (sdx, sdy) = clampDisp (stepX, stepY, 4.0 * edgeLen)
                      val e0 = localEnergy (m, mx, my)
                      fun backtrack (alpha, tries) =
                        if tries >= 10 then (mx, my)
                        else
                          let
                            val nx = mx + alpha * sdx
                            val ny = my + alpha * sdy
                            val eCand = localEnergy (m, nx, ny)
                          in
                            if Real.isFinite eCand andalso eCand <= e0 + 1.0e~14 then (nx, ny)
                            else backtrack (0.5 * alpha, tries + 1)
                          end
                      val (mx', my') = backtrack (1.0, 0)
                    in
                      innerNewton (k + 1, mx', my')
                    end
                end
            val (mx', my') = innerNewton (0, Array.sub (xArr, m), Array.sub (yArr, m))
          in
            Array.update (xArr, m, mx');
            Array.update (yArr, m, my');
            sweepVertex (m + 1)
          end

      val () = sweepVertex 0
      val eNew = kkEnergy (n, stiff, target, xArr, yArr)
      val maxDisp = maxVecDiff (n, pinned, x0, y0, xArr, yArr)
      val iter' = iter + 1
      val conv = maxDisp <= #tol (#opts ctx) * edgeLen orelse iter' >= #maxIterations (#opts ctx)
    in
      State {
        ctx = ctx,
        x = Array.vector xArr,
        y = Array.vector yArr,
        iter = iter',
        curEnergy = eNew,
        isConverged = conv,
        eng = StKamadaKawai {distMat = distMat, stiffMat = stiff, targetMat = target, edgeLen = edgeLen}
      }
    end

  (* ---- Gansner-Koren-North Stress Majorization ---- *)

  fun computeStressEnergy (n : int, weightMat : real vector, targetMat : real vector,
                           x : real vector, y : real vector) : real =
    let
      fun lpI (i, acc) =
        if i >= n then acc
        else
          let
            val xi = Vector.sub (x, i)
            val yi = Vector.sub (y, i)
            fun lpJ (j, a) =
              if j >= n then a
              else
                let
                  val dx = xi - Vector.sub (x, j)
                  val dy = yi - Vector.sub (y, j)
                  val d = Math.sqrt (dx * dx + dy * dy)
                  val diff = d - Vector.sub (targetMat, i * n + j)
                in
                  lpJ (j + 1, a + Vector.sub (weightMat, i * n + j) * diff * diff)
                end
          in
            lpI (i + 1, lpJ (i + 1, acc))
          end
    in
      lpI (0, 0.0)
    end

  fun initStressMaj (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val n = #n ctx
      val sopts = #stress (#opts ctx)
      val edgeLen = #edgeLengthPt sopts
      val alpha = #weightAlpha sopts
      val discRatio = Real.max (1.5, #disconnectedGapPt sopts / edgeLen)
      val (distMat, _) = computeApspMatrix (ctx, discRatio)
      val minSoft = #minSoftening (#limits (#opts ctx))

      val weightMat = Array.array (n * n, 0.0)
      val targetMat = Array.array (n * n, 0.0)
      val () =
        let
          fun fill i =
            if i >= n then ()
            else
              let
                fun fillJ j =
                  if j >= n then ()
                  else
                    (if i <> j then
                       let
                         val d = Real.max (minSoft, Vector.sub (distMat, i * n + j))
                         val del = edgeLen * d
                         val wRaw = Math.pow (d, ~alpha)
                         val w =
                           if Real.isFinite wRaw then Real.min (1.0e12, Real.max (1.0e~12, wRaw))
                           else if d < 1.0 then 1.0e12 else 1.0e~12
                       in
                         Array.update (targetMat, i * n + j, del);
                         Array.update (weightMat, i * n + j, w)
                       end
                     else ();
                     fillJ (j + 1))
              in
                fillJ 0;
                fill (i + 1)
              end
        in
          fill 0
        end
      val weightV = Array.vector weightMat
      val targetV = Array.vector targetMat

      (* Determine free variables; if no node is pinned, fix vertex 0 as translation gauge *)
      val pinned = #pinned ctx
      val fixNode0 = not (#hasAnyPinned ctx) andalso n > 0
      val freeList = ref ([] : int list)
      val freeCnt = ref 0
      val origToFreeArr = Array.array (n, ~1)
      val () =
        let
          fun scan i =
            if i >= n then ()
            else
              (if not (Vector.sub (pinned, i)) andalso not (fixNode0 andalso i = 0) then
                 let val fIdx = !freeCnt
                 in
                   freeCnt := fIdx + 1;
                   Array.update (origToFreeArr, i, fIdx);
                   freeList := i :: !freeList
                 end
               else ();
               scan (i + 1))
        in
          scan 0
        end
      val freeIndices = Vector.fromList (List.rev (!freeList))
      val origToFree = Array.vector origToFreeArr
      val nf = Vector.length freeIndices

      (* Build reduced SPD weighted Laplacian L^w on free indices *)
      val triplets = ref ([] : (int * int * real) list)
      val () =
        let
          fun buildRow fi =
            if fi >= nf then ()
            else
              let
                val i = Vector.sub (freeIndices, fi)
                val diagSum = ref 0.0
                fun scanJ j =
                  if j >= n then ()
                  else
                    (if i <> j then
                       let val w = Vector.sub (weightV, i * n + j)
                       in
                         diagSum := !diagSum + w;
                         let val fj = Vector.sub (origToFree, j)
                         in
                           if fj >= 0 then
                             triplets := (fi, fj, ~w) :: !triplets
                           else ()
                         end
                       end
                     else ();
                     scanJ (j + 1))
              in
                scanJ 0;
                triplets := (fi, fi, !diagSum) :: !triplets;
                buildRow (fi + 1)
              end
        in
          buildRow 0
        end
      val lwMat = SparseMat.fromTriplets TensorDtype.f64 {rows = nf, cols = nf, entries = !triplets}
      val e0 = computeStressEnergy (n, weightV, targetV, x, y)
    in
      (StStressMaj {
        distMat = distMat,
        weightMat = weightV,
        targetMat = targetV,
        lwMat = lwMat,
        freeIndices = freeIndices,
        origToFree = origToFree
      }, e0)
    end

  fun solveReducedLinear (solver : linear_solver, tol : real, mat : SparseMat.f64,
                          rhs : real vector, x0 : real vector) : real vector =
    let
      val nf = SparseMat.rows mat
      val bTen = Tensor.fromVector TensorDtype.f64 ([nf], rhs)
      fun runCg () =
        let
          val dOpts = SparseKrylov.defaultOptions
          val cgOpts : SparseKrylov.options = {
            rtol = tol, atol = 0.0, maxIter = Int.min (20000, Int.max (100, 4 * nf)),
            restart = #restart dOpts, outerK = #outerK dOpts,
            s = #s dOpts, ell = #ell dOpts, damp = #damp dOpts,
            btol = #btol dOpts, conlim = #conlim dOpts,
            precondSide = #precondSide dOpts, callback = NONE
          }
          val precond = SparsePrecond.build SparsePrecond.PrecondJacobi mat
          val x0Ten = Tensor.fromVector TensorDtype.f64 ([nf], x0)
        in
          Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
            a = LinearOp.fromSparse mat, b = bTen, x0 = SOME x0Ten, precond = SOME precond
          }))
        end
    in
      if nf = 0 then Vector.fromList []
      else
        let
          val sol =
            case solver of
              SolveCg => runCg ()
            | SolveSparseSym =>
                ((Tensor.toVector (SparseChol.solve SparseChol.defaultOptions (mat, bTen)))
                 handle _ => runCg ())
        in
          if Vector.all Real.isFinite sol then sol else x0
        end
    end

  fun stepStressMaj (ctx : context, x0 : real vector, y0 : real vector, iter : int,
                     distMat : real vector, weightMat : real vector, targetMat : real vector,
                     lwMat : SparseMat.f64, freeIndices : int vector, origToFree : int vector) =
    let
      val n = #n ctx
      val nf = Vector.length freeIndices
      val minSoft = #minSoftening (#limits (#opts ctx))
      val sopts = #stress (#opts ctx)
    in
      if nf = 0 then
        State {
          ctx = ctx, x = x0, y = y0, iter = iter + 1,
          curEnergy = computeStressEnergy (n, weightMat, targetMat, x0, y0),
          isConverged = true,
          eng = StStressMaj {
            distMat = distMat, weightMat = weightMat, targetMat = targetMat,
            lwMat = lwMat, freeIndices = freeIndices, origToFree = origToFree
          }
        }
      else
        let
          val rhsX = Array.array (nf, 0.0)
          val rhsY = Array.array (nf, 0.0)
          fun buildRhs fi =
            if fi >= nf then ()
            else
              let
                val i = Vector.sub (freeIndices, fi)
                val xi = Vector.sub (x0, i)
                val yi = Vector.sub (y0, i)
                fun scanJ (j, sx, sy) =
                  if j >= n then (sx, sy)
                  else if i = j then scanJ (j + 1, sx, sy)
                  else
                    let
                      val w = Vector.sub (weightMat, i * n + j)
                      val del = Vector.sub (targetMat, i * n + j)
                      val dx0 = xi - Vector.sub (x0, j)
                      val dy0 = yi - Vector.sub (y0, j)
                      val d2 = dx0 * dx0 + dy0 * dy0
                      val (ux, uy) =
                        if d2 >= minSoft * minSoft then
                          let val d = Math.sqrt d2 in (dx0 / d, dy0 / d) end
                        else
                          pairUnitDir (i, j)
                      val lx = w * del * ux
                      val ly = w * del * uy
                      val fj = Vector.sub (origToFree, j)
                      val (bx, by) =
                        if fj >= 0 then (lx, ly)
                        else (lx + w * Vector.sub (x0, j), ly + w * Vector.sub (y0, j))
                    in
                      scanJ (j + 1, sx + bx, sy + by)
                    end
                val (rx, ry) = scanJ (0, 0.0, 0.0)
              in
                Array.update (rhsX, fi, rx);
                Array.update (rhsY, fi, ry);
                buildRhs (fi + 1)
              end
          val () = buildRhs 0
          val guessX = Vector.tabulate (nf, fn fi => Vector.sub (x0, Vector.sub (freeIndices, fi)))
          val guessY = Vector.tabulate (nf, fn fi => Vector.sub (y0, Vector.sub (freeIndices, fi)))
          val solX = solveReducedLinear (#linearSolver sopts, #solverTol sopts, lwMat, Array.vector rhsX, guessX)
          val solY = solveReducedLinear (#linearSolver sopts, #solverTol sopts, lwMat, Array.vector rhsY, guessY)

          val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
          val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
          val () =
            let
              fun wr fi =
                if fi >= nf then ()
                else
                  let val i = Vector.sub (freeIndices, fi)
                  in
                    Array.update (xArr, i, Vector.sub (solX, fi));
                    Array.update (yArr, i, Vector.sub (solY, fi));
                    wr (fi + 1)
                  end
            in wr 0 end

          (* Recenter if translation gauge was fixed on vertex 0 *)
          val () =
            if not (#hasAnyPinned ctx) andalso n > 0 then
              let
                fun avg (arr, getV) =
                  let
                    fun lp (i, s) = if i >= n then s / Real.fromInt n else lp (i + 1, s + getV i)
                  in lp (0, 0.0) end
                val oldCx = avg (x0, fn i => Vector.sub (x0, i))
                val oldCy = avg (y0, fn i => Vector.sub (y0, i))
                val newCx = avg (xArr, fn i => Array.sub (xArr, i))
                val newCy = avg (yArr, fn i => Array.sub (yArr, i))
                val dx = oldCx - newCx
                val dy = oldCy - newCy
                fun shift i =
                  if i >= n then ()
                  else (Array.update (xArr, i, Array.sub (xArr, i) + dx);
                        Array.update (yArr, i, Array.sub (yArr, i) + dy);
                        shift (i + 1))
              in
                shift 0
              end
            else ()

          val x1 = Array.vector xArr
          val y1 = Array.vector yArr
          val e0 = computeStressEnergy (n, weightMat, targetMat, x0, y0)
          val e1 = computeStressEnergy (n, weightMat, targetMat, x1, y1)
          val maxDisp = maxVecDiff (n, #pinned ctx, x0, y0, xArr, yArr)
          val relDrop = if e0 > 1.0e~12 then (e0 - e1) / e0 else Real.abs (e0 - e1)
          val iter' = iter + 1
          val tol = #tol (#opts ctx)
          val conv =
            (maxDisp <= tol * #edgeLengthPt sopts andalso relDrop <= tol)
            orelse iter' >= #maxIterations (#opts ctx)
        in
          State {
            ctx = ctx,
            x = x1,
            y = y1,
            iter = iter',
            curEnergy = e1,
            isConverged = conv,
            eng = StStressMaj {
              distMat = distMat,
              weightMat = weightMat,
              targetMat = targetMat,
              lwMat = lwMat,
              freeIndices = freeIndices,
              origToFree = origToFree
            }
          }
        end
    end

  (* ---- Brandes-Pich PivotMDS ---- *)

  fun connectedComponents (n : int, adj : (int * real) list vector) : int vector * int =
    let
      val compOf = Array.array (n, ~1)
      val q = Array.array (n, 0)
      val nextC = ref 0
      fun scan i =
        if i >= n then ()
        else if Array.sub (compOf, i) >= 0 then scan (i + 1)
        else
          let
            val cid = !nextC
            val () = nextC := cid + 1
            val head = ref 0
            val tail = ref 1
            val () = (Array.update (compOf, i, cid); Array.update (q, 0, i))
            fun bfs () =
              if !head >= !tail then ()
              else
                let
                  val u = Array.sub (q, !head)
                  val () = head := !head + 1
                  val () = List.app (fn (v, _) =>
                    if Array.sub (compOf, v) < 0 then
                      (Array.update (compOf, v, cid);
                       Array.update (q, !tail, v);
                       tail := !tail + 1)
                    else ()) (Vector.sub (adj, u))
                in bfs () end
            val () = bfs ()
          in
            scan (i + 1)
          end
      val () = scan 0
    in
      (Array.vector compOf, !nextC)
    end

  fun computeSparseEdgeEnergy (ctx : context, edgeLen : real, x : real vector, y : real vector) : real =
    Vector.foldl (fn ({u, v, weight}, acc) =>
      let
        val dx = Vector.sub (x, u) - Vector.sub (x, v)
        val dy = Vector.sub (y, u) - Vector.sub (y, v)
        val d = Math.sqrt (dx * dx + dy * dy)
        val target = edgeLen * weight
        val diff = d - target
      in
        acc + diff * diff
      end) 0.0 (#simpleEdges ctx)

  fun alignToPinned (ctx : context, xArr : real array, yArr : real array) : unit =
    let
      val n = #n ctx
      val pinned = #pinned ctx
      val pinList = ref ([] : int list)
      val () =
        let fun lp i = if i >= n then () else (if Vector.sub (pinned, i) then pinList := i :: !pinList else (); lp (i + 1))
        in lp 0 end
    in
      case !pinList of
        [] => ()
      | [p] =>
          let
            val dx = Vector.sub (#pinX ctx, p) - Array.sub (xArr, p)
            val dy = Vector.sub (#pinY ctx, p) - Array.sub (yArr, p)
            fun shift i =
              if i >= n then ()
              else (Array.update (xArr, i, Array.sub (xArr, i) + dx);
                    Array.update (yArr, i, Array.sub (yArr, i) + dy);
                    shift (i + 1))
          in shift 0 end
      | ps =>
          let
            (* Optimal 2D similarity transform (Umeyama/Procrustes) on pinned subset *)
            val k = Real.fromInt (List.length ps)
            val (sx, sy, tx, ty) =
              List.foldl (fn (i, (ax, ay, bx, by)) =>
                (ax + Array.sub (xArr, i), ay + Array.sub (yArr, i),
                 bx + Vector.sub (#pinX ctx, i), by + Vector.sub (#pinY ctx, i)))
                (0.0, 0.0, 0.0, 0.0) ps
            val mx = sx / k
            val my = sy / k
            val mux = tx / k
            val muy = ty / k
            val (varS, numC, numS) =
              List.foldl (fn (i, (vs, cAcc, sAcc)) =>
                let
                  val dx = Array.sub (xArr, i) - mx
                  val dy = Array.sub (yArr, i) - my
                  val px = Vector.sub (#pinX ctx, i) - mux
                  val py = Vector.sub (#pinY ctx, i) - muy
                in
                  (vs + dx * dx + dy * dy,
                   cAcc + dx * px + dy * py,
                   sAcc + dx * py - dy * px)
                end) (0.0, 0.0, 0.0) ps
            val (a, b) =
              if Real.isFinite varS andalso varS > 1.0e~18
                 andalso Real.isFinite numC andalso Real.isFinite numS
              then
                let val a0 = numC / varS val b0 = numS / varS
                in if Real.isFinite a0 andalso Real.isFinite b0 then (a0, b0) else (1.0, 0.0) end
              else (1.0, 0.0)
            fun applyAll i =
              if i >= n then ()
              else
                if Vector.sub (pinned, i) then
                  (Array.update (xArr, i, Vector.sub (#pinX ctx, i));
                   Array.update (yArr, i, Vector.sub (#pinY ctx, i));
                   applyAll (i + 1))
                else
                  let
                    val dx = Array.sub (xArr, i) - mx
                    val dy = Array.sub (yArr, i) - my
                  in
                    Array.update (xArr, i, mux + a * dx - b * dy);
                    Array.update (yArr, i, muy + b * dx + a * dy);
                    applyAll (i + 1)
                  end
          in
            applyAll 0
          end
    end

  fun initPivotMds (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val n = #n ctx
      val pm = #pivotMds (#opts ctx)
      val edgeLen = #edgeLengthPt pm
      val refine = #refineIterations pm
      val k = Int.min (n, #pivots pm)
      val () =
        if k > 2048 orelse (n > 0 andalso k > 20000000 div n) then
          GraphError.fail (GraphError.LimitExceeded,
            "PivotMds n * pivots exceeds memory safety limit")
        else ()
      val adj = #adj ctx
      val weighted = isWeightedGraph ctx
    in
      if n = 0 orelse k = 0 then
        (StPivotMds {
          pivots = Vector.fromList [],
          pivDist = Vector.fromList [],
          cMat = Vector.fromList [],
          projected = true,
          refineLeft = 0,
          localPairs = Vector.fromList [],
          lwLocal = SparseMat.empty TensorDtype.f64 (0, 0),
          freeIndices = Vector.fromList [],
          origToFree = Vector.fromList []
        }, 0.0)
      else
        let
          val (compOf, numComp) = connectedComponents (n, adj)
          val compRep = Array.array (numComp, ~1)
          val () =
            let fun scan i = if i >= n then () else
                  let val c = Vector.sub (compOf, i)
                  in if Array.sub (compRep, c) < 0 then Array.update (compRep, c, i) else (); scan (i + 1) end
            in scan 0 end

          val pivList = ref ([] : int list)
          val isPiv = Array.array (n, false)
          val minDistToPiv = Array.array (n, Real.posInf)
          val pivDistArr = Array.array (n * k, 0.0)
          val maxFinite = ref 0.0

          fun addPivot (pIdx : int, u : int) : unit =
            let
              val () = pivList := u :: !pivList
              val () = Array.update (isPiv, u, true)
              val dRow = ssspRow (n, adj, weighted, u)
              fun upd i =
                if i >= n then ()
                else
                  let val d = Array.sub (dRow, i)
                  in
                    Array.update (pivDistArr, i * k + pIdx, d);
                    if Real.isFinite d then
                      (if d > !maxFinite then maxFinite := d else ();
                       if d < Array.sub (minDistToPiv, i) then Array.update (minDistToPiv, i, d) else ())
                    else ();
                    upd (i + 1)
                  end
            in
              upd 0
            end

          (* Seed at least one pivot per component up to k *)
          val seededRef = ref 0
          val () =
            let
              fun seedComp c =
                if c >= numComp orelse !seededRef >= k then ()
                else
                  (addPivot (!seededRef, Array.sub (compRep, c));
                   seededRef := !seededRef + 1;
                   seedComp (c + 1))
            in seedComp 0 end

          (* Greedily pick farthest nodes for remaining pivots *)
          fun pickRest pIdx =
            if pIdx >= k then ()
            else
              let
                val bestU = ref ~1
                val bestD = ref ~1.0
                val bestInfU = ref ~1
                fun scan i =
                  if i >= n then ()
                  else if Array.sub (isPiv, i) then scan (i + 1)
                  else
                    let val d = Array.sub (minDistToPiv, i)
                    in
                      if not (Real.isFinite d) then
                        (if !bestInfU < 0 then bestInfU := i else ())
                      else if d > !bestD then
                        (bestD := d; bestU := i)
                      else ();
                      scan (i + 1)
                    end
                val () = scan 0
                val chosen = if !bestInfU >= 0 then !bestInfU else !bestU
              in
                if chosen >= 0 then (addPivot (pIdx, chosen); pickRest (pIdx + 1))
                else ()
              end
          val () = pickRest (!seededRef)

          val pivots = Vector.fromList (List.rev (!pivList))
          val kAct = Vector.length pivots
          val discD = Real.max (1.5, Real.max (1.0, !maxFinite) * 1.5)
          val pivDist = Vector.tabulate (n * kAct, fn idx =>
            let
              val i = idx div kAct
              val j = idx mod kAct
              val d = Array.sub (pivDistArr, i * k + j)
            in
              if Real.isFinite d then d else discD
            end)

          (* Double-centering C = -0.5 * J_n D^(2) J_k *)
          val rowMean = Array.array (n, 0.0)
          val colMean = Array.array (kAct, 0.0)
          val grandSum = ref 0.0
          val () =
            let
              fun pass1 i =
                if i >= n then ()
                else
                  let
                    fun lpJ (j, rs) =
                      if j >= kAct then rs
                      else
                        let
                          val d = Vector.sub (pivDist, i * kAct + j)
                          val d2 = d * d
                        in
                          Array.update (colMean, j, Array.sub (colMean, j) + d2);
                          grandSum := !grandSum + d2;
                          lpJ (j + 1, rs + d2)
                        end
                    val rs = lpJ (0, 0.0)
                  in
                    Array.update (rowMean, i, rs / Real.fromInt kAct);
                    pass1 (i + 1)
                  end
            in pass1 0 end
          val () =
            let
              fun normC j =
                if j >= kAct then ()
                else (Array.update (colMean, j, Array.sub (colMean, j) / Real.fromInt n); normC (j + 1))
            in normC 0 end
          val grandMean = !grandSum / Real.fromInt (n * kAct)

          val cMat = Vector.tabulate (n * kAct, fn idx =>
            let
              val i = idx div kAct
              val j = idx mod kAct
              val d = Vector.sub (pivDist, idx)
              val d2 = d * d
            in
              ~0.5 * (d2 - Array.sub (rowMean, i) - Array.sub (colMean, j) + grandMean)
            end)

          (* Build sparse local stress pairs for optional refinement (edges + nearest pivots) *)
          val (localPairs, lwLocal, freeIndices, origToFree) =
            if refine <= 0 then
              (Vector.fromList [],
               SparseMat.empty TensorDtype.f64 (0, 0),
               Vector.fromList [], Vector.fromList [])
            else
              let
                val minSoft = #minSoftening (#limits (#opts ctx))
                val pairs = ref ([] : (int * int * real * real) list)
                val () = Vector.app (fn {u, v, weight} =>
                  let val d = Real.max (minSoft, weight)
                  in pairs := (u, v, 1.0 / (d * d), edgeLen * d) :: !pairs end) (#simpleEdges ctx)
                val () =
                  let
                    fun addPiv i =
                      if i >= n then ()
                      else
                        let
                          fun lpJ j =
                            if j >= kAct then ()
                            else
                              let val p = Vector.sub (pivots, j)
                              in
                                if i <> p then
                                  let val d = Real.max (minSoft, Vector.sub (pivDist, i * kAct + j))
                                  in pairs := (i, p, 0.25 / (d * d), edgeLen * d) :: !pairs end
                                else ();
                                lpJ (j + 1)
                              end
                        in lpJ 0; addPiv (i + 1) end
                  in addPiv 0 end
                val pairVec = Vector.fromList (!pairs)

                val pinned = #pinned ctx
                val fixNode0 = not (#hasAnyPinned ctx) andalso n > 0
                val fl = ref ([] : int list)
                val fCnt = ref 0
                val o2f = Array.array (n, ~1)
                val () =
                  let fun sc i = if i >= n then () else
                        (if not (Vector.sub (pinned, i)) andalso not (fixNode0 andalso i = 0) then
                           (Array.update (o2f, i, !fCnt); fCnt := !fCnt + 1; fl := i :: !fl)
                         else (); sc (i + 1))
                  in sc 0 end
                val fVec = Vector.fromList (List.rev (!fl))
                val o2fVec = Array.vector o2f
                val nf = Vector.length fVec
                val diagArr = Array.array (nf, 0.0)
                val trips = ref ([] : (int * int * real) list)
                val () = Vector.app (fn (u, v, w, _) =>
                  let
                    val fu = Vector.sub (o2fVec, u)
                    val fv = Vector.sub (o2fVec, v)
                  in
                    if fu >= 0 then Array.update (diagArr, fu, Array.sub (diagArr, fu) + w) else ();
                    if fv >= 0 then Array.update (diagArr, fv, Array.sub (diagArr, fv) + w) else ();
                    if fu >= 0 andalso fv >= 0 then
                      (trips := (fu, fv, ~w) :: !trips;
                       trips := (fv, fu, ~w) :: !trips)
                    else ()
                  end) pairVec
                val () =
                  let fun addD fi = if fi >= nf then () else
                        (trips := (fi, fi, Array.sub (diagArr, fi)) :: !trips; addD (fi + 1))
                  in addD 0 end
                val lw = SparseMat.fromTriplets TensorDtype.f64 {rows = nf, cols = nf, entries = !trips}
              in
                (pairVec, lw, fVec, o2fVec)
              end
        in
          (StPivotMds {
            pivots = pivots,
            pivDist = pivDist,
            cMat = cMat,
            projected = false,
            refineLeft = refine,
            localPairs = localPairs,
            lwLocal = lwLocal,
            freeIndices = freeIndices,
            origToFree = origToFree
          }, computeSparseEdgeEnergy (ctx, edgeLen, x, y))
        end
    end

  fun computeLocalPairsEnergy (pairs : (int * int * real * real) vector,
                               x : real vector, y : real vector) : real =
    Vector.foldl (fn ((u, v, w, del), acc) =>
      let
        val dx = Vector.sub (x, u) - Vector.sub (x, v)
        val dy = Vector.sub (y, u) - Vector.sub (y, v)
        val d = Math.sqrt (dx * dx + dy * dy)
        val diff = d - del
      in
        acc + w * diff * diff
      end) 0.0 pairs

  fun stepPivotMds (ctx : context, x0 : real vector, y0 : real vector, iter : int,
                    pivots : int vector, pivDist : real vector, cMat : real vector,
                    projected : bool, refineLeft : int,
                    localPairs : (int * int * real * real) vector,
                    lwLocal : SparseMat.f64,
                    freeIndices : int vector, origToFree : int vector) =
    let
      val n = #n ctx
      val pm = #pivotMds (#opts ctx)
      val edgeLen = #edgeLengthPt pm
      val kAct = Vector.length pivots
    in
      if n = 0 orelse kAct = 0 then
        State {
          ctx = ctx, x = x0, y = y0, iter = iter + 1, curEnergy = 0.0, isConverged = true,
          eng = StPivotMds {
            pivots = pivots, pivDist = pivDist, cMat = cMat, projected = true,
            refineLeft = 0, localPairs = localPairs, lwLocal = lwLocal,
            freeIndices = freeIndices, origToFree = origToFree
          }
        }
      else if not projected then
        let
          (* Compute B = C^T * C (kAct x kAct) *)
          val bSym = Tensor.tabulate TensorDtype.f64 ([kAct, kAct], fn [a, b] =>
            let
              val (ca, cb) = if a <= b then (a, b) else (b, a)
              fun dot (i, acc) =
                if i >= n then acc
                else dot (i + 1, acc + Vector.sub (cMat, i * kAct + ca) * Vector.sub (cMat, i * kAct + cb))
            in
              dot (0, 0.0)
            end | _ => 0.0)
          val {values, vectors} = Lapack.eigh {uplo = Lapack.Upper} bSym
          val vLen = Tensor.dim (values, 0)
          val idx1 = vLen - 1
          val idx2 = if vLen >= 2 then vLen - 2 else vLen - 1
          val rawX = Array.array (n, 0.0)
          val rawY = Array.array (n, 0.0)
          val () =
            let
              fun proj i =
                if i >= n then ()
                else
                  let
                    fun sumComp (colIdx, j, acc) =
                      if j >= kAct then acc
                      else sumComp (colIdx, j + 1,
                             acc + Vector.sub (cMat, i * kAct + j) * Tensor.get (vectors, [j, colIdx]))
                    val px = sumComp (idx1, 0, 0.0)
                    val py = if vLen >= 2 then sumComp (idx2, 0, 0.0) else 0.0
                  in
                    Array.update (rawX, i, px);
                    Array.update (rawY, i, py);
                    proj (i + 1)
                  end
            in proj 0 end

          (* Scale to match target edgeLengthPt via optimal closed-form stress scale *)
          val (numS, denS) =
            Vector.foldl (fn ({u, v, weight}, (ns, ds)) =>
              let
                val dx = Array.sub (rawX, u) - Array.sub (rawX, v)
                val dy = Array.sub (rawY, u) - Array.sub (rawY, v)
                val d = Math.sqrt (dx * dx + dy * dy)
              in
                (ns + edgeLen * weight * d, ds + d * d)
              end) (0.0, 0.0) (#simpleEdges ctx)
          val scale =
            if denS > 1.0e~18 then numS / denS
            else
              let
                val maxAbs = ref 0.0
                val () =
                  let fun sc i = if i >= n then () else
                        (maxAbs := Real.max (!maxAbs, Real.max (Real.abs (Array.sub (rawX, i)),
                                                                Real.abs (Array.sub (rawY, i))));
                         sc (i + 1))
                  in sc 0 end
              in
                if !maxAbs > 1.0e~18 then edgeLen * Math.sqrt (Real.fromInt n) / !maxAbs else 1.0
              end
          val () =
            let fun sc i = if i >= n then () else
                  (Array.update (rawX, i, Array.sub (rawX, i) * scale);
                   Array.update (rawY, i, Array.sub (rawY, i) * scale);
                   sc (i + 1))
            in sc 0 end
          val () = alignToPinned (ctx, rawX, rawY)
          val x1 = Array.vector rawX
          val y1 = Array.vector rawY
          val iter' = iter + 1
          val conv = refineLeft <= 0 orelse iter' >= #maxIterations (#opts ctx)
          val e1 =
            if Vector.length localPairs > 0 then computeLocalPairsEnergy (localPairs, x1, y1)
            else computeSparseEdgeEnergy (ctx, edgeLen, x1, y1)
        in
          State {
            ctx = ctx,
            x = x1,
            y = y1,
            iter = iter',
            curEnergy = e1,
            isConverged = conv,
            eng = StPivotMds {
              pivots = pivots, pivDist = pivDist, cMat = cMat, projected = true,
              refineLeft = refineLeft, localPairs = localPairs, lwLocal = lwLocal,
              freeIndices = freeIndices, origToFree = origToFree
            }
          }
        end
      else
        (* Sparse stress refinement step *)
        let
          val nf = Vector.length freeIndices
          val minSoft = #minSoftening (#limits (#opts ctx))
          val rhsX = Array.array (nf, 0.0)
          val rhsY = Array.array (nf, 0.0)
          val () = Vector.app (fn (u, v, w, del) =>
            let
              val dx0 = Vector.sub (x0, u) - Vector.sub (x0, v)
              val dy0 = Vector.sub (y0, u) - Vector.sub (y0, v)
              val d2 = dx0 * dx0 + dy0 * dy0
              val (ux, uy) =
                if d2 >= minSoft * minSoft then
                  let val d = Math.sqrt d2 in (dx0 / d, dy0 / d) end
                else pairUnitDir (u, v)
              val lx = w * del * ux
              val ly = w * del * uy
              val fu = Vector.sub (origToFree, u)
              val fv = Vector.sub (origToFree, v)
            in
              if fu >= 0 then
                let
                  val bx = lx + (if fv < 0 then w * Vector.sub (x0, v) else 0.0)
                  val by = ly + (if fv < 0 then w * Vector.sub (y0, v) else 0.0)
                in
                  Array.update (rhsX, fu, Array.sub (rhsX, fu) + bx);
                  Array.update (rhsY, fu, Array.sub (rhsY, fu) + by)
                end
              else ();
              if fv >= 0 then
                let
                  val bx = ~lx + (if fu < 0 then w * Vector.sub (x0, u) else 0.0)
                  val by = ~ly + (if fu < 0 then w * Vector.sub (y0, u) else 0.0)
                in
                  Array.update (rhsX, fv, Array.sub (rhsX, fv) + bx);
                  Array.update (rhsY, fv, Array.sub (rhsY, fv) + by)
                end
              else ()
            end) localPairs
          val guessX = Vector.tabulate (nf, fn fi => Vector.sub (x0, Vector.sub (freeIndices, fi)))
          val guessY = Vector.tabulate (nf, fn fi => Vector.sub (y0, Vector.sub (freeIndices, fi)))
          val solX = solveReducedLinear (SolveCg, 1.0e~7, lwLocal, Array.vector rhsX, guessX)
          val solY = solveReducedLinear (SolveCg, 1.0e~7, lwLocal, Array.vector rhsY, guessY)
          val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
          val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
          val () =
            let fun wr fi = if fi >= nf then () else
                  let val i = Vector.sub (freeIndices, fi)
                  in Array.update (xArr, i, Vector.sub (solX, fi));
                     Array.update (yArr, i, Vector.sub (solY, fi));
                     wr (fi + 1) end
            in wr 0 end
          val x1 = Array.vector xArr
          val y1 = Array.vector yArr
          val maxDisp = maxVecDiff (n, #pinned ctx, x0, y0, xArr, yArr)
          val iter' = iter + 1
          val rem = refineLeft - 1
          val conv = rem <= 0 orelse maxDisp <= #tol (#opts ctx) * edgeLen orelse iter' >= #maxIterations (#opts ctx)
        in
          State {
            ctx = ctx, x = x1, y = y1, iter = iter',
            curEnergy = computeLocalPairsEnergy (localPairs, x1, y1),
            isConverged = conv,
            eng = StPivotMds {
              pivots = pivots, pivDist = pivDist, cMat = cMat, projected = true,
              refineLeft = rem, localPairs = localPairs, lwLocal = lwLocal,
              freeIndices = freeIndices, origToFree = origToFree
            }
          }
        end
    end

  (* ---- IPSep-CoLa constrained stress majorization (Geom2dMesh.vpscSolve) ---- *)

  fun buildAlignmentGroups (n : int, nodeToDense : Graph.node_id -> int option,
                            groups : Graph.node_id list list) : int vector * int =
    let
      val parent = Array.tabulate (n, fn i => i)
      fun find i =
        let val p = Array.sub (parent, i)
        in if p = i then i else let val r = find p in Array.update (parent, i, r); r end end
      fun union (a, b) =
        let val ra = find a val rb = find b
        in if ra <> rb then (if ra < rb then Array.update (parent, rb, ra) else Array.update (parent, ra, rb)) else () end
      val () = List.app (fn lst =>
        case lst of
          [] => ()
        | u0 :: rest =>
            let
              val i0 = case nodeToDense u0 of SOME i => i | NONE => failArg "unknown node in alignment constraint"
            in
              List.app (fn uk =>
                case nodeToDense uk of
                  SOME ik => union (i0, ik)
                | NONE => failArg "unknown node in alignment constraint") rest
            end) groups
      val remap = Array.array (n, ~1)
      val nextG = ref 0
      val repVec = Vector.tabulate (n, fn i =>
        let
          val r = find i
          val g = Array.sub (remap, r)
        in
          if g >= 0 then g
          else let val id = !nextG in nextG := id + 1; Array.update (remap, r, id); id end
        end)
    in
      (repVec, !nextG)
    end

  fun topoRankDag (numG : int, edges : (int * int) list) : int vector =
    let
      val adj = Array.array (numG, [] : int list)
      val inDeg = Array.array (numG, 0)
      val () = List.app (fn (u, v) =>
        if u = v then ()
        else (Array.update (adj, u, v :: Array.sub (adj, u));
              Array.update (inDeg, v, Array.sub (inDeg, v) + 1))) edges
      val q = Array.array (numG, 0)
      val head = ref 0
      val tail = ref 0
      val () =
        let fun init i = if i >= numG then () else
              (if Array.sub (inDeg, i) = 0 then (Array.update (q, !tail, i); tail := !tail + 1) else ();
               init (i + 1))
        in init 0 end
      val rank = Array.array (numG, ~1)
      val rIdx = ref 0
      fun kahn () =
        if !head >= !tail then ()
        else
          let
            val u = Array.sub (q, !head)
            val () = head := !head + 1
            val () = (Array.update (rank, u, !rIdx); rIdx := !rIdx + 1)
            val () = List.app (fn v =>
              let val d = Array.sub (inDeg, v) - 1
              in
                Array.update (inDeg, v, d);
                if d = 0 then (Array.update (q, !tail, v); tail := !tail + 1) else ()
              end) (Array.sub (adj, u))
          in
            kahn ()
          end
      val () = kahn ()
      val () = if !rIdx < numG then failArg "cyclic IPSep-CoLa separation constraints" else ()
    in
      Array.vector rank
    end

  fun initIpsepCola (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val n = #n ctx
      val copts = #cola (#opts ctx)
      val edgeLen = #edgeLengthPt copts
      val (distMat, _) = computeApspMatrix (ctx, 1.5)
      val minSoft = #minSoftening (#limits (#opts ctx))
      val weightMat = Array.array (n * n, 0.0)
      val targetMat = Array.array (n * n, 0.0)
      val diagW = Array.array (n, 0.0)
      val () =
        let
          fun fill i =
            if i >= n then ()
            else
              let
                fun fillJ j =
                  if j >= n then ()
                  else
                    (if i <> j then
                       let
                         val d = Real.max (minSoft, Vector.sub (distMat, i * n + j))
                         val w = 1.0 / (d * d)
                       in
                         Array.update (targetMat, i * n + j, edgeLen * d);
                         Array.update (weightMat, i * n + j, w);
                         Array.update (diagW, i, Array.sub (diagW, i) + w)
                       end
                     else ();
                     fillJ (j + 1))
              in fillJ 0; fill (i + 1) end
        in fill 0 end

      val alignXs = ref ([] : Graph.node_id list list)
      val alignYs = ref ([] : Graph.node_id list list)
      val rawSepX = ref ([] : {left : int, right : int, gap : real} list)
      val rawSepY = ref ([] : {top : int, bottom : int, gap : real} list)
      fun mapNode u =
        case #nodeToDense ctx u of
          SOME i => i
        | NONE => failArg ("unknown node " ^ Int.toString u ^ " in IPSep-CoLa constraint")

      val () = List.app (fn c =>
        case c of
          SepX {left, right, gap} =>
            (if not (Real.isFinite gap) then failArg "non-finite SepX gap" else ();
             rawSepX := {left = mapNode left, right = mapNode right, gap = gap} :: !rawSepX)
        | SepY {top, bottom, gap} =>
            (if not (Real.isFinite gap) then failArg "non-finite SepY gap" else ();
             rawSepY := {top = mapNode top, bottom = mapNode bottom, gap = gap} :: !rawSepY)
        | AlignX us => alignXs := us :: !alignXs
        | AlignY us => alignYs := us :: !alignYs) (#constraints copts)

      val (repX, numGX) = buildAlignmentGroups (n, #nodeToDense ctx, List.rev (!alignXs))
      val (repY, numGY) = buildAlignmentGroups (n, #nodeToDense ctx, List.rev (!alignYs))

      val rawSepX0 = List.map (fn {left, right, gap} =>
        {left = Vector.sub (repX, left), right = Vector.sub (repX, right), gap = gap}) (List.rev (!rawSepX))
      val rawSepY0 = List.map (fn {top, bottom, gap} =>
        {top = Vector.sub (repY, top), bottom = Vector.sub (repY, bottom), gap = gap}) (List.rev (!rawSepY))

      val () = List.app (fn {left, right, gap} =>
        if left = right andalso gap > 0.0 then failArg "infeasible aligned SepX constraint" else ()) rawSepX0
      val () = List.app (fn {top, bottom, gap} =>
        if top = bottom andalso gap > 0.0 then failArg "infeasible aligned SepY constraint" else ()) rawSepY0

      val sepX = List.filter (fn {left, right, ...} => left <> right) rawSepX0
      val sepY = List.filter (fn {top, bottom, ...} => top <> bottom) rawSepY0

      val topoRankX = topoRankDag (numGX, List.map (fn {left, right, ...} => (left, right)) sepX)
      val topoRankY = topoRankDag (numGY, List.map (fn {top, bottom, ...} => (top, bottom)) sepY)

      (* Pin groups containing any pinned vertex *)
      val gPinX = Array.array (numGX, NONE : real option)
      val gPinY = Array.array (numGY, NONE : real option)
      val () =
        let
          fun scan i =
            if i >= n then ()
            else
              (if Vector.sub (#pinned ctx, i) then
                 let
                   val gx = Vector.sub (repX, i)
                   val gy = Vector.sub (repY, i)
                   val px = Vector.sub (#pinX ctx, i)
                   val py = Vector.sub (#pinY ctx, i)
                 in
                   (case Array.sub (gPinX, gx) of
                      NONE => Array.update (gPinX, gx, SOME px)
                    | SOME qx => if Real.abs (px - qx) > 1.0e~6 then failArg "conflicting pinned AlignX positions" else ());
                   (case Array.sub (gPinY, gy) of
                      NONE => Array.update (gPinY, gy, SOME py)
                    | SOME qy => if Real.abs (py - qy) > 1.0e~6 then failArg "conflicting pinned AlignY positions" else ())
                 end
               else ();
               scan (i + 1))
        in scan 0 end

      (* Validate feasibility of user & pinned constraints immediately *)
      val _ =
        let
          fun checkPinnedFeasible (numG : int, topoRank : int vector, gPin : (real option) array,
                                   seps : {left : int, right : int, gap : real} list,
                                   axisName : string) : unit =
            if numG <= 0 orelse null seps then ()
            else
              let
                val outAdj = Array.array (numG, ([] : (int * real) list))
                val () = List.app (fn {left, right, gap} =>
                  Array.update (outAdj, left, (right, gap) :: Array.sub (outAdj, left))) seps
                val order = Array.tabulate (numG, fn g => g)
                val () = ArraySort.sort (fn (a, b) =>
                  Int.compare (Vector.sub (topoRank, a), Vector.sub (topoRank, b))) order
                val lb = Array.tabulate (numG, fn g =>
                  case Array.sub (gPin, g) of SOME p => p | NONE => Real.negInf)
                fun sweep idx =
                  if idx >= numG then ()
                  else
                    let
                      val u = Array.sub (order, idx)
                      val lu = Array.sub (lb, u)
                    in
                      (case Array.sub (gPin, u) of
                         SOME pu =>
                           if Real.isFinite lu andalso lu > pu + 1.0e~6 then
                             failArg ("infeasible pinned IPSep-CoLa " ^ axisName ^ " constraints")
                           else ()
                       | NONE => ());
                      if Real.isFinite lu then
                        List.app (fn (v, gap) =>
                          let val cand = lu + gap
                          in
                            if cand > Array.sub (lb, v) then Array.update (lb, v, cand) else ()
                          end) (Array.sub (outAdj, u))
                      else ();
                      sweep (idx + 1)
                    end
              in
                sweep 0
              end
          val sy = List.map (fn {top, bottom, gap} => {left = top, right = bottom, gap = gap}) sepY
          val () = checkPinnedFeasible (numGX, topoRankX, gPinX, sepX, "X")
          val () = checkPinnedFeasible (numGY, topoRankY, gPinY, sy, "Y")
          val vx = Vector.tabulate (numGX, fn g =>
            case Array.sub (gPinX, g) of
              SOME px => {desired = px, weight = 1.0e8}
            | NONE => {desired = 0.0, weight = 1.0})
          val vy = Vector.tabulate (numGY, fn g =>
            case Array.sub (gPinY, g) of
              SOME py => {desired = py, weight = 1.0e8}
            | NONE => {desired = 0.0, weight = 1.0})
        in
          (ignore (Geom2dMesh.vpscSolve {vars = vx, sepConstraints = sepX});
           ignore (Geom2dMesh.vpscSolve {vars = vy, sepConstraints = sy}))
          handle Geom2dError.Error _ => failArg "infeasible IPSep-CoLa constraints"
        end

      val prepared : cola_prepared = {
        repX = repX,
        repY = repY,
        numGroupsX = numGX,
        numGroupsY = numGY,
        sepX = sepX,
        sepY = sepY,
        topoRankX = topoRankX,
        topoRankY = topoRankY,
        groupPinX = Array.vector gPinX,
        groupPinY = Array.vector gPinY,
        overlapTargets = #preventOverlap copts
      }
      val weightV = Array.vector weightMat
      val targetV = Array.vector targetMat
      val diagV = Array.vector diagW
    in
      (StCola {
        distMat = distMat,
        weightMat = weightV,
        targetMat = targetV,
        diagWeight = diagV,
        prepared = prepared
      }, computeStressEnergy (n, weightV, targetV, x, y))
    end

  fun solveColaAxisVpsc (numG : int, rep : int vector, topoRank : int vector,
                         groupPin : (real option) vector,
                         desiredNode : real array, nodeWeight : real vector,
                         userSep : {left : int, right : int, gap : real} list,
                         overlapSep : {left : int, right : int, gap : real} list) : real vector =
    let
      val wSum = Array.array (numG, 0.0)
      val wdSum = Array.array (numG, 0.0)
      val n = Vector.length rep
      val () =
        let
          fun acc i =
            if i >= n then ()
            else
              let
                val g = Vector.sub (rep, i)
                val w = Real.max (1.0e~6, Vector.sub (nodeWeight, i))
              in
                Array.update (wSum, g, Array.sub (wSum, g) + w);
                Array.update (wdSum, g, Array.sub (wdSum, g) + w * Array.sub (desiredNode, i));
                acc (i + 1)
              end
        in acc 0 end
      val vars = Vector.tabulate (numG, fn g =>
        case Vector.sub (groupPin, g) of
          SOME p => {desired = p, weight = 1.0e8}
        | NONE =>
            let val ws = Array.sub (wSum, g)
            in if ws > 0.0 then {desired = Array.sub (wdSum, g) / ws, weight = ws}
               else {desired = 0.0, weight = 1.0}
            end)
      val _ = topoRank
      val solG =
        Geom2dMesh.vpscSolve {vars = vars, sepConstraints = userSep @ overlapSep}
        handle Geom2dError.Error _ => failArg "infeasible IPSep-CoLa constraints"
    in
      Vector.tabulate (n, fn i => Vector.sub (solG, Vector.sub (rep, i)))
    end

  fun generateOverlapConstraints (ctx : context, prep : cola_prepared,
                                  xArr : real array, yArr : real array,
                                  forX : bool) : {left : int, right : int, gap : real} list =
    if not (#overlapTargets prep) then []
    else
      let
        val n = #n ctx
        val pad = #nodePaddingPt (#cola (#opts ctx))
        val sizes = #nodeSizes ctx
        val order = Array.tabulate (n, fn i => i)
        val () = ArraySort.sort (fn (a, b) =>
          let
            val ax = Array.sub (xArr, a) - 0.5 * #width (Vector.sub (sizes, a))
            val bx = Array.sub (xArr, b) - 0.5 * #width (Vector.sub (sizes, b))
          in
            case Real.compare (ax, bx) of
              EQUAL => Int.compare (a, b)
            | ord => ord
          end) order

        val out = ref ([] : {left : int, right : int, gap : real} list)
        (* Scanline sweep on sorted left-X edges *)
        fun outer idx =
          if idx >= n then ()
          else
            let
              val i = Array.sub (order, idx)
              val szi = Vector.sub (sizes, i)
              val xi = Array.sub (xArr, i)
              val yi = Array.sub (yArr, i)
              val hwi = 0.5 * #width szi + 0.5 * pad
              val hhi = 0.5 * #height szi + 0.5 * pad
              val maxXi = xi + hwi
              fun inner jdx =
                if jdx >= n then ()
                else
                  let
                    val j = Array.sub (order, jdx)
                    val szj = Vector.sub (sizes, j)
                    val xj = Array.sub (xArr, j)
                    val hwj = 0.5 * #width szj + 0.5 * pad
                  in
                    if xj - hwj >= maxXi - 1.0e~6 then ()
                    else
                      let
                        val yj = Array.sub (yArr, j)
                        val hhj = 0.5 * #height szj + 0.5 * pad
                        val ox = (hwi + hwj) - Real.abs (xi - xj)
                        val oy = (hhi + hhj) - Real.abs (yi - yj)
                      in
                        if ox > 1.0e~4 andalso oy > 1.0e~4 then
                          let
                            val gxi = Vector.sub (#repX prep, i)
                            val gxj = Vector.sub (#repX prep, j)
                            val gyi = Vector.sub (#repY prep, i)
                            val gyj = Vector.sub (#repY prep, j)
                            val canX = gxi <> gxj
                            val canY = gyi <> gyj
                            val useX =
                              if forX then canX andalso (not canY orelse ox <= oy)
                              else canY andalso (not canX orelse oy < ox orelse true)
                          in
                            if forX andalso useX then
                              let
                                val rxi = Vector.sub (#topoRankX prep, gxi)
                                val rxj = Vector.sub (#topoRankX prep, gxj)
                                val (l, r) = if rxi < rxj then (gxi, gxj) else (gxj, gxi)
                              in
                                out := {left = l, right = r, gap = hwi + hwj} :: !out
                              end
                            else if (not forX) andalso canY then
                              let
                                val ryi = Vector.sub (#topoRankY prep, gyi)
                                val ryj = Vector.sub (#topoRankY prep, gyj)
                                val (t, b) = if ryi < ryj then (gyi, gyj) else (gyj, gyi)
                              in
                                out := {left = t, right = b, gap = hhi + hhj} :: !out
                              end
                            else ()
                          end
                        else ();
                        inner (jdx + 1)
                      end
                  end
            in
              inner (idx + 1);
              outer (idx + 1)
            end
        val () = outer 0
      in
        !out
      end

  fun stepIpsepCola (ctx : context, x0 : real vector, y0 : real vector, iter : int,
                     distMat : real vector, weightMat : real vector, targetMat : real vector,
                     diagWeight : real vector, prep : cola_prepared) =
    let
      val n = #n ctx
      val minSoft = #minSoftening (#limits (#opts ctx))
      val edgeLen = #edgeLengthPt (#cola (#opts ctx))
    in
      if n <= 1 then
        State {
          ctx = ctx, x = x0, y = y0, iter = iter + 1, curEnergy = 0.0, isConverged = true,
          eng = StCola {
            distMat = distMat, weightMat = weightMat, targetMat = targetMat,
            diagWeight = diagWeight, prepared = prep
          }
        }
      else
        let
          (* Compute unconstrained majorization target coordinates (desiredX, desiredY) *)
          val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
          val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
          val () = separateCoincident (n, #pinned ctx, minSoft, xArr, yArr)

          val desX = Array.array (n, 0.0)
          val desY = Array.array (n, 0.0)
          val () =
            let
              fun calc i =
                if i >= n then ()
                else
                  let
                    val xi = Array.sub (xArr, i)
                    val yi = Array.sub (yArr, i)
                    val dw = Real.max (1.0e~9, Vector.sub (diagWeight, i))
                    fun acc (j, sx, sy) =
                      if j >= n then (sx, sy)
                      else if i = j then acc (j + 1, sx, sy)
                      else
                        let
                          val xj = Array.sub (xArr, j)
                          val yj = Array.sub (yArr, j)
                          val dx0 = xi - xj
                          val dy0 = yi - yj
                          val d2 = dx0 * dx0 + dy0 * dy0
                          val (ux, uy) =
                            if d2 >= minSoft * minSoft then
                              let val d = Math.sqrt d2 in (dx0 / d, dy0 / d) end
                            else pairUnitDir (i, j)
                          val w = Vector.sub (weightMat, i * n + j)
                          val del = Vector.sub (targetMat, i * n + j)
                        in
                          acc (j + 1, sx + w * (xj + del * ux), sy + w * (yj + del * uy))
                        end
                    val (sx, sy) = acc (0, 0.0, 0.0)
                  in
                    Array.update (desX, i, sx / dw);
                    Array.update (desY, i, sy / dw);
                    calc (i + 1)
                  end
            in
              calc 0
            end

          (* Solve X with VPSC (user SepX + AlignX + X overlap constraints) *)
          val ovX = generateOverlapConstraints (ctx, prep, desX, desY, true)
          val x1 = solveColaAxisVpsc (
            #numGroupsX prep, #repX prep, #topoRankX prep, #groupPinX prep,
            desX, diagWeight, #sepX prep, ovX)
          val x1Arr = Array.tabulate (n, fn i => Vector.sub (x1, i))

          (* Solve Y with VPSC (user SepY + AlignY + Y overlap constraints) *)
          val ovY = generateOverlapConstraints (ctx, prep, x1Arr, desY, false)
          val sepYStd = List.map (fn {top, bottom, gap} => {left = top, right = bottom, gap = gap}) (#sepY prep)
          val y1 = solveColaAxisVpsc (
            #numGroupsY prep, #repY prep, #topoRankY prep, #groupPinY prep,
            desY, diagWeight, sepYStd, ovY)
          val y1Arr = Array.tabulate (n, fn i => Vector.sub (y1, i))

          val eNew = computeStressEnergy (n, weightMat, targetMat, x1, y1)
          val maxDisp = maxVecDiff (n, #pinned ctx, x0, y0, x1Arr, y1Arr)
          val iter' = iter + 1
          val conv =
            maxDisp <= #tol (#opts ctx) * edgeLen orelse iter' >= #maxIterations (#opts ctx)
        in
          State {
            ctx = ctx,
            x = x1,
            y = y1,
            iter = iter',
            curEnergy = eNew,
            isConverged = conv,
            eng = StCola {
              distMat = distMat,
              weightMat = weightMat,
              targetMat = targetMat,
              diagWeight = diagWeight,
              prepared = prep
            }
          }
        end
    end

  (* ---- Spectral / Hall Layout ---- *)

  fun computeLaplacianEnergy (ctx : context, x : real vector, y : real vector) : real =
    Vector.foldl (fn ({u, v, weight}, acc) =>
      let
        val dx = Vector.sub (x, u) - Vector.sub (x, v)
        val dy = Vector.sub (y, u) - Vector.sub (y, v)
      in
        acc + weight * (dx * dx + dy * dy)
      end) 0.0 (#simpleEdges ctx)

  fun stepSpectralHall (ctx : context, x0 : real vector, y0 : real vector, iter : int) =
    let
      val n = #n ctx
      val sp = #spectral (#opts ctx)
      val scale = #scalePt sp
    in
      if n = 0 then
        State {ctx = ctx, x = x0, y = y0, iter = iter + 1, curEnergy = 0.0,
               isConverged = true, eng = StSpectral {solved = true}}
      else
        let
          val (compOf, numComp) = connectedComponents (n, #adj ctx)
          val compNodes = Array.array (numComp, [] : int list)
          val () =
            let fun collect i = if i < 0 then () else
                  let val c = Vector.sub (compOf, i)
                  in Array.update (compNodes, c, i :: Array.sub (compNodes, c)); collect (i - 1) end
            in collect (n - 1) end

          val xArr = Array.array (n, 0.0)
          val yArr = Array.array (n, 0.0)
          val curOffsetX = ref 0.0

          fun solveComp c =
            if c >= numComp then ()
            else
              let
                val nodes = Array.sub (compNodes, c)
                val nc = List.length nodes
              in
                if nc = 1 then
                  let val u = hd nodes
                  in
                    Array.update (xArr, u, !curOffsetX);
                    Array.update (yArr, u, 0.0);
                    curOffsetX := !curOffsetX + scale * 0.5
                  end
                else if nc = 2 then
                  (case nodes of
                     [u, v] =>
                       (Array.update (xArr, u, !curOffsetX - 0.25 * scale);
                        Array.update (yArr, u, 0.0);
                        Array.update (xArr, v, !curOffsetX + 0.25 * scale);
                        Array.update (yArr, v, 0.0);
                        curOffsetX := !curOffsetX + scale)
                   | _ => ())
                else
                  let
                    val localIdx = Array.array (n, ~1)
                    val () =
                      let
                        fun mapL (_, []) = ()
                          | mapL (idx, u :: us) = (Array.update (localIdx, u, idx); mapL (idx + 1, us))
                      in mapL (0, nodes) end
                    val deg = Array.array (nc, 0.0)
                    val () =
                      let
                        fun scan (idx, []) = ()
                          | scan (idx, u :: us) =
                              let
                                val d = List.foldl (fn ((_, w), acc) => acc + w) 0.0 (Vector.sub (#adj ctx, u))
                              in
                                Array.update (deg, idx, d);
                                scan (idx + 1, us)
                              end
                      in scan (0, nodes) end
                    val trips = ref ([] : (int * int * real) list)
                    val () =
                      let
                        fun addRows (idx, []) = ()
                          | addRows (idx, u :: us) =
                              let
                                val du = Array.sub (deg, idx)
                                val normFlag = #normalized sp
                              in
                                if normFlag then
                                  (trips := (idx, idx, if du > 0.0 then 1.0 else 0.0) :: !trips;
                                   List.app (fn (v, w) =>
                                     let
                                       val jdx = Array.sub (localIdx, v)
                                       val dv = Array.sub (deg, jdx)
                                       val denom = Math.sqrt (du * dv)
                                     in
                                       if denom > 1.0e~18 then
                                         trips := (idx, jdx, ~w / denom) :: !trips
                                       else ()
                                     end) (Vector.sub (#adj ctx, u)))
                                else
                                  (trips := (idx, idx, du) :: !trips;
                                   List.app (fn (v, w) =>
                                     trips := (idx, Array.sub (localIdx, v), ~w) :: !trips)
                                     (Vector.sub (#adj ctx, u)));
                                addRows (idx + 1, us)
                              end
                      in addRows (0, nodes) end
                    val lap = SparseMat.fromTriplets TensorDtype.f64 {rows = nc, cols = nc, entries = !trips}
                    val kReq = Int.min (nc, 4)
                    val eigMaxIt = Int.min (Int.max (1, #eigenMaxIter sp),
                      Int.max (1000, #maxIterations (#limits (#opts ctx))))
                    val eig = SparseEigen.eigsh {
                      k = kReq,
                      which = SparseEigen.SmallestAlg,
                      tol = #eigenTol sp,
                      maxIter = eigMaxIt,
                      ncv = NONE,
                      mode = SparseEigen.ModeRegular,
                      seed = #seed (#opts ctx)
                    } {a = lap, b = NONE}
                    val vals = Tensor.toVector (#values eig)
                    val vecsTen = #vectors eig
                    val nCols = Int.min (Vector.length vals, Tensor.dim (vecsTen, 1))
                    val vecs = Vector.tabulate (nCols, fn j =>
                      Tensor.toVector (Tensor.contiguous (Tensor.slice (vecsTen, [Tensor.All, Tensor.Idx j]))))
                    fun unnorm (idx, v) =
                      if #normalized sp andalso Array.sub (deg, idx) > 1.0e~12 then
                        v / Math.sqrt (Array.sub (deg, idx))
                      else v
                    fun vecAllFinite (v : real vector) : bool =
                      Vector.all Real.isFinite v
                    (* Pick first two finite non-constant eigenvectors *)
                    fun findNonTriv (idx, picked) =
                      if idx >= nCols orelse List.length picked >= 2 then List.rev picked
                      else
                        let
                          val lam = Vector.sub (vals, idx)
                          val vec = Vector.sub (vecs, idx)
                        in
                          if not (Real.isFinite lam) orelse not (vecAllFinite vec) then
                            findNonTriv (idx + 1, picked)
                          else
                            let
                              val v0 = unnorm (0, Vector.sub (vec, 0))
                              val (mn, mx) = Vector.foldli (fn (j, v, (a, b)) =>
                                let val u = unnorm (j, v)
                                in (Real.min (a, u), Real.max (b, u)) end) (v0, v0) vec
                            in
                              if Real.abs lam <= 1.0e~7 orelse mx - mn <= 1.0e~5 then
                                findNonTriv (idx + 1, picked)
                              else
                                findNonTriv (idx + 1, idx :: picked)
                            end
                        end
                    val chosen = findNonTriv (0, [])
                    fun placeCircle () =
                      let
                        val rad = 0.5 * scale
                        fun wr (_, []) = ()
                          | wr (idx, u :: us) =
                              let val ang = twoPi * Real.fromInt idx / Real.fromInt nc
                              in
                                Array.update (xArr, u, !curOffsetX + rad * Math.cos ang);
                                Array.update (yArr, u, rad * Math.sin ang);
                                wr (idx + 1, us)
                              end
                      in wr (0, nodes) end
                    val () =
                      if nCols = 0 then placeCircle ()
                      else
                        let
                          val (i1, i2) =
                            case chosen of
                              a :: b :: _ => (a, b)
                            | [a] => (a, a)
                            | [] => (if nCols >= 2 then 1 else 0,
                                     if nCols >= 3 then 2 else if nCols >= 2 then 1 else 0)
                          val vxRaw = Vector.sub (vecs, i1)
                          val vyRaw = Vector.sub (vecs, i2)
                        in
                          if not (vecAllFinite vxRaw) orelse not (vecAllFinite vyRaw) then
                            placeCircle ()
                          else
                            let
                              val maxSpan = ref 0.0
                              val () =
                                let
                                  fun calcSpan (idx, []) = ()
                                    | calcSpan (idx, _ :: us) =
                                        let
                                          val px = Real.abs (unnorm (idx, Vector.sub (vxRaw, idx)))
                                          val py = Real.abs (unnorm (idx, Vector.sub (vyRaw, idx)))
                                        in
                                          maxSpan := Real.max (!maxSpan, Real.max (px, py));
                                          calcSpan (idx + 1, us)
                                        end
                                in calcSpan (0, nodes) end
                              val sFac =
                                if Real.isFinite (!maxSpan) andalso !maxSpan > 1.0e~12 then
                                  (0.5 * scale) / !maxSpan
                                else scale
                              fun wr (idx, []) = ()
                                | wr (idx, u :: us) =
                                    let
                                      val px = !curOffsetX + sFac * unnorm (idx, Vector.sub (vxRaw, idx))
                                      val py = sFac * (if i1 = i2 then Real.fromInt idx / Real.fromInt nc - 0.5
                                                       else unnorm (idx, Vector.sub (vyRaw, idx)))
                                    in
                                      Array.update (xArr, u, if Real.isFinite px then px else !curOffsetX);
                                      Array.update (yArr, u, if Real.isFinite py then py else 0.0);
                                      wr (idx + 1, us)
                                    end
                            in wr (0, nodes) end
                        end
                    val () = curOffsetX := !curOffsetX + 1.3 * scale
                  in
                    ()
                  end;
                solveComp (c + 1)
              end
          val () = solveComp 0
          val () = alignToPinned (ctx, xArr, yArr)
          val x1 = Array.vector xArr
          val y1 = Array.vector yArr
        in
          State {
            ctx = ctx,
            x = x1,
            y = y1,
            iter = iter + 1,
            curEnergy = computeLaplacianEnergy (ctx, x1, y1),
            isConverged = true,
            eng = StSpectral {solved = true}
          }
        end
    end

  (* ---- Fruchterman-Reingold ---- *)

  fun initFr (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val fro = #fr (#opts ctx)
      val k = #idealLengthPt fro
      val n = #n ctx
      val t0 =
        if #initialTempPt fro > 0.0 then #initialTempPt fro
        else k * Real.max (1.0, Math.sqrt (Real.fromInt (Int.max (1, n)))) * 0.5
    in
      (StFr {temp = t0}, computeSparseEdgeEnergy (ctx, k, x, y))
    end

  fun stepFr (ctx : context, x0 : real vector, y0 : real vector, iter : int, temp : real) =
    let
      val n = #n ctx
      val fro = #fr (#opts ctx)
      val k = #idealLengthPt fro
      val k2 = k * k
      val minSoft = #minSoftening (#limits (#opts ctx))
      val pinned = #pinned ctx
      val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
      val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
      val () = separateCoincident (n, pinned, minSoft, xArr, yArr)

      val fx = Array.array (n, 0.0)
      val fy = Array.array (n, 0.0)

      (* Repulsion: Barnes-Hut quadtree or exact O(n^2) *)
      val () =
        if #barnesHut fro andalso n > 0 then
          let
            val bodies = Vector.tabulate (n, fn i =>
              {id = i, pos = G.pt (Array.sub (xArr, i), Array.sub (yArr, i)), mass = 1.0})
            val qt = Geom2dSpatial.buildQuadtree {quadrupole = false} bodies
            fun evalNode i =
              if i >= n then ()
              else if Vector.sub (pinned, i) then evalNode (i + 1)
              else
                let
                  val pi = G.pt (Array.sub (xArr, i), Array.sub (yArr, i))
                  val (rx, ry) = Geom2dSpatial.foldForces
                    {theta = #theta fro, softening = minSoft} qt pi
                    (fn (fnNode, (ax, ay)) =>
                      let
                        val dx = #x pi - #x (#pos fnNode)
                        val dy = #y pi - #y (#pos fnNode)
                        val d2 = #distSq fnNode
                      in
                        if dx * dx + dy * dy <= 1.0e~24 then (ax, ay)
                        else
                          let val coef = #mass fnNode * k2 / d2
                          in (ax + dx * coef, ay + dy * coef) end
                      end) (0.0, 0.0)
                in
                  Array.update (fx, i, rx);
                  Array.update (fy, i, ry);
                  evalNode (i + 1)
                end
          in
            evalNode 0
          end
        else
          let
            fun repI i =
              if i >= n then ()
              else
                let
                  val xi = Array.sub (xArr, i)
                  val yi = Array.sub (yArr, i)
                  fun repJ j =
                    if j >= n then ()
                    else
                      let
                        val dx0 = xi - Array.sub (xArr, j)
                        val dy0 = yi - Array.sub (yArr, j)
                        val d2 = dx0 * dx0 + dy0 * dy0
                        val (dx, dy, d2Eff) =
                          if d2 >= minSoft * minSoft then (dx0, dy0, d2)
                          else
                            let val (ux, uy) = pairUnitDir (i, j)
                            in (minSoft * ux, minSoft * uy, minSoft * minSoft) end
                        val coef = k2 / d2Eff
                        val rx = dx * coef
                        val ry = dy * coef
                      in
                        Array.update (fx, i, Array.sub (fx, i) + rx);
                        Array.update (fy, i, Array.sub (fy, i) + ry);
                        Array.update (fx, j, Array.sub (fx, j) - rx);
                        Array.update (fy, j, Array.sub (fy, j) - ry);
                        repJ (j + 1)
                      end
                in
                  repJ (i + 1);
                  repI (i + 1)
                end
          in
            repI 0
          end

      (* Edge attraction *)
      val () = Vector.app (fn {u, v, weight} =>
        let
          val dx = Array.sub (xArr, u) - Array.sub (xArr, v)
          val dy = Array.sub (yArr, u) - Array.sub (yArr, v)
          val d = Math.sqrt (dx * dx + dy * dy)
        in
          if d > 1.0e~12 then
            let
              val fa = weight * d / k
              val ax = dx * fa
              val ay = dy * fa
            in
              Array.update (fx, u, Array.sub (fx, u) - ax);
              Array.update (fy, u, Array.sub (fy, u) - ay);
              Array.update (fx, v, Array.sub (fx, v) + ax);
              Array.update (fy, v, Array.sub (fy, v) + ay)
            end
          else ()
        end) (#simpleEdges ctx)

      (* Optional gravity toward centroid/origin *)
      val grav = #gravity fro
      val () =
        if grav > 0.0 then
          let
            fun addG i =
              if i >= n then ()
              else
                (Array.update (fx, i, Array.sub (fx, i) - grav * Array.sub (xArr, i));
                 Array.update (fy, i, Array.sub (fy, i) - grav * Array.sub (yArr, i));
                 addG (i + 1))
          in addG 0 end
        else ()

      val () =
        let
          fun apply i =
            if i >= n then ()
            else
              (if not (Vector.sub (pinned, i)) then
                 let val (dx, dy) = clampDisp (Array.sub (fx, i), Array.sub (fy, i), temp)
                 in
                   Array.update (xArr, i, Array.sub (xArr, i) + dx);
                   Array.update (yArr, i, Array.sub (yArr, i) + dy)
                 end
               else ();
               apply (i + 1))
        in apply 0 end

      val x1 = Array.vector xArr
      val y1 = Array.vector yArr
      val maxDisp = maxVecDiff (n, pinned, x0, y0, xArr, yArr)
      val temp' = temp * #coolingRate fro
      val iter' = iter + 1
      val conv =
        temp' < 1.0e~6 orelse maxDisp <= #tol (#opts ctx) * k orelse iter' >= #maxIterations (#opts ctx)
    in
      State {
        ctx = ctx,
        x = x1,
        y = y1,
        iter = iter',
        curEnergy = computeSparseEdgeEnergy (ctx, k, x1, y1),
        isConverged = conv,
        eng = StFr {temp = temp'}
      }
    end

  (* ---- Yifan Hu / sfdp & OGDF FMMM Multilevel ---- *)

  fun extractSimpleEdges (csr : GraphCsr.t) : simple_edge vector =
    let
      val m = GraphCsr.edgeCount csr
      val acc = ref ([] : simple_edge list)
      fun lp e =
        if e >= m then ()
        else
          let val (u, v) = GraphCsr.edgeEndpoints (csr, e)
          in
            if u <> v then
              acc := {u = u, v = v, weight = GraphCsr.edgeWeight (csr, e)} :: !acc
            else ();
            lp (e + 1)
          end
      val () = lp 0
    in
      Vector.fromList (List.rev (!acc))
    end

  val coarsenStrategies = Vector.fromList [
    GraphCommunity.WalshawHu,
    GraphCommunity.HeavyEdgeMatching,
    GraphCommunity.AlgebraicDistance {rounds = 1, omega = 0.5, seed = 0w1}
  ]

  fun buildMultilevelHierarchy (ctx : context, isFmmm : bool, x0 : real vector, y0 : real vector)
      : ml_level vector * int * real vector * real vector * real =
    let
      val n = #n ctx
      val (targetN, maxLvlsRaw, baseIdeal) =
        if isFmmm then
          (#coarsenTargetNodes (#fmmm (#opts ctx)),
           #coarsenMaxLevels (#fmmm (#opts ctx)),
           #idealLengthPt (#fmmm (#opts ctx)))
        else
          (#coarsenTargetNodes (#sfdp (#opts ctx)),
           #coarsenMaxLevels (#sfdp (#opts ctx)),
           #idealLengthPt (#sfdp (#opts ctx)))
      val maxLvls = Int.min (maxLvlsRaw, 64)
      val strategy = Vector.sub (coarsenStrategies, if isFmmm then 1 else 0)
      val (hier, graphs) = GraphCommunity.coarsen {
        strategy = strategy,
        targetNodes = targetN,
        maxLevels = maxLvls,
        minRatio = 0.9,
        weighted = true
      } (GraphCsr.fullView (#csr ctx))
      val cVec = Vector.fromList (GraphHierarchy.coarseningLevels hier)
      val gVec = Vector.fromList graphs
      val nLevels = Vector.length gVec
      val cCount = Vector.length cVec
      val levelBudget = Int.max (15, #maxIterations (#opts ctx) div Int.max (1, nLevels))
      val emptyF2c = Vector.fromList ([] : int list)

      val massesArr = Array.array (nLevels, Vector.fromList ([] : real list))
      val () =
        if nLevels > 0 then
          let
            val () = Array.update (massesArr, 0, Vector.tabulate (n, fn _ => 1.0))
            fun fillMass l =
              if l + 1 >= nLevels orelse l >= cCount then ()
              else
                let
                  val cl = Vector.sub (cVec, l)
                  val f2c = #fineToCoarse cl
                  val cn = #coarseCount cl
                  val prevMass = Array.sub (massesArr, l)
                  val nextMass = Array.array (cn, 0.0)
                  val fn_ = Vector.length prevMass
                  fun sumM i =
                    if i >= fn_ then ()
                    else
                      let val c = Vector.sub (f2c, i)
                      in
                        Array.update (nextMass, c, Array.sub (nextMass, c) + Vector.sub (prevMass, i));
                        sumM (i + 1)
                      end
                in
                  sumM 0;
                  Array.update (massesArr, l + 1, Array.vector nextMass);
                  fillMass (l + 1)
                end
          in
            fillMass 0
          end
        else ()

      val levels = Vector.tabulate (nLevels, fn idx =>
        let
          val g = Vector.sub (gVec, idx)
          val scalePow = Math.pow (1.3, Real.fromInt idx)
          val f2c =
            if idx + 1 < nLevels andalso idx < cCount then #fineToCoarse (Vector.sub (cVec, idx))
            else emptyF2c
        in
          {
            csr = g,
            masses = Array.sub (massesArr, idx),
            edges = extractSimpleEdges g,
            idealLen = baseIdeal * scalePow,
            perLevelMaxIter = levelBudget,
            fineToCoarse = f2c
          }
        end)
      val numL = Vector.length levels
      val topIdx = Int.max (0, numL - 1)

      (* Project initial positions upward to coarsest level *)
      fun projectUp (l, cx : real vector, cy : real vector) : real vector * real vector =
        if l >= topIdx then (cx, cy)
        else
          let
            val lvl = Vector.sub (levels, l)
            val f2c = #fineToCoarse lvl
          in
            if Vector.length f2c = 0 then (cx, cy)
            else
              let
                val cn = GraphCsr.nodeCount (#csr (Vector.sub (levels, l + 1)))
                val sx = Array.array (cn, 0.0)
                val sy = Array.array (cn, 0.0)
                val cnt = Array.array (cn, 0)
                val fn_ = Vector.length cx
                fun sumP i =
                  if i >= fn_ then ()
                  else
                    let val c = Vector.sub (f2c, i)
                    in
                      Array.update (sx, c, Array.sub (sx, c) + Vector.sub (cx, i));
                      Array.update (sy, c, Array.sub (sy, c) + Vector.sub (cy, i));
                      Array.update (cnt, c, Array.sub (cnt, c) + 1);
                      sumP (i + 1)
                    end
                val () = sumP 0
                val nx = Vector.tabulate (cn, fn c =>
                  let val k = Array.sub (cnt, c)
                  in if k > 0 then Array.sub (sx, c) / Real.fromInt k else 0.0 end)
                val ny = Vector.tabulate (cn, fn c =>
                  let val k = Array.sub (cnt, c)
                  in if k > 0 then Array.sub (sy, c) / Real.fromInt k else 0.0 end)
              in
                projectUp (l + 1, nx, ny)
              end
          end

      val (topX, topY) = projectUp (0, x0, y0)
      val topIdeal = if numL > 0 then #idealLen (Vector.sub (levels, topIdx)) else baseIdeal
    in
      (levels, topIdx, topX, topY, topIdeal)
    end

  fun prolongateDown (levels : ml_level vector, l : int,
                      xCur : real vector, yCur : real vector) : real vector * real vector =
    if l <= 0 then (xCur, yCur)
    else
      let
        val xRef = ref xCur
        val yRef = ref yCur
        fun stepDown lvlIdx =
          if lvlIdx <= 0 then ()
          else
            let
              val fineLvl = Vector.sub (levels, lvlIdx - 1)
              val f2c = #fineToCoarse fineLvl
            in
              if Vector.length f2c = 0 then ()
              else
                let
                  val fn_ = Vector.length f2c
                  val cx = !xRef
                  val cy = !yRef
                  val kFine = #idealLen fineLvl
                  val nx = Vector.tabulate (fn_, fn i =>
                    let
                      val c = Vector.sub (f2c, i)
                      val (ux, _) = nodeNudgeDir i
                    in
                      Vector.sub (cx, c) + 0.05 * kFine * ux
                    end)
                  val ny = Vector.tabulate (fn_, fn i =>
                    let
                      val c = Vector.sub (f2c, i)
                      val (_, uy) = nodeNudgeDir i
                    in
                      Vector.sub (cy, c) + 0.05 * kFine * uy
                    end)
                in
                  xRef := nx;
                  yRef := ny;
                  stepDown (lvlIdx - 1)
                end
            end
        val () = stepDown l
      in
        (!xRef, !yRef)
      end

  fun initMultilevel (ctx : context, isFmmm : bool, x0 : real vector, y0 : real vector) : engine_state * real =
    if #n ctx = 0 then
      let
        val baseIdeal = if isFmmm then #idealLengthPt (#fmmm (#opts ctx)) else #idealLengthPt (#sfdp (#opts ctx))
      in
        (StMultilevel {
          isFmmm = isFmmm,
          levels = Vector.fromList [],
          curLevel = 0,
          curX = x0,
          curY = y0,
          levelIter = 0,
          stepSize = baseIdeal,
          progress = 0,
          prevEnergy = Real.posInf
        }, 0.0)
      end
    else
      let
        val (levels, topIdx, topX, topY, topIdeal) = buildMultilevelHierarchy (ctx, isFmmm, x0, y0)
        val e0 = computeSparseEdgeEnergy (ctx, topIdeal, x0, y0)
      in
        (StMultilevel {
          isFmmm = isFmmm,
          levels = levels,
          curLevel = topIdx,
          curX = topX,
          curY = topY,
          levelIter = 0,
          stepSize = topIdeal,
          progress = 0,
          prevEnergy = Real.posInf
        }, e0)
      end

  fun stepMultilevel (ctx : context, x0 : real vector, y0 : real vector, iter : int,
                      isFmmm : bool, levels : ml_level vector, curLevel : int,
                      curX : real vector, curY : real vector, levelIter : int,
                      stepSize : real, progress : int, prevEnergy : real) =
    let
      val nFine = #n ctx
      val minSoft = #minSoftening (#limits (#opts ctx))
      val numL = Vector.length levels
    in
      if nFine = 0 orelse numL = 0 then
        State {
          ctx = ctx, x = x0, y = y0, iter = iter + 1, curEnergy = 0.0, isConverged = true,
          eng = StMultilevel {
            isFmmm = isFmmm, levels = levels, curLevel = curLevel,
            curX = curX, curY = curY, levelIter = levelIter,
            stepSize = stepSize, progress = progress, prevEnergy = prevEnergy
          }
        }
      else
        let
          val lvl = Vector.sub (levels, curLevel)
          val nc = GraphCsr.nodeCount (#csr lvl)
          val k = #idealLen lvl
          val masses = #masses lvl
          val xArr = Array.tabulate (nc, fn i => Vector.sub (curX, i))
          val yArr = Array.tabulate (nc, fn i => Vector.sub (curY, i))
          val noPins = Vector.tabulate (nc, fn _ => false)
          val pinMask = if curLevel = 0 then #pinned ctx else noPins
          val () = separateCoincident (nc, pinMask, minSoft, xArr, yArr)

          val (theta, repExp, adaptiveStep, useQuad, springStr, repStr) =
            if isFmmm then
              let val f = #fmmm (#opts ctx)
              in (#barnesHutTheta f, 1.0, 0.9, #useQuadrupole f, #springStrength f, #repulsionStrength f) end
            else
              let val s = #sfdp (#opts ctx)
              in (#barnesHutTheta s, #repulsionExponent s, #adaptiveStep s, false, 1.0, 1.0) end

          val bodies = Vector.tabulate (nc, fn i =>
            {id = i, pos = G.pt (Array.sub (xArr, i), Array.sub (yArr, i)), mass = Vector.sub (masses, i)})
          val qt = Geom2dSpatial.buildQuadtree {quadrupole = useQuad} bodies

          val fx = Array.array (nc, 0.0)
          val fy = Array.array (nc, 0.0)
          val cRepRaw = repStr * 0.25 * Math.pow (k, 1.0 + repExp)
          val cRep =
            if Real.isFinite cRepRaw then Real.min (1.0e12, Real.max (0.0, cRepRaw))
            else 1.0e12

          (* Barnes-Hut / Multipole repulsion *)
          val () =
            let
              fun repNode i =
                if i >= nc then ()
                else if Vector.sub (pinMask, i) then repNode (i + 1)
                else
                  let
                    val pi = G.pt (Array.sub (xArr, i), Array.sub (yArr, i))
                    val mi = Vector.sub (masses, i)
                    val (rx, ry) = Geom2dSpatial.foldForces
                      {theta = theta, softening = minSoft} qt pi
                      (fn (fnNode, (ax, ay)) =>
                        let
                          val dx = #x pi - #x (#pos fnNode)
                          val dy = #y pi - #y (#pos fnNode)
                          val d2 = #distSq fnNode
                        in
                          if dx * dx + dy * dy <= 1.0e~24 orelse not (Real.isFinite d2) then (ax, ay)
                          else
                            let
                              val mOther = #mass fnNode
                              val denom = Math.pow (d2, 0.5 * (repExp + 2.0))
                              val monoRaw =
                                if Real.isFinite denom andalso denom > 1.0e~30 then
                                  cRep * mi * mOther / denom
                                else 0.0
                              val monoCoef =
                                if Real.isFinite monoRaw then Real.min (1.0e12, monoRaw) else 0.0
                              val (qx, qy) =
                                case #quadrupole fnNode of
                                  NONE => (0.0, 0.0)
                                | SOME {qxx, qxy, qyy} =>
                                    let
                                      val tr = qxx + qyy
                                      val s = qxx * dx * dx + 2.0 * qxy * dx * dy + qyy * dy * dy
                                      val r4 = d2 * d2
                                      val r6 = r4 * d2
                                    in
                                      if not (Real.isFinite r6) orelse r6 <= 1.0e~30 then (0.0, 0.0)
                                      else
                                        let
                                          val qScale = cRep * mi / Real.max (1.0e~12, mOther)
                                          val gx = ~(tr * dx) / r4 - 2.0 * (qxx * dx + qxy * dy) / r4 + 4.0 * s * dx / r6
                                          val gy = ~(tr * dy) / r4 - 2.0 * (qxy * dx + qyy * dy) / r4 + 4.0 * s * dy / r6
                                          val lim = 0.5 * monoCoef * Math.sqrt d2
                                          val qm = safeHypot (gx, gy) * qScale
                                          val (rxQ, ryQ) =
                                            if Real.isFinite qm andalso qm > lim andalso qm > 1.0e~18 then
                                              (qScale * gx * (lim / qm), qScale * gy * (lim / qm))
                                            else (qScale * gx, qScale * gy)
                                        in
                                          if Real.isFinite rxQ andalso Real.isFinite ryQ then (rxQ, ryQ)
                                          else (0.0, 0.0)
                                        end
                                    end
                            in
                              (ax + dx * monoCoef + qx, ay + dy * monoCoef + qy)
                            end
                        end) (0.0, 0.0)
                  in
                    Array.update (fx, i, rx);
                    Array.update (fy, i, ry);
                    repNode (i + 1)
                  end
            in
              repNode 0
            end

          (* Attractive spring forces along coarse edges *)
          val () = Vector.app (fn {u, v, weight} =>
            let
              val dx = Array.sub (xArr, u) - Array.sub (xArr, v)
              val dy = Array.sub (yArr, u) - Array.sub (yArr, v)
              val d = Math.sqrt (dx * dx + dy * dy)
            in
              if d > 1.0e~12 then
                let
                  val fa = springStr * weight * d / k
                  val ax = dx * fa
                  val ay = dy * fa
                in
                  Array.update (fx, u, Array.sub (fx, u) - ax);
                  Array.update (fy, u, Array.sub (fy, u) - ay);
                  Array.update (fx, v, Array.sub (fx, v) + ax);
                  Array.update (fy, v, Array.sub (fy, v) + ay)
                end
              else ()
            end) (#edges lvl)

          (* Update positions along force direction scaled by adaptive stepSize *)
          val forceEnergy = ref 0.0
          val () =
            let
              fun upd i =
                if i >= nc then ()
                else if Vector.sub (pinMask, i) then upd (i + 1)
                else
                  let
                    val gx = Array.sub (fx, i)
                    val gy = Array.sub (fy, i)
                    val g2 = gx * gx + gy * gy
                  in
                    forceEnergy := !forceEnergy + g2;
                    if g2 > 1.0e~24 then
                      let
                        val gn = Math.sqrt g2
                        val s = Real.min (stepSize, gn * 0.25)
                      in
                        Array.update (xArr, i, Array.sub (xArr, i) + (gx / gn) * s);
                        Array.update (yArr, i, Array.sub (yArr, i) + (gy / gn) * s)
                      end
                    else ();
                    upd (i + 1)
                  end
            in upd 0 end

          val newX = Array.vector xArr
          val newY = Array.vector yArr
          val maxDisp = maxVecDiff (nc, pinMask, curX, curY, xArr, yArr)

          (* Yifan Hu adaptive step-length cooling *)
          val newE = !forceEnergy
          val (nextStep, nextProg) =
            if newE < prevEnergy then
              if progress + 1 >= 5 then (Real.min (k * 2.0, stepSize / adaptiveStep), 0)
              else (stepSize, progress + 1)
            else
              (stepSize * adaptiveStep, 0)

          val iter' = iter + 1
          val levelIter' = levelIter + 1
          val levelDone =
            maxDisp <= #tol (#opts ctx) * k
            orelse (curLevel > 0 andalso levelIter' >= #perLevelMaxIter lvl)

          val (nextLevel, nextCurX, nextCurY, nextLvlIter, nextStep', nextProg', nextPrevE, conv) =
            if curLevel > 0 andalso levelDone then
              let
                val fineLvl = Vector.sub (levels, curLevel - 1)
                val f2c = #fineToCoarse fineLvl
                val fn_ = Vector.length f2c
                val kFine = #idealLen fineLvl
                val pxArr = Array.tabulate (fn_, fn i =>
                  if curLevel - 1 = 0 andalso Vector.sub (#pinned ctx, i) then
                    Vector.sub (#pinX ctx, i)
                  else
                    let
                      val c = Vector.sub (f2c, i)
                      val (ux, _) = nodeNudgeDir i
                    in Vector.sub (newX, c) + 0.05 * kFine * ux end)
                val pyArr = Array.tabulate (fn_, fn i =>
                  if curLevel - 1 = 0 andalso Vector.sub (#pinned ctx, i) then
                    Vector.sub (#pinY ctx, i)
                  else
                    let
                      val c = Vector.sub (f2c, i)
                      val (_, uy) = nodeNudgeDir i
                    in Vector.sub (newY, c) + 0.05 * kFine * uy end)
              in
                (curLevel - 1, Array.vector pxArr, Array.vector pyArr,
                 0, kFine, 0, Real.posInf, iter' >= #maxIterations (#opts ctx))
              end
            else
              (curLevel, newX, newY, levelIter', nextStep, nextProg, newE,
               (curLevel = 0 andalso levelDone) orelse iter' >= #maxIterations (#opts ctx))

          (* Prolongate to finest level for snapshot/energy visibility *)
          val (fineX, fineY) =
            if nextLevel = 0 then (nextCurX, nextCurY)
            else
              let
                val (px, py) = prolongateDown (levels, nextLevel, nextCurX, nextCurY)
                val px' = Vector.tabulate (nFine, fn i =>
                  if Vector.sub (#pinned ctx, i) then Vector.sub (#pinX ctx, i) else Vector.sub (px, i))
                val py' = Vector.tabulate (nFine, fn i =>
                  if Vector.sub (#pinned ctx, i) then Vector.sub (#pinY ctx, i) else Vector.sub (py, i))
              in (px', py') end
          val fineIdeal = #idealLen (Vector.sub (levels, 0))
        in
          State {
            ctx = ctx,
            x = fineX,
            y = fineY,
            iter = iter',
            curEnergy = computeSparseEdgeEnergy (ctx, fineIdeal, fineX, fineY),
            isConverged = conv,
            eng = StMultilevel {
              isFmmm = isFmmm,
              levels = levels,
              curLevel = nextLevel,
              curX = nextCurX,
              curY = nextCurY,
              levelIter = nextLvlIter,
              stepSize = nextStep',
              progress = nextProg',
              prevEnergy = nextPrevE
            }
          }
        end
    end

  (* ---- Gephi ForceAtlas2 ---- *)

  fun initForceAtlas2 (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val n = #n ctx
      val fa = #forceAtlas2 (#opts ctx)
      val degs = Vector.tabulate (n, fn i => Real.fromInt (List.length (Vector.sub (#adj ctx, i))))
      val zeros = Vector.tabulate (n, fn _ => 0.0)
    in
      (StForceAtlas2 {
        degrees = degs,
        prevFx = zeros,
        prevFy = zeros,
        globalSpeed = 1.0
      }, computeSparseEdgeEnergy (ctx, #scalingRatio fa, x, y))
    end

  fun stepForceAtlas2 (ctx : context, x0 : real vector, y0 : real vector, iter : int,
                       degrees : real vector, prevFx : real vector, prevFy : real vector,
                       globalSpeed : real) =
    let
      val n = #n ctx
      val fa = #forceAtlas2 (#opts ctx)
      val minSoft = #minSoftening (#limits (#opts ctx))
      val pinned = #pinned ctx
      val radii = #nodeRadii ctx
      val pad = #nodePaddingPt fa
      val kr = #scalingRatio fa
      val krOverlap = 100.0 * kr
      val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
      val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
      val () = separateCoincident (n, pinned, minSoft, xArr, yArr)

      val fx = Array.array (n, 0.0)
      val fy = Array.array (n, 0.0)
      val masses = Vector.tabulate (n, fn i => Vector.sub (degrees, i) + 1.0)

      (* Repulsion: Barnes-Hut + optional R-tree overlap check, or exact O(n^2) *)
      val () =
        if #barnesHut fa andalso n > 0 then
          let
            val bodies = Vector.tabulate (n, fn i =>
              {id = i, pos = G.pt (Array.sub (xArr, i), Array.sub (yArr, i)), mass = Vector.sub (masses, i)})
            val qt = Geom2dSpatial.buildQuadtree {quadrupole = false} bodies
            fun evalRep i =
              if i >= n then ()
              else if Vector.sub (pinned, i) then evalRep (i + 1)
              else
                let
                  val pi = G.pt (Array.sub (xArr, i), Array.sub (yArr, i))
                  val mi = Vector.sub (masses, i)
                  val (rx, ry) = Geom2dSpatial.foldForces
                    {theta = #barnesHutTheta fa, softening = minSoft} qt pi
                    (fn (fnNode, (ax, ay)) =>
                      let
                        val dx = #x pi - #x (#pos fnNode)
                        val dy = #y pi - #y (#pos fnNode)
                        val d2 = #distSq fnNode
                      in
                        if dx * dx + dy * dy <= 1.0e~24 then (ax, ay)
                        else
                          let val coef = kr * mi * #mass fnNode / d2
                          in (ax + dx * coef, ay + dy * coef) end
                      end) (0.0, 0.0)
                in
                  Array.update (fx, i, rx);
                  Array.update (fy, i, ry);
                  evalRep (i + 1)
                end
            val () = evalRep 0
          in
            if #preventOverlap fa then
              let
                val boxes = Vector.tabulate (n, fn i =>
                  let
                    val r = Vector.sub (radii, i) + 0.5 * pad
                    val px = Array.sub (xArr, i)
                    val py = Array.sub (yArr, i)
                  in
                    (i, {minX = px - r, minY = py - r, maxX = px + r, maxY = py + r})
                  end)
                val rtree = Geom2dSpatial.bulkLoadRtree boxes
                fun checkOv i =
                  if i >= n then ()
                  else
                    let
                      val (_, bi) = Vector.sub (boxes, i)
                      val hits = Geom2dSpatial.queryRtreeBox (rtree, bi)
                      val ri = Vector.sub (radii, i) + 0.5 * pad
                      val mi = Vector.sub (masses, i)
                    in
                      List.app (fn j =>
                        if j > i then
                          let
                            val dx0 = Array.sub (xArr, i) - Array.sub (xArr, j)
                            val dy0 = Array.sub (yArr, i) - Array.sub (yArr, j)
                            val d = Math.sqrt (dx0 * dx0 + dy0 * dy0)
                            val rSum = ri + Vector.sub (radii, j) + 0.5 * pad
                          in
                            if d < rSum then
                              let
                                val (ux, uy) =
                                  if d > minSoft then (dx0 / d, dy0 / d) else pairUnitDir (i, j)
                                val fOv = krOverlap * mi * Vector.sub (masses, j)
                              in
                                Array.update (fx, i, Array.sub (fx, i) + ux * fOv);
                                Array.update (fy, i, Array.sub (fy, i) + uy * fOv);
                                Array.update (fx, j, Array.sub (fx, j) - ux * fOv);
                                Array.update (fy, j, Array.sub (fy, j) - uy * fOv)
                              end
                            else ()
                          end
                        else ()) hits;
                      checkOv (i + 1)
                    end
              in
                checkOv 0
              end
            else ()
          end
        else
          let
            fun repI i =
              if i >= n then ()
              else
                let
                  val xi = Array.sub (xArr, i)
                  val yi = Array.sub (yArr, i)
                  val mi = Vector.sub (masses, i)
                  val ri = Vector.sub (radii, i) + 0.5 * pad
                  fun repJ j =
                    if j >= n then ()
                    else
                      let
                        val dx0 = xi - Array.sub (xArr, j)
                        val dy0 = yi - Array.sub (yArr, j)
                        val d2 = dx0 * dx0 + dy0 * dy0
                        val mj = Vector.sub (masses, j)
                        val (ux, uy, d) =
                          if d2 >= minSoft * minSoft then
                            let val dd = Math.sqrt d2 in (dx0 / dd, dy0 / dd, dd) end
                          else
                            let val (ax, ay) = pairUnitDir (i, j) in (ax, ay, minSoft) end
                        val fMag =
                          if #preventOverlap fa then
                            let val dPrime = d - (ri + Vector.sub (radii, j) + 0.5 * pad)
                            in
                              if dPrime > minSoft then kr * mi * mj / dPrime
                              else krOverlap * mi * mj
                            end
                          else kr * mi * mj / d
                      in
                        Array.update (fx, i, Array.sub (fx, i) + ux * fMag);
                        Array.update (fy, i, Array.sub (fy, i) + uy * fMag);
                        Array.update (fx, j, Array.sub (fx, j) - ux * fMag);
                        Array.update (fy, j, Array.sub (fy, j) - uy * fMag);
                        repJ (j + 1)
                      end
                in
                  repJ (i + 1);
                  repI (i + 1)
                end
          in
            repI 0
          end

      (* Gravity toward origin *)
      val gVal = #gravity fa
      val () =
        if gVal > 0.0 then
          let
            fun addG i =
              if i >= n then ()
              else
                let
                  val px = Array.sub (xArr, i)
                  val py = Array.sub (yArr, i)
                  val d = Math.sqrt (px * px + py * py)
                  val mi = Vector.sub (masses, i)
                in
                  if d > minSoft then
                    let
                      val coef =
                        if #strongGravity fa then gVal * kr * mi
                        else gVal * mi / d
                    in
                      Array.update (fx, i, Array.sub (fx, i) - px * coef);
                      Array.update (fy, i, Array.sub (fy, i) - py * coef)
                    end
                  else ();
                  addG (i + 1)
                end
          in addG 0 end
        else ()

      (* Edge attraction: LinLog, Dissuade Hubs, EdgeWeightInfluence, PreventOverlap *)
      val ewi = #edgeWeightInfluence fa
      val linLog = #linLog fa
      val dissuade = #dissuadeHubs fa
      val preventOv = #preventOverlap fa
      val () = Vector.app (fn {u, v, weight} =>
        let
          val dx = Array.sub (xArr, u) - Array.sub (xArr, v)
          val dy = Array.sub (yArr, u) - Array.sub (yArr, v)
          val d = Math.sqrt (dx * dx + dy * dy)
          val dEff =
            if preventOv then
              d - (Vector.sub (radii, u) + Vector.sub (radii, v) + pad)
            else d
        in
          if d > 1.0e~12 andalso (not preventOv orelse dEff > 0.0) then
            let
              val ewRaw =
                if Real.abs ewi <= 1.0e~12 then 1.0
                else if Real.abs (ewi - 1.0) <= 1.0e~12 then weight
                else Math.pow (weight, ewi)
              val ew =
                if Real.isFinite ewRaw then Real.min (1.0e12, Real.max (1.0e~12, ewRaw))
                else if weight >= 1.0 then 1.0e12 else 1.0e~12
              val baseAttr =
                if linLog then Math.ln (1.0 + dEff) / d
                else dEff / d
              val attU = ew * baseAttr / (if dissuade then Vector.sub (masses, u) else 1.0)
              val attV = ew * baseAttr / (if dissuade then Vector.sub (masses, v) else 1.0)
            in
              Array.update (fx, u, Array.sub (fx, u) - dx * attU);
              Array.update (fy, u, Array.sub (fy, u) - dy * attU);
              Array.update (fx, v, Array.sub (fx, v) + dx * attV);
              Array.update (fy, v, Array.sub (fy, v) + dy * attV)
            end
          else ()
        end) (#simpleEdges ctx)

      (* Adaptive global swing & traction speed *)
      val (totSwing, totTraction) =
        let
          fun acc (i, sw, tr) =
            if i >= n then (sw, tr)
            else if Vector.sub (pinned, i) then acc (i + 1, sw, tr)
            else
              let
                val fxCur = Array.sub (fx, i)
                val fyCur = Array.sub (fy, i)
                val fxPrev = Vector.sub (prevFx, i)
                val fyPrev = Vector.sub (prevFy, i)
                val swx = fxCur - fxPrev
                val swy = fyCur - fyPrev
                val trx = fxCur + fxPrev
                val try_ = fyCur + fyPrev
                val mi = Vector.sub (masses, i)
                val dSw = mi * safeHypot (swx, swy)
                val dTr = 0.5 * mi * safeHypot (trx, try_)
              in
                acc (i + 1,
                     if Real.isFinite dSw then sw + dSw else sw,
                     if Real.isFinite dTr then tr + dTr else tr)
              end
        in
          acc (0, 0.0, 0.0)
        end

      val targetSpeed =
        if Real.isFinite totSwing andalso Real.isFinite totTraction andalso totSwing > 1.0e~12 then
          #jitterTolerance fa * #jitterTolerance fa * (totTraction / totSwing)
        else globalSpeed * 1.5
      val newGlobalSpeed =
        if Real.isFinite targetSpeed then
          Real.max (1.0e~4, Real.min (10.0, Real.min (targetSpeed, globalSpeed * 1.5)))
        else globalSpeed

      val () =
        let
          fun apply i =
            if i >= n then ()
            else
              (if not (Vector.sub (pinned, i)) then
                 let
                   val fxCur = Array.sub (fx, i)
                   val fyCur = Array.sub (fy, i)
                   val swx = fxCur - Vector.sub (prevFx, i)
                   val swy = fyCur - Vector.sub (prevFy, i)
                   val swRaw = safeHypot (swx, swy)
                   val sw = if Real.isFinite swRaw then swRaw else 0.0
                   val factor = #speedRatio fa * newGlobalSpeed / (1.0 + newGlobalSpeed * Math.sqrt sw)
                   val maxFactor = if preventOv then 0.25 else 2.0
                   val s = Real.min (factor, maxFactor)
                   val (dx, dy) = clampDisp (s * fxCur, s * fyCur, kr * 2.5)
                 in
                   Array.update (xArr, i, Array.sub (xArr, i) + dx);
                   Array.update (yArr, i, Array.sub (yArr, i) + dy)
                 end
               else ();
               apply (i + 1))
        in
          apply 0
        end

      val x1 = Array.vector xArr
      val y1 = Array.vector yArr
      val maxDisp = maxVecDiff (n, pinned, x0, y0, xArr, yArr)
      val iter' = iter + 1
      val conv = maxDisp <= #tol (#opts ctx) * kr orelse iter' >= #maxIterations (#opts ctx)
    in
      State {
        ctx = ctx,
        x = x1,
        y = y1,
        iter = iter',
        curEnergy = computeSparseEdgeEnergy (ctx, kr, x1, y1),
        isConverged = conv,
        eng = StForceAtlas2 {
          degrees = degrees,
          prevFx = Array.vector fx,
          prevFy = Array.vector fy,
          globalSpeed = newGlobalSpeed
        }
      }
    end

  (* ---- OpenOrd 5-stage simulated annealing ---- *)

  fun initOpenOrd (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val oo = #openOrd (#opts ctx)
      val maxIt = #maxIterations (#opts ctx)
      val sumF =
        #liquidFrac oo + #expansionFrac oo + #cooldownFrac oo + #crunchFrac oo + #simmerFrac oo
      val norm = if sumF > 1.0e~12 then sumF else 1.0
      fun alloc f = Real.round (Real.fromInt maxIt * (f / norm))
      val nL = alloc (#liquidFrac oo)
      val nE = nL + alloc (#expansionFrac oo)
      val nCo = nE + alloc (#cooldownFrac oo)
      val nCr = nCo + alloc (#crunchFrac oo)
      val nSi = Int.max (nCr, maxIt)

      (* Precompute edge-cutting factors: long / low-clustering edges get stronger cut *)
      val adj = #adj ctx
      val n = #n ctx
      val nbrSets = Array.tabulate (n, fn u =>
        List.foldl (fn ((v, _), acc) => IntSet.add (acc, v)) IntSet.empty (Vector.sub (adj, u)))
      val edgeCuts = Vector.map (fn {u, v, ...} =>
        let
          val su = Array.sub (nbrSets, u)
          val sv = Array.sub (nbrSets, v)
          val common = IntSet.size (IntSet.intersection (su, sv))
          val denom = Int.min (IntSet.size su, IntSet.size sv)
          val triRatio = if denom > 0 then Real.fromInt common / Real.fromInt denom else 0.0
        in
          1.0 - triRatio
        end) (#simpleEdges ctx)

      val stage0 =
        if maxIt <= 0 then StageDone
        else if nL > 0 then StageLiquid
        else if nE > 0 then StageExpansion
        else if nCo > 0 then StageCooldown
        else if nCr > 0 then StageCrunch
        else StageSimmer
    in
      (StOpenOrd {
        stage = stage0,
        edgeCuts = edgeCuts,
        rng = Random.fromSeed (#seed (#opts ctx)),
        liquidEnd = nL,
        expEnd = nE,
        coolEnd = nCo,
        crunchEnd = nCr,
        simmerEnd = nSi
      }, computeSparseEdgeEnergy (ctx, #idealLengthPt oo, x, y))
    end

  fun stepOpenOrd (ctx : context, x0 : real vector, y0 : real vector, iter : int,
                   stage : openord_stage, edgeCuts : real vector, rng : Random.gen,
                   liquidEnd : int, expEnd : int, coolEnd : int, crunchEnd : int, simmerEnd : int) =
    let
      val n = #n ctx
      val oo = #openOrd (#opts ctx)
      val k = #idealLengthPt oo
      val minSoft = #minSoftening (#limits (#opts ctx))
      val pinned = #pinned ctx
      val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
      val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
      val () = separateCoincident (n, pinned, minSoft, xArr, yArr)

      val (tempFrac, attScale, cutStrength, jitterFrac) =
        case stage of
          StageLiquid => (1.0, 1.0, 0.0, 0.4)
        | StageExpansion => (0.75, 0.85, #edgeCut oo, 0.25)
        | StageCooldown => (0.4, 1.0, #edgeCut oo, 0.1)
        | StageCrunch => (0.2, 1.6, #edgeCut oo * 0.25, 0.04)
        | StageSimmer => (0.06, 1.2, 0.0, 0.01)
        | StageDone => (0.0, 1.0, 0.0, 0.0)

      val fx = Array.array (n, 0.0)
      val fy = Array.array (n, 0.0)

      val () =
        if n > 0 then
          let
            val bodies = Vector.tabulate (n, fn i =>
              {id = i, pos = G.pt (Array.sub (xArr, i), Array.sub (yArr, i)), mass = 1.0})
            val qt = Geom2dSpatial.buildQuadtree {quadrupole = false} bodies
            val k2 = k * k
            fun rep i =
              if i >= n then ()
              else if Vector.sub (pinned, i) then rep (i + 1)
              else
                let
                  val pi = G.pt (Array.sub (xArr, i), Array.sub (yArr, i))
                  val (rx, ry) = Geom2dSpatial.foldForces
                    {theta = 0.8, softening = minSoft} qt pi
                    (fn (fnNode, (ax, ay)) =>
                      let
                        val dx = #x pi - #x (#pos fnNode)
                        val dy = #y pi - #y (#pos fnNode)
                        val d2 = #distSq fnNode
                      in
                        if dx * dx + dy * dy <= 1.0e~24 then (ax, ay)
                        else
                          let val coef = #mass fnNode * k2 / d2
                          in (ax + dx * coef, ay + dy * coef) end
                      end) (0.0, 0.0)
                in
                  Array.update (fx, i, rx);
                  Array.update (fy, i, ry);
                  rep (i + 1)
                end
          in
            rep 0
          end
        else ()

      val () = Vector.appi (fn (eIdx, {u, v, weight}) =>
        let
          val dx = Array.sub (xArr, u) - Array.sub (xArr, v)
          val dy = Array.sub (yArr, u) - Array.sub (yArr, v)
          val d = Math.sqrt (dx * dx + dy * dy)
          val cutScore = Vector.sub (edgeCuts, eIdx)
          val lenFactor = if d > 1.5 * k then 1.0 else 0.3
          val effCut = Real.max (0.05, 1.0 - cutStrength * cutScore * lenFactor)
        in
          if d > 1.0e~12 then
            let
              val fa = attScale * effCut * weight * d / k
            in
              Array.update (fx, u, Array.sub (fx, u) - dx * fa);
              Array.update (fy, u, Array.sub (fy, u) - dy * fa);
              Array.update (fx, v, Array.sub (fx, v) + dx * fa);
              Array.update (fy, v, Array.sub (fy, v) + dy * fa)
            end
          else ()
        end) (#simpleEdges ctx)

      val rngRef = ref rng
      val maxDispCap = Real.max (0.5, tempFrac * k * 1.5)
      val () =
        let
          fun apply i =
            if i >= n then ()
            else
              (if not (Vector.sub (pinned, i)) then
                 let
                   val (rx, r1) = Random.real (!rngRef)
                   val (ry, r2) = Random.real r1
                   val () = rngRef := r2
                   val jx = (rx - 0.5) * 2.0 * jitterFrac * k
                   val jy = (ry - 0.5) * 2.0 * jitterFrac * k
                   val (dx, dy) = clampDisp (Array.sub (fx, i) + jx, Array.sub (fy, i) + jy, maxDispCap)
                 in
                   Array.update (xArr, i, Array.sub (xArr, i) + dx);
                   Array.update (yArr, i, Array.sub (yArr, i) + dy)
                 end
               else ();
               apply (i + 1))
        in apply 0 end

      val x1 = Array.vector xArr
      val y1 = Array.vector yArr
      val iter' = iter + 1
      val nextStage =
        if iter' >= #maxIterations (#opts ctx) orelse iter' >= simmerEnd then StageDone
        else if iter' < liquidEnd then StageLiquid
        else if iter' < expEnd then StageExpansion
        else if iter' < coolEnd then StageCooldown
        else if iter' < crunchEnd then StageCrunch
        else StageSimmer
      val conv = nextStage = StageDone orelse iter' >= #maxIterations (#opts ctx)
    in
      State {
        ctx = ctx,
        x = x1,
        y = y1,
        iter = iter',
        curEnergy = computeSparseEdgeEnergy (ctx, k, x1, y1),
        isConverged = conv,
        eng = StOpenOrd {
          stage = nextStage,
          edgeCuts = edgeCuts,
          rng = !rngRef,
          liquidEnd = liquidEnd,
          expEnd = expEnd,
          coolEnd = coolEnd,
          crunchEnd = crunchEnd,
          simmerEnd = simmerEnd
        }
      }
    end

  (* ---- fdp / yFiles Cluster-Aware Organic ---- *)

  fun initClusterOrganic (ctx : context, x : real vector, y : real vector) : engine_state * real =
    let
      val co = #clusterOrganic (#opts ctx)
      val k = #idealLengthPt co
      val t0 = k * Real.max (1.0, Math.sqrt (Real.fromInt (Int.max (1, #n ctx)))) * 0.6
    in
      (StClusterOrganic {temp = t0}, computeSparseEdgeEnergy (ctx, k, x, y))
    end

  fun stepClusterOrganic (ctx : context, x0 : real vector, y0 : real vector, iter : int, temp : real) =
    let
      val n = #n ctx
      val co = #clusterOrganic (#opts ctx)
      val k = #idealLengthPt co
      val k2 = k * k
      val minSoft = #minSoftening (#limits (#opts ctx))
      val pinned = #pinned ctx
      val cc = #clusterCount ctx
      val clusterOf = #clusterOf ctx
      val xArr = Array.tabulate (n, fn i => Vector.sub (x0, i))
      val yArr = Array.tabulate (n, fn i => Vector.sub (y0, i))
      val () = separateCoincident (n, pinned, minSoft, xArr, yArr)

      val fx = Array.array (n, 0.0)
      val fy = Array.array (n, 0.0)

      (* Node repulsion *)
      val () =
        if #barnesHut co andalso n > 0 then
          let
            val bodies = Vector.tabulate (n, fn i =>
              {id = i, pos = G.pt (Array.sub (xArr, i), Array.sub (yArr, i)), mass = 1.0})
            val qt = Geom2dSpatial.buildQuadtree {quadrupole = false} bodies
            fun rep i =
              if i >= n then ()
              else if Vector.sub (pinned, i) then rep (i + 1)
              else
                let
                  val pi = G.pt (Array.sub (xArr, i), Array.sub (yArr, i))
                  val (rx, ry) = Geom2dSpatial.foldForces
                    {theta = #barnesHutTheta co, softening = minSoft} qt pi
                    (fn (fnNode, (ax, ay)) =>
                      let
                        val dx = #x pi - #x (#pos fnNode)
                        val dy = #y pi - #y (#pos fnNode)
                        val d2 = #distSq fnNode
                      in
                        if dx * dx + dy * dy <= 1.0e~24 then (ax, ay)
                        else
                          let val coef = #mass fnNode * k2 / d2
                          in (ax + dx * coef, ay + dy * coef) end
                      end) (0.0, 0.0)
                in
                  Array.update (fx, i, rx);
                  Array.update (fy, i, ry);
                  rep (i + 1)
                end
          in rep 0 end
        else
          let
            fun repI i =
              if i >= n then ()
              else
                let
                  fun repJ j =
                    if j >= n then ()
                    else
                      let
                        val dx0 = Array.sub (xArr, i) - Array.sub (xArr, j)
                        val dy0 = Array.sub (yArr, i) - Array.sub (yArr, j)
                        val d2 = dx0 * dx0 + dy0 * dy0
                        val (dx, dy, d2Eff) =
                          if d2 >= minSoft * minSoft then (dx0, dy0, d2)
                          else
                            let val (ux, uy) = pairUnitDir (i, j)
                            in (minSoft * ux, minSoft * uy, minSoft * minSoft) end
                        val coef = k2 / d2Eff
                      in
                        Array.update (fx, i, Array.sub (fx, i) + dx * coef);
                        Array.update (fy, i, Array.sub (fy, i) + dy * coef);
                        Array.update (fx, j, Array.sub (fx, j) - dx * coef);
                        Array.update (fy, j, Array.sub (fy, j) - dy * coef);
                        repJ (j + 1)
                      end
                in repJ (i + 1); repI (i + 1) end
          in repI 0 end

      (* Cluster-scaled edge attraction *)
      val () = Vector.app (fn {u, v, weight} =>
        let
          val cu = Vector.sub (clusterOf, u)
          val cv = Vector.sub (clusterOf, v)
          val kEdge =
            if cu = cv then k * #intraClusterScale co
            else k * #interClusterScale co
          val dx = Array.sub (xArr, u) - Array.sub (xArr, v)
          val dy = Array.sub (yArr, u) - Array.sub (yArr, v)
          val d = Math.sqrt (dx * dx + dy * dy)
        in
          if d > 1.0e~12 then
            let val fa = weight * d / kEdge
            in
              Array.update (fx, u, Array.sub (fx, u) - dx * fa);
              Array.update (fy, u, Array.sub (fy, u) - dy * fa);
              Array.update (fx, v, Array.sub (fx, v) + dx * fa);
              Array.update (fy, v, Array.sub (fy, v) + dy * fa)
            end
          else ()
        end) (#simpleEdges ctx)

      (* Virtual cluster spring gravity + disjoint cluster box separation *)
      val () =
        if cc > 1 then
          let
            val cxSum = Array.array (cc, 0.0)
            val cySum = Array.array (cc, 0.0)
            val cCnt = Array.array (cc, 0)
            val cMinX = Array.array (cc, Real.posInf)
            val cMaxX = Array.array (cc, Real.negInf)
            val cMinY = Array.array (cc, Real.posInf)
            val cMaxY = Array.array (cc, Real.negInf)
            val pad = #clusterPaddingPt co
            val () =
              let
                fun scan i =
                  if i >= n then ()
                  else
                    let
                      val c = Vector.sub (clusterOf, i)
                      val px = Array.sub (xArr, i)
                      val py = Array.sub (yArr, i)
                      val sz = Vector.sub (#nodeSizes ctx, i)
                      val hw = 0.5 * #width sz + pad
                      val hh = 0.5 * #height sz + pad
                    in
                      if c >= 0 andalso c < cc then
                        (Array.update (cxSum, c, Array.sub (cxSum, c) + px);
                         Array.update (cySum, c, Array.sub (cySum, c) + py);
                         Array.update (cCnt, c, Array.sub (cCnt, c) + 1);
                         Array.update (cMinX, c, Real.min (Array.sub (cMinX, c), px - hw));
                         Array.update (cMaxX, c, Real.max (Array.sub (cMaxX, c), px + hw));
                         Array.update (cMinY, c, Real.min (Array.sub (cMinY, c), py - hh));
                         Array.update (cMaxY, c, Real.max (Array.sub (cMaxY, c), py + hh)))
                      else ();
                      scan (i + 1)
                    end
              in scan 0 end

            val cGravity = #clusterGravity co
            val cRep = #clusterRepulsion co
            val cForceX = Array.array (cc, 0.0)
            val cForceY = Array.array (cc, 0.0)

            fun disjointClusters (c1, c2) =
              case #hierarchy (#opts ctx) of
                NONE => true
              | SOME h =>
                  let val l = GraphHierarchy.lca (h, c1, c2)
                  in l <> c1 andalso l <> c2 end

            val activeRev = ref ([] : int list)
            val () =
              let
                fun collectA c =
                  if c >= cc then ()
                  else
                    (if Array.sub (cCnt, c) > 0 then activeRev := c :: !activeRev else ();
                     collectA (c + 1))
              in collectA 0 end
            val activeVec = Vector.fromList (List.rev (!activeRev))
            val activeCount = Vector.length activeVec

            val () =
              if activeCount <= 128 then
                let
                  fun clusA a =
                    if a >= cc then ()
                    else if Array.sub (cCnt, a) = 0 then clusA (a + 1)
                    else
                      let
                        val ax = Array.sub (cxSum, a) / Real.fromInt (Array.sub (cCnt, a))
                        val ay = Array.sub (cySum, a) / Real.fromInt (Array.sub (cCnt, a))
                        fun clusB b =
                          if b >= cc then ()
                          else if Array.sub (cCnt, b) = 0 orelse not (disjointClusters (a, b)) then clusB (b + 1)
                          else
                            let
                              val bx = Array.sub (cxSum, b) / Real.fromInt (Array.sub (cCnt, b))
                              val by = Array.sub (cySum, b) / Real.fromInt (Array.sub (cCnt, b))
                              val ox = Real.min (Array.sub (cMaxX, a), Array.sub (cMaxX, b))
                                     - Real.max (Array.sub (cMinX, a), Array.sub (cMinX, b))
                              val oy = Real.min (Array.sub (cMaxY, a), Array.sub (cMaxY, b))
                                     - Real.max (Array.sub (cMinY, a), Array.sub (cMinY, b))
                              val dx0 = ax - bx
                              val dy0 = ay - by
                              val d = Math.sqrt (dx0 * dx0 + dy0 * dy0)
                              val (ux, uy) = if d > minSoft then (dx0 / d, dy0 / d) else pairUnitDir (a, b)
                              val mag =
                                if ox > 0.0 andalso oy > 0.0 then
                                  cRep * (Real.min (ox, oy) + k)
                                else
                                  cRep * k2 / Real.max (minSoft * minSoft, d * d)
                            in
                              Array.update (cForceX, a, Array.sub (cForceX, a) + ux * mag);
                              Array.update (cForceY, a, Array.sub (cForceY, a) + uy * mag);
                              Array.update (cForceX, b, Array.sub (cForceX, b) - ux * mag);
                              Array.update (cForceY, b, Array.sub (cForceY, b) - uy * mag);
                              clusB (b + 1)
                            end
                      in
                        clusB (a + 1);
                        clusA (a + 1)
                      end
                in clusA 0 end
              else
                (* For large cluster counts (> 128), avoid O(C^2) via Barnes-Hut centroid repulsion
                   plus X-sorted box overlap sweep. *)
                let
                  val cPosX = Array.array (cc, 0.0)
                  val cPosY = Array.array (cc, 0.0)
                  val () = Vector.app (fn c =>
                    let val cnt = Real.fromInt (Array.sub (cCnt, c))
                    in
                      Array.update (cPosX, c, Array.sub (cxSum, c) / cnt);
                      Array.update (cPosY, c, Array.sub (cySum, c) / cnt)
                    end) activeVec
                  val cBodies = Vector.tabulate (activeCount, fn idx =>
                    let val c = Vector.sub (activeVec, idx)
                    in {id = c, pos = G.pt (Array.sub (cPosX, c), Array.sub (cPosY, c)), mass = 1.0} end)
                  val cQt = Geom2dSpatial.buildQuadtree {quadrupole = false} cBodies
                  val cTheta = Real.max (0.5, #barnesHutTheta co)
                  val () = Vector.app (fn a =>
                    let
                      val pa = G.pt (Array.sub (cPosX, a), Array.sub (cPosY, a))
                      val (rx, ry) = Geom2dSpatial.foldForces
                        {theta = cTheta, softening = minSoft} cQt pa
                        (fn (fnNode, (accX, accY)) =>
                          let
                            val dx = #x pa - #x (#pos fnNode)
                            val dy = #y pa - #y (#pos fnNode)
                            val d2 = #distSq fnNode
                          in
                            if dx * dx + dy * dy <= 1.0e~24 then (accX, accY)
                            else
                              let
                                val d = Math.sqrt d2
                                val coef = cRep * k2 * #mass fnNode / (d2 * d)
                              in (accX + dx * coef, accY + dy * coef) end
                          end) (0.0, 0.0)
                    in
                      Array.update (cForceX, a, Array.sub (cForceX, a) + rx);
                      Array.update (cForceY, a, Array.sub (cForceY, a) + ry)
                    end) activeVec
                  val boxOrd = Array.tabulate (activeCount, fn i => Vector.sub (activeVec, i))
                  val () = ArraySort.sort (fn (a, b) =>
                    case Real.compare (Array.sub (cMinX, a), Array.sub (cMinX, b)) of
                      EQUAL => Int.compare (a, b)
                    | ord => ord) boxOrd
                  fun sweepA idx =
                    if idx >= activeCount then ()
                    else
                      let
                        val a = Array.sub (boxOrd, idx)
                        val aMaxX = Array.sub (cMaxX, a)
                        val ax = Array.sub (cPosX, a)
                        val ay = Array.sub (cPosY, a)
                        fun sweepB jdx =
                          if jdx >= activeCount then ()
                          else
                            let val b = Array.sub (boxOrd, jdx)
                            in
                              if Array.sub (cMinX, b) >= aMaxX then ()
                              else
                                (if disjointClusters (a, b) then
                                   let
                                     val ox = Real.min (aMaxX, Array.sub (cMaxX, b))
                                            - Real.max (Array.sub (cMinX, a), Array.sub (cMinX, b))
                                     val oy = Real.min (Array.sub (cMaxY, a), Array.sub (cMaxY, b))
                                            - Real.max (Array.sub (cMinY, a), Array.sub (cMinY, b))
                                   in
                                     if ox > 0.0 andalso oy > 0.0 then
                                       let
                                         val dx0 = ax - Array.sub (cPosX, b)
                                         val dy0 = ay - Array.sub (cPosY, b)
                                         val d = Math.sqrt (dx0 * dx0 + dy0 * dy0)
                                         val (ux, uy) = if d > minSoft then (dx0 / d, dy0 / d) else pairUnitDir (a, b)
                                         val mag = cRep * (Real.min (ox, oy) + k)
                                       in
                                         Array.update (cForceX, a, Array.sub (cForceX, a) + ux * mag);
                                         Array.update (cForceY, a, Array.sub (cForceY, a) + uy * mag);
                                         Array.update (cForceX, b, Array.sub (cForceX, b) - ux * mag);
                                         Array.update (cForceY, b, Array.sub (cForceY, b) - uy * mag)
                                       end
                                     else ()
                                   end
                                 else ();
                                 sweepB (jdx + 1))
                            end
                      in
                        sweepB (idx + 1);
                        sweepA (idx + 1)
                      end
                in sweepA 0 end

            val () =
              let
                fun addClus i =
                  if i >= n then ()
                  else
                    let
                      val c = Vector.sub (clusterOf, i)
                      val cnt = if c >= 0 andalso c < cc then Array.sub (cCnt, c) else 0
                    in
                      if cnt > 0 then
                        let
                          val cx = Array.sub (cxSum, c) / Real.fromInt cnt
                          val cy = Array.sub (cySum, c) / Real.fromInt cnt
                          val gx = cGravity * (cx - Array.sub (xArr, i))
                          val gy = cGravity * (cy - Array.sub (yArr, i))
                        in
                          Array.update (fx, i, Array.sub (fx, i) + gx + Array.sub (cForceX, c));
                          Array.update (fy, i, Array.sub (fy, i) + gy + Array.sub (cForceY, c))
                        end
                      else ();
                      addClus (i + 1)
                    end
              in addClus 0 end
          in () end
        else ()

      val () =
        let
          fun apply i =
            if i >= n then ()
            else
              (if not (Vector.sub (pinned, i)) then
                 let val (dx, dy) = clampDisp (Array.sub (fx, i), Array.sub (fy, i), temp)
                 in
                   Array.update (xArr, i, Array.sub (xArr, i) + dx);
                   Array.update (yArr, i, Array.sub (yArr, i) + dy)
                 end
               else ();
               apply (i + 1))
        in apply 0 end

      val x1 = Array.vector xArr
      val y1 = Array.vector yArr
      val maxDisp = maxVecDiff (n, pinned, x0, y0, xArr, yArr)
      val temp' = temp * 0.95
      val iter' = iter + 1
      val conv =
        temp' < 1.0e~5 orelse maxDisp <= #tol (#opts ctx) * k orelse iter' >= #maxIterations (#opts ctx)
    in
      State {
        ctx = ctx,
        x = x1,
        y = y1,
        iter = iter',
        curEnergy = computeSparseEdgeEnergy (ctx, k, x1, y1),
        isConverged = conv,
        eng = StClusterOrganic {temp = temp'}
      }
    end

  (* ---- Public steppable & monolithic API ---- *)

  fun init (opts : options) (g : ('n, 'e) Graph.t) : state =
    let
      val (ctx, x, y) = buildContext (opts, g)
      val (eng, e0) =
        case #algorithm opts of
          KamadaKawai => initKamadaKawai (ctx, x, y)
        | StressMajorization => initStressMaj (ctx, x, y)
        | PivotMds => initPivotMds (ctx, x, y)
        | IpsepCola => initIpsepCola (ctx, x, y)
        | SpectralHall => (StSpectral {solved = false}, computeLaplacianEnergy (ctx, x, y))
        | FruchtermanReingold => initFr (ctx, x, y)
        | YifanHuSfdp => initMultilevel (ctx, false, x, y)
        | Fmmm => initMultilevel (ctx, true, x, y)
        | ForceAtlas2 => initForceAtlas2 (ctx, x, y)
        | OpenOrd => initOpenOrd (ctx, x, y)
        | ClusterOrganic => initClusterOrganic (ctx, x, y)
      val conv0 = #maxIterations opts <= 0 orelse #n ctx = 0
    in
      State {
        ctx = ctx,
        x = x,
        y = y,
        iter = 0,
        curEnergy = e0,
        isConverged = conv0,
        eng = eng
      }
    end

  fun step (st as State {ctx, x, y, iter, isConverged, eng, ...}) : state =
    if isConverged orelse iter >= #maxIterations (#opts ctx) then
      if isConverged then st
      else State {ctx = ctx, x = x, y = y, iter = iter,
                  curEnergy = case st of State r => #curEnergy r,
                  isConverged = true, eng = eng}
    else
      case eng of
        StKamadaKawai {distMat, stiffMat, targetMat, edgeLen} =>
          stepKamadaKawai (ctx, x, y, iter, stiffMat, targetMat, distMat, edgeLen)
      | StStressMaj {distMat, weightMat, targetMat, lwMat, freeIndices, origToFree} =>
          stepStressMaj (ctx, x, y, iter, distMat, weightMat, targetMat, lwMat, freeIndices, origToFree)
      | StPivotMds {pivots, pivDist, cMat, projected, refineLeft, localPairs, lwLocal, freeIndices, origToFree} =>
          stepPivotMds (ctx, x, y, iter, pivots, pivDist, cMat, projected, refineLeft,
                        localPairs, lwLocal, freeIndices, origToFree)
      | StCola {distMat, weightMat, targetMat, diagWeight, prepared} =>
          stepIpsepCola (ctx, x, y, iter, distMat, weightMat, targetMat, diagWeight, prepared)
      | StSpectral _ =>
          stepSpectralHall (ctx, x, y, iter)
      | StFr {temp} =>
          stepFr (ctx, x, y, iter, temp)
      | StMultilevel {isFmmm, levels, curLevel, curX, curY, levelIter, stepSize, progress, prevEnergy} =>
          stepMultilevel (ctx, x, y, iter, isFmmm, levels, curLevel, curX, curY,
                          levelIter, stepSize, progress, prevEnergy)
      | StForceAtlas2 {degrees, prevFx, prevFy, globalSpeed} =>
          stepForceAtlas2 (ctx, x, y, iter, degrees, prevFx, prevFy, globalSpeed)
      | StOpenOrd {stage, edgeCuts, rng, liquidEnd, expEnd, coolEnd, crunchEnd, simmerEnd} =>
          stepOpenOrd (ctx, x, y, iter, stage, edgeCuts, rng,
                       liquidEnd, expEnd, coolEnd, crunchEnd, simmerEnd)
      | StClusterOrganic {temp} =>
          stepClusterOrganic (ctx, x, y, iter, temp)

  fun stepN (st : state, k : int) : state =
    if k < 0 then failArg "stepN: negative step count"
    else
      let
        fun loop (s, rem) =
          if rem <= 0 orelse (case s of State r => #isConverged r) then s
          else loop (step s, rem - 1)
      in
        loop (st, k)
      end

  fun energy (State {curEnergy, ...}) : real = curEnergy
  fun converged (State {isConverged, ...}) : bool = isConverged
  fun iteration (State {iter, ...}) : int = iter

  fun positions (State {ctx, x, y, ...}) : (Graph.node_id * G.point) vector =
    Vector.tabulate (#n ctx, fn i =>
      (Vector.sub (#nodeIds ctx, i), G.pt (Vector.sub (x, i), Vector.sub (y, i))))

  fun snapshot (State {ctx, x, y, ...}) : GraphGeom.layout =
    buildLayout (ctx, x, y)

  fun resultOfState (st as State {iter, curEnergy, isConverged, eng, ...}) : result =
    let
      val ooStage =
        case eng of
          StOpenOrd {stage, ...} => SOME stage
        | _ => NONE
    in
      {
        layout = snapshot st,
        iterations = iter,
        energy = curEnergy,
        converged = isConverged,
        openOrdStage = ooStage
      }
    end

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val st0 = init opts g
      val stF = stepN (st0, #maxIterations opts)
    in
      resultOfState stF
    end

  fun layout (opts : options) (g : ('n, 'e) Graph.t) : GraphGeom.layout =
    #layout (layoutWithResult opts g)
end
