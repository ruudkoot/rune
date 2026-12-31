(* Exact arbitrary-precision integer-capacity directed flow networks: Dinic
   maximum flow, minimum s-t cut, edge-disjoint and vertex-disjoint paths, and
   exact edge/vertex connectivity without binary64 rounding loss.

   Implements: ALG_NETWORK *)
structure AlgNetwork :> ALG_NETWORK =
struct
  type vertex = int
  type edge_id = int

  type edge_spec = {
    src : vertex,
    dst : vertex,
    capacity : IntInf.int
  }

  datatype t = Net of {
    n : int,
    edges : edge_spec vector
  }

  type flow_result = {
    source : vertex,
    sink : vertex,
    maxFlow : IntInf.int,
    edgeFlows : IntInf.int vector
  }

  type cut_result = {
    source : vertex,
    sink : vertex,
    cutCapacity : IntInf.int,
    sourceSide : vertex list,
    sinkSide : vertex list,
    cutEdges : edge_id list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  fun validateVertex (oper : string, n : int, u : vertex) : unit =
    if u < 1 orelse u > n then
      MathError.raiseError
        (MathError.Domain, oper,
         "vertex " ^ Int.toString u ^ " out of range 1.." ^ Int.toString n)
    else ()

  fun validateDistinctPair (oper : string, n : int, s : vertex, dst : vertex) : unit =
    (validateVertex (oper, n, s);
     validateVertex (oper, n, dst);
     if s = dst then
       MathError.raiseError (MathError.Domain, oper, "source and sink must be distinct")
     else ())

  fun toFlowArcs (edges : edge_spec vector) : GraphFlowInt.flow_arc vector =
    Vector.map (fn {src, dst, capacity} =>
      {src = src - 1, dst = dst - 1, capacity = capacity}) edges

  (* ---- Construction and inspection ---- *)

  fun fromEdges (n : int, edges : edge_spec list) : t =
    let
      val oper = "AlgNetwork.fromEdges"
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, oper, "vertex count must be >= 0")
        else ()
      val () =
        List.app (fn {src, dst, capacity} =>
          (validateVertex (oper, n, src);
           validateVertex (oper, n, dst);
           if IntInf.< (capacity, z0) then
             MathError.raiseError (MathError.Domain, oper, "edge capacity must be >= 0")
           else ())) edges
    in
      Net {n = n, edges = Vector.fromList edges}
    end

  fun order (Net {n, ...} : t) : int = n

  fun edgeCount (Net {edges, ...} : t) : int = Vector.length edges

  fun edgeInfo (Net {edges, ...} : t, e : edge_id) : edge_spec =
    if e < 0 orelse e >= Vector.length edges then
      MathError.raiseError
        (MathError.Domain, "AlgNetwork.edgeInfo",
         "edge id " ^ Int.toString e ^ " out of range")
    else
      Vector.sub (edges, e)

  fun capacity (net : t, e : edge_id) : IntInf.int =
    #capacity (edgeInfo (net, e))

  fun toCsr (Net {n, edges} : t) : GraphCsr.t =
    let
      val m = Vector.length edges
      val es =
        List.tabulate (m, fn e =>
          let val {src, dst, ...} = Vector.sub (edges, e)
          in (src - 1, dst - 1) end)
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = n,
        edges = es
      }
    end

  (* ---- Public flow, cut, disjoint paths, and connectivity (delegating to GraphFlowInt) ---- *)

  fun maxFlow (Net {n, edges} : t, s : vertex, dst : vertex) : flow_result =
    let
      val () = validateDistinctPair ("AlgNetwork.maxFlow", n, s, dst)
      val out = GraphFlowInt.maxFlowDinic GraphLimits.unlimited {
        nodeCount = n,
        arcs = toFlowArcs edges,
        source = s - 1,
        sink = dst - 1
      }
    in
      {
        source = s,
        sink = dst,
        maxFlow = #maxFlow out,
        edgeFlows = #arcFlows out
      }
    end

  fun minCut (Net {n, edges} : t, s : vertex, dst : vertex) : cut_result =
    let
      val () = validateDistinctPair ("AlgNetwork.minCut", n, s, dst)
      val out = GraphFlowInt.minStCut GraphLimits.unlimited {
        nodeCount = n,
        arcs = toFlowArcs edges,
        source = s - 1,
        sink = dst - 1
      }
    in
      {
        source = s,
        sink = dst,
        cutCapacity = #cutCapacity out,
        sourceSide = List.map (fn u => u + 1) (#sourceSide out),
        sinkSide = List.map (fn u => u + 1) (#sinkSide out),
        cutEdges = #cutArcs out
      }
    end

  (* Decompose a 0-1 integer flow of value k into k simple directed paths s -> dst. *)
  fun decomposeUnitPaths (n : int, unitEdges : edge_spec vector, flows : IntInf.int vector,
                          s : vertex, dst : vertex, k : int) : vertex list list =
    let
      val m = Vector.length unitEdges
      val outAdj = Array.array (n, [] : (vertex * int) list)
      fun fill e =
        if e >= m then ()
        else
          (if IntInf.> (Vector.sub (flows, e), z0) then
             let val {src, dst = d, ...} = Vector.sub (unitEdges, e)
             in Array.update (outAdj, src - 1, (d, e) :: Array.sub (outAdj, src - 1)) end
           else ();
           fill (e + 1))
      val () = fill 0
      val edgeUsed = Array.array (m, false)
      val onStack = Array.array (n, false)

      fun nextUnusedEdge (u : vertex) : (vertex * int) option =
        let
          fun scan [] = (Array.update (outAdj, u - 1, []); NONE)
            | scan ((v, e) :: rest) =
                if Array.sub (edgeUsed, e) then scan rest
                else (Array.update (outAdj, u - 1, rest); Array.update (edgeUsed, e, true); SOME (v, e))
        in
          scan (Array.sub (outAdj, u - 1))
        end

      fun popCycle (target : vertex, stk : vertex list) : vertex list =
        case stk of
          [] => [target]
        | x :: xs =>
            if x = target then target :: xs
            else (Array.update (onStack, x - 1, false); popCycle (target, xs))

      fun extractOne () : vertex list =
        let
          val () = Array.update (onStack, s - 1, true)
          fun walk (cur : vertex, stk : vertex list) : vertex list =
            if cur = dst then
              let val path = List.rev stk
              in
                List.app (fn v => Array.update (onStack, v - 1, false)) path;
                path
              end
            else
              case nextUnusedEdge cur of
                NONE =>
                  (List.app (fn v => Array.update (onStack, v - 1, false)) stk;
                   List.rev stk)
              | SOME (nxt, _) =>
                  if Array.sub (onStack, nxt - 1) then
                    walk (nxt, popCycle (nxt, stk))
                  else
                    (Array.update (onStack, nxt - 1, true);
                     walk (nxt, nxt :: stk))
        in
          walk (s, [s])
        end

      fun loop (i, acc) =
        if i >= k then List.rev acc
        else loop (i + 1, extractOne () :: acc)
    in
      loop (0, [])
    end

  fun edgeDisjointPaths (Net {n, edges} : t, s : vertex, dst : vertex) : vertex list list =
    let
      val () = validateDistinctPair ("AlgNetwork.edgeDisjointPaths", n, s, dst)
      val unitList =
        Vector.foldr (fn ({src, dst = d, capacity = c}, acc) =>
          if src <> d andalso IntInf.> (c, z0) then
            {src = src, dst = d, capacity = z1} :: acc
          else acc) [] edges
      val unitVec = Vector.fromList unitList
      val out = GraphFlowInt.maxFlowDinic GraphLimits.unlimited {
        nodeCount = n,
        arcs = toFlowArcs unitVec,
        source = s - 1,
        sink = dst - 1
      }
      val k = IntInf.toInt (#maxFlow out)
    in
      if k = 0 then []
      else decomposeUnitPaths (n, unitVec, #arcFlows out, s, dst, k)
    end

  fun cmpPair ((a1, b1) : int * int, (a2, b2) : int * int) : order =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  fun uniquePosArcs (edges : edge_spec vector) : (vertex * vertex) list =
    let
      val raw =
        Vector.foldr (fn ({src, dst, capacity = c}, acc) =>
          if src <> dst andalso IntInf.> (c, z0) then (src, dst) :: acc else acc) [] edges
      val sorted = ListSort.sort cmpPair raw
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, p :: acc) =
            if x = p then dedup (rest, p :: acc) else dedup (rest, x :: p :: acc)
    in
      dedup (sorted, [])
    end

  (* Build the 2n-vertex node-splitting unit network:
     v_in = 2*v - 1, v_out = 2*v. *)
  fun buildSplitNetwork (n : int, arcs : (vertex * vertex) list, s : vertex, dst : vertex)
      : edge_spec vector =
    let
      fun addInternal (v, acc) =
        if v > n then acc
        else if v = s orelse v = dst then addInternal (v + 1, acc)
        else addInternal (v + 1, {src = 2 * v - 1, dst = 2 * v, capacity = z1} :: acc)
      val internalArcs = addInternal (1, [])
      val outerArcs =
        List.map (fn (u, v) => {src = 2 * u, dst = 2 * v - 1, capacity = z1}) arcs
    in
      Vector.fromList (internalArcs @ outerArcs)
    end

  fun vertexDisjointPaths (Net {n, edges} : t, s : vertex, dst : vertex) : vertex list list =
    let
      val () = validateDistinctPair ("AlgNetwork.vertexDisjointPaths", n, s, dst)
      val arcs = uniquePosArcs edges
      val splitVec = buildSplitNetwork (n, arcs, s, dst)
      val sOut = 2 * s
      val tIn = 2 * dst - 1
      val out = GraphFlowInt.maxFlowDinic GraphLimits.unlimited {
        nodeCount = 2 * n,
        arcs = toFlowArcs splitVec,
        source = sOut - 1,
        sink = tIn - 1
      }
      val k = IntInf.toInt (#maxFlow out)
    in
      if k = 0 then []
      else
        let
          val splitPaths = decomposeUnitPaths (2 * n, splitVec, #arcFlows out, sOut, tIn, k)
          fun collapsePath (ps : vertex list) : vertex list =
            let
              fun go ([], revAcc) = List.rev revAcc
                | go (x :: rest, revAcc) =
                    let val orig = (x + 1) div 2
                    in
                      case revAcc of
                        prev :: _ => if prev = orig then go (rest, revAcc) else go (rest, orig :: revAcc)
                      | [] => go (rest, [orig])
                    end
            in
              go (ps, [])
            end
        in
          List.map collapsePath splitPaths
        end
    end

  (* Schnorr / Matula theorem: global directed edge connectivity equals
     min_{v in 2..n} min(maxFlow(1, v), maxFlow(v, 1)). *)
  fun edgeConnectivity (Net {n, edges} : t) : IntInf.int =
    if n < 2 then z0
    else
      let
        val flowArcs = toFlowArcs edges
        val outCap = Array.array (n, z0)
        val inCap = Array.array (n, z0)
        val () =
          Vector.app (fn {src, dst, capacity = c} =>
            if src <> dst then
              (Array.update (outCap, src - 1, IntInf.+ (Array.sub (outCap, src - 1), c));
               Array.update (inCap, dst - 1, IntInf.+ (Array.sub (inCap, dst - 1), c)))
            else ()) edges
        fun minDeg (u, best) =
          if u >= n then best
          else
            let val d = IntInf.min (Array.sub (outCap, u), Array.sub (inCap, u))
            in minDeg (u + 1, IntInf.min (best, d)) end
        val upper = minDeg (1, IntInf.min (Array.sub (outCap, 0), Array.sub (inCap, 0)))
      in
        if upper = z0 then z0
        else
          let
            fun loop (v0, best) =
              if v0 >= n orelse best = z0 then best
              else
                let
                  val f1 = #maxFlow (GraphFlowInt.maxFlowDinic GraphLimits.unlimited {
                    nodeCount = n, arcs = flowArcs, source = 0, sink = v0
                  })
                  val b1 = IntInf.min (best, f1)
                in
                  if b1 = z0 then z0
                  else
                    let
                      val f2 = #maxFlow (GraphFlowInt.maxFlowDinic GraphLimits.unlimited {
                        nodeCount = n, arcs = flowArcs, source = v0, sink = 0
                      })
                      val b2 = IntInf.min (b1, f2)
                    in
                      loop (v0 + 1, b2)
                    end
                end
          in
            loop (1, upper)
          end
      end

  (* Exact directed vertex connectivity via Even's algorithm + node-splitting max-flow. *)
  fun vertexConnectivity (Net {n, edges} : t) : int =
    if n < 2 then 0
    else
      let
        val arcs = uniquePosArcs edges
        val mSimple = List.length arcs
      in
        if mSimple = n * (n - 1) then n - 1
        else
          let
            val csr =
              GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Directed,
                nodeCount = n,
                edges = List.map (fn (u, v) => (u - 1, v - 1)) arcs
              }
          in
            if #count (GraphTraverse.sccTarjan (GraphCsr.fullView csr)) > 1 then 0
            else
              let
                val adj = Array.tabulate (n, fn _ => Array.array (n, false))
                val outDeg = Array.array (n, 0)
                val inDeg = Array.array (n, 0)
                val () =
                  List.app (fn (u, v) =>
                    (Array.update (Array.sub (adj, u - 1), v - 1, true);
                     Array.update (outDeg, u - 1, Array.sub (outDeg, u - 1) + 1);
                     Array.update (inDeg, v - 1, Array.sub (inDeg, v - 1) + 1))) arcs
                fun degOf u0 = Int.min (Array.sub (outDeg, u0), Array.sub (inDeg, u0))
                val orderedVerts =
                  Vector.fromList (ListSort.sort (fn (a, b) =>
                    Int.compare (degOf a, degOf b)) (List.tabulate (n, fn i => i)))
                val initBest = degOf (Vector.sub (orderedVerts, 0))

                fun vertexFlow (s : vertex, dst : vertex) : int =
                  let
                    val splitVec = buildSplitNetwork (n, arcs, s, dst)
                    val out = GraphFlowInt.maxFlowDinic GraphLimits.unlimited {
                      nodeCount = 2 * n,
                      arcs = toFlowArcs splitVec,
                      source = 2 * s - 1,
                      sink = 2 * dst - 2
                    }
                  in
                    IntInf.toInt (#maxFlow out)
                  end

                fun loopOuter (i, best) =
                  if i > best orelse i >= n orelse best = 0 then best
                  else
                    let
                      val x0 = Vector.sub (orderedVerts, i)
                      val x = x0 + 1
                      fun loopInner (y0, bAcc) =
                        if y0 >= n orelse bAcc = 0 then bAcc
                        else if y0 = x0 then loopInner (y0 + 1, bAcc)
                        else
                          let
                            val b1 =
                              if not (Array.sub (Array.sub (adj, x0), y0)) then
                                Int.min (bAcc, vertexFlow (x, y0 + 1))
                              else bAcc
                            val b2 =
                              if b1 > 0 andalso not (Array.sub (Array.sub (adj, y0), x0)) then
                                Int.min (b1, vertexFlow (y0 + 1, x))
                              else b1
                          in
                            loopInner (y0 + 1, b2)
                          end
                    in
                      loopOuter (i + 1, loopInner (0, best))
                    end
              in
                loopOuter (0, initBest)
              end
          end
      end

  fun isFeasibleFlow (Net {n, edges} : t, s : vertex, dst : vertex, flows : IntInf.int vector) : bool =
    let
      val oper = "AlgNetwork.isFeasibleFlow"
      val () = validateDistinctPair (oper, n, s, dst)
      val m = Vector.length edges
      val () =
        if Vector.length flows <> m then
          MathError.raiseError
            (MathError.DimensionMismatch, oper,
             "flow vector length " ^ Int.toString (Vector.length flows)
             ^ " does not match edge count " ^ Int.toString m)
        else ()
    in
      GraphFlowInt.isFeasibleFlow {
        nodeCount = n,
        arcs = toFlowArcs edges,
        source = s - 1,
        sink = dst - 1,
        arcFlows = flows
      }
    end
end
