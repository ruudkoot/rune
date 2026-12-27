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

  (* Order-preserving case-insensitive attribute map: O(log K) merge, O(1) snapshot. *)
  type attr_map = (int * A.attr) StringMap.map * int

  val emptyAttrMap : attr_map = (StringMap.empty, 0)

  fun mergeAttrMap ((m, nextSeq) : attr_map, delta : A.attr list) : attr_map =
    List.foldl
      (fn (a as {name, value = _}, (accM, seq)) =>
         let val k = asciiLower (A.idValue name)
         in
           case StringMap.find (accM, k) of
             SOME (pos, _) => (StringMap.insert (accM, k, (pos, a)), seq)
           | NONE => (StringMap.insert (accM, k, (seq, a)), seq + 1)
         end)
      (m, nextSeq)
      delta

  fun attrMapToList ((m, _) : attr_map) : A.attr list =
    if StringMap.isEmpty m then []
    else
      let
        val items = StringMap.values m
        val sorted = ListSort.sort (fn ((p1, _), (p2, _)) => Int.compare (p1, p2)) items
      in
        List.map #2 sorted
      end

  type scope = {
    clusterId : int,
    ownsCluster : bool,
    nodeDefaults : attr_map,
    edgeDefaults : attr_map,
    graphDefaults : attr_map
  }

  fun portToStr (pOpt : A.port option) : string option =
    case pOpt of
      NONE => NONE
    | SOME {id = NONE, compass = NONE} => NONE
    | SOME {id = SOME pid, compass = NONE} => SOME (A.idValue pid)
    | SOME {id = NONE, compass = SOME c} => SOME (A.compassToString c)
    | SOME {id = SOME pid, compass = SOME c} =>
        SOME (A.idValue pid ^ ":" ^ A.compassToString c)

  fun dedupPts (pts : (int * string option) list) : (int * string option) list =
    case pts of
      [] => []
    | [_] => pts
    | _ =>
        let
          val seen : string option list IntTable.table =
            IntTable.new (Int.min (64, List.length pts))
          fun memPort (_ : string option, []) = false
            | memPort (p, q :: qs) = (p = q) orelse memPort (p, qs)
          fun go ([], revAcc) = List.rev revAcc
            | go ((pt as (u, p)) :: rest, revAcc) =
                (case IntTable.find (seen, u) of
                   NONE =>
                     (IntTable.insert (seen, u, [p]);
                      go (rest, pt :: revAcc))
                 | SOME ps =>
                     if memPort (p, ps) then go (rest, revAcc)
                     else (IntTable.insert (seen, u, p :: ps);
                           go (rest, pt :: revAcc)))
        in
          go (pts, [])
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
      val nodeRawAttrsArr : attr_map DynArray.t = DynArray.new (16, emptyAttrMap)
      val nodeClusterArr : int DynArray.t = DynArray.new (16, 0)

      val clusterTable : int StringTable.table = StringTable.new 16
      val clusterParentsArr : int option DynArray.t = DynArray.new (8, NONE)
      val clusterNamesArr : string option DynArray.t = DynArray.new (8, NONE)
      val clusterRawAttrsArr : attr_map DynArray.t = DynArray.new (8, emptyAttrMap)

      (* Cluster 0 = root graph *)
      val () = DynArray.push (clusterParentsArr, NONE)
      val () = DynArray.push (clusterNamesArr, Option.map A.idValue (#id g))
      val () = DynArray.push (clusterRawAttrsArr, emptyAttrMap)

      type raw_edge = {src : int, dst : int, attrs : attr_map}
      val edgesArr : raw_edge DynArray.t = DynArray.new (16, {src = 0, dst = 0, attrs = emptyAttrMap})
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

      fun checkEdgeOp (opk : A.edge_op) : unit =
        case (#kind g, opk) of
          (A.DigraphKind, A.DirectedOp) => ()
        | (A.GraphKind, A.UndirectedOp) => ()
        | (A.DigraphKind, A.UndirectedOp) =>
            DotError.fail (DotError.GraphError, "'--' edge operator is not allowed in a digraph")
        | (A.GraphKind, A.DirectedOp) =>
            DotError.fail (DotError.GraphError, "'->' edge operator is not allowed in an undirected graph")

      fun isAncestorCluster (anc : int, c : int) : bool =
        if anc = c then false
        else if anc = 0 then c > 0
        else
          let
            fun go cur =
              case DynArray.sub (clusterParentsArr, cur) of
                NONE => false
              | SOME p => if p = anc then true else go p
          in
            go c
          end

      fun ensureNode (nid : A.node_id, sc : scope) : int =
        let
          val nm = A.idValue (#id nid)
        in
          case StringTable.find (nodeTable, nm) of
            SOME idx =>
              let
                val curC = DynArray.sub (nodeClusterArr, idx)
                val newC = #clusterId sc
              in
                if curC <> newC andalso isAncestorCluster (curC, newC) then
                  DynArray.update (nodeClusterArr, idx, newC)
                else ();
                idx
              end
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
          in DynArray.update (nodeRawAttrsArr, idx, mergeAttrMap (cur, extra)) end

      fun mkPortAttrs (tp : string option, hp : string option) : A.attr list =
        (case tp of SOME p => [A.attr ("tailport", A.Quoted p)] | NONE => [])
        @ (case hp of SOME p => [A.attr ("headport", A.Quoted p)] | NONE => [])

      fun addEdgeRec (u : int, v : int, tailPort : string option, headPort : string option,
                      baseDefaults : attr_map, stmtAttrs : A.attr list) =
        if #strict g then
          let val key = strictKey (u, v)
          in
            case StringTable.find (strictEdgeMap, key) of
              SOME eIdx =>
                let
                  val prev = DynArray.sub (edgesArr, eIdx)
                  val reversed =
                    (#kind g = A.GraphKind)
                    andalso u = #dst prev andalso v = #src prev andalso u <> v
                  val (tp, hp) = if reversed then (headPort, tailPort) else (tailPort, headPort)
                  val merged = mergeAttrMap (mergeAttrMap (#attrs prev, mkPortAttrs (tp, hp)), stmtAttrs)
                in
                  DynArray.update (edgesArr, eIdx, {
                    src = #src prev, dst = #dst prev, attrs = merged
                  })
                end
            | NONE =>
                let
                  val eIdx = DynArray.length edgesArr
                  val () = DotLimits.checkEdges (lim, eIdx + 1)
                  val fullAttrs =
                    mergeAttrMap (mergeAttrMap (baseDefaults, mkPortAttrs (tailPort, headPort)), stmtAttrs)
                in
                  StringTable.insert (strictEdgeMap, key, eIdx);
                  DynArray.push (edgesArr, {src = u, dst = v, attrs = fullAttrs})
                end
          end
        else
          let
            val eIdx = DynArray.length edgesArr
            val () = DotLimits.checkEdges (lim, eIdx + 1)
            val fullAttrs =
              mergeAttrMap (mergeAttrMap (baseDefaults, mkPortAttrs (tailPort, headPort)), stmtAttrs)
          in
            DynArray.push (edgesArr, {src = u, dst = v, attrs = fullAttrs})
          end

      (* Explicit continuation stack for stack-safe traversal of arbitrary subgraph depth. *)
      datatype cont =
          KSubgraphStmt of {
            rest : A.stmt list,
            sc : scope,
            depth : int,
            revNodes : (int * string option) list
          }
        | KEdgeHead of {
            stmtRest : A.stmt list,
            sc : scope,
            depth : int,
            revNodes : (int * string option) list,
            chain : (A.edge_op * A.edge_endpoint) list,
            flatAttrs : A.attr list
          }
        | KEdgeRhs of {
            stmtRest : A.stmt list,
            sc : scope,
            depth : int,
            prevPts : (int * string option) list,
            accPtsRev : (int * string option) list,
            chainTail : (A.edge_op * A.edge_endpoint) list,
            flatAttrs : A.attr list
          }

      fun enterSubgraph (id : A.id option, stmts : A.stmt list, parentSc : scope,
                         depth : int, allowCluster : bool, stack : cont list) : scope =
        let
          val () = DotLimits.checkSubgraphDepth (lim, depth)
          val (cid, owns) =
            case (allowCluster, id) of
              (true, SOME gid) =>
                let val cname = A.idValue gid
                in
                  case StringTable.find (clusterTable, cname) of
                    SOME existing => (existing, true)
                  | NONE =>
                      let val c = DynArray.length clusterParentsArr
                      in
                        StringTable.insert (clusterTable, cname, c);
                        DynArray.push (clusterParentsArr, SOME (#clusterId parentSc));
                        DynArray.push (clusterNamesArr, SOME cname);
                        DynArray.push (clusterRawAttrsArr, emptyAttrMap);
                        (c, true)
                      end
                end
            | _ => (#clusterId parentSc, false)
          val childSc = {
            clusterId = cid,
            ownsCluster = owns,
            nodeDefaults = #nodeDefaults parentSc,
            edgeDefaults = #edgeDefaults parentSc,
            graphDefaults = #graphDefaults parentSc
          }
        in
          stepStmts (stmts, childSc, depth, [], stack)
        end

      and stepChain (prevPts : (int * string option) list,
                     accPtsRev : (int * string option) list,
                     chain : (A.edge_op * A.edge_endpoint) list,
                     flatAttrs : A.attr list,
                     stmtRest : A.stmt list,
                     sc : scope,
                     depth : int,
                     stack : cont list) : scope =
        case chain of
          [] => stepStmts (stmtRest, sc, depth, accPtsRev, stack)
        | (opk, ep) :: tl =>
            let
              val () = checkEdgeOp opk
            in
              case ep of
                A.NodeEndpoint nid =>
                  let
                    val v = ensureNode (nid, sc)
                    val pt = (v, portToStr (#port nid))
                    val () =
                      List.app (fn (u, tp) =>
                        addEdgeRec (u, v, tp, #2 pt, #edgeDefaults sc, flatAttrs)) prevPts
                    val nextAcc = if List.null stack then accPtsRev else pt :: accPtsRev
                  in
                    stepChain ([pt], nextAcc, tl, flatAttrs, stmtRest, sc, depth, stack)
                  end
              | A.SubgraphEndpoint (A.Subgraph {id, stmts}) =>
                  enterSubgraph (id, stmts, sc, depth + 1, false,
                    KEdgeRhs {
                      stmtRest = stmtRest,
                      sc = sc,
                      depth = depth,
                      prevPts = prevPts,
                      accPtsRev = accPtsRev,
                      chainTail = tl,
                      flatAttrs = flatAttrs
                    } :: stack)
            end

      and stepStmts (stmts : A.stmt list, sc : scope, depth : int,
                     revNodes : (int * string option) list, stack : cont list) : scope =
        case stmts of
          [] =>
            (case stack of
               [] => sc
             | KSubgraphStmt {rest, sc = psc, depth = pd, revNodes = prev} :: up =>
                 let
                   val merged =
                     if List.null up then prev
                     else List.revAppend (dedupPts (List.rev revNodes), prev)
                 in
                   stepStmts (rest, psc, pd, merged, up)
                 end
             | KEdgeHead {stmtRest, sc = psc, depth = pd, revNodes = prev, chain, flatAttrs} :: up =>
                 let
                   val headPts = dedupPts (List.rev revNodes)
                   val acc0 = if List.null up then prev else List.revAppend (headPts, prev)
                 in
                   stepChain (headPts, acc0, chain, flatAttrs, stmtRest, psc, pd, up)
                 end
             | KEdgeRhs {stmtRest, sc = psc, depth = pd, prevPts, accPtsRev, chainTail, flatAttrs} :: up =>
                 let
                   val nextPts = dedupPts (List.rev revNodes)
                   val () =
                     List.app (fn (u, tp) =>
                       List.app (fn (v, hp) =>
                         addEdgeRec (u, v, tp, hp, #edgeDefaults psc, flatAttrs)) nextPts) prevPts
                   val acc' = if List.null up then accPtsRev else List.revAppend (nextPts, accPtsRev)
                 in
                   stepChain (nextPts, acc', chainTail, flatAttrs, stmtRest, psc, pd, up)
                 end)
        | st :: rest =>
            (case st of
               A.NodeStmt {node, attrs} =>
                 let
                   val u = ensureNode (node, sc)
                   val () = applyNodeAttrs (u, A.flattenAttrs attrs)
                   val nextRev =
                     if List.null stack then revNodes
                     else (u, portToStr (#port node)) :: revNodes
                 in
                   stepStmts (rest, sc, depth, nextRev, stack)
                 end
             | A.AttrStmt {target, attrs} =>
                 let
                   val flat = A.flattenAttrs attrs
                   val sc' =
                     case target of
                       A.NodeTarget => {
                         clusterId = #clusterId sc,
                         ownsCluster = #ownsCluster sc,
                         nodeDefaults = mergeAttrMap (#nodeDefaults sc, flat),
                         edgeDefaults = #edgeDefaults sc,
                         graphDefaults = #graphDefaults sc
                       }
                     | A.EdgeTarget => {
                         clusterId = #clusterId sc,
                         ownsCluster = #ownsCluster sc,
                         nodeDefaults = #nodeDefaults sc,
                         edgeDefaults = mergeAttrMap (#edgeDefaults sc, flat),
                         graphDefaults = #graphDefaults sc
                       }
                     | A.GraphTarget =>
                         let
                           val cid = #clusterId sc
                           val () =
                             if #ownsCluster sc then
                               let val prev = DynArray.sub (clusterRawAttrsArr, cid)
                               in DynArray.update (clusterRawAttrsArr, cid, mergeAttrMap (prev, flat)) end
                             else ()
                         in
                           {
                             clusterId = cid,
                             ownsCluster = #ownsCluster sc,
                             nodeDefaults = #nodeDefaults sc,
                             edgeDefaults = #edgeDefaults sc,
                             graphDefaults = mergeAttrMap (#graphDefaults sc, flat)
                           }
                         end
                 in
                   stepStmts (rest, sc', depth, revNodes, stack)
                 end
             | A.GraphAttr a =>
                 let
                   val cid = #clusterId sc
                   val () =
                     if #ownsCluster sc then
                       let val prev = DynArray.sub (clusterRawAttrsArr, cid)
                       in DynArray.update (clusterRawAttrsArr, cid, mergeAttrMap (prev, [a])) end
                     else ()
                   val sc' = {
                     clusterId = cid,
                     ownsCluster = #ownsCluster sc,
                     nodeDefaults = #nodeDefaults sc,
                     edgeDefaults = #edgeDefaults sc,
                     graphDefaults = mergeAttrMap (#graphDefaults sc, [a])
                   }
                 in
                   stepStmts (rest, sc', depth, revNodes, stack)
                 end
             | A.SubgraphStmt (A.Subgraph {id, stmts = sgStmts}) =>
                 enterSubgraph (id, sgStmts, sc, depth + 1, true,
                   KSubgraphStmt {rest = rest, sc = sc, depth = depth, revNodes = revNodes} :: stack)
             | A.EdgeStmt {head, rest = chain, attrs} =>
                 let
                   val chainLen = List.length chain
                   val () =
                     if chainLen = 0 then
                       DotError.fail (DotError.GraphError,
                         "edge statement requires at least one target endpoint")
                     else ()
                   val () = DotLimits.checkChainLen (lim, chainLen)
                   val flat = A.flattenAttrs attrs
                 in
                   case head of
                     A.NodeEndpoint nid =>
                       let
                         val u = ensureNode (nid, sc)
                         val pt = (u, portToStr (#port nid))
                         val acc0 = if List.null stack then revNodes else pt :: revNodes
                       in
                         stepChain ([pt], acc0, chain, flat, rest, sc, depth, stack)
                       end
                   | A.SubgraphEndpoint (A.Subgraph {id, stmts = sgStmts}) =>
                       enterSubgraph (id, sgStmts, sc, depth + 1, false,
                         KEdgeHead {
                           stmtRest = rest,
                           sc = sc,
                           depth = depth,
                           revNodes = revNodes,
                           chain = chain,
                           flatAttrs = flat
                         } :: stack)
                 end)

      val rootScope : scope = {
        clusterId = 0,
        ownsCluster = true,
        nodeDefaults = emptyAttrMap,
        edgeDefaults = emptyAttrMap,
        graphDefaults = emptyAttrMap
      }
      val finalRootSc = stepStmts (#stmts g, rootScope, 0, [], [])

      val nNodes = DynArray.length nodeNamesArr
      val nEdges = DynArray.length edgesArr
      val nClusters = DynArray.length clusterParentsArr

      val gLim : GraphLimits.limits = {
        maxNodes = Int.max (#maxNodes lim, #maxNodes GraphLimits.defaultLimits),
        maxEdges = Int.max (#maxEdges lim, #maxEdges GraphLimits.defaultLimits),
        maxCrossings = #maxCrossings GraphLimits.defaultLimits,
        maxIsoStates = #maxIsoStates GraphLimits.defaultLimits,
        exactBudget = #exactBudget GraphLimits.defaultLimits
      }
      val builder = GraphBuilder.newWithLimits gLim dir
      fun addNodesLoop i =
        if i >= nNodes then ()
        else
          let
            val na = DotAttr.parseNodeAttrs (attrMapToList (DynArray.sub (nodeRawAttrsArr, i)))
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
            val ea = DotAttr.parseEdgeAttrs (attrMapToList attrs)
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
          DotAttr.parseClusterAttrs (attrMapToList (DynArray.sub (clusterRawAttrsArr, c))))
      val graphAttrs = DotAttr.parseGraphAttrs (attrMapToList (#graphDefaults finalRootSc))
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

  datatype cframe =
      CRoot of {
        prefix : A.stmt list,
        doneRev : A.stmt list,
        pendingKids : GraphHierarchy.cluster_id list
      }
    | CSub of {
        cid : GraphHierarchy.cluster_id,
        prefix : A.stmt list,
        doneRev : A.stmt list,
        pendingKids : GraphHierarchy.cluster_id list
      }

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

      fun clusterPrefix (h, c, emitted : unit IntTable.table) : A.stmt list =
        let
          val cAttrs =
            case clusterAttrs of
              SOME f => List.map A.GraphAttr (f c)
            | NONE => []
          val direct =
            List.mapPartial (fn u =>
              if Graph.hasNode (g, u) andalso not (Option.isSome (IntTable.find (emitted, u))) then
                (IntTable.insert (emitted, u, ()); SOME (mkNodeStmt u))
              else NONE)
              (GraphHierarchy.directNodes (h, c))
        in
          cAttrs @ direct
        end

      fun buildHierarchyStmts (h : GraphHierarchy.t) : A.stmt list =
        let
          val emitted : unit IntTable.table = IntTable.new (Graph.nodeCount g + 1)
          val root = GraphHierarchy.root h
          fun finishSub (cid, stmts) =
            let
              val nmOpt =
                case clusterName of
                  SOME f => Option.map A.Ident (f cid)
                | NONE => SOME (A.Ident ("cluster_" ^ Int.toString cid))
            in
              A.SubgraphStmt (A.Subgraph {id = nmOpt, stmts = stmts})
            end
          fun loop (frames : cframe list) : A.stmt list =
            case frames of
              [] => []
            | CRoot {prefix, doneRev, pendingKids = []} :: _ =>
                prefix @ List.rev doneRev
            | CRoot {prefix, doneRev, pendingKids = ch :: more} :: up =>
                let
                  val chPrefix = clusterPrefix (h, ch, emitted)
                  val chKids = GraphHierarchy.children (h, ch)
                in
                  loop (CSub {cid = ch, prefix = chPrefix, doneRev = [], pendingKids = chKids}
                        :: CRoot {prefix = prefix, doneRev = doneRev, pendingKids = more}
                        :: up)
                end
            | CSub {cid, prefix, doneRev, pendingKids = []} :: up =>
                let
                  val stmt = finishSub (cid, prefix @ List.rev doneRev)
                in
                  case up of
                    CRoot {prefix = p, doneRev = d, pendingKids = k} :: rest =>
                      loop (CRoot {prefix = p, doneRev = stmt :: d, pendingKids = k} :: rest)
                  | CSub {cid = pc, prefix = p, doneRev = d, pendingKids = k} :: rest =>
                      loop (CSub {cid = pc, prefix = p, doneRev = stmt :: d, pendingKids = k} :: rest)
                  | [] => [stmt]
                end
            | CSub {cid, prefix, doneRev, pendingKids = ch :: more} :: up =>
                let
                  val chPrefix = clusterPrefix (h, ch, emitted)
                  val chKids = GraphHierarchy.children (h, ch)
                in
                  loop (CSub {cid = ch, prefix = chPrefix, doneRev = [], pendingKids = chKids}
                        :: CSub {cid = cid, prefix = prefix, doneRev = doneRev, pendingKids = more}
                        :: up)
                end
          val rootStmts =
            loop [CRoot {
              prefix = clusterPrefix (h, root, emitted),
              doneRev = [],
              pendingKids = GraphHierarchy.children (h, root)
            }]
          val extraNodes =
            List.mapPartial (fn (u, _) =>
              if Option.isSome (IntTable.find (emitted, u)) then NONE
              else SOME (mkNodeStmt u)) (Graph.nodes g)
        in
          rootStmts @ extraNodes
        end

      val nodeStmts =
        case hierarchy of
          NONE =>
            List.map (fn (u, _) => mkNodeStmt u) (Graph.nodes g)
        | SOME h =>
            if GraphHierarchy.clusterCount h = 0 then
              List.map (fn (u, _) => mkNodeStmt u) (Graph.nodes g)
            else if GraphHierarchy.clusterCount h = 1 andalso not (Option.isSome clusterAttrs) then
              List.map (fn (u, _) => mkNodeStmt u) (Graph.nodes g)
            else
              buildHierarchyStmts h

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
