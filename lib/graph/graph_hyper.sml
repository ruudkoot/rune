(* Hypergraph representation with clique, star, and Levi bipartite expansions.

   Implements: GRAPH_HYPER *)
structure GraphHyper :> GRAPH_HYPER =
struct
  type node_id = int
  type hyperedge_id = int

  datatype direction =
      Undirected
    | Directed

  datatype ('n, 'e) star_node =
      HyperVertex of node_id * 'n
    | HyperDummy of hyperedge_id * 'e

  datatype levi_role =
      Incidence
    | SourceIncidence
    | TargetIncidence

  type 'e he_rec = {
    sources : node_id list,
    targets : node_id list,
    members : node_id list,
    data : 'e
  }

  type ('n, 'e) t = {
    dir : direction,
    nextNode : int,
    nextHe : int,
    nodes : 'n IntMap.map,
    hyperedges : ('e he_rec) IntMap.map,
    nodeInc : IntSet.set IntMap.map
  }

  fun empty (dir : direction) : ('n, 'e) t =
    {
      dir = dir,
      nextNode = 0,
      nextHe = 0,
      nodes = IntMap.empty,
      hyperedges = IntMap.empty,
      nodeInc = IntMap.empty
    }

  fun direction (h : ('n, 'e) t) = #dir h
  fun nodeCount (h : ('n, 'e) t) = IntMap.size (#nodes h)
  fun hyperedgeCount (h : ('n, 'e) t) = IntMap.size (#hyperedges h)

  fun nodeLabel (h : ('n, 'e) t, u : node_id) =
    case IntMap.find (#nodes h, u) of
      SOME x => x
    | NONE => GraphError.fail (GraphError.InvalidNode, "missing node " ^ Int.toString u)

  fun hyperedgeInfo (h : ('n, 'e) t, he : hyperedge_id) =
    case IntMap.find (#hyperedges h, he) of
      SOME r => {sources = #sources r, targets = #targets r, data = #data r}
    | NONE => GraphError.fail (GraphError.InvalidEdge, "missing hyperedge " ^ Int.toString he)

  fun addNode (h : ('n, 'e) t, lbl : 'n) : ('n, 'e) t * node_id =
    let
      val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, IntMap.size (#nodes h) + 1)
      val id = #nextNode h
    in
      ({
        dir = #dir h,
        nextNode = id + 1,
        nextHe = #nextHe h,
        nodes = IntMap.insert (#nodes h, id, lbl),
        hyperedges = #hyperedges h,
        nodeInc = IntMap.insert (#nodeInc h, id, IntSet.empty)
      }, id)
    end

  fun dedupCheck (h : ('n, 'e) t, xs : node_id list) : node_id list =
    let
      fun loop ([], seen, acc) = List.rev acc
        | loop (u :: rest, seen, acc) =
            let
              val () =
                if IntMap.member (#nodes h, u) then ()
                else GraphError.fail (GraphError.InvalidNode, "missing node " ^ Int.toString u)
            in
              if IntSet.member (seen, u) then loop (rest, seen, acc)
              else loop (rest, IntSet.add (seen, u), u :: acc)
            end
    in
      loop (xs, IntSet.empty, [])
    end

  fun addHyperedge (h : ('n, 'e) t, {sources, targets, data}) : ('n, 'e) t * hyperedge_id =
    let
      val () = GraphLimits.checkEdges (GraphLimits.defaultLimits, IntMap.size (#hyperedges h) + 1)
      val srcs = dedupCheck (h, sources)
      val dsts = dedupCheck (h, targets)
      val members = dedupCheck (h, srcs @ dsts)
      val he = #nextHe h
      val recHe = {sources = srcs, targets = dsts, members = members, data = data}
      val inc' =
        List.foldl (fn (u, m) =>
          let val s = case IntMap.find (m, u) of SOME x => x | NONE => IntSet.empty
          in IntMap.insert (m, u, IntSet.add (s, he)) end) (#nodeInc h) members
    in
      ({
        dir = #dir h,
        nextNode = #nextNode h,
        nextHe = he + 1,
        nodes = #nodes h,
        hyperedges = IntMap.insert (#hyperedges h, he, recHe),
        nodeInc = inc'
      }, he)
    end

  fun fromHyperedges (dir : direction) {nodes = ns, hyperedges = hes} : ('n, 'e) t =
    let
      val h0 = empty dir
      val h1 = List.foldl (fn (lbl, acc) => #1 (addNode (acc, lbl))) h0 ns
    in
      List.foldl (fn (sp, acc) => #1 (addHyperedge (acc, sp))) h1 hes
    end

  fun incidentHyperedges (h : ('n, 'e) t, u : node_id) : hyperedge_id list =
    let val () = ignore (nodeLabel (h, u))
    in
      case IntMap.find (#nodeInc h, u) of
        NONE => []
      | SOME s => IntSet.toList s
    end

  fun hyperedgeNodes (h : ('n, 'e) t, he : hyperedge_id) : node_id list =
    case IntMap.find (#hyperedges h, he) of
      SOME r => #members r
    | NONE => GraphError.fail (GraphError.InvalidEdge, "missing hyperedge " ^ Int.toString he)

  fun toCliqueGraph (h : ('n, 'e) t) : ('n, hyperedge_id * 'e) Graph.t =
    let
      val gDir = case #dir h of Undirected => Graph.Undirected | Directed => Graph.Directed
      val g0 = Graph.empty gDir
      val (g1, idMap) =
        IntMap.foldli (fn (u, lbl, (gAcc, mp)) =>
          let val (gAcc', gid) = Graph.addNode (gAcc, lbl)
          in (gAcc', IntMap.insert (mp, u, gid)) end) (g0, IntMap.empty) (#nodes h)
      fun mapU u = IntMap.lookup (idMap, u)
      fun addUndirPairs (_, _, [], gAcc) = gAcc
        | addUndirPairs (he, d, u :: rest, gAcc) =
            let
              val gu = mapU u
              val gAcc' = List.foldl (fn (v, ag) =>
                #1 (Graph.addEdge (ag, {src = gu, dst = mapU v, data = (he, d)}))) gAcc rest
            in
              addUndirPairs (he, d, rest, gAcc')
            end
    in
      IntMap.foldli (fn (he, {sources, targets, members, data}, gAcc) =>
        case #dir h of
          Undirected => addUndirPairs (he, data, members, gAcc)
        | Directed =>
            List.foldl (fn (s, ag1) =>
              List.foldl (fn (t, ag2) =>
                if s = t then ag2
                else #1 (Graph.addEdge (ag2, {src = mapU s, dst = mapU t, data = (he, data)})))
                ag1 targets) gAcc sources) g1 (#hyperedges h)
    end

  fun buildBipartite (h : ('n, 'e) t, undirLbl : 'e -> levi_role, srcLbl : 'e -> levi_role, dstLbl : 'e -> levi_role) =
    let
      val gDir = case #dir h of Undirected => Graph.Undirected | Directed => Graph.Directed
      val g0 = Graph.empty gDir
      val (g1, vMap) =
        IntMap.foldli (fn (u, lbl, (ag, mp)) =>
          let val (ag', gid) = Graph.addNode (ag, HyperVertex (u, lbl))
          in (ag', IntMap.insert (mp, u, gid)) end) (g0, IntMap.empty) (#nodes h)
      val (g2, hMap) =
        IntMap.foldli (fn (he, {data, ...}, (ag, mp)) =>
          let val (ag', gid) = Graph.addNode (ag, HyperDummy (he, data))
          in (ag', IntMap.insert (mp, he, gid)) end) (g1, IntMap.empty) (#hyperedges h)
      fun mapV u = IntMap.lookup (vMap, u)
      fun mapH he = IntMap.lookup (hMap, he)
    in
      IntMap.foldli (fn (he, {sources, targets, members, data}, ag) =>
        let val hid = mapH he
        in
          case #dir h of
            Undirected =>
              List.foldl (fn (u, a) =>
                #1 (Graph.addEdge (a, {src = mapV u, dst = hid, data = undirLbl data}))) ag members
          | Directed =>
              let
                val ag1 = List.foldl (fn (s, a) =>
                  #1 (Graph.addEdge (a, {src = mapV s, dst = hid, data = srcLbl data}))) ag sources
              in
                List.foldl (fn (t, a) =>
                  #1 (Graph.addEdge (a, {src = hid, dst = mapV t, data = dstLbl data}))) ag1 targets
              end
        end) g2 (#hyperedges h)
    end

  fun toLeviBipartite (h : ('n, 'e) t) : (('n, 'e) star_node, levi_role) Graph.t =
    buildBipartite (h, fn _ => Incidence, fn _ => SourceIncidence, fn _ => TargetIncidence)

  fun toStarGraph (h : ('n, 'e) t) : (('n, 'e) star_node, unit) Graph.t =
    let
      val levi = toLeviBipartite h
    in
      Graph.mapEdges (fn _ => ()) levi
    end
end
