(* Circular graph layout engine: Baur-Brandes and circular-sifting crossing
   minimization for single cycles, plus circo-style biconnected block-cut
   ring placement.

   Implements: GRAPH_CIRCULAR *)
structure GraphCircular :> GRAPH_CIRCULAR =
struct
  structure G = Geom2d

  datatype circular_mode =
      SingleCycle
    | BiconnectedCirco
    | Auto

  datatype order_method =
      OrderBaurBrandesSifting
    | OrderBaurBrandes
    | OrderSifting
    | OrderRcm
    | OrderDegree
    | OrderBfs
    | OrderInput

  datatype edge_routing =
      RouteStraight
    | RouteCurvedArc
    | RouteRadialBundle

  type options = {
    mode : circular_mode,
    orderMethod : order_method,
    edgeRouting : edge_routing,
    root : Graph.node_id option,
    nodeSepPt : real,
    blockSepPt : real,
    componentGapPt : real,
    minRadiusPt : real,
    startAngleDeg : real,
    clockwise : bool,
    siftRounds : int,
    defaultNodeSize : G.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> G.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    rings : Graph.node_id list list,
    blockCount : int,
    componentCount : int,
    crossings : int
  }

  val defaultOptions : options = {
    mode = Auto,
    orderMethod = OrderBaurBrandesSifting,
    edgeRouting = RouteStraight,
    root = NONE,
    nodeSepPt = 16.0,
    blockSepPt = 32.0,
    componentGapPt = 36.0,
    minRadiusPt = 40.0,
    startAngleDeg = ~90.0,
    clockwise = true,
    siftRounds = 4,
    defaultNodeSize = {width = 28.0, height = 22.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 28.0, height = 22.0},
    nodeShape = fn _ => GraphShape.Circle,
    limits = GraphVizLimits.defaultLimits
  }

  val defaultSingleCycleOptions : options = {
    mode = SingleCycle,
    orderMethod = OrderBaurBrandesSifting,
    edgeRouting = RouteStraight,
    root = NONE,
    nodeSepPt = 16.0,
    blockSepPt = 32.0,
    componentGapPt = 36.0,
    minRadiusPt = 40.0,
    startAngleDeg = ~90.0,
    clockwise = true,
    siftRounds = 4,
    defaultNodeSize = {width = 28.0, height = 22.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 28.0, height = 22.0},
    nodeShape = fn _ => GraphShape.Circle,
    limits = GraphVizLimits.defaultLimits
  }

  val defaultCircoOptions : options = {
    mode = BiconnectedCirco,
    orderMethod = OrderBaurBrandesSifting,
    edgeRouting = RouteStraight,
    root = NONE,
    nodeSepPt = 16.0,
    blockSepPt = 36.0,
    componentGapPt = 36.0,
    minRadiusPt = 40.0,
    startAngleDeg = ~90.0,
    clockwise = true,
    siftRounds = 4,
    defaultNodeSize = {width = 28.0, height = 22.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 28.0, height = 22.0},
    nodeShape = fn _ => GraphShape.Circle,
    limits = GraphVizLimits.defaultLimits
  }

  (* ---- Validation and sizing helpers ---- *)

  fun checkNonNeg (nm : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphCircular: invalid " ^ nm)
    else ()

  fun validateOptions (opts : options) : unit =
    (checkNonNeg ("nodeSepPt", #nodeSepPt opts);
     checkNonNeg ("blockSepPt", #blockSepPt opts);
     checkNonNeg ("componentGapPt", #componentGapPt opts);
     checkNonNeg ("minRadiusPt", #minRadiusPt opts);
     if not (Real.isFinite (#startAngleDeg opts)) then
       GraphError.fail (GraphError.InvalidArgument, "GraphCircular: non-finite startAngleDeg")
     else ();
     if #siftRounds opts < 0 then
       GraphError.fail (GraphError.InvalidArgument, "GraphCircular: negative siftRounds")
     else ();
     if not (Real.isFinite (#width (#defaultNodeSize opts)))
        orelse #width (#defaultNodeSize opts) <= 0.0
        orelse not (Real.isFinite (#height (#defaultNodeSize opts)))
        orelse #height (#defaultNodeSize opts) <= 0.0
     then GraphError.fail (GraphError.InvalidArgument, "GraphCircular: invalid defaultNodeSize")
     else ())

  fun sanitizeNodeSize (opts : options, nid : Graph.node_id) : G.size =
    let
      val s = #nodeSize opts nid
      val dw = #width (#defaultNodeSize opts)
      val dh = #height (#defaultNodeSize opts)
      val w = if Real.isFinite (#width s) andalso #width s > 0.0 then #width s else dw
      val h = if Real.isFinite (#height s) andalso #height s > 0.0 then #height s else dh
    in
      {width = w, height = h}
    end

  fun nodeDiam (s : G.size) : real =
    Math.sqrt (#width s * #width s + #height s * #height s)

  (* ---- Exact circular chord crossing count ---- *)

  fun circularCrossings (order : Graph.node_id list, edges : (Graph.node_id * Graph.node_id) list) : int =
    let
      val posMap =
        let
          fun build ([], _, mp) = mp
            | build (u :: rest, i, mp) = build (rest, i + 1, IntMap.insert (mp, u, i))
        in
          build (order, 0, IntMap.empty)
        end
      fun normEdge (u, v) =
        case (IntMap.find (posMap, u), IntMap.find (posMap, v)) of
          (SOME pu, SOME pv) =>
            if pu = pv then NONE
            else if pu < pv then SOME (pu, pv)
            else SOME (pv, pu)
        | _ => NONE
      val chords = List.mapPartial normEdge edges
      val sorted = ListSort.sort (fn ((a1, b1), (a2, b2)) =>
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | ord => ord) chords
      val chordVec = Vector.fromList sorted
      val m = Vector.length chordVec
      fun countPairs (i, j, acc) =
        if i >= m then acc
        else if j >= m then countPairs (i + 1, i + 2, acc)
        else
          let
            val (a1, b1) = Vector.sub (chordVec, i)
            val (a2, b2) = Vector.sub (chordVec, j)
          in
            if a2 >= b1 then countPairs (i + 1, i + 2, acc)
            else if a2 > a1 andalso b2 > b1 then countPairs (i, j + 1, acc + 1)
            else countPairs (i, j + 1, acc)
          end
    in
      countPairs (0, 1, 0)
    end

  (* ---- Crossing minimization algorithms on a local k-vertex graph ---- *)

  fun buildSimpleLocalAdj (k : int, edges : (int * int) list) : int list array =
    let
      val raw = Array.array (k, ([] : int list))
      val () = List.app (fn (u, v) =>
        if u <> v andalso u >= 0 andalso u < k andalso v >= 0 andalso v < k then
          (Array.update (raw, u, v :: Array.sub (raw, u));
           Array.update (raw, v, u :: Array.sub (raw, v)))
        else ()) edges
    in
      Array.tabulate (k, fn u => ListSort.sortUnique Int.compare (Array.sub (raw, u)))
    end

  fun bfsOrderLocal (k : int, adj : int list array, start : int) : int list =
    let
      val vis = Array.array (k, false)
      val q = Array.array (k, 0)
      val res = Array.array (k, 0)
      val outIdx = ref 0
      fun bfsFrom s =
        let
          val hdI = ref 0
          val tlI = ref 1
          val () = Array.update (vis, s, true)
          val () = Array.update (q, 0, s)
          fun loop () =
            if !hdI >= !tlI then ()
            else
              let
                val u = Array.sub (q, !hdI)
                val () = hdI := !hdI + 1
                val () = Array.update (res, !outIdx, u)
                val () = outIdx := !outIdx + 1
                val () = List.app (fn v =>
                  if not (Array.sub (vis, v)) then
                    (Array.update (vis, v, true);
                     Array.update (q, !tlI, v);
                     tlI := !tlI + 1)
                  else ()) (Array.sub (adj, u))
              in
                loop ()
              end
        in
          loop ()
        end
      val () = bfsFrom start
      fun rest s =
        if s >= k then ()
        else (if not (Array.sub (vis, s)) then bfsFrom s else (); rest (s + 1))
      val () = rest 0
    in
      List.tabulate (k, fn i => Array.sub (res, i))
    end

  (* Baur-Brandes greedy circular placement on local indices 0 .. k-1 *)
  fun baurBrandesLocal (k : int, adj : int list array, seed : int) : int list =
    if k <= 2 then List.tabulate (k, fn i => i)
    else
      let
        val placed = Array.array (k, false)
        val pos = Array.array (k, 0)
        val placedNbrs = Array.array (k, 0)
        val unplacedNbrs = Array.tabulate (k, fn u => List.length (Array.sub (adj, u)))
        (* Deque inside array of size 2*k *)
        val deq = Array.array (2 * k, 0)
        val leftIdx = ref k
        val rightIdx = ref k

        fun placeVertex (u : int, atLeft : bool) =
          let
            val p =
              if atLeft then
                let val l = !leftIdx - 1
                in leftIdx := l; Array.update (deq, l, u); l end
              else
                let val r = !rightIdx
                in rightIdx := r + 1; Array.update (deq, r, u); r end
          in
            Array.update (placed, u, true);
            Array.update (pos, u, p);
            List.app (fn v =>
              if not (Array.sub (placed, v)) then
                (Array.update (placedNbrs, v, Array.sub (placedNbrs, v) + 1);
                 Array.update (unplacedNbrs, v, Array.sub (unplacedNbrs, v) - 1))
              else
                Array.update (unplacedNbrs, v, Array.sub (unplacedNbrs, v) - 1))
              (Array.sub (adj, u))
          end

        (* Pick highest-degree seed unless explicit seed has neighbors or was given *)
        val seedU =
          if seed >= 0 andalso seed < k then seed
          else
            let
              fun best (i, bU, bDeg) =
                if i >= k then bU
                else
                  let val d = Array.sub (unplacedNbrs, i)
                  in if d > bDeg then best (i + 1, i, d) else best (i + 1, bU, bDeg) end
            in
              best (0, 0, ~1)
            end

        val () = placeVertex (seedU, false)

        fun pickNext () : int option =
          let
            fun scan (i, bestU, bestPN, bestUN) =
              if i >= k then bestU
              else if Array.sub (placed, i) then scan (i + 1, bestU, bestPN, bestUN)
              else
                let
                  val pn = Array.sub (placedNbrs, i)
                  val un = Array.sub (unplacedNbrs, i)
                  val better =
                    case bestU of
                      NONE => true
                    | SOME _ =>
                        pn > bestPN orelse (pn = bestPN andalso un < bestUN)
                in
                  if better then scan (i + 1, SOME i, pn, un)
                  else scan (i + 1, bestU, bestPN, bestUN)
                end
          in
            scan (0, NONE, ~1, 0)
          end

        fun chooseLeft (u : int) : bool =
          let
            val l = !leftIdx
            val r = !rightIdx
            val len = r - l
          in
            if len <= 1 then false
            else
              let
                (* Prefix sum of open degrees across placed positions l .. r-1 *)
                val prefOpen = Array.array (len + 1, 0)
                fun buildPref idx =
                  if idx >= len then ()
                  else
                    let val w = Array.sub (deq, l + idx)
                        val od = Int.max (0, Array.sub (unplacedNbrs, w))
                    in Array.update (prefOpen, idx + 1, Array.sub (prefOpen, idx) + od);
                       buildPref (idx + 1)
                    end
                val () = buildPref 0
                val totOpen = Array.sub (prefOpen, len)
                fun sumCross (nbr :: rest, cLeft, cRight) =
                      if not (Array.sub (placed, nbr)) then sumCross (rest, cLeft, cRight)
                      else
                        let
                          val relP = Array.sub (pos, nbr) - l
                          val leftOpen = Array.sub (prefOpen, relP)
                          val openAtNbr = Int.max (0, Array.sub (unplacedNbrs, nbr))
                          val rightOpen = totOpen - Array.sub (prefOpen, relP + 1)
                          val _ = openAtNbr
                        in
                          sumCross (rest, cLeft + leftOpen, cRight + rightOpen)
                        end
                  | sumCross ([], cLeft, cRight) = (cLeft, cRight)
                val (cL, cR) = sumCross (Array.sub (adj, u), 0, 0)
              in
                cL < cR
              end
          end

        fun step () =
          case pickNext () of
            NONE => ()
          | SOME u =>
              let val atLeft = chooseLeft u
              in placeVertex (u, atLeft); step () end
        val () = step ()
      in
        List.tabulate (!rightIdx - !leftIdx, fn i => Array.sub (deq, !leftIdx + i))
      end

  (* Circular adjacent sifting on local indices 0 .. k-1 *)
  fun siftCircularLocal (k : int, adj : int list array, initOrder : int list, rounds : int) : int list =
    if k <= 3 orelse rounds <= 0 then initOrder
    else
      let
        val orderArr = Array.fromList initOrder
        val posArr = Array.array (k, 0)
        val () = Array.appi (fn (idx, u) => Array.update (posArr, u, idx)) orderArr
        val rankArr = Array.array (k, 0)

        (* Count crossings delta when swapping adjacent u (before w) to (w before u)
           where rankArr assigns 0..k-3 clockwise after w. *)
        fun countInversions (xs : int list, ys : int list) : int * int =
          (* xs and ys are sorted ascending. Count (x > y) and (x < y). *)
          let
            val nX = List.length xs
            val nY = List.length ys
            fun go ([], _, gt, lt) = (gt, lt)
              | go (_, [], gt, lt) = (gt, lt)
              | go (xs' as (x :: xr), ys' as (y :: yr), gt, lt) =
                  let
                    val remX = List.length xs'
                    val remY = List.length ys'
                  in
                    if x < y then go (xr, ys', gt, lt + remY)
                    else if x > y then go (xs', yr, gt + remX, lt)
                    else
                      (* Equal rank: common neighbor (u, z) and (w, z) never cross *)
                      go (xr, yr, gt, lt)
                  end
            val _ = (nX, nY)
          in
            go (xs, ys, 0, 0)
          end

        fun siftVertex u =
          let
            val p0 = Array.sub (posArr, u)
            (* Linearize remaining k-1 vertices clockwise starting after p0 *)
            val rest = Array.tabulate (k - 1, fn i => Array.sub (orderArr, (p0 + 1 + i) mod k))
            val () = Array.appi (fn (idx, v) => Array.update (rankArr, v, idx)) rest
            val uNbrs = List.filter (fn x => x <> u) (Array.sub (adj, u))

            (* Sweep u across all k-1 gaps step = 0 .. k-2 *)
            fun sweep (step, curDelta, bestStep, bestDelta) =
              if step >= k - 1 then (bestStep, bestDelta)
              else
                let
                  val w = Array.sub (rest, step)
                  val rx = ListSort.sort Int.compare
                    (List.map (fn x => (Array.sub (rankArr, x) - step - 1 + (k - 1)) mod (k - 1))
                      (List.filter (fn x => x <> w) uNbrs))
                  val ry = ListSort.sort Int.compare
                    (List.map (fn y => (Array.sub (rankArr, y) - step - 1 + (k - 1)) mod (k - 1))
                      (List.filter (fn y => y <> u) (Array.sub (adj, w))))
                  val (gt, lt) = countInversions (rx, ry)
                  val nextDelta = curDelta + (gt - lt)
                  val (bs, bd) =
                    if nextDelta < bestDelta then (step + 1, nextDelta)
                    else (bestStep, bestDelta)
                in
                  sweep (step + 1, nextDelta, bs, bd)
                end
            val (bestStep, bestDelta) = sweep (0, 0, 0, 0)
          in
            if bestStep > 0 andalso bestDelta < 0 then
              let
                fun rebuild i =
                  if i < bestStep then
                    (Array.update (orderArr, (p0 + i) mod k, Array.sub (rest, i));
                     Array.update (posArr, Array.sub (rest, i), (p0 + i) mod k);
                     rebuild (i + 1))
                  else
                    (Array.update (orderArr, (p0 + bestStep) mod k, u);
                     Array.update (posArr, u, (p0 + bestStep) mod k))
              in
                rebuild 0; true
              end
            else false
          end

        val vertsByDeg = ListSort.sort (fn (a, b) =>
          Int.compare (List.length (Array.sub (adj, b)), List.length (Array.sub (adj, a))))
          (List.tabulate (k, fn i => i))

        fun roundLoop r =
          if r >= rounds then ()
          else
            let
              val changed = List.foldl (fn (u, ch) =>
                if siftVertex u then true else ch) false vertsByDeg
            in
              if changed then roundLoop (r + 1) else ()
            end
        val () = roundLoop 0
      in
        Array.foldr (op ::) [] orderArr
      end

  fun orderLocalVertices (method : order_method, siftRounds : int, k : int,
                          edges : (int * int) list, seed : int) : int list =
    if k <= 1 then List.tabulate (k, fn i => i)
    else
      let
        val adj = buildSimpleLocalAdj (k, edges)
      in
        case method of
          OrderInput => List.tabulate (k, fn i => i)
        | OrderDegree =>
            ListSort.sort (fn (a, b) =>
              case Int.compare (List.length (Array.sub (adj, b)), List.length (Array.sub (adj, a))) of
                EQUAL => Int.compare (a, b)
              | ord => ord) (List.tabulate (k, fn i => i))
        | OrderBfs => bfsOrderLocal (k, adj, if seed >= 0 andalso seed < k then seed else 0)
        | OrderRcm =>
            let
              val triplets =
                List.foldl (fn ((u, v), acc) =>
                  if u = v then acc
                  else (u, v, 1.0) :: (v, u, 1.0) :: acc) [] edges
              val mat = SparseMat.fromTriplets TensorDtype.f64 {rows = k, cols = k, entries = triplets}
              val ordVec = SparseOrder.rcmOrder mat
            in
              Vector.foldr (op ::) [] ordVec
            end
        | OrderBaurBrandes => baurBrandesLocal (k, adj, seed)
        | OrderSifting =>
            let val init = bfsOrderLocal (k, adj, if seed >= 0 andalso seed < k then seed else 0)
            in siftCircularLocal (k, adj, init, siftRounds) end
        | OrderBaurBrandesSifting =>
            let val init = baurBrandesLocal (k, adj, seed)
            in siftCircularLocal (k, adj, init, siftRounds) end
      end

  (* ---- Ring geometry helpers ---- *)

  fun ringRadiusForNodes (opts : options, sizes : G.size list) : real =
    let
      val k = List.length sizes
    in
      if k <= 1 then 0.0
      else if k = 2 then
        let
          val d0 = nodeDiam (List.nth (sizes, 0))
          val d1 = nodeDiam (List.nth (sizes, 1))
        in
          Real.max (#minRadiusPt opts, 0.5 * (d0 + d1 + #nodeSepPt opts))
        end
      else
        let
          val sep = #nodeSepPt opts
          val sumArc = List.foldl (fn (sz, acc) => acc + nodeDiam sz + sep) 0.0 sizes
          val rMin = sumArc / (2.0 * Math.pi)
          val maxD = List.foldl (fn (sz, mx) => Real.max (mx, nodeDiam sz)) 0.0 sizes
          val rChord = (0.5 * (maxD + sep)) / Math.sin (Math.pi / Real.fromInt k)
        in
          Real.max (#minRadiusPt opts, Real.max (rMin, rChord))
        end
    end

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val () = validateOptions opts
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (#limits opts, n)
      val () = GraphVizLimits.checkEdges (#limits opts, m)
      val () =
        case #root opts of
          SOME r =>
            if Graph.hasNode (g, r) then ()
            else GraphError.fail (GraphError.InvalidNode, "GraphCircular: missing specified root")
        | NONE => ()
    in
      if n = 0 then
        {
          layout = GraphGeom.emptyLayout,
          rings = [],
          blockCount = 0,
          componentCount = 0,
          crossings = 0
        }
      else
        let
          val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap (fn _ => 1.0) g
          val edgeList = Graph.edges g
          val edgeVec = Vector.fromList edgeList
          val nodeSizes = Vector.tabulate (n, fn u => sanitizeNodeSize (opts, Vector.sub (denseToNode, u)))
          val nodeShapes = Vector.tabulate (n, fn u => #nodeShape opts (Vector.sub (denseToNode, u)))

          val uvw = GraphCsr.undirectedView (GraphCsr.fullView csr)
          val wccRes = GraphTraverse.wcc uvw
          val numWcc = #count wccRes
          val bc = GraphTraverse.bcTree uvw
          val hasCuts = not (List.null (#articulationPoints bc))
          val useCirco =
            case #mode opts of
              SingleCycle => false
            | BiconnectedCirco => true
            | Auto => hasCuts andalso Vector.length (#blocks bc) > 1

          val posX = Array.array (n, 0.0)
          val posY = Array.array (n, 0.0)
          val nodeComp = #componentOf wccRes
          val nodeRingCenter = Array.array (n, G.origin)
          val nodeRingId = Array.array (n, ~1)
          val ringsListRef = ref ([] : Graph.node_id list list)

          val startRad = #startAngleDeg opts * Math.pi / 180.0
          val dirSign = if #clockwise opts then 1.0 else ~1.0

          fun placeSingleComponent (compNodes : int list, cid : int) =
            let
              val k = List.length compNodes
              val compVec = Vector.fromList compNodes
              val localMap = Array.array (n, ~1)
              val () = Vector.appi (fn (li, u) => Array.update (localMap, u, li)) compVec
              val localEdges =
                let
                  fun collect (ei, acc) =
                    if ei >= m then acc
                    else
                      let
                        val (su, dv) = GraphCsr.edgeEndpoints (csr, ei)
                        val lu = Array.sub (localMap, su)
                        val lv = Array.sub (localMap, dv)
                      in
                        if lu <> ~1 andalso lv <> ~1 andalso lu <> lv then
                          collect (ei + 1, (lu, lv) :: acc)
                        else collect (ei + 1, acc)
                      end
                in
                  collect (0, [])
                end
              val seedLocal =
                case #root opts of
                  SOME r =>
                    let val rd = nodeToDense r
                    in Array.sub (localMap, rd) end
                | NONE => ~1
              val ordLocal = orderLocalVertices (#orderMethod opts, #siftRounds opts, k, localEdges, seedLocal)
              val ordDense = List.map (fn li => Vector.sub (compVec, li)) ordLocal
              val ordNids = List.map (fn u => Vector.sub (denseToNode, u)) ordDense
              val () = ringsListRef := ordNids :: !ringsListRef
            in
              if k = 1 then
                let val u = List.hd ordDense
                in
                  Array.update (posX, u, 0.0);
                  Array.update (posY, u, 0.0);
                  Array.update (nodeRingCenter, u, G.origin);
                  Array.update (nodeRingId, u, cid)
                end
              else
                let
                  val r = ringRadiusForNodes (opts, List.map (fn u => Vector.sub (nodeSizes, u)) ordDense)
                  val step = dirSign * (2.0 * Math.pi / Real.fromInt k)
                  fun place (i, []) = ()
                    | place (i, u :: rest) =
                        let
                          val ang = startRad + Real.fromInt i * step
                        in
                          Array.update (posX, u, r * Math.cos ang);
                          Array.update (posY, u, r * Math.sin ang);
                          Array.update (nodeRingCenter, u, G.origin);
                          Array.update (nodeRingId, u, cid);
                          place (i + 1, rest)
                        end
                in
                  place (0, ordDense)
                end
            end

          fun runCirco () =
            let
              val tNodes = #treeNodes bc
              val numT = Vector.length tNodes
              val blocks = #blocks bc
              val tAdj = Array.array (numT, ([] : int list))
              val () = List.app (fn (a, b) =>
                (Array.update (tAdj, a, b :: Array.sub (tAdj, a));
                 Array.update (tAdj, b, a :: Array.sub (tAdj, b)))) (#treeEdges bc)

              (* Map each component c to its tree nodes and isolated vertices *)
              val tVisited = Array.array (numT, false)
              val placedNode = Array.array (n, false)
              val ringIdCtr = ref 0

              (* Order and place each block's ring given optional parent cut vertex and outward angle *)
              fun getBlockNodes (bIdx : int) : int list = #nodes (Vector.sub (blocks, bIdx))

              fun orderBlock (bIdx : int, anchorOpt : int option) : int list =
                let
                  val bNodes = getBlockNodes bIdx
                  val k = List.length bNodes
                  val bVec = Vector.fromList bNodes
                  val lMap = Array.array (n, ~1)
                  val () = Vector.appi (fn (li, u) => Array.update (lMap, u, li)) bVec
                  val bEdges =
                    List.mapPartial (fn eid =>
                      let
                        val (su, dv) = GraphCsr.edgeEndpoints (csr, eid)
                        val lu = Array.sub (lMap, su)
                        val lv = Array.sub (lMap, dv)
                      in
                        if lu <> ~1 andalso lv <> ~1 andalso lu <> lv then SOME (lu, lv)
                        else NONE
                      end) (#edges (Vector.sub (blocks, bIdx)))
                  val seedL =
                    case anchorOpt of
                      SOME u => Array.sub (lMap, u)
                    | NONE =>
                        (case #root opts of
                           SOME r => Array.sub (lMap, nodeToDense r)
                         | NONE => ~1)
                  val ordL = orderLocalVertices (#orderMethod opts, #siftRounds opts, k, bEdges, seedL)
                  val ordD = List.map (fn li => Vector.sub (bVec, li)) ordL
                in
                  case anchorOpt of
                    NONE => ordD
                  | SOME anc =>
                      let
                        fun rot ([], acc) = List.rev acc
                          | rot (xs as (x :: xr), acc) =
                              if x = anc then xs @ List.rev acc
                              else rot (xr, x :: acc)
                      in
                        rot (ordD, [])
                      end
                end

              (* Iterative BC-tree traversal per tree component *)
              val tParent = Array.array (numT, ~1)
              val tChildren = Array.array (numT, ([] : int list))
              val tSubRad = Array.array (numT, 0.0)
              val blockOrderArr = Array.array (numT, ([] : int list))
              val blockRadArr = Array.array (numT, 0.0)
              val blockCenterArr = Array.array (numT, G.origin)
              val blockInwardAng = Array.array (numT, 0.0)
              val cutOutwardAng = Array.array (numT, 0.0)

              fun processBcComponent (seedTreeIdx : int) =
                let
                  (* Find largest BlockNode in this BC-tree component (or containing root) *)
                  val compT = DynArray.new (16, 0)
                  val q = DynArray.new (16, 0)
                  val () = Array.update (tVisited, seedTreeIdx, true)
                  val () = DynArray.push (q, seedTreeIdx)
                  val () =
                    let
                      val head = ref 0
                      fun loop () =
                        if !head >= DynArray.length q then ()
                        else
                          let
                            val t = DynArray.sub (q, !head)
                            val () = head := !head + 1
                            val () = DynArray.push (compT, t)
                            val () = List.app (fn nb =>
                              if not (Array.sub (tVisited, nb)) then
                                (Array.update (tVisited, nb, true);
                                 DynArray.push (q, nb))
                              else ()) (Array.sub (tAdj, t))
                          in
                            loop ()
                          end
                    in
                      loop ()
                    end

                  val numCompT = DynArray.length compT
                  val rootT =
                    let
                      val prefNode = Option.map nodeToDense (#root opts)
                      fun pick (i, bestT, bestScore) =
                        if i >= numCompT then bestT
                        else
                          let
                            val t = DynArray.sub (compT, i)
                          in
                            case Vector.sub (tNodes, t) of
                              GraphTraverse.BlockNode bIdx =>
                                let
                                  val bNs = getBlockNodes bIdx
                                  val hasRoot =
                                    case prefNode of
                                      SOME rn => List.exists (fn u => u = rn) bNs
                                    | NONE => false
                                  val score = List.length bNs + (if hasRoot then 1000000 else 0)
                                in
                                  if score > bestScore then pick (i + 1, t, score)
                                  else pick (i + 1, bestT, bestScore)
                                end
                            | GraphTraverse.CutNode _ => pick (i + 1, bestT, bestScore)
                          end
                    in
                      pick (0, seedTreeIdx, ~1)
                    end

                  (* Build BFS tree from rootT *)
                  val bfsT = DynArray.new (numCompT, 0)
                  val treeSeen = Array.array (numT, false)
                  val () = Array.update (treeSeen, rootT, true)
                  val () = DynArray.push (bfsT, rootT)
                  val () =
                    let
                      val head = ref 0
                      fun loop () =
                        if !head >= DynArray.length bfsT then ()
                        else
                          let
                            val t = DynArray.sub (bfsT, !head)
                            val () = head := !head + 1
                            val chs = ref []
                            val () = List.app (fn nb =>
                              if not (Array.sub (treeSeen, nb)) then
                                (Array.update (treeSeen, nb, true);
                                 Array.update (tParent, nb, t);
                                 chs := nb :: !chs;
                                 DynArray.push (bfsT, nb))
                              else ()) (Array.sub (tAdj, t))
                            val () = Array.update (tChildren, t, List.rev (!chs))
                          in
                            loop ()
                          end
                    in
                      loop ()
                    end

                  (* Bottom-up pass over bfsT in reverse to compute block radii & subtree bounding radii *)
                  val () =
                    let
                      fun revPass i =
                        if i < 0 then ()
                        else
                          let
                            val t = DynArray.sub (bfsT, i)
                          in
                            (case Vector.sub (tNodes, t) of
                               GraphTraverse.BlockNode bIdx =>
                                 let
                                   val pT = Array.sub (tParent, t)
                                   val ancOpt =
                                     if pT = ~1 then NONE
                                     else
                                       case Vector.sub (tNodes, pT) of
                                         GraphTraverse.CutNode u => SOME u
                                       | _ => NONE
                                   val ord = orderBlock (bIdx, ancOpt)
                                   val () = Array.update (blockOrderArr, t, ord)
                                   val sizes = List.map (fn u => Vector.sub (nodeSizes, u)) ord
                                   val baseR = ringRadiusForNodes (opts, sizes)
                                   val chCuts = Array.sub (tChildren, t)
                                   val maxChSub = List.foldl (fn (ct, mx) =>
                                     Real.max (mx, Array.sub (tSubRad, ct))) 0.0 chCuts
                                   val sumChDiam = List.foldl (fn (ct, sm) =>
                                     sm + 2.0 * Array.sub (tSubRad, ct) + #blockSepPt opts) 0.0 chCuts
                                   val rFinal =
                                     if List.length chCuts >= 2 then
                                       Real.max (baseR, sumChDiam / (2.0 * Math.pi))
                                     else baseR
                                   val maxND = List.foldl (fn (s, mx) => Real.max (mx, 0.5 * nodeDiam s)) 0.0 sizes
                                 in
                                   Array.update (blockRadArr, t, rFinal);
                                   Array.update (tSubRad, t, rFinal + maxND + maxChSub)
                                 end
                             | GraphTraverse.CutNode u =>
                                 let
                                   val chBlocks = Array.sub (tChildren, t)
                                   val uRad = 0.5 * nodeDiam (Vector.sub (nodeSizes, u))
                                   val totSub = List.foldl (fn (bt, acc) =>
                                     acc + Array.sub (tSubRad, bt) + #blockSepPt opts) 0.0 chBlocks
                                   val maxSub = List.foldl (fn (bt, mx) =>
                                     Real.max (mx, Array.sub (tSubRad, bt))) 0.0 chBlocks
                                   val spanR =
                                     if List.length chBlocks <= 1 then uRad + maxSub + #blockSepPt opts
                                     else uRad + 0.5 * totSub + #blockSepPt opts
                                 in
                                   Array.update (tSubRad, t, spanR)
                                 end);
                            revPass (i - 1)
                          end
                    in
                      revPass (DynArray.length bfsT - 1)
                    end

                  (* Top-down pass over bfsT to assign exact coordinates *)
                  val () =
                    let
                      fun fwdPass i =
                        if i >= DynArray.length bfsT then ()
                        else
                          let
                            val t = DynArray.sub (bfsT, i)
                          in
                            (case Vector.sub (tNodes, t) of
                               GraphTraverse.BlockNode _ =>
                                 let
                                   val pT = Array.sub (tParent, t)
                                   val ord = Array.sub (blockOrderArr, t)
                                   val k = List.length ord
                                   val r = Array.sub (blockRadArr, t)
                                   val ctr = Array.sub (blockCenterArr, t)
                                   val a0 =
                                     if pT = ~1 then startRad
                                     else Array.sub (blockInwardAng, t)
                                   val step = dirSign * (2.0 * Math.pi / Real.fromInt (Int.max (1, k)))
                                   val rid = !ringIdCtr
                                   val () = ringIdCtr := rid + 1
                                   val ordNids = List.map (fn u => Vector.sub (denseToNode, u)) ord
                                   val () = ringsListRef := ordNids :: !ringsListRef

                                   (* Map vertex -> slot angle on this ring *)
                                   val slotAng = ref ([] : (int * real) list)
                                   fun placeRing (idx, []) = ()
                                     | placeRing (idx, u :: rest) =
                                         let
                                           val ang = a0 + Real.fromInt idx * step
                                         in
                                           slotAng := (u, ang) :: !slotAng;
                                           if not (Array.sub (placedNode, u)) then
                                             (Array.update (placedNode, u, true);
                                              Array.update (posX, u, #x ctr + r * Math.cos ang);
                                              Array.update (posY, u, #y ctr + r * Math.sin ang);
                                              Array.update (nodeRingCenter, u, ctr);
                                              Array.update (nodeRingId, u, rid))
                                           else ();
                                           placeRing (idx + 1, rest)
                                         end
                                   val () = placeRing (0, ord)
                                   val chCuts = Array.sub (tChildren, t)
                                 in
                                   List.app (fn ct =>
                                     case Vector.sub (tNodes, ct) of
                                       GraphTraverse.CutNode cu =>
                                         let
                                           val ang =
                                             case List.find (fn (u, _) => u = cu) (!slotAng) of
                                               SOME (_, a) => a
                                             | NONE => a0
                                         in
                                           Array.update (cutOutwardAng, ct, ang)
                                         end
                                     | _ => ()) chCuts
                                 end
                             | GraphTraverse.CutNode cu =>
                                 let
                                   val chBlocks = Array.sub (tChildren, t)
                                   val mCh = List.length chBlocks
                                   val baseAng = Array.sub (cutOutwardAng, t)
                                   val cx = Array.sub (posX, cu)
                                   val cy = Array.sub (posY, cu)
                                   val uRad = 0.5 * nodeDiam (Vector.sub (nodeSizes, cu))
                                   val coneSpan =
                                     if mCh <= 1 then 0.0
                                     else Real.min (0.85 * Math.pi, 0.35 * Math.pi * Real.fromInt (mCh - 1))
                                   fun placeChildBlock (idx, []) = ()
                                     | placeChildBlock (idx, bt :: rest) =
                                         let
                                           val ang =
                                             if mCh = 1 then baseAng
                                             else baseAng - 0.5 * coneSpan + (Real.fromInt idx / Real.fromInt (mCh - 1)) * coneSpan
                                           val rB = Array.sub (blockRadArr, bt)
                                           val bNs = Array.sub (blockOrderArr, bt)
                                           val kB = List.length bNs
                                           val distFromCut =
                                             if kB = 2 then
                                               let
                                                 val other =
                                                   case bNs of
                                                     [a, b] => if a = cu then b else a
                                                   | _ => cu
                                                 val oRad = 0.5 * nodeDiam (Vector.sub (nodeSizes, other))
                                               in
                                                 uRad + oRad + #blockSepPt opts
                                               end
                                             else
                                               let
                                                 val sibBoost =
                                                   if mCh <= 1 then 0.0
                                                   else Real.max (0.0, Array.sub (tSubRad, bt) * 0.4)
                                               in
                                                 rB + uRad + #blockSepPt opts + sibBoost
                                               end
                                           val bCenter =
                                             if kB = 2 then
                                               G.pt (cx + 0.5 * distFromCut * Math.cos ang,
                                                     cy + 0.5 * distFromCut * Math.sin ang)
                                             else
                                               G.pt (cx + distFromCut * Math.cos ang,
                                                     cy + distFromCut * Math.sin ang)
                                         in
                                           Array.update (blockCenterArr, bt, bCenter);
                                           Array.update (blockInwardAng, bt, ang + Math.pi);
                                           if kB = 2 then
                                             Array.update (blockRadArr, bt, 0.5 * distFromCut)
                                           else ();
                                           placeChildBlock (idx + 1, rest)
                                         end
                                 in
                                   placeChildBlock (0, chBlocks)
                                 end);
                            fwdPass (i + 1)
                          end
                    in
                      fwdPass 0
                    end
                in
                  ()
                end

              fun scanT i =
                if i >= numT then ()
                else (if not (Array.sub (tVisited, i)) then processBcComponent i else (); scanT (i + 1))
              val () = scanT 0

              (* Also place any isolated vertices with 0 edges *)
              fun placeIsolated u =
                if u >= n then ()
                else
                  (if not (Array.sub (placedNode, u)) then
                     (Array.update (placedNode, u, true);
                      Array.update (posX, u, 0.0);
                      Array.update (posY, u, 0.0);
                      Array.update (nodeRingCenter, u, G.origin);
                      Array.update (nodeRingId, u, !ringIdCtr);
                      ringIdCtr := !ringIdCtr + 1;
                      ringsListRef := [Vector.sub (denseToNode, u)] :: !ringsListRef)
                   else ();
                   placeIsolated (u + 1))
              val () = placeIsolated 0
            in
              ()
            end

          val () =
            if useCirco then runCirco ()
            else
              let
                val comps = #components wccRes
                fun doComp cid =
                  if cid >= numWcc then ()
                  else
                    (placeSingleComponent (Vector.sub (comps, cid), cid);
                     doComp (cid + 1))
              in
                doComp 0
              end

          (* Pack disconnected WCCs horizontally with componentGapPt *)
          val () =
            if numWcc > 1 then
              let
                val gap = #componentGapPt opts
                val comps = #components wccRes
                fun packComp (cid, nextX) =
                  if cid >= numWcc then ()
                  else
                    let
                      val ns = Vector.sub (comps, cid)
                      fun findBounds ([], mnX, mnY, mxX, mxY) = (mnX, mnY, mxX, mxY)
                        | findBounds (u :: rest, mnX, mnY, mxX, mxY) =
                            let
                              val cx = Array.sub (posX, u)
                              val cy = Array.sub (posY, u)
                              val sz = Vector.sub (nodeSizes, u)
                              val hw = 0.5 * #width sz
                              val hh = 0.5 * #height sz
                            in
                              findBounds (rest,
                                Real.min (mnX, cx - hw), Real.min (mnY, cy - hh),
                                Real.max (mxX, cx + hw), Real.max (mxY, cy + hh))
                            end
                      val (bMinX, bMinY, bMaxX, _) =
                        findBounds (ns, Real.posInf, Real.posInf, Real.negInf, Real.negInf)
                      val dx = nextX - bMinX
                      val dy = ~bMinY
                      val () = List.app (fn u =>
                        (Array.update (posX, u, Array.sub (posX, u) + dx);
                         Array.update (posY, u, Array.sub (posY, u) + dy);
                         let val c0 = Array.sub (nodeRingCenter, u)
                         in Array.update (nodeRingCenter, u, G.pt (#x c0 + dx, #y c0 + dy)) end)) ns
                      val w = bMaxX - bMinX
                    in
                      packComp (cid + 1, nextX + w + gap)
                    end
              in
                packComp (0, 0.0)
              end
            else ()

          (* Shift layout so minX >= 0, minY >= 0 *)
          val (gMinX, gMinY) =
            let
              fun scan (u, mnX, mnY) =
                if u >= n then (mnX, mnY)
                else
                  let
                    val cx = Array.sub (posX, u)
                    val cy = Array.sub (posY, u)
                    val sz = Vector.sub (nodeSizes, u)
                    val hw = 0.5 * #width sz
                    val hh = 0.5 * #height sz
                  in
                    scan (u + 1, Real.min (mnX, cx - hw), Real.min (mnY, cy - hh))
                  end
            in
              scan (0, Real.posInf, Real.posInf)
            end
          val () =
            let
              fun shift u =
                if u >= n then ()
                else
                  (Array.update (posX, u, Array.sub (posX, u) - gMinX);
                   Array.update (posY, u, Array.sub (posY, u) - gMinY);
                   let val c0 = Array.sub (nodeRingCenter, u)
                   in Array.update (nodeRingCenter, u, G.pt (#x c0 - gMinX, #y c0 - gMinY)) end;
                   shift (u + 1))
            in
              shift 0
            end

          val nodeGeoms = Vector.tabulate (n, fn u =>
            let
              val nid = Vector.sub (denseToNode, u)
              val cx = Array.sub (posX, u)
              val cy = Array.sub (posY, u)
              val sz = Vector.sub (nodeSizes, u)
              val hw = 0.5 * #width sz
              val hh = 0.5 * #height sz
              val box = {minX = cx - hw, minY = cy - hh, maxX = cx + hw, maxY = cy + hh}
            in
              {node = nid, box = box, center = G.pt (cx, cy), shape = Vector.sub (nodeShapes, u)}
            end)

          fun routeEdge ei : GraphGeom.edge_geom =
            let
              val (eid, {src, dst, ...}) = Vector.sub (edgeVec, ei)
              val su = nodeToDense src
              val dv = nodeToDense dst
              val sng = Vector.sub (nodeGeoms, su)
              val dng = Vector.sub (nodeGeoms, dv)
              val sc = #center sng
              val dc = #center dng
            in
              if su = dv then
                let
                  val ctr = Array.sub (nodeRingCenter, su)
                  val outV = G.subPt (sc, ctr)
                  val dir = if G.normSq outV > 1.0e~6 then G.normalize outV else G.vec (1.0, 0.0)
                  val perp = G.vec (~(#dy dir), #dx dir)
                  val rad = 0.5 * nodeDiam (Vector.sub (nodeSizes, su))
                  val p0 = G.addVec (sc, G.scaleVec (rad, G.normalize (G.addVecs (dir, G.scaleVec (0.4, perp)))))
                  val p1 = G.addVec (sc, G.scaleVec (rad, G.normalize (G.subVecs (dir, G.scaleVec (0.4, perp)))))
                  val c1 = G.addVec (sc, G.addVecs (G.scaleVec (rad + 22.0, dir), G.scaleVec (16.0, perp)))
                  val c2 = G.addVec (sc, G.subVecs (G.scaleVec (rad + 22.0, dir), G.scaleVec (16.0, perp)))
                in
                  {
                    edge = eid,
                    segments = [G.SegCubic (p0, c1, c2, p1)],
                    bendPoints = [c1, c2],
                    junctionPoints = [],
                    srcPort = NONE,
                    dstPort = NONE
                  }
                end
              else
                let
                  val sameRing = Array.sub (nodeRingId, su) = Array.sub (nodeRingId, dv)
                    andalso Array.sub (nodeRingId, su) <> ~1
                  val (pStart, pEnd) = GraphShape.clipEdge {
                    srcShape = #shape sng, srcBox = #box sng,
                    dstShape = #shape dng, dstBox = #box dng
                  }
                in
                  case #edgeRouting opts of
                    RouteStraight =>
                      {
                        edge = eid,
                        segments = [G.SegLine (pStart, pEnd)],
                        bendPoints = [],
                        junctionPoints = [],
                        srcPort = NONE,
                        dstPort = NONE
                      }
                  | RouteCurvedArc =>
                      if sameRing then
                        let
                          val ctr = Array.sub (nodeRingCenter, su)
                          val mid = G.lerpPt 0.5 (pStart, pEnd)
                          val pull = if #edgeRouting opts = RouteCurvedArc then 0.28 else 0.45
                          val ctrl = G.lerpPt pull (mid, ctr)
                          val cStart = GraphShape.clipSegmentToShape {
                            shape = #shape sng, box = #box sng, insidePt = sc, outsidePt = ctrl
                          }
                          val cEnd = GraphShape.clipSegmentToShape {
                            shape = #shape dng, box = #box dng, insidePt = dc, outsidePt = ctrl
                          }
                        in
                          {
                            edge = eid,
                            segments = [G.SegQuad (cStart, ctrl, cEnd)],
                            bendPoints = [ctrl],
                            junctionPoints = [],
                            srcPort = NONE,
                            dstPort = NONE
                          }
                        end
                      else
                        {
                          edge = eid,
                          segments = [G.SegLine (pStart, pEnd)],
                          bendPoints = [],
                          junctionPoints = [],
                          srcPort = NONE,
                          dstPort = NONE
                        }
                  | RouteRadialBundle =>
                      let
                        val ctr = Array.sub (nodeRingCenter, su)
                        val mid = G.lerpPt 0.5 (pStart, pEnd)
                        val ctrl = G.lerpPt 0.55 (mid, ctr)
                        val cStart = GraphShape.clipSegmentToShape {
                          shape = #shape sng, box = #box sng, insidePt = sc, outsidePt = ctrl
                        }
                        val cEnd = GraphShape.clipSegmentToShape {
                          shape = #shape dng, box = #box dng, insidePt = dc, outsidePt = ctrl
                        }
                      in
                        {
                          edge = eid,
                          segments = [G.SegQuad (cStart, ctrl, cEnd)],
                          bendPoints = [ctrl],
                          junctionPoints = [],
                          srcPort = NONE,
                          dstPort = NONE
                        }
                      end
                end
            end

          val edgeGeoms = Vector.tabulate (m, routeEdge)
          val lay = GraphGeom.makeLayout {
            nodes = nodeGeoms,
            ports = Vector.fromList [],
            clusters = Vector.fromList [],
            edges = edgeGeoms,
            labels = Vector.fromList []
          }
          val cr = LayoutMetrics.crossings lay
        in
          {
            layout = lay,
            rings = List.rev (!ringsListRef),
            blockCount = Vector.length (#blocks bc),
            componentCount = numWcc,
            crossings = cr
          }
        end
    end

  fun layout opts g = #layout (layoutWithResult opts g)
end
