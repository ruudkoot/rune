(* Brandao-Pedroso Arc-Flow Vector Bin Packing and 2D Orthogonal Bin Packing.

   Implements: BIN_PACK *)
structure BinPack :> BIN_PACK =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  datatype status =
      Unspecified
    | Optimal
    | Feasible
    | Infeasible
    | Invalid

  datatype vbp_backend =
      VbpAuto
    | VbpMilp
    | VbpCpSat

  type vbp_item = {
    name : string,
    resourceUsage : IntInf.int vector,
    numCopies : int,
    numOptionalCopies : int,
    maxCopiesPerBin : int,
    penaltyPerMissingCopy : real
  }

  type vbp_problem = {
    name : string,
    resourceCapacity : IntInf.int vector,
    resourceNames : string vector,
    items : vbp_item vector,
    maxBins : int,
    costPerBin : real option
  }

  type arc_flow_arc = {
    source : int,
    destination : int,
    itemIndex : int option
  }

  type arc_flow_graph = {
    nodes : IntInf.int vector vector,
    arcs : arc_flow_arc vector,
    numDpStates : int
  }

  type vbp_bin = {
    itemIndices : int vector,
    itemCopies : int vector
  }

  type vbp_options = {
    backend : vbp_backend,
    limits : CombOptLimits.t
  }

  type vbp_solution = {
    status : status,
    bins : vbp_bin vector,
    objectiveValue : real,
    numBinsUsed : int,
    missingOptionalCopies : int vector,
    arcFlowNodes : int,
    arcFlowArcs : int,
    dpStatesExplored : int,
    solverInfo : string
  }

  type vbp_check_report = {
    feasible : bool,
    objectiveValue : real,
    numBinsUsed : int,
    violations : string list
  }

  type rect_shape = {
    width : IntInf.int,
    height : IntInf.int
  }

  type rect_item = {
    shapes : rect_shape vector,
    value : IntInf.int,
    demand : int
  }

  type pack2d_problem = {
    name : string,
    binWidth : IntInf.int,
    binHeight : IntInf.int,
    items : rect_item vector,
    maxBins : int option
  }

  type pack2d_placement = {
    itemIndex : int,
    copyIndex : int,
    binIndex : int,
    shapeIndex : int,
    x : IntInf.int,
    y : IntInf.int,
    width : IntInf.int,
    height : IntInf.int
  }

  type pack2d_options = {
    limits : CombOptLimits.t
  }

  type pack2d_solution = {
    status : status,
    numBinsUsed : int,
    placements : pack2d_placement vector,
    solverInfo : string
  }

  type pack2d_check_report = {
    feasible : bool,
    numBinsUsed : int,
    violations : string list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  fun ii (n : int) : IntInf.int = IntInf.fromInt n
  fun infToReal (x : IntInf.int) : real = Rational.toReal (Rational.fromIntInf x)

  val defaultVbpOptions : vbp_options = {
    backend = VbpAuto,
    limits = L.default
  }

  val defaultPack2dOptions : pack2d_options = {
    limits = L.default
  }

  fun statusToString st =
    case st of
      Unspecified => "UNSPECIFIED"
    | Optimal => "OPTIMAL"
    | Feasible => "FEASIBLE"
    | Infeasible => "INFEASIBLE"
    | Invalid => "INVALID"

  (* Private ordered maps for IntInf vectors and Arc keys (anonymous key structures) *)
  structure VecMap = OrdMapFn (struct
    type ord_key = IntInf.int vector
    fun compare (a, b) =
      let
        val la = Vector.length a
        val lb = Vector.length b
        fun go i =
          if i >= la andalso i >= lb then EQUAL
          else if i >= la then LESS
          else if i >= lb then GREATER
          else
            case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
              EQUAL => go (i + 1)
            | ord => ord
      in go 0 end
  end)

  structure ArcSet = OrdSetFn (struct
    type ord_key = arc_flow_arc
    fun cmpOpt (NONE, NONE) = EQUAL
      | cmpOpt (NONE, SOME _) = LESS
      | cmpOpt (SOME _, NONE) = GREATER
      | cmpOpt (SOME a, SOME b) = Int.compare (a, b)
    fun compare (a : arc_flow_arc, b : arc_flow_arc) =
      case Int.compare (#source a, #source b) of
        EQUAL =>
          (case Int.compare (#destination a, #destination b) of
             EQUAL => cmpOpt (#itemIndex a, #itemIndex b)
           | ord => ord)
      | ord => ord
  end)

  (* ---- Vector Bin Packing Validation ---- *)

  fun validateVbpProblem (lim : L.t) (prob : vbp_problem) : unit =
    let
      val () = L.validate lim
      val d = Vector.length (#resourceCapacity prob)
      val n = Vector.length (#items prob)
      val () =
        if d <= 0 then E.fail (E.InvalidModel, "VBP must have at least one resource dimension")
        else if n > #maxItems lim then
          E.fail (E.LimitExceeded, "VBP item type count " ^ Int.toString n
                  ^ " exceeds maxItems " ^ Int.toString (#maxItems lim))
        else if Vector.length (#resourceNames prob) <> 0
                andalso Vector.length (#resourceNames prob) <> d then
          E.fail (E.InvalidModel, "resourceNames length must be 0 or match resourceCapacity")
        else if #maxBins prob < 0 then
          E.fail (E.InvalidModel, "VBP maxBins must be non-negative")
        else ()
      val () =
        case #costPerBin prob of
          SOME c =>
            if not (Real.isFinite c) orelse c < 0.0 then
              E.fail (E.InvalidModel, "VBP costPerBin must be finite and non-negative")
            else ()
        | NONE => ()
      val () =
        Vector.appi (fn (r, cap) =>
          if IntInf.<= (cap, z0) then
            E.fail (E.InvalidModel, "VBP resource capacity at dim " ^ Int.toString r ^ " must be positive")
          else ()) (#resourceCapacity prob)
      val () =
        Vector.appi (fn (i, it) =>
          if Vector.length (#resourceUsage it) <> d then
            E.fail (E.InvalidModel, "VBP item " ^ Int.toString i ^ " resourceUsage length mismatch")
          else if #numCopies it < 0 orelse #numOptionalCopies it < 0 orelse #maxCopiesPerBin it < 0 then
            E.fail (E.InvalidModel, "VBP item " ^ Int.toString i ^ " has negative copy count")
          else if not (Real.isFinite (#penaltyPerMissingCopy it)) orelse #penaltyPerMissingCopy it < 0.0 then
            E.fail (E.InvalidModel, "VBP item " ^ Int.toString i ^ " has invalid penaltyPerMissingCopy")
          else
            Vector.appi (fn (r, u) =>
              if IntInf.< (u, z0) then
                E.fail (E.InvalidModel, "VBP item " ^ Int.toString i
                        ^ " negative usage at dim " ^ Int.toString r)
              else ()) (#resourceUsage it)) (#items prob)
    in () end

  (* ---- Brandao-Pedroso Arc-Flow DAG Builder ---- *)

  fun itemFitsEmpty (caps : IntInf.int vector, usage : IntInf.int vector) : bool =
    let
      val d = Vector.length caps
      fun go r =
        if r >= d then true
        else IntInf.<= (Vector.sub (usage, r), Vector.sub (caps, r)) andalso go (r + 1)
    in go 0 end

  fun buildArcFlowGraph (lim : L.t) (prob : vbp_problem) : arc_flow_graph =
    let
      val () = validateVbpProblem lim prob
      val baseCaps = #resourceCapacity prob
      val baseD = Vector.length baseCaps
      val nItems = Vector.length (#items prob)

      (* Filter items that have positive total demand and fit in an empty bin *)
      val activeOrig =
        let
          fun collect (i, acc) =
            if i >= nItems then List.rev acc
            else
              let
                val it = Vector.sub (#items prob, i)
                val dem = #numCopies it + #numOptionalCopies it
              in
                if dem > 0 andalso itemFitsEmpty (baseCaps, #resourceUsage it) then
                  collect (i + 1, i :: acc)
                else collect (i + 1, acc)
              end
        in collect (0, []) end
    in
      if List.null activeOrig then
        {nodes = Vector.fromList [Vector.tabulate (baseD, fn _ => z0)],
         arcs = Vector.fromList [],
         numDpStates = 1}
      else
        let
          (* Identify extra dimensions for maxCopiesPerBin and all-zero-usage items *)
          val extraDimsRev = ref ([] : (int * IntInf.int) list) (* (origItemIdx, extraCap) *)
          val () = List.app (fn origI =>
            let
              val it = Vector.sub (#items prob, origI)
              val dem = #numCopies it + #numOptionalCopies it
              val mc = #maxCopiesPerBin it
              val allZero =
                Vector.foldl (fn (u, z) => z andalso u = z0) true (#resourceUsage it)
            in
              if mc > 0 andalso mc < dem then
                extraDimsRev := (origI, ii mc) :: !extraDimsRev
              else if allZero then
                extraDimsRev := (origI, ii (if mc > 0 then Int.min (mc, dem) else dem)) :: !extraDimsRev
              else ()
            end) activeOrig
          val extraDims = Vector.fromList (List.rev (!extraDimsRev))
          val nExtra = Vector.length extraDims
          val totalD = baseD + nExtra
          val caps =
            Vector.tabulate (totalD, fn r =>
              if r < baseD then Vector.sub (baseCaps, r)
              else #2 (Vector.sub (extraDims, r - baseD)))

          (* Build internal item list and sort by decreasing normalized size (symmetry breaking) *)
          type af_item = {
            dims : IntInf.int vector,
            demand : int,
            origIdx : int,
            normSize : real
          }
          val afItems0 : af_item list =
            List.map (fn origI =>
              let
                val it = Vector.sub (#items prob, origI)
                val dem = #numCopies it + #numOptionalCopies it
                val dims =
                  Vector.tabulate (totalD, fn r =>
                    if r < baseD then Vector.sub (#resourceUsage it, r)
                    else if #1 (Vector.sub (extraDims, r - baseD)) = origI then z1
                    else z0)
                val ns =
                  Vector.foldli (fn (r, u, acc) =>
                    acc + infToReal u / infToReal (Vector.sub (caps, r))) 0.0 dims
              in
                {dims = dims, demand = dem, origIdx = origI, normSize = ns}
              end) activeOrig
          val afItemsSorted =
            ListSort.sort (fn (a : af_item, b : af_item) =>
              if #normSize a > #normSize b then LESS
              else if #normSize a < #normSize b then GREATER
              else Int.compare (#origIdx a, #origIdx b)) afItems0
          val items = Vector.fromList afItemsSorted
          val mItems = Vector.length items
          val origToSorted = Array.array (nItems, ~1)
          val () = Vector.appi (fn (si, it) => Array.update (origToSorted, #origIdx it, si)) items

          fun canFit (used : IntInf.int vector, si : int) : bool =
            let
              val idims = #dims (Vector.sub (items, si))
              fun go r =
                if r >= totalD then true
                else IntInf.<= (IntInf.+ (Vector.sub (used, r), Vector.sub (idims, r)),
                                Vector.sub (caps, r)) andalso go (r + 1)
            in go 0 end

          fun addItemVec (used : IntInf.int vector, si : int) : IntInf.int vector =
            let val idims = #dims (Vector.sub (items, si))
            in Vector.tabulate (totalD, fn r => IntInf.+ (Vector.sub (used, r), Vector.sub (idims, r))) end

          (* ---- Pass 1: Forward DP Creation Pass (strictly guarded by maxArcFlowStates) ---- *)
          val maxStates = #maxArcFlowStates lim
          type dp_state = {
            item : int,
            qty : int,
            used : IntInf.int vector ref,
            right : int ref,
            up : int ref
          }
          val dpStates : dp_state DynArray.t =
            DynArray.new (Int.min (256, maxStates),
              {item = 0, qty = 0, used = ref (Vector.fromList []), right = ref ~1, up = ref ~1})
          val stateMaps =
            Vector.tabulate (mItems, fn si =>
              Array.array (#demand (Vector.sub (items, si)) + 1, VecMap.empty : int VecMap.map))

          fun lookupOrCreate (si : int, qty : int, used : IntInf.int vector) : int =
            let
              val arr = Vector.sub (stateMaps, si)
              val mp = Array.sub (arr, qty)
            in
              case VecMap.find (mp, used) of
                SOME idx => idx
              | NONE =>
                  let val curCount = DynArray.length dpStates
                  in
                    if curCount >= maxStates then
                      E.fail (E.LimitExceeded, "Arc-Flow DP state count reached maxArcFlowStates "
                              ^ Int.toString maxStates)
                    else
                      (DynArray.push (dpStates,
                         {item = si, qty = qty, used = ref used, right = ref ~1, up = ref ~1});
                       Array.update (arr, qty, VecMap.insert (mp, used, curCount));
                       curCount)
                  end
            end

          val zeroVec = Vector.tabulate (totalD, fn _ => z0)
          val _ = lookupOrCreate (0, 0, zeroVec)

          fun expandLoop (idx : int) : unit =
            if idx >= DynArray.length dpStates then ()
            else
              let
                val st = DynArray.sub (dpStates, idx)
                val si = #item st
                val qty = #qty st
                val used = !(#used st)
                val () =
                  if si < mItems - 1 then
                    #up st := lookupOrCreate (si + 1, 0, used)
                  else ()
                val () =
                  if qty < #demand (Vector.sub (items, si)) andalso canFit (used, si) then
                    #right st := lookupOrCreate (si, qty + 1, addItemVec (used, si))
                  else ()
              in expandLoop (idx + 1) end
          val () = expandLoop 0

          val numDpStates = DynArray.length dpStates

          (* ---- Pass 2: Backward Compression Pass (reverse topo order: children before parents) ---- *)
          val backOrder =
            let
              val adj = Array.array (numDpStates, [] : int list)
              fun addEdges i =
                if i >= numDpStates then ()
                else
                  let
                    val st = DynArray.sub (dpStates, i)
                    val u = !(#up st)
                    val r = !(#right st)
                  in
                    if u >= 0 then Array.update (adj, u, i :: Array.sub (adj, u)) else ();
                    if r >= 0 then Array.update (adj, r, i :: Array.sub (adj, r)) else ();
                    addEdges (i + 1)
                  end
              val () = addEdges 0
            in
              case DigraphOrder.topoSortInt (numDpStates, fn v => Array.sub (adj, v)) of
                DigraphOrder.TopoOrder ord => ord
              | DigraphOrder.TopoCycle _ =>
                  E.fail (E.InvalidModel, "internal cycle detected in Arc-Flow DP DAG")
            end

          val nodeMapRef = ref (VecMap.empty : int VecMap.map)
          val nodesDyn : IntInf.int vector DynArray.t = DynArray.new (64, zeroVec)
          val arcsRef = ref ArcSet.empty

          fun getOrCreateNode (v : IntInf.int vector) : int =
            case VecMap.find (!nodeMapRef, v) of
              SOME id => id
            | NONE =>
                let val id = DynArray.length nodesDyn
                in
                  DynArray.push (nodesDyn, v);
                  nodeMapRef := VecMap.insert (!nodeMapRef, v, id);
                  id
                end

          val () = List.app (fn stIdx =>
            let
              val st = DynArray.sub (dpStates, stIdx)
              val upIdx = !(#up st)
              val rightIdx = !(#right st)
              val resUp =
                if upIdx < 0 then caps
                else !(#used (DynArray.sub (dpStates, upIdx)))
            in
              if rightIdx < 0 then
                #used st := resUp
              else
                let
                  val resRight = !(#used (DynArray.sub (dpStates, rightIdx)))
                  val it = Vector.sub (items, #item st)
                  val idims = #dims it
                  val res =
                    Vector.tabulate (totalD, fn r =>
                      IntInf.min (Vector.sub (resUp, r),
                                  IntInf.- (Vector.sub (resRight, r), Vector.sub (idims, r))))
                  val () = #used st := res
                  val uNode = getOrCreateNode res
                  val rNode = getOrCreateNode resRight
                  val () =
                    arcsRef := ArcSet.add (!arcsRef, {source = uNode, destination = rNode, itemIndex = SOME (#origIdx it)})
                  val () =
                    if res <> resUp then
                      let val upNode = getOrCreateNode resUp
                      in arcsRef := ArcSet.add (!arcsRef, {source = uNode, destination = upNode, itemIndex = NONE}) end
                    else ()
                in () end
            end) backOrder

          val sourceVec = !(#used (DynArray.sub (dpStates, 0)))
          val oldSource = getOrCreateNode sourceVec
          val oldSink = getOrCreateNode caps
          val oldNumNodes = DynArray.length nodesDyn
          val oldArcList = ArcSet.toList (!arcsRef)

          (* ---- Pass 3: Forward Compression Pass ---- *)
          val fwdAdj = Array.array (oldNumNodes, [] : int list)
          val incoming = Array.array (oldNumNodes, [] : arc_flow_arc list)
          val () = List.app (fn a =>
            (Array.update (fwdAdj, #source a, #destination a :: Array.sub (fwdAdj, #source a));
             Array.update (incoming, #destination a, a :: Array.sub (incoming, #destination a)))) oldArcList
          val fwdOrder =
            case DigraphOrder.topoSortInt (oldNumNodes, fn v => Array.sub (fwdAdj, v)) of
              DigraphOrder.TopoOrder ord => ord
            | DigraphOrder.TopoCycle _ =>
                E.fail (E.InvalidModel, "internal cycle detected in compressed Arc-Flow graph")

          val newMapRef = ref (VecMap.empty : int VecMap.map)
          val newNodesDyn : IntInf.int vector DynArray.t = DynArray.new (oldNumNodes, zeroVec)
          val remap = Array.array (oldNumNodes, ~1)

          fun getOrCreateNew (v : IntInf.int vector) : int =
            case VecMap.find (!newMapRef, v) of
              SOME id => id
            | NONE =>
                let val id = DynArray.length newNodesDyn
                in
                  DynArray.push (newNodesDyn, v);
                  newMapRef := VecMap.insert (!newMapRef, v, id);
                  id
                end

          (* Pin oldSource to node 0 with zero vector *)
          val _ = getOrCreateNew zeroVec
          val () = Array.update (remap, oldSource, 0)

          val () = List.app (fn w =>
            if w = oldSource orelse w = oldSink then ()
            else
              let
                val inc = Array.sub (incoming, w)
                val acc = Array.array (totalD, z0)
                val reachable = ref false
                val () = List.app (fn a =>
                  let val prevIdx = Array.sub (remap, #source a)
                  in
                    if prevIdx >= 0 then
                      let
                        val () = reachable := true
                        val prevV = DynArray.sub (newNodesDyn, prevIdx)
                      in
                        case #itemIndex a of
                          NONE =>
                            let
                              fun lp r =
                                if r >= totalD then ()
                                else (Array.update (acc, r, IntInf.max (Array.sub (acc, r), Vector.sub (prevV, r)));
                                      lp (r + 1))
                            in lp 0 end
                        | SOME origI =>
                            let
                              val si = Array.sub (origToSorted, origI)
                              val idims = #dims (Vector.sub (items, si))
                              fun lp r =
                                if r >= totalD then ()
                                else (Array.update (acc, r,
                                        IntInf.max (Array.sub (acc, r),
                                          IntInf.+ (Vector.sub (prevV, r), Vector.sub (idims, r))));
                                      lp (r + 1))
                            in lp 0 end
                      end
                    else ()
                  end) inc
              in
                if !reachable then
                  Array.update (remap, w, getOrCreateNew (Array.vector acc))
                else ()
              end) fwdOrder

          (* Pin oldSink to final node index *)
          val sinkId =
            case VecMap.find (!newMapRef, caps) of
              SOME id =>
                if id = DynArray.length newNodesDyn - 1 then id
                else
                  let val lastId = DynArray.length newNodesDyn
                  in DynArray.push (newNodesDyn, caps); lastId end
            | NONE =>
                let val lastId = DynArray.length newNodesDyn
                in DynArray.push (newNodesDyn, caps); lastId end
          val () = Array.update (remap, oldSink, sinkId)

          val finalArcs0 =
            List.foldl (fn (a, setAcc) =>
              let
                val ns = Array.sub (remap, #source a)
                val nd = Array.sub (remap, #destination a)
              in
                if ns < 0 orelse nd < 0 then setAcc
                else if not (Option.isSome (#itemIndex a)) andalso ns = nd then setAcc
                else ArcSet.add (setAcc, {source = ns, destination = nd, itemIndex = #itemIndex a})
              end) ArcSet.empty oldArcList

          (* Connect every interior node 1 .. sinkId - 1 to sink with a loss arc *)
          val finalArcs =
            let
              fun addSinkLoss (u, acc) =
                if u >= sinkId then acc
                else addSinkLoss (u + 1, ArcSet.add (acc, {source = u, destination = sinkId, itemIndex = NONE}))
            in addSinkLoss (1, finalArcs0) end

          (* Strip synthetic extra dims from exported node coordinates if desired, keep baseD *)
          val exportedNodes =
            Vector.tabulate (DynArray.length newNodesDyn, fn i =>
              let val v = DynArray.sub (newNodesDyn, i)
              in Vector.tabulate (baseD, fn r => Vector.sub (v, r)) end)
        in
          {nodes = exportedNodes,
           arcs = Vector.fromList (ArcSet.toList finalArcs),
           numDpStates = numDpStates}
        end
    end

  (* ---- Arc-Flow Flow Decomposition & VBP Solver ---- *)

  fun decomposeFlow (numNodes : int, arcs : arc_flow_arc vector, flows : int vector) : vbp_bin vector =
    let
      val sink = numNodes - 1
      type edge_rem = {dst : int, rem : int ref, item : int option}
      val adj = Array.array (numNodes, [] : edge_rem list)
      val () =
        Vector.appi (fn (aIdx, a) =>
          let val f = Vector.sub (flows, aIdx)
          in
            if f > 0 then
              Array.update (adj, #source a,
                {dst = #destination a, rem = ref f, item = #itemIndex a} :: Array.sub (adj, #source a))
            else ()
          end) arcs

      fun popEdge (u : int) : (int * int option) option =
        let
          fun find [] = NONE
            | find ((e as {dst, rem, item}) :: rest) =
                if !rem > 0 then
                  (rem := !rem - 1;
                   if !rem = 0 then Array.update (adj, u, rest) else Array.update (adj, u, e :: rest);
                   SOME (dst, item))
                else find rest
        in find (Array.sub (adj, u)) end

      fun unroll (binsRev : vbp_bin list) : vbp_bin vector =
        case popEdge 0 of
          NONE => Vector.fromList (List.rev binsRev)
        | SOME (nextU, item0) =>
            let
              fun walk (u : int, counts : int IntMap.map) : int IntMap.map =
                if u = sink then counts
                else
                  case popEdge u of
                    NONE => counts
                  | SOME (v, itOpt) =>
                      let
                        val c' =
                          case itOpt of
                            NONE => counts
                          | SOME i => IntMap.insertWith op+ (counts, i, 1)
                      in walk (v, c') end
              val initCounts =
                case item0 of
                  NONE => IntMap.empty
                | SOME i => IntMap.singleton (i, 1)
              val finalCounts = walk (nextU, initCounts)
              val pairs = IntMap.toList finalCounts
              val bin : vbp_bin = {
                itemIndices = Vector.fromList (List.map #1 pairs),
                itemCopies = Vector.fromList (List.map #2 pairs)
              }
            in
              if Vector.length (#itemIndices bin) = 0 then unroll binsRev
              else unroll (bin :: binsRev)
            end
    in
      unroll []
    end

  fun checkVbpSolution (prob : vbp_problem, bins : vbp_bin vector) : vbp_check_report =
    let
      val d = Vector.length (#resourceCapacity prob)
      val n = Vector.length (#items prob)
      val nBins = Vector.length bins
      val packedCounts = Array.array (n, 0)
      val violsRev = ref ([] : string list)
      val () =
        if #maxBins prob > 0 andalso nBins > #maxBins prob then
          violsRev := ("used " ^ Int.toString nBins ^ " bins, exceeding maxBins " ^ Int.toString (#maxBins prob)) :: !violsRev
        else ()
      val () =
        Vector.appi (fn (bi, bin) =>
          let
            val idxs = #itemIndices bin
            val cops = #itemCopies bin
            val k = Vector.length idxs
          in
            if k <> Vector.length cops then
              violsRev := ("bin #" ^ Int.toString bi ^ " itemIndices/itemCopies length mismatch") :: !violsRev
            else
              let
                val used = Array.array (d, z0)
                val seen = ref IntSet.empty
                fun lp p =
                  if p >= k then ()
                  else
                    let
                      val itIdx = Vector.sub (idxs, p)
                      val cnt = Vector.sub (cops, p)
                    in
                      if itIdx < 0 orelse itIdx >= n then
                        violsRev := ("bin #" ^ Int.toString bi ^ " invalid item index " ^ Int.toString itIdx) :: !violsRev
                      else if cnt <= 0 then
                        violsRev := ("bin #" ^ Int.toString bi ^ " non-positive copy count") :: !violsRev
                      else if IntSet.member (!seen, itIdx) then
                        violsRev := ("bin #" ^ Int.toString bi ^ " duplicate item index " ^ Int.toString itIdx) :: !violsRev
                      else
                        let
                          val () = seen := IntSet.add (!seen, itIdx)
                          val it = Vector.sub (#items prob, itIdx)
                          val () =
                            if #maxCopiesPerBin it > 0 andalso cnt > #maxCopiesPerBin it then
                              violsRev := ("bin #" ^ Int.toString bi ^ " item " ^ Int.toString itIdx
                                           ^ " exceeds maxCopiesPerBin") :: !violsRev
                            else ()
                          val () = Array.update (packedCounts, itIdx, Array.sub (packedCounts, itIdx) + cnt)
                          val cntInf = ii cnt
                          val () =
                            Vector.appi (fn (r, u) =>
                              Array.update (used, r, IntInf.+ (Array.sub (used, r), IntInf.* (cntInf, u))))
                              (#resourceUsage it)
                        in () end;
                      lp (p + 1)
                    end
                val () = lp 0
                val () =
                  Vector.appi (fn (r, cap) =>
                    if IntInf.> (Array.sub (used, r), cap) then
                      violsRev := ("bin #" ^ Int.toString bi ^ " dim " ^ Int.toString r
                                   ^ " load " ^ IntInf.toString (Array.sub (used, r))
                                   ^ " exceeds capacity " ^ IntInf.toString cap) :: !violsRev
                    else ()) (#resourceCapacity prob)
              in () end
          end) bins

      val binCost = Option.getOpt (#costPerBin prob, 1.0)
      val penTotal = ref 0.0
      val () =
        Vector.appi (fn (i, it) =>
          let
            val got = Array.sub (packedCounts, i)
            val req = #numCopies it
            val mx = req + #numOptionalCopies it
          in
            if got < req then
              violsRev := ("item " ^ Int.toString i ^ " packed " ^ Int.toString got
                           ^ " < required " ^ Int.toString req) :: !violsRev
            else if got > mx then
              violsRev := ("item " ^ Int.toString i ^ " packed " ^ Int.toString got
                           ^ " > max " ^ Int.toString mx) :: !violsRev
            else
              penTotal := !penTotal + Real.fromInt (mx - got) * #penaltyPerMissingCopy it
          end) (#items prob)
      val viols = List.rev (!violsRev)
      val obj = binCost * Real.fromInt nBins + !penTotal
    in
      {feasible = List.null viols,
       objectiveValue = obj,
       numBinsUsed = nBins,
       violations = viols}
    end

  fun solveVbp (opts : vbp_options) (prob : vbp_problem) : vbp_solution =
    let
      val lim = #limits opts
      val () = validateVbpProblem lim prob
      val nTypes = Vector.length (#items prob)
      val binCost = Option.getOpt (#costPerBin prob, 1.0)

      fun makeEmpty (st : status, obj : real, miss : int vector, gN : int, gA : int, dpS : int, info : string) = {
        status = st,
        bins = Vector.fromList [],
        objectiveValue = obj,
        numBinsUsed = 0,
        missingOptionalCopies = miss,
        arcFlowNodes = gN,
        arcFlowArcs = gA,
        dpStatesExplored = dpS,
        solverInfo = info
      }

      (* Quick check: any required item that cannot fit an empty bin -> Infeasible *)
      val reqUnfit =
        let
          fun go i =
            if i >= nTypes then false
            else
              let val it = Vector.sub (#items prob, i)
              in
                (#numCopies it > 0 andalso not (itemFitsEmpty (#resourceCapacity prob, #resourceUsage it)))
                orelse go (i + 1)
              end
        in go 0 end
    in
      if reqUnfit then
        makeEmpty (Infeasible, 0.0, Vector.tabulate (nTypes, fn i => #numOptionalCopies (Vector.sub (#items prob, i))),
                   0, 0, 0, "required item exceeds bin capacity")
      else
        let
          val totalDemand =
            Vector.foldl (fn (it, acc) => acc + #numCopies it + #numOptionalCopies it) 0 (#items prob)
        in
          if totalDemand = 0 then
            makeEmpty (Optimal, 0.0, Vector.tabulate (nTypes, fn _ => 0), 1, 0, 1, "zero demand")
          else
            let
              val graph = buildArcFlowGraph lim prob
              val numNodes = Vector.length (#nodes graph)
              val arcs = #arcs graph
              val numArcs = Vector.length arcs
              val sink = numNodes - 1
              val maxNumBins =
                if #maxBins prob > 0 then #maxBins prob else totalDemand
              val inArcs = Array.array (numNodes, [] : int list)
              val outArcs = Array.array (numNodes, [] : int list)
              val itemArcs = Array.array (nTypes, [] : int list)
              val () =
                Vector.appi (fn (aIdx, a) =>
                  (Array.update (outArcs, #source a, aIdx :: Array.sub (outArcs, #source a));
                   Array.update (inArcs, #destination a, aIdx :: Array.sub (inArcs, #destination a));
                   case #itemIndex a of
                     SOME i => Array.update (itemArcs, i, aIdx :: Array.sub (itemArcs, i))
                   | NONE => ())) arcs

              (* Constant penalty offset = sum_i (req_i + opt_i) * pen_i *)
              val objOffset =
                Vector.foldl (fn (it, acc) =>
                  acc + Real.fromInt (#numCopies it + #numOptionalCopies it) * #penaltyPerMissingCopy it)
                  0.0 (#items prob)

              (* Check if any required item has zero arcs *)
              val missingReqArc =
                let
                  fun go i =
                    if i >= nTypes then false
                    else
                      (#numCopies (Vector.sub (#items prob, i)) > 0 andalso List.null (Array.sub (itemArcs, i)))
                      orelse go (i + 1)
                in go 0 end
            in
              if missingReqArc orelse numNodes < 2 orelse numArcs = 0 then
                let
                  val miss = Vector.tabulate (nTypes, fn i => #numOptionalCopies (Vector.sub (#items prob, i)))
                in
                  if missingReqArc then
                    makeEmpty (Infeasible, 0.0, miss, numNodes, numArcs, #numDpStates graph, "infeasible arc-flow demand")
                  else
                    makeEmpty (Optimal, objOffset, miss, numNodes, numArcs, #numDpStates graph, "all items skipped")
                end
              else
                let
                  val chosenBackend =
                    case #backend opts of
                      VbpAuto => if numArcs <= 400 then VbpCpSat else VbpMilp
                    | b => b

                  val (st, flowsOpt, infoStr) =
                    case chosenBackend of
                      VbpMilp =>
                        let
                          val nVars = numArcs + 1 (* last var is numBinsVar *)
                          val nbVar = numArcs
                          val cVec =
                            RealVector.tabulate (nVars, fn v =>
                              if v = nbVar then binCost
                              else
                                case #itemIndex (Vector.sub (arcs, v)) of
                                  NONE => 0.0
                                | SOME i => ~ (#penaltyPerMissingCopy (Vector.sub (#items prob, i))))
                          (* Rows: nTypes demand rows + (numNodes - 2) interior flow + source + sink *)
                          val nRows = nTypes + numNodes
                          val tripsRev = ref ([] : (int * int * real) list)
                          val rLoArr = Array.array (nRows, 0.0)
                          val rHiArr = Array.array (nRows, 0.0)
                          (* Demand rows *)
                          val () =
                            Vector.appi (fn (i, it) =>
                              (Array.update (rLoArr, i, Real.fromInt (#numCopies it));
                               Array.update (rHiArr, i, Real.fromInt (#numCopies it + #numOptionalCopies it));
                               List.app (fn aIdx => tripsRev := (i, aIdx, 1.0) :: !tripsRev) (Array.sub (itemArcs, i))))
                              (#items prob)
                          (* Interior flow conservation *)
                          val () =
                            let
                              fun lp u =
                                if u >= sink then ()
                                else
                                  let val r = nTypes + u
                                  in
                                    List.app (fn aIdx => tripsRev := (r, aIdx, 1.0) :: !tripsRev) (Array.sub (inArcs, u));
                                    List.app (fn aIdx => tripsRev := (r, aIdx, ~1.0) :: !tripsRev) (Array.sub (outArcs, u));
                                    lp (u + 1)
                                  end
                            in lp 1 end
                          (* Source row (nTypes + 0): nbVar - sum out(0) = 0 *)
                          val () =
                            (tripsRev := (nTypes, nbVar, 1.0) :: !tripsRev;
                             List.app (fn aIdx => tripsRev := (nTypes, aIdx, ~1.0) :: !tripsRev) (Array.sub (outArcs, 0)))
                          (* Sink row (nTypes + sink): sum in(sink) - nbVar = 0 *)
                          val () =
                            (tripsRev := (nTypes + sink, nbVar, ~1.0) :: !tripsRev;
                             List.app (fn aIdx => tripsRev := (nTypes + sink, aIdx, 1.0) :: !tripsRev) (Array.sub (inArcs, sink)))

                          val aMat = SparseMat.fromTriplets TensorDtype.f64 {
                            rows = nRows, cols = nVars, entries = !tripsRev
                          }
                          val milpProb : OptMilp.problem = {
                            sense = OptLp.Minimize,
                            c = cVec,
                            objOffset = objOffset,
                            a = aMat,
                            rowLower = RealVector.tabulate (nRows, fn r => Array.sub (rLoArr, r)),
                            rowUpper = RealVector.tabulate (nRows, fn r => Array.sub (rHiArr, r)),
                            colLower = RealVector.tabulate (nVars, fn _ => 0.0),
                            colUpper = RealVector.tabulate (nVars, fn _ => Real.fromInt maxNumBins),
                            varKinds = Vector.tabulate (nVars, fn _ => OptMilp.Integer)
                          }
                          val optLim0 = OptLimits.default
                          val optLim : OptLimits.t = {
                            maxVars = Int.max (nVars + 16, #maxVars optLim0),
                            maxCons = Int.max (nRows + 16, #maxCons optLim0),
                            maxNnz = Int.max (List.length (!tripsRev) + 16, #maxNnz optLim0),
                            maxSdpDim = #maxSdpDim optLim0,
                            maxIter = #maxIter optLim0,
                            maxFuncEvals = #maxFuncEvals optLim0,
                            maxBbNodes = Int.max (100, Int.min (20000, #maxIterations lim)),
                            maxBytes = #maxBytes lim
                          }
                          val mOpts : OptMilp.options = {
                            branchRule = #branchRule OptMilp.defaultOptions,
                            enableCuts = true,
                            maxCutRounds = 5,
                            enableHeuristics = true,
                            tolInt = 1.0e~6,
                            tolFeas = 1.0e~7,
                            tolGap = 1.0e~8,
                            tolAbsGap = 1.0e~7,
                            maxNodes = Int.max (100, Int.min (20000, #maxIterations lim)),
                            limits = optLim
                          }
                          val sol = OptMilp.solve mOpts milpProb
                        in
                          case #status sol of
                            OptLp.Infeasible => (Infeasible, NONE, "ArcFlow/OptMilp infeasible")
                          | OptLp.InfeasibleOrUnbounded => (Infeasible, NONE, "ArcFlow/OptMilp infeasible")
                          | _ =>
                              let
                                val x = #x sol
                                val flows = Vector.tabulate (numArcs, fn a =>
                                  Int.max (0, Real.round (RealVector.sub (x, a))))
                                val stOut = if #status sol = OptLp.Optimal then Optimal else Feasible
                              in (stOut, SOME flows, "ArcFlow/OptMilp") end
                        end
                    | _ => (* VbpCpSat *)
                        let
                          val cp0 = CpModel.withName (#name prob, CpModel.empty ())
                          val maxBInf = ii maxNumBins
                          fun mkArcVars (a, cp, acc) =
                            if a >= numArcs then (Vector.fromList (List.rev acc), cp)
                            else
                              let val (v, cp') = CpModel.addIntVar {name = "a" ^ Int.toString a, min = z0, max = maxBInf} cp
                              in mkArcVars (a + 1, cp', v :: acc) end
                          val (aVars, cp1) = mkArcVars (0, cp0, [])
                          val (nbVar, cp2) = CpModel.addIntVar {name = "num_bins", min = z0, max = maxBInf} cp1

                          (* Demand constraints *)
                          fun addDem (i, cp) =
                            if i >= nTypes then cp
                            else
                              let
                                val it = Vector.sub (#items prob, i)
                                val vs = List.map (fn aIdx => Vector.sub (aVars, aIdx)) (Array.sub (itemArcs, i))
                                val cs = List.map (fn _ => z1) vs
                                val dom = FdDomain.interval (
                                  FdDomain.Finite (ii (#numCopies it)),
                                  FdDomain.Finite (ii (#numCopies it + #numOptionalCopies it)))
                                val (_, cp') = CpModel.addLinear {vars = vs, coeffs = cs, domain = dom} cp
                              in addDem (i + 1, cp') end
                          val cp3 = addDem (0, cp2)

                          (* Interior flow conservation *)
                          val zeroDom = FdDomain.singleton z0
                          fun addFlow (u, cp) =
                            if u >= sink then cp
                            else
                              let
                                val inVs = List.map (fn aIdx => Vector.sub (aVars, aIdx)) (Array.sub (inArcs, u))
                                val outVs = List.map (fn aIdx => Vector.sub (aVars, aIdx)) (Array.sub (outArcs, u))
                                val vs = inVs @ outVs
                                val cs = (List.map (fn _ => z1) inVs) @ (List.map (fn _ => ii ~1) outVs)
                                val (_, cp') = CpModel.addLinear {vars = vs, coeffs = cs, domain = zeroDom} cp
                              in addFlow (u + 1, cp') end
                          val cp4 = addFlow (1, cp3)

                          (* Source and sink conservation *)
                          val srcOutVs = List.map (fn aIdx => Vector.sub (aVars, aIdx)) (Array.sub (outArcs, 0))
                          val (_, cp5) = CpModel.addLinear {
                            vars = nbVar :: srcOutVs,
                            coeffs = z1 :: List.map (fn _ => ii ~1) srcOutVs,
                            domain = zeroDom
                          } cp4
                          val sinkInVs = List.map (fn aIdx => Vector.sub (aVars, aIdx)) (Array.sub (inArcs, sink))
                          val (_, cp6) = CpModel.addLinear {
                            vars = nbVar :: sinkInVs,
                            coeffs = (ii ~1) :: List.map (fn _ => z1) sinkInVs,
                            domain = zeroDom
                          } cp5

                          (* Objective *)
                          val allVars = Vector.concat [aVars, Vector.fromList [nbVar]]
                          val objCoeffs =
                            Vector.tabulate (numArcs + 1, fn v =>
                              if v = numArcs then binCost
                              else
                                case #itemIndex (Vector.sub (arcs, v)) of
                                  NONE => 0.0
                                | SOME i => ~ (#penaltyPerMissingCopy (Vector.sub (#items prob, i))))
                          val cp7 =
                            CpModel.setFloatObjective {
                              vars = allVars,
                              coeffs = objCoeffs,
                              offset = objOffset,
                              maximize = false
                            } cp6
                          val cpLim0 = CpSatLimits.default
                          val cpLim : CpSatLimits.t = {
                            maxVars = Int.max (numArcs + 16, #maxVars cpLim0),
                            maxConstraints = Int.max (nTypes + numNodes + 16, #maxConstraints cpLim0),
                            maxBoolLiterals = #maxBoolLiterals cpLim0,
                            maxDomainIntervals = #maxDomainIntervals cpLim0,
                            maxConflicts = Int.max (2000, Int.min (50000, #maxIterations lim)),
                            maxBranches = Int.max (2000, Int.min (50000, #maxIterations lim)),
                            maxLpSolves = #maxLpSolves cpLim0,
                            maxPresolvePasses = #maxPresolvePasses cpLim0,
                            maxBytes = #maxBytes lim
                          }
                          val cpOpts : CpSolver.options = {
                            presolve = true,
                            symmetry = false,
                            probing = true,
                            useLp = true,
                            useCuts = true,
                            maxCutRounds = 4,
                            searchBranching = CpSolver.AutomaticSearch,
                            enumerateAllSolutions = false,
                            maxSolutions = NONE,
                            fillTightenedDomains = false,
                            randomSeed = 0w1,
                            limits = cpLim
                          }
                          val resp = CpSolver.solve cpOpts cp7
                        in
                          case #status resp of
                            CpSolver.Infeasible => (Infeasible, NONE, "ArcFlow/CpSat infeasible")
                          | CpSolver.ModelInvalid => (Invalid, NONE, "ArcFlow/CpSat invalid: " ^ #solutionInfo resp)
                          | _ =>
                              if Vector.length (#solution resp) = 0 then
                                (Infeasible, NONE, "ArcFlow/CpSat no solution")
                              else
                                let
                                  val sv = #solution resp
                                  val flows = Vector.tabulate (numArcs, fn a =>
                                    IntInf.toInt (Vector.sub (sv, Vector.sub (aVars, a))))
                                  val stOut = if #status resp = CpSolver.Optimal then Optimal else Feasible
                                in (stOut, SOME flows, "ArcFlow/CpSat") end
                        end
                in
                  case flowsOpt of
                    NONE =>
                      makeEmpty (st, 0.0,
                        Vector.tabulate (nTypes, fn i => #numOptionalCopies (Vector.sub (#items prob, i))),
                        numNodes, numArcs, #numDpStates graph, infoStr)
                  | SOME flows =>
                      let
                        val bins = decomposeFlow (numNodes, arcs, flows)
                        val rep = checkVbpSolution (prob, bins)
                        val packed = Array.array (nTypes, 0)
                        val () = Vector.app (fn b =>
                          Vector.appi (fn (p, itIdx) =>
                            Array.update (packed, itIdx,
                              Array.sub (packed, itIdx) + Vector.sub (#itemCopies b, p)))
                            (#itemIndices b)) bins
                        val missing =
                          Vector.tabulate (nTypes, fn i =>
                            let val it = Vector.sub (#items prob, i)
                            in Int.max (0, #numCopies it + #numOptionalCopies it - Array.sub (packed, i)) end)
                      in
                        if not (#feasible rep) then
                          makeEmpty (Infeasible, 0.0, missing, numNodes, numArcs, #numDpStates graph,
                            infoStr ^ " verification failed")
                        else
                          {status = st,
                           bins = bins,
                           objectiveValue = #objectiveValue rep,
                           numBinsUsed = #numBinsUsed rep,
                           missingOptionalCopies = missing,
                           arcFlowNodes = numNodes,
                           arcFlowArcs = numArcs,
                           dpStatesExplored = #numDpStates graph,
                           solverInfo = infoStr}
                      end
                end
            end
        end
    end

  (* ---- 2D Orthogonal Bin Packing ---- *)

  fun validatePack2dProblem (lim : L.t) (prob : pack2d_problem) : unit =
    let
      val () = L.validate lim
      val () =
        if IntInf.<= (#binWidth prob, z0) orelse IntInf.<= (#binHeight prob, z0) then
          E.fail (E.InvalidModel, "2D bin width and height must be strictly positive")
        else ()
      val () =
        case #maxBins prob of
          SOME mb => if mb <= 0 then E.fail (E.InvalidModel, "2D maxBins must be positive") else ()
        | NONE => ()
      val totCopies = ref 0
      val () =
        Vector.appi (fn (i, it) =>
          if #demand it <= 0 then
            E.fail (E.InvalidModel, "2D item " ^ Int.toString i ^ " demand must be positive")
          else if Vector.length (#shapes it) = 0 then
            E.fail (E.InvalidModel, "2D item " ^ Int.toString i ^ " must have at least one shape")
          else
            (totCopies := !totCopies + #demand it;
             if !totCopies > #maxItems lim then
               E.fail (E.LimitExceeded, "2D total rectangle copies exceed maxItems")
             else ();
             Vector.appi (fn (s, sh) =>
               if IntInf.<= (#width sh, z0) orelse IntInf.<= (#height sh, z0) then
                 E.fail (E.InvalidModel, "2D item " ^ Int.toString i ^ " shape "
                         ^ Int.toString s ^ " dimensions must be positive")
               else ()) (#shapes it))) (#items prob)
    in () end

  fun rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) : bool =
    IntInf.< (IntInf.max (x1, x2), IntInf.min (X1, X2))
    andalso IntInf.< (IntInf.max (y1, y2), IntInf.min (Y1, Y2))

  fun check2dSolution (prob : pack2d_problem, placements : pack2d_placement vector) : pack2d_check_report =
    let
      val nTypes = Vector.length (#items prob)
      val bw = #binWidth prob
      val bh = #binHeight prob
      val violsRev = ref ([] : string list)
      val expectedTotal = Vector.foldl (fn (it, a) => a + #demand it) 0 (#items prob)
      val () =
        if Vector.length placements <> expectedTotal then
          violsRev := ("expected " ^ Int.toString expectedTotal ^ " placements, got "
                       ^ Int.toString (Vector.length placements)) :: !violsRev
        else ()
      val usedBins = ref IntSet.empty
      val byBin = ref (IntMap.empty : pack2d_placement list IntMap.map)
      val seenPairs = ref (IntMap.empty : IntSet.set IntMap.map)
      val () =
        Vector.appi (fn (pi, pl) =>
          let
            val ii0 = #itemIndex pl
            val ci = #copyIndex pl
            val bi = #binIndex pl
            val si = #shapeIndex pl
          in
            if ii0 < 0 orelse ii0 >= nTypes then
              violsRev := ("placement #" ^ Int.toString pi ^ " invalid itemIndex") :: !violsRev
            else
              let
                val it = Vector.sub (#items prob, ii0)
              in
                if ci < 0 orelse ci >= #demand it then
                  violsRev := ("placement #" ^ Int.toString pi ^ " invalid copyIndex") :: !violsRev
                else if si < 0 orelse si >= Vector.length (#shapes it) then
                  violsRev := ("placement #" ^ Int.toString pi ^ " invalid shapeIndex") :: !violsRev
                else if bi < 0 then
                  violsRev := ("placement #" ^ Int.toString pi ^ " negative binIndex") :: !violsRev
                else
                  let
                    val sh = Vector.sub (#shapes it, si)
                    val curSet = Option.getOpt (IntMap.find (!seenPairs, ii0), IntSet.empty)
                  in
                    if IntSet.member (curSet, ci) then
                      violsRev := ("duplicate placement for item " ^ Int.toString ii0 ^ " copy " ^ Int.toString ci) :: !violsRev
                    else seenPairs := IntMap.insert (!seenPairs, ii0, IntSet.add (curSet, ci));
                    if #width pl <> #width sh orelse #height pl <> #height sh then
                      violsRev := ("placement #" ^ Int.toString pi ^ " width/height does not match shape") :: !violsRev
                    else ();
                    if IntInf.< (#x pl, z0) orelse IntInf.< (#y pl, z0)
                       orelse IntInf.> (IntInf.+ (#x pl, #width pl), bw)
                       orelse IntInf.> (IntInf.+ (#y pl, #height pl), bh) then
                      violsRev := ("placement #" ^ Int.toString pi ^ " exceeds bin bounds") :: !violsRev
                    else ();
                    usedBins := IntSet.add (!usedBins, bi);
                    byBin := IntMap.insertWith (fn (old, nw) => nw @ old) (!byBin, bi, [pl])
                  end
              end
          end) placements
      val () =
        IntMap.appi (fn (bi, pls) =>
          let
            val arr = Vector.fromList pls
            val k = Vector.length arr
            fun outer a =
              if a >= k then ()
              else
                let
                  val p1 = Vector.sub (arr, a)
                  val x1 = #x p1 val X1 = IntInf.+ (x1, #width p1)
                  val y1 = #y p1 val Y1 = IntInf.+ (y1, #height p1)
                  fun inner b =
                    if b >= k then outer (a + 1)
                    else
                      let
                        val p2 = Vector.sub (arr, b)
                        val x2 = #x p2 val X2 = IntInf.+ (x2, #width p2)
                        val y2 = #y p2 val Y2 = IntInf.+ (y2, #height p2)
                      in
                        if rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) then
                          violsRev := ("overlap in bin " ^ Int.toString bi) :: !violsRev
                        else ();
                        inner (b + 1)
                      end
                in inner (a + 1) end
          in outer 0 end) (!byBin)
      val nUsed = IntSet.size (!usedBins)
      val () =
        case #maxBins prob of
          SOME mb =>
            if nUsed > mb then
              violsRev := ("used " ^ Int.toString nUsed ^ " bins, exceeding maxBins " ^ Int.toString mb) :: !violsRev
            else ()
        | NONE => ()
      val viols = List.rev (!violsRev)
    in
      {feasible = List.null viols,
       numBinsUsed = nUsed,
       violations = viols}
    end

  (* Fast deterministic shelf heuristic (FFDH) providing a tight upper bound on 2D bin count *)
  fun shelfFfdh2d (prob : pack2d_problem, copies : (int * int * (int * rect_shape) list) vector)
      : (int * pack2d_placement vector) option =
    let
      val bw = #binWidth prob
      val bh = #binHeight prob
      val n = Vector.length copies
      (* Pick shortest-height fitting shape per copy for shelf packing *)
      val picked =
        List.tabulate (n, fn k =>
          let
            val (itIdx, cpIdx, fitShapes) = Vector.sub (copies, k)
            val best =
              List.foldl (fn ((si, sh), cur) =>
                if IntInf.< (#height sh, #height (#2 cur)) then (si, sh) else cur)
                (hd fitShapes) (tl fitShapes)
          in (k, itIdx, cpIdx, #1 best, #2 best) end)
      val sorted =
        ListSort.sort (fn ((_, _, _, _, s1), (_, _, _, _, s2)) =>
          case IntInf.compare (#height s2, #height s1) of
            EQUAL => IntInf.compare (#width s2, #width s1)
          | ord => ord) picked
      (* Each bin has shelves: (yStart, shelfHeight, usedWidth) list and totalUsedY *)
      type shelf = {y : IntInf.int, h : IntInf.int, xUsed : IntInf.int ref}
      type bin_st = {shelves : shelf list ref, yUsed : IntInf.int ref}
      val binsDyn : bin_st DynArray.t = DynArray.new (8, {shelves = ref [], yUsed = ref z0})
      val placed = Array.array (n, {itemIndex = 0, copyIndex = 0, binIndex = 0, shapeIndex = 0,
                                    x = z0, y = z0, width = z0, height = z0})
      fun placeOne (k, itIdx, cpIdx, si, sh : rect_shape) : unit =
        let
          val w = #width sh
          val h = #height sh
          fun tryBins b =
            if b >= DynArray.length binsDyn then
              let
                val newB = DynArray.length binsDyn
                val shf = {y = z0, h = h, xUsed = ref w}
              in
                DynArray.push (binsDyn, {shelves = ref [shf], yUsed = ref h});
                Array.update (placed, k, {itemIndex = itIdx, copyIndex = cpIdx, binIndex = newB,
                                          shapeIndex = si, x = z0, y = z0, width = w, height = h})
              end
            else
              let
                val bst = DynArray.sub (binsDyn, b)
                fun tryShelves [] =
                      if IntInf.<= (IntInf.+ (!(#yUsed bst), h), bh) then
                        let
                          val y0 = !(#yUsed bst)
                          val shf = {y = y0, h = h, xUsed = ref w}
                        in
                          #shelves bst := shf :: !(#shelves bst);
                          #yUsed bst := IntInf.+ (y0, h);
                          Array.update (placed, k, {itemIndex = itIdx, copyIndex = cpIdx, binIndex = b,
                                                    shapeIndex = si, x = z0, y = y0, width = w, height = h});
                          true
                        end
                      else false
                  | tryShelves (shf :: rest) =
                      if IntInf.<= (h, #h shf) andalso IntInf.<= (IntInf.+ (!(#xUsed shf), w), bw) then
                        let val x0 = !(#xUsed shf)
                        in
                          #xUsed shf := IntInf.+ (x0, w);
                          Array.update (placed, k, {itemIndex = itIdx, copyIndex = cpIdx, binIndex = b,
                                                    shapeIndex = si, x = x0, y = #y shf, width = w, height = h});
                          true
                        end
                      else tryShelves rest
              in
                if tryShelves (!(#shelves bst)) then () else tryBins (b + 1)
              end
        in tryBins 0 end
      val () = List.app placeOne sorted
    in
      SOME (DynArray.length binsDyn, Array.vector placed)
    end

  fun solve2d (opts : pack2d_options) (prob : pack2d_problem) : pack2d_solution =
    let
      val lim = #limits opts
      val () = validatePack2dProblem lim prob
      val bw = #binWidth prob
      val bh = #binHeight prob
      val binArea = IntInf.* (bw, bh)
      val nTypes = Vector.length (#items prob)

      (* Expand demands into concrete copies with their fitting shapes *)
      val unfit = ref false
      val copiesList =
        let
          fun loop (i, acc) =
            if i >= nTypes then List.rev acc
            else
              let
                val it = Vector.sub (#items prob, i)
                val fit =
                  Vector.foldri (fn (si, sh, a) =>
                    if IntInf.<= (#width sh, bw) andalso IntInf.<= (#height sh, bh) then (si, sh) :: a
                    else a) [] (#shapes it)
                val () = if List.null fit then unfit := true else ()
                fun addC (c, a) =
                  if c >= #demand it then a
                  else addC (c + 1, (i, c, fit) :: a)
              in loop (i + 1, addC (0, acc)) end
        in loop (0, []) end
      val copies = Vector.fromList copiesList
      val n = Vector.length copies
    in
      if !unfit then
        {status = Infeasible, numBinsUsed = 0, placements = Vector.fromList [], solverInfo = "item exceeds bin dimensions"}
      else if n = 0 then
        {status = Optimal, numBinsUsed = 0, placements = Vector.fromList [], solverInfo = "empty problem"}
      else
        let
          val minAreas =
            Vector.map (fn (_, _, fits) =>
              List.foldl (fn ((_, sh), mn) => IntInf.min (mn, IntInf.* (#width sh, #height sh)))
                (IntInf.* (#width (#2 (hd fits)), #height (#2 (hd fits)))) (tl fits)) copies
          val totalMinArea = Vector.foldl IntInf.+ z0 minAreas
          val lbBins =
            IntInf.toInt (IntInf.div (IntInf.+ (totalMinArea, IntInf.- (binArea, z1)), binArea))
            handle Overflow => n
          val ffdhOpt = shelfFfdh2d (prob, copies)
          val ffdhUb = case ffdhOpt of SOME (b, _) => b | NONE => n
          val ubBins =
            case #maxBins prob of
              SOME mb => Int.min (ffdhUb, mb)
            | NONE => ffdhUb
        in
          if ubBins < lbBins then
            {status = Infeasible, numBinsUsed = 0, placements = Vector.fromList [], solverInfo = "area lower bound exceeds maxBins"}
          else if ffdhUb = lbBins andalso Option.isSome ffdhOpt then
            let val (b, pls) = valOf ffdhOpt
            in {status = Optimal, numBinsUsed = b, placements = pls, solverInfo = "FFDH matched area lower bound"} end
          else
            let
              (* Build CP-SAT model using NoOverlap2D + optional bin intervals + symmetry breaking *)
              val cp0 = CpModel.withName (#name prob, CpModel.empty ())
              fun mkBinUsed (b, cp, acc) =
                if b >= ubBins then (Vector.fromList (List.rev acc), cp)
                else
                  let val (v, cp') = CpModel.addBoolVar ("bin_" ^ Int.toString b) cp
                  in mkBinUsed (b + 1, cp', v :: acc) end
              val (binUsed, cp1) = mkBinUsed (0, cp0, [])

              (* Symmetry breaking: binUsed[b] >= binUsed[b+1], and sum binUsed >= lbBins *)
              fun addBinSym (b, cp) =
                if b + 1 >= ubBins then cp
                else
                  let
                    val (_, cp') = CpModel.addLinear {
                      vars = [Vector.sub (binUsed, b), Vector.sub (binUsed, b + 1)],
                      coeffs = [z1, ii ~1],
                      domain = FdDomain.interval (FdDomain.Finite z0, FdDomain.PosInf)
                    } cp
                  in addBinSym (b + 1, cp') end
              val cp2 = addBinSym (0, cp1)
              val (_, cp3) = CpModel.addLinear {
                vars = Vector.foldr op:: [] binUsed,
                coeffs = List.tabulate (ubBins, fn _ => z1),
                domain = FdDomain.interval (FdDomain.Finite (ii lbBins), FdDomain.Finite (ii ubBins))
              } cp2

              (* Sort concrete items largest-min-area first for tighter symmetry breaking (item 0 -> bin 0) *)
              val order =
                Vector.fromList (
                  ListSort.sort (fn (a, b) => IntInf.compare (Vector.sub (minAreas, b), Vector.sub (minAreas, a)))
                    (List.tabulate (n, fn k => k)))

              type item_cp = {
                origCopyIdx : int,
                xVar : int,
                yVar : int,
                wVar : int,
                hVar : int,
                xEnd : int,
                yEnd : int,
                rotLits : (int * int * rect_shape) vector, (* (lit, shapeIdx, shape) *)
                binLits : (int * int * int * int) vector    (* (binIdx, lit, xIv, yIv) *)
              }

              fun mkItems (pos, cp, acc) =
                if pos >= n then (Vector.fromList (List.rev acc), cp)
                else
                  let
                    val k = Vector.sub (order, pos)
                    val (_, _, fits) = Vector.sub (copies, k)
                    val minW = List.foldl (fn ((_, s), a) => IntInf.min (a, #width s)) bw fits
                    val maxW = List.foldl (fn ((_, s), a) => IntInf.max (a, #width s)) z0 fits
                    val minH = List.foldl (fn ((_, s), a) => IntInf.min (a, #height s)) bh fits
                    val maxH = List.foldl (fn ((_, s), a) => IntInf.max (a, #height s)) z0 fits
                    val (xv, cpA) = CpModel.addIntVar {name = "x_" ^ Int.toString pos, min = z0, max = IntInf.- (bw, minW)} cp
                    val (yv, cpB) = CpModel.addIntVar {name = "y_" ^ Int.toString pos, min = z0, max = IntInf.- (bh, minH)} cpA
                    val (wv, cpC) = CpModel.addIntVar {name = "w_" ^ Int.toString pos, min = minW, max = maxW} cpB
                    val (hv, cpD) = CpModel.addIntVar {name = "h_" ^ Int.toString pos, min = minH, max = maxH} cpC
                    val (xev, cpE) = CpModel.addIntVar {name = "xe_" ^ Int.toString pos, min = minW, max = bw} cpD
                    val (yev, cpF) = CpModel.addIntVar {name = "ye_" ^ Int.toString pos, min = minH, max = bh} cpE
                    (* xEnd = x + w, yEnd = y + h *)
                    val (_, cpG) = CpModel.addLinear {
                      vars = [xev, xv, wv], coeffs = [z1, ii ~1, ii ~1], domain = FdDomain.singleton z0
                    } cpF
                    val (_, cpH) = CpModel.addLinear {
                      vars = [yev, yv, hv], coeffs = [z1, ii ~1, ii ~1], domain = FdDomain.singleton z0
                    } cpG

                    (* Orientation selection *)
                    val (rotVec, cpI) =
                      case fits of
                        [(si, sh)] =>
                          let
                            val (lit, cp1') = CpModel.addConstant z1 cpH
                          in (Vector.fromList [(lit, si, sh)], cp1') end
                      | _ =>
                          let
                            fun mkRots ([], cCur, rAcc) = (List.rev rAcc, cCur)
                              | mkRots ((si, sh) :: rest, cCur, rAcc) =
                                  let
                                    val (rl, c1) = CpModel.addBoolVar ("rot_" ^ Int.toString pos ^ "_" ^ Int.toString si) cCur
                                    val (_, c2) = CpModel.addConstraintWith {
                                      name = "", enforcementLiterals = [rl],
                                      kind = CpModel.Linear {
                                        vars = Vector.fromList [wv], coeffs = Vector.fromList [z1],
                                        domain = FdDomain.singleton (#width sh)
                                      }
                                    } c1
                                    val (_, c3) = CpModel.addConstraintWith {
                                      name = "", enforcementLiterals = [rl],
                                      kind = CpModel.Linear {
                                        vars = Vector.fromList [hv], coeffs = Vector.fromList [z1],
                                        domain = FdDomain.singleton (#height sh)
                                      }
                                    } c2
                                  in mkRots (rest, c3, (rl, si, sh) :: rAcc) end
                            val (rs, cDone) = mkRots (fits, cpH, [])
                            val (_, cEo) = CpModel.addExactlyOne (List.map #1 rs) cDone
                          in (Vector.fromList rs, cEo) end

                    (* Bin assignment (symmetry breaking: item `pos` only in bins `0 .. min(pos, ubBins-1)`) *)
                    val maxBForItem = Int.min (pos, ubBins - 1)
                    fun mkBins (b, cCur, bAcc) =
                      if b > maxBForItem then (List.rev bAcc, cCur)
                      else
                        let
                          val (bl, c1) =
                            if maxBForItem = 0 then CpModel.addConstant z1 cCur
                            else CpModel.addBoolVar ("inb_" ^ Int.toString pos ^ "_" ^ Int.toString b) cCur
                          val (_, c2) =
                            CpModel.addBoolOr [CpModel.notLit bl, Vector.sub (binUsed, b)] c1
                          val (xIv, c3) = CpModel.addInterval {
                            name = "", enforcementLiterals = [bl],
                            start = CpModel.varExpr xv, size = CpModel.varExpr wv, endExpr = CpModel.varExpr xev
                          } c2
                          val (yIv, c4) = CpModel.addInterval {
                            name = "", enforcementLiterals = [bl],
                            start = CpModel.varExpr yv, size = CpModel.varExpr hv, endExpr = CpModel.varExpr yev
                          } c3
                        in mkBins (b + 1, c4, (b, bl, xIv, yIv) :: bAcc) end
                    val (bList, cpJ) = mkBins (0, cpI, [])
                    val (_, cpK) =
                      if maxBForItem = 0 then (0, cpJ)
                      else CpModel.addExactlyOne (List.map #2 bList) cpJ
                    val recItem : item_cp = {
                      origCopyIdx = k, xVar = xv, yVar = yv, wVar = wv, hVar = hv, xEnd = xev, yEnd = yev,
                      rotLits = rotVec, binLits = Vector.fromList bList
                    }
                  in mkItems (pos + 1, cpK, recItem :: acc) end
              val (itemCps, cp4) = mkItems (0, cp3, [])

              (* Per-bin NoOverlap2D and bin area capacity constraint *)
              fun addBinCons (b, cp) =
                if b >= ubBins then cp
                else
                  let
                    val xIvsRev = ref ([] : int list)
                    val yIvsRev = ref ([] : int list)
                    val areaVsRev = ref ([] : int list)
                    val areaCsRev = ref ([] : IntInf.int list)
                    val () = Vector.app (fn ic =>
                      Vector.app (fn (bi, bl, xIv, yIv) =>
                        if bi = b then
                          (xIvsRev := xIv :: !xIvsRev;
                           yIvsRev := yIv :: !yIvsRev;
                           areaVsRev := bl :: !areaVsRev;
                           areaCsRev := Vector.sub (minAreas, #origCopyIdx ic) :: !areaCsRev)
                        else ()) (#binLits ic)) itemCps
                  in
                    if List.null (!xIvsRev) then addBinCons (b + 1, cp)
                    else
                      let
                        val (_, cpA) = CpModel.addConstraintWith {
                          name = "no_overlap_2d_bin_" ^ Int.toString b,
                          enforcementLiterals = [],
                          kind = CpModel.NoOverlap2D {
                            xIntervals = Vector.fromList (List.rev (!xIvsRev)),
                            yIntervals = Vector.fromList (List.rev (!yIvsRev))
                          }
                        } cp
                        val (_, cpB) = CpModel.addLinear {
                          vars = Vector.sub (binUsed, b) :: !areaVsRev,
                          coeffs = (IntInf.~ binArea) :: !areaCsRev,
                          domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite z0)
                        } cpA
                      in addBinCons (b + 1, cpB) end
                  end
              val cp5 = addBinCons (0, cp4)

              (* Add pairwise separation literals for strong propagation on moderate N <= 14 *)
              val cp6 =
                if n > 14 then cp5
                else
                  let
                    fun findBinLit (ic : item_cp, b : int) : int option =
                      let
                        val bls = #binLits ic
                        val len = Vector.length bls
                        fun lp i =
                          if i >= len then NONE
                          else
                            let val (bi, bl, _, _) = Vector.sub (bls, i)
                            in if bi = b then SOME bl else lp (i + 1) end
                      in lp 0 end
                    fun outer (i, cp) =
                      if i >= n then cp
                      else
                        let
                          val ic1 = Vector.sub (itemCps, i)
                          fun inner (j, cCur) =
                            if j >= n then outer (i + 1, cCur)
                            else
                              let
                                val ic2 = Vector.sub (itemCps, j)
                                val (l12, c1) = CpModel.addBoolVar "" cCur
                                val (l21, c2) = CpModel.addBoolVar "" c1
                                val (b12, c3) = CpModel.addBoolVar "" c2
                                val (b21, c4) = CpModel.addBoolVar "" c3
                                val nonNeg = FdDomain.interval (FdDomain.Finite z0, FdDomain.PosInf)
                                val (_, c5) = CpModel.addConstraintWith {
                                  name = "", enforcementLiterals = [l12],
                                  kind = CpModel.Linear {
                                    vars = Vector.fromList [#xVar ic2, #xEnd ic1],
                                    coeffs = Vector.fromList [z1, ii ~1], domain = nonNeg
                                  }
                                } c4
                                val (_, c6) = CpModel.addConstraintWith {
                                  name = "", enforcementLiterals = [l21],
                                  kind = CpModel.Linear {
                                    vars = Vector.fromList [#xVar ic1, #xEnd ic2],
                                    coeffs = Vector.fromList [z1, ii ~1], domain = nonNeg
                                  }
                                } c5
                                val (_, c7) = CpModel.addConstraintWith {
                                  name = "", enforcementLiterals = [b12],
                                  kind = CpModel.Linear {
                                    vars = Vector.fromList [#yVar ic2, #yEnd ic1],
                                    coeffs = Vector.fromList [z1, ii ~1], domain = nonNeg
                                  }
                                } c6
                                val (_, c8) = CpModel.addConstraintWith {
                                  name = "", enforcementLiterals = [b21],
                                  kind = CpModel.Linear {
                                    vars = Vector.fromList [#yVar ic1, #yEnd ic2],
                                    coeffs = Vector.fromList [z1, ii ~1], domain = nonNeg
                                  }
                                } c7
                                fun linkBins (b, cB) =
                                  if b >= ubBins then cB
                                  else
                                    case (findBinLit (ic1, b), findBinLit (ic2, b)) of
                                      (SOME bl1, SOME bl2) =>
                                        let
                                          val (_, cB') = CpModel.addBoolOr
                                            [CpModel.notLit bl1, CpModel.notLit bl2, l12, l21, b12, b21] cB
                                        in linkBins (b + 1, cB') end
                                    | _ => linkBins (b + 1, cB)
                              in inner (j + 1, linkBins (0, c8)) end
                        in inner (i + 1, cp) end
                  in outer (0, cp5) end

              val objTerms = List.tabulate (ubBins, fn b => (z1, Vector.sub (binUsed, b)))
              val cp7 = CpModel.minimize (objTerms, 0.0) cp6

              val cpLim0 = CpSatLimits.default
              val cpLim : CpSatLimits.t = {
                maxVars = Int.max (CpModel.numVars cp7 + 32, #maxVars cpLim0),
                maxConstraints = Int.max (CpModel.numConstraints cp7 + 32, #maxConstraints cpLim0),
                maxBoolLiterals = #maxBoolLiterals cpLim0,
                maxDomainIntervals = #maxDomainIntervals cpLim0,
                maxConflicts = Int.max (2000, Int.min (50000, #maxIterations lim)),
                maxBranches = Int.max (2000, Int.min (50000, #maxIterations lim)),
                maxLpSolves = #maxLpSolves cpLim0,
                maxPresolvePasses = #maxPresolvePasses cpLim0,
                maxBytes = #maxBytes lim
              }
              val cpOpts : CpSolver.options = {
                presolve = true,
                symmetry = false,
                probing = true,
                useLp = false,
                useCuts = false,
                maxCutRounds = 0,
                searchBranching = CpSolver.AutomaticSearch,
                enumerateAllSolutions = false,
                maxSolutions = NONE,
                fillTightenedDomains = false,
                randomSeed = 0w1,
                limits = cpLim
              }
              val resp = CpSolver.solve cpOpts cp7
            in
              case #status resp of
                CpSolver.Infeasible =>
                  {status = Infeasible, numBinsUsed = 0, placements = Vector.fromList [], solverInfo = "CpSat infeasible"}
              | CpSolver.Optimal =>
                  let
                    val sv = #solution resp
                    val outArr = Array.array (n, {itemIndex = 0, copyIndex = 0, binIndex = 0, shapeIndex = 0,
                                                  x = z0, y = z0, width = z0, height = z0})
                    val () = Vector.app (fn ic =>
                      let
                        val k = #origCopyIdx ic
                        val (itIdx, cpIdx, _) = Vector.sub (copies, k)
                        val xv = Vector.sub (sv, #xVar ic)
                        val yv = Vector.sub (sv, #yVar ic)
                        val (si, sh) =
                          let
                            val rts = #rotLits ic
                            fun findR i =
                              let val (rl, sIdx, shp) = Vector.sub (rts, i)
                              in if Vector.sub (sv, rl) = z1 orelse i + 1 >= Vector.length rts then (sIdx, shp)
                                 else findR (i + 1) end
                          in findR 0 end
                        val bi =
                          let
                            val bls = #binLits ic
                            fun findB i =
                              let val (bIdx, bl, _, _) = Vector.sub (bls, i)
                              in if Vector.sub (sv, bl) = z1 orelse i + 1 >= Vector.length bls then bIdx
                                 else findB (i + 1) end
                          in findB 0 end
                      in
                        Array.update (outArr, k, {
                          itemIndex = itIdx, copyIndex = cpIdx, binIndex = bi, shapeIndex = si,
                          x = xv, y = yv, width = #width sh, height = #height sh
                        })
                      end) itemCps
                    val pls = Array.vector outArr
                    val rep = check2dSolution (prob, pls)
                  in
                    {status = Optimal, numBinsUsed = #numBinsUsed rep, placements = pls, solverInfo = "CpSat/NoOverlap2D"}
                  end
              | CpSolver.Feasible =>
                  let
                    val sv = #solution resp
                    val outArr = Array.array (n, {itemIndex = 0, copyIndex = 0, binIndex = 0, shapeIndex = 0,
                                                  x = z0, y = z0, width = z0, height = z0})
                    val () = Vector.app (fn ic =>
                      let
                        val k = #origCopyIdx ic
                        val (itIdx, cpIdx, _) = Vector.sub (copies, k)
                        val xv = Vector.sub (sv, #xVar ic)
                        val yv = Vector.sub (sv, #yVar ic)
                        val (si, sh) =
                          let
                            val rts = #rotLits ic
                            fun findR i =
                              let val (rl, sIdx, shp) = Vector.sub (rts, i)
                              in if Vector.sub (sv, rl) = z1 orelse i + 1 >= Vector.length rts then (sIdx, shp)
                                 else findR (i + 1) end
                          in findR 0 end
                        val bi =
                          let
                            val bls = #binLits ic
                            fun findB i =
                              let val (bIdx, bl, _, _) = Vector.sub (bls, i)
                              in if Vector.sub (sv, bl) = z1 orelse i + 1 >= Vector.length bls then bIdx
                                 else findB (i + 1) end
                          in findB 0 end
                      in
                        Array.update (outArr, k, {
                          itemIndex = itIdx, copyIndex = cpIdx, binIndex = bi, shapeIndex = si,
                          x = xv, y = yv, width = #width sh, height = #height sh
                        })
                      end) itemCps
                    val pls = Array.vector outArr
                    val rep = check2dSolution (prob, pls)
                  in
                    {status = Feasible, numBinsUsed = #numBinsUsed rep, placements = pls, solverInfo = "CpSat/NoOverlap2D feasible"}
                  end
              | _ =>
                  (* Fallback to verified FFDH packing if within maxBins *)
                  (case ffdhOpt of
                     SOME (b, pls) =>
                       if b <= ubBins then
                         {status = Feasible, numBinsUsed = b, placements = pls, solverInfo = "FFDH fallback"}
                       else
                         {status = Unspecified, numBinsUsed = 0, placements = Vector.fromList [], solverInfo = "CpSat search limit reached"}
                   | NONE =>
                       {status = Unspecified, numBinsUsed = 0, placements = Vector.fromList [], solverInfo = "CpSat search limit reached"})
            end
        end
    end
end
