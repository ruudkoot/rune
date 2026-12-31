(* Shortest paths, all-pairs paths, k-shortest paths, iFub diameter, minimum
   spanning trees, arborescences, and 2-approximate Steiner trees.

   Implements: GRAPH_PATH *)
structure GraphPath :> GRAPH_PATH =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type path = {
    nodes : node_id list,
    edges : edge_id list,
    cost : real
  }

  type sssp_result = {
    source : node_id,
    dist : real vector,
    parentEdge : edge_id option vector,
    parentNode : node_id option vector
  }

  datatype neg_cycle_result =
      ShortestPaths of sssp_result
    | NegativeCycle of {
        nodes : node_id list,
        edges : edge_id list,
        cost : real
      }

  type apsp_result = {
    nodeCount : int,
    dist : real vector,
    nextEdge : edge_id option vector,
    nextNode : node_id option vector
  }

  type diameter_result = {
    diameter : real,
    radius : real,
    eccentricity : real vector,
    diameterPair : (node_id * node_id) option
  }

  type mst_result = {
    edges : edge_id list,
    totalWeight : real,
    components : int
  }

  type arborescence_result = {
    root : node_id,
    edges : edge_id list,
    parentEdge : edge_id option vector,
    totalWeight : real
  }

  type steiner_result = {
    terminals : node_id list,
    edges : edge_id list,
    nodes : node_id list,
    totalWeight : real
  }

  fun checkNodeInRange (n : int, u : node_id) : unit =
    if u < 0 orelse u >= n then
      GraphError.fail (GraphError.InvalidNode,
        "node " ^ Int.toString u ^ " out of range 0.." ^ Int.toString (n - 1))
    else ()

  fun checkVisibleNode (vw : GraphCsr.view, u : node_id) : unit =
    let val n = GraphCsr.viewNodeCount vw
    in
      checkNodeInRange (n, u);
      if not (GraphCsr.viewHasNode (vw, u)) then
        GraphError.fail (GraphError.InvalidNode,
          "node " ^ Int.toString u ^ " is filtered out")
      else ()
    end

  fun checkFiniteWeight (w : real) : unit =
    if not (Real.isFinite w) then
      GraphError.fail (GraphError.InvalidArgument, "non-finite edge weight")
    else ()

  fun checkNonNegWeight (w : real) : unit =
    if not (Real.isFinite w) orelse w < 0.0 then
      GraphError.fail (GraphError.InvalidArgument,
        "negative or non-finite edge weight")
    else ()

  fun activeNodesList (vw : GraphCsr.view) : node_id list =
    let
      val n = GraphCsr.viewNodeCount vw
      fun loop (i, acc) =
        if i < 0 then acc
        else if GraphCsr.viewHasNode (vw, i) then loop (i - 1, i :: acc)
        else loop (i - 1, acc)
    in
      loop (n - 1, [])
    end

  (* ---- Indexed 4-ary min-heap on 0 .. n - 1 ---- *)

  type heap4 = {
    nodes : int array,
    keys : real array,
    pos : int array,
    sz : int ref
  }

  fun newHeap4 (n : int) : heap4 =
    {
      nodes = Array.array (n, 0),
      keys = Array.array (n, 0.0),
      pos = Array.array (n, ~1),
      sz = ref 0
    }

  fun heap4Empty (h : heap4) : bool = !(#sz h) = 0

  fun heap4Swap (h : heap4, i : int, j : int) : unit =
    let
      val ns = #nodes h
      val ks = #keys h
      val ps = #pos h
      val ui = Array.sub (ns, i)
      val uj = Array.sub (ns, j)
      val ki = Array.sub (ks, i)
      val kj = Array.sub (ks, j)
    in
      Array.update (ns, i, uj);
      Array.update (ns, j, ui);
      Array.update (ks, i, kj);
      Array.update (ks, j, ki);
      Array.update (ps, uj, i);
      Array.update (ps, ui, j)
    end

  fun heap4SiftUp (h : heap4, i0 : int) : unit =
    let
      val ns = #nodes h
      val ks = #keys h
      val ps = #pos h
      val u = Array.sub (ns, i0)
      val k = Array.sub (ks, i0)
      fun loop i =
        if i = 0 then
          (Array.update (ns, 0, u);
           Array.update (ks, 0, k);
           Array.update (ps, u, 0))
        else
          let
            val p = (i - 1) div 4
            val kp = Array.sub (ks, p)
          in
            if k < kp then
              let val up = Array.sub (ns, p)
              in
                Array.update (ns, i, up);
                Array.update (ks, i, kp);
                Array.update (ps, up, i);
                loop p
              end
            else
              (Array.update (ns, i, u);
               Array.update (ks, i, k);
               Array.update (ps, u, i))
          end
    in
      loop i0
    end

  fun heap4SiftDown (h : heap4, i0 : int) : unit =
    let
      val ns = #nodes h
      val ks = #keys h
      val ps = #pos h
      val n = !(#sz h)
      val u = Array.sub (ns, i0)
      val k = Array.sub (ks, i0)
      fun loop i =
        let
          val c1 = 4 * i + 1
        in
          if c1 >= n then
            (Array.update (ns, i, u);
             Array.update (ks, i, k);
             Array.update (ps, u, i))
          else
            let
              val lim = Int.min (n, c1 + 4)
              fun bestChild (c, bestI, bestK) =
                if c >= lim then (bestI, bestK)
                else
                  let val kc = Array.sub (ks, c)
                  in
                    if kc < bestK then bestChild (c + 1, c, kc)
                    else bestChild (c + 1, bestI, bestK)
                  end
              val (bi, bk) = bestChild (c1 + 1, c1, Array.sub (ks, c1))
            in
              if bk < k then
                let val ub = Array.sub (ns, bi)
                in
                  Array.update (ns, i, ub);
                  Array.update (ks, i, bk);
                  Array.update (ps, ub, i);
                  loop bi
                end
              else
                (Array.update (ns, i, u);
                 Array.update (ks, i, k);
                 Array.update (ps, u, i))
            end
        end
    in
      loop i0
    end

  fun heap4PushOrDecrease (h : heap4, u : node_id, k : real) : unit =
    let
      val ps = #pos h
      val idx = Array.sub (ps, u)
    in
      if idx < 0 then
        let
          val szRef = #sz h
          val i = !szRef
        in
          szRef := i + 1;
          Array.update (#nodes h, i, u);
          Array.update (#keys h, i, k);
          Array.update (ps, u, i);
          heap4SiftUp (h, i)
        end
      else if k < Array.sub (#keys h, idx) then
        (Array.update (#keys h, idx, k);
         heap4SiftUp (h, idx))
      else ()
    end

  fun heap4PopMin (h : heap4) : (node_id * real) option =
    let val szRef = #sz h
    in
      if !szRef = 0 then NONE
      else
        let
          val ns = #nodes h
          val ks = #keys h
          val ps = #pos h
          val u = Array.sub (ns, 0)
          val k = Array.sub (ks, 0)
          val last = !szRef - 1
        in
          szRef := last;
          Array.update (ps, u, ~1);
          if last > 0 then
            let
              val uLast = Array.sub (ns, last)
              val kLast = Array.sub (ks, last)
            in
              Array.update (ns, 0, uLast);
              Array.update (ks, 0, kLast);
              Array.update (ps, uLast, 0);
              heap4SiftDown (h, 0)
            end
          else ();
          SOME (u, k)
        end
    end

  (* ---- Generic min-heap (4-ary) for Yen candidate paths & Kruskal ---- *)

  type 'a gen_heap4 = {
    cmp : 'a * 'a -> order,
    arr : 'a DynArray.t
  }

  fun newGenHeap4 (cmp : 'a * 'a -> order, dummy : 'a) : 'a gen_heap4 =
    {cmp = cmp, arr = DynArray.new (16, dummy)}

  fun genHeap4Push (h : 'a gen_heap4, x : 'a) : unit =
    let
      val arr = #arr h
      val cmp = #cmp h
      val idx0 = DynArray.length arr
      val () = DynArray.push (arr, x)
      fun siftUp i =
        if i = 0 then DynArray.update (arr, 0, x)
        else
          let
            val p = (i - 1) div 4
            val xp = DynArray.sub (arr, p)
          in
            case cmp (x, xp) of
              LESS => (DynArray.update (arr, i, xp); siftUp p)
            | _ => DynArray.update (arr, i, x)
          end
    in
      siftUp idx0
    end

  fun genHeap4Pop (h : 'a gen_heap4) : 'a option =
    let
      val arr = #arr h
      val cmp = #cmp h
      val n = DynArray.length arr
    in
      if n = 0 then NONE
      else
        let
          val top = DynArray.sub (arr, 0)
          val lastOpt = DynArray.pop arr
        in
          if n = 1 then SOME top
          else
            let
              val x = valOf lastOpt
              val n' = n - 1
              fun siftDown i =
                let val c1 = 4 * i + 1
                in
                  if c1 >= n' then DynArray.update (arr, i, x)
                  else
                    let
                      val lim = Int.min (n', c1 + 4)
                      fun best (c, bi, bx) =
                        if c >= lim then (bi, bx)
                        else
                          let val xc = DynArray.sub (arr, c)
                          in
                            case cmp (xc, bx) of
                              LESS => best (c + 1, c, xc)
                            | _ => best (c + 1, bi, bx)
                          end
                      val (bi, bx) = best (c1 + 1, c1, DynArray.sub (arr, c1))
                    in
                      case cmp (bx, x) of
                        LESS => (DynArray.update (arr, i, bx); siftDown bi)
                      | _ => DynArray.update (arr, i, x)
                    end
                end
            in
              siftDown 0;
              SOME top
            end
        end
    end

  (* ---- Path reconstruction ---- *)

  fun extractPath (res : sssp_result, dst : node_id) : path option =
    let
      val distVec = #dist res
      val n = Vector.length distVec
      val () = checkNodeInRange (n, dst)
      val d = Vector.sub (distVec, dst)
    in
      if not (Real.isFinite d) then NONE
      else
        let
          val pNode = #parentNode res
          val pEdge = #parentEdge res
          val src = #source res
          val seen = Array.array (n, false)
          fun walk (cur, ns, es) =
            if cur = src then SOME {nodes = cur :: ns, edges = es, cost = d}
            else if Array.sub (seen, cur) then NONE
            else
              (Array.update (seen, cur, true);
               case (Vector.sub (pNode, cur), Vector.sub (pEdge, cur)) of
                 (SOME p, SOME e) => walk (p, cur :: ns, e :: es)
               | _ => NONE)
        in
          walk (dst, [], [])
        end
    end

  fun apspDist (apsp : apsp_result, src : node_id, dst : node_id) : real =
    let val n = #nodeCount apsp
    in
      checkNodeInRange (n, src);
      checkNodeInRange (n, dst);
      Vector.sub (#dist apsp, src * n + dst)
    end

  fun extractApspPath (apsp : apsp_result, src : node_id, dst : node_id) : path option =
    let
      val n = #nodeCount apsp
      val () = checkNodeInRange (n, src)
      val () = checkNodeInRange (n, dst)
      val d = Vector.sub (#dist apsp, src * n + dst)
    in
      if not (Real.isFinite d) then NONE
      else if src = dst then SOME {nodes = [src], edges = [], cost = 0.0}
      else
        let
          val nextN = #nextNode apsp
          val nextE = #nextEdge apsp
          fun walk (cur, steps, nsRev, esRev) =
            if cur = dst then
              SOME {nodes = List.rev (dst :: nsRev), edges = List.rev esRev, cost = d}
            else if steps >= n then NONE
            else
              case (Vector.sub (nextN, cur * n + dst), Vector.sub (nextE, cur * n + dst)) of
                (SOME nxt, SOME e) => walk (nxt, steps + 1, cur :: nsRev, e :: esRev)
              | _ => NONE
        in
          walk (src, 0, [], [])
        end
    end

  (* ---- BFS single-source shortest paths ---- *)

  fun bfsSssp (vw : GraphCsr.view, src : node_id) : sssp_result =
    let
      val () = checkVisibleNode (vw, src)
      val n = GraphCsr.viewNodeCount vw
      val dist = Array.array (n, Real.posInf)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val q = Array.array (n, 0)
      val tail = ref 1
      val () = (Array.update (dist, src, 0.0); Array.update (q, 0, src))
      fun loop head =
        if head >= !tail then ()
        else
          let
            val u = Array.sub (q, head)
            val du = Array.sub (dist, u)
            val nd = du + 1.0
          in
            GraphCsr.viewFoldOut (fn (v, e, ()) =>
              if not (Real.isFinite (Array.sub (dist, v))) then
                (Array.update (dist, v, nd);
                 Array.update (pEdge, v, SOME e);
                 Array.update (pNode, v, SOME u);
                 Array.update (q, !tail, v);
                 tail := !tail + 1)
              else ()) () (vw, u);
            loop (head + 1)
          end
      val () = loop 0
    in
      {
        source = src,
        dist = Array.vector dist,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  (* ---- Dijkstra (4-ary min-heap) ---- *)

  fun dijkstra (vw : GraphCsr.view, src : node_id) : sssp_result =
    let
      val () = checkVisibleNode (vw, src)
      val n = GraphCsr.viewNodeCount vw
      val dist = Array.array (n, Real.posInf)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val h = newHeap4 n
      val () = (Array.update (dist, src, 0.0); heap4PushOrDecrease (h, src, 0.0))
      fun loop () =
        case heap4PopMin h of
          NONE => ()
        | SOME (u, du) =>
            if du > Array.sub (dist, u) then loop ()
            else
              (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                let
                  val w = GraphCsr.viewEdgeWeight (vw, e)
                  val () = checkNonNegWeight w
                  val nd = du + w
                in
                  if nd < Array.sub (dist, v) then
                    (Array.update (dist, v, nd);
                     Array.update (pEdge, v, SOME e);
                     Array.update (pNode, v, SOME u);
                     heap4PushOrDecrease (h, v, nd))
                  else ()
                end) () (vw, u);
               loop ())
      val () = loop ()
    in
      {
        source = src,
        dist = Array.vector dist,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  (* ---- A* and target-directed Dijkstra ---- *)

  fun astar (vw : GraphCsr.view, src : node_id, dst : node_id, hFn : node_id -> real) : path option =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
      val hSrc = hFn src
      val () =
        if not (Real.isFinite hSrc) then
          GraphError.fail (GraphError.InvalidArgument, "non-finite A* heuristic")
        else ()
    in
      if src = dst then
        (* Still verify out-edges of src? No, 0-edge path from src to src has cost 0.0 *)
        SOME {nodes = [src], edges = [], cost = 0.0}
      else
        let
          val n = GraphCsr.viewNodeCount vw
          val gArr = Array.array (n, Real.posInf)
          val pEdge = Array.array (n, NONE)
          val pNode = Array.array (n, NONE)
          val hp = newHeap4 n
          val () = (Array.update (gArr, src, 0.0); heap4PushOrDecrease (hp, src, hSrc))
          fun loop () =
            case heap4PopMin hp of
              NONE => NONE
            | SOME (u, fu) =>
                let val gu = Array.sub (gArr, u)
                in
                  if u = dst then
                    let
                      val seen = Array.array (n, false)
                      fun build (cur, ns, es) =
                        if cur = src then SOME {nodes = cur :: ns, edges = es, cost = gu}
                        else if Array.sub (seen, cur) then NONE
                        else
                          (Array.update (seen, cur, true);
                           case (Array.sub (pNode, cur), Array.sub (pEdge, cur)) of
                             (SOME p, SOME e) => build (p, cur :: ns, e :: es)
                           | _ => NONE)
                    in
                      build (dst, [], [])
                    end
                  else
                    let
                      val hu = hFn u
                      val () =
                        if not (Real.isFinite hu) then
                          GraphError.fail (GraphError.InvalidArgument, "non-finite A* heuristic")
                        else ()
                    in
                      if fu > gu + hu + 1.0e~12 then loop ()
                      else
                        (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                          let
                            val w = GraphCsr.viewEdgeWeight (vw, e)
                            val () = checkNonNegWeight w
                            val cand = gu + w
                          in
                            if cand < Array.sub (gArr, v) then
                              let
                                val hv = hFn v
                                val () =
                                  if not (Real.isFinite hv) then
                                    GraphError.fail (GraphError.InvalidArgument, "non-finite A* heuristic")
                                  else ()
                              in
                                Array.update (gArr, v, cand);
                                Array.update (pEdge, v, SOME e);
                                Array.update (pNode, v, SOME u);
                                heap4PushOrDecrease (hp, v, cand + hv)
                              end
                            else ()
                          end) () (vw, u);
                         loop ())
                    end
                end
        in
          loop ()
        end
    end

  fun dijkstraPath (vw : GraphCsr.view, src : node_id, dst : node_id) : path option =
    astar (vw, src, dst, fn _ => 0.0)

  (* ---- 0-1 BFS ---- *)

  fun bfs01 (vw : GraphCsr.view, src : node_id) : sssp_result =
    let
      val () = checkVisibleNode (vw, src)
      val n = GraphCsr.viewNodeCount vw
      val dist = Array.array (n, Real.posInf)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val settled = Array.array (n, false)
      val cap = Int.max (16, 2 * n + 4)
      val bufRef = ref (Array.array (cap, 0))
      val capRef = ref cap
      val headRef = ref 0
      val tailRef = ref 0
      val lenRef = ref 0

      fun grow () =
        let
          val oldCap = !capRef
          val newCap = oldCap * 2
          val oldBuf = !bufRef
          val newBuf = Array.array (newCap, 0)
          val h0 = !headRef
          val cnt = !lenRef
          fun copy i =
            if i >= cnt then ()
            else (Array.update (newBuf, i, Array.sub (oldBuf, (h0 + i) mod oldCap)); copy (i + 1))
        in
          copy 0;
          bufRef := newBuf;
          capRef := newCap;
          headRef := 0;
          tailRef := cnt
        end

      fun pushFront u =
        (if !lenRef = !capRef then grow () else ();
         let
           val c = !capRef
           val h' = (!headRef - 1 + c) mod c
         in
           headRef := h';
           Array.update (!bufRef, h', u);
           lenRef := !lenRef + 1
         end)

      fun pushBack u =
        (if !lenRef = !capRef then grow () else ();
         let
           val c = !capRef
           val t = !tailRef
         in
           Array.update (!bufRef, t, u);
           tailRef := (t + 1) mod c;
           lenRef := !lenRef + 1
         end)

      fun popFront () =
        if !lenRef = 0 then NONE
        else
          let
            val c = !capRef
            val h = !headRef
            val u = Array.sub (!bufRef, h)
          in
            headRef := (h + 1) mod c;
            lenRef := !lenRef - 1;
            SOME u
          end

      val () = (Array.update (dist, src, 0.0); pushFront src)
      fun loop () =
        case popFront () of
          NONE => ()
        | SOME u =>
            if Array.sub (settled, u) then loop ()
            else
              let val du = Array.sub (dist, u)
              in
                Array.update (settled, u, true);
                GraphCsr.viewFoldOut (fn (v, e, ()) =>
                  let
                    val w = GraphCsr.viewEdgeWeight (vw, e)
                    val isZero = Real.== (w, 0.0)
                    val isOne = Real.== (w, 1.0)
                    val () =
                      if not isZero andalso not isOne then
                        GraphError.fail (GraphError.InvalidArgument,
                          "bfs01 requires edge weights 0.0 or 1.0")
                      else ()
                    val nd = du + (if isZero then 0.0 else 1.0)
                  in
                    if nd < Array.sub (dist, v) then
                      (Array.update (dist, v, nd);
                       Array.update (pEdge, v, SOME e);
                       Array.update (pNode, v, SOME u);
                       if isZero then pushFront v else pushBack v)
                    else ()
                  end) () (vw, u);
                loop ()
              end
      val () = loop ()
    in
      {
        source = src,
        dist = Array.vector dist,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  (* ---- Dial's bucketed shortest paths ---- *)

  fun dial (maxW : int) (vw : GraphCsr.view, src : node_id) : sssp_result =
    let
      val () =
        if maxW < 0 then
          GraphError.fail (GraphError.InvalidArgument, "dial maxW must be non-negative")
        else if maxW > 1000000 then
          GraphError.fail (GraphError.LimitExceeded, "dial maxW exceeds bucket cap 1000000")
        else ()
      val () = checkVisibleNode (vw, src)
      val n = GraphCsr.viewNodeCount vw
      val nb = maxW + 1
      val distInt = Array.array (n, ~1)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val settled = Array.array (n, false)
      val buckets = Array.array (nb, [])
      val nonEmpty = ref 1

      val () = (Array.update (distInt, src, 0); Array.update (buckets, 0, [src]))

      fun processNode u =
        if Array.sub (settled, u) then ()
        else
          let val du = Array.sub (distInt, u)
          in
            Array.update (settled, u, true);
            GraphCsr.viewFoldOut (fn (v, e, ()) =>
              let
                val w = GraphCsr.viewEdgeWeight (vw, e)
                val () = checkNonNegWeight w
                val wi = Real.round w handle Overflow => ~1
                val () =
                  if wi < 0 orelse wi > maxW orelse not (Real.== (w, Real.fromInt wi)) then
                    GraphError.fail (GraphError.InvalidArgument,
                      "dial edge weight must be an integer in 0.." ^ Int.toString maxW)
                  else ()
                val nd = du + wi
                val dv = Array.sub (distInt, v)
              in
                if dv < 0 orelse nd < dv then
                  let val b = nd mod nb
                  in
                    Array.update (distInt, v, nd);
                    Array.update (pEdge, v, SOME e);
                    Array.update (pNode, v, SOME u);
                    if null (Array.sub (buckets, b)) then nonEmpty := !nonEmpty + 1 else ();
                    Array.update (buckets, b, v :: Array.sub (buckets, b))
                  end
                else ()
              end) () (vw, u)
          end

      fun loop d =
        if !nonEmpty = 0 then ()
        else
          let
            val b = d mod nb
            val xs = Array.sub (buckets, b)
          in
            case xs of
              [] => loop (d + 1)
            | _ =>
                (Array.update (buckets, b, []);
                 nonEmpty := !nonEmpty - 1;
                 List.app processNode xs;
                 loop d)
          end

      val () = loop 0
      val distVec = Vector.tabulate (n, fn i =>
        let val d = Array.sub (distInt, i)
        in if d < 0 then Real.posInf else Real.fromInt d end)
    in
      {
        source = src,
        dist = distVec,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  (* ---- Error-free double-double helpers for Bellman-Ford / SPFA cancellation immunity ---- *)

  fun ddAdd (aHi : real, aLo : real, w : real) : real * real =
    let val s = aHi + w
    in
      if not (Real.isFinite s) then (s, 0.0)
      else
        let
          val v1 = s - aHi
          val e1 = (aHi - (s - v1)) + (w - v1)
          val lo0 = aLo + e1
          val nh = s + lo0
        in
          if not (Real.isFinite nh) then (nh, 0.0)
          else
            let
              val v2 = nh - s
              val nl = (s - (nh - v2)) + (lo0 - v2)
            in
              (nh, nl)
            end
        end
    end

  fun ddLt (aHi : real, aLo : real, bHi : real, bLo : real) : bool =
    aHi < bHi orelse (Real.== (aHi, bHi) andalso aLo < bLo)

  (* ---- Helper: extract negative cycle witness from parentNode / parentEdge ---- *)

  fun extractCycleWitness (vw : GraphCsr.view, n : int,
                           pNode : node_id option array,
                           pEdge : edge_id option array,
                           startV : node_id) : neg_cycle_result option =
    let
      (* Walk n steps back to guarantee entering the cycle *)
      fun stepBack (cur, k) =
        if k <= 0 then SOME cur
        else
          case Array.sub (pNode, cur) of
            NONE => NONE
          | SOME p => stepBack (p, k - 1)
    in
      case stepBack (startV, n) of
        NONE => NONE
      | SOME cycStart =>
          let
            val inCyc = Array.array (n, false)
            fun walk (cur, ns, es, sumHi, sumLo) =
              if Array.sub (inCyc, cur) andalso cur = cycStart then
                SOME (cur :: ns, es, sumHi + sumLo)
              else if Array.sub (inCyc, cur) then NONE
              else
                (Array.update (inCyc, cur, true);
                 case (Array.sub (pNode, cur), Array.sub (pEdge, cur)) of
                   (SOME p, SOME e) =>
                     let
                       val w = GraphCsr.viewEdgeWeight (vw, e)
                       val (nh, nl) = ddAdd (sumHi, sumLo, w)
                     in
                       walk (p, cur :: ns, e :: es, nh, nl)
                     end
                 | _ => NONE)
          in
            case walk (cycStart, [], [], 0.0, 0.0) of
              SOME (ns, es, cost) =>
                if cost < 0.0 then SOME (NegativeCycle {nodes = ns, edges = es, cost = cost})
                else NONE
            | NONE => NONE
          end
    end

  (* O(V) iterative scan of predecessor graph for any negative cycle (handles -inf / extreme cancellation). *)
  fun scanParentCycle (vw : GraphCsr.view, n : int, activeNodes : node_id list,
                       pNode : node_id option array, pEdge : edge_id option array) : neg_cycle_result option =
    let
      val color = Array.array (n, 0)
      val path = DynArray.new (Int.max (16, n), 0)
      fun checkNodes [] = NONE
        | checkNodes (start :: rest) =
            if Array.sub (color, start) <> 0 then checkNodes rest
            else
              let
                val () = DynArray.clear path
                fun walk cur =
                  case Array.sub (color, cur) of
                    1 => extractCycleWitness (vw, n, pNode, pEdge, cur)
                  | 2 => NONE
                  | _ =>
                      (Array.update (color, cur, 1);
                       DynArray.push (path, cur);
                       case Array.sub (pNode, cur) of
                         NONE => NONE
                       | SOME p => walk p)
                val res = walk start
                val pLen = DynArray.length path
                fun markDone i =
                  if i >= pLen then ()
                  else (Array.update (color, DynArray.sub (path, i), 2); markDone (i + 1))
                val () = markDone 0
              in
                case res of
                  SOME r => SOME r
                | NONE => checkNodes rest
              end
    in
      checkNodes activeNodes
    end

  (* ---- Bellman-Ford ---- *)

  fun bellmanFord (vw : GraphCsr.view, src : node_id) : neg_cycle_result =
    let
      val () = checkVisibleNode (vw, src)
      val n = GraphCsr.viewNodeCount vw
      val distHi = Array.array (n, Real.posInf)
      val distLo = Array.array (n, 0.0)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
      val () = Array.update (distHi, src, 0.0)

      fun relaxAll () =
        let val changed = ref false
        in
          List.app (fn u =>
            let val duHi = Array.sub (distHi, u)
            in
              if duHi < Real.posInf then
                let val duLo = Array.sub (distLo, u)
                in
                  GraphCsr.viewFoldOut (fn (v, e, ()) =>
                    let
                      val w = GraphCsr.viewEdgeWeight (vw, e)
                      val () = checkFiniteWeight w
                      val (nh, nl) = ddAdd (duHi, duLo, w)
                    in
                      if ddLt (nh, nl, Array.sub (distHi, v), Array.sub (distLo, v)) then
                        (Array.update (distHi, v, nh);
                         Array.update (distLo, v, nl);
                         Array.update (pEdge, v, SOME e);
                         Array.update (pNode, v, SOME u);
                         changed := true)
                      else ()
                    end) () (vw, u)
                end
              else ()
            end) activeNodes;
          !changed
        end

      fun rounds r =
        if r <= 0 then ()
        else if relaxAll () then rounds (r - 1)
        else ()

      val () = rounds (Int.max (0, activeCnt - 1))

      (* Check for negative cycle *)
      val cycOpt =
        let
          fun scanNodes [] = NONE
            | scanNodes (u :: us) =
                let val duHi = Array.sub (distHi, u)
                in
                  if not (duHi < Real.posInf) then scanNodes us
                  else
                    let
                      val duLo = Array.sub (distLo, u)
                      val found = ref NONE
                      val () = GraphCsr.viewFoldOut (fn (v, e, ()) =>
                        if Option.isSome (!found) then ()
                        else
                          let
                            val w = GraphCsr.viewEdgeWeight (vw, e)
                            val () = checkFiniteWeight w
                            val (nh, nl) = ddAdd (duHi, duLo, w)
                          in
                            if ddLt (nh, nl, Array.sub (distHi, v), Array.sub (distLo, v)) then
                              (Array.update (distHi, v, nh);
                               Array.update (distLo, v, nl);
                               Array.update (pEdge, v, SOME e);
                               Array.update (pNode, v, SOME u);
                               case extractCycleWitness (vw, n, pNode, pEdge, v) of
                                 SOME res => found := SOME res
                               | NONE => ())
                            else ()
                          end) () (vw, u)
                    in
                      case !found of
                        SOME res => SOME res
                      | NONE => scanNodes us
                    end
                end
        in
          case scanNodes activeNodes of
            SOME res => SOME res
          | NONE => scanParentCycle (vw, n, activeNodes, pNode, pEdge)
        end
    in
      case cycOpt of
        SOME res => res
      | NONE =>
          ShortestPaths {
            source = src,
            dist = Array.vector distHi,
            parentEdge = Array.vector pEdge,
            parentNode = Array.vector pNode
          }
    end

  (* ---- SPFA ---- *)

  fun spfa (vw : GraphCsr.view, src : node_id) : neg_cycle_result =
    let
      val () = checkVisibleNode (vw, src)
      val n = GraphCsr.viewNodeCount vw
      val distHi = Array.array (n, Real.posInf)
      val distLo = Array.array (n, 0.0)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val inQ = Array.array (n, false)
      val pathLen = Array.array (n, 0)
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
      val snapBudget = ref (activeCnt * 2 + 16)
      val qCap = Int.max (16, n + 2)
      val qBuf = Array.array (qCap, 0)
      val qHead = ref 0
      val qTail = ref 0

      fun push u =
        if Array.sub (inQ, u) then ()
        else
          let val t = !qTail
          in
            Array.update (inQ, u, true);
            Array.update (qBuf, t, u);
            qTail := (t + 1) mod qCap
          end

      fun pop () =
        if !qHead = !qTail then NONE
        else
          let
            val h = !qHead
            val u = Array.sub (qBuf, h)
          in
            qHead := (h + 1) mod qCap;
            Array.update (inQ, u, false);
            SOME u
          end

      val () = (Array.update (distHi, src, 0.0); push src)

      fun loop () =
        case pop () of
          NONE =>
            (case scanParentCycle (vw, n, activeNodes, pNode, pEdge) of
               SOME res => res
             | NONE =>
                 ShortestPaths {
                   source = src,
                   dist = Array.vector distHi,
                   parentEdge = Array.vector pEdge,
                   parentNode = Array.vector pNode
                 })
        | SOME u =>
            let
              val duHi = Array.sub (distHi, u)
              val duLo = Array.sub (distLo, u)
              val puLen = Array.sub (pathLen, u)
              val cycFound = ref NONE
              val () = GraphCsr.viewFoldOut (fn (v, e, ()) =>
                if Option.isSome (!cycFound) then ()
                else
                  let
                    val w = GraphCsr.viewEdgeWeight (vw, e)
                    val () = checkFiniteWeight w
                    val (nh, nl) = ddAdd (duHi, duLo, w)
                  in
                    if ddLt (nh, nl, Array.sub (distHi, v), Array.sub (distLo, v)) then
                      let val pl = puLen + 1
                      in
                        Array.update (distHi, v, nh);
                        Array.update (distLo, v, nl);
                        Array.update (pEdge, v, SOME e);
                        Array.update (pNode, v, SOME u);
                        Array.update (pathLen, v, pl);
                        if pl >= activeCnt then
                          (case extractCycleWitness (vw, n, pNode, pEdge, v) of
                             SOME res => cycFound := SOME res
                           | NONE =>
                               if !snapBudget > 0 then
                                 (snapBudget := !snapBudget - 1; push v)
                               else ())
                        else push v
                      end
                    else ()
                  end) () (vw, u)
            in
              case !cycFound of
                SOME res => res
              | NONE => loop ()
            end
    in
      loop ()
    end

  (* ---- DAG shortest & longest paths ---- *)

  fun dagRelax (isLongest : bool) (vw : GraphCsr.view, src : node_id) : sssp_result =
    let
      val () = checkVisibleNode (vw, src)
      val ord =
        case GraphTraverse.topoSort vw of
          GraphTraverse.TopoOrder xs => xs
        | GraphTraverse.TopoCycle _ =>
            GraphError.fail (GraphError.NotDag, "graph contains a directed cycle")
      val n = GraphCsr.viewNodeCount vw
      val initVal = if isLongest then Real.negInf else Real.posInf
      val dist = Array.array (n, initVal)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val () = Array.update (dist, src, 0.0)
      val () = List.app (fn u =>
        let val du = Array.sub (dist, u)
        in
          GraphCsr.viewFoldOut (fn (v, e, ()) =>
            let
              val w = GraphCsr.viewEdgeWeight (vw, e)
              val () = checkFiniteWeight w
            in
              if Real.isFinite du then
                let
                  val nd = du + w
                  val better =
                    if isLongest then nd > Array.sub (dist, v)
                    else nd < Array.sub (dist, v)
                in
                  if better then
                    (Array.update (dist, v, nd);
                     Array.update (pEdge, v, SOME e);
                     Array.update (pNode, v, SOME u))
                  else ()
                end
              else ()
            end) () (vw, u)
        end) ord
    in
      {
        source = src,
        dist = Array.vector dist,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  fun dagShortestPaths args = dagRelax false args
  fun dagLongestPaths args = dagRelax true args

  (* ---- All-Pairs Shortest Paths: Johnson & Floyd-Warshall ---- *)

  fun johnsonApsp (vw : GraphCsr.view) : apsp_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
      val h = Array.array (n, 0.0)

      fun relaxAll () =
        let val changed = ref false
        in
          List.app (fn u =>
            let val hu = Array.sub (h, u)
            in
              GraphCsr.viewFoldOut (fn (v, e, ()) =>
                let
                  val w = GraphCsr.viewEdgeWeight (vw, e)
                  val () = checkFiniteWeight w
                  val nh = hu + w
                in
                  if nh < Array.sub (h, v) then
                    (Array.update (h, v, nh); changed := true)
                  else ()
                end) () (vw, u)
            end) activeNodes;
          !changed
        end

      fun bfRounds r =
        if r <= 0 then false
        else if relaxAll () then bfRounds (r - 1)
        else true

      val converged =
        if activeCnt = 0 then true
        else bfRounds activeCnt

      val () =
        if not converged andalso relaxAll () then
          GraphError.fail (GraphError.NegativeCycle,
            "johnsonApsp detected a negative-weight cycle")
        else ()

      val distMat = Array.array (n * n, Real.posInf)
      val nextEdgeMat = Array.array (n * n, NONE)
      val nextNodeMat = Array.array (n * n, NONE)

      val dArr = Array.array (n, Real.posInf)
      val fNode = Array.array (n, NONE)
      val fEdge = Array.array (n, NONE)
      val hp = newHeap4 n

      fun runSource s =
        let
          val hs = Array.sub (h, s)
          val rowOff = s * n
          val () = List.app (fn u =>
            (Array.update (dArr, u, Real.posInf);
             Array.update (fNode, u, NONE);
             Array.update (fEdge, u, NONE))) activeNodes
          val () = Array.update (dArr, s, 0.0)
          val () = Array.update (distMat, rowOff + s, 0.0)
          val () = heap4PushOrDecrease (hp, s, 0.0)

          fun loop () =
            case heap4PopMin hp of
              NONE => ()
            | SOME (u, du) =>
                if du > Array.sub (dArr, u) then loop ()
                else
                  let
                    val hu = Array.sub (h, u)
                    val fnU = Array.sub (fNode, u)
                    val feU = Array.sub (fEdge, u)
                  in
                    GraphCsr.viewFoldOut (fn (v, e, ()) =>
                      let
                        val w = GraphCsr.viewEdgeWeight (vw, e)
                        val wPrime = Real.max (0.0, w + hu - Array.sub (h, v))
                        val nd = du + wPrime
                      in
                        if nd < Array.sub (dArr, v) then
                          (Array.update (dArr, v, nd);
                           if u = s then
                             (Array.update (fNode, v, SOME v);
                              Array.update (fEdge, v, SOME e))
                           else
                             (Array.update (fNode, v, fnU);
                              Array.update (fEdge, v, feU));
                           heap4PushOrDecrease (hp, v, nd))
                        else ()
                      end) () (vw, u);
                    loop ()
                  end
          val () = loop ()
        in
          List.app (fn v =>
            let val dv = Array.sub (dArr, v)
            in
              if Real.isFinite dv then
                let val origD = if v = s then 0.0 else dv - hs + Array.sub (h, v)
                in
                  Array.update (distMat, rowOff + v, origD);
                  Array.update (nextNodeMat, rowOff + v, Array.sub (fNode, v));
                  Array.update (nextEdgeMat, rowOff + v, Array.sub (fEdge, v))
                end
              else ()
            end) activeNodes
        end

      val () = List.app runSource activeNodes
    in
      {
        nodeCount = n,
        dist = Array.vector distMat,
        nextEdge = Array.vector nextEdgeMat,
        nextNode = Array.vector nextNodeMat
      }
    end

  fun floydWarshall (vw : GraphCsr.view) : apsp_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val activeNodes = activeNodesList vw
      val distMat = Array.array (n * n, Real.posInf)
      val nextEdgeMat = Array.array (n * n, NONE)
      val nextNodeMat = Array.array (n * n, NONE)

      val () = List.app (fn u =>
        (Array.update (distMat, u * n + u, 0.0);
         GraphCsr.viewFoldOut (fn (v, e, ()) =>
           let
             val w = GraphCsr.viewEdgeWeight (vw, e)
             val () = checkFiniteWeight w
             val idx = u * n + v
           in
             if w < Array.sub (distMat, idx) then
               (Array.update (distMat, idx, w);
                Array.update (nextEdgeMat, idx, SOME e);
                Array.update (nextNodeMat, idx, SOME v))
             else ()
           end) () (vw, u))) activeNodes

      val () = List.app (fn k =>
        List.app (fn i =>
          let val dik = Array.sub (distMat, i * n + k)
          in
            if Real.isFinite dik then
              let
                val rowI = i * n
                val rowK = k * n
                val nik = Array.sub (nextNodeMat, rowI + k)
                val eik = Array.sub (nextEdgeMat, rowI + k)
              in
                List.app (fn j =>
                  let val dkj = Array.sub (distMat, rowK + j)
                  in
                    if Real.isFinite dkj then
                      let
                        val cand = dik + dkj
                        val ij = rowI + j
                      in
                        if cand < Array.sub (distMat, ij) then
                          (Array.update (distMat, ij, cand);
                           Array.update (nextNodeMat, ij, nik);
                           Array.update (nextEdgeMat, ij, eik))
                        else ()
                      end
                    else ()
                  end) activeNodes
              end
            else ()
          end) activeNodes) activeNodes

      val () = List.app (fn i =>
        if Array.sub (distMat, i * n + i) < 0.0 then
          GraphError.fail (GraphError.NegativeCycle,
            "floydWarshall detected a negative-weight cycle")
        else ()) activeNodes
    in
      {
        nodeCount = n,
        dist = Array.vector distMat,
        nextEdge = Array.vector nextEdgeMat,
        nextNode = Array.vector nextNodeMat
      }
    end

  (* ---- Yen's k-shortest loopless paths ---- *)

  fun yenKShortest (vw : GraphCsr.view, src : node_id, dst : node_id, k : int) : path list =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
      val () =
        if k < 0 then
          GraphError.fail (GraphError.InvalidArgument, "yenKShortest k must be non-negative")
        else ()
    in
      if k = 0 then []
      else if src = dst then [{nodes = [src], edges = [], cost = 0.0}]
      else
        let
          val n = GraphCsr.viewNodeCount vw
          val m = GraphCsr.viewEdgeCount vw
          val bannedNode = Array.array (n, false)
          val bannedEdge = Array.array (m, false)
          val dist = Array.array (n, Real.posInf)
          val pEdge = Array.array (n, NONE)
          val pNode = Array.array (n, NONE)
          val hp = newHeap4 n

          fun dijkstraMasked (spur : node_id) : path option =
            let
              val touched = ref []
              fun initNode u =
                (Array.update (dist, u, Real.posInf);
                 Array.update (pEdge, u, NONE);
                 Array.update (pNode, u, NONE);
                 Array.update (#pos hp, u, ~1))
              val () = #sz hp := 0
              val () = initNode spur
              val () = touched := [spur]
              val () = Array.update (dist, spur, 0.0)
              val () = heap4PushOrDecrease (hp, spur, 0.0)
              fun loop () =
                case heap4PopMin hp of
                  NONE => NONE
                | SOME (u, du) =>
                    if u = dst then
                      let
                        fun build (cur, ns, es) =
                          if cur = spur then SOME {nodes = cur :: ns, edges = es, cost = du}
                          else
                            case (Array.sub (pNode, cur), Array.sub (pEdge, cur)) of
                              (SOME p, SOME e) => build (p, cur :: ns, e :: es)
                            | _ => NONE
                      in
                        build (dst, [], [])
                      end
                    else if du > Array.sub (dist, u) then loop ()
                    else
                      (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                        let
                          val w = GraphCsr.viewEdgeWeight (vw, e)
                          val () = checkNonNegWeight w
                        in
                          if Array.sub (bannedNode, v) orelse Array.sub (bannedEdge, e) then ()
                          else
                            let
                              val nd = du + w
                              val dv = Array.sub (dist, v)
                            in
                              if not (Real.isFinite dv) then
                                (touched := v :: !touched;
                                 Array.update (dist, v, nd);
                                 Array.update (pEdge, v, SOME e);
                                 Array.update (pNode, v, SOME u);
                                 heap4PushOrDecrease (hp, v, nd))
                              else if nd < dv then
                                (Array.update (dist, v, nd);
                                 Array.update (pEdge, v, SOME e);
                                 Array.update (pNode, v, SOME u);
                                 heap4PushOrDecrease (hp, v, nd))
                              else ()
                            end
                        end) () (vw, u);
                       loop ())
              val res = loop ()
              val () = (#sz hp := 0; List.app initNode (!touched))
            in
              res
            end

          fun pathCmp (p1 : path, p2 : path) : order =
            case Real.compare (#cost p1, #cost p2) of
              EQUAL =>
                (case List.collate Int.compare (#nodes p1, #nodes p2) of
                   EQUAL => List.collate Int.compare (#edges p1, #edges p2)
                 | ord => ord)
            | ord => ord

          fun takeN (xs, 0) = []
            | takeN ([], _) = []
            | takeN (x :: xs, nLeft) = x :: takeN (xs, nLeft - 1)

          fun hashPath (ns : node_id list, es : edge_id list) : word =
            let
              val h1 = List.foldl (fn (x, h) =>
                h * 0w1315423911 + Word.fromInt x + 0w1) 0wx011c9dc5 ns
            in
              List.foldl (fn (x, h) =>
                h * 0w16777619 + Word.fromInt x + 0w3) h1 es
            end

          val seenBuckets = ref (Array.array (64, ([] : (node_id list * edge_id list) list)))
          val seenCount = ref 0

          fun rehashSeen () =
            let
              val oldArr = !seenBuckets
              val oldCap = Array.length oldArr
              val newCap = oldCap * 2
              val newArr = Array.array (newCap, ([] : (node_id list * edge_id list) list))
              val mask = Word.fromInt (newCap - 1)
              fun move i =
                if i >= oldCap then ()
                else
                  (List.app (fn key =>
                     let val idx = Word.toInt (Word.andb (hashPath key, mask))
                     in Array.update (newArr, idx, key :: Array.sub (newArr, idx)) end)
                     (Array.sub (oldArr, i));
                   move (i + 1))
            in
              move 0;
              seenBuckets := newArr
            end

          fun insertSeen (p : path) : bool =
            let
              val key = (#nodes p, #edges p)
              val arr = !seenBuckets
              val mask = Word.fromInt (Array.length arr - 1)
              val idx = Word.toInt (Word.andb (hashPath key, mask))
              val bucket = Array.sub (arr, idx)
            in
              if List.exists (fn (ns, es) => ns = #1 key andalso es = #2 key) bucket then
                false
              else
                (Array.update (arr, idx, key :: bucket);
                 seenCount := !seenCount + 1;
                 if !seenCount * 2 > Array.length arr then rehashSeen () else ();
                 true)
            end

          val dummyPath : path = {nodes = [], edges = [], cost = 0.0}
          val candHeap = newGenHeap4 (pathCmp, dummyPath)

          fun addCand (p : path) =
            if insertSeen p then genHeap4Push (candHeap, p) else ()
        in
          case dijkstraMasked src of
            NONE => []
          | SOME p0 =>
              let
                val _ = insertSeen p0
                fun findNext (i, foundRev) =
                  if i >= k then List.rev foundRev
                  else
                    let
                      val prev = hd foundRev
                      val pNodes = #nodes prev
                      val pEdges = #edges prev
                      val lenE = length pEdges

                      fun evalSpurs (j, rootNodesRev, rootEdgesRev, rootCost, remNodes, remEdges) =
                        if j >= lenE then ()
                        else
                          case (remNodes, remEdges) of
                            (spur :: nextNodes, spurE :: nextEdges) =>
                              let
                                val rNodes = List.rev (spur :: rootNodesRev)
                                val rEdges = List.rev rootEdgesRev
                                (* Ban nodes strictly before spur *)
                                val () = List.app (fn u => Array.update (bannedNode, u, true)) rootNodesRev
                                (* Ban edges used by previously found paths with identical root *)
                                val bannedEs = ref []
                                val () = List.app (fn fp =>
                                  if takeN (#nodes fp, j + 1) = rNodes
                                     andalso takeN (#edges fp, j) = rEdges
                                  then
                                    let val eBan = List.nth (#edges fp, j)
                                    in
                                      Array.update (bannedEdge, eBan, true);
                                      bannedEs := eBan :: !bannedEs
                                    end
                                  else ()) foundRev
                                val () =
                                  case dijkstraMasked spur of
                                    NONE => ()
                                  | SOME sp =>
                                      let
                                        val combNodes = List.revAppend (rootNodesRev, #nodes sp)
                                        val combEdges = List.revAppend (rootEdgesRev, #edges sp)
                                      in
                                        addCand {
                                          nodes = combNodes,
                                          edges = combEdges,
                                          cost = rootCost + #cost sp
                                        }
                                      end
                                val () = List.app (fn u => Array.update (bannedNode, u, false)) rootNodesRev
                                val () = List.app (fn e => Array.update (bannedEdge, e, false)) (!bannedEs)
                                val wE = GraphCsr.viewEdgeWeight (vw, spurE)
                              in
                                evalSpurs (j + 1, spur :: rootNodesRev, spurE :: rootEdgesRev,
                                  rootCost + wE, nextNodes, nextEdges)
                              end
                          | _ => ()

                      val () = evalSpurs (0, [], [], 0.0, pNodes, pEdges)
                    in
                      case genHeap4Pop candHeap of
                        NONE => List.rev foundRev
                      | SOME nxt => findNext (i + 1, nxt :: foundRev)
                    end
              in
                findNext (1, [p0])
              end
        end
    end

  (* ---- iFub exact diameter, eccentricity, and radius ---- *)

  fun ssspFast (vw : GraphCsr.view, src : node_id) : real array =
    let
      val n = GraphCsr.viewNodeCount vw
      val hasW = GraphCsr.hasWeights (GraphCsr.viewBase vw)
      val dist = Array.array (n, Real.posInf)
    in
      if not hasW then
        let
          val q = Array.array (n, 0)
          val tail = ref 1
          val () = (Array.update (dist, src, 0.0); Array.update (q, 0, src))
          fun loop head =
            if head >= !tail then ()
            else
              let
                val u = Array.sub (q, head)
                val nd = Array.sub (dist, u) + 1.0
              in
                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                  if not (Real.isFinite (Array.sub (dist, v))) then
                    (Array.update (dist, v, nd);
                     Array.update (q, !tail, v);
                     tail := !tail + 1)
                  else ()) () (vw, u);
                loop (head + 1)
              end
          val () = loop 0
        in
          dist
        end
      else
        let
          val hp = newHeap4 n
          val () = (Array.update (dist, src, 0.0); heap4PushOrDecrease (hp, src, 0.0))
          fun loop () =
            case heap4PopMin hp of
              NONE => ()
            | SOME (u, du) =>
                if du > Array.sub (dist, u) then loop ()
                else
                  (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                    let
                      val w = GraphCsr.viewEdgeWeight (vw, e)
                      val () = checkNonNegWeight w
                      val nd = du + w
                    in
                      if nd < Array.sub (dist, v) then
                        (Array.update (dist, v, nd);
                         heap4PushOrDecrease (hp, v, nd))
                      else ()
                    end) () (vw, u);
                   loop ())
          val () = loop ()
        in
          dist
        end
    end

  fun validateAllWeightsNonNeg (vw : GraphCsr.view) : unit =
    if not (GraphCsr.hasWeights (GraphCsr.viewBase vw)) then ()
    else
      let val m = GraphCsr.viewEdgeCount vw
      in
        let
          fun loop e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 checkNonNegWeight (GraphCsr.viewEdgeWeight (vw, e))
               else ();
               loop (e + 1))
        in
          loop 0
        end
      end

  fun maxDistFrom (dist : real array, activeNodes : node_id list) : real * node_id * bool =
    let
      fun loop ([], bestD, bestV, allReach) = (bestD, bestV, allReach)
        | loop (u :: us, bestD, bestV, allReach) =
            let val d = Array.sub (dist, u)
            in
              if not (Real.isFinite d) then
                loop (us, bestD, bestV, false)
              else if d > bestD then
                loop (us, d, u, allReach)
              else
                loop (us, bestD, bestV, allReach)
            end
    in
      loop (activeNodes, ~1.0, hd activeNodes, true)
    end

  fun ifubDiameter (vw : GraphCsr.view) : {diameter : real, pair : (node_id * node_id) option} =
    let
      val () = validateAllWeightsNonNeg vw
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
    in
      if activeCnt <= 1 then {diameter = 0.0, pair = NONE}
      else if GraphCsr.viewDirection vw = GraphCsr.Undirected then
        let
          (* Pick highest-degree visible vertex for sweep *)
          val start0 =
            List.foldl (fn (u, best) =>
              if GraphCsr.viewOutDegree (vw, u) > GraphCsr.viewOutDegree (vw, best) then u else best)
              (hd activeNodes) (tl activeNodes)
          val d0 = ssspFast (vw, start0)
          val (max0, farA, conn0) = maxDistFrom (d0, activeNodes)
        in
          if not conn0 then {diameter = Real.posInf, pair = NONE}
          else
            let
              (* 2-sweep from farA to farB *)
              val dA = ssspFast (vw, farA)
              val (maxA, farB, _) = maxDistFrom (dA, activeNodes)
              val dB = ssspFast (vw, farB)
              val (maxB, farC, _) = maxDistFrom (dB, activeNodes)
              val (lb0, pair0) =
                if maxB > maxA then (maxB, (farB, farC)) else (maxA, (farA, farB))
              (* Pick central vertex c closest to mid-distance between farA and farB *)
              val halfD = maxA * 0.5
              val c =
                List.foldl (fn (u, best) =>
                  let
                    val diffU = Real.abs (Array.sub (dA, u) - halfD)
                    val diffB = Real.abs (Array.sub (dA, best) - halfD)
                    val sumU = Array.sub (dA, u) + Array.sub (dB, u)
                    val sumB = Array.sub (dA, best) + Array.sub (dB, best)
                  in
                    if sumU < sumB - 1.0e~9 then u
                    else if Real.abs (sumU - sumB) <= 1.0e~9 andalso diffU < diffB then u
                    else best
                  end) start0 activeNodes
              val dC = ssspFast (vw, c)
              val (eccC, farFromC, _) = maxDistFrom (dC, activeNodes)
              val (lb1, pair1) =
                if eccC > lb0 then (eccC, (c, farFromC)) else (lb0, pair0)
              (* Sort active nodes by dist from c descending *)
              val sorted = ListSort.sort (fn (u, v) =>
                Real.compare (Array.sub (dC, v), Array.sub (dC, u))) activeNodes
              fun iFubLoop ([], lb, bestPair) = {diameter = lb, pair = SOME bestPair}
                | iFubLoop (u :: us, lb, bestPair) =
                    let val dcU = Array.sub (dC, u)
                    in
                      if 2.0 * dcU <= lb then
                        {diameter = lb, pair = SOME bestPair}
                      else if u = c orelse u = farA orelse u = farB then
                        iFubLoop (us, lb, bestPair)
                      else
                        let
                          val dU = ssspFast (vw, u)
                          val (eccU, farU, _) = maxDistFrom (dU, activeNodes)
                        in
                          if eccU > lb then iFubLoop (us, eccU, (u, farU))
                          else iFubLoop (us, lb, bestPair)
                        end
                    end
            in
              iFubLoop (sorted, lb1, pair1)
            end
        end
      else
        (* Directed or Mixed: requires strongly connected for finite diameter *)
        let
          val sccs = GraphTraverse.sccTarjan vw
          val activeSccCnt =
            List.foldl (fn (u, acc) =>
              if Vector.sub (#componentOf sccs, u) >= 0 then Int.max (acc, Vector.sub (#componentOf sccs, u) + 1)
              else acc) 0 activeNodes
        in
          if #count sccs > 1 orelse activeSccCnt <> 1 then
            {diameter = Real.posInf, pair = NONE}
          else
            let
              fun evalAll ([], bestD, bestPair) = {diameter = bestD, pair = bestPair}
                | evalAll (u :: us, bestD, bestPair) =
                    let
                      val dU = ssspFast (vw, u)
                      val (eccU, farU, conn) = maxDistFrom (dU, activeNodes)
                    in
                      if not conn then {diameter = Real.posInf, pair = NONE}
                      else if eccU > bestD then evalAll (us, eccU, SOME (u, farU))
                      else evalAll (us, bestD, bestPair)
                    end
            in
              evalAll (activeNodes, ~1.0, NONE)
            end
        end
    end

  fun eccentricity (vw : GraphCsr.view, src : node_id) : real =
    let
      val () = checkVisibleNode (vw, src)
      val () = validateAllWeightsNonNeg vw
      val activeNodes = activeNodesList vw
    in
      if length activeNodes <= 1 then 0.0
      else
        let
          val d = ssspFast (vw, src)
          val (ecc, _, conn) = maxDistFrom (d, activeNodes)
        in
          if conn then ecc else Real.posInf
        end
    end

  fun diameterAndRadius (vw : GraphCsr.view) : diameter_result =
    let
      val () = validateAllWeightsNonNeg vw
      val n = GraphCsr.viewNodeCount vw
      val activeNodes = activeNodesList vw
      val eccArr = Array.array (n, 0.0)
    in
      if null activeNodes then
        {diameter = 0.0, radius = 0.0, eccentricity = Array.vector eccArr, diameterPair = NONE}
      else if length activeNodes = 1 then
        {diameter = 0.0, radius = 0.0, eccentricity = Array.vector eccArr, diameterPair = NONE}
      else
        let
          val diam = ref ~1.0
          val rad = ref Real.posInf
          val pair = ref NONE
          val anyDisconnected = ref false
          val () = List.app (fn u =>
            let
              val d = ssspFast (vw, u)
              val (eccU, farU, conn) = maxDistFrom (d, activeNodes)
              val eVal = if conn then eccU else Real.posInf
            in
              Array.update (eccArr, u, eVal);
              if not conn then anyDisconnected := true
              else ();
              if eVal > !diam then (diam := eVal; if conn then pair := SOME (u, farU) else ())
              else ();
              if eVal < !rad then rad := eVal else ()
            end) activeNodes
        in
          {
            diameter = if !anyDisconnected then Real.posInf else !diam,
            radius = !rad,
            eccentricity = Array.vector eccArr,
            diameterPair = if !anyDisconnected then NONE else !pair
          }
        end
    end

  (* ---- Disjoint Set Union (iterative path halving) ---- *)

  fun dsuFind (parent : int array, x0 : int) : int =
    let
      fun loop x =
        let val px = Array.sub (parent, x)
        in
          if px = x then x
          else
            let val ppx = Array.sub (parent, px)
            in
              Array.update (parent, x, ppx);
              loop ppx
            end
        end
    in
      loop x0
    end

  fun dsuUnion (parent : int array, rank : int array, a : int, b : int) : bool =
    let
      val ra = dsuFind (parent, a)
      val rb = dsuFind (parent, b)
    in
      if ra = rb then false
      else
        let
          val rka = Array.sub (rank, ra)
          val rkb = Array.sub (rank, rb)
        in
          if rka < rkb then Array.update (parent, ra, rb)
          else if rka > rkb then Array.update (parent, rb, ra)
          else (Array.update (parent, rb, ra); Array.update (rank, ra, rka + 1));
          true
        end
    end

  (* ---- Minimum Spanning Trees: Kruskal, Prim, Boruvka ---- *)

  fun collectVisibleUndirectedEdges (vw : GraphCsr.view) : (edge_id * node_id * node_id * real) list =
    let
      val m = GraphCsr.viewEdgeCount vw
      fun loop (e, acc) =
        if e < 0 then acc
        else if GraphCsr.viewHasEdge (vw, e) then
          let
            val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
            val w = GraphCsr.viewEdgeWeight (vw, e)
            val () = checkFiniteWeight w
          in
            if u = v then loop (e - 1, acc)
            else loop (e - 1, (e, u, v, w) :: acc)
          end
        else loop (e - 1, acc)
    in
      loop (m - 1, [])
    end

  fun mstKruskal (vw : GraphCsr.view) : mst_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
      val edgesRaw = collectVisibleUndirectedEdges vw
      val sorted = ListSort.sort (fn ((e1, _, _, w1), (e2, _, _, w2)) =>
        case Real.compare (w1, w2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord) edgesRaw
      val parent = Array.tabulate (n, fn i => i)
      val rank = Array.array (n, 0)
      val chosen = ref []
      val totalW = ref 0.0
      val comps = ref activeCnt
      val () = List.app (fn (e, u, v, w) =>
        if dsuUnion (parent, rank, u, v) then
          (chosen := e :: !chosen;
           totalW := !totalW + w;
           comps := !comps - 1)
        else ()) sorted
    in
      {
        edges = List.rev (!chosen),
        totalWeight = !totalW,
        components = !comps
      }
    end

  fun mstPrim (vw : GraphCsr.view) : mst_result =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val activeNodes = activeNodesList uvw
      (* Validate all visible edge weights even on self-loops/unused edges *)
      val m = GraphCsr.viewEdgeCount uvw
      val () =
        let
          fun chk e =
            if e >= m then ()
            else (if GraphCsr.viewHasEdge (uvw, e) then
                    checkFiniteWeight (GraphCsr.viewEdgeWeight (uvw, e))
                  else ();
                  chk (e + 1))
        in chk 0 end
      val inTree = Array.array (n, false)
      val bestKey = Array.array (n, Real.posInf)
      val bestEdge = Array.array (n, ~1)
      val hp = newHeap4 n
      val chosen = ref []
      val totalW = ref 0.0
      val comps = ref 0

      fun relaxFrom u =
        GraphCsr.viewFoldOut (fn (v, e, ()) =>
          if Array.sub (inTree, v) then ()
          else
            let val w = GraphCsr.viewEdgeWeight (uvw, e)
            in
              if w < Array.sub (bestKey, v) then
                (Array.update (bestKey, v, w);
                 Array.update (bestEdge, v, e);
                 heap4PushOrDecrease (hp, v, w))
              else ()
            end) () (uvw, u)

      fun drainHeap () =
        case heap4PopMin hp of
          NONE => ()
        | SOME (u, ku) =>
            if Array.sub (inTree, u) then drainHeap ()
            else
              let val e = Array.sub (bestEdge, u)
              in
                Array.update (inTree, u, true);
                if e >= 0 then
                  (chosen := e :: !chosen;
                   totalW := !totalW + ku)
                else ();
                relaxFrom u;
                drainHeap ()
              end

      val () = List.app (fn r =>
        if Array.sub (inTree, r) then ()
        else
          (comps := !comps + 1;
           Array.update (inTree, r, true);
           relaxFrom r;
           drainHeap ())) activeNodes
    in
      {
        edges = List.rev (!chosen),
        totalWeight = !totalW,
        components = !comps
      }
    end

  fun mstBoruvka (vw : GraphCsr.view) : mst_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes
      val edgesRaw = collectVisibleUndirectedEdges vw
      val parent = Array.tabulate (n, fn i => i)
      val rank = Array.array (n, 0)
      val bestEdge = Array.array (n, ~1)
      val bestW = Array.array (n, Real.posInf)
      val bestU = Array.array (n, ~1)
      val bestV = Array.array (n, ~1)
      val chosen = ref []
      val totalW = ref 0.0
      val comps = ref activeCnt

      fun edgeBetter (e1, w1, e2, w2) =
        if e2 < 0 then true
        else
          case Real.compare (w1, w2) of
            LESS => true
          | GREATER => false
          | EQUAL => e1 < e2

      fun boruvkaRound () =
        if !comps <= 1 then ()
        else
          let
            val () = List.app (fn u =>
              let val r = dsuFind (parent, u)
              in
                Array.update (bestEdge, r, ~1);
                Array.update (bestW, r, Real.posInf)
              end) activeNodes
            val () = List.app (fn (e, u, v, w) =>
              let
                val ru = dsuFind (parent, u)
                val rv = dsuFind (parent, v)
              in
                if ru = rv then ()
                else
                  (if edgeBetter (e, w, Array.sub (bestEdge, ru), Array.sub (bestW, ru)) then
                     (Array.update (bestEdge, ru, e);
                      Array.update (bestW, ru, w);
                      Array.update (bestU, ru, u);
                      Array.update (bestV, ru, v))
                   else ();
                   if edgeBetter (e, w, Array.sub (bestEdge, rv), Array.sub (bestW, rv)) then
                     (Array.update (bestEdge, rv, e);
                      Array.update (bestW, rv, w);
                      Array.update (bestU, rv, u);
                      Array.update (bestV, rv, v))
                   else ())
              end) edgesRaw
            val merged = ref false
            val () = List.app (fn u =>
              let val e = Array.sub (bestEdge, u)
              in
                if e >= 0 andalso dsuFind (parent, u) = u then
                  let
                    val eu = Array.sub (bestU, u)
                    val ev = Array.sub (bestV, u)
                    val ew = Array.sub (bestW, u)
                  in
                    if dsuUnion (parent, rank, eu, ev) then
                      (chosen := e :: !chosen;
                       totalW := !totalW + ew;
                       comps := !comps - 1;
                       merged := true)
                    else ()
                  end
                else ()
              end) activeNodes
          in
            if !merged then boruvkaRound () else ()
          end

      val () = boruvkaRound ()
    in
      {
        edges = List.rev (!chosen),
        totalWeight = !totalW,
        components = !comps
      }
    end

  (* ---- Chu-Liu / Edmonds minimum spanning arborescence (iterative) ---- *)

  type arb_cand = {
    origEdge : edge_id,
    u : int,
    v : int,
    w : real,
    prevCand : int
  }

  type arb_level = {
    curN : int,
    curRoot : int,
    cands : arb_cand vector,
    bestCand : int array,
    inCycle : bool array,
    nodeToNext : int array
  }

  fun edmondsArborescence (vw : GraphCsr.view, root : node_id) : arborescence_result option =
    let
      val () = checkVisibleNode (vw, root)
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val activeNodes = activeNodesList vw
      val activeCnt = length activeNodes

      (* Check all visible edge weights are finite *)
      val () =
        let
          fun chk e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 checkFiniteWeight (GraphCsr.viewEdgeWeight (vw, e))
               else ();
               chk (e + 1))
        in chk 0 end

      (* Dense index mapping for active vertices 0 .. activeCnt - 1 *)
      val nodeToDense = Array.array (n, ~1)
      val denseToNode = Array.array (activeCnt, 0)
      val () =
        let
          fun fill (i, []) = ()
            | fill (i, u :: us) =
                (Array.update (nodeToDense, u, i);
                 Array.update (denseToNode, i, u);
                 fill (i + 1, us))
        in fill (0, activeNodes) end

      (* Reachability check from root via iterative BFS *)
      val reachableCnt =
        let
          val vis = Array.array (n, false)
          val q = Array.array (activeCnt, 0)
          val tail = ref 1
          val () = (Array.update (vis, root, true); Array.update (q, 0, root))
          fun bfs h =
            if h >= !tail then ()
            else
              let val u = Array.sub (q, h)
              in
                GraphCsr.viewFoldOut (fn (v, _, ()) =>
                  if not (Array.sub (vis, v)) then
                    (Array.update (vis, v, true);
                     Array.update (q, !tail, v);
                     tail := !tail + 1)
                  else ()) () (vw, u);
                bfs (h + 1)
              end
          val () = bfs 0
        in
          !tail
        end
    in
      if reachableCnt < activeCnt then NONE
      else if activeCnt <= 1 then
        SOME {
          root = root,
          edges = [],
          parentEdge = Vector.tabulate (n, fn _ => NONE),
          totalWeight = 0.0
        }
      else
        let
          val rootD = Array.sub (nodeToDense, root)
          (* Build level 0 candidate directed edges *)
          val initCandsDyn = DynArray.new (Int.max (16, m), {
            origEdge = 0, u = 0, v = 0, w = 0.0, prevCand = ~1
          })
          val () =
            let
              fun addE e =
                if e >= m then ()
                else
                  (if GraphCsr.viewHasEdge (vw, e) then
                     let
                       val (u0, v0) = GraphCsr.viewEdgeEndpoints (vw, e)
                       val du = Array.sub (nodeToDense, u0)
                       val dv = Array.sub (nodeToDense, v0)
                       val w = GraphCsr.viewEdgeWeight (vw, e)
                       val isDir = GraphCsr.viewEdgeDirected (vw, e)
                     in
                       if du <> dv then
                         (if dv <> rootD then
                            DynArray.push (initCandsDyn, {
                              origEdge = e, u = du, v = dv, w = w, prevCand = ~1
                            })
                          else ();
                          if not isDir andalso du <> rootD then
                            DynArray.push (initCandsDyn, {
                              origEdge = e, u = dv, v = du, w = w, prevCand = ~1
                            })
                          else ())
                       else ()
                     end
                   else ();
                   addE (e + 1))
            in addE 0 end

        in
          let
            fun expandWithChild ([], chosenTop, _) = chosenTop
              | expandWithChild ((lvl : arb_level) :: rest, chosenNext : int array,
                                 nextCands : arb_cand vector) =
                  let
                    val curN = #curN lvl
                    val curRoot = #curRoot lvl
                    val bestCand = #bestCand lvl
                    val inCyc = #inCycle lvl
                    val idArr = #nodeToNext lvl
                    val cands = #cands lvl
                    val chosenCur = Array.array (curN, ~1)
                    val nextRoot = Array.sub (idArr, curRoot)
                    (* Copy cycle bestCand by default *)
                    val () =
                      let
                        fun initV v =
                          if v >= curN then ()
                          else
                            (if v <> curRoot andalso Array.sub (inCyc, v) then
                               Array.update (chosenCur, v, Array.sub (bestCand, v))
                             else ();
                             initV (v + 1))
                      in initV 0 end
                    (* Apply chosen edges from next level *)
                    val nextN = Array.length chosenNext
                    val () =
                      let
                        fun applyNext nv =
                          if nv >= nextN then ()
                          else
                            (if nv <> nextRoot then
                               let
                                 val ncIdx = Array.sub (chosenNext, nv)
                                 val nc = Vector.sub (nextCands, ncIdx)
                                 val prevIdx = #prevCand nc
                                 val origV = #v (Vector.sub (cands, prevIdx))
                               in
                                 Array.update (chosenCur, origV, prevIdx)
                               end
                             else ();
                             applyNext (nv + 1))
                      in applyNext 0 end
                  in
                    expandWithChild (rest, chosenCur, cands)
                  end

            (* Track top-level cands alongside stack *)
            fun contractLoop2 (curN : int, curRoot : int, cands : arb_cand vector,
                               stack : arb_level list)
                : (arb_level list * int array * arb_cand vector) option =
              let
                val bestCand = Array.array (curN, ~1)
                val bestW = Array.array (curN, Real.posInf)
                val numC = Vector.length cands
                fun scanC i =
                  if i >= numC then ()
                  else
                    let
                      val c = Vector.sub (cands, i)
                      val v = #v c
                      val w = #w c
                    in
                      if v <> curRoot andalso (Array.sub (bestCand, v) < 0 orelse w < Array.sub (bestW, v)) then
                        (Array.update (bestW, v, w);
                         Array.update (bestCand, v, i))
                      else ();
                      scanC (i + 1)
                    end
                val () = scanC 0
                val missingIn =
                  let
                    fun chk v =
                      if v >= curN then false
                      else if v <> curRoot andalso Array.sub (bestCand, v) < 0 then true
                      else chk (v + 1)
                  in chk 0 end
              in
                if missingIn then NONE
                else
                  let
                    val idArr = Array.array (curN, ~1)
                    val vis = Array.array (curN, ~1)
                    val inCyc = Array.array (curN, false)
                    val cycCount = ref 0
                    val pathDyn = DynArray.new (32, 0)

                    fun markFrom start =
                      if start = curRoot orelse Array.sub (vis, start) <> ~1 then ()
                      else
                        let
                          val () = DynArray.clear pathDyn
                          fun walk u =
                            if u = curRoot orelse Array.sub (vis, u) <> ~1 then
                              let val existingId = if u = curRoot then ~1 else Array.sub (vis, u)
                              in
                                if existingId = start then
                                  let
                                    val cid = !cycCount
                                    val () = cycCount := cid + 1
                                    val plen = DynArray.length pathDyn
                                    fun findStart k =
                                      if k >= plen then plen
                                      else if DynArray.sub (pathDyn, k) = u then k
                                      else findStart (k + 1)
                                    val sIdx = findStart 0
                                    fun markC k =
                                      if k >= plen then ()
                                      else
                                        let val x = DynArray.sub (pathDyn, k)
                                        in
                                          Array.update (idArr, x, cid);
                                          Array.update (inCyc, x, true);
                                          markC (k + 1)
                                        end
                                  in
                                    markC sIdx
                                  end
                                else ()
                              end
                            else
                              let
                                val () = Array.update (vis, u, start)
                                val () = DynArray.push (pathDyn, u)
                                val cIdx = Array.sub (bestCand, u)
                                val pu = #u (Vector.sub (cands, cIdx))
                              in
                                walk pu
                              end
                        in
                          walk start
                        end

                    val () =
                      let fun loop v = if v >= curN then () else (markFrom v; loop (v + 1))
                      in loop 0 end
                  in
                    if !cycCount = 0 then
                      SOME (stack, bestCand, cands)
                    else
                      let
                        val nextNRef = ref (!cycCount)
                        val () =
                          let
                            fun assign v =
                              if v >= curN then ()
                              else
                                (if Array.sub (idArr, v) < 0 then
                                   (Array.update (idArr, v, !nextNRef);
                                    nextNRef := !nextNRef + 1)
                                 else ();
                                 assign (v + 1))
                          in assign 0 end
                        val nextN = !nextNRef
                        val nextRoot = Array.sub (idArr, curRoot)
                        val nextCandsDyn = DynArray.new (Int.max (16, numC), {
                          origEdge = 0, u = 0, v = 0, w = 0.0, prevCand = ~1
                        })
                        fun buildNextC i =
                          if i >= numC then ()
                          else
                            let
                              val c = Vector.sub (cands, i)
                              val nu = Array.sub (idArr, #u c)
                              val nv = Array.sub (idArr, #v c)
                            in
                              if nu <> nv andalso nv <> nextRoot then
                                let
                                  val w' =
                                    if Array.sub (inCyc, #v c) then
                                      #w c - Array.sub (bestW, #v c)
                                    else #w c
                                in
                                  DynArray.push (nextCandsDyn, {
                                    origEdge = #origEdge c,
                                    u = nu,
                                    v = nv,
                                    w = w',
                                    prevCand = i
                                  })
                                end
                              else ();
                              buildNextC (i + 1)
                            end
                        val () = buildNextC 0
                        val lvl : arb_level = {
                          curN = curN,
                          curRoot = curRoot,
                          cands = cands,
                          bestCand = bestCand,
                          inCycle = inCyc,
                          nodeToNext = idArr
                        }
                      in
                        contractLoop2 (nextN, nextRoot, DynArray.toVector nextCandsDyn, lvl :: stack)
                      end
                  end
              end
            val initCands = DynArray.toVector initCandsDyn
          in
            case contractLoop2 (activeCnt, rootD, initCands, []) of
              NONE => NONE
            | SOME (stack, topChosen, topCands) =>
                let
                  val lvl0Chosen = expandWithChild (stack, topChosen, topCands)
                  val pEdgeArr = Array.array (n, NONE)
                  val edgesRef = ref []
                  val totalWRef = ref 0.0
                  val () =
                    let
                      fun collect dv =
                        if dv >= activeCnt then ()
                        else
                          (if dv <> rootD then
                             let
                               val cIdx = Array.sub (lvl0Chosen, dv)
                               val origE = #origEdge (Vector.sub (initCands, cIdx))
                               val origV = Array.sub (denseToNode, dv)
                               val w = GraphCsr.viewEdgeWeight (vw, origE)
                             in
                               Array.update (pEdgeArr, origV, SOME origE);
                               edgesRef := origE :: !edgesRef;
                               totalWRef := !totalWRef + w
                             end
                           else ();
                           collect (dv + 1))
                    in collect 0 end
                  val sortedEdges = ListSort.sort Int.compare (!edgesRef)
                in
                  SOME {
                    root = root,
                    edges = sortedEdges,
                    parentEdge = Array.vector pEdgeArr,
                    totalWeight = !totalWRef
                  }
                end
          end
        end
    end

  (* ---- 2-approximate Steiner tree (Kou-Markowsky-Berman) ---- *)

  fun steinerTree2Approx (vw : GraphCsr.view, terminalsRaw : node_id list) : steiner_result option =
    let
      val () = List.app (fn t => checkVisibleNode (vw, t)) terminalsRaw
      val terminals = ListSort.sortUnique Int.compare terminalsRaw
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val () = validateAllWeightsNonNeg uvw
    in
      case terminals of
        [] => SOME {terminals = [], edges = [], nodes = [], totalWeight = 0.0}
      | [t] => SOME {terminals = [t], edges = [], nodes = [t], totalWeight = 0.0}
      | t0 :: _ =>
          let
            val k = length terminals
            val termVec = Vector.fromList terminals
            (* Run Dijkstra from each terminal to compute pairwise metric closure *)
            val sssps = Vector.tabulate (k, fn i =>
              dijkstra (uvw, Vector.sub (termVec, i)))
            (* Check connectivity among all terminals via sssps[0] *)
            val dist0 = #dist (Vector.sub (sssps, 0))
            val allConn =
              let
                fun chk i =
                  if i >= k then true
                  else if Real.isFinite (Vector.sub (dist0, Vector.sub (termVec, i))) then chk (i + 1)
                  else false
              in chk 0 end
          in
            if not allConn then NONE
            else
              let
                (* Step 2: Kruskal MST on complete metric closure of terminals *)
                val metricEdges = ref []
                val () =
                  let
                    fun outer i =
                      if i >= k then ()
                      else
                        let
                          val di = #dist (Vector.sub (sssps, i))
                          fun inner j =
                            if j >= k then ()
                            else
                              let val w = Vector.sub (di, Vector.sub (termVec, j))
                              in
                                metricEdges := (i, j, w) :: !metricEdges;
                                inner (j + 1)
                              end
                        in
                          inner (i + 1);
                          outer (i + 1)
                        end
                  in outer 0 end
                val sortedMetric = ListSort.sort (fn ((i1, j1, w1), (i2, j2, w2)) =>
                  case Real.compare (w1, w2) of
                    EQUAL =>
                      (case Int.compare (i1, i2) of
                         EQUAL => Int.compare (j1, j2)
                       | ord => ord)
                  | ord => ord) (!metricEdges)
                val dsuP = Array.tabulate (k, fn i => i)
                val dsuR = Array.array (k, 0)
                val mstMetricPairs = ref []
                val () = List.app (fn (i, j, _) =>
                  if dsuUnion (dsuP, dsuR, i, j) then
                    mstMetricPairs := (i, j) :: !mstMetricPairs
                  else ()) sortedMetric

                (* Step 3: Expand metric MST edges to subgraph G_S *)
                val inSubEdge = Array.array (m, false)
                val inSubNode = Array.array (n, false)
                val () = List.app (fn (i, j) =>
                  let
                    val res = Vector.sub (sssps, i)
                    val dst = Vector.sub (termVec, j)
                  in
                    case extractPath (res, dst) of
                      NONE => ()
                    | SOME p =>
                        (List.app (fn u => Array.update (inSubNode, u, true)) (#nodes p);
                         List.app (fn e => Array.update (inSubEdge, e, true)) (#edges p))
                  end) (!mstMetricPairs)

                (* Step 4: MST on G_S *)
                val subVw = GraphCsr.filterEdges (fn e => Array.sub (inSubEdge, e))
                  (GraphCsr.filterNodes (fn u => Array.sub (inSubNode, u)) uvw)
                val subMst = mstKruskal subVw

                (* Step 5: Prune non-terminal degree-1 leaves iteratively *)
                val isTerm = Array.array (n, false)
                val () = List.app (fn t => Array.update (isTerm, t, true)) terminals
                val deg = Array.array (n, 0)
                val adjTree = Array.array (n, [])
                val aliveEdge = Array.array (m, false)
                val () = List.app (fn e =>
                  let val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                  in
                    Array.update (aliveEdge, e, true);
                    Array.update (deg, u, Array.sub (deg, u) + 1);
                    Array.update (deg, v, Array.sub (deg, v) + 1);
                    Array.update (adjTree, u, (v, e) :: Array.sub (adjTree, u));
                    Array.update (adjTree, v, (u, e) :: Array.sub (adjTree, v))
                  end) (#edges subMst)

                val leafQ = DynArray.new (16, 0)
                val () =
                  let
                    fun scan u =
                      if u >= n then ()
                      else
                        (if Array.sub (deg, u) = 1 andalso not (Array.sub (isTerm, u)) then
                           DynArray.push (leafQ, u)
                         else ();
                         scan (u + 1))
                  in scan 0 end

                fun pruneLeaves idx =
                  if idx >= DynArray.length leafQ then ()
                  else
                    let val u = DynArray.sub (leafQ, idx)
                    in
                      if Array.sub (deg, u) = 1 andalso not (Array.sub (isTerm, u)) then
                        (Array.update (deg, u, 0);
                         List.app (fn (v, e) =>
                           if Array.sub (aliveEdge, e) then
                             (Array.update (aliveEdge, e, false);
                              Array.update (deg, v, Array.sub (deg, v) - 1);
                              if Array.sub (deg, v) = 1 andalso not (Array.sub (isTerm, v)) then
                                DynArray.push (leafQ, v)
                              else ())
                           else ()) (Array.sub (adjTree, u)))
                      else ();
                      pruneLeaves (idx + 1)
                    end
                val () = pruneLeaves 0

                val finalEdges = ref []
                val finalWeight = ref 0.0
                val usedNode = Array.array (n, false)
                val () = List.app (fn t => Array.update (usedNode, t, true)) terminals
                val () = List.app (fn e =>
                  if Array.sub (aliveEdge, e) then
                    let val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                    in
                      finalEdges := e :: !finalEdges;
                      finalWeight := !finalWeight + GraphCsr.viewEdgeWeight (uvw, e);
                      Array.update (usedNode, u, true);
                      Array.update (usedNode, v, true)
                    end
                  else ()) (#edges subMst)
                val finalNodes =
                  let
                    fun collect (i, acc) =
                      if i < 0 then acc
                      else if Array.sub (usedNode, i) then collect (i - 1, i :: acc)
                      else collect (i - 1, acc)
                  in collect (n - 1, []) end
              in
                SOME {
                  terminals = terminals,
                  edges = ListSort.sort Int.compare (!finalEdges),
                  nodes = finalNodes,
                  totalWeight = !finalWeight
                }
              end
          end
    end

  (* ---- Bounded, Bidirectional, and Multi-Source Dijkstra ---- *)

  fun heap4PeekKey (h : heap4) : real =
    if !(#sz h) = 0 then Real.posInf else Array.sub (#keys h, 0)

  fun boundedDijkstra (vw : GraphCsr.view, src : node_id, limit : real) : sssp_result =
    let
      val () = checkVisibleNode (vw, src)
      val () =
        if Real.isNan limit orelse limit < 0.0 then
          GraphError.fail (GraphError.InvalidArgument,
            "boundedDijkstra limit must be non-negative")
        else ()
      val n = GraphCsr.viewNodeCount vw
      val dist = Array.array (n, Real.posInf)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val h = newHeap4 n
      val () = (Array.update (dist, src, 0.0); heap4PushOrDecrease (h, src, 0.0))
      fun loop () =
        case heap4PopMin h of
          NONE => ()
        | SOME (u, du) =>
            if du > limit then ()
            else if du > Array.sub (dist, u) then loop ()
            else
              (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                let
                  val w = GraphCsr.viewEdgeWeight (vw, e)
                  val () = checkNonNegWeight w
                  val nd = du + w
                in
                  if nd <= limit andalso nd < Array.sub (dist, v) then
                    (Array.update (dist, v, nd);
                     Array.update (pEdge, v, SOME e);
                     Array.update (pNode, v, SOME u);
                     heap4PushOrDecrease (h, v, nd))
                  else ()
                end) () (vw, u);
               loop ())
      val () = loop ()
    in
      {
        source = src,
        dist = Array.vector dist,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  fun bidirDijkstra (vw : GraphCsr.view, src : node_id, dst : node_id) : path option =
    let
      val () = checkVisibleNode (vw, src)
      val () = checkVisibleNode (vw, dst)
    in
      if src = dst then
        SOME {nodes = [src], edges = [], cost = 0.0}
      else
        let
          val n = GraphCsr.viewNodeCount vw
          val dFwd = Array.array (n, Real.posInf)
          val dBwd = Array.array (n, Real.posInf)
          val sFwd = Array.array (n, false)
          val sBwd = Array.array (n, false)
          val pNodeF = Array.array (n, NONE : node_id option)
          val pEdgeF = Array.array (n, NONE : edge_id option)
          val nNodeB = Array.array (n, NONE : node_id option)
          val nEdgeB = Array.array (n, NONE : edge_id option)
          val hFwd = newHeap4 n
          val hBwd = newHeap4 n
          val bestMu = ref Real.posInf
          val meet = ref (NONE : (node_id * edge_id option * node_id) option)

          val () = (Array.update (dFwd, src, 0.0); heap4PushOrDecrease (hFwd, src, 0.0))
          val () = (Array.update (dBwd, dst, 0.0); heap4PushOrDecrease (hBwd, dst, 0.0))

          fun loop () =
            if heap4Empty hFwd orelse heap4Empty hBwd then ()
            else
              let
                val topF = heap4PeekKey hFwd
                val topB = heap4PeekKey hBwd
              in
                if topF + topB >= !bestMu then ()
                else if topF <= topB then
                  (case heap4PopMin hFwd of
                     NONE => ()
                   | SOME (u, du) =>
                       if Array.sub (sFwd, u) then loop ()
                       else
                         (Array.update (sFwd, u, true);
                          if Array.sub (sBwd, u) then
                            let val cand = du + Array.sub (dBwd, u)
                            in
                              if cand < !bestMu then
                                (bestMu := cand; meet := SOME (u, NONE, u))
                              else ()
                            end
                          else ();
                          GraphCsr.viewFoldOut (fn (v, e, ()) =>
                            let
                              val w = GraphCsr.viewEdgeWeight (vw, e)
                              val () = checkNonNegWeight w
                              val nd = du + w
                            in
                              if not (Array.sub (sFwd, v)) andalso nd < Array.sub (dFwd, v) then
                                (Array.update (dFwd, v, nd);
                                 Array.update (pNodeF, v, SOME u);
                                 Array.update (pEdgeF, v, SOME e);
                                 heap4PushOrDecrease (hFwd, v, nd))
                              else ();
                              if Array.sub (sBwd, v) then
                                let val cand = nd + Array.sub (dBwd, v)
                                in
                                  if cand < !bestMu then
                                    (bestMu := cand; meet := SOME (u, SOME e, v))
                                  else ()
                                end
                              else ()
                            end) () (vw, u);
                          loop ()))
                else
                  (case heap4PopMin hBwd of
                     NONE => ()
                   | SOME (v, dv) =>
                       if Array.sub (sBwd, v) then loop ()
                       else
                         (Array.update (sBwd, v, true);
                          if Array.sub (sFwd, v) then
                            let val cand = Array.sub (dFwd, v) + dv
                            in
                              if cand < !bestMu then
                                (bestMu := cand; meet := SOME (v, NONE, v))
                              else ()
                            end
                          else ();
                          GraphCsr.viewFoldIn (fn (u, e, ()) =>
                            let
                              val w = GraphCsr.viewEdgeWeight (vw, e)
                              val () = checkNonNegWeight w
                              val nd = dv + w
                            in
                              if not (Array.sub (sBwd, u)) andalso nd < Array.sub (dBwd, u) then
                                (Array.update (dBwd, u, nd);
                                 Array.update (nNodeB, u, SOME v);
                                 Array.update (nEdgeB, u, SOME e);
                                 heap4PushOrDecrease (hBwd, u, nd))
                              else ();
                              if Array.sub (sFwd, u) then
                                let val cand = Array.sub (dFwd, u) + nd
                                in
                                  if cand < !bestMu then
                                    (bestMu := cand; meet := SOME (u, SOME e, v))
                                  else ()
                                end
                              else ()
                            end) () (vw, v);
                          loop ()))
              end
          val () = loop ()
        in
          case !meet of
            NONE => NONE
          | SOME (uMeet, midEdgeOpt, vMeet) =>
              let
                fun walkFwd (cur, ns, es) =
                  if cur = src then (cur :: ns, es)
                  else
                    case (Array.sub (pNodeF, cur), Array.sub (pEdgeF, cur)) of
                      (SOME p, SOME e) => walkFwd (p, cur :: ns, e :: es)
                    | _ => (cur :: ns, es)
                fun walkBwd (cur, nsRev, esRev) =
                  if cur = dst then (List.rev (cur :: nsRev), List.rev esRev)
                  else
                    case (Array.sub (nNodeB, cur), Array.sub (nEdgeB, cur)) of
                      (SOME nxt, SOME e) => walkBwd (nxt, cur :: nsRev, e :: esRev)
                    | _ => (List.rev (cur :: nsRev), List.rev esRev)
                val (fNodes, fEdges) = walkFwd (uMeet, [], [])
                val (bNodes, bEdges) = walkBwd (vMeet, [], [])
              in
                case midEdgeOpt of
                  NONE =>
                    SOME {
                      nodes = fNodes @ tl bNodes,
                      edges = fEdges @ bEdges,
                      cost = !bestMu
                    }
                | SOME me =>
                    SOME {
                      nodes = fNodes @ bNodes,
                      edges = fEdges @ (me :: bEdges),
                      cost = !bestMu
                    }
              end
        end
    end

  fun multiDijkstra (vw : GraphCsr.view, sources : (node_id * real) list) : sssp_result =
    let
      val n = GraphCsr.viewNodeCount vw
      val dist = Array.array (n, Real.posInf)
      val pEdge = Array.array (n, NONE)
      val pNode = Array.array (n, NONE)
      val h = newHeap4 n
      val bestSrc = ref ~1
      val bestInitD = ref Real.posInf

      val () = List.app (fn (s, d0) =>
        (checkVisibleNode (vw, s);
         if not (Real.isFinite d0) then
           GraphError.fail (GraphError.InvalidArgument,
             "multiDijkstra initial distance must be finite")
         else ();
         if d0 < !bestInitD then (bestInitD := d0; bestSrc := s) else ();
         if d0 < Array.sub (dist, s) then
           (Array.update (dist, s, d0);
            heap4PushOrDecrease (h, s, d0))
         else ())) sources

      fun loop () =
        case heap4PopMin h of
          NONE => ()
        | SOME (u, du) =>
            if du > Array.sub (dist, u) then loop ()
            else
              (GraphCsr.viewFoldOut (fn (v, e, ()) =>
                let
                  val w = GraphCsr.viewEdgeWeight (vw, e)
                  val () = checkNonNegWeight w
                  val nd = du + w
                in
                  if nd < Array.sub (dist, v) then
                    (Array.update (dist, v, nd);
                     Array.update (pEdge, v, SOME e);
                     Array.update (pNode, v, SOME u);
                     heap4PushOrDecrease (h, v, nd))
                  else ()
                end) () (vw, u);
               loop ())
      val () = loop ()
    in
      {
        source = !bestSrc,
        dist = Array.vector dist,
        parentEdge = Array.vector pEdge,
        parentNode = Array.vector pNode
      }
    end

  (* ---- DAG Resource-Constrained Shortest Path (Pareto Topological DP) ---- *)

  type rcsp_label = {
    res : real,
    cost : real,
    prevNode : node_id,
    prevEdge : edge_id,
    prevIdx : int
  }

  fun dagConstrainedShortestPath {
        graph : GraphCsr.view,
        source : node_id,
        sink : node_id,
        resourceCost : real vector,
        maxResource : real
      } : path option =
    let
      val () = checkVisibleNode (graph, source)
      val () = checkVisibleNode (graph, sink)
      val n = GraphCsr.viewNodeCount graph
      val m = GraphCsr.viewEdgeCount graph
      val () =
        if Vector.length resourceCost <> m then
          GraphError.fail (GraphError.InvalidArgument,
            "dagConstrainedShortestPath resourceCost length mismatch")
        else if not (Real.isFinite maxResource) then
          GraphError.fail (GraphError.InvalidArgument,
            "dagConstrainedShortestPath maxResource must be finite")
        else ()
      val ord =
        case GraphTraverse.topoSort graph of
          GraphTraverse.TopoOrder xs => xs
        | GraphTraverse.TopoCycle _ =>
            GraphError.fail (GraphError.NotDag,
              "dagConstrainedShortestPath requires an acyclic directed graph")
      val () =
        let
          fun chkE e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (graph, e) then
                 (checkFiniteWeight (GraphCsr.viewEdgeWeight (graph, e));
                  checkFiniteWeight (Vector.sub (resourceCost, e)))
               else ();
               chkE (e + 1))
        in chkE 0 end
    in
      if source = sink then
        if 0.0 <= maxResource then SOME {nodes = [source], edges = [], cost = 0.0}
        else NONE
      else
        let
          (* Reverse topological DP: minRemRes[u] = min resource needed from u to sink *)
          val minRemRes = Array.array (n, Real.posInf)
          val () = Array.update (minRemRes, sink, 0.0)
          val () = List.app (fn u =>
            if u = sink then ()
            else
              GraphCsr.viewFoldOut (fn (v, e, ()) =>
                let val rv = Array.sub (minRemRes, v)
                in
                  if Real.isFinite rv then
                    let val cand = Vector.sub (resourceCost, e) + rv
                    in
                      if cand < Array.sub (minRemRes, u) then
                        Array.update (minRemRes, u, cand)
                      else ()
                    end
                  else ()
                end) () (graph, u)) (List.rev ord)
        in
          if not (Real.isFinite (Array.sub (minRemRes, source)))
             orelse Array.sub (minRemRes, source) > maxResource then
            NONE
          else
            let
              val cands = Array.array (n, ([] : rcsp_label list))
              val frontiers = Array.array (n, Vector.fromList ([] : rcsp_label list))
              val () = Array.update (cands, source, [{
                res = 0.0, cost = 0.0, prevNode = ~1, prevEdge = ~1, prevIdx = ~1
              }])

              fun cmpLabel (a : rcsp_label, b : rcsp_label) : order =
                case Real.compare (#res a, #res b) of
                  EQUAL => Real.compare (#cost a, #cost b)
                | ord => ord

              fun prunePareto (xs : rcsp_label list) : rcsp_label vector =
                let
                  val sorted = ListSort.sort cmpLabel xs
                  fun sweep ([], _, acc) = Vector.fromList (List.rev acc)
                    | sweep (l :: rest, bestCost, acc) =
                        if #cost l < bestCost then sweep (rest, #cost l, l :: acc)
                        else sweep (rest, bestCost, acc)
                in
                  sweep (sorted, Real.posInf, [])
                end

              val () = List.app (fn u =>
                let val uCands = Array.sub (cands, u)
                in
                  if null uCands then ()
                  else
                    let
                      val front = prunePareto uCands
                      val () = Array.update (frontiers, u, front)
                      val () = Array.update (cands, u, [])
                    in
                      if u = sink then ()
                      else
                        GraphCsr.viewFoldOut (fn (v, e, ()) =>
                          let val minRemV = Array.sub (minRemRes, v)
                          in
                            if not (Real.isFinite minRemV) then ()
                            else
                              let
                                val wC = GraphCsr.viewEdgeWeight (graph, e)
                                val wR = Vector.sub (resourceCost, e)
                                val maxAllowed = maxResource - minRemV
                                val fLen = Vector.length front
                                fun pushLbl (i, acc) =
                                  if i >= fLen then acc
                                  else
                                    let
                                      val lbl = Vector.sub (front, i)
                                      val nr = #res lbl + wR
                                    in
                                      if nr <= maxAllowed then
                                        pushLbl (i + 1, {
                                          res = nr,
                                          cost = #cost lbl + wC,
                                          prevNode = u,
                                          prevEdge = e,
                                          prevIdx = i
                                        } :: acc)
                                      else
                                        (* Frontier is sorted ascending by res: break early *)
                                        acc
                                    end
                                val pushed = pushLbl (0, Array.sub (cands, v))
                              in
                                Array.update (cands, v, pushed)
                              end
                          end) () (graph, u)
                    end
                end) ord

              val sinkFront = Array.sub (frontiers, sink)
              val sLen = Vector.length sinkFront
            in
              if sLen = 0 then NONE
              else
                let
                  val bestLbl = Vector.sub (sinkFront, sLen - 1)
                  fun reconstruct (curNode, lbl : rcsp_label, ns, es) =
                    if curNode = source then
                      SOME {nodes = source :: ns, edges = es, cost = #cost bestLbl}
                    else
                      let
                        val pn = #prevNode lbl
                        val pe = #prevEdge lbl
                        val pi = #prevIdx lbl
                        val pLbl = Vector.sub (Array.sub (frontiers, pn), pi)
                      in
                        reconstruct (pn, pLbl, curNode :: ns, pe :: es)
                      end
                in
                  reconstruct (sink, bestLbl, [], [])
                end
            end
        end
    end

  (* ---- DAG Transitive Reachability via Bitset Propagation ---- *)

  fun dagConnectivity (vw : GraphCsr.view)
      : {reachable : node_id * node_id -> bool, reachableCount : node_id -> int} =
    let
      val ord =
        case GraphTraverse.topoSort vw of
          GraphTraverse.TopoOrder xs => xs
        | GraphTraverse.TopoCycle _ =>
            GraphError.fail (GraphError.NotDag,
              "dagConnectivity requires an acyclic directed graph")
      val n = GraphCsr.viewNodeCount vw
      val bitsPerWord = Int.min (30, Word.wordSize)
      val numWords = if n = 0 then 0 else (n + bitsPerWord - 1) div bitsPerWord
      val bits = Array.array (n * numWords, 0w0 : Word.word)

      fun popcountW (w0 : Word.word) : int =
        let
          fun loop (w, acc) =
            if w = 0w0 then acc
            else loop (Word.andb (w, w - 0w1), acc + 1)
        in
          loop (w0, 0)
        end

      val () = List.app (fn u =>
        let
          val rowU = u * numWords
          val wi = u div bitsPerWord
          val bit = Word.<< (0w1, Word.fromInt (u mod bitsPerWord))
        in
          Array.update (bits, rowU + wi, Word.orb (Array.sub (bits, rowU + wi), bit));
          GraphCsr.viewFoldOut (fn (v, _, ()) =>
            let
              val rowV = v * numWords
              fun orWords k =
                if k >= numWords then ()
                else
                  (Array.update (bits, rowU + k,
                     Word.orb (Array.sub (bits, rowU + k), Array.sub (bits, rowV + k)));
                   orWords (k + 1))
            in
              orWords 0
            end) () (vw, u)
        end) (List.rev ord)

      val bitsVec = Array.vector bits
      val countsVec = Vector.tabulate (n, fn u =>
        let
          val rowU = u * numWords
          fun sumW (k, acc) =
            if k >= numWords then acc
            else sumW (k + 1, acc + popcountW (Vector.sub (bitsVec, rowU + k)))
        in
          sumW (0, 0)
        end)

      fun reachable (u : node_id, v : node_id) : bool =
        (checkNodeInRange (n, u);
         checkNodeInRange (n, v);
         let
           val wi = v div bitsPerWord
           val bit = Word.<< (0w1, Word.fromInt (v mod bitsPerWord))
         in
           Word.andb (Vector.sub (bitsVec, u * numWords + wi), bit) <> 0w0
         end)

      fun reachableCount (u : node_id) : int =
        (checkNodeInRange (n, u);
         Vector.sub (countsVec, u))
    in
      {reachable = reachable, reachableCount = reachableCount}
    end

  (* ---- Eulerian Path & Tour (delegates to GraphTraverse Hierholzer) ---- *)

  fun eulerianPath (vw : GraphCsr.view) : {nodes : node_id list, edges : edge_id list} option =
    GraphTraverse.eulerianTrail vw

  fun eulerianTour (vw : GraphCsr.view) : {nodes : node_id list, edges : edge_id list} option =
    GraphTraverse.eulerianCircuit vw
end
