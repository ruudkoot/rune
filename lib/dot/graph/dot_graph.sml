(* Bidirectional conversion between `DotAst.graph` and `lib/graph`.

   Implements: DOT_GRAPH *)
structure DotGraph :> DOT_GRAPH =
struct
  structure A = DotAst

  fun asciiLower (s : string) : string =
    String.map Char.toLower s

  type conversion = {
    graph : (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t,
    hierarchy : GraphHierarchy.t,
    graphAttrs : DotAttr.graph_attrs,
    nodeNames : string vector,
    nameToNode : Graph.node_id StringMap.map,
    clusterNames : string option vector,
    clusterAttrs : DotAttr.cluster_attrs vector
  }

  type scope = {
    clusterId : int,
    nodeDefaults : DotAst.attr list,
    edgeDefaults : DotAst.attr list,
    graphDefaults : DotAst.attr list
  }

  fun portToStr (pOpt : A.port option) : string option =
    case pOpt of
      NONE => NONE
    | SOME {id = NONE, compass = NONE} => NONE
    | SOME {id = SOME pid, compass = NONE} => SOME (A.idValue pid)
    | SOME {id = NONE, compass = SOME c} => SOME (A.compassToString c)
    | SOME {id = SOME pid, compass = SOME c} =>
        SOME (A.idValue pid ^ ":" ^ A.compassToString c)

  fun mergeAttrLists (base : A.attr list, delta : A.attr list) : A.attr list =
    let
      fun upd (a as {name, value = _}, acc) =
        let
          val k = asciiLower (A.idValue name)
          fun go ([], revAcc) = List.rev (a :: revAcc)
            | go ((x as {name = xn, ...}) :: xs, revAcc) =
                if asciiLower (A.idValue xn) = k then List.revAppend (revAcc, a :: xs)
                else go (xs, x :: revAcc)
        in
          go (acc, [])
        end
    in
      List.foldl upd base delta
    end

  fun toGraphWithLimits (lim : DotLimits.limits) (g : A.graph) : conversion =
    let
      val () = DotLimits.validate lim
      val dir =
        case #kind g of
          A.DigraphKind => Graph.Directed
        | A.GraphKind => Graph.Undirected

      val nodeTable : int StringTable.table = StringTable.new 32
      val nodeNamesArr : string DynArray.t = DynArray.new (16, "")
      val nodeRawAttrsArr : A.attr list DynArray.t = DynArray.new (16, [])
      val nodeClusterArr : int DynArray.t = DynArray.new (16, 0)

      val clusterParentsArr : int option DynArray.t = DynArray.new (8, NONE)
      val clusterNamesArr : string option DynArray.t = DynArray.new (8, NONE)
      val clusterRawAttrsArr : A.attr list DynArray.t = DynArray.new (8, [])

      (* Cluster 0 = root graph *)
      val () = DynArray.push (clusterParentsArr, NONE)
      val () = DynArray.push (clusterNamesArr, Option.map A.idValue (#id g))
      val () = DynArray.push (clusterRawAttrsArr, [])

      type raw_edge = {src : int, dst : int, attrs : A.attr list}
      val edgesArr : raw_edge DynArray.t = DynArray.new (16, {src = 0, dst = 0, attrs = []})
      val strictEdgeMap : int StringTable.table = StringTable.new 32

      fun strictKey (u, v) =
        let
          val (a, b) =
            case #kind g of
              A.DigraphKind => (u, v)
            | A.GraphKind => if u <= v then (u, v) else (v, u)
        in
          Int.toString a ^ ":" ^ Int.toString b
        end

      fun ensureNode (nid : A.node_id, sc : scope) : int =
        let
          val nm = A.idValue (#id nid)
        in
          case StringTable.find (nodeTable, nm) of
            SOME idx => idx
          | NONE =>
              let
                val idx = DynArray.length nodeNamesArr
                val () = DotLimits.checkNodes (lim, idx + 1)
              in
                StringTable.insert (nodeTable, nm, idx);
                DynArray.push (nodeNamesArr, nm);
                DynArray.push (nodeRawAttrsArr, #nodeDefaults sc);
                DynArray.push (nodeClusterArr, #clusterId sc);
                idx
              end
        end

      fun applyNodeAttrs (idx : int, extra : A.attr list) =
        if List.null extra then ()
        else
          let val cur = DynArray.sub (nodeRawAttrsArr, idx)
          in DynArray.update (nodeRawAttrsArr, idx, mergeAttrLists (cur, extra)) end

      fun addEdgeRec (u : int, v : int, tailPort : string option, headPort : string option,
                      baseDefaults : A.attr list, stmtAttrs : A.attr list) =
        let
          val portAttrs =
            (case tailPort of SOME p => [A.attr ("tailport", A.Quoted p)] | NONE => [])
            @ (case headPort of SOME p => [A.attr ("headport", A.Quoted p)] | NONE => [])
          val fullAttrs = mergeAttrLists (mergeAttrLists (baseDefaults, stmtAttrs), portAttrs)
        in
          if #strict g then
            let val key = strictKey (u, v)
            in
              case StringTable.find (strictEdgeMap, key) of
                SOME eIdx =>
                  let val prev = DynArray.sub (edgesArr, eIdx)
                  in
                    DynArray.update (edgesArr, eIdx, {
                      src = #src prev, dst = #dst prev,
                      attrs = mergeAttrLists (#attrs prev, stmtAttrs @ portAttrs)
                    })
                  end
              | NONE =>
                  let
                    val eIdx = DynArray.length edgesArr
                    val () = DotLimits.checkEdges (lim, eIdx + 1)
                  in
                    StringTable.insert (strictEdgeMap, key, eIdx);
                    DynArray.push (edgesArr, {src = u, dst = v, attrs = fullAttrs})
                  end
            end
          else
            let
              val eIdx = DynArray.length edgesArr
              val () = DotLimits.checkEdges (lim, eIdx + 1)
            in
              DynArray.push (edgesArr, {src = u, dst = v, attrs = fullAttrs})
            end
        end

      (* Iterative work stack over statements/subgraphs *)
      datatype work =
          WStmts of A.stmt list * scope * int (* stmts, scope, depth *)
        | WEndpoint of {
            ep : A.edge_endpoint,
            sc : scope,
            depth : int,
            onDone : (int * string option) list -> unit
          }

      fun evalSubgraph (A.Subgraph {id, stmts}, parentSc : scope, depth : int, allowCluster : bool) : (int * string option) list =
        let
          val () = DotLimits.checkSubgraphDepth (lim, depth)
          val cid =
            case (allowCluster, id) of
              (true, SOME gid) =>
                let val c = DynArray.length clusterParentsArr
                in
                  DynArray.push (clusterParentsArr, SOME (#clusterId parentSc));
                  DynArray.push (clusterNamesArr, SOME (A.idValue gid));
                  DynArray.push (clusterRawAttrsArr, []);
                  c
                end
            | _ => #clusterId parentSc
          val childSc = {
            clusterId = cid,
            nodeDefaults = #nodeDefaults parentSc,
            edgeDefaults = #edgeDefaults parentSc,
            graphDefaults = #graphDefaults parentSc
          }
          val (_, collected) = walkStmts (stmts, childSc, depth, [])
        in
          collected
        end

      and evalEndpoint (ep : A.edge_endpoint, sc : scope, depth : int) : (int * string option) list =
        case ep of
          A.NodeEndpoint nid =>
            let val u = ensureNode (nid, sc)
            in [(u, portToStr (#port nid))] end
        | A.SubgraphEndpoint sg =>
            evalSubgraph (sg, sc, depth + 1, false)

      and walkStmts ([], sc : scope, _ : int, revNodes : (int * string option) list) =
            (sc, List.rev revNodes)
        | walkStmts (st :: rest, sc, depth, revNodes) =
            case st of
              A.NodeStmt {node, attrs} =>
                let
                  val u = ensureNode (node, sc)
                  val () = applyNodeAttrs (u, A.flattenAttrs attrs)
                in
                  walkStmts (rest, sc, depth, (u, portToStr (#port node)) :: revNodes)
                end
            | A.AttrStmt {target, attrs} =>
                let
                  val flat = A.flattenAttrs attrs
                  val sc' =
                    case target of
                      A.NodeTarget => {
                        clusterId = #clusterId sc,
                        nodeDefaults = mergeAttrLists (#nodeDefaults sc, flat),
                        edgeDefaults = #edgeDefaults sc,
                        graphDefaults = #graphDefaults sc
                      }
                    | A.EdgeTarget => {
                        clusterId = #clusterId sc,
                        nodeDefaults = #nodeDefaults sc,
                        edgeDefaults = mergeAttrLists (#edgeDefaults sc, flat),
                        graphDefaults = #graphDefaults sc
                      }
                    | A.GraphTarget =>
                        let
                          val cid = #clusterId sc
                          val prev = DynArray.sub (clusterRawAttrsArr, cid)
                          val () = DynArray.update (clusterRawAttrsArr, cid, mergeAttrLists (prev, flat))
                        in
                          {
                            clusterId = cid,
                            nodeDefaults = #nodeDefaults sc,
                            edgeDefaults = #edgeDefaults sc,
                            graphDefaults = mergeAttrLists (#graphDefaults sc, flat)
                          }
                        end
                in
                  walkStmts (rest, sc', depth, revNodes)
                end
            | A.GraphAttr a =>
                let
                  val cid = #clusterId sc
                  val prev = DynArray.sub (clusterRawAttrsArr, cid)
                  val () = DynArray.update (clusterRawAttrsArr, cid, mergeAttrLists (prev, [a]))
                  val sc' = {
                    clusterId = cid,
                    nodeDefaults = #nodeDefaults sc,
                    edgeDefaults = #edgeDefaults sc,
                    graphDefaults = mergeAttrLists (#graphDefaults sc, [a])
                  }
                in
                  walkStmts (rest, sc', depth, revNodes)
                end
            | A.SubgraphStmt sg =>
                let
                  val sgNodes = evalSubgraph (sg, sc, depth + 1, true)
                in
                  walkStmts (rest, sc, depth, List.revAppend (sgNodes, revNodes))
                end
            | A.EdgeStmt {head, rest = chain, attrs} =>
                let
                  val flat = A.flattenAttrs attrs
                  val headPts = evalEndpoint (head, sc, depth)
                  fun chainStep (prevPts, [], accPts) = accPts
                    | chainStep (prevPts, (_, ep) :: tl, accPts) =
                        let
                          val nextPts = evalEndpoint (ep, sc, depth)
                          val () =
                            List.app (fn (u, tp) =>
                              List.app (fn (v, hp) =>
                                addEdgeRec (u, v, tp, hp, #edgeDefaults sc, flat)) nextPts) prevPts
                        in
                          chainStep (nextPts, tl, nextPts @ accPts)
                        end
                  val allPts = chainStep (headPts, chain, headPts)
                in
                  walkStmts (rest, sc, depth, List.revAppend (allPts, revNodes))
                end

      val rootScope : scope = {
        clusterId = 0,
        nodeDefaults = [],
        edgeDefaults = [],
        graphDefaults = []
      }
      val (finalRootSc, _) = walkStmts (#stmts g, rootScope, 0, [])

      val nNodes = DynArray.length nodeNamesArr
      val nEdges = DynArray.length edgesArr
      val nClusters = DynArray.length clusterParentsArr

      val builder = GraphBuilder.new dir
      fun addNodesLoop i =
        if i >= nNodes then ()
        else
          let
            val na = DotAttr.parseNodeAttrs (DynArray.sub (nodeRawAttrsArr, i))
            val _ = GraphBuilder.addNode (builder, na)
          in
            addNodesLoop (i + 1)
          end
      val () = addNodesLoop 0

      fun addEdgesLoop i =
        if i >= nEdges then ()
        else
          let
            val {src, dst, attrs} = DynArray.sub (edgesArr, i)
            val ea = DotAttr.parseEdgeAttrs attrs
            val _ = GraphBuilder.addEdge (builder, {src = src, dst = dst, data = ea})
          in
            addEdgesLoop (i + 1)
          end
      val () = addEdgesLoop 0

      val graph = GraphBuilder.freeze builder
      val nodeNames = DynArray.toVector nodeNamesArr
      val nameToNode =
        let
          fun loop (i, m) =
            if i >= nNodes then m
            else loop (i + 1, StringMap.insert (m, Vector.sub (nodeNames, i), i))
        in
          loop (0, StringMap.empty)
        end

      val hierarchy =
        GraphHierarchy.fromParentArray {
          clusterCount = nClusters,
          clusterParents = DynArray.toVector clusterParentsArr,
          nodeClusters = DynArray.toVector nodeClusterArr
        }

      val clusterNames = DynArray.toVector clusterNamesArr
      val clusterAttrs =
        Vector.tabulate (nClusters, fn c =>
          DotAttr.parseClusterAttrs (DynArray.sub (clusterRawAttrsArr, c)))
      val graphAttrs = DotAttr.parseGraphAttrs (#graphDefaults finalRootSc)
    in
      {
        graph = graph,
        hierarchy = hierarchy,
        graphAttrs = graphAttrs,
        nodeNames = nodeNames,
        nameToNode = nameToNode,
        clusterNames = clusterNames,
        clusterAttrs = clusterAttrs
      }
    end

  fun toGraphWithMap g = toGraphWithLimits DotLimits.defaultLimits g

  fun toGraph g =
    let val r = toGraphWithMap g
    in (#graph r, #hierarchy r) end

  fun fromGraph {kind, strict, id, graphAttrs, nodeName, nodeAttrs, edgeAttrs,
                 hierarchy, clusterName, clusterAttrs} (g : ('n, 'e) Graph.t) : A.graph =
    let
      val gaStmts =
        case graphAttrs of
          NONE => []
        | SOME ga =>
            let val raw = DotAttr.graphAttrsToAst ga
            in if List.null raw then [] else [A.AttrStmt {target = A.GraphTarget, attrs = [raw]}] end

      val nodeNameMap : string IntTable.table = IntTable.new (Graph.nodeCount g + 1)
      val () =
        List.app (fn (u, lbl) =>
          IntTable.insert (nodeNameMap, u, nodeName (u, lbl))) (Graph.nodes g)

      fun mkNodeStmt u =
        let
          val lbl = Graph.nodeLabel (g, u)
          val nm = case IntTable.find (nodeNameMap, u) of SOME s => s | NONE => Int.toString u
          val attrs = nodeAttrs (u, lbl)
          val attrBlocks = if List.null attrs then [] else [attrs]
        in
          A.NodeStmt {node = A.simpleNode nm, attrs = attrBlocks}
        end

      val nodeStmts =
        case hierarchy of
          NONE =>
            List.map (fn (u, _) => mkNodeStmt u) (Graph.nodes g)
        | SOME h =>
            if GraphHierarchy.clusterCount h <= 1 then
              List.map (fn (u, _) => mkNodeStmt u) (Graph.nodes g)
            else
              let
                val root = GraphHierarchy.root h
                fun buildCluster c =
                  let
                    val cAttrs =
                      case clusterAttrs of
                        SOME f =>
                          let val xs = f c
                          in if List.null xs then [] else List.map A.GraphAttr xs end
                      | NONE => []
                    val direct =
                      List.mapPartial (fn u =>
                        if Graph.hasNode (g, u) then SOME (mkNodeStmt u) else NONE)
                        (GraphHierarchy.directNodes (h, c))
                    val kids =
                      List.map (fn ch => A.SubgraphStmt (buildClusterSubgraph ch))
                        (GraphHierarchy.children (h, c))
                  in
                    cAttrs @ direct @ kids
                  end
                and buildClusterSubgraph c =
                  let
                    val nmOpt =
                      case clusterName of
                        SOME f => Option.map A.Ident (f c)
                      | NONE => SOME (A.Ident ("cluster_" ^ Int.toString c))
                  in
                    A.Subgraph {id = nmOpt, stmts = buildCluster c}
                  end
              in
                buildCluster root
              end

      val edgeOp =
        case kind of
          A.DigraphKind => A.DirectedOp
        | A.GraphKind => A.UndirectedOp

      fun nameOf u =
        case IntTable.find (nodeNameMap, u) of
          SOME s => s
        | NONE => Int.toString u

      val edgeStmts =
        List.map (fn (eid, {src, dst, data, ...}) =>
          let
            val attrs = edgeAttrs (eid, data)
            val attrBlocks = if List.null attrs then [] else [attrs]
          in
            A.EdgeStmt {
              head = A.NodeEndpoint (A.simpleNode (nameOf src)),
              rest = [(edgeOp, A.NodeEndpoint (A.simpleNode (nameOf dst)))],
              attrs = attrBlocks
            }
          end) (Graph.edges g)
    in
      {
        strict = strict,
        kind = kind,
        id = id,
        stmts = gaStmts @ nodeStmts @ edgeStmts
      }
    end

  fun fromAttrGraph {kind, strict, id, graphAttrs} (g, h) =
    fromGraph {
      kind = kind,
      strict = strict,
      id = id,
      graphAttrs = SOME graphAttrs,
      nodeName = fn (u, _) => "n" ^ Int.toString u,
      nodeAttrs = fn (_, na) => DotAttr.nodeAttrsToAst na,
      edgeAttrs = fn (_, ea) => DotAttr.edgeAttrsToAst ea,
      hierarchy = SOME h,
      clusterName = NONE,
      clusterAttrs = NONE
    } g
end
