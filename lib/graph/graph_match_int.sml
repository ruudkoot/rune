(* Exact arbitrary-precision (`IntInf.int`) assignment and perfect matching.

   Implements: GRAPH_MATCH_INT *)
structure GraphMatchInt :> GRAPH_MATCH_INT =
struct
  type assign_arc = {
    left : int,
    right : int,
    cost : IntInf.int
  }

  datatype assign_status =
      Optimal
    | Infeasible

  type assign_result = {
    status : assign_status,
    totalCost : IntInf.int,
    rightOfLeft : int option vector,
    matchedArcs : int list,
    leftDuals : IntInf.int vector,
    rightDuals : IntInf.int vector
  }

  type pm_edge = {
    u : int,
    v : int,
    cost : IntInf.int
  }

  type pm_result = {
    status : assign_status,
    totalCost : IntInf.int,
    mate : int option vector,
    matchedEdges : int list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  fun checkNode (n : int, u : int, role : string) : unit =
    if u < 0 orelse u >= n then
      GraphError.fail (GraphError.InvalidNode,
        role ^ " node " ^ Int.toString u ^ " out of range 0.." ^ Int.toString (n - 1))
    else ()

  (* ---- 1. Exact Sparse Bipartite Linear Sum Assignment ---- *)

  fun linearSumAssignment (lim : GraphLimits.limits)
                          {nodeCount, arcs} : assign_result =
    let
      val n = nodeCount
      val m = Vector.length arcs
      val () = GraphLimits.checkNodes (lim, n)
      val () = GraphLimits.checkEdges (lim, m)
      val () =
        Vector.app (fn {left, right, ...} =>
          (checkNode (n, left, "left");
           checkNode (n, right, "right"))) arcs

      fun infeasibleResult () : assign_result =
        {
          status = Infeasible,
          totalCost = z0,
          rightOfLeft = Vector.tabulate (n, fn _ => NONE),
          matchedArcs = [],
          leftDuals = Vector.tabulate (n, fn _ => z0),
          rightDuals = Vector.tabulate (n, fn _ => z0)
        }
    in
      if n = 0 then
        {
          status = Optimal,
          totalCost = z0,
          rightOfLeft = Vector.fromList [],
          matchedArcs = [],
          leftDuals = Vector.fromList [],
          rightDuals = Vector.fromList []
        }
      else if m < n then
        infeasibleResult ()
      else
        let
          (* Collect and deduplicate parallel (left, right) arcs keeping minimum cost *)
          val rawAdj = Array.array (n, ([] : (int * IntInf.int * int) list))
          val () =
            let
              fun load i =
                if i >= m then ()
                else
                  let val {left, right, cost} = Vector.sub (arcs, i)
                  in
                    Array.update (rawAdj, left, (right, cost, i) :: Array.sub (rawAdj, left));
                    load (i + 1)
                  end
            in load 0 end

          val bestCostR = Array.array (n, z0)
          val bestArcR = Array.array (n, ~1)
          val stampR = Array.array (n, ~1)
          val touchedR = DynArray.new (Int.max (8, n), 0)
          val adj = Array.array (n, ([] : (int * IntInf.int * int) list))
          val anyEmpty = ref false

          val () =
            let
              fun dedup l =
                if l >= n then ()
                else
                  (DynArray.clear touchedR;
                   List.app (fn (r, c, aid) =>
                     if Array.sub (stampR, r) <> l then
                       (Array.update (stampR, r, l);
                        Array.update (bestCostR, r, c);
                        Array.update (bestArcR, r, aid);
                        DynArray.push (touchedR, r))
                     else if IntInf.< (c, Array.sub (bestCostR, r)) then
                       (Array.update (bestCostR, r, c);
                        Array.update (bestArcR, r, aid))
                     else ()) (Array.sub (rawAdj, l));
                   let
                     val cnt = DynArray.length touchedR
                     fun collect (i, acc) =
                       if i >= cnt then acc
                       else
                         let val r = DynArray.sub (touchedR, i)
                         in
                           collect (i + 1, (r, Array.sub (bestCostR, r), Array.sub (bestArcR, r)) :: acc)
                         end
                   in
                     if cnt = 0 then anyEmpty := true
                     else Array.update (adj, l, collect (0, []))
                   end;
                   dedup (l + 1))
            in dedup 0 end
        in
          if !anyEmpty then infeasibleResult ()
          else
            let
              (* Dual potentials u[l], v[r] maintaining u[l] + v[r] <= cost(l, r) *)
              val uDual = Array.array (n, z0)
              val vDual = Array.array (n, z0)
              val rightOfL = Array.array (n, ~1)
              val arcOfL = Array.array (n, ~1)
              val leftOfR = Array.array (n, ~1)

              (* Initialize u[l] = min_r cost(l, r), v[r] = 0, and greedily match tight arcs *)
              val () =
                let
                  fun initL l =
                    if l >= n then ()
                    else
                      let
                        val es = Array.sub (adj, l)
                        val (_, c0, _) = hd es
                        val minC = List.foldl (fn ((_, c, _), mn) => IntInf.min (mn, c)) c0 (tl es)
                        val () = Array.update (uDual, l, minC)
                        fun greedyMatch [] = ()
                          | greedyMatch ((r, c, aid) :: rest) =
                              if c = minC andalso Array.sub (leftOfR, r) < 0 then
                                (Array.update (rightOfL, l, r);
                                 Array.update (arcOfL, l, aid);
                                 Array.update (leftOfR, r, l))
                              else greedyMatch rest
                      in
                        greedyMatch es;
                        initL (l + 1)
                      end
                in initL 0 end

              (* Sparse exact shortest augmenting path with binary min-heap on IntInf.int *)
              val distR = Array.array (n, NONE : IntInf.int option)
              val predL = Array.array (n, ~1)
              val predA = Array.array (n, ~1)
              val visR = Array.array (n, false)
              val touchedDist = DynArray.new (Int.max (8, n), 0)
              val settledR = DynArray.new (Int.max (8, n), 0)

              fun cmpHeap ((d1 : IntInf.int, r1 : int), (d2 : IntInf.int, r2 : int)) : order =
                case IntInf.compare (d1, d2) of
                  EQUAL => Int.compare (r1, r2)
                | ord => ord

              val pq = PriorityQueue.new cmpHeap

              fun augmentFrom (l0 : int) : bool =
                let
                  val () =
                    (PriorityQueue.clear pq;
                     DynArray.clear touchedDist;
                     DynArray.clear settledR)

                  fun relaxFrom (l : int, baseD : IntInf.int) : unit =
                    let val ul = Array.sub (uDual, l)
                    in
                      List.app (fn (r, c, aid) =>
                        if Array.sub (visR, r) then ()
                        else
                          let
                            val rc = IntInf.- (IntInf.- (c, ul), Array.sub (vDual, r))
                            val nd = IntInf.+ (baseD, rc)
                          in
                            case Array.sub (distR, r) of
                              NONE =>
                                (Array.update (distR, r, SOME nd);
                                 Array.update (predL, r, l);
                                 Array.update (predA, r, aid);
                                 DynArray.push (touchedDist, r);
                                 PriorityQueue.push (pq, (nd, r)))
                            | SOME curD =>
                                if IntInf.< (nd, curD) then
                                  (Array.update (distR, r, SOME nd);
                                   Array.update (predL, r, l);
                                   Array.update (predA, r, aid);
                                   PriorityQueue.push (pq, (nd, r)))
                                else ()
                          end) (Array.sub (adj, l))
                    end

                  val () = relaxFrom (l0, z0)

                  fun dijkstra () : (int * IntInf.int) option =
                    case PriorityQueue.pop pq of
                      NONE => NONE
                    | SOME (d, r) =>
                        if Array.sub (visR, r) then dijkstra ()
                        else
                          (Array.update (visR, r, true);
                           DynArray.push (settledR, r);
                           let val lMate = Array.sub (leftOfR, r)
                           in
                             if lMate < 0 then SOME (r, d)
                             else (relaxFrom (lMate, d); dijkstra ())
                           end)

                  val resOpt = dijkstra ()
                in
                  case resOpt of
                    NONE =>
                      let
                        val tLen = DynArray.length touchedDist
                        fun clean i =
                          if i >= tLen then ()
                          else
                            let val r = DynArray.sub (touchedDist, i)
                            in
                              Array.update (distR, r, NONE);
                              Array.update (visR, r, false);
                              clean (i + 1)
                            end
                      in
                        clean 0;
                        false
                      end
                  | SOME (rEnd, delta) =>
                      let
                        (* Exact dual update preserving u[l] + v[r] <= cost(l, r) *)
                        val () = Array.update (uDual, l0, IntInf.+ (Array.sub (uDual, l0), delta))
                        val sLen = DynArray.length settledR
                        fun updDuals i =
                          if i >= sLen then ()
                          else
                            let
                              val r = DynArray.sub (settledR, i)
                              val dr = valOf (Array.sub (distR, r))
                              val shift = IntInf.- (delta, dr)
                            in
                              if shift <> z0 then
                                (Array.update (vDual, r, IntInf.- (Array.sub (vDual, r), shift));
                                 let val lm = Array.sub (leftOfR, r)
                                 in
                                   if lm >= 0 then
                                     Array.update (uDual, lm, IntInf.+ (Array.sub (uDual, lm), shift))
                                   else ()
                                 end)
                              else ();
                              updDuals (i + 1)
                            end
                        val () = updDuals 0

                        (* Augment matching along shortest path *)
                        fun flipPath r =
                          let
                            val l = Array.sub (predL, r)
                            val aid = Array.sub (predA, r)
                            val prevR = Array.sub (rightOfL, l)
                          in
                            Array.update (rightOfL, l, r);
                            Array.update (arcOfL, l, aid);
                            Array.update (leftOfR, r, l);
                            if l = l0 then () else flipPath prevR
                          end
                        val () = flipPath rEnd

                        val tLen = DynArray.length touchedDist
                        fun clean i =
                          if i >= tLen then ()
                          else
                            let val r = DynArray.sub (touchedDist, i)
                            in
                              Array.update (distR, r, NONE);
                              Array.update (visR, r, false);
                              clean (i + 1)
                            end
                        val () = clean 0
                      in
                        true
                      end
                end

              fun solveAll l =
                if l >= n then true
                else if Array.sub (rightOfL, l) >= 0 then solveAll (l + 1)
                else if augmentFrom l then solveAll (l + 1)
                else false
            in
              if not (solveAll 0) then infeasibleResult ()
              else
                let
                  val matchedArcs = List.tabulate (n, fn l => Array.sub (arcOfL, l))
                  val totalCost =
                    List.foldl (fn (aid, acc) =>
                      IntInf.+ (acc, #cost (Vector.sub (arcs, aid)))) z0 matchedArcs
                in
                  {
                    status = Optimal,
                    totalCost = totalCost,
                    rightOfLeft = Vector.tabulate (n, fn l => SOME (Array.sub (rightOfL, l))),
                    matchedArcs = matchedArcs,
                    leftDuals = Array.vector uDual,
                    rightDuals = Array.vector vDual
                  }
                end
            end
        end
    end

  (* ---- 2. Exact IntInf General Minimum-Cost Perfect Matching (Edmonds' Blossom) ---- *)

  fun minCostPerfectMatching (lim : GraphLimits.limits)
                             {nodeCount, edges} : pm_result =
    let
      val n = nodeCount
      val m = Vector.length edges
      val () = GraphLimits.checkNodes (lim, n)
      val () = GraphLimits.checkEdges (lim, m)
      val () =
        Vector.app (fn {u, v, ...} =>
          (checkNode (n, u, "endpoint");
           checkNode (n, v, "endpoint");
           if u = v then
             GraphError.fail (GraphError.InvalidArgument,
               "minCostPerfectMatching does not allow self-loops")
           else ())) edges

      fun infeasibleResult () : pm_result =
        {
          status = Infeasible,
          totalCost = z0,
          mate = Vector.tabulate (n, fn _ => NONE),
          matchedEdges = []
        }
    in
      if n = 0 then
        {
          status = Optimal,
          totalCost = z0,
          mate = Vector.fromList [],
          matchedEdges = []
        }
      else if n mod 2 = 1 orelse m < n div 2 then
        infeasibleResult ()
      else
        let
          (* Deduplicate parallel undirected edges keeping minimum cost *)
          val adjPairs = Array.array (n, ([] : (int * IntInf.int * int) list))
          val () =
            let
              fun scan e =
                if e >= m then ()
                else
                  let
                    val {u, v, cost} = Vector.sub (edges, e)
                    val a = Int.min (u, v)
                    val b = Int.max (u, v)
                  in
                    Array.update (adjPairs, a, (b, cost, e) :: Array.sub (adjPairs, a));
                    scan (e + 1)
                  end
            in scan 0 end

          val edgeListDyn = DynArray.new (Int.max (8, m), (0, 0, z0, 0))
          val bestCostV = Array.array (n, z0)
          val bestEdgeV = Array.array (n, ~1)
          val stamp = Array.array (n, ~1)
          val touched = DynArray.new (Int.max (8, n), 0)
          val maxCostRef = ref (NONE : IntInf.int option)

          val () =
            let
              fun dedup u =
                if u >= n then ()
                else
                  (DynArray.clear touched;
                   List.app (fn (v, c, e) =>
                     if Array.sub (stamp, v) <> u then
                       (Array.update (stamp, v, u);
                        Array.update (bestCostV, v, c);
                        Array.update (bestEdgeV, v, e);
                        DynArray.push (touched, v))
                     else if IntInf.< (c, Array.sub (bestCostV, v)) then
                       (Array.update (bestCostV, v, c);
                        Array.update (bestEdgeV, v, e))
                     else ()) (Array.sub (adjPairs, u));
                   let
                     val cnt = DynArray.length touched
                     fun emit i =
                       if i >= cnt then ()
                       else
                         let
                           val v = DynArray.sub (touched, i)
                           val c = Array.sub (bestCostV, v)
                           val e = Array.sub (bestEdgeV, v)
                         in
                           (case !maxCostRef of
                              NONE => maxCostRef := SOME c
                            | SOME mc => if IntInf.> (c, mc) then maxCostRef := SOME c else ());
                           DynArray.push (edgeListDyn, (u, v, c, e));
                           emit (i + 1)
                         end
                   in emit 0 end;
                   dedup (u + 1))
            in dedup 0 end

          val numEdges = DynArray.length edgeListDyn
        in
          if numEdges < n div 2 then infeasibleResult ()
          else
            let
              (* Transform min-cost over perfect matchings to positive max-weight:
                 w[k] = (maxCost + 1) - cost[k] >= 1. *)
              val shift = IntInf.+ (valOf (!maxCostRef), z1)
              val eU = Array.array (numEdges, 0)
              val eV = Array.array (numEdges, 0)
              val eW = Array.array (numEdges, z0)
              val eOrig = Array.array (numEdges, 0)
              val endpoint = Array.array (2 * numEdges, 0)
              val neighEnd = Array.array (n, ([] : int list))
              val maxWRef = ref z0

              val () =
                let
                  fun load k =
                    if k >= numEdges then ()
                    else
                      let
                        val (u, v, c, oe) = DynArray.sub (edgeListDyn, k)
                        val w = IntInf.- (shift, c)
                      in
                        if IntInf.> (w, !maxWRef) then maxWRef := w else ();
                        Array.update (eU, k, u);
                        Array.update (eV, k, v);
                        Array.update (eW, k, w);
                        Array.update (eOrig, k, oe);
                        Array.update (endpoint, 2 * k, v);
                        Array.update (endpoint, 2 * k + 1, u);
                        Array.update (neighEnd, u, (2 * k) :: Array.sub (neighEnd, u));
                        Array.update (neighEnd, v, (2 * k + 1) :: Array.sub (neighEnd, v));
                        load (k + 1)
                      end
                in load 0 end

              val maxW = !maxWRef
              val nMax = 2 * n
              val mateEnd = Array.array (n, ~1)
              val label = Array.array (nMax, 0) (* 0 = free, 1 = S, 2 = T *)
              val labelEnd = Array.array (nMax, ~1)
              val inBlossom = Array.tabulate (n, fn i => i)
              val blossomParent = Array.array (nMax, ~1)
              val blossomChilds = Array.array (nMax, ([] : int list))
              val blossomBase = Array.tabulate (nMax, fn i => if i < n then i else ~1)
              val blossomEndps = Array.array (nMax, ([] : int list))
              val bestEdge = Array.array (nMax, ~1)
              val blossomBestEdges = Array.array (nMax, ([] : int list))
              val unusedBlossoms = ref (List.tabulate (n, fn i => n + i))
              val dualVar = Array.tabulate (nMax, fn i => if i < n then maxW else z0)
              val allowEdge = Array.array (numEdges, false)
              val queue = DynArray.new (n, 0)

              fun flipEndp p = if p mod 2 = 0 then p + 1 else p - 1

              fun slack (k : int) : IntInf.int =
                IntInf.-
                  (IntInf.+ (Array.sub (dualVar, Array.sub (eU, k)),
                             Array.sub (dualVar, Array.sub (eV, k))),
                   IntInf.* (z2, Array.sub (eW, k)))

              fun blossomLeaves (b : int) : int list =
                if b < n then [b]
                else
                  let
                    val acc = ref []
                    val stk = DynArray.new (16, 0)
                    val () = DynArray.push (stk, b)
                    fun loop () =
                      case DynArray.pop stk of
                        NONE => List.rev (!acc)
                      | SOME x =>
                          if x < n then (acc := x :: !acc; loop ())
                          else
                            (List.app (fn c => DynArray.push (stk, c))
                               (List.rev (Array.sub (blossomChilds, x)));
                             loop ())
                  in
                    loop ()
                  end

              fun assignLabel (w : int, t : int, p : int) : unit =
                let val b = Array.sub (inBlossom, w)
                in
                  Array.update (label, w, t);
                  Array.update (label, b, t);
                  Array.update (labelEnd, w, p);
                  Array.update (labelEnd, b, p);
                  Array.update (bestEdge, w, ~1);
                  Array.update (bestEdge, b, ~1);
                  if t = 1 then
                    List.app (fn x => DynArray.push (queue, x)) (blossomLeaves b)
                  else if t = 2 then
                    let
                      val base = Array.sub (blossomBase, b)
                      val mp = Array.sub (mateEnd, base)
                      val nxt = Array.sub (endpoint, mp)
                    in
                      assignLabel (nxt, 1, flipEndp mp)
                    end
                  else ()
                end

              fun scanBlossom (v0 : int, w0 : int) : int =
                let
                  val path = DynArray.new (32, 0)
                  fun loop (v, w) =
                    if v < 0 andalso w < 0 then ~1
                    else
                      let val b = Array.sub (inBlossom, v)
                      in
                        if Array.sub (label, b) >= 4 then b
                        else
                          (Array.update (label, b, Array.sub (label, b) + 4);
                           DynArray.push (path, b);
                           let
                             val le = Array.sub (labelEnd, b)
                             val vNext =
                               if le < 0 then ~1
                               else
                                 let
                                   val vTmp = Array.sub (endpoint, le)
                                   val bTmp = Array.sub (inBlossom, vTmp)
                                   val le2 = Array.sub (labelEnd, bTmp)
                                 in
                                   if le2 < 0 then ~1 else Array.sub (endpoint, flipEndp le2)
                                 end
                           in
                             if w >= 0 then loop (w, vNext) else loop (vNext, w)
                           end)
                      end
                  val base = loop (v0, w0)
                  val plen = DynArray.length path
                  fun restore i =
                    if i >= plen then ()
                    else
                      let val b = DynArray.sub (path, i)
                      in Array.update (label, b, Array.sub (label, b) - 4); restore (i + 1) end
                in
                  restore 0;
                  if base < 0 then ~1 else Array.sub (blossomBase, base)
                end

              fun addBlossom (base : int, k : int) : unit =
                let
                  val vStart = Array.sub (eU, k)
                  val wStart = Array.sub (eV, k)
                  val bb = Array.sub (inBlossom, base)
                  val path1 = ref ([] : int list)
                  val endps1 = ref ([] : int list)
                  fun loopV (v, b) =
                    if b = bb then ()
                    else
                      let
                        val le = Array.sub (labelEnd, b)
                        val v1 = Array.sub (endpoint, le)
                        val b1 = Array.sub (inBlossom, v1)
                        val le2 = Array.sub (labelEnd, b1)
                        val v2 = Array.sub (endpoint, flipEndp le2)
                      in
                        path1 := b1 :: b :: !path1;
                        endps1 := le2 :: (flipEndp le) :: !endps1;
                        loopV (v2, Array.sub (inBlossom, v2))
                      end
                  val () = loopV (vStart, Array.sub (inBlossom, vStart))
                  val p1 = bb :: (!path1)

                  val path2 = ref ([] : int list)
                  val endps2 = ref ([] : int list)
                  fun loopW (w, b) =
                    if b = bb then ()
                    else
                      let
                        val le = Array.sub (labelEnd, b)
                        val w1 = Array.sub (endpoint, le)
                        val b1 = Array.sub (inBlossom, w1)
                        val le2 = Array.sub (labelEnd, b1)
                        val w2 = Array.sub (endpoint, flipEndp le2)
                      in
                        path2 := b1 :: b :: !path2;
                        endps2 := (flipEndp le2) :: le :: !endps2;
                        loopW (w2, Array.sub (inBlossom, w2))
                      end
                  val () = loopW (wStart, Array.sub (inBlossom, wStart))
                  val childs = p1 @ (List.rev (!path2))
                  val endps = (!endps1) @ [2 * k] @ (List.rev (!endps2))

                  val bNew = hd (!unusedBlossoms)
                  val () = unusedBlossoms := tl (!unusedBlossoms)
                in
                  Array.update (blossomChilds, bNew, childs);
                  Array.update (blossomEndps, bNew, endps);
                  Array.update (blossomBase, bNew, base);
                  Array.update (blossomParent, bNew, ~1);
                  List.app (fn c => Array.update (blossomParent, c, bNew)) childs;

                  Array.update (label, bNew, 1);
                  Array.update (labelEnd, bNew, Array.sub (labelEnd, bb));
                  Array.update (dualVar, bNew, z0);

                  List.app (fn c =>
                    let val wasS = Array.sub (label, c) = 1
                    in
                      List.app (fn v =>
                        (Array.update (inBlossom, v, bNew);
                         if not wasS then DynArray.push (queue, v) else ()))
                        (blossomLeaves c)
                    end) childs;

                  (* Compute exact bestEdge for bNew across all leaves to every other S-blossom *)
                  let
                    val bestE = ref ~1
                    val () = List.app (fn bv =>
                      (List.app (fn v =>
                         List.app (fn ep =>
                           let
                             val ek = ep div 2
                             val w0 = Array.sub (endpoint, ep)
                             val bx = Array.sub (inBlossom, w0)
                           in
                             if bx <> bNew andalso Array.sub (label, bx) = 1 then
                               if !bestE < 0 orelse IntInf.< (slack ek, slack (!bestE)) then
                                 bestE := ek
                               else ()
                             else ()
                           end) (Array.sub (neighEnd, v))) (blossomLeaves bv);
                       Array.update (blossomBestEdges, bv, []);
                       Array.update (bestEdge, bv, ~1))) childs
                  in
                    Array.update (blossomBestEdges, bNew, []);
                    Array.update (bestEdge, bNew, !bestE)
                  end
                end

              fun expandBlossom (bRoot : int, endstage : bool) : unit =
                let
                  val stk = DynArray.new (16, 0)
                  val () = DynArray.push (stk, bRoot)
                  fun run () =
                    case DynArray.pop stk of
                      NONE => ()
                    | SOME b =>
                        let
                          val childs = Array.sub (blossomChilds, b)
                          val endps = Array.sub (blossomEndps, b)
                          val wasT = Array.sub (label, b) = 2
                          val leB = Array.sub (labelEnd, b)
                        in
                          List.app (fn s =>
                            (Array.update (blossomParent, s, ~1);
                             if s < n then Array.update (inBlossom, s, s)
                             else if endstage andalso Array.sub (dualVar, s) = z0 then
                               DynArray.push (stk, s)
                             else
                               List.app (fn v => Array.update (inBlossom, v, s)) (blossomLeaves s)))
                            childs;

                          List.app (fn c =>
                            (Array.update (label, c, 0);
                             Array.update (labelEnd, c, ~1);
                             Array.update (bestEdge, c, ~1);
                             List.app (fn v =>
                               (Array.update (label, v, 0);
                                Array.update (labelEnd, v, ~1);
                                Array.update (bestEdge, v, ~1))) (blossomLeaves c))) childs;

                          if not endstage andalso wasT then
                            let
                              val cVec = Vector.fromList childs
                              val eVec = Vector.fromList endps
                              val mLen = Vector.length cVec
                              val entryV = Array.sub (endpoint, leB)
                              val entryChild = Array.sub (inBlossom, entryV)
                              fun findIdx i =
                                if i >= mLen then 0
                                else if Vector.sub (cVec, i) = entryChild then i
                                else findIdx (i + 1)
                              val j0 = findIdx 0
                              val jStep = if j0 mod 2 = 1 then 1 else ~1
                              val j = ref j0
                              val p = ref leB
                              val () =
                                while !j <> 0 do
                                  let
                                    val p1 =
                                      if jStep = 1 then Vector.sub (eVec, !j)
                                      else flipEndp (Vector.sub (eVec, (!j - 1 + mLen) mod mLen))
                                    val nxtJ = (!j + jStep + mLen) mod mLen
                                    val p2 =
                                      if jStep = 1 then Vector.sub (eVec, nxtJ)
                                      else flipEndp (Vector.sub (eVec, (nxtJ - 1 + mLen) mod mLen))
                                  in
                                    assignLabel (Array.sub (endpoint, !p), 2, !p);
                                    Array.update (allowEdge, p1 div 2, true);
                                    Array.update (allowEdge, p2 div 2, true);
                                    p := p2;
                                    j := (nxtJ + jStep + mLen) mod mLen
                                  end
                              val baseV = Array.sub (endpoint, !p)
                              val () = assignLabel (baseV, 2, !p)
                            in
                              (* Refresh bestEdge for newly-unlabeled vertices from existing S-blossoms *)
                              List.app (fn c =>
                                if Array.sub (label, c) = 0 then
                                  List.app (fn v =>
                                    List.app (fn ep =>
                                      let
                                        val ek = ep div 2
                                        val w = Array.sub (endpoint, ep)
                                        val bw = Array.sub (inBlossom, w)
                                      in
                                        if Array.sub (label, bw) = 1 then
                                          let
                                            val curB = Array.sub (bestEdge, v)
                                          in
                                            if curB < 0 orelse IntInf.< (slack ek, slack curB) then
                                              Array.update (bestEdge, v, ek)
                                            else ()
                                          end
                                        else ()
                                      end) (Array.sub (neighEnd, v))) (blossomLeaves c)
                                else ()) childs
                            end
                          else ();

                          Array.update (label, b, ~1);
                          Array.update (labelEnd, b, ~1);
                          Array.update (blossomChilds, b, []);
                          Array.update (blossomEndps, b, []);
                          Array.update (blossomBase, b, ~1);
                          Array.update (blossomBestEdges, b, []);
                          Array.update (bestEdge, b, ~1);
                          unusedBlossoms := b :: (!unusedBlossoms);
                          run ()
                        end
                in
                  run ()
                end

              fun augmentBlossom (bRoot : int, vRoot : int) : unit =
                let
                  val stk = DynArray.new (16, (0, 0))
                  val () = DynArray.push (stk, (bRoot, vRoot))
                  fun run () =
                    case DynArray.pop stk of
                      NONE => ()
                    | SOME (b, v) =>
                        let
                          val childs = Array.sub (blossomChilds, b)
                          val endps = Array.sub (blossomEndps, b)
                          val cVec = Vector.fromList childs
                          val eVec = Vector.fromList endps
                          val mLen = Vector.length cVec
                          fun findTop t =
                            let val pt = Array.sub (blossomParent, t)
                            in if pt = b then t else findTop pt end
                          val tEntry = findTop v
                          val () =
                            if tEntry >= n then DynArray.push (stk, (tEntry, v)) else ()
                          fun findIdx i =
                            if i >= mLen then 0
                            else if Vector.sub (cVec, i) = tEntry then i
                            else findIdx (i + 1)
                          val i0 = findIdx 0
                          val jStep = if i0 mod 2 = 1 then 1 else ~1
                          val j = ref i0
                          val () =
                            while !j <> 0 do
                              let
                                val j1 = (!j + jStep + mLen) mod mLen
                                val t1 = Vector.sub (cVec, j1)
                                val j2 = (j1 + jStep + mLen) mod mLen
                                val t2 = Vector.sub (cVec, j2)
                                val p =
                                  if jStep = 1 then Vector.sub (eVec, j1)
                                  else Vector.sub (eVec, j2)
                                val u1 = Array.sub (endpoint, flipEndp p)
                                val u2 = Array.sub (endpoint, p)
                              in
                                if jStep = 1 then
                                  (if t1 >= n then DynArray.push (stk, (t1, u1)) else ();
                                   if t2 >= n then DynArray.push (stk, (t2, u2)) else ())
                                else
                                  (if t1 >= n then DynArray.push (stk, (t1, u2)) else ();
                                   if t2 >= n then DynArray.push (stk, (t2, u1)) else ());
                                Array.update (mateEnd, u1, p);
                                Array.update (mateEnd, u2, flipEndp p);
                                j := j2
                              end
                          val newChilds =
                            List.tabulate (mLen, fn idx => Vector.sub (cVec, (i0 + idx) mod mLen))
                          val newEndps =
                            List.tabulate (mLen, fn idx => Vector.sub (eVec, (i0 + idx) mod mLen))
                        in
                          Array.update (blossomChilds, b, newChilds);
                          Array.update (blossomEndps, b, newEndps);
                          Array.update (blossomBase, b, v);
                          run ()
                        end
                in
                  run ()
                end

              fun augmentMatching (k : int) : unit =
                let
                  val v0 = Array.sub (eU, k)
                  val w0 = Array.sub (eV, k)
                  fun augSide (s0, p0) =
                    let
                      fun loop2 (s, p) =
                        let
                          val bs = Array.sub (inBlossom, s)
                          val () = if bs >= n then augmentBlossom (bs, s) else ()
                          val () = Array.update (mateEnd, s, p)
                        in
                          case Array.sub (labelEnd, bs) of
                            ~1 => ()
                          | le =>
                              let
                                val t = Array.sub (endpoint, le)
                                val bt = Array.sub (inBlossom, t)
                                val le2 = Array.sub (labelEnd, bt)
                                val t2 = Array.sub (endpoint, le2)
                                val sNext = Array.sub (endpoint, flipEndp le2)
                              in
                                if bt >= n then augmentBlossom (bt, t2) else ();
                                Array.update (mateEnd, t2, flipEndp le2);
                                loop2 (sNext, le2)
                              end
                        end
                    in
                      loop2 (s0, p0)
                    end
                in
                  augSide (v0, 2 * k);
                  augSide (w0, 2 * k + 1)
                end

              (* Primal-dual stages with maxcardinality = true (vertex duals free in sign) *)
              fun runStages () : unit =
                let
                  fun clearLabels i =
                    if i >= nMax then ()
                    else
                      (Array.update (label, i, 0);
                       Array.update (bestEdge, i, ~1);
                       if i >= n then Array.update (blossomBestEdges, i, []) else ();
                       clearLabels (i + 1))
                  val () = clearLabels 0
                  val () = Array.modify (fn _ => false) allowEdge
                  val () = DynArray.clear queue
                  val anyFree = ref false
                  val () =
                    let
                      fun seed v =
                        if v >= n then ()
                        else
                          (if Array.sub (mateEnd, v) < 0
                              andalso Array.sub (label, Array.sub (inBlossom, v)) = 0 then
                             (anyFree := true; assignLabel (v, 1, ~1))
                           else ();
                           seed (v + 1))
                    in seed 0 end
                in
                  if not (!anyFree) then ()
                  else
                    let
                      val augmented = ref false
                      val stopped = ref false

                      fun subStage () =
                        if !augmented orelse !stopped then ()
                        else
                          let
                            val qIdx = ref 0
                            fun scanQ () =
                              if !qIdx >= DynArray.length queue orelse !augmented then ()
                              else
                                let
                                  val v = DynArray.sub (queue, !qIdx)
                                  val () = qIdx := !qIdx + 1
                                  fun scanNeigh [] = ()
                                    | scanNeigh (p :: ps) =
                                        if !augmented then ()
                                        else
                                          let
                                            val k = p div 2
                                            val w = Array.sub (endpoint, p)
                                            val bv = Array.sub (inBlossom, v)
                                            val bw = Array.sub (inBlossom, w)
                                          in
                                            if bv = bw then scanNeigh ps
                                            else
                                              let
                                                val kSlack =
                                                  if Array.sub (allowEdge, k) then z0
                                                  else
                                                    let val s = slack k
                                                    in
                                                      if IntInf.<= (s, z0) then
                                                        (Array.update (allowEdge, k, true); z0)
                                                      else s
                                                    end
                                              in
                                                if Array.sub (allowEdge, k) then
                                                  if Array.sub (label, bw) = 0 then
                                                    assignLabel (w, 2, p)
                                                  else if Array.sub (label, bw) = 1 then
                                                    let val base = scanBlossom (v, w)
                                                    in
                                                      if base >= 0 then addBlossom (base, k)
                                                      else (augmentMatching k; augmented := true)
                                                    end
                                                  else if Array.sub (label, w) = 0 then
                                                    (Array.update (label, w, 2);
                                                     Array.update (labelEnd, w, p))
                                                  else ()
                                                else if Array.sub (label, bw) = 1 then
                                                  let val curB = Array.sub (bestEdge, bv)
                                                  in
                                                    if curB < 0 orelse IntInf.< (kSlack, slack curB) then
                                                      Array.update (bestEdge, bv, k)
                                                    else ()
                                                  end
                                                else if Array.sub (label, bw) = 0 then
                                                  let val curB = Array.sub (bestEdge, w)
                                                  in
                                                    if curB < 0 orelse IntInf.< (kSlack, slack curB) then
                                                      Array.update (bestEdge, w, k)
                                                    else ()
                                                  end
                                                else ();
                                                scanNeigh ps
                                              end
                                          end
                                in
                                  scanNeigh (Array.sub (neighEnd, v));
                                  scanQ ()
                                end
                            val () = scanQ ()
                            val () = DynArray.clear queue
                          in
                            if !augmented then ()
                            else
                              let
                                val deltaType = ref ~1
                                val deltaOpt = ref (NONE : IntInf.int option)
                                val deltaEdge = ref ~1
                                val deltaBlossom = ref ~1

                                fun considerDelta (dVal : IntInf.int, dType : int,
                                                   dEdge : int, dBlos : int) =
                                  let
                                    val better =
                                      case !deltaOpt of
                                        NONE => true
                                      | SOME cur => IntInf.< (dVal, cur)
                                  in
                                    if better then
                                      (deltaOpt := SOME dVal;
                                       deltaType := dType;
                                       deltaEdge := dEdge;
                                       deltaBlossom := dBlos)
                                    else ()
                                  end

                                (* delta2: min slack(k) over S-to-free edges *)
                                val () =
                                  let
                                    fun scanV v =
                                      if v >= n then ()
                                      else
                                        (if Array.sub (label, Array.sub (inBlossom, v)) = 0
                                            andalso Array.sub (bestEdge, v) >= 0 then
                                           let val ek = Array.sub (bestEdge, v)
                                           in considerDelta (slack ek, 2, ek, ~1) end
                                         else ();
                                         scanV (v + 1))
                                  in scanV 0 end

                                (* delta3: min slack(k) / 2 over S-to-S top-level blossoms (exact integer!) *)
                                val () =
                                  let
                                    fun scanB b =
                                      if b >= nMax then ()
                                      else
                                        (if Array.sub (blossomParent, b) < 0
                                            andalso Array.sub (label, b) = 1
                                            andalso Array.sub (bestEdge, b) >= 0 then
                                           let
                                             val ek = Array.sub (bestEdge, b)
                                             val sHalf = IntInf.div (slack ek, z2)
                                           in
                                             considerDelta (sHalf, 3, ek, ~1)
                                           end
                                         else ();
                                         scanB (b + 1))
                                  in scanB 0 end

                                (* delta4: min dualVar[b] / 2 over T top-level blossoms (exact integer!) *)
                                val () =
                                  let
                                    fun scanB b =
                                      if b >= nMax then ()
                                      else
                                        (if Array.sub (blossomParent, b) < 0
                                            andalso Array.sub (label, b) = 2 then
                                           let val dbHalf = IntInf.div (Array.sub (dualVar, b), z2)
                                           in considerDelta (dbHalf, 4, ~1, b) end
                                         else ();
                                         scanB (b + 1))
                                  in scanB n end
                              in
                                case !deltaOpt of
                                  NONE =>
                                    (* Tutte-Berge barrier reached: no perfect matching exists *)
                                    stopped := true
                                | SOME dVal =>
                                    let
                                      val d2 = IntInf.* (z2, dVal)
                                      fun updV v =
                                        if v >= n then ()
                                        else
                                          let val lb = Array.sub (label, Array.sub (inBlossom, v))
                                          in
                                            if lb = 1 then
                                              Array.update (dualVar, v, IntInf.- (Array.sub (dualVar, v), dVal))
                                            else if lb = 2 then
                                              Array.update (dualVar, v, IntInf.+ (Array.sub (dualVar, v), dVal))
                                            else ();
                                            updV (v + 1)
                                          end
                                      fun updB b =
                                        if b >= nMax then ()
                                        else
                                          (if Array.sub (blossomParent, b) < 0 then
                                             let val lb = Array.sub (label, b)
                                             in
                                               if lb = 1 then
                                                 Array.update (dualVar, b, IntInf.+ (Array.sub (dualVar, b), d2))
                                               else if lb = 2 then
                                                 Array.update (dualVar, b, IntInf.- (Array.sub (dualVar, b), d2))
                                               else ()
                                             end
                                           else ();
                                           updB (b + 1))
                                      val () = (updV 0; updB n)
                                    in
                                      case !deltaType of
                                        2 =>
                                          let
                                            val ek = !deltaEdge
                                            val u0 = Array.sub (eU, ek)
                                            val v0 = Array.sub (eV, ek)
                                            val uUse =
                                              if Array.sub (label, Array.sub (inBlossom, u0)) = 0 then v0 else u0
                                          in
                                            Array.update (allowEdge, ek, true);
                                            DynArray.push (queue, uUse);
                                            subStage ()
                                          end
                                      | 3 =>
                                          let
                                            val ek = !deltaEdge
                                            val u0 = Array.sub (eU, ek)
                                          in
                                            Array.update (allowEdge, ek, true);
                                            DynArray.push (queue, u0);
                                            subStage ()
                                          end
                                      | _ =>
                                          (expandBlossom (!deltaBlossom, false);
                                           subStage ())
                                    end
                              end
                          end
                      val () = subStage ()
                    in
                      if !augmented then
                        let
                          fun expZero b =
                            if b >= nMax then ()
                            else
                              (if Array.sub (blossomParent, b) < 0
                                  andalso Array.sub (dualVar, b) = z0 then
                                 expandBlossom (b, true)
                               else ();
                               expZero (b + 1))
                        in
                          expZero n;
                          runStages ()
                        end
                      else ()
                    end
                end

              val () = runStages ()

              (* Verify perfect matching covering all n vertices *)
              val allMatched =
                let
                  fun chk v =
                    if v >= n then true
                    else Array.sub (mateEnd, v) >= 0 andalso chk (v + 1)
                in chk 0 end
            in
              if not allMatched then infeasibleResult ()
              else
                let
                  val mateVec = Vector.tabulate (n, fn v =>
                    SOME (Array.sub (endpoint, Array.sub (mateEnd, v))))
                  val matchedRev = ref []
                  val totalCost = ref z0
                  fun collect v =
                    if v >= n then ()
                    else
                      let
                        val p = Array.sub (mateEnd, v)
                        val u = Array.sub (endpoint, p)
                      in
                        if v < u then
                          let val oe = Array.sub (eOrig, p div 2)
                          in
                            matchedRev := oe :: !matchedRev;
                            totalCost := IntInf.+ (!totalCost, #cost (Vector.sub (edges, oe)))
                          end
                        else ();
                        collect (v + 1)
                      end
                  val () = collect 0
                in
                  {
                    status = Optimal,
                    totalCost = !totalCost,
                    mate = mateVec,
                    matchedEdges = ListSort.sort Int.compare (!matchedRev)
                  }
                end
            end
        end
    end
end
