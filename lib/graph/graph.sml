(* Ergonomic immutable polymorphic graphs (`Directed`, `Undirected`, `Mixed`)
   backed by persistent AVL maps and sets.

   Implements: GRAPH *)
structure Graph :> GRAPH =
struct
  datatype direction = datatype GraphCsr.direction

  datatype ('e1, 'e2) product_edge =
      LeftEdge of 'e1
    | RightEdge of 'e2

  type node_id = int
  type edge_id = int

  type edge_rec_dir = bool

  type 'e edge_entry = {
    src : node_id,
    dst : node_id,
    data : 'e,
    directed : edge_rec_dir
  }

  type ('n, 'e) t = {
    dir : direction,
    lim : GraphLimits.limits,
    nextNode : int,
    nextEdge : int,
    nodes : 'n IntMap.map,
    edges : ('e edge_entry) IntMap.map,
    outAdj : IntSet.set IntMap.map,
    inAdj : IntSet.set IntMap.map
  }

  fun emptyWithLimits (lim : GraphLimits.limits) (dir : direction) : ('n, 'e) t =
    let val () = GraphLimits.validate lim
    in
      {
        dir = dir,
        lim = lim,
        nextNode = 0,
        nextEdge = 0,
        nodes = IntMap.empty,
        edges = IntMap.empty,
        outAdj = IntMap.empty,
        inAdj = IntMap.empty
      }
    end

  fun empty dir = emptyWithLimits GraphLimits.defaultLimits dir

  fun direction (g : ('n, 'e) t) = #dir g
  fun limits (g : ('n, 'e) t) = #lim g
  fun isEmpty (g : ('n, 'e) t) = IntMap.isEmpty (#nodes g)
  fun nodeCount (g : ('n, 'e) t) = IntMap.size (#nodes g)
  fun edgeCount (g : ('n, 'e) t) = IntMap.size (#edges g)
  fun hasNode (g : ('n, 'e) t, u : node_id) = IntMap.member (#nodes g, u)
  fun hasEdge (g : ('n, 'e) t, e : edge_id) = IntMap.member (#edges g, e)
  fun findNode (g : ('n, 'e) t, u : node_id) = IntMap.find (#nodes g, u)

  fun nodeLabel (g : ('n, 'e) t, u : node_id) =
    case IntMap.find (#nodes g, u) of
      SOME x => x
    | NONE => GraphError.fail (GraphError.InvalidNode, "missing node " ^ Int.toString u)

  fun findEdge (g : ('n, 'e) t, e : edge_id) = IntMap.find (#edges g, e)

  fun edgeInfo (g : ('n, 'e) t, e : edge_id) =
    case IntMap.find (#edges g, e) of
      SOME info => info
    | NONE => GraphError.fail (GraphError.InvalidEdge, "missing edge " ^ Int.toString e)

  fun edgeEndpoints (g, e) =
    let val {src, dst, ...} = edgeInfo (g, e)
    in (src, dst) end

  fun edgeData (g, e) = #data (edgeInfo (g, e))
  fun edgeDirected (g, e) = #directed (edgeInfo (g, e))

  fun getSet (m : IntSet.set IntMap.map, k : int) : IntSet.set =
    case IntMap.find (m, k) of
      SOME s => s
    | NONE => IntSet.empty

  fun addToSet (m : IntSet.set IntMap.map, k : int, x : int) : IntSet.set IntMap.map =
    IntMap.insert (m, k, IntSet.add (getSet (m, k), x))

  fun delFromSet (m : IntSet.set IntMap.map, k : int, x : int) : IntSet.set IntMap.map =
    case IntMap.find (m, k) of
      NONE => m
    | SOME s => IntMap.insert (m, k, IntSet.remove (s, x))

  fun addNode (g : ('n, 'e) t, lbl : 'n) : ('n, 'e) t * node_id =
    let
      val () = GraphLimits.checkNodes (#lim g, IntMap.size (#nodes g) + 1)
      val id = #nextNode g
      val g' = {
        dir = #dir g,
        lim = #lim g,
        nextNode = id + 1,
        nextEdge = #nextEdge g,
        nodes = IntMap.insert (#nodes g, id, lbl),
        edges = #edges g,
        outAdj = IntMap.insert (#outAdj g, id, IntSet.empty),
        inAdj = IntMap.insert (#inAdj g, id, IntSet.empty)
      }
    in
      (g', id)
    end

  fun addNodeWithId (g : ('n, 'e) t, u : node_id, lbl : 'n) : ('n, 'e) t =
    let
      val () =
        if u < 0 then
          GraphError.fail (GraphError.InvalidNode, "negative node id " ^ Int.toString u)
        else if IntMap.member (#nodes g, u) then
          GraphError.fail (GraphError.InvalidNode, "duplicate node id " ^ Int.toString u)
        else ()
      val () = GraphLimits.checkNodes (#lim g, IntMap.size (#nodes g) + 1)
      val nextN = if u >= #nextNode g then u + 1 else #nextNode g
    in
      {
        dir = #dir g,
        lim = #lim g,
        nextNode = nextN,
        nextEdge = #nextEdge g,
        nodes = IntMap.insert (#nodes g, u, lbl),
        edges = #edges g,
        outAdj = IntMap.insert (#outAdj g, u, IntSet.empty),
        inAdj = IntMap.insert (#inAdj g, u, IntSet.empty)
      }
    end

  fun insertEdgeRaw (g : ('n, 'e) t, src : node_id, dst : node_id, data : 'e, directed : bool) : ('n, 'e) t * edge_id =
    let
      val () =
        if not (hasNode (g, src)) then
          GraphError.fail (GraphError.InvalidNode, "missing source node " ^ Int.toString src)
        else if not (hasNode (g, dst)) then
          GraphError.fail (GraphError.InvalidNode, "missing destination node " ^ Int.toString dst)
        else ()
      val () = GraphLimits.checkEdges (#lim g, IntMap.size (#edges g) + 1)
      val eid = #nextEdge g
      val info = {src = src, dst = dst, data = data, directed = directed}
      val out1 = addToSet (#outAdj g, src, eid)
      val in1 = addToSet (#inAdj g, dst, eid)
      val (out2, in2) =
        if directed orelse src = dst then (out1, in1)
        else (addToSet (out1, dst, eid), addToSet (in1, src, eid))
    in
      ({
        dir = #dir g,
        lim = #lim g,
        nextNode = #nextNode g,
        nextEdge = eid + 1,
        nodes = #nodes g,
        edges = IntMap.insert (#edges g, eid, info),
        outAdj = out2,
        inAdj = in2
      }, eid)
    end

  fun addEdge (g : ('n, 'e) t, {src, dst, data}) =
    let
      val directed = case #dir g of Undirected => false | _ => true
    in
      insertEdgeRaw (g, src, dst, data, directed)
    end

  fun addDirectedEdge (g : ('n, 'e) t, {src, dst, data}) =
    case #dir g of
      Undirected => GraphError.fail (GraphError.InvalidArgument, "cannot add directed edge to Undirected graph")
    | _ => insertEdgeRaw (g, src, dst, data, true)

  fun addUndirectedEdge (g : ('n, 'e) t, {src, dst, data}) =
    case #dir g of
      Directed => GraphError.fail (GraphError.InvalidArgument, "cannot add undirected edge to Directed graph")
    | _ => insertEdgeRaw (g, src, dst, data, false)

  fun updateNode (g : ('n, 'e) t, u : node_id, f : 'n -> 'n) : ('n, 'e) t =
    let val lbl = nodeLabel (g, u)
    in
      {
        dir = #dir g,
        lim = #lim g,
        nextNode = #nextNode g,
        nextEdge = #nextEdge g,
        nodes = IntMap.insert (#nodes g, u, f lbl),
        edges = #edges g,
        outAdj = #outAdj g,
        inAdj = #inAdj g
      }
    end

  fun updateEdge (g : ('n, 'e) t, e : edge_id, f : 'e -> 'e) : ('n, 'e) t =
    let
      val {src, dst, data, directed} = edgeInfo (g, e)
      val info' = {src = src, dst = dst, data = f data, directed = directed}
    in
      {
        dir = #dir g,
        lim = #lim g,
        nextNode = #nextNode g,
        nextEdge = #nextEdge g,
        nodes = #nodes g,
        edges = IntMap.insert (#edges g, e, info'),
        outAdj = #outAdj g,
        inAdj = #inAdj g
      }
    end

  fun removeEdge (g : ('n, 'e) t, e : edge_id) : ('n, 'e) t =
    let
      val {src, dst, directed, ...} = edgeInfo (g, e)
      val out1 = delFromSet (#outAdj g, src, e)
      val in1 = delFromSet (#inAdj g, dst, e)
      val (out2, in2) =
        if directed orelse src = dst then (out1, in1)
        else (delFromSet (out1, dst, e), delFromSet (in1, src, e))
    in
      {
        dir = #dir g,
        lim = #lim g,
        nextNode = #nextNode g,
        nextEdge = #nextEdge g,
        nodes = #nodes g,
        edges = IntMap.remove (#edges g, e),
        outAdj = out2,
        inAdj = in2
      }
    end

  fun removeNode (g : ('n, 'e) t, u : node_id) : ('n, 'e) t =
    let
      val () = ignore (nodeLabel (g, u))
      val incOut = getSet (#outAdj g, u)
      val incIn = getSet (#inAdj g, u)
      val incAll = IntSet.union (incOut, incIn)
      val g1 = IntSet.foldl (fn (e, acc) =>
        if hasEdge (acc, e) then removeEdge (acc, e) else acc) g incAll
    in
      {
        dir = #dir g1,
        lim = #lim g1,
        nextNode = #nextNode g1,
        nextEdge = #nextEdge g1,
        nodes = IntMap.remove (#nodes g1, u),
        edges = #edges g1,
        outAdj = IntMap.remove (#outAdj g1, u),
        inAdj = IntMap.remove (#inAdj g1, u)
      }
    end

  fun contractEdge (g : ('n, 'e) t, e : edge_id, merge : 'n * 'n -> 'n) : ('n, 'e) t =
    let
      val {src = u, dst = v, ...} = edgeInfo (g, e)
    in
      if u = v then removeEdge (g, e)
      else
        let
          val lu = nodeLabel (g, u)
          val lv = nodeLabel (g, v)
          val incV = IntSet.union (getSet (#outAdj g, v), getSet (#inAdj g, v))
          val incList = IntSet.toList incV
          (* Collect rewired edges before removing v. *)
          val rewired = List.foldr (fn (eid, acc) =>
            case IntMap.find (#edges g, eid) of
              NONE => acc
            | SOME info =>
                let
                  val s = #src info
                  val d = #dst info
                in
                  if (s = u andalso d = v) orelse (s = v andalso d = u) then acc
                  else
                    let
                      val s' = if s = v then u else s
                      val d' = if d = v then u else d
                    in
                      {src = s', dst = d', data = #data info, directed = #directed info} :: acc
                    end
                end) [] incList
          val g1 = removeNode (g, v)
          val g2 = updateNode (g1, u, fn _ => merge (lu, lv))
        in
          List.foldl (fn ({src, dst, data, directed}, acc) =>
            #1 (insertEdgeRaw (acc, src, dst, data, directed))) g2 rewired
        end
    end

  fun fromEdgesWithLimits (lim : GraphLimits.limits) (dir : direction)
      {nodes = ns, edges = es} : ('n, 'e) t =
    let
      val g0 = emptyWithLimits lim dir
      val g1 = List.foldl (fn (lbl, acc) => #1 (addNode (acc, lbl))) g0 ns
      val isDir = (dir <> Undirected)
    in
      List.foldl (fn ((u, v, d), acc) =>
        #1 (insertEdgeRaw (acc, u, v, d, isDir))) g1 es
    end

  fun fromEdges dir spec = fromEdgesWithLimits GraphLimits.defaultLimits dir spec

  fun fromMixedEdges {nodes = ns, edges = es} : ('n, 'e) t =
    let
      val g0 = empty Mixed
      val g1 = List.foldl (fn (lbl, acc) => #1 (addNode (acc, lbl))) g0 ns
    in
      List.foldl (fn ({src, dst, data, directed}, acc) =>
        #1 (insertEdgeRaw (acc, src, dst, data, directed))) g1 es
    end

  fun nodes (g : ('n, 'e) t) = IntMap.toList (#nodes g)
  fun nodeIds (g : ('n, 'e) t) = IntMap.keys (#nodes g)
  fun edges (g : ('n, 'e) t) = IntMap.toList (#edges g)
  fun edgeIds (g : ('n, 'e) t) = IntMap.keys (#edges g)

  fun outEdges (g : ('n, 'e) t, u : node_id) =
    let
      val () = ignore (nodeLabel (g, u))
      val s = getSet (#outAdj g, u)
    in
      IntSet.foldr (fn (e, acc) =>
        let
          val {src, dst, data, ...} = edgeInfo (g, e)
          val nbr = if src = u then dst else src
        in
          (e, nbr, data) :: acc
        end) [] s
    end

  fun inEdges (g : ('n, 'e) t, u : node_id) =
    let
      val () = ignore (nodeLabel (g, u))
      val s = getSet (#inAdj g, u)
    in
      IntSet.foldr (fn (e, acc) =>
        let
          val {src, dst, data, ...} = edgeInfo (g, e)
          val nbr = if dst = u then src else dst
        in
          (e, nbr, data) :: acc
        end) [] s
    end

  fun neighbors (g : ('n, 'e) t, u : node_id) =
    List.map #2 (outEdges (g, u))

  fun outDegree (g : ('n, 'e) t, u : node_id) =
    (ignore (nodeLabel (g, u)); IntSet.size (getSet (#outAdj g, u)))

  fun inDegree (g : ('n, 'e) t, u : node_id) =
    (ignore (nodeLabel (g, u)); IntSet.size (getSet (#inAdj g, u)))

  fun degree (g : ('n, 'e) t, u : node_id) =
    let val () = ignore (nodeLabel (g, u))
    in
      case #dir g of
        Undirected => IntSet.size (getSet (#outAdj g, u))
      | Directed => IntSet.size (getSet (#outAdj g, u)) + IntSet.size (getSet (#inAdj g, u))
      | Mixed =>
          let
            val outs = getSet (#outAdj g, u)
            val ins = getSet (#inAdj g, u)
            val dirInCount = IntSet.foldl (fn (e, c) =>
              if #directed (edgeInfo (g, e)) then c + 1 else c) 0 ins
          in
            IntSet.size outs + dirInCount
          end
    end

  fun mapNodes f (g : ('n, 'e) t) : ('n2, 'e) t =
    {
      dir = #dir g,
      lim = #lim g,
      nextNode = #nextNode g,
      nextEdge = #nextEdge g,
      nodes = IntMap.mapi f (#nodes g),
      edges = #edges g,
      outAdj = #outAdj g,
      inAdj = #inAdj g
    }

  fun mapEdges f (g : ('n, 'e) t) : ('n, 'e2) t =
    {
      dir = #dir g,
      lim = #lim g,
      nextNode = #nextNode g,
      nextEdge = #nextEdge g,
      nodes = #nodes g,
      edges = IntMap.mapi (fn (e, info) =>
        {src = #src info, dst = #dst info, data = f (e, #data info), directed = #directed info}) (#edges g),
      outAdj = #outAdj g,
      inAdj = #inAdj g
    }

  fun foldNodes f init (g : ('n, 'e) t) =
    IntMap.foldli f init (#nodes g)

  fun foldEdges f init (g : ('n, 'e) t) =
    IntMap.foldli f init (#edges g)

  fun filterNodes pred (g : ('n, 'e) t) : ('n, 'e) t =
    let
      val g0 = emptyWithLimits (#lim g) (#dir g)
      val g1 = foldNodes (fn (u, lbl, acc) =>
        if pred (u, lbl) then addNodeWithId (acc, u, lbl) else acc) g0 g
      val g2 = foldEdges (fn (_, {src, dst, data, directed}, acc) =>
        if hasNode (acc, src) andalso hasNode (acc, dst) then
          #1 (insertEdgeRaw (acc, src, dst, data, directed))
        else acc) g1 g
    in
      g2
    end

  fun filterEdges pred (g : ('n, 'e) t) : ('n, 'e) t =
    let
      val g0 = emptyWithLimits (#lim g) (#dir g)
      val g1 = foldNodes (fn (u, lbl, acc) => addNodeWithId (acc, u, lbl)) g0 g
      val g2 = foldEdges (fn (e, info, acc) =>
        if pred (e, info) then
          #1 (insertEdgeRaw (acc, #src info, #dst info, #data info, #directed info))
        else acc) g1 g
    in
      g2
    end

  fun reverse (g : ('n, 'e) t) : ('n, 'e) t =
    let
      val g0 = emptyWithLimits (#lim g) (#dir g)
      val g1 = foldNodes (fn (u, lbl, acc) => addNodeWithId (acc, u, lbl)) g0 g
    in
      foldEdges (fn (_, {src, dst, data, directed}, acc) =>
        let val (s, d) = if directed then (dst, src) else (src, dst)
        in #1 (insertEdgeRaw (acc, s, d, data, directed)) end) g1 g
    end

  fun toUndirected (g : ('n, 'e) t) : ('n, 'e) t =
    let
      val g0 = emptyWithLimits (#lim g) Undirected
      val g1 = foldNodes (fn (u, lbl, acc) => addNodeWithId (acc, u, lbl)) g0 g
    in
      foldEdges (fn (_, {src, dst, data, ...}, acc) =>
        #1 (insertEdgeRaw (acc, src, dst, data, false))) g1 g
    end

  fun subgraph (g : ('n, 'e) t, us : node_id list) : ('n, 'e) t =
    let
      val keep = List.foldl (fn (u, s) =>
        (ignore (nodeLabel (g, u)); IntSet.add (s, u))) IntSet.empty us
    in
      filterNodes (fn (u, _) => IntSet.member (keep, u)) g
    end

  fun complement (defaultData : 'e) (g : ('n, 'e) t) : ('n, 'e) t =
    let
      val n = nodeCount g
      val lim = #lim g
      val ns = nodes g
      val g0 = emptyWithLimits lim (#dir g)
      val g1 = List.foldl (fn ((u, lbl), acc) => addNodeWithId (acc, u, lbl)) g0 ns
      fun outNeighborsSet u =
        let
          val outs = getSet (#outAdj g, u)
        in
          IntSet.foldl (fn (e, s) =>
            let val {src, dst, directed, ...} = edgeInfo (g, e)
            in
              if directed then
                if src = u then IntSet.add (s, dst) else s
              else if src = u then IntSet.add (s, dst)
              else if dst = u then IntSet.add (s, src)
              else s
            end) IntSet.empty outs
        end
      val ids = Vector.fromList (List.map #1 ns)
      val len = Vector.length ids
      fun loopI (i, acc) =
        if i >= len then acc
        else
          let
            val u = Vector.sub (ids, i)
            val nbrs = outNeighborsSet u
            val startJ = case #dir g of Undirected => i + 1 | _ => 0
            fun loopJ (j, accJ) =
              if j >= len then accJ
              else
                let val v = Vector.sub (ids, j)
                in
                  if u = v orelse IntSet.member (nbrs, v) then loopJ (j + 1, accJ)
                  else
                    let
                      val isDir = (#dir g <> Undirected)
                      val (accJ', _) = insertEdgeRaw (accJ, u, v, defaultData, isDir)
                    in
                      loopJ (j + 1, accJ')
                    end
                end
          in
            loopI (i + 1, loopJ (startJ, acc))
          end
    in
      if n <= 1 then g1
      else loopI (0, g1)
    end

  fun lineGraph (g : ('n, 'e) t) : (edge_id * 'e, node_id) t =
    let
      val g0 = emptyWithLimits (#lim g) (#dir g)
      val g1 = foldEdges (fn (e, info, acc) =>
        addNodeWithId (acc, e, (e, #data info))) g0 g
      fun connectPairsDir (srcList, dstList, u, acc) =
        List.foldl (fn (e1, a1) =>
          List.foldl (fn (e2, a2) =>
            #1 (insertEdgeRaw (a2, e1, e2, u, true))) a1 dstList) acc srcList
      fun connectUndirVec (vec, u, acc) =
        let
          val len = Vector.length vec
          fun loopI (i, accI) =
            if i >= len then accI
            else
              let
                val e1 = Vector.sub (vec, i)
                fun loopJ (j, accJ) =
                  if j >= len then accJ
                  else
                    let
                      val e2 = Vector.sub (vec, j)
                      val (a', _) = insertEdgeRaw (accJ, e1, e2, u, false)
                    in
                      loopJ (j + 1, a')
                    end
              in
                loopI (i + 1, loopJ (i + 1, accI))
              end
        in
          loopI (0, acc)
        end
      fun connectNode (u, _, acc) =
        case #dir g of
          Directed =>
            let
              val inList = IntSet.toList (getSet (#inAdj g, u))
              val outList = IntSet.toList (getSet (#outAdj g, u))
            in
              if List.null inList orelse List.null outList then acc
              else connectPairsDir (inList, outList, u, acc)
            end
        | Undirected =>
            let
              val vec = Vector.fromList (IntSet.toList (getSet (#outAdj g, u)))
            in
              if Vector.length vec < 2 then acc
              else connectUndirVec (vec, u, acc)
            end
        | Mixed =>
            let
              val outSet = getSet (#outAdj g, u)
              val inSet = getSet (#inAdj g, u)
              val incList = IntSet.toList (IntSet.union (outSet, inSet))
              val (inDirRev, outDirRev, undirRev) =
                List.foldl (fn (e, (ins, outs, us)) =>
                  let val info = edgeInfo (g, e)
                  in
                    if #directed info then
                      (if #dst info = u then e :: ins else ins,
                       if #src info = u then e :: outs else outs,
                       us)
                    else
                      (ins, outs, e :: us)
                  end) ([], [], []) incList
              val inDir = List.rev inDirRev
              val outDir = List.rev outDirRev
              val undir = List.rev undirRev
              val acc1 = connectUndirVec (Vector.fromList undir, u, acc)
              val acc2 = connectPairsDir (inDir, outDir, u, acc1)
              val acc3 = connectPairsDir (inDir, undir, u, acc2)
            in
              connectPairsDir (undir, outDir, u, acc3)
            end
    in
      foldNodes connectNode g1 g
    end

  fun cartesianProduct (g1 : ('n1, 'e1) t, g2 : ('n2, 'e2) t) : ('n1 * 'n2, ('e1, 'e2) product_edge) t =
    let
      val n1 = nodeCount g1
      val n2 = nodeCount g2
      val m1 = edgeCount g1
      val m2 = edgeCount g2
      val lim = #lim g1
      val maxN = #maxNodes lim
      val maxE = #maxEdges lim
      val () =
        if n1 > 0 andalso n2 > maxN div n1 then
          GraphError.fail (GraphError.LimitExceeded, "cartesianProduct node count exceeds maxNodes")
        else GraphLimits.checkNodes (lim, n1 * n2)
      val () =
        if (m1 > 0 andalso n2 > maxE div m1)
           orelse (n1 > 0 andalso m2 > maxE div n1)
           orelse (m1 * n2 > maxE - n1 * m2)
        then
          GraphError.fail (GraphError.LimitExceeded, "cartesianProduct edge count exceeds maxEdges")
        else GraphLimits.checkEdges (lim, m1 * n2 + n1 * m2)
      val outDir =
        case (#dir g1, #dir g2) of
          (Directed, Directed) => Directed
        | (Undirected, Undirected) => Undirected
        | _ => Mixed
      val ns1 = nodes g1
      val ns2 = nodes g2
      val g0 = emptyWithLimits lim outDir
      val (gInit, mapPair) =
        List.foldl (fn ((u1, l1), (accG, accM)) =>
          let
            val (accG', innerMap) =
              List.foldl (fn ((u2, l2), (ag, im)) =>
                let val (ag', pid) = addNode (ag, (l1, l2))
                in (ag', IntMap.insert (im, u2, pid)) end) (accG, IntMap.empty) ns2
          in
            (accG', IntMap.insert (accM, u1, innerMap))
          end) (g0, IntMap.empty) ns1
      fun lookupPair (u1, u2) =
        IntMap.lookup (IntMap.lookup (mapPair, u1), u2)
      val gWithE1 =
        foldEdges (fn (_, {src, dst, data, directed}, acc) =>
          List.foldl (fn ((u2, _), a) =>
            #1 (insertEdgeRaw (a, lookupPair (src, u2), lookupPair (dst, u2), LeftEdge data, directed)))
            acc ns2) gInit g1
      val gWithE2 =
        foldEdges (fn (_, {src, dst, data, directed}, acc) =>
          List.foldl (fn ((u1, _), a) =>
            #1 (insertEdgeRaw (a, lookupPair (u1, src), lookupPair (u1, dst), RightEdge data, directed)))
            acc ns1) gWithE1 g2
    in
      gWithE2
    end

  fun toCsrWithMap (weightFn : 'e -> real) (g : ('n, 'e) t) =
    let
      val n = nodeCount g
      val denseArr = Array.array (n, 0)
      val (_, denseMap) =
        foldNodes (fn (u, _, (idx, mp)) =>
          (Array.update (denseArr, idx, u);
           (idx + 1, IntMap.insert (mp, u, idx)))) (0, IntMap.empty) g
      fun nodeToDense u =
        case IntMap.find (denseMap, u) of
          SOME idx => idx
        | NONE => GraphError.fail (GraphError.InvalidNode, "missing node " ^ Int.toString u)
      val csrEdges =
        foldEdges (fn (_, {src, dst, data, directed}, acc) =>
          {src = nodeToDense src,
           dst = nodeToDense dst,
           weight = weightFn data,
           directed = directed} :: acc) [] g
      val csr = GraphCsr.fromEdgesWithLimits (#lim g) {
        direction = #dir g,
        nodeCount = n,
        edges = List.rev csrEdges
      }
    in
      {csr = csr, nodeToDense = nodeToDense, denseToNode = Array.vector denseArr}
    end

  fun toCsr weightFn g = #csr (toCsrWithMap weightFn g)

  fun fromCsr (csr : GraphCsr.t) : (int, real) t =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      val dir = GraphCsr.direction csr
      val defLim = GraphLimits.defaultLimits
      val csrLim : GraphLimits.limits = {
        maxNodes = Int.max (#maxNodes defLim, n),
        maxEdges = Int.max (#maxEdges defLim, m),
        maxCrossings = #maxCrossings defLim,
        maxIsoStates = #maxIsoStates defLim,
        exactBudget = #exactBudget defLim
      }
      val g0 = emptyWithLimits csrLim dir
      fun addNodes (i, acc) =
        if i >= n then acc
        else addNodes (i + 1, #1 (addNode (acc, i)))
      val g1 = addNodes (0, g0)
      fun addEdges (e, acc) =
        if e >= m then acc
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (csr, e)
            val w = GraphCsr.edgeWeight (csr, e)
            val d = GraphCsr.edgeDirected (csr, e)
          in
            addEdges (e + 1, #1 (insertEdgeRaw (acc, u, v, w, d)))
          end
    in
      addEdges (0, g1)
    end
end
