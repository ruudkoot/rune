(* Iterative graph traversals, topological ordering, connectivity, BC/SPQR
   decomposition, Lengauer-Tarjan dominators, O(1) LCA, Eulerian trails, and FAS.

   Implements: GRAPH_TRAVERSE *)
structure GraphTraverse :> GRAPH_TRAVERSE =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type bfs_visitor = {
    discoverVertex : node_id -> unit,
    examineEdge : node_id * node_id * edge_id -> unit,
    treeEdge : node_id * node_id * edge_id -> unit,
    nonTreeEdge : node_id * node_id * edge_id -> unit,
    finishVertex : node_id -> unit
  }

  type dfs_visitor = {
    discoverVertex : node_id -> unit,
    examineEdge : node_id * node_id * edge_id -> unit,
    treeEdge : node_id * node_id * edge_id -> unit,
    backEdge : node_id * node_id * edge_id -> unit,
    forwardOrCrossEdge : node_id * node_id * edge_id -> unit,
    finishVertex : node_id -> unit
  }

  datatype topo_result =
      TopoOrder of node_id list
    | TopoCycle of {nodes : node_id list, edges : edge_id list}

  type component_result = {
    count : int,
    componentOf : int vector,
    components : node_id list vector
  }

  datatype bc_node =
      BlockNode of int
    | CutNode of node_id

  type bc_tree = {
    articulationPoints : node_id list,
    bridges : edge_id list,
    blocks : {nodes : node_id list, edges : edge_id list} vector,
    isArticulation : bool vector,
    treeNodes : bc_node vector,
    treeEdges : (int * int) list
  }

  datatype spqr_kind =
      SNode
    | PNode
    | QNode
    | RNode

  datatype skeleton_edge =
      RealEdge of {edge : edge_id, src : node_id, dst : node_id}
    | VirtualEdge of {target : int, src : node_id, dst : node_id, realEdge : edge_id option}

  type spqr_node = {
    kind : spqr_kind,
    nodes : node_id list,
    edges : skeleton_edge list
  }

  type spqr_tree = {
    treeNodes : spqr_node vector,
    treeEdges : (int * int) list
  }

  type dom_tree = {
    root : node_id,
    idom : node_id option vector,
    reachable : bool vector,
    domChildren : node_id list vector,
    frontier : node_id list vector
  }

  type lca_table = {
    root : node_id,
    n : int,
    first : int array,
    depth : int array,
    tour : int array,
    tourDepth : int array,
    blockSize : int,
    numBlocks : int,
    blockMinIdx : int array,
    stStride : int,
    stLogs : int array,
    stTable : int array
  }

  datatype fas_algorithm =
      FasEadesLinSmyth
    | FasBergerShor

  val defaultBfsVisitor : bfs_visitor = {
    discoverVertex = fn _ => (),
    examineEdge = fn _ => (),
    treeEdge = fn _ => (),
    nonTreeEdge = fn _ => (),
    finishVertex = fn _ => ()
  }

  val defaultDfsVisitor : dfs_visitor = {
    discoverVertex = fn _ => (),
    examineEdge = fn _ => (),
    treeEdge = fn _ => (),
    backEdge = fn _ => (),
    forwardOrCrossEdge = fn _ => (),
    finishVertex = fn _ => ()
  }

  fun checkNodeBounds (n : int, u : node_id) : unit =
    if u < 0 orelse u >= n then
      GraphError.fail (GraphError.InvalidNode,
        "node " ^ Int.toString u ^ " out of range 0.." ^ Int.toString (n - 1))
    else ()

  fun reverseSlice (a : int DynArray.t, lo : int, hi : int) : unit =
    let
      fun loop (i, j) =
        if i >= j then ()
        else
          let
            val xi = DynArray.sub (a, i)
            val xj = DynArray.sub (a, j)
          in
            DynArray.update (a, i, xj);
            DynArray.update (a, j, xi);
            loop (i + 1, j - 1)
          end
    in
      loop (lo, hi)
    end

  fun pushNeighborsRev (vw : GraphCsr.view, u : node_id,
                        nbrNode : int DynArray.t, nbrEdge : int DynArray.t) : int =
    let
      val baseLen = DynArray.length nbrNode
      val () = GraphCsr.viewFoldOut (fn (v, e, ()) =>
        (DynArray.push (nbrNode, v);
         DynArray.push (nbrEdge, e))) () (vw, u)
      val newLen = DynArray.length nbrNode
      val deg = newLen - baseLen
    in
      if deg > 1 then
        (reverseSlice (nbrNode, baseLen, newLen - 1);
         reverseSlice (nbrEdge, baseLen, newLen - 1))
      else ();
      deg
    end

  fun pushInNeighborsRev (vw : GraphCsr.view, u : node_id,
                          nbrNode : int DynArray.t, nbrEdge : int DynArray.t) : int =
    let
      val baseLen = DynArray.length nbrNode
      val () = GraphCsr.viewFoldIn (fn (v, e, ()) =>
        (DynArray.push (nbrNode, v);
         DynArray.push (nbrEdge, e))) () (vw, u)
      val newLen = DynArray.length nbrNode
      val deg = newLen - baseLen
    in
      if deg > 1 then
        (reverseSlice (nbrNode, baseLen, newLen - 1);
         reverseSlice (nbrEdge, baseLen, newLen - 1))
      else ();
      deg
    end

  fun dynPopInt (a : int DynArray.t) : int =
    case DynArray.pop a of
      SOME x => x
    | NONE => raise Fail "GraphTraverse: internal stack underflow"

  fun sortUniqueInts (xs : int list) : int list =
    ListSort.sortUnique Int.compare xs

  fun buildComponentResult (n : int, numComp : int, compOfArr : int array) : component_result =
    let
      val buckets = Array.array (numComp, [])
      fun fill u =
        if u < 0 then ()
        else
          let val c = Array.sub (compOfArr, u)
          in
            if c >= 0 then
              Array.update (buckets, c, u :: Array.sub (buckets, c))
            else ();
            fill (u - 1)
          end
    in
      fill (n - 1);
      {
        count = numComp,
        componentOf = Array.vector compOfArr,
        components = Array.vector buckets
      }
    end

  (* ---- BGL-style BFS & DFS visitors ---- *)

  fun bfsRun (vw : GraphCsr.view, roots : node_id list, allNodes : bool, vis : bfs_visitor) : unit =
    let
      val n = GraphCsr.viewNodeCount vw
      val () = List.app (fn u => checkNodeBounds (n, u)) roots
      val color = Array.array (n, 0) (* 0 = white, 1 = gray, 2 = black *)
      val q = Array.array (n, 0)
      val head = ref 0
      val tail = ref 0

      fun enqueue u =
        (Array.update (color, u, 1);
         #discoverVertex vis u;
         Array.update (q, !tail, u);
         tail := !tail + 1)

      fun drainQueue () =
        if !head >= !tail then ()
        else
          let
            val u = Array.sub (q, !head)
            val () = head := !head + 1
          in
            GraphCsr.viewFoldOut (fn (v, e, ()) =>
              (#examineEdge vis (u, v, e);
               if Array.sub (color, v) = 0 then
                 (#treeEdge vis (u, v, e);
                  enqueue v)
               else
                 #nonTreeEdge vis (u, v, e))) () (vw, u);
            Array.update (color, u, 2);
            #finishVertex vis u;
            drainQueue ()
          end
    in
      List.app (fn r =>
        if GraphCsr.viewHasNode (vw, r) andalso Array.sub (color, r) = 0 then
          (enqueue r; drainQueue ())
        else ()) roots;
      if allNodes then
        let
          fun loop u =
            if u >= n then ()
            else
              (if GraphCsr.viewHasNode (vw, u) andalso Array.sub (color, u) = 0 then
                 (enqueue u; drainQueue ())
               else ();
               loop (u + 1))
        in
          loop 0
        end
      else ()
    end

  fun bfsVisit (vw, roots, vis) = bfsRun (vw, roots, false, vis)
  fun bfsVisitAll (vw, vis) = bfsRun (vw, [], true, vis)

  fun dfsRun (vw : GraphCsr.view, roots : node_id list, allNodes : bool, vis : dfs_visitor) : unit =
    let
      val n = GraphCsr.viewNodeCount vw
      val () = List.app (fn u => checkNodeBounds (n, u)) roots
      val color = Array.array (n, 0) (* 0 = white, 1 = gray, 2 = black *)
      val parentEdge = Array.array (n, ~1)
      val frameNode = Array.array (n, 0)
      val frameRem = Array.array (n, 0)
      val nbrNode = DynArray.new (if n < 64 then 64 else 256, 0)
      val nbrEdge = DynArray.new (if n < 64 then 64 else 256, 0)
      val sp = ref 0

      fun pushFrame u =
        let
          val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
          val idx = !sp
        in
          Array.update (color, u, 1);
          #discoverVertex vis u;
          Array.update (frameNode, idx, u);
          Array.update (frameRem, idx, deg);
          sp := idx + 1
        end

      fun drive () =
        if !sp = 0 then ()
        else
          let
            val top = !sp - 1
            val rem = Array.sub (frameRem, top)
            val u = Array.sub (frameNode, top)
          in
            if rem = 0 then
              (sp := top;
               Array.update (color, u, 2);
               #finishVertex vis u;
               drive ())
            else
              let
                val v = dynPopInt nbrNode
                val e = dynPopInt nbrEdge
                val () = Array.update (frameRem, top, rem - 1)
                val skipParent =
                  e = Array.sub (parentEdge, u)
                  andalso not (GraphCsr.viewEdgeDirected (vw, e))
              in
                if skipParent then drive ()
                else
                  let
                    val () = #examineEdge vis (u, v, e)
                    val cv = Array.sub (color, v)
                  in
                    if cv = 0 then
                      (#treeEdge vis (u, v, e);
                       if not (GraphCsr.viewEdgeDirected (vw, e)) then
                         Array.update (parentEdge, v, e)
                       else
                         Array.update (parentEdge, v, ~1);
                       pushFrame v;
                       drive ())
                    else if cv = 1 then
                      (#backEdge vis (u, v, e);
                       drive ())
                    else
                      (#forwardOrCrossEdge vis (u, v, e);
                       drive ())
                  end
              end
          end
    in
      List.app (fn r =>
        if GraphCsr.viewHasNode (vw, r) andalso Array.sub (color, r) = 0 then
          (Array.update (parentEdge, r, ~1);
           pushFrame r;
           drive ())
        else ()) roots;
      if allNodes then
        let
          fun loop u =
            if u >= n then ()
            else
              (if GraphCsr.viewHasNode (vw, u) andalso Array.sub (color, u) = 0 then
                 (Array.update (parentEdge, u, ~1);
                  pushFrame u;
                  drive ())
               else ();
               loop (u + 1))
        in
          loop 0
        end
      else ()
    end

  fun dfsVisit (vw, roots, vis) = dfsRun (vw, roots, false, vis)
  fun dfsVisitAll (vw, vis) = dfsRun (vw, [], true, vis)

  (* ---- Bidirectional unweighted BFS ---- *)

  fun bidirBfs (vw : GraphCsr.view, src : node_id, dst : node_id)
      : {nodes : node_id list, edges : edge_id list} option =
    let
      val n = GraphCsr.viewNodeCount vw
      val () = checkNodeBounds (n, src)
      val () = checkNodeBounds (n, dst)
    in
      if not (GraphCsr.viewHasNode (vw, src)) orelse not (GraphCsr.viewHasNode (vw, dst)) then
        NONE
      else if src = dst then
        SOME {nodes = [src], edges = []}
      else
        let
          val fwdDist = Array.array (n, ~1)
          val fwdParent = Array.array (n, ~1)
          val fwdEdge = Array.array (n, ~1)
          val bwdDist = Array.array (n, ~1)
          val bwdChild = Array.array (n, ~1)
          val bwdEdge = Array.array (n, ~1)
          val qFwd = ref (DynArray.new (16, 0))
          val qBwd = ref (DynArray.new (16, 0))
          val () =
            (Array.update (fwdDist, src, 0);
             DynArray.push (!qFwd, src);
             Array.update (bwdDist, dst, 0);
             DynArray.push (!qBwd, dst))

          val bestLen = ref ~1
          val bestU = ref ~1
          val bestV = ref ~1
          val bestE = ref ~1

          fun recordMeeting (totalLen, u, v, e) =
            if !bestLen = ~1 orelse totalLen < !bestLen then
              (bestLen := totalLen; bestU := u; bestV := v; bestE := e)
            else ()

          fun expandFwd () =
            let
              val cur = !qFwd
              val len = DynArray.length cur
              val next = DynArray.new (if len < 16 then 16 else len * 2, 0)
              fun loop i =
                if i >= len then ()
                else
                  let
                    val u = DynArray.sub (cur, i)
                    val du = Array.sub (fwdDist, u)
                  in
                    GraphCsr.viewFoldOut (fn (v, e, ()) =>
                      let
                        val bv = Array.sub (bwdDist, v)
                      in
                        if bv >= 0 then
                          recordMeeting (du + 1 + bv, u, v, e)
                        else ();
                        if Array.sub (fwdDist, v) = ~1 then
                          (Array.update (fwdDist, v, du + 1);
                           Array.update (fwdParent, v, u);
                           Array.update (fwdEdge, v, e);
                           DynArray.push (next, v))
                        else ()
                      end) () (vw, u);
                    loop (i + 1)
                  end
            in
              loop 0;
              qFwd := next
            end

          fun expandBwd () =
            let
              val cur = !qBwd
              val len = DynArray.length cur
              val next = DynArray.new (if len < 16 then 16 else len * 2, 0)
              fun loop i =
                if i >= len then ()
                else
                  let
                    val v = DynArray.sub (cur, i)
                    val dv = Array.sub (bwdDist, v)
                  in
                    GraphCsr.viewFoldIn (fn (u, e, ()) =>
                      let
                        val fu = Array.sub (fwdDist, u)
                      in
                        if fu >= 0 then
                          recordMeeting (fu + 1 + dv, u, v, e)
                        else ();
                        if Array.sub (bwdDist, u) = ~1 then
                          (Array.update (bwdDist, u, dv + 1);
                           Array.update (bwdChild, u, v);
                           Array.update (bwdEdge, u, e);
                           DynArray.push (next, u))
                        else ()
                      end) () (vw, v);
                    loop (i + 1)
                  end
            in
              loop 0;
              qBwd := next
            end

          fun search () =
            if !bestLen >= 0 then ()
            else if DynArray.length (!qFwd) = 0 orelse DynArray.length (!qBwd) = 0 then ()
            else
              (if DynArray.length (!qFwd) <= DynArray.length (!qBwd) then expandFwd ()
               else expandBwd ();
               search ())

          val () = search ()
        in
          if !bestLen < 0 then NONE
          else
            let
              fun buildPrefix (u, nAcc, eAcc) =
                if u = src then (u :: nAcc, eAcc)
                else
                  buildPrefix (Array.sub (fwdParent, u),
                    u :: nAcc,
                    Array.sub (fwdEdge, u) :: eAcc)

              fun buildSuffix (v, nAcc, eAcc) =
                if v = dst then (List.rev (v :: nAcc), List.rev eAcc)
                else
                  buildSuffix (Array.sub (bwdChild, v),
                    v :: nAcc,
                    Array.sub (bwdEdge, v) :: eAcc)

              val (prefNodes, prefEdges) = buildPrefix (!bestU, [], [])
              val (sufNodes, sufEdges) = buildSuffix (!bestV, [], [])
            in
              SOME {
                nodes = prefNodes @ sufNodes,
                edges = prefEdges @ (!bestE :: sufEdges)
              }
            end
        end
    end

  (* ---- Topological sort (Kahn & DFS) + witness cycle ---- *)

  fun ensureDirectedView (fnName : string, vw : GraphCsr.view) : unit =
    case GraphCsr.viewDirection vw of
      GraphCsr.Undirected =>
        GraphError.fail (GraphError.InvalidArgument, fnName ^ ": requires a directed graph")
    | GraphCsr.Directed => ()
    | GraphCsr.Mixed =>
        let
          val n = GraphCsr.viewNodeCount vw
          fun scanU u =
            if u >= n then ()
            else if not (GraphCsr.viewHasNode (vw, u)) then scanU (u + 1)
            else
              (GraphCsr.viewFoldOut (fn (_, e, ()) =>
                 if not (GraphCsr.viewEdgeDirected (vw, e)) then
                   GraphError.fail (GraphError.InvalidArgument,
                     fnName ^ ": undirected edge in Mixed view")
                 else ()) () (vw, u);
               scanU (u + 1))
        in
          scanU 0
        end

  fun findDirectedCycle (vw : GraphCsr.view, n : int) : {nodes : node_id list, edges : edge_id list} =
    let
      val color = Array.array (n, 0)
      val parentNode = Array.array (n, ~1)
      val parentEdge = Array.array (n, ~1)
      val frameNode = Array.array (n, 0)
      val frameRem = Array.array (n, 0)
      val nbrNode = DynArray.new (64, 0)
      val nbrEdge = DynArray.new (64, 0)
      val sp = ref 0

      fun extractCycle (u, v, backE) =
        let
          fun climb (cur, ns, es) =
            if cur = v then {nodes = cur :: ns, edges = es}
            else
              climb (Array.sub (parentNode, cur),
                cur :: ns,
                Array.sub (parentEdge, cur) :: es)
        in
          if u = v then {nodes = [u], edges = [backE]}
          else climb (u, [], [backE])
        end

      fun dfs () =
        if !sp = 0 then NONE
        else
          let
            val top = !sp - 1
            val rem = Array.sub (frameRem, top)
            val u = Array.sub (frameNode, top)
          in
            if rem = 0 then
              (sp := top;
               Array.update (color, u, 2);
               dfs ())
            else
              let
                val v = dynPopInt nbrNode
                val e = dynPopInt nbrEdge
                val () = Array.update (frameRem, top, rem - 1)
                val cv = Array.sub (color, v)
              in
                if cv = 1 then SOME (extractCycle (u, v, e))
                else if cv = 0 then
                  let
                    val deg = pushNeighborsRev (vw, v, nbrNode, nbrEdge)
                    val idx = !sp
                  in
                    Array.update (color, v, 1);
                    Array.update (parentNode, v, u);
                    Array.update (parentEdge, v, e);
                    Array.update (frameNode, idx, v);
                    Array.update (frameRem, idx, deg);
                    sp := idx + 1;
                    dfs ()
                  end
                else dfs ()
              end
          end

      fun loopStart u =
        if u >= n then {nodes = [], edges = []}
        else if GraphCsr.viewHasNode (vw, u) andalso Array.sub (color, u) = 0 then
          let
            val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
          in
            Array.update (color, u, 1);
            Array.update (parentNode, u, ~1);
            Array.update (parentEdge, u, ~1);
            Array.update (frameNode, 0, u);
            Array.update (frameRem, 0, deg);
            sp := 1;
            case dfs () of
              SOME cyc => cyc
            | NONE => loopStart (u + 1)
          end
        else loopStart (u + 1)
    in
      loopStart 0
    end

  fun topoSort (vw : GraphCsr.view) : topo_result =
    let
      val () = ensureDirectedView ("topoSort", vw)
      val n = GraphCsr.viewNodeCount vw
      val inDeg = Array.array (n, 0)
      val visCount = ref 0
      fun initU u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (visCount := !visCount + 1;
              GraphCsr.viewFoldOut (fn (v, _, ()) =>
                Array.update (inDeg, v, Array.sub (inDeg, v) + 1)) () (vw, u))
           else ();
           initU (u + 1))
      val () = initU 0
      val pq = PriorityQueue.new Int.compare
      fun seed u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) andalso Array.sub (inDeg, u) = 0 then
             PriorityQueue.push (pq, u)
           else ();
           seed (u + 1))
      val () = seed 0

      fun kahn (popped, acc) =
        case PriorityQueue.pop pq of
          NONE => (popped, acc)
        | SOME u =>
            (GraphCsr.viewFoldOut (fn (v, _, ()) =>
               let val d = Array.sub (inDeg, v) - 1
               in
                 Array.update (inDeg, v, d);
                 if d = 0 then PriorityQueue.push (pq, v) else ()
               end) () (vw, u);
             kahn (popped + 1, u :: acc))

      val (popped, ordRev) = kahn (0, [])
    in
      if popped = !visCount then TopoOrder (List.rev ordRev)
      else TopoCycle (findDirectedCycle (vw, n))
    end

  fun topoSortDfs (vw : GraphCsr.view) : topo_result =
    let
      val () = ensureDirectedView ("topoSortDfs", vw)
      val n = GraphCsr.viewNodeCount vw
      val color = Array.array (n, 0)
      val parentNode = Array.array (n, ~1)
      val parentEdge = Array.array (n, ~1)
      val frameNode = Array.array (n, 0)
      val frameRem = Array.array (n, 0)
      val nbrNode = DynArray.new (64, 0)
      val nbrEdge = DynArray.new (64, 0)
      val sp = ref 0
      val order = ref []

      fun extractCycle (u, v, backE) =
        let
          fun climb (cur, ns, es) =
            if cur = v then {nodes = cur :: ns, edges = es}
            else
              climb (Array.sub (parentNode, cur),
                cur :: ns,
                Array.sub (parentEdge, cur) :: es)
        in
          if u = v then {nodes = [u], edges = [backE]}
          else climb (u, [], [backE])
        end

      fun dfs () =
        if !sp = 0 then NONE
        else
          let
            val top = !sp - 1
            val rem = Array.sub (frameRem, top)
            val u = Array.sub (frameNode, top)
          in
            if rem = 0 then
              (sp := top;
               Array.update (color, u, 2);
               order := u :: !order;
               dfs ())
            else
              let
                val v = dynPopInt nbrNode
                val e = dynPopInt nbrEdge
                val () = Array.update (frameRem, top, rem - 1)
                val cv = Array.sub (color, v)
              in
                if cv = 1 then SOME (extractCycle (u, v, e))
                else if cv = 0 then
                  let
                    val deg = pushNeighborsRev (vw, v, nbrNode, nbrEdge)
                    val idx = !sp
                  in
                    Array.update (color, v, 1);
                    Array.update (parentNode, v, u);
                    Array.update (parentEdge, v, e);
                    Array.update (frameNode, idx, v);
                    Array.update (frameRem, idx, deg);
                    sp := idx + 1;
                    dfs ()
                  end
                else dfs ()
              end
          end

      fun loopStart u =
        if u >= n then TopoOrder (!order)
        else if GraphCsr.viewHasNode (vw, u) andalso Array.sub (color, u) = 0 then
          let
            val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
          in
            Array.update (color, u, 1);
            Array.update (parentNode, u, ~1);
            Array.update (parentEdge, u, ~1);
            Array.update (frameNode, 0, u);
            Array.update (frameRem, 0, deg);
            sp := 1;
            case dfs () of
              SOME cyc => TopoCycle cyc
            | NONE => loopStart (u + 1)
          end
        else loopStart (u + 1)
    in
      loopStart 0
    end

  (* ---- SCC (Tarjan & Kosaraju), WCC, 2-Edge-Connected ---- *)

  fun sccTarjan (vw : GraphCsr.view) : component_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val disc = Array.array (n, ~1)
      val low = Array.array (n, 0)
      val onStack = Array.array (n, false)
      val compOf = Array.array (n, ~1)
      val tStack = Array.array (n, 0)
      val tTop = ref 0
      val frameNode = Array.array (n, 0)
      val frameRem = Array.array (n, 0)
      val nbrNode = DynArray.new (64, 0)
      val nbrEdge = DynArray.new (64, 0)
      val sp = ref 0
      val timer = ref 0
      val numComp = ref 0

      fun enter u =
        let
          val t = !timer
          val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
          val fIdx = !sp
          val sIdx = !tTop
        in
          timer := t + 1;
          Array.update (disc, u, t);
          Array.update (low, u, t);
          Array.update (onStack, u, true);
          Array.update (tStack, sIdx, u);
          tTop := sIdx + 1;
          Array.update (frameNode, fIdx, u);
          Array.update (frameRem, fIdx, deg);
          sp := fIdx + 1
        end

      fun popScc (root, cid) =
        let
          val top = !tTop - 1
          val w = Array.sub (tStack, top)
        in
          tTop := top;
          Array.update (onStack, w, false);
          Array.update (compOf, w, cid);
          if w = root then () else popScc (root, cid)
        end

      fun drive () =
        if !sp = 0 then ()
        else
          let
            val top = !sp - 1
            val rem = Array.sub (frameRem, top)
            val u = Array.sub (frameNode, top)
          in
            if rem = 0 then
              let
                val () = sp := top
                val () =
                  if Array.sub (low, u) = Array.sub (disc, u) then
                    let val cid = !numComp
                    in numComp := cid + 1; popScc (u, cid) end
                  else ()
                val () =
                  if !sp > 0 then
                    let
                      val p = Array.sub (frameNode, !sp - 1)
                      val lu = Array.sub (low, u)
                    in
                      if lu < Array.sub (low, p) then Array.update (low, p, lu) else ()
                    end
                  else ()
              in
                drive ()
              end
            else
              let
                val v = dynPopInt nbrNode
                val _ = dynPopInt nbrEdge
                val () = Array.update (frameRem, top, rem - 1)
                val dv = Array.sub (disc, v)
              in
                if dv = ~1 then (enter v; drive ())
                else
                  (if Array.sub (onStack, v) andalso dv < Array.sub (low, u) then
                     Array.update (low, u, dv)
                   else ();
                   drive ())
              end
          end

      fun loopStart u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) andalso Array.sub (disc, u) = ~1 then
             (enter u; drive ())
           else ();
           loopStart (u + 1))
    in
      loopStart 0;
      buildComponentResult (n, !numComp, compOf)
    end

  fun sccKosaraju (vw : GraphCsr.view) : component_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val visited = Array.array (n, false)
      val finishOrder = Array.array (n, 0)
      val fLen = ref 0
      val frameNode = Array.array (n, 0)
      val frameRem = Array.array (n, 0)
      val nbrNode = DynArray.new (64, 0)
      val nbrEdge = DynArray.new (64, 0)
      val sp = ref 0

      fun pushPass1 u =
        let
          val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
          val idx = !sp
        in
          Array.update (visited, u, true);
          Array.update (frameNode, idx, u);
          Array.update (frameRem, idx, deg);
          sp := idx + 1
        end

      fun drivePass1 () =
        if !sp = 0 then ()
        else
          let
            val top = !sp - 1
            val rem = Array.sub (frameRem, top)
            val u = Array.sub (frameNode, top)
          in
            if rem = 0 then
              (sp := top;
               Array.update (finishOrder, !fLen, u);
               fLen := !fLen + 1;
               drivePass1 ())
            else
              let
                val v = dynPopInt nbrNode
                val _ = dynPopInt nbrEdge
                val () = Array.update (frameRem, top, rem - 1)
              in
                if not (Array.sub (visited, v)) then pushPass1 v else ();
                drivePass1 ()
              end
          end

      fun loopPass1 u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) andalso not (Array.sub (visited, u)) then
             (pushPass1 u; drivePass1 ())
           else ();
           loopPass1 (u + 1))

      val () = loopPass1 0

      val compOf = Array.array (n, ~1)
      val numComp = ref 0
      val q = Array.array (n, 0)

      fun runBfsIn (start, cid) =
        let
          val head = ref 0
          val tail = ref 1
          val () =
            (Array.update (compOf, start, cid);
             Array.update (q, 0, start))
          fun drain () =
            if !head >= !tail then ()
            else
              let
                val u = Array.sub (q, !head)
                val () = head := !head + 1
              in
                GraphCsr.viewFoldIn (fn (v, _, ()) =>
                  if Array.sub (compOf, v) = ~1 then
                    (Array.update (compOf, v, cid);
                     Array.update (q, !tail, v);
                     tail := !tail + 1)
                  else ()) () (vw, u);
                drain ()
              end
        in
          drain ()
        end

      fun loopPass2 i =
        if i < 0 then ()
        else
          let val u = Array.sub (finishOrder, i)
          in
            if Array.sub (compOf, u) = ~1 then
              let val cid = !numComp
              in numComp := cid + 1; runBfsIn (u, cid) end
            else ();
            loopPass2 (i - 1)
          end

      val () = loopPass2 (!fLen - 1)

      (* Reverse component IDs to match reverse topological sink-first order. *)
      val totalC = !numComp
      fun flipIds u =
        if u >= n then ()
        else
          let val c = Array.sub (compOf, u)
          in
            if c >= 0 then Array.update (compOf, u, totalC - 1 - c) else ();
            flipIds (u + 1)
          end
    in
      flipIds 0;
      buildComponentResult (n, totalC, compOf)
    end

  fun wcc (vw : GraphCsr.view) : component_result =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val compOf = Array.array (n, ~1)
      val q = Array.array (n, 0)
      val numComp = ref 0

      fun bfs (start, cid) =
        let
          val head = ref 0
          val tail = ref 1
          val () =
            (Array.update (compOf, start, cid);
             Array.update (q, 0, start))
          fun drain () =
            if !head >= !tail then ()
            else
              let
                val u = Array.sub (q, !head)
                val () = head := !head + 1
              in
                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                  if Array.sub (compOf, v) = ~1 then
                    (Array.update (compOf, v, cid);
                     Array.update (q, !tail, v);
                     tail := !tail + 1)
                  else ()) () (uvw, u);
                drain ()
              end
        in
          drain ()
        end

      fun loop u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (uvw, u) andalso Array.sub (compOf, u) = ~1 then
             let val cid = !numComp
             in numComp := cid + 1; bfs (u, cid) end
           else ();
           loop (u + 1))
    in
      loop 0;
      buildComponentResult (n, !numComp, compOf)
    end

  fun twoEdgeConnected (vw : GraphCsr.view) : {bridges : edge_id list, components : component_result} =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val (bridgesRaw, numComp, compOf) =
        let
          val disc = Array.array (n, ~1)
          val low = Array.array (n, 0)
          val parentEdge = Array.array (n, ~1)
          val vStack = Array.array (n, 0)
          val vTop = ref 0
          val compOf = Array.array (n, ~1)
          val numComp = ref 0
          val bridgesRef = ref []
          val frameNode = Array.array (n, 0)
          val frameRem = Array.array (n, 0)
          val nbrNode = DynArray.new (64, 0)
          val nbrEdge = DynArray.new (64, 0)
          val sp = ref 0
          val timer = ref 0

          fun enter (u, pe) =
            let
              val t = !timer
              val deg = pushNeighborsRev (uvw, u, nbrNode, nbrEdge)
              val fIdx = !sp
              val sIdx = !vTop
            in
              timer := t + 1;
              Array.update (disc, u, t);
              Array.update (low, u, t);
              Array.update (parentEdge, u, pe);
              Array.update (vStack, sIdx, u);
              vTop := sIdx + 1;
              Array.update (frameNode, fIdx, u);
              Array.update (frameRem, fIdx, deg);
              sp := fIdx + 1
            end

          fun pop2Ecc (root, cid) =
            let
              val top = !vTop - 1
              val w = Array.sub (vStack, top)
            in
              vTop := top;
              Array.update (compOf, w, cid);
              if w = root then () else pop2Ecc (root, cid)
            end

          fun drive () =
            if !sp = 0 then ()
            else
              let
                val top = !sp - 1
                val rem = Array.sub (frameRem, top)
                val u = Array.sub (frameNode, top)
              in
                if rem = 0 then
                  let
                    val () = sp := top
                    val pe = Array.sub (parentEdge, u)
                  in
                    if Array.sub (low, u) = Array.sub (disc, u) then
                      let val cid = !numComp
                      in
                        numComp := cid + 1;
                        pop2Ecc (u, cid);
                        if pe >= 0 then bridgesRef := pe :: !bridgesRef else ()
                      end
                    else ();
                    if !sp > 0 then
                      let
                        val p = Array.sub (frameNode, !sp - 1)
                        val lu = Array.sub (low, u)
                      in
                        if lu < Array.sub (low, p) then Array.update (low, p, lu) else ()
                      end
                    else ();
                    drive ()
                  end
                else
                  let
                    val v = dynPopInt nbrNode
                    val e = dynPopInt nbrEdge
                    val () = Array.update (frameRem, top, rem - 1)
                  in
                    if e = Array.sub (parentEdge, u) then
                      drive ()
                    else
                      let val dv = Array.sub (disc, v)
                      in
                        if dv = ~1 then
                          (enter (v, e); drive ())
                        else
                          (if dv < Array.sub (low, u) then Array.update (low, u, dv) else ();
                           drive ())
                      end
                  end
              end

          fun loop u =
            if u >= n then ()
            else
              (if GraphCsr.viewHasNode (uvw, u) andalso Array.sub (disc, u) = ~1 then
                 (enter (u, ~1); drive ())
               else ();
               loop (u + 1))
        in
          loop 0;
          (!bridgesRef, !numComp, compOf)
        end
    in
      {
        bridges = sortUniqueInts bridgesRaw,
        components = buildComponentResult (n, numComp, compOf)
      }
    end

  (* ---- Biconnected components & Block-Cut tree ---- *)

  fun bcTree (vw : GraphCsr.view) : bc_tree =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val (blocksVec, bridgesRaw, isArt) =
        let
          val disc = Array.array (n, ~1)
          val low = Array.array (n, 0)
          val parentEdge = Array.array (n, ~1)
          val childCount = Array.array (n, 0)
          val isArt = Array.array (n, false)
          val seenLoop =
            if GraphCsr.hasSelfLoops (GraphCsr.viewBase vw) then SOME (Array.array (m, false))
            else NONE
          val eStack = Array.array (m, 0)
          val eTop = ref 0
          val blocksDyn = DynArray.new (32, {nodes = ([] : node_id list), edges = ([] : edge_id list)})
          val bridgesRef = ref []
          val frameNode = Array.array (n, 0)
          val frameRem = Array.array (n, 0)
          val nbrNode = DynArray.new (64, 0)
          val nbrEdge = DynArray.new (64, 0)
          val sp = ref 0
          val timer = ref 0

          fun pushE e =
            (Array.update (eStack, !eTop, e);
             eTop := !eTop + 1)

          fun emitBlockFromStack stopEdge =
            let
              fun popEdges (es, ns) =
                let
                  val top = !eTop - 1
                  val e = Array.sub (eStack, top)
                  val () = eTop := top
                  val (a, b) = GraphCsr.viewEdgeEndpoints (uvw, e)
                  val es' = e :: es
                  val ns' = a :: b :: ns
                in
                  if e = stopEdge then (es', ns') else popEdges (es', ns')
                end
              val (es, ns) = popEdges ([], [])
              val esSorted = sortUniqueInts es
              val nsSorted = sortUniqueInts ns
            in
              if length esSorted = 1 then
                let val e0 = hd esSorted
                    val (a, b) = GraphCsr.viewEdgeEndpoints (uvw, e0)
                in
                  if a <> b then bridgesRef := e0 :: !bridgesRef else ()
                end
              else ();
              DynArray.push (blocksDyn, {nodes = nsSorted, edges = esSorted})
            end

          fun enter (u, pe) =
            let
              val t = !timer
              val deg = pushNeighborsRev (uvw, u, nbrNode, nbrEdge)
              val fIdx = !sp
            in
              timer := t + 1;
              Array.update (disc, u, t);
              Array.update (low, u, t);
              Array.update (parentEdge, u, pe);
              Array.update (frameNode, fIdx, u);
              Array.update (frameRem, fIdx, deg);
              sp := fIdx + 1
            end

          fun drive () =
            if !sp = 0 then ()
            else
              let
                val top = !sp - 1
                val rem = Array.sub (frameRem, top)
                val u = Array.sub (frameNode, top)
              in
                if rem = 0 then
                  let
                    val () = sp := top
                    val pe = Array.sub (parentEdge, u)
                  in
                    if !sp = 0 then
                      (if Array.sub (childCount, u) >= 2 then
                         Array.update (isArt, u, true)
                       else ();
                       if Array.sub (childCount, u) = 0 then
                         let val hasAnyEdge = ref false
                         in
                           GraphCsr.viewFoldOut (fn _ => hasAnyEdge := true) () (uvw, u);
                           if not (!hasAnyEdge) then
                             DynArray.push (blocksDyn, {nodes = [u], edges = []})
                           else ()
                         end
                       else ())
                    else
                      let
                        val p = Array.sub (frameNode, !sp - 1)
                        val lu = Array.sub (low, u)
                        val dp = Array.sub (disc, p)
                      in
                        if lu < Array.sub (low, p) then Array.update (low, p, lu) else ();
                        if lu >= dp then
                          (if !sp > 1 then
                             Array.update (isArt, p, true)
                           else ();
                           emitBlockFromStack pe)
                        else ()
                      end;
                    drive ()
                  end
                else
                  let
                    val v = dynPopInt nbrNode
                    val e = dynPopInt nbrEdge
                    val () = Array.update (frameRem, top, rem - 1)
                  in
                    if u = v then
                      (case seenLoop of
                         SOME sl =>
                           if not (Array.sub (sl, e)) then
                             (Array.update (sl, e, true);
                              DynArray.push (blocksDyn, {nodes = [u], edges = [e]}))
                           else ()
                       | NONE => ();
                       drive ())
                    else if e = Array.sub (parentEdge, u) then
                      drive ()
                    else
                      let val dv = Array.sub (disc, v)
                      in
                        if dv = ~1 then
                          (Array.update (childCount, u, Array.sub (childCount, u) + 1);
                           pushE e;
                           enter (v, e);
                           drive ())
                        else
                          (if dv < Array.sub (disc, u) then
                             (pushE e;
                              if dv < Array.sub (low, u) then Array.update (low, u, dv) else ())
                           else ();
                           drive ())
                      end
                  end
              end

          fun loop u =
            if u >= n then ()
            else
              (if GraphCsr.viewHasNode (uvw, u) andalso Array.sub (disc, u) = ~1 then
                 (enter (u, ~1); drive ())
               else ();
               loop (u + 1))

          val () = loop 0
        in
          (DynArray.toVector blocksDyn, !bridgesRef, isArt)
        end
      val numBlocks = Vector.length blocksVec

      fun collectArts (u, acc) =
        if u < 0 then acc
        else if Array.sub (isArt, u) then collectArts (u - 1, u :: acc)
        else collectArts (u - 1, acc)
      val arts = collectArts (n - 1, [])
      val numArts = length arts

      val artToTreeIdx = Array.array (n, ~1)
      val treeNodesDyn = DynArray.new (numBlocks + numArts, BlockNode 0)
      val () =
        let
          fun addBlocks b =
            if b >= numBlocks then ()
            else (DynArray.push (treeNodesDyn, BlockNode b); addBlocks (b + 1))
          fun addCuts ([], _) = ()
            | addCuts (u :: us, idx) =
                (Array.update (artToTreeIdx, u, idx);
                 DynArray.push (treeNodesDyn, CutNode u);
                 addCuts (us, idx + 1))
        in
          addBlocks 0;
          addCuts (arts, numBlocks)
        end

      val treeEdgesDyn = DynArray.new (numBlocks + numArts, (0, 0))
      val () =
        let
          fun scanBlock b =
            if b >= numBlocks then ()
            else
              let val {nodes, ...} = Vector.sub (blocksVec, b)
              in
                List.app (fn u =>
                  let val ci = Array.sub (artToTreeIdx, u)
                  in if ci >= 0 then DynArray.push (treeEdgesDyn, (b, ci)) else () end) nodes;
                scanBlock (b + 1)
              end
        in
          scanBlock 0
        end
    in
      {
        articulationPoints = arts,
        bridges = sortUniqueInts bridgesRaw,
        blocks = blocksVec,
        isArticulation = Array.vector isArt,
        treeNodes = DynArray.toVector treeNodesDyn,
        treeEdges = DynArray.toList treeEdgesDyn
      }
    end

  (* ---- SPQR Tree (Gutwenger-Mutzel 2001) on biconnected blocks ---- *)

  fun spqrBlock (vw : GraphCsr.view, blockNodes : node_id list, blockEdges : edge_id list) : spqr_tree =
    let
      val k = length blockNodes
      val m = length blockEdges
    in
      if m = 1 then
        let
          val e0 = hd blockEdges
          val (s, d) = GraphCsr.viewEdgeEndpoints (vw, e0)
          val qn = {
            kind = QNode,
            nodes = blockNodes,
            edges = [RealEdge {edge = e0, src = s, dst = d}]
          }
        in
          {treeNodes = Vector.fromList [qn], treeEdges = []}
        end
      else if m = 2 then
        let
          val e0 = hd blockEdges
          val e1 = hd (tl blockEdges)
          val (s0, d0) = GraphCsr.viewEdgeEndpoints (vw, e0)
          val (s1, d1) = GraphCsr.viewEdgeEndpoints (vw, e1)
          val pn = {
            kind = PNode,
            nodes = blockNodes,
            edges = [
              VirtualEdge {target = 1, src = s0, dst = d0, realEdge = SOME e0},
              VirtualEdge {target = 2, src = s1, dst = d1, realEdge = SOME e1}
            ]
          }
          val q0 = {
            kind = QNode,
            nodes = sortUniqueInts [s0, d0],
            edges = [
              RealEdge {edge = e0, src = s0, dst = d0},
              VirtualEdge {target = 0, src = s0, dst = d0, realEdge = NONE}
            ]
          }
          val q1 = {
            kind = QNode,
            nodes = sortUniqueInts [s1, d1],
            edges = [
              RealEdge {edge = e1, src = s1, dst = d1},
              VirtualEdge {target = 0, src = s1, dst = d1, realEdge = NONE}
            ]
          }
        in
          {treeNodes = Vector.fromList [pn, q0, q1], treeEdges = [(0, 1), (0, 2)]}
        end
      else
        (* m >= 3: Gutwenger-Mutzel decomposition *)
        let
          val nGlobal = GraphCsr.viewNodeCount vw
          val globalToLocal = Array.array (nGlobal, ~1)
          val localToGlobal = Vector.fromList blockNodes
          val () =
            let
              fun assign (_, []) = ()
                | assign (i, g :: gs) = (Array.update (globalToLocal, g, i); assign (i + 1, gs))
            in
              assign (0, blockNodes)
            end

          (* Step 1: Collect edges and group parallel edges *)
          datatype raw_edge =
              RawReal of {eid : edge_id, u : int, v : int}
            | RawVirt of {u : int, v : int, comp : int}

          val rawList = List.map (fn eid =>
            let
              val (gs, gd) = GraphCsr.viewEdgeEndpoints (vw, eid)
              val lu = Array.sub (globalToLocal, gs)
              val lv = Array.sub (globalToLocal, gd)
            in
              if lu <= lv then (lu, lv, eid) else (lv, lu, eid)
            end) blockEdges

          val sortedRaw = ListSort.sort (fn ((u1, v1, e1), (u2, v2, e2)) =>
            case Int.compare (u1, u2) of
              EQUAL =>
                (case Int.compare (v1, v2) of
                   EQUAL => Int.compare (e1, e2)
                 | ord => ord)
            | ord => ord) rawList

          (* Component storage for split components during pathSearch & parallel-split.
             Each component has a kind tag (0 = S, 1 = P, 2 = R) and a list of internal edge indices
             in `allEdges`! *)
          datatype bag_edge =
              BagReal of {eid : edge_id, u : int, v : int}
            | BagVirt of {id : int, u : int, v : int, peerComp : int ref}

          val bags : (int * bag_edge list) DynArray.t = DynArray.new (m, (0, []))
          val bagAlive = DynArray.new (m, true)

          fun addBag (kindTag : int, es : bag_edge list) : int =
            let val id = DynArray.length bags
            in
              DynArray.push (bags, (kindTag, es));
              DynArray.push (bagAlive, true);
              id
            end

          (* Working edges in simplified graph B': each edge has (u, v, bagEdgeRef) *)
          val simpleU = DynArray.new (m, 0)
          val simpleV = DynArray.new (m, 0)
          val simpleEdge : bag_edge DynArray.t = DynArray.new (m, BagReal {eid = 0, u = 0, v = 0})
          val nextVirtId = ref 0
          fun freshVirtId () = let val id = !nextVirtId in nextVirtId := id + 1; id end

          fun groupParallel ([], curGroup) = flushGroup curGroup
            | groupParallel ((u, v, eid) :: rest, NONE) =
                groupParallel (rest, SOME (u, v, [eid]))
            | groupParallel ((u, v, eid) :: rest, SOME (gu, gv, eids)) =
                if u = gu andalso v = gv then
                  groupParallel (rest, SOME (gu, gv, eid :: eids))
                else
                  (flushGroup (SOME (gu, gv, eids));
                   groupParallel (rest, SOME (u, v, [eid])))
          and flushGroup NONE = ()
            | flushGroup (SOME (u, v, [eid])) =
                (DynArray.push (simpleU, u);
                 DynArray.push (simpleV, v);
                 DynArray.push (simpleEdge, BagReal {eid = eid, u = u, v = v}))
            | flushGroup (SOME (u, v, eids)) =
                let
                  val vid = freshVirtId ()
                  val pPeer = ref ~1
                  val repPeer = ref ~1
                  val realBagEdges = List.map (fn eid => BagReal {eid = eid, u = u, v = v}) (List.rev eids)
                  val vInP = BagVirt {id = vid, u = u, v = v, peerComp = pPeer}
                  val pBagId = addBag (1, vInP :: realBagEdges)
                  val () = repPeer := pBagId
                in
                  DynArray.push (simpleU, u);
                  DynArray.push (simpleV, v);
                  DynArray.push (simpleEdge, BagVirt {id = vid, u = u, v = v, peerComp = repPeer});
                  (* Note: pPeer will be filled when the remaining single graph attaches or pathSearch finishes *)
                  pPeer := ~1
                end

          val () = groupParallel (sortedRaw, NONE)
          val mSimple = DynArray.length simpleU

          (* Check if B' collapsed to 1 edge (entire block is a single P-node of m parallel edges) *)
          val rootBagOpt =
            if mSimple = 1 then
              (* The single bag in `bags` IS the whole graph without its virtual edge! *)
              let
                val (_, es0) = DynArray.sub (bags, 0)
                val realOnly = List.filter (fn BagReal _ => true | BagVirt _ => false) es0
              in
                DynArray.update (bags, 0, (1, realOnly));
                SOME 0
              end
            else NONE

          val () =
            case rootBagOpt of
              SOME _ => ()
            | NONE =>
                (* Run Gutwenger-Mutzel SplitComponents on simple graph B' (k vertices, mSimple edges) *)
                let
                (* Edge tables can grow as virtual edges are created: max <= 3 * mSimple *)
                val maxE = 3 * mSimple + 8
                val eSrc = Array.array (maxE, 0)
                val eDst = Array.array (maxE, 0)
                val eIsTree = Array.array (maxE, false)
                val eAlive = Array.array (maxE, true)
                val eBagEdge = Array.array (maxE, BagReal {eid = 0, u = 0, v = 0})
                val numE = ref mSimple
                val vDeg = Array.array (k, 0)
                val rawAdj = Array.array (k, [])

                fun initSimple i =
                  if i >= mSimple then ()
                  else
                    let
                      val u = DynArray.sub (simpleU, i)
                      val v = DynArray.sub (simpleV, i)
                    in
                      Array.update (eSrc, i, u);
                      Array.update (eDst, i, v);
                      Array.update (eBagEdge, i, DynArray.sub (simpleEdge, i));
                      Array.update (vDeg, u, Array.sub (vDeg, u) + 1);
                      Array.update (vDeg, v, Array.sub (vDeg, v) + 1);
                      Array.update (rawAdj, u, (v, i) :: Array.sub (rawAdj, u));
                      Array.update (rawAdj, v, (u, i) :: Array.sub (rawAdj, v));
                      initSimple (i + 1)
                    end
                val () = initSimple 0

                (* DFS #1 (iterative): compute num1, nd, lowpt1, lowpt2, parent1, palm direction *)
                val num1 = Array.array (k, 0)
                val low1_1 = Array.array (k, k + 1)
                val low2_1 = Array.array (k, k + 1)
                val nd = Array.array (k, 1)
                val parent1 = Array.array (k, ~1)
                val pEdge1 = Array.array (k, ~1)
                val df1Timer = ref 0
                val fNode = Array.array (k, 0)
                val fRem = Array.array (k, 0)
                val nNbr = DynArray.new (64, 0)
                val nEdge = DynArray.new (64, 0)
                val sp = ref 0

                fun enter1 (u, p, pe) =
                  let
                    val t = !df1Timer + 1
                    val base = DynArray.length nNbr
                    val () = List.app (fn (v, e) =>
                      (DynArray.push (nNbr, v); DynArray.push (nEdge, e))) (List.rev (Array.sub (rawAdj, u)))
                    val deg = DynArray.length nNbr - base
                    val idx = !sp
                  in
                    df1Timer := t;
                    Array.update (num1, u, t);
                    Array.update (low1_1, u, t);
                    Array.update (low2_1, u, t);
                    Array.update (parent1, u, p);
                    Array.update (pEdge1, u, pe);
                    Array.update (fNode, idx, u);
                    Array.update (fRem, idx, deg);
                    sp := idx + 1
                  end

                fun updLow1 (u, cand) =
                  let
                    val l1 = Array.sub (low1_1, u)
                    val l2 = Array.sub (low2_1, u)
                  in
                    if cand < l1 then
                      (Array.update (low2_1, u, l1);
                       Array.update (low1_1, u, cand))
                    else if cand > l1 andalso cand < l2 then
                      Array.update (low2_1, u, cand)
                    else ()
                  end

                fun drive1 () =
                  if !sp = 0 then ()
                  else
                    let
                      val top = !sp - 1
                      val rem = Array.sub (fRem, top)
                      val u = Array.sub (fNode, top)
                    in
                      if rem = 0 then
                        let
                          val () = sp := top
                          val p = Array.sub (parent1, u)
                        in
                          if p >= 0 then
                            (Array.update (nd, p, Array.sub (nd, p) + Array.sub (nd, u));
                             updLow1 (p, Array.sub (low1_1, u));
                             updLow1 (p, Array.sub (low2_1, u)))
                          else ();
                          drive1 ()
                        end
                      else
                        let
                          val v = dynPopInt nNbr
                          val e = dynPopInt nEdge
                          val () = Array.update (fRem, top, rem - 1)
                        in
                          if e = Array.sub (pEdge1, u) then drive1 ()
                          else if Array.sub (num1, v) = 0 then
                            (Array.update (eIsTree, e, true);
                             Array.update (eSrc, e, u);
                             Array.update (eDst, e, v);
                             enter1 (v, u, e);
                             drive1 ())
                          else
                            (if Array.sub (num1, v) < Array.sub (num1, u) then
                               (* frond u -> v *)
                               (Array.update (eIsTree, e, false);
                                Array.update (eSrc, e, u);
                                Array.update (eDst, e, v);
                                updLow1 (u, Array.sub (num1, v)))
                             else ();
                             drive1 ())
                        end
                    end

                val () = (enter1 (0, ~1, ~1); drive1 ())

                (* Step 2: Bucket sort palm-tree outgoing edges by phi(e) in O(k + mSimple) *)
                val maxPhi = 3 * k + 3
                val phiBuckets = Array.array (maxPhi + 1, [])
                fun fillPhi e =
                  if e < 0 then ()
                  else
                    let
                      val u = Array.sub (eSrc, e)
                      val v = Array.sub (eDst, e)
                      val phi =
                        if Array.sub (eIsTree, e) then
                          if Array.sub (low2_1, v) >= Array.sub (num1, u) then 3 * Array.sub (low1_1, v)
                          else 3 * Array.sub (low1_1, v) + 2
                        else
                          3 * Array.sub (low1_1, u) (* wait: for frond u -> v, phi = 3*num1[v] + 1 *)
                      val phi' =
                        if Array.sub (eIsTree, e) then phi
                        else 3 * Array.sub (num1, v) + 1
                    in
                      Array.update (phiBuckets, phi', e :: Array.sub (phiBuckets, phi'));
                      fillPhi (e - 1)
                    end
                val () = fillPhi (mSimple - 1)

                val adj = Array.array (k, [])
                fun drainPhi p =
                  if p < 0 then ()
                  else
                    (List.app (fn e =>
                       let val u = Array.sub (eSrc, e)
                       in Array.update (adj, u, e :: Array.sub (adj, u)) end)
                       (Array.sub (phiBuckets, p));
                     drainPhi (p - 1))
                val () = drainPhi maxPhi

                (* Step 3: DFS #2 (iterative) along ordered adj[u] *)
                val num = Array.array (k, 0)
                val invNum = Array.array (k + 1, 0)
                val parent2 = Array.array (k, ~1)
                val startsPath = Array.array (maxE, false)
                val newNumCnt = ref k
                val curPathStart = ref true

                (* Explicit stack for DFS #2: push (u, remainingEdges) *)
                val d2Node = Array.array (k, 0)
                val d2Edges = Array.array (k, ([] : int list))
                val d2Sp = ref 1
                val () = (Array.update (d2Node, 0, 0); Array.update (d2Edges, 0, Array.sub (adj, 0)))

                fun drive2 () =
                  if !d2Sp = 0 then ()
                  else
                    let
                      val top = !d2Sp - 1
                      val u = Array.sub (d2Node, top)
                      val es = Array.sub (d2Edges, top)
                    in
                      case es of
                        [] =>
                          let
                            val nm = !newNumCnt
                          in
                            newNumCnt := nm - 1;
                            Array.update (num, u, nm);
                            Array.update (invNum, nm, u);
                            d2Sp := top;
                            drive2 ()
                          end
                      | e :: rest =>
                          (Array.update (d2Edges, top, rest);
                           Array.update (startsPath, e, !curPathStart);
                           curPathStart := false;
                           if Array.sub (eIsTree, e) then
                             let
                               val w = Array.sub (eDst, e)
                               val idx = !d2Sp
                             in
                               Array.update (parent2, w, u);
                               Array.update (d2Node, idx, w);
                               Array.update (d2Edges, idx, Array.sub (adj, w));
                               d2Sp := idx + 1;
                               drive2 ()
                             end
                           else
                             (curPathStart := true;
                              drive2 ()))
                    end
                val () = drive2 ()

                (* Recompute lowpt1, lowpt2, highpt in terms of `num` (1..k) *)
                val low1 = Array.tabulate (k, fn u => Array.sub (num, u))
                val low2 = Array.tabulate (k, fn u => Array.sub (num, u))
                val highpt = Array.array (k, 0)
                val inFronds = Array.array (k, ([] : int list))

                fun updLow2 (u, cand) =
                  let
                    val l1 = Array.sub (low1, u)
                    val l2 = Array.sub (low2, u)
                  in
                    if cand < l1 then
                      (Array.update (low2, u, l1);
                       Array.update (low1, u, cand))
                    else if cand > l1 andalso cand < l2 then
                      Array.update (low2, u, cand)
                    else ()
                  end

                (* Bottom-up by reverse `num` (since num[parent] < num[child]) *)
                fun computeLow2 () =
                  let
                    fun scanFronds e =
                      if e >= mSimple then ()
                      else
                        (if not (Array.sub (eIsTree, e)) then
                           let
                             val u = Array.sub (eSrc, e)
                             val v = Array.sub (eDst, e)
                           in
                             updLow2 (u, Array.sub (num, v));
                             Array.update (inFronds, v, e :: Array.sub (inFronds, v));
                             if Array.sub (num, u) > Array.sub (highpt, v) then
                               Array.update (highpt, v, Array.sub (num, u))
                             else ()
                           end
                         else ();
                         scanFronds (e + 1))
                    fun propagate i =
                      if i < 2 then ()
                      else
                        let
                          val w = Array.sub (invNum, i)
                          val p = Array.sub (parent2, w)
                        in
                          if p >= 0 then
                            (updLow2 (p, Array.sub (low1, w));
                             updLow2 (p, Array.sub (low2, w)))
                          else ();
                          propagate (i - 1)
                        end
                  in
                    scanFronds 0;
                    propagate k
                  end
                val () = computeLow2 ()

                (* Step 4: Gutwenger-Mutzel pathSearch (iterative!) *)
                val eStack : int DynArray.t = DynArray.new (mSimple * 2, 0)
                (* TSTACK entries: (h, a, b) where a = ~1 represents EOS *)
                val tH = DynArray.new (k + 4, 0)
                val tA = DynArray.new (k + 4, 0)
                val tB = DynArray.new (k + 4, 0)

                fun tPush (h, a, b) = (DynArray.push (tH, h); DynArray.push (tA, a); DynArray.push (tB, b))
                fun tEmpty () = DynArray.length tA = 0
                fun tTop () =
                  let val i = DynArray.length tA - 1
                  in (DynArray.sub (tH, i), DynArray.sub (tA, i), DynArray.sub (tB, i)) end
                fun tPop () = (ignore (DynArray.pop tH); ignore (DynArray.pop tA); ignore (DynArray.pop tB))

                (* Track which alive edges touch each vertex? We only need `firstEdge` when vDeg[w] = 2!
                   Actually, when returning from w with vDeg[w] = 2, w's ONLY other alive edge in the entire
                   graph is right below e=(v, w) on ESTACK (if it's a tree/frond from w's subtree), OR wait:
                   what if w's other alive edge was a virtual edge pushed while inside w? Also right below e!
                   What if w had a frond ENTERING w from a descendant, and w had degree 2? Not possible because
                   w has parent v -> w and one outgoing edge w -> z! So w's other edge is ALWAYS right below e on ESTACK! *)
                fun otherEndpoint (eid, u) =
                  let
                    val s = Array.sub (eSrc, eid)
                    val d = Array.sub (eDst, eid)
                  in
                    if s = u then d else s
                  end

                fun makeVirtualEdge (u, v, compId) =
                  let
                    val vid = freshVirtId ()
                    val eid = !numE
                    val () = numE := eid + 1
                    val pPeer = ref ~1
                  in
                    Array.update (eSrc, eid, u);
                    Array.update (eDst, eid, v);
                    Array.update (eIsTree, eid, Array.sub (num, v) > Array.sub (num, u));
                    Array.update (eAlive, eid, true);
                    Array.update (eBagEdge, eid, BagVirt {id = vid, u = u, v = v, peerComp = pPeer});
                    (eid, vid, pPeer)
                  end

                fun attachVirtualInBag (bagId, vid, u, v, peerCompId) =
                  let
                    val (kTag, es) = DynArray.sub (bags, bagId)
                    val r = ref peerCompId
                    val be = BagVirt {id = vid, u = u, v = v, peerComp = r}
                  in
                    DynArray.update (bags, bagId, (kTag, be :: es))
                  end

                fun linkEdgesToBag (eidList : int list, bagId : int) : bag_edge list =
                  List.map (fn eid =>
                    let val be = Array.sub (eBagEdge, eid)
                    in
                      (case be of
                         BagVirt {peerComp, ...} => peerComp := bagId
                       | BagReal _ => ());
                      be
                    end) eidList

                fun checkParallelAndPush (ev : int, u : int, v : int) : unit =
                  if DynArray.length eStack > 0 then
                    let
                      val topE = DynArray.sub (eStack, DynArray.length eStack - 1)
                      val ts = Array.sub (eSrc, topE)
                      val td = Array.sub (eDst, topE)
                    in
                      if (ts = u andalso td = v) orelse (ts = v andalso td = u) then
                        let
                          val _ = dynPopInt eStack
                          val bagId = addBag (1, [])
                          val bes = linkEdgesToBag ([ev, topE], bagId)
                          val (_, prevEs) = DynArray.sub (bags, bagId)
                          val (ev2, vid2, peerRef2) = makeVirtualEdge (u, v, bagId)
                          val () = DynArray.update (bags, bagId, (1, BagVirt {id = vid2, u = u, v = v, peerComp = ref ~1} :: bes @ prevEs))
                          val () = ignore peerRef2
                        in
                          Array.update (eAlive, ev, false);
                          Array.update (eAlive, topE, false);
                          Array.update (vDeg, u, Array.sub (vDeg, u) - 1);
                          Array.update (vDeg, v, Array.sub (vDeg, v) - 1);
                          checkParallelAndPush (ev2, u, v)
                        end
                      else
                        DynArray.push (eStack, ev)
                    end
                  else
                    DynArray.push (eStack, ev)

                fun createSplitBag (kindTag : int, poppedEids : int list, u : int, v : int) : int =
                  let
                    val bagId = addBag (kindTag, [])
                    val bes = linkEdgesToBag (poppedEids, bagId)
                    val (ev, vid, _) = makeVirtualEdge (u, v, bagId)
                    val vEntry = BagVirt {id = vid, u = u, v = v, peerComp = ref ~1}
                  in
                    DynArray.update (bags, bagId, (kindTag, vEntry :: bes));
                    List.app (fn eid =>
                      let
                        val a = Array.sub (eSrc, eid)
                        val b = Array.sub (eDst, eid)
                      in
                        Array.update (eAlive, eid, false);
                        Array.update (vDeg, a, Array.sub (vDeg, a) - 1);
                        Array.update (vDeg, b, Array.sub (vDeg, b) - 1)
                      end) poppedEids;
                    Array.update (vDeg, u, Array.sub (vDeg, u) + 1);
                    Array.update (vDeg, v, Array.sub (vDeg, v) + 1);
                    checkParallelAndPush (ev, u, v);
                    ev
                  end

                fun popEStackWhile pred =
                  let
                    fun go acc =
                      if DynArray.length eStack = 0 then acc
                      else
                        let val eid = DynArray.sub (eStack, DynArray.length eStack - 1)
                        in
                          if pred eid then (ignore (dynPopInt eStack); go (eid :: acc))
                          else acc
                        end
                  in
                    go []
                  end

                (* Iterative pathSearch frame stack:
                   (v, remaining adj[v], activeTreeEdgeOption) *)
                val psNode = Array.array (k, 0)
                val psEdges = Array.array (k, ([] : int list))
                val psActive = Array.array (k, ~1)
                val psSp = ref 1
                val () =
                  (Array.update (psNode, 0, 0);
                   Array.update (psEdges, 0, Array.sub (adj, 0));
                   Array.update (psActive, 0, ~1))

                fun handleTreeReturn (v, e, restEdges) =
                  let
                    val w0 = Array.sub (eDst, e)
                    val wNum = Array.sub (num, w0)
                    val vNum = Array.sub (num, v)
                    val () = DynArray.push (eStack, e)

                    (* Type-2 loop *)
                    fun type2Loop (curE, curW) =
                      let
                        val degW = Array.sub (vDeg, curW)
                        val deg2Case =
                          if degW = 2 andalso DynArray.length eStack >= 2 then
                            let
                              val eUnder = DynArray.sub (eStack, DynArray.length eStack - 2)
                              val sU = Array.sub (eSrc, eUnder)
                              val dU = Array.sub (eDst, eUnder)
                              val touchesW = (sU = curW) orelse (dU = curW)
                              val z = if sU = curW then dU else sU
                            in
                              if touchesW andalso Array.sub (num, z) > Array.sub (num, curW) then SOME (eUnder, z)
                              else NONE
                            end
                          else NONE
                      in
                        case deg2Case of
                          SOME (eUnder, z) =>
                            let
                              val eTop = dynPopInt eStack
                              val _ = dynPopInt eStack
                              (* Check if TSTACK top has a = num[curW] -> pop it *)
                              val () =
                                if not (tEmpty ()) then
                                  let val (_, ta, _) = tTop ()
                                  in if ta = Array.sub (num, curW) then tPop () else () end
                                else ()
                              val ev = createSplitBag (0, [eTop, eUnder], v, z)
                            in
                              type2Loop (ev, z)
                            end
                        | NONE =>
                            if not (tEmpty ()) then
                              let val (h, a, b) = tTop ()
                              in
                                if a = vNum then
                                  let
                                    val () = tPop ()
                                    val bNode = Array.sub (invNum, b)
                                  in
                                    if Array.sub (parent2, bNode) = v then
                                      (* Trivial parallel pair if top 2 edges are both (v, bNode) *)
                                      type2Loop (curE, curW)
                                    else
                                      let
                                        val popped = popEStackWhile (fn eid =>
                                          let
                                            val ns = Array.sub (num, Array.sub (eSrc, eid))
                                            val ndst = Array.sub (num, Array.sub (eDst, eid))
                                          in
                                            ns >= a andalso ndst >= a andalso ns <= h andalso ndst <= h
                                          end)
                                      in
                                        if length popped >= 2 then
                                          let val ev = createSplitBag (2, popped, v, bNode)
                                          in type2Loop (ev, bNode) end
                                        else
                                          (List.app (fn eid => DynArray.push (eStack, eid)) popped;
                                           type2Loop (curE, curW))
                                      end
                                  end
                                else ()
                              end
                            else ()
                      end

                    val () = type2Loop (e, w0)

                    (* Type-1 check on original subtree w0 *)
                    val lw1 = Array.sub (low1, w0)
                    val lw2 = Array.sub (low2, w0)
                    val wEnd = wNum + Array.sub (nd, w0) - 1
                    val isType1 =
                      lw2 >= vNum andalso lw1 < vNum
                      andalso (Array.sub (parent2, v) <> ~1 orelse not (null restEdges))
                    val () =
                      if isType1 then
                        let
                          val u = Array.sub (invNum, lw1)
                          val popped = popEStackWhile (fn eid =>
                            let
                              val ns = Array.sub (num, Array.sub (eSrc, eid))
                              val ndst = Array.sub (num, Array.sub (eDst, eid))
                            in
                              (ns >= wNum andalso ns <= wEnd) orelse (ndst >= wNum andalso ndst <= wEnd)
                            end)
                        in
                          if length popped >= 2 then
                            (ignore (createSplitBag (2, popped, v, u)); ())
                          else
                            List.app (fn eid => DynArray.push (eStack, eid)) popped
                        end
                      else ()

                    (* Pop TSTACK down to and including EOS if startsPath[e] *)
                    fun popToEos () =
                      if tEmpty () then ()
                      else
                        let val (_, a, _) = tTop ()
                        in tPop (); if a = ~1 then () else popToEos () end
                    val () = if Array.sub (startsPath, e) then popToEos () else ()

                    (* Pop any TSTACK entries invalidated by a side branch (startsPath) or Type-1 virtual edge *)
                    val () =
                      if Array.sub (startsPath, e) orelse isType1 then
                        if not (tEmpty ()) then
                          let
                            val (_, aTop, _) = tTop ()
                          in
                            if aTop > lw1 then
                              let
                                val maxEnd = if isType1 then vNum else Int.max (vNum, wEnd)
                                fun popGt (maxH, lastB, anyP) =
                                  if tEmpty () then (maxH, lastB, anyP)
                                  else
                                    let val (hh, aa, bb) = tTop ()
                                    in
                                      if aa > lw1 then (tPop (); popGt (Int.max (maxH, hh), bb, true))
                                      else (maxH, lastB, anyP)
                                    end
                                val (mh, lb, anyP) = popGt (maxEnd, vNum, false)
                              in
                                if anyP then tPush (mh, lw1, lb) else ()
                              end
                            else if isType1 then
                              tPush (vNum, lw1, vNum)
                            else ()
                          end
                        else if isType1 then
                          tPush (vNum, lw1, vNum)
                        else ()
                      else ()
                  in
                    ()
                  end

                fun handleFrond (v, e) =
                  let
                    val w = Array.sub (eDst, e)
                    val wNum = Array.sub (num, w)
                    val vNum = Array.sub (num, v)
                    val () = checkParallelAndPush (e, v, w)
                    fun popGt (maxH, lastB, anyPopped) =
                      if tEmpty () then (maxH, lastB, anyPopped)
                      else
                        let val (hh, aa, bb) = tTop ()
                        in
                          if aa > wNum then (tPop (); popGt (Int.max (maxH, hh), bb, true))
                          else (maxH, lastB, anyPopped)
                        end
                    val (maxH, lastB, anyPopped) = popGt (vNum, vNum, false)
                  in
                    if anyPopped then
                      tPush (maxH, wNum, lastB)
                    else
                      tPush (vNum, wNum, vNum)
                  end

                fun aliveHighpt v =
                  List.foldl (fn (eid, acc) =>
                    if Array.sub (eAlive, eid) then
                      Int.max (acc, Array.sub (num, Array.sub (eSrc, eid)))
                    else acc) 0 (Array.sub (inFronds, v))

                fun pruneHighpt v =
                  let
                    val vn = Array.sub (num, v)
                    val ah = aliveHighpt v
                  in
                    if ah <= 0 then ()
                    else
                      let
                        (* Scan above the nearest EOS and remove any (hh, aa, bb) with aa < vn < bb and ah > hh *)
                        val len = DynArray.length tA
                        fun findEos i =
                          if i < 0 then 0
                          else if DynArray.sub (tA, i) = ~1 then i + 1
                          else findEos (i - 1)
                        val startIdx = findEos (len - 1)
                        fun compact (i, writeIdx) =
                          if i >= len then writeIdx
                          else
                            let
                              val hh = DynArray.sub (tH, i)
                              val aa = DynArray.sub (tA, i)
                              val bb = DynArray.sub (tB, i)
                            in
                              if aa < vn andalso vn < bb andalso ah > hh then
                                compact (i + 1, writeIdx)
                              else
                                (if writeIdx <> i then
                                   (DynArray.update (tH, writeIdx, hh);
                                    DynArray.update (tA, writeIdx, aa);
                                    DynArray.update (tB, writeIdx, bb))
                                 else ();
                                 compact (i + 1, writeIdx + 1))
                            end
                        val newLen = compact (startIdx, startIdx)
                      in
                        if newLen < len then
                          (DynArray.truncate (tH, newLen);
                           DynArray.truncate (tA, newLen);
                           DynArray.truncate (tB, newLen))
                        else ()
                      end
                  end

                fun drivePs () =
                  if !psSp = 0 then ()
                  else
                    let
                      val top = !psSp - 1
                      val v = Array.sub (psNode, top)
                      val activeE = Array.sub (psActive, top)
                      val es = Array.sub (psEdges, top)
                      val () =
                        if activeE >= 0 then
                          (Array.update (psActive, top, ~1);
                           handleTreeReturn (v, activeE, es))
                        else ()
                    in
                      case es of
                        [] => (pruneHighpt v; psSp := top; drivePs ())
                      | e :: rest =>
                          (Array.update (psEdges, top, rest);
                           if Array.sub (eIsTree, e) then
                             let
                               val w = Array.sub (eDst, e)
                               val idx = !psSp
                             in
                               if Array.sub (startsPath, e) then tPush (0, ~1, 0) else ();
                               Array.update (psActive, top, e);
                               Array.update (psNode, idx, w);
                               Array.update (psEdges, idx, Array.sub (adj, w));
                               Array.update (psActive, idx, ~1);
                               psSp := idx + 1;
                               drivePs ()
                             end
                           else
                             (handleFrond (v, e);
                              drivePs ()))
                    end
                val () = drivePs ()

                (* Remaining edges on eStack form the root component *)
                val remEdges = popEStackWhile (fn _ => true)
                val () =
                  if not (null remEdges) then
                    let
                      val bagId = addBag (2, [])
                      val bes = linkEdgesToBag (remEdges, bagId)
                    in
                      DynArray.update (bags, bagId, (2, bes))
                    end
                  else ()
              in
                ()
              end

          (* Step 5: Link virtual edge peers, dissolve 1/2-edge bags, factor parallel pairs,
             classify S/P/R in O(len), and merge connected S-S / P-P components in O(V+E) *)
          val nb0 = DynArray.length bags
          val nVirt0 = !nextVirtId
          val virtEndBags : (int * int * int) list array = Array.array (nVirt0, [])
          fun indexVirt b =
            if b >= nb0 then ()
            else if not (DynArray.sub (bagAlive, b)) then indexVirt (b + 1)
            else
              let val (_, es) = DynArray.sub (bags, b)
              in
                List.app (fn BagVirt {id, u, v, ...} =>
                  Array.update (virtEndBags, id, (b, u, v) :: Array.sub (virtEndBags, id))
                | BagReal _ => ()) es;
                indexVirt (b + 1)
              end
          val () = indexVirt 0

          fun setPeers b =
            if b >= nb0 then ()
            else
              let val (_, es) = DynArray.sub (bags, b)
              in
                List.app (fn BagVirt {id, peerComp, ...} =>
                  (case Array.sub (virtEndBags, id) of
                     [(b1, _, _), (b2, _, _)] => peerComp := (if b1 = b then b2 else b1)
                   | _ => ())
                | BagReal _ => ()) es;
                setPeers (b + 1)
              end
          val () = setPeers 0

          fun replaceVirtInBag (targetBag : int, vid : int, replacement : bag_edge list) : unit =
            let
              val (kTag, es) = DynArray.sub (bags, targetBag)
              val es' = List.foldr (fn (be, acc) =>
                case be of
                  BagVirt {id, ...} => if id = vid then replacement @ acc else be :: acc
                | BagReal _ => be :: acc) [] es
            in
              DynArray.update (bags, targetBag, (kTag, es'))
            end

          fun retargetPeer (bagId : int, oldPeer : int, newPeer : int) : unit =
            let val (_, es) = DynArray.sub (bags, bagId)
            in
              List.app (fn BagVirt {peerComp, ...} =>
                if !peerComp = oldPeer then peerComp := newPeer else ()
              | BagReal _ => ()) es
            end

          (* Reusable O(len) bag classifier using stamp array *)
          val seenStamp = Array.array (k, 0)
          val degVal = Array.array (k, 0)
          val firstNbr = Array.array (k, ~1)
          val curStamp = ref 0

          fun classifyBag (es : bag_edge list) : int =
            let
              val len = length es
            in
              if len <= 2 then
                let
                  fun ep (BagReal {u, v, ...}) = (Int.min (u, v), Int.max (u, v))
                    | ep (BagVirt {u, v, ...}) = (Int.min (u, v), Int.max (u, v))
                in
                  case es of
                    [a, b] => if ep a = ep b then 1 else 0
                  | _ => 0
                end
              else
                let
                  val st = !curStamp + 1
                  val () = curStamp := st
                  val numV = ref 0
                  val maxDeg = ref 0
                  val hasDup2 = ref false
                  fun touch (u, other) =
                    if Array.sub (seenStamp, u) <> st then
                      (Array.update (seenStamp, u, st);
                       Array.update (degVal, u, 1);
                       Array.update (firstNbr, u, other);
                       numV := !numV + 1;
                       if 1 > !maxDeg then maxDeg := 1 else ())
                    else
                      let val d = Array.sub (degVal, u) + 1
                      in
                        Array.update (degVal, u, d);
                        if d = 2 andalso Array.sub (firstNbr, u) = other then hasDup2 := true else ();
                        if d > !maxDeg then maxDeg := d else ()
                      end
                  val () = List.app (fn be =>
                    let val (u, v) = case be of BagReal {u, v, ...} => (u, v) | BagVirt {u, v, ...} => (u, v)
                    in touch (u, v); touch (v, u) end) es
                in
                  if !numV = 2 then 1
                  else if !maxDeg = 2 andalso !numV = len andalso not (!hasDup2) then 0
                  else 2
                end
            end

          (* Dissolve all 1-edge and 2-edge bags via worklist *)
          val smallQ = DynArray.new (32, 0)
          fun seedSmall b =
            if b >= nb0 then ()
            else
              (if DynArray.sub (bagAlive, b) andalso length (#2 (DynArray.sub (bags, b))) <= 2 then
                 DynArray.push (smallQ, b)
               else ();
               seedSmall (b + 1))
          val () = seedSmall 0

          fun dissolveSmall i =
            if i >= DynArray.length smallQ then ()
            else
              let val b = DynArray.sub (smallQ, i)
              in
                (if DynArray.sub (bagAlive, b) then
                   let val (_, es) = DynArray.sub (bags, b)
                   in
                     case es of
                       [BagVirt {id = v1, peerComp = p1, ...}] =>
                         let val peer = !p1
                         in
                           if peer >= 0 andalso peer <> b andalso DynArray.sub (bagAlive, peer) then
                             (DynArray.update (bagAlive, b, false);
                              replaceVirtInBag (peer, v1, []);
                              if length (#2 (DynArray.sub (bags, peer))) <= 2 then
                                DynArray.push (smallQ, peer)
                              else ())
                           else ()
                         end
                     | [BagVirt {id = v1, peerComp = p1, ...}, other] =>
                         let val peer = !p1
                         in
                           if peer >= 0 andalso peer <> b andalso DynArray.sub (bagAlive, peer) then
                             (DynArray.update (bagAlive, b, false);
                              replaceVirtInBag (peer, v1, [other]);
                              (case other of
                                 BagVirt {peerComp = p2, ...} =>
                                   if !p2 >= 0 then retargetPeer (!p2, b, peer) else ()
                               | BagReal _ => ());
                              if length (#2 (DynArray.sub (bags, peer))) <= 2 then
                                DynArray.push (smallQ, peer)
                              else ())
                           else ()
                         end
                     | [other, BagVirt {id = v1, peerComp = p1, ...}] =>
                         let val peer = !p1
                         in
                           if peer >= 0 andalso peer <> b andalso DynArray.sub (bagAlive, peer) then
                             (DynArray.update (bagAlive, b, false);
                              replaceVirtInBag (peer, v1, [other]);
                              (case other of
                                 BagVirt {peerComp = p2, ...} =>
                                   if !p2 >= 0 then retargetPeer (!p2, b, peer) else ()
                               | BagReal _ => ());
                              if length (#2 (DynArray.sub (bags, peer))) <= 2 then
                                DynArray.push (smallQ, peer)
                              else ())
                           else ()
                         end
                     | _ => ()
                   end
                 else ());
                dissolveSmall (i + 1)
              end
          val () = dissolveSmall 0

          (* Split any remaining degree-2 vertices in >=4-edge bags (e.g. DFS root 0) and factor parallel pairs *)
          fun splitDeg2AndParallel () =
            let
              val changed = ref false
              fun splitDeg2Bag b =
                if b >= DynArray.length bags then ()
                else if not (DynArray.sub (bagAlive, b)) then splitDeg2Bag (b + 1)
                else
                  let val (kTag, es) = DynArray.sub (bags, b)
                  in
                    if length es >= 4 andalso classifyBag es <> 1 then
                      let
                        val st = !curStamp + 1
                        val () = curStamp := st
                        val touched = ref []
                        val incEdges = Array.array (k, [])
                        val () = List.app (fn be =>
                          let
                            val (u, v) = case be of BagReal {u, v, ...} => (u, v) | BagVirt {u, v, ...} => (u, v)
                            fun recV x =
                              if Array.sub (seenStamp, x) <> st then
                                (Array.update (seenStamp, x, st);
                                 Array.update (incEdges, x, [be]);
                                 touched := x :: !touched)
                              else
                                Array.update (incEdges, x, be :: Array.sub (incEdges, x))
                          in recV u; recV v end) es
                        val deg2Opt = List.find (fn x =>
                          length (Array.sub (incEdges, x)) = 2) (!touched)
                      in
                        case deg2Opt of
                          NONE => splitDeg2Bag (b + 1)
                        | SOME x =>
                            (case Array.sub (incEdges, x) of
                               [be1, be2] =>
                                 let
                                   fun other (BagReal {u, v, ...}) = if u = x then v else u
                                     | other (BagVirt {u, v, ...}) = if u = x then v else u
                                   val a = other be1
                                   val c = other be2
                                 in
                                   if a <> c then
                                     let
                                       val vid = freshVirtId ()
                                       val sBag = addBag (0, [])
                                       val vInB = BagVirt {id = vid, u = a, v = c, peerComp = ref sBag}
                                       val vInS = BagVirt {id = vid, u = a, v = c, peerComp = ref b}
                                       fun isX (BagReal {u, v, ...}) = u = x orelse v = x
                                         | isX (BagVirt {u, v, ...}) = u = x orelse v = x
                                       val restEs = List.filter (not o isX) es
                                     in
                                       List.app (fn BagVirt {peerComp = pc, ...} =>
                                         if !pc >= 0 then retargetPeer (!pc, b, sBag) else ()
                                       | BagReal _ => ()) [be1, be2];
                                       DynArray.update (bags, sBag, (0, [vInS, be1, be2]));
                                       DynArray.update (bags, b, (kTag, vInB :: restEs));
                                       changed := true;
                                       splitDeg2Bag b
                                     end
                                   else splitDeg2Bag (b + 1)
                                 end
                             | _ => splitDeg2Bag (b + 1))
                      end
                    else splitDeg2Bag (b + 1)
                  end

              fun scanPar b =
                if b >= DynArray.length bags then ()
                else if not (DynArray.sub (bagAlive, b)) then scanPar (b + 1)
                else
                  let
                    val (kTag, es) = DynArray.sub (bags, b)
                  in
                    if length es >= 3 andalso classifyBag es <> 1 then
                      let
                        val keyed = List.map (fn be =>
                          let val (u, v) = case be of BagReal {u, v, ...} => (u, v) | BagVirt {u, v, ...} => (u, v)
                          in (Int.min (u, v), Int.max (u, v), be) end) es
                        val sorted = ListSort.sort (fn ((a1, b1, _), (a2, b2, _)) =>
                          case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) keyed
                        fun splitGroups ([], cur, acc) = flushG (cur, acc)
                          | splitGroups ((u, v, be) :: rest, NONE, acc) =
                              splitGroups (rest, SOME (u, v, [be]), acc)
                          | splitGroups ((u, v, be) :: rest, SOME (gu, gv, bes), acc) =
                              if u = gu andalso v = gv then
                                splitGroups (rest, SOME (gu, gv, be :: bes), acc)
                              else
                                splitGroups (rest, SOME (u, v, [be]), flushG (SOME (gu, gv, bes), acc))
                        and flushG (NONE, acc) = acc
                          | flushG (SOME (_, _, [be]), acc) = be :: acc
                          | flushG (SOME (u, v, bes), acc) =
                              let
                                val vid = freshVirtId ()
                                val pBag = addBag (1, [])
                                val vInB = BagVirt {id = vid, u = u, v = v, peerComp = ref pBag}
                                val vInP = BagVirt {id = vid, u = u, v = v, peerComp = ref b}
                              in
                                List.app (fn BagVirt {peerComp = pc, ...} =>
                                  if !pc >= 0 then retargetPeer (!pc, b, pBag) else ()
                                | BagReal _ => ()) bes;
                                DynArray.update (bags, pBag, (1, vInP :: bes));
                                changed := true;
                                vInB :: acc
                              end
                        val newEs = splitGroups (sorted, NONE, [])
                      in
                        if length newEs <> length es then
                          DynArray.update (bags, b, (kTag, newEs))
                        else ()
                      end
                    else ();
                    scanPar (b + 1)
                  end
            in
              splitDeg2Bag 0;
              scanPar 0;
              if !changed then splitDeg2AndParallel () else ()
            end
          val () = splitDeg2AndParallel ()

          val nb = DynArray.length bags
          val bagKindArr = Array.tabulate (nb, fn b =>
            if DynArray.sub (bagAlive, b) then classifyBag (#2 (DynArray.sub (bags, b)))
            else ~1)

          (* Single-pass O(nb + m) connected-component merge for adjacent S-S and P-P bags *)
          val repBag = Array.tabulate (nb, fn b => b)
          val mergedVis = Array.array (nb, false)
          val compMark = Array.array (nb, ~1)
          val bfsQ = DynArray.new (32, 0)

          fun mergeComponents b =
            if b >= nb then ()
            else if not (DynArray.sub (bagAlive, b)) orelse Array.sub (mergedVis, b) then
              mergeComponents (b + 1)
            else
              let val myK = Array.sub (bagKindArr, b)
              in
                if myK <> 0 andalso myK <> 1 then
                  (Array.update (mergedVis, b, true); mergeComponents (b + 1))
                else
                  let
                    val () = DynArray.clear bfsQ
                    val () = (Array.update (mergedVis, b, true); Array.update (compMark, b, b); DynArray.push (bfsQ, b))
                    fun bfs i =
                      if i >= DynArray.length bfsQ then ()
                      else
                        let
                          val cur = DynArray.sub (bfsQ, i)
                          val (_, es) = DynArray.sub (bags, cur)
                        in
                          List.app (fn
                            BagVirt {peerComp, ...} =>
                              let val peer = !peerComp
                              in
                                if peer >= 0 andalso DynArray.sub (bagAlive, peer)
                                   andalso not (Array.sub (mergedVis, peer))
                                   andalso Array.sub (bagKindArr, peer) = myK
                                then
                                  (Array.update (mergedVis, peer, true);
                                   Array.update (compMark, peer, b);
                                   DynArray.push (bfsQ, peer))
                                else ()
                              end
                          | BagReal _ => ()) es;
                          bfs (i + 1)
                        end
                    val () = bfs 0
                    val cnt = DynArray.length bfsQ
                  in
                    if cnt > 1 then
                      let
                        val combined = ref []
                        fun collect i =
                          if i >= cnt then ()
                          else
                            let
                              val c = DynArray.sub (bfsQ, i)
                              val (_, es) = DynArray.sub (bags, c)
                            in
                              Array.update (repBag, c, b);
                              if c <> b then DynArray.update (bagAlive, c, false) else ();
                              List.app (fn
                                be as BagReal _ => combined := be :: !combined
                              | be as BagVirt {peerComp, ...} =>
                                  let val peer = !peerComp
                                  in
                                    if peer < 0 orelse Array.sub (compMark, peer) <> b then
                                      combined := be :: !combined
                                    else ()
                                  end) es;
                              collect (i + 1)
                            end
                      in
                        collect 0;
                        DynArray.update (bags, b, (myK, !combined))
                      end
                    else ();
                    mergeComponents (b + 1)
                  end
              end
          val () = mergeComponents 0

          (* Update peerComp pointers through repBag *)
          fun updatePeers b =
            if b >= nb then ()
            else if not (DynArray.sub (bagAlive, b)) then updatePeers (b + 1)
            else
              let val (_, es) = DynArray.sub (bags, b)
              in
                List.app (fn
                  BagVirt {peerComp, ...} =>
                    if !peerComp >= 0 then peerComp := Array.sub (repBag, !peerComp) else ()
                | BagReal _ => ()) es;
                updatePeers (b + 1)
              end
          val () = updatePeers 0

          (* Build final SPQR tree nodes: surviving S/P/R bags + 1 QNode leaf per real edge *)
          val bagToTreeIdx = Array.array (nb, ~1)
          val aliveBags = ref []
          val () =
            let
              fun collect b =
                if b >= nb then ()
                else
                  (if DynArray.sub (bagAlive, b) then
                     (Array.update (bagToTreeIdx, b, length (!aliveBags));
                      aliveBags := b :: !aliveBags)
                   else ();
                   collect (b + 1))
            in
              collect 0
            end
          val aliveList = List.rev (!aliveBags)
          val numInternal = length aliveList

          val qNodesDyn = DynArray.new (m, {kind = QNode, nodes = ([] : node_id list), edges = ([] : skeleton_edge list)})
          val internalNodesDyn = DynArray.new (numInternal, {kind = RNode, nodes = ([] : node_id list), edges = ([] : skeleton_edge list)})
          val treeEdgesDyn = DynArray.new (numInternal + m, (0, 0))

          fun toGlobal lu = Vector.sub (localToGlobal, lu)

          val () = List.app (fn b =>
            let
              val tIdx = Array.sub (bagToTreeIdx, b)
              val (_, es) = DynArray.sub (bags, b)
              val kindTag = Array.sub (bagKindArr, b)
              val kind = case kindTag of 0 => SNode | 1 => PNode | _ => RNode
              val vertsRef = ref []
              val skelEdges = List.map (fn
                BagReal {eid, u, v} =>
                  let
                    val gu = toGlobal u
                    val gv = toGlobal v
                    val qIdx = numInternal + DynArray.length qNodesDyn
                  in
                    vertsRef := gu :: gv :: !vertsRef;
                    DynArray.push (qNodesDyn, {
                      kind = QNode,
                      nodes = sortUniqueInts [gu, gv],
                      edges = [
                        RealEdge {edge = eid, src = gu, dst = gv},
                        VirtualEdge {target = tIdx, src = gu, dst = gv, realEdge = NONE}
                      ]
                    });
                    DynArray.push (treeEdgesDyn, (tIdx, qIdx));
                    VirtualEdge {target = qIdx, src = gu, dst = gv, realEdge = SOME eid}
                  end
              | BagVirt {u, v, peerComp, ...} =>
                  let
                    val gu = toGlobal u
                    val gv = toGlobal v
                    val targetIdx = Array.sub (bagToTreeIdx, !peerComp)
                  in
                    vertsRef := gu :: gv :: !vertsRef;
                    if tIdx < targetIdx then DynArray.push (treeEdgesDyn, (tIdx, targetIdx)) else ();
                    VirtualEdge {target = targetIdx, src = gu, dst = gv, realEdge = NONE}
                  end) es
            in
              DynArray.push (internalNodesDyn, {
                kind = kind,
                nodes = sortUniqueInts (!vertsRef),
                edges = skelEdges
              })
            end) aliveList

          val allTreeNodes =
            Vector.concat [DynArray.toVector internalNodesDyn, DynArray.toVector qNodesDyn]
        in
          {
            treeNodes = allTreeNodes,
            treeEdges = DynArray.toList treeEdgesDyn
          }
        end
    end

  fun spqrTree (vw : GraphCsr.view) : spqr_tree list =
    let
      val {blocks, ...} = bcTree vw
      val nb = Vector.length blocks
      fun build b acc =
        if b < 0 then acc
        else
          let val {nodes, edges} = Vector.sub (blocks, b)
          in
            if null edges then build (b - 1) acc
            else build (b - 1) (spqrBlock (vw, nodes, edges) :: acc)
          end
    in
      build (nb - 1) []
    end

  (* ---- Lengauer-Tarjan dominators & dominance frontier ---- *)

  fun dominators (vw : GraphCsr.view, root : node_id) : dom_tree =
    let
      val n = GraphCsr.viewNodeCount vw
      val () = checkNodeBounds (n, root)
      val () =
        if not (GraphCsr.viewHasNode (vw, root)) then
          GraphError.fail (GraphError.InvalidNode, "dominators: root node is filtered out")
        else ()

      val (k, dfn, vertex, parent) =
        let
          val dfn = Array.array (n, ~1)
          val vertex = Array.array (n, 0)
          val parent = Array.array (n, ~1)
          val frameNode = Array.array (n, 0)
          val frameRem = Array.array (n, 0)
          val nbrNode = DynArray.new (64, 0)
          val nbrEdge = DynArray.new (64, 0)
          val sp = ref 1
          val cnt = ref 0

          fun discover (u, p) =
            let
              val id = !cnt
              val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
            in
              cnt := id + 1;
              Array.update (dfn, u, id);
              Array.update (vertex, id, u);
              Array.update (parent, u, p);
              Array.update (frameNode, !sp - 1, u);
              Array.update (frameRem, !sp - 1, deg)
            end

          val () = discover (root, ~1)

          fun dfs () =
            if !sp = 0 then ()
            else
              let
                val top = !sp - 1
                val rem = Array.sub (frameRem, top)
                val u = Array.sub (frameNode, top)
              in
                if rem = 0 then (sp := top; dfs ())
                else
                  let
                    val v = dynPopInt nbrNode
                    val _ = dynPopInt nbrEdge
                    val () = Array.update (frameRem, top, rem - 1)
                  in
                    if Array.sub (dfn, v) = ~1 then
                      (sp := !sp + 1; discover (v, u); dfs ())
                    else dfs ()
                  end
              end

          val () = dfs ()
        in
          (!cnt, dfn, vertex, parent)
        end

      val (idomArr, reachArr) =
        let
          val semi = Array.tabulate (n, fn u => Array.sub (dfn, u))
          val label = Array.tabulate (n, fn u => u)
          val ancestor = Array.array (n, ~1)
          val child = Array.array (n, ~1)
          val size = Array.array (n, 1)
          val idomArr = Array.array (n, ~1)
          val bucket = Array.array (n, [])
          val compStack = DynArray.new (64, 0)

          fun compress v =
            let
              fun climb x =
                let val ax = Array.sub (ancestor, x)
                in
                  if ax <> ~1 andalso Array.sub (ancestor, ax) <> ~1 then
                    (DynArray.push (compStack, x); climb ax)
                  else ()
                end
              fun unwind () =
                if DynArray.length compStack = 0 then ()
                else
                  let
                    val x = dynPopInt compStack
                    val ax = Array.sub (ancestor, x)
                    val lax = Array.sub (label, ax)
                    val lx = Array.sub (label, x)
                  in
                    if Array.sub (semi, lax) < Array.sub (semi, lx) then
                      Array.update (label, x, lax)
                    else ();
                    Array.update (ancestor, x, Array.sub (ancestor, ax));
                    unwind ()
                  end
            in
              climb v;
              unwind ()
            end

          fun eval v =
            if Array.sub (ancestor, v) = ~1 then Array.sub (label, v)
            else
              (compress v;
               let
                 val lv = Array.sub (label, v)
                 val av = Array.sub (ancestor, v)
                 val lav = Array.sub (label, av)
               in
                 if Array.sub (semi, lav) < Array.sub (semi, lv) then lav else lv
               end)

          fun link (v, w) =
            let
              fun walk s =
                let
                  val cs = Array.sub (child, s)
                in
                  if cs <> ~1 andalso Array.sub (semi, Array.sub (label, w)) < Array.sub (semi, Array.sub (label, cs)) then
                    let val ccs = Array.sub (child, cs)
                        val szCcs = if ccs = ~1 then 0 else Array.sub (size, ccs)
                    in
                      if Array.sub (size, s) + szCcs >= 2 * Array.sub (size, cs) then
                        (Array.update (ancestor, cs, s);
                         Array.update (child, s, ccs);
                         walk s)
                      else
                        (Array.update (size, cs, Array.sub (size, s));
                         Array.update (ancestor, s, cs);
                         walk cs)
                    end
                  else s
                end
              val s = walk w
            in
              Array.update (label, s, Array.sub (label, w));
              Array.update (size, v, Array.sub (size, v) + Array.sub (size, w));
              let
                val s' =
                  if Array.sub (size, v) < 2 * Array.sub (size, w) then
                    let val cv = Array.sub (child, v)
                    in Array.update (child, v, s); cv end
                  else s
                fun setAnc x =
                  if x = ~1 then ()
                  else (Array.update (ancestor, x, v); setAnc (Array.sub (child, x)))
              in
                setAnc s'
              end
            end

          fun step3 i =
            if i < 1 then ()
            else
              let
                val w = Array.sub (vertex, i)
                val pw = Array.sub (parent, w)
              in
                GraphCsr.viewFoldIn (fn (v, _, ()) =>
                  if Array.sub (dfn, v) >= 0 then
                    let
                      val u = eval v
                      val su = Array.sub (semi, u)
                    in
                      if su < Array.sub (semi, w) then Array.update (semi, w, su) else ()
                    end
                  else ()) () (vw, w);
                let val sw = Array.sub (vertex, Array.sub (semi, w))
                in Array.update (bucket, sw, w :: Array.sub (bucket, sw)) end;
                link (pw, w);
                List.app (fn v =>
                  let val u = eval v
                  in
                    Array.update (idomArr, v,
                      if Array.sub (semi, u) < Array.sub (semi, v) then u else pw)
                  end) (Array.sub (bucket, pw));
                Array.update (bucket, pw, []);
                step3 (i - 1)
              end

          fun step4 i =
            if i >= k then ()
            else
              let
                val w = Array.sub (vertex, i)
                val iw = Array.sub (idomArr, w)
                val sw = Array.sub (vertex, Array.sub (semi, w))
              in
                if iw <> sw then Array.update (idomArr, w, Array.sub (idomArr, iw)) else ();
                step4 (i + 1)
              end

          val () = step3 (k - 1)
          val () = step4 1
          val reachArr = Array.tabulate (n, fn u => Array.sub (dfn, u) >= 0)
        in
          (idomArr, reachArr)
        end

      (* Dominance frontiers via Cooper-Harvey-Kennedy with deduplication *)
      val dfVec =
        let
          val dfArr = Array.array (n, [])
          val seenY = Array.array (n, ~1)
          fun computeDf i =
            if i >= k then ()
            else
              let
                val y = Array.sub (vertex, i)
                val stop = Array.sub (idomArr, y)
              in
                GraphCsr.viewFoldIn (fn (p, _, ()) =>
                  if Array.sub (dfn, p) >= 0 then
                    let
                      fun walk runner =
                        if runner = ~1 orelse runner = stop orelse Array.sub (seenY, runner) = y then ()
                        else
                          (Array.update (seenY, runner, y);
                           Array.update (dfArr, runner, y :: Array.sub (dfArr, runner));
                           walk (Array.sub (idomArr, runner)))
                    in
                      walk p
                    end
                  else ()) () (vw, y);
                computeDf (i + 1)
              end
          val () = computeDf 0
          fun sortDf u =
            if u >= n then ()
            else
              (Array.update (dfArr, u, sortUniqueInts (Array.sub (dfArr, u)));
               sortDf (u + 1))
          val () = sortDf 0
        in
          Array.vector dfArr
        end

      val idomVec = Vector.tabulate (n, fn u =>
        if u = root orelse not (Array.sub (reachArr, u)) then NONE
        else SOME (Array.sub (idomArr, u)))

      val childrenVec =
        let
          val childrenArr = Array.array (n, [])
          fun fillChildren u =
            if u < 0 then ()
            else
              (if u <> root andalso Array.sub (reachArr, u) then
                 let val p = Array.sub (idomArr, u)
                 in Array.update (childrenArr, p, u :: Array.sub (childrenArr, p)) end
               else ();
               fillChildren (u - 1))
          val () = fillChildren (n - 1)
        in
          Array.vector childrenArr
        end
    in
      {
        root = root,
        idom = idomVec,
        reachable = Array.vector reachArr,
        domChildren = childrenVec,
        frontier = dfVec
      }
    end

  fun dominates (dt : dom_tree, u : node_id, v : node_id) : bool =
    let
      val idom = #idom dt
      val n = Vector.length idom
      val () = checkNodeBounds (n, u)
      val () = checkNodeBounds (n, v)
    in
      if not (Vector.sub (#reachable dt, u)) orelse not (Vector.sub (#reachable dt, v)) then false
      else
        let
          fun climb x =
            if x = u then true
            else
              case Vector.sub (idom, x) of
                NONE => false
              | SOME p => climb p
        in
          climb v
        end
    end

  (* ---- O(1) Euler-tour sparse-table LCA ---- *)

  fun finishLcaTable (n : int, root : node_id, first : int array, depth : int array,
                      tourArr : int array, tdArr : int array, L : int) : lca_table =
    let
      val B = 16
      val numBlocks = (L + B - 1) div B

      fun minIdx (i, j) =
        if Array.sub (tdArr, i) <= Array.sub (tdArr, j) then i else j

      val blockMinArr = Array.array (numBlocks, 0)
      fun fillBlocks b =
        if b >= numBlocks then ()
        else
          let
            val lo = b * B
            val hi = Int.min (L - 1, lo + B - 1)
            fun scan (i, best) =
              if i > hi then best
              else scan (i + 1, minIdx (best, i))
          in
            Array.update (blockMinArr, b, scan (lo + 1, lo));
            fillBlocks (b + 1)
          end
      val () = fillBlocks 0

      (* Sparse table over numBlocks *)
      val logsArr = Array.array (numBlocks + 1, 0)
      fun fillLogs i =
        if i > numBlocks then ()
        else (Array.update (logsArr, i, Array.sub (logsArr, i div 2) + 1); fillLogs (i + 1))
      val () = if numBlocks >= 2 then fillLogs 2 else ()
      val maxK = if numBlocks <= 1 then 0 else Array.sub (logsArr, numBlocks)
      val stArr = Array.array ((maxK + 1) * numBlocks, 0)
      fun initSt0 b =
        if b >= numBlocks then ()
        else (Array.update (stArr, b, Array.sub (blockMinArr, b)); initSt0 (b + 1))
      val () = initSt0 0

      fun fillSt (k, step) =
        if k > maxK then ()
        else
          let
            val base = k * numBlocks
            val prevBase = (k - 1) * numBlocks
            fun loop b =
              if b + 2 * step > numBlocks then ()
              else
                let
                  val i1 = Array.sub (stArr, prevBase + b)
                  val i2 = Array.sub (stArr, prevBase + b + step)
                in
                  Array.update (stArr, base + b, minIdx (i1, i2));
                  loop (b + 1)
                end
          in
            loop 0;
            fillSt (k + 1, step * 2)
          end
      val () = fillSt (1, 1)
    in
      {
        root = root,
        n = n,
        first = first,
        depth = depth,
        tour = tourArr,
        tourDepth = tdArr,
        blockSize = B,
        numBlocks = numBlocks,
        blockMinIdx = blockMinArr,
        stStride = numBlocks,
        stLogs = logsArr,
        stTable = stArr
      }
    end

  fun buildLcaFromChildren (n : int, root : node_id, getChildren : node_id -> node_id list) : lca_table =
    let
      val (first, depth, tourArr, tdArr, L) =
        let
          val first = Array.array (n, ~1)
          val depth = Array.array (n, ~1)
          val maxL = if n <= 0 then 1 else 2 * n
          val tourArr = Array.array (maxL, 0)
          val tdArr = Array.array (maxL, 0)
          val tourLen = ref 0
          val fNode = Array.array (n, 0)
          val fChild = Array.array (n, ([] : node_id list))
          val sp = ref 1

          val () =
            (Array.update (depth, root, 0);
             Array.update (fNode, 0, root);
             Array.update (fChild, 0, getChildren root))

          fun euler () =
            if !sp = 0 then ()
            else
              let
                val top = !sp - 1
                val u = Array.sub (fNode, top)
                val du = Array.sub (depth, u)
                val cs = Array.sub (fChild, top)
                val tPos = !tourLen
              in
                if Array.sub (first, u) = ~1 then
                  Array.update (first, u, tPos)
                else ();
                Array.update (tourArr, tPos, u);
                Array.update (tdArr, tPos, du);
                tourLen := tPos + 1;
                case cs of
                  [] => (sp := top; euler ())
                | c :: rest =>
                    (Array.update (fChild, top, rest);
                     Array.update (depth, c, du + 1);
                     Array.update (fNode, !sp, c);
                     Array.update (fChild, !sp, getChildren c);
                     sp := !sp + 1;
                     euler ())
              end

          val () = euler ()
        in
          (first, depth, tourArr, tdArr, !tourLen)
        end
    in
      finishLcaTable (n, root, first, depth, tourArr, tdArr, L)
    end

  fun lcaInit (vw : GraphCsr.view, root : node_id) : lca_table =
    let
      val n = GraphCsr.viewNodeCount vw
      val () = checkNodeBounds (n, root)
      val () =
        if not (GraphCsr.viewHasNode (vw, root)) then
          GraphError.fail (GraphError.InvalidNode, "lcaInit: root node is filtered out")
        else ()

      val (firstChild, nextSib, k) =
        let
          val visited = Array.array (n, false)
          val parentEdge = Array.array (n, ~1)
          val firstChild = Array.array (n, ~1)
          val lastChild = Array.array (n, ~1)
          val nextSib = Array.array (n, ~1)
          val frameNode = Array.array (n, 0)
          val frameRem = Array.array (n, 0)
          val nbrNode = DynArray.new (64, 0)
          val nbrEdge = DynArray.new (64, 0)
          val sp = ref 0
          val cnt = ref 0

          fun enter (u, pe) =
            let
              val deg = pushNeighborsRev (vw, u, nbrNode, nbrEdge)
              val idx = !sp
            in
              cnt := !cnt + 1;
              Array.update (visited, u, true);
              Array.update (parentEdge, u, pe);
              Array.update (frameNode, idx, u);
              Array.update (frameRem, idx, deg);
              sp := idx + 1
            end

          fun appendChild (u, v) =
            let val lc = Array.sub (lastChild, u)
            in
              if lc = ~1 then Array.update (firstChild, u, v)
              else Array.update (nextSib, lc, v);
              Array.update (lastChild, u, v)
            end

          fun drive () =
            if !sp = 0 then ()
            else
              let
                val top = !sp - 1
                val rem = Array.sub (frameRem, top)
                val u = Array.sub (frameNode, top)
              in
                if rem = 0 then (sp := top; drive ())
                else
                  let
                    val v = dynPopInt nbrNode
                    val e = dynPopInt nbrEdge
                    val () = Array.update (frameRem, top, rem - 1)
                    val skipParent =
                      e = Array.sub (parentEdge, u)
                      andalso not (GraphCsr.viewEdgeDirected (vw, e))
                  in
                    if skipParent then drive ()
                    else if Array.sub (visited, v) then
                      GraphError.fail (GraphError.InvalidArgument, "lcaInit: graph contains a cycle")
                    else
                      (appendChild (u, v);
                       enter (v, if GraphCsr.viewEdgeDirected (vw, e) then ~1 else e);
                       drive ())
                  end
              end

          val () = (enter (root, ~1); drive ())
        in
          (firstChild, nextSib, !cnt)
        end

      val (first, depth, tourArr, tdArr, L) =
        let
          val first = Array.array (n, ~1)
          val depth = Array.array (n, ~1)
          val maxL = if k <= 0 then 1 else 2 * k - 1
          val tourArr = Array.array (maxL, 0)
          val tdArr = Array.array (maxL, 0)
          val tourLen = ref 0
          val fNode = Array.array (k, 0)
          val fNext = Array.array (k, ~1)
          val sp = ref 1

          val () =
            (Array.update (depth, root, 0);
             Array.update (fNode, 0, root);
             Array.update (fNext, 0, Array.sub (firstChild, root)))

          fun euler () =
            if !sp = 0 then ()
            else
              let
                val top = !sp - 1
                val u = Array.sub (fNode, top)
                val du = Array.sub (depth, u)
                val c = Array.sub (fNext, top)
                val tPos = !tourLen
              in
                if Array.sub (first, u) = ~1 then
                  Array.update (first, u, tPos)
                else ();
                Array.update (tourArr, tPos, u);
                Array.update (tdArr, tPos, du);
                tourLen := tPos + 1;
                if c = ~1 then (sp := top; euler ())
                else
                  (Array.update (fNext, top, Array.sub (nextSib, c));
                   Array.update (depth, c, du + 1);
                   Array.update (fNode, !sp, c);
                   Array.update (fNext, !sp, Array.sub (firstChild, c));
                   sp := !sp + 1;
                   euler ())
              end

          val () = euler ()
        in
          (first, depth, tourArr, tdArr, !tourLen)
        end
    in
      finishLcaTable (n, root, first, depth, tourArr, tdArr, L)
    end

  fun lcaFromDomTree (dt : dom_tree) : lca_table =
    let
      val n = Vector.length (#idom dt)
      val ch = #domChildren dt
    in
      buildLcaFromChildren (n, #root dt, fn u => Vector.sub (ch, u))
    end

  fun lcaDepth (tbl : lca_table, u : node_id) : int option =
    let
      val () = checkNodeBounds (#n tbl, u)
      val d = Array.sub (#depth tbl, u)
    in
      if d < 0 then NONE else SOME d
    end

  fun lcaQuery (tbl : lca_table, u : node_id, v : node_id) : node_id option =
    let
      val n = #n tbl
      val () = checkNodeBounds (n, u)
      val () = checkNodeBounds (n, v)
      val fu = Array.sub (#first tbl, u)
      val fv = Array.sub (#first tbl, v)
    in
      if fu < 0 orelse fv < 0 then NONE
      else if u = v then SOME u
      else
        let
          val (l, r) = if fu <= fv then (fu, fv) else (fv, fu)
          val td = #tourDepth tbl
          fun minIdx (i, j) =
            if Array.sub (td, i) <= Array.sub (td, j) then i else j
          fun scanRange (lo, hi, best) =
            if lo > hi then best
            else scanRange (lo + 1, hi, minIdx (best, lo))
          val B = #blockSize tbl
          val bl = l div B
          val br = r div B
          val bestPos =
            if bl = br then
              scanRange (l + 1, r, l)
            else
              let
                val leftEnd = (bl + 1) * B - 1
                val leftMin = scanRange (l + 1, leftEnd, l)
                val rightStart = br * B
                val rightMin = scanRange (rightStart + 1, r, rightStart)
                val boundaryMin = minIdx (leftMin, rightMin)
              in
                if bl + 1 <= br - 1 then
                  let
                    val b1 = bl + 1
                    val b2 = br - 1
                    val len = b2 - b1 + 1
                    val k = Array.sub (#stLogs tbl, len)
                    val base = k * #stStride tbl
                    val step = IntInf.toInt (IntInf.<< (1, Word.fromInt k))
                    val st = #stTable tbl
                    val midMin = minIdx (Array.sub (st, base + b1), Array.sub (st, base + b2 - step + 1))
                  in
                    minIdx (boundaryMin, midMin)
                  end
                else boundaryMin
              end
        in
          SOME (Array.sub (#tour tbl, bestPos))
        end
    end

  (* ---- Eulerian trail & circuit (directed & undirected iterative Hierholzer) ---- *)

  fun eulerianCore (vw : GraphCsr.view, requireCircuit : bool)
      : {nodes : node_id list, edges : edge_id list} option =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val hasDir = ref false
      val hasUndir = ref false
      val visEdges = ref 0
      val visNodes = ref []

      fun inspectU u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (visNodes := u :: !visNodes;
              GraphCsr.viewFoldOut (fn (v, e, ()) =>
                if GraphCsr.viewEdgeDirected (vw, e) then
                  (hasDir := true; visEdges := !visEdges + 1)
                else
                  (hasUndir := true;
                   if u <= v then visEdges := !visEdges + 1 else ())) () (vw, u))
           else ();
           inspectU (u + 1))
      val () = inspectU 0
    in
      if !hasDir andalso !hasUndir then
        GraphError.fail (GraphError.InvalidArgument,
          "eulerian: mixed directed and undirected visible edges")
      else if !visEdges = 0 then
        (case List.rev (!visNodes) of
           [] => SOME {nodes = [], edges = []}
         | u :: _ => SOME {nodes = [u], edges = []})
      else if !hasDir then
        let
          val outD = Array.tabulate (n, fn u =>
            if GraphCsr.viewHasNode (vw, u) then GraphCsr.viewOutDegree (vw, u) else 0)
          val inD = Array.tabulate (n, fn u =>
            if GraphCsr.viewHasNode (vw, u) then GraphCsr.viewInDegree (vw, u) else 0)
          val startNode = ref ~1
          val endNode = ref ~1
          val firstPos = ref ~1
          val ok = ref true
          fun checkDegs u =
            if u >= n orelse not (!ok) then ()
            else
              let
                val od = Array.sub (outD, u)
                val id = Array.sub (inD, u)
              in
                if od > 0 andalso !firstPos = ~1 then firstPos := u else ();
                if od = id then ()
                else if not requireCircuit andalso od - id = 1 andalso !startNode = ~1 then
                  startNode := u
                else if not requireCircuit andalso id - od = 1 andalso !endNode = ~1 then
                  endNode := u
                else ok := false;
                checkDegs (u + 1)
              end
          val () = checkDegs 0
          val validStart =
            if not (!ok) then ~1
            else if !startNode >= 0 andalso !endNode >= 0 then !startNode
            else if !startNode = ~1 andalso !endNode = ~1 then !firstPos
            else ~1
        in
          if validStart < 0 then NONE
          else
            let
              val adjPtr = Array.array (n + 1, 0)
              val adjDst = DynArray.new (!visEdges, 0)
              val adjEdge = DynArray.new (!visEdges, 0)
              fun buildAdj u =
                if u >= n then Array.update (adjPtr, n, DynArray.length adjDst)
                else
                  (Array.update (adjPtr, u, DynArray.length adjDst);
                   if GraphCsr.viewHasNode (vw, u) then
                     GraphCsr.viewFoldOut (fn (v, e, ()) =>
                       (DynArray.push (adjDst, v); DynArray.push (adjEdge, e))) () (vw, u)
                   else ();
                   buildAdj (u + 1))
              val () = buildAdj 0
              val cursor = Array.tabulate (n, fn u => Array.sub (adjPtr, u))
              val nStk = DynArray.new (64, 0)
              val eStk = DynArray.new (64, ~1)
              val outN = DynArray.new (!visEdges + 1, 0)
              val outE = DynArray.new (!visEdges, 0)
              val () = (DynArray.push (nStk, validStart); DynArray.push (eStk, ~1))

              fun hierholzer () =
                if DynArray.length nStk = 0 then ()
                else
                  let
                    val top = DynArray.length nStk - 1
                    val u = DynArray.sub (nStk, top)
                    val c = Array.sub (cursor, u)
                    val hi = Array.sub (adjPtr, u + 1)
                  in
                    if c < hi then
                      let
                        val v = DynArray.sub (adjDst, c)
                        val e = DynArray.sub (adjEdge, c)
                      in
                        Array.update (cursor, u, c + 1);
                        DynArray.push (nStk, v);
                        DynArray.push (eStk, e);
                        hierholzer ()
                      end
                    else
                      let
                        val _ = dynPopInt nStk
                        val ein = dynPopInt eStk
                      in
                        DynArray.push (outN, u);
                        if ein >= 0 then DynArray.push (outE, ein) else ();
                        hierholzer ()
                      end
                  end
              val () = hierholzer ()
              fun dynToRevList a =
                let
                  val len = DynArray.length a
                  fun go (i, acc) = if i >= len then acc else go (i + 1, DynArray.sub (a, i) :: acc)
                in go (0, []) end
            in
              if DynArray.length outE <> !visEdges then NONE
              else SOME {
                nodes = dynToRevList outN,
                edges = dynToRevList outE
              }
            end
        end
      else
        (* Undirected *)
        let
          val uvw = GraphCsr.undirectedView vw
          val deg = Array.tabulate (n, fn u =>
            if GraphCsr.viewHasNode (uvw, u) then
              GraphCsr.viewFoldOut (fn (v, _, acc) =>
                acc + (if v = u then 2 else 1)) 0 (uvw, u)
            else 0)
          val odd1 = ref ~1
          val odd2 = ref ~1
          val firstPos = ref ~1
          val ok = ref true
          fun checkDegs u =
            if u >= n orelse not (!ok) then ()
            else
              let val d = Array.sub (deg, u)
              in
                if d > 0 andalso !firstPos = ~1 then firstPos := u else ();
                if d mod 2 = 1 then
                  (if requireCircuit then ok := false
                   else if !odd1 = ~1 then odd1 := u
                   else if !odd2 = ~1 then odd2 := u
                   else ok := false)
                else ();
                checkDegs (u + 1)
              end
          val () = checkDegs 0
          val validStart =
            if not (!ok) then ~1
            else if !odd1 >= 0 andalso !odd2 >= 0 then !odd1
            else if !odd1 = ~1 andalso !odd2 = ~1 then !firstPos
            else ~1
        in
          if validStart < 0 then NONE
          else
            let
              val adjPtr = Array.array (n + 1, 0)
              val adjDst = DynArray.new (2 * !visEdges, 0)
              val adjEdge = DynArray.new (2 * !visEdges, 0)
              fun buildAdj u =
                if u >= n then Array.update (adjPtr, n, DynArray.length adjDst)
                else
                  (Array.update (adjPtr, u, DynArray.length adjDst);
                   if GraphCsr.viewHasNode (uvw, u) then
                     GraphCsr.viewFoldOut (fn (v, e, ()) =>
                       (DynArray.push (adjDst, v); DynArray.push (adjEdge, e))) () (uvw, u)
                   else ();
                   buildAdj (u + 1))
              val () = buildAdj 0
              val usedEdge = Array.array (m, false)
              val cursor = Array.tabulate (n, fn u => Array.sub (adjPtr, u))
              val nStk = DynArray.new (64, 0)
              val eStk = DynArray.new (64, ~1)
              val outN = DynArray.new (!visEdges + 1, 0)
              val outE = DynArray.new (!visEdges, 0)
              val () = (DynArray.push (nStk, validStart); DynArray.push (eStk, ~1))

              fun advanceCursor (hi, c) =
                if c >= hi then c
                else if Array.sub (usedEdge, DynArray.sub (adjEdge, c)) then advanceCursor (hi, c + 1)
                else c

              fun hierholzer () =
                if DynArray.length nStk = 0 then ()
                else
                  let
                    val top = DynArray.length nStk - 1
                    val u = DynArray.sub (nStk, top)
                    val hi = Array.sub (adjPtr, u + 1)
                    val c = advanceCursor (hi, Array.sub (cursor, u))
                  in
                    Array.update (cursor, u, c);
                    if c < hi then
                      let
                        val v = DynArray.sub (adjDst, c)
                        val e = DynArray.sub (adjEdge, c)
                      in
                        Array.update (cursor, u, c + 1);
                        Array.update (usedEdge, e, true);
                        DynArray.push (nStk, v);
                        DynArray.push (eStk, e);
                        hierholzer ()
                      end
                    else
                      let
                        val _ = dynPopInt nStk
                        val ein = dynPopInt eStk
                      in
                        DynArray.push (outN, u);
                        if ein >= 0 then DynArray.push (outE, ein) else ();
                        hierholzer ()
                      end
                  end
              val () = hierholzer ()
              fun dynToRevList a =
                let
                  val len = DynArray.length a
                  fun go (i, acc) = if i >= len then acc else go (i + 1, DynArray.sub (a, i) :: acc)
                in go (0, []) end
            in
              if DynArray.length outE <> !visEdges then NONE
              else SOME {
                nodes = dynToRevList outN,
                edges = dynToRevList outE
              }
            end
        end
    end

  fun eulerianCircuit vw = eulerianCore (vw, true)
  fun eulerianTrail vw = eulerianCore (vw, false)

  (* ---- Feedback Arc Set (Eades-Lin-Smyth O(V+E) & Berger-Shor) ---- *)

  fun collectRemovedEdges (vw : GraphCsr.view, n : int, order : node_id list) : edge_id list =
    let
      val pos = Array.array (n, ~1)
      fun assignPos (_, []) = ()
        | assignPos (i, u :: us) = (Array.update (pos, u, i); assignPos (i + 1, us))
      val () = assignPos (0, order)
      val removed = ref []
      fun scanU u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             let val pu = Array.sub (pos, u)
             in
               GraphCsr.viewFoldOut (fn (v, e, ()) =>
                 if pu >= Array.sub (pos, v) then removed := e :: !removed else ()) () (vw, u)
             end
           else ();
           scanU (u + 1))
    in
      scanU 0;
      sortUniqueInts (!removed)
    end

  fun fasEadesLinSmyth (vw : GraphCsr.view, n : int) : {order : node_id list, removedEdges : edge_id list} =
    let
      val active = Array.tabulate (n, fn u => GraphCsr.viewHasNode (vw, u))
      val outDeg = Array.array (n, 0)
      val inDeg = Array.array (n, 0)
      val maxDeg = ref 0
      val activeCount = ref 0

      fun countDegs u =
        if u >= n then ()
        else
          (if Array.sub (active, u) then
             (activeCount := !activeCount + 1;
              GraphCsr.viewFoldOut (fn (v, _, ()) =>
                if u <> v then
                  (Array.update (outDeg, u, Array.sub (outDeg, u) + 1);
                   Array.update (inDeg, v, Array.sub (inDeg, v) + 1))
                else ()) () (vw, u))
           else ();
           countDegs (u + 1))
      val () = countDegs 0

      fun findMaxDeg u =
        if u >= n then ()
        else
          (if Array.sub (active, u) then
             let val d = Int.max (Array.sub (outDeg, u), Array.sub (inDeg, u))
             in if d > !maxDeg then maxDeg := d else () end
           else ();
           findMaxDeg (u + 1))
      val () = findMaxDeg 0

      val offset = !maxDeg
      val numBuckets = 2 * offset + 1
      val bucketHead = Array.array (numBuckets, ~1)
      val prevNode = Array.array (n, ~1)
      val nextNode = Array.array (n, ~1)
      val inBucket = Array.array (n, ~1)
      val sinksQ = DynArray.new (32, 0)
      val sourcesQ = DynArray.new (32, 0)
      val sinkHead = ref 0
      val sourceHead = ref 0
      val maxBkt = ref 0

      fun insertBucket u =
        let
          val b = Array.sub (outDeg, u) - Array.sub (inDeg, u) + offset
          val h = Array.sub (bucketHead, b)
        in
          Array.update (inBucket, u, b);
          Array.update (prevNode, u, ~1);
          Array.update (nextNode, u, h);
          if h >= 0 then Array.update (prevNode, h, u) else ();
          Array.update (bucketHead, b, u);
          if b > !maxBkt then maxBkt := b else ()
        end

      fun removeBucket u =
        let val b = Array.sub (inBucket, u)
        in
          if b < 0 then ()
          else
            let
              val p = Array.sub (prevNode, u)
              val nx = Array.sub (nextNode, u)
            in
              if p >= 0 then Array.update (nextNode, p, nx)
              else Array.update (bucketHead, b, nx);
              if nx >= 0 then Array.update (prevNode, nx, p) else ();
              Array.update (inBucket, u, ~1);
              Array.update (prevNode, u, ~1);
              Array.update (nextNode, u, ~1)
            end
        end

      fun classifyAll u =
        if u >= n then ()
        else
          (if Array.sub (active, u) then
             if Array.sub (outDeg, u) = 0 then DynArray.push (sinksQ, u)
             else if Array.sub (inDeg, u) = 0 then DynArray.push (sourcesQ, u)
             else insertBucket u
           else ();
           classifyAll (u + 1))
      val () = classifyAll 0

      val s1 = ref []
      val s2 = ref []

      fun deleteVertex u =
        if not (Array.sub (active, u)) then ()
        else
          (Array.update (active, u, false);
           activeCount := !activeCount - 1;
           removeBucket u;
           GraphCsr.viewFoldOut (fn (v, _, ()) =>
             if v <> u andalso Array.sub (active, v) then
               let val d = Array.sub (inDeg, v) - 1
               in
                 Array.update (inDeg, v, d);
                 if d = 0 then (removeBucket v; DynArray.push (sourcesQ, v))
                 else if Array.sub (inBucket, v) >= 0 then (removeBucket v; insertBucket v)
                 else ()
               end
             else ()) () (vw, u);
           GraphCsr.viewFoldIn (fn (w, _, ()) =>
             if w <> u andalso Array.sub (active, w) then
               let val d = Array.sub (outDeg, w) - 1
               in
                 Array.update (outDeg, w, d);
                 if d = 0 then (removeBucket w; DynArray.push (sinksQ, w))
                 else if Array.sub (inBucket, w) >= 0 then (removeBucket w; insertBucket w)
                 else ()
               end
             else ()) () (vw, u))

      fun drainSinks () =
        if !sinkHead >= DynArray.length sinksQ then false
        else
          let val u = DynArray.sub (sinksQ, !sinkHead)
          in
            sinkHead := !sinkHead + 1;
            if Array.sub (active, u) then (deleteVertex u; s2 := u :: !s2; true)
            else drainSinks ()
          end

      fun drainSources () =
        if !sourceHead >= DynArray.length sourcesQ then false
        else
          let val u = DynArray.sub (sourcesQ, !sourceHead)
          in
            sourceHead := !sourceHead + 1;
            if Array.sub (active, u) then (deleteVertex u; s1 := u :: !s1; true)
            else drainSources ()
          end

      fun pickMaxBucket () =
        if !maxBkt < 0 then ~1
        else
          let val h = Array.sub (bucketHead, !maxBkt)
          in
            if h >= 0 then h
            else (maxBkt := !maxBkt - 1; pickMaxBucket ())
          end

      fun loop () =
        if !activeCount <= 0 then ()
        else if drainSinks () then loop ()
        else if drainSources () then loop ()
        else
          let val u = pickMaxBucket ()
          in
            if u >= 0 then (deleteVertex u; s1 := u :: !s1; loop ())
            else ()
          end

      val () = loop ()
      val order = List.rev (!s1) @ (!s2)
    in
      {order = order, removedEdges = collectRemovedEdges (vw, n, order)}
    end

  fun fasBergerShor (vw : GraphCsr.view, n : int) : {order : node_id list, removedEdges : edge_id list} =
    let
      val active = Array.tabulate (n, fn u => GraphCsr.viewHasNode (vw, u))
      val outDeg = Array.array (n, 0)
      val inDeg = Array.array (n, 0)
      fun countDegs u =
        if u >= n then ()
        else
          (if Array.sub (active, u) then
             GraphCsr.viewFoldOut (fn (v, _, ()) =>
               if u <> v then
                 (Array.update (outDeg, u, Array.sub (outDeg, u) + 1);
                  Array.update (inDeg, v, Array.sub (inDeg, v) + 1))
               else ()) () (vw, u)
           else ();
           countDegs (u + 1))
      val () = countDegs 0

      val left = ref []
      val right = ref []

      fun step u =
        if u >= n then ()
        else
          (if Array.sub (active, u) then
             let
               val od = Array.sub (outDeg, u)
               val id = Array.sub (inDeg, u)
             in
               Array.update (active, u, false);
               if od >= id then left := u :: !left else right := u :: !right;
               GraphCsr.viewFoldOut (fn (v, _, ()) =>
                 if v <> u andalso Array.sub (active, v) then
                   Array.update (inDeg, v, Array.sub (inDeg, v) - 1)
                 else ()) () (vw, u);
               GraphCsr.viewFoldIn (fn (w, _, ()) =>
                 if w <> u andalso Array.sub (active, w) then
                   Array.update (outDeg, w, Array.sub (outDeg, w) - 1)
                 else ()) () (vw, u)
             end
           else ();
           step (u + 1))
      val () = step 0
      val order = List.rev (!left) @ (!right)
    in
      {order = order, removedEdges = collectRemovedEdges (vw, n, order)}
    end

  fun feedbackArcSet (alg : fas_algorithm) (vw : GraphCsr.view)
      : {order : node_id list, removedEdges : edge_id list} =
    let
      val () = ensureDirectedView ("feedbackArcSet", vw)
      val n = GraphCsr.viewNodeCount vw
    in
      case alg of
        FasEadesLinSmyth => fasEadesLinSmyth (vw, n)
      | FasBergerShor => fasBergerShor (vw, n)
    end
end
