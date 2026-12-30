(* Compact CSR/CSC graph topology, dense property maps, and zero-copy views.

   Implements: GRAPH_CSR *)
structure GraphCsr :> GRAPH_CSR =
struct
  datatype direction =
      Directed
    | Undirected
    | Mixed

  type node_id = int
  type edge_id = int

  type csc_index = {
    inPtr : int vector,
    inSrc : node_id vector,
    inEdge : edge_id vector
  }

  type t = {
    dir : direction,
    n : int,
    m : int,
    multi : bool,
    selfLoops : bool,
    outPtr : int vector,
    outDst : node_id vector,
    outEdge : edge_id vector,
    edgeSrc : node_id vector,
    edgeDst : node_id vector,
    edgeWeights : real vector option,
    edgeDir : bool vector option,
    inCsc : csc_index option ref
  }

  type view = {
    base : t,
    reversed : bool,
    forceUndirected : bool,
    nodePred : (node_id -> bool) option,
    edgePred : (edge_id -> bool) option
  }

  type 'a node_map = 'a array
  type 'a edge_map = 'a array

  fun checkNode (g : t, u : node_id) =
    if u < 0 orelse u >= #n g then
      GraphError.fail (GraphError.InvalidNode,
        "node " ^ Int.toString u ^ " out of range 0.." ^ Int.toString (#n g - 1))
    else ()

  fun checkEdge (g : t, e : edge_id) =
    if e < 0 orelse e >= #m g then
      GraphError.fail (GraphError.InvalidEdge,
        "edge " ^ Int.toString e ^ " out of range 0.." ^ Int.toString (#m g - 1))
    else ()

  fun edgeDirectedAt (dir : direction, edgeDir : bool vector option, e : int) : bool =
    case dir of
      Directed => true
    | Undirected => false
    | Mixed =>
        (case edgeDir of
           NONE => true
         | SOME dv => Vector.sub (dv, e))

  fun computeFlags (n : int, outPtr : int vector, outDst : node_id vector,
                    edgeSrc : node_id vector, edgeDst : node_id vector) : bool * bool =
    let
      val m = Vector.length edgeSrc
      val hasLoop =
        let
          fun loop i =
            if i >= m then false
            else if Vector.sub (edgeSrc, i) = Vector.sub (edgeDst, i) then true
            else loop (i + 1)
        in
          loop 0
        end
      val seen = Array.array (n, ~1)
      fun checkNode u =
        if u >= n then false
        else
          let
            val lo = Vector.sub (outPtr, u)
            val hi = Vector.sub (outPtr, u + 1)
            fun scan k =
              if k >= hi then false
              else
                let val v = Vector.sub (outDst, k)
                in
                  if Array.sub (seen, v) = u then true
                  else (Array.update (seen, v, u); scan (k + 1))
                end
          in
            if scan lo then true else checkNode (u + 1)
          end
    in
      (checkNode 0, hasLoop)
    end

  fun buildCsrFromArrays (lim : GraphLimits.limits,
                          dir : direction,
                          n : int,
                          m : int,
                          edgeSrc : node_id vector,
                          edgeDst : node_id vector,
                          edgeWeights : real vector option,
                          edgeDir : bool vector option) : t =
    let
      val () = GraphLimits.checkNodes (lim, n)
      val () = GraphLimits.checkEdges (lim, m)
      val counts = Array.array (n, 0)
      fun countLoop e =
        if e >= m then ()
        else
          let
            val u = Vector.sub (edgeSrc, e)
            val v = Vector.sub (edgeDst, e)
            val isD = edgeDirectedAt (dir, edgeDir, e)
          in
            if u < 0 orelse u >= n then
              GraphError.fail (GraphError.InvalidNode, "edge source out of range")
            else if v < 0 orelse v >= n then
              GraphError.fail (GraphError.InvalidNode, "edge destination out of range")
            else ();
            Array.update (counts, u, Array.sub (counts, u) + 1);
            if not isD andalso u <> v then
              Array.update (counts, v, Array.sub (counts, v) + 1)
            else ();
            countLoop (e + 1)
          end
      val () = countLoop 0
      val ptrArr = Array.array (n + 1, 0)
      fun prefixLoop (i, acc) =
        if i >= n then Array.update (ptrArr, n, acc)
        else
          let val c = Array.sub (counts, i)
          in Array.update (ptrArr, i, acc); prefixLoop (i + 1, acc + c) end
      val () = prefixLoop (0, 0)
      val totalAdj = Array.sub (ptrArr, n)
      val cursor = Array.tabulate (n, fn i => Array.sub (ptrArr, i))
      val dstArr = Array.array (totalAdj, 0)
      val edgeArr = Array.array (totalAdj, 0)
      fun fillLoop e =
        if e >= m then ()
        else
          let
            val u = Vector.sub (edgeSrc, e)
            val v = Vector.sub (edgeDst, e)
            val isD = edgeDirectedAt (dir, edgeDir, e)
            val posU = Array.sub (cursor, u)
          in
            Array.update (cursor, u, posU + 1);
            Array.update (dstArr, posU, v);
            Array.update (edgeArr, posU, e);
            if not isD andalso u <> v then
              let val posV = Array.sub (cursor, v)
              in
                Array.update (cursor, v, posV + 1);
                Array.update (dstArr, posV, u);
                Array.update (edgeArr, posV, e)
              end
            else ();
            fillLoop (e + 1)
          end
      val () = fillLoop 0
      val outPtr = Array.vector ptrArr
      val outDst = Array.vector dstArr
      val outEdge = Array.vector edgeArr
      val (multi, selfLoops) = computeFlags (n, outPtr, outDst, edgeSrc, edgeDst)
    in
      {
        dir = dir,
        n = n,
        m = m,
        multi = multi,
        selfLoops = selfLoops,
        outPtr = outPtr,
        outDst = outDst,
        outEdge = outEdge,
        edgeSrc = edgeSrc,
        edgeDst = edgeDst,
        edgeWeights = edgeWeights,
        edgeDir = edgeDir,
        inCsc = ref NONE
      }
    end

  fun empty (dir : direction) : t =
    {
      dir = dir,
      n = 0,
      m = 0,
      multi = false,
      selfLoops = false,
      outPtr = Vector.fromList [0],
      outDst = Vector.fromList [],
      outEdge = Vector.fromList [],
      edgeSrc = Vector.fromList [],
      edgeDst = Vector.fromList [],
      edgeWeights = NONE,
      edgeDir = NONE,
      inCsc = ref NONE
    }

  fun fromEdgesWithLimits (lim : GraphLimits.limits)
      {direction = dir, nodeCount = n, edges = es} : t =
    let
      val () = GraphLimits.checkNodes (lim, n)
      val m = List.length es
      val () = GraphLimits.checkEdges (lim, m)
      val srcArr = Array.array (m, 0)
      val dstArr = Array.array (m, 0)
      val wArr = Array.array (m, 1.0)
      val dirArr = if dir = Mixed then SOME (Array.array (m, true)) else NONE
      fun load (i, []) = ()
        | load (i, {src, dst, weight, directed} :: rest) =
            let
              val () =
                if not (Real.isFinite weight) then
                  GraphError.fail (GraphError.InvalidArgument, "non-finite edge weight")
                else ()
              val () =
                case dir of
                  Directed =>
                    if not directed then
                      GraphError.fail (GraphError.InvalidArgument,
                        "undirected edge in Directed graph")
                    else ()
                | Undirected =>
                    if directed then
                      GraphError.fail (GraphError.InvalidArgument,
                        "directed edge in Undirected graph")
                    else ()
                | Mixed => ()
            in
              Array.update (srcArr, i, src);
              Array.update (dstArr, i, dst);
              Array.update (wArr, i, weight);
              (case dirArr of
                 SOME a => Array.update (a, i, directed)
               | NONE => ());
              load (i + 1, rest)
            end
      val () = load (0, es)
    in
      buildCsrFromArrays (lim, dir, n, m,
        Array.vector srcArr,
        Array.vector dstArr,
        SOME (Array.vector wArr),
        Option.map Array.vector dirArr)
    end

  fun fromEdges spec = fromEdgesWithLimits GraphLimits.defaultLimits spec

  fun fromEdgesUnweighted {direction = dir, nodeCount = n, edges = es} : t =
    let
      val lim = GraphLimits.defaultLimits
      val () = GraphLimits.checkNodes (lim, n)
      val m = List.length es
      val () = GraphLimits.checkEdges (lim, m)
      val srcArr = Array.array (m, 0)
      val dstArr = Array.array (m, 0)
      fun load (i, []) = ()
        | load (i, (u, v) :: rest) =
            (Array.update (srcArr, i, u);
             Array.update (dstArr, i, v);
             load (i + 1, rest))
      val () = load (0, es)
      val edgeDir =
        case dir of
          Mixed => SOME (Vector.tabulate (m, fn _ => true))
        | _ => NONE
    in
      buildCsrFromArrays (lim, dir, n, m,
        Array.vector srcArr,
        Array.vector dstArr,
        NONE,
        edgeDir)
    end

  fun fromCsr {direction = dir, nodeCount = n, outPtr, outDst, outEdge,
               edgeSrc, edgeDst, edgeWeights, edgeDirected} : t =
    let
      val lim = GraphLimits.defaultLimits
      val () = GraphLimits.checkNodes (lim, n)
      val m = Vector.length edgeSrc
      val () = GraphLimits.checkEdges (lim, m)
      val () =
        if Vector.length edgeDst <> m then
          GraphError.fail (GraphError.InvalidArgument, "edgeSrc/edgeDst length mismatch")
        else if Vector.length outPtr <> n + 1 then
          GraphError.fail (GraphError.InvalidArgument, "outPtr length must be nodeCount + 1")
        else if Vector.sub (outPtr, 0) <> 0 then
          GraphError.fail (GraphError.InvalidArgument, "outPtr[0] must be 0")
        else ()
      val totalAdj = Vector.sub (outPtr, n)
      val () =
        if Vector.length outDst <> totalAdj orelse Vector.length outEdge <> totalAdj then
          GraphError.fail (GraphError.InvalidArgument, "outDst/outEdge length mismatch with outPtr[n]")
        else ()
      fun checkPtr u =
        if u >= n then ()
        else
          let
            val lo = Vector.sub (outPtr, u)
            val hi = Vector.sub (outPtr, u + 1)
          in
            if lo < 0 orelse hi < lo then
              GraphError.fail (GraphError.InvalidArgument, "outPtr must be monotonic")
            else checkPtr (u + 1)
          end
      val () = checkPtr 0
      fun checkAdj k =
        if k >= totalAdj then ()
        else
          let
            val v = Vector.sub (outDst, k)
            val e = Vector.sub (outEdge, k)
          in
            if v < 0 orelse v >= n then
              GraphError.fail (GraphError.InvalidNode, "outDst contains out-of-range node")
            else if e < 0 orelse e >= m then
              GraphError.fail (GraphError.InvalidEdge, "outEdge contains out-of-range edge")
            else checkAdj (k + 1)
          end
      val () = checkAdj 0
      fun checkEdgesLoop e =
        if e >= m then ()
        else
          let
            val u = Vector.sub (edgeSrc, e)
            val v = Vector.sub (edgeDst, e)
          in
            if u < 0 orelse u >= n orelse v < 0 orelse v >= n then
              GraphError.fail (GraphError.InvalidNode, "edge endpoint out of range")
            else checkEdgesLoop (e + 1)
          end
      val () = checkEdgesLoop 0
      val () =
        case edgeWeights of
          NONE => ()
        | SOME wv =>
            if Vector.length wv <> m then
              GraphError.fail (GraphError.InvalidArgument, "edgeWeights length mismatch")
            else
              Vector.app (fn w =>
                if Real.isFinite w then ()
                else GraphError.fail (GraphError.InvalidArgument, "non-finite edge weight")) wv
      val () =
        case edgeDirected of
          NONE => ()
        | SOME dv =>
            if Vector.length dv <> m then
              GraphError.fail (GraphError.InvalidArgument, "edgeDirected length mismatch")
            else
              case dir of
                Directed =>
                  Vector.app (fn d =>
                    if d then ()
                    else GraphError.fail (GraphError.InvalidArgument, "undirected edge in Directed CSR")) dv
              | Undirected =>
                  Vector.app (fn d =>
                    if not d then ()
                    else GraphError.fail (GraphError.InvalidArgument, "directed edge in Undirected CSR")) dv
              | Mixed => ()
      (* Verify that CSR adjacency (outPtr/outDst/outEdge) is consistent with edgeSrc/edgeDst. *)
      val edgeSeen = Array.array (m, 0)
      fun checkRow u =
        if u >= n then ()
        else
          let
            val lo = Vector.sub (outPtr, u)
            val hi = Vector.sub (outPtr, u + 1)
            fun scan k =
              if k >= hi then ()
              else
                let
                  val v = Vector.sub (outDst, k)
                  val e = Vector.sub (outEdge, k)
                  val su = Vector.sub (edgeSrc, e)
                  val dv = Vector.sub (edgeDst, e)
                  val isD = edgeDirectedAt (dir, edgeDirected, e)
                  val seen = Array.sub (edgeSeen, e)
                in
                  if u = su andalso v = dv then
                    if seen mod 2 = 1 then
                      GraphError.fail (GraphError.InvalidArgument,
                        "duplicate CSR adjacency entry for edge")
                    else
                      Array.update (edgeSeen, e, seen + 1)
                  else if not isD andalso su <> dv andalso u = dv andalso v = su then
                    if seen >= 2 then
                      GraphError.fail (GraphError.InvalidArgument,
                        "duplicate reverse CSR adjacency entry for edge")
                    else
                      Array.update (edgeSeen, e, seen + 2)
                  else
                    GraphError.fail (GraphError.InvalidArgument,
                      "outDst/outEdge inconsistent with edgeSrc/edgeDst");
                  scan (k + 1)
                end
          in
            scan lo;
            checkRow (u + 1)
          end
      val () = checkRow 0
      fun checkCoverage e =
        if e >= m then ()
        else
          let
            val su = Vector.sub (edgeSrc, e)
            val dv = Vector.sub (edgeDst, e)
            val isD = edgeDirectedAt (dir, edgeDirected, e)
            val expected = if isD orelse su = dv then 1 else 3
          in
            if Array.sub (edgeSeen, e) <> expected then
              GraphError.fail (GraphError.InvalidArgument,
                "CSR adjacency missing edge entry")
            else checkCoverage (e + 1)
          end
      val () = checkCoverage 0
      val (multi, selfLoops) = computeFlags (n, outPtr, outDst, edgeSrc, edgeDst)
    in
      {
        dir = dir,
        n = n,
        m = m,
        multi = multi,
        selfLoops = selfLoops,
        outPtr = outPtr,
        outDst = outDst,
        outEdge = outEdge,
        edgeSrc = edgeSrc,
        edgeDst = edgeDst,
        edgeWeights = edgeWeights,
        edgeDir = edgeDirected,
        inCsc = ref NONE
      }
    end

  fun ensureInCsc (g : t) : csc_index =
    case #dir g of
      Undirected =>
        {inPtr = #outPtr g, inSrc = #outDst g, inEdge = #outEdge g}
    | _ =>
        (case !(#inCsc g) of
           SOME idx => idx
         | NONE =>
             let
               val n = #n g
               val m = #m g
               val edgeSrc = #edgeSrc g
               val edgeDst = #edgeDst g
               val edgeDir = #edgeDir g
               val dir = #dir g
               val counts = Array.array (n, 0)
               fun countLoop e =
                 if e >= m then ()
                 else
                   let
                     val u = Vector.sub (edgeSrc, e)
                     val v = Vector.sub (edgeDst, e)
                     val isD = edgeDirectedAt (dir, edgeDir, e)
                   in
                     if isD then
                       Array.update (counts, v, Array.sub (counts, v) + 1)
                     else
                       (Array.update (counts, u, Array.sub (counts, u) + 1);
                        if u <> v then
                          Array.update (counts, v, Array.sub (counts, v) + 1)
                        else ());
                     countLoop (e + 1)
                   end
               val () = countLoop 0
               val ptrArr = Array.array (n + 1, 0)
               fun prefix (i, acc) =
                 if i >= n then Array.update (ptrArr, n, acc)
                 else
                   let val c = Array.sub (counts, i)
                   in Array.update (ptrArr, i, acc); prefix (i + 1, acc + c) end
               val () = prefix (0, 0)
               val total = Array.sub (ptrArr, n)
               val cursor = Array.tabulate (n, fn i => Array.sub (ptrArr, i))
               val srcArr = Array.array (total, 0)
               val edgeArr = Array.array (total, 0)
               fun fill e =
                 if e >= m then ()
                 else
                   let
                     val u = Vector.sub (edgeSrc, e)
                     val v = Vector.sub (edgeDst, e)
                     val isD = edgeDirectedAt (dir, edgeDir, e)
                   in
                     if isD then
                       let val p = Array.sub (cursor, v)
                       in
                         Array.update (cursor, v, p + 1);
                         Array.update (srcArr, p, u);
                         Array.update (edgeArr, p, e)
                       end
                     else
                       let val pu = Array.sub (cursor, u)
                       in
                         Array.update (cursor, u, pu + 1);
                         Array.update (srcArr, pu, v);
                         Array.update (edgeArr, pu, e);
                         if u <> v then
                           let val pv = Array.sub (cursor, v)
                           in
                             Array.update (cursor, v, pv + 1);
                             Array.update (srcArr, pv, u);
                             Array.update (edgeArr, pv, e)
                           end
                         else ()
                       end;
                     fill (e + 1)
                   end
               val () = fill 0
               val idx = {
                 inPtr = Array.vector ptrArr,
                 inSrc = Array.vector srcArr,
                 inEdge = Array.vector edgeArr
               }
             in
               #inCsc g := SOME idx;
               idx
             end)

  fun direction (g : t) = #dir g
  fun nodeCount (g : t) = #n g
  fun edgeCount (g : t) = #m g
  fun isMulti (g : t) = #multi g
  fun hasSelfLoops (g : t) = #selfLoops g

  fun outDegree (g : t, u : node_id) =
    let
      val () = checkNode (g, u)
      val p = #outPtr g
    in
      Vector.sub (p, u + 1) - Vector.sub (p, u)
    end

  fun inDegree (g : t, u : node_id) =
    let
      val () = checkNode (g, u)
      val idx = ensureInCsc g
      val p = #inPtr idx
    in
      Vector.sub (p, u + 1) - Vector.sub (p, u)
    end

  fun outNeighbors (g : t, u : node_id) =
    let
      val () = checkNode (g, u)
      val p = #outPtr g
    in
      {offsets = (Vector.sub (p, u), Vector.sub (p, u + 1)),
       dst = #outDst g,
       edges = #outEdge g}
    end

  fun inNeighbors (g : t, u : node_id) =
    let
      val () = checkNode (g, u)
      val idx = ensureInCsc g
      val p = #inPtr idx
    in
      {offsets = (Vector.sub (p, u), Vector.sub (p, u + 1)),
       src = #inSrc idx,
       edges = #inEdge idx}
    end

  fun outPtr (g : t) = #outPtr g
  fun outDst (g : t) = #outDst g
  fun outEdge (g : t) = #outEdge g

  fun edgeEndpoints (g : t, e : edge_id) =
    let val () = checkEdge (g, e)
    in (Vector.sub (#edgeSrc g, e), Vector.sub (#edgeDst g, e)) end

  fun edgeDirected (g : t, e : edge_id) =
    let val () = checkEdge (g, e)
    in edgeDirectedAt (#dir g, #edgeDir g, e) end

  fun edgeWeight (g : t, e : edge_id) =
    let val () = checkEdge (g, e)
    in
      case #edgeWeights g of
        NONE => 1.0
      | SOME wv => Vector.sub (wv, e)
    end

  fun hasWeights (g : t) = Option.isSome (#edgeWeights g)

  fun weights (g : t) =
    case #edgeWeights g of
      SOME wv => wv
    | NONE => Vector.tabulate (#m g, fn _ => 1.0)

  fun foldOut f init (g : t, u : node_id) =
    let
      val {offsets = (lo, hi), dst, edges} = outNeighbors (g, u)
      fun loop (k, acc) =
        if k >= hi then acc
        else loop (k + 1, f (Vector.sub (dst, k), Vector.sub (edges, k), acc))
    in
      loop (lo, init)
    end

  fun foldIn f init (g : t, u : node_id) =
    let
      val {offsets = (lo, hi), src, edges} = inNeighbors (g, u)
      fun loop (k, acc) =
        if k >= hi then acc
        else loop (k + 1, f (Vector.sub (src, k), Vector.sub (edges, k), acc))
    in
      loop (lo, init)
    end

  (* ---- Dense node_map and edge_map ---- *)

  fun nodeMap (g : t, init : 'a) : 'a node_map =
    Array.array (#n g, init)

  fun nodeMapTabulate (g : t, f : node_id -> 'a) : 'a node_map =
    Array.tabulate (#n g, f)

  fun nodeMapFromVector (g : t, v : 'a vector) : 'a node_map =
    if Vector.length v <> #n g then
      GraphError.fail (GraphError.InvalidArgument, "nodeMapFromVector: vector length mismatch")
    else
      Array.tabulate (#n g, fn i => Vector.sub (v, i))

  fun nodeMapSub (m : 'a node_map, u : node_id) : 'a =
    if u < 0 orelse u >= Array.length m then
      GraphError.fail (GraphError.InvalidNode, "nodeMap index out of range")
    else
      Array.sub (m, u)

  fun nodeMapUpdate (m : 'a node_map, u : node_id, x : 'a) : unit =
    if u < 0 orelse u >= Array.length m then
      GraphError.fail (GraphError.InvalidNode, "nodeMap index out of range")
    else
      Array.update (m, u, x)

  fun nodeMapToVector (m : 'a node_map) : 'a vector = Array.vector m
  fun nodeMapLength (m : 'a node_map) : int = Array.length m

  fun edgeMap (g : t, init : 'a) : 'a edge_map =
    Array.array (#m g, init)

  fun edgeMapTabulate (g : t, f : edge_id -> 'a) : 'a edge_map =
    Array.tabulate (#m g, f)

  fun edgeMapFromVector (g : t, v : 'a vector) : 'a edge_map =
    if Vector.length v <> #m g then
      GraphError.fail (GraphError.InvalidArgument, "edgeMapFromVector: vector length mismatch")
    else
      Array.tabulate (#m g, fn i => Vector.sub (v, i))

  fun edgeMapSub (m : 'a edge_map, e : edge_id) : 'a =
    if e < 0 orelse e >= Array.length m then
      GraphError.fail (GraphError.InvalidEdge, "edgeMap index out of range")
    else
      Array.sub (m, e)

  fun edgeMapUpdate (m : 'a edge_map, e : edge_id, x : 'a) : unit =
    if e < 0 orelse e >= Array.length m then
      GraphError.fail (GraphError.InvalidEdge, "edgeMap index out of range")
    else
      Array.update (m, e, x)

  fun edgeMapToVector (m : 'a edge_map) : 'a vector = Array.vector m
  fun edgeMapLength (m : 'a edge_map) : int = Array.length m

  (* ---- Zero-copy views ---- *)

  fun fullView (g : t) : view =
    {base = g, reversed = false, forceUndirected = false, nodePred = NONE, edgePred = NONE}

  fun reverseView (vw : view) : view =
    if #forceUndirected vw then vw
    else {
      base = #base vw,
      reversed = not (#reversed vw),
      forceUndirected = false,
      nodePred = #nodePred vw,
      edgePred = #edgePred vw
    }

  fun undirectedView (vw : view) : view =
    {
      base = #base vw,
      reversed = false,
      forceUndirected = true,
      nodePred = #nodePred vw,
      edgePred = #edgePred vw
    }

  fun composePred (NONE, p) = SOME p
    | composePred (SOME q, p) = SOME (fn x => q x andalso p x)

  fun filterNodes pred (vw : view) : view =
    {
      base = #base vw,
      reversed = #reversed vw,
      forceUndirected = #forceUndirected vw,
      nodePred = composePred (#nodePred vw, pred),
      edgePred = #edgePred vw
    }

  fun filterEdges pred (vw : view) : view =
    {
      base = #base vw,
      reversed = #reversed vw,
      forceUndirected = #forceUndirected vw,
      nodePred = #nodePred vw,
      edgePred = composePred (#edgePred vw, pred)
    }

  fun viewBase (vw : view) = #base vw

  fun viewDirection (vw : view) =
    if #forceUndirected vw then Undirected else #dir (#base vw)

  fun viewNodeCount (vw : view) = #n (#base vw)
  fun viewEdgeCount (vw : view) = #m (#base vw)

  fun passNode (vw : view, u : node_id) : bool =
    case #nodePred vw of
      NONE => true
    | SOME p => p u

  fun passEdge (vw : view, e : edge_id) : bool =
    case #edgePred vw of
      NONE => true
    | SOME p => p e

  fun viewHasNode (vw : view, u : node_id) : bool =
    u >= 0 andalso u < #n (#base vw) andalso passNode (vw, u)

  fun viewHasEdge (vw : view, e : edge_id) : bool =
    let val g = #base vw
    in
      e >= 0 andalso e < #m g
      andalso passEdge (vw, e)
      andalso passNode (vw, Vector.sub (#edgeSrc g, e))
      andalso passNode (vw, Vector.sub (#edgeDst g, e))
    end

  fun viewFoldOut f init (vw : view, u : node_id) =
    let
      val g = #base vw
      val () = checkNode (g, u)
    in
      if not (passNode (vw, u)) then init
      else if #forceUndirected vw then
        let
          val {offsets = (olo, ohi), dst, edges} = outNeighbors (g, u)
          fun loopOut (k, acc) =
            if k >= ohi then acc
            else
              let
                val v = Vector.sub (dst, k)
                val e = Vector.sub (edges, k)
                val acc' =
                  if passEdge (vw, e) andalso passNode (vw, v) then f (v, e, acc)
                  else acc
              in
                loopOut (k + 1, acc')
              end
          val acc1 = loopOut (olo, init)
        in
          case #dir g of
            Undirected => acc1
          | _ =>
              let
                val {offsets = (ilo, ihi), src, edges = iedges} = inNeighbors (g, u)
                fun loopIn (k, acc) =
                  if k >= ihi then acc
                  else
                    let
                      val v = Vector.sub (src, k)
                      val e = Vector.sub (iedges, k)
                      val acc' =
                        if v <> u andalso edgeDirected (g, e)
                           andalso passEdge (vw, e) andalso passNode (vw, v)
                        then f (v, e, acc)
                        else acc
                    in
                      loopIn (k + 1, acc')
                    end
              in
                loopIn (ilo, acc1)
              end
        end
      else if #reversed vw then
        let
          val {offsets = (lo, hi), src, edges} = inNeighbors (g, u)
          fun loop (k, acc) =
            if k >= hi then acc
            else
              let
                val v = Vector.sub (src, k)
                val e = Vector.sub (edges, k)
                val acc' =
                  if passEdge (vw, e) andalso passNode (vw, v) then f (v, e, acc)
                  else acc
              in
                loop (k + 1, acc')
              end
        in
          loop (lo, init)
        end
      else
        let
          val {offsets = (lo, hi), dst, edges} = outNeighbors (g, u)
          fun loop (k, acc) =
            if k >= hi then acc
            else
              let
                val v = Vector.sub (dst, k)
                val e = Vector.sub (edges, k)
                val acc' =
                  if passEdge (vw, e) andalso passNode (vw, v) then f (v, e, acc)
                  else acc
              in
                loop (k + 1, acc')
              end
        in
          loop (lo, init)
        end
    end

  fun viewFoldIn f init (vw : view, u : node_id) =
    let
      val g = #base vw
      val () = checkNode (g, u)
    in
      if not (passNode (vw, u)) then init
      else if #forceUndirected vw then viewFoldOut f init (vw, u)
      else if #reversed vw then
        let
          val {offsets = (lo, hi), dst, edges} = outNeighbors (g, u)
          fun loop (k, acc) =
            if k >= hi then acc
            else
              let
                val v = Vector.sub (dst, k)
                val e = Vector.sub (edges, k)
                val acc' =
                  if passEdge (vw, e) andalso passNode (vw, v) then f (v, e, acc)
                  else acc
              in
                loop (k + 1, acc')
              end
        in
          loop (lo, init)
        end
      else
        let
          val {offsets = (lo, hi), src, edges} = inNeighbors (g, u)
          fun loop (k, acc) =
            if k >= hi then acc
            else
              let
                val v = Vector.sub (src, k)
                val e = Vector.sub (edges, k)
                val acc' =
                  if passEdge (vw, e) andalso passNode (vw, v) then f (v, e, acc)
                  else acc
              in
                loop (k + 1, acc')
              end
        in
          loop (lo, init)
        end
    end

  fun viewOutDegree (vw : view, u : node_id) : int =
    let val g = #base vw
    in
      checkNode (g, u);
      if not (passNode (vw, u)) then 0
      else if not (#forceUndirected vw)
              andalso not (Option.isSome (#nodePred vw))
              andalso not (Option.isSome (#edgePred vw))
      then (if #reversed vw then inDegree (g, u) else outDegree (g, u))
      else viewFoldOut (fn (_, _, c) => c + 1) 0 (vw, u)
    end

  fun viewInDegree (vw : view, u : node_id) : int =
    let val g = #base vw
    in
      checkNode (g, u);
      if not (passNode (vw, u)) then 0
      else if not (#forceUndirected vw)
              andalso not (Option.isSome (#nodePred vw))
              andalso not (Option.isSome (#edgePred vw))
      then (if #reversed vw then outDegree (g, u) else inDegree (g, u))
      else viewFoldIn (fn (_, _, c) => c + 1) 0 (vw, u)
    end

  fun viewEdgeEndpoints (vw : view, e : edge_id) =
    let
      val g = #base vw
      val (u, v) = edgeEndpoints (g, e)
    in
      if #reversed vw andalso not (#forceUndirected vw) andalso edgeDirected (g, e)
      then (v, u)
      else (u, v)
    end

  fun viewEdgeDirected (vw : view, e : edge_id) =
    let
      val g = #base vw
      val () = checkEdge (g, e)
    in
      if #forceUndirected vw then false else edgeDirected (g, e)
    end

  fun viewEdgeWeight (vw : view, e : edge_id) = edgeWeight (#base vw, e)

  fun materialize (vw : view) : t =
    let
      val g = #base vw
      val n = #n g
      val m = #m g
      val newDir = viewDirection vw
      val nodeRemap = Array.array (n, ~1)
      fun mapNodes (u, nextId) =
        if u >= n then nextId
        else if passNode (vw, u) then
          (Array.update (nodeRemap, u, nextId); mapNodes (u + 1, nextId + 1))
        else mapNodes (u + 1, nextId)
      val n' = mapNodes (0, 0)
      val srcDyn = DynArray.new (if m < 16 then m else 16, 0)
      val dstDyn = DynArray.new (if m < 16 then m else 16, 0)
      val keepW = Option.isSome (#edgeWeights g)
      val wDyn = DynArray.new (if keepW then (if m < 16 then m else 16) else 0, 1.0)
      val keepD = (newDir = Mixed)
      val dDyn = DynArray.new (if keepD then (if m < 16 then m else 16) else 0, true)
      val edgeSrc = #edgeSrc g
      val edgeDst = #edgeDst g
      fun collectEdges e =
        if e >= m then ()
        else
          let
            val u = Vector.sub (edgeSrc, e)
            val v = Vector.sub (edgeDst, e)
          in
            if passEdge (vw, e) then
              let
                val u' = Array.sub (nodeRemap, u)
                val v' = Array.sub (nodeRemap, v)
              in
                if u' >= 0 andalso v' >= 0 then
                  let
                    val isD = if newDir = Undirected then false else edgeDirectedAt (#dir g, #edgeDir g, e)
                    val (su, dv) =
                      if #reversed vw andalso isD then (v', u') else (u', v')
                  in
                    DynArray.push (srcDyn, su);
                    DynArray.push (dstDyn, dv);
                    if keepW then DynArray.push (wDyn, edgeWeight (g, e)) else ();
                    if keepD then DynArray.push (dDyn, isD) else ()
                  end
                else ()
              end
            else ();
            collectEdges (e + 1)
          end
      val () = collectEdges 0
      val m' = DynArray.length srcDyn
      val defLim = GraphLimits.defaultLimits
      val matLim : GraphLimits.limits = {
        maxNodes = Int.max (#maxNodes defLim, n'),
        maxEdges = Int.max (#maxEdges defLim, m'),
        maxCrossings = #maxCrossings defLim,
        maxIsoStates = #maxIsoStates defLim,
        exactBudget = #exactBudget defLim
      }
    in
      buildCsrFromArrays (matLim, newDir, n', m',
        DynArray.toVector srcDyn,
        DynArray.toVector dstDyn,
        if keepW then SOME (DynArray.toVector wDyn) else NONE,
        if keepD then SOME (DynArray.toVector dDyn) else NONE)
    end
end
