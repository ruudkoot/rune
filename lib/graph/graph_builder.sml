(* High-throughput mutable graph builder backed by dense DynArrays,
   free-lists, and O(1) intrusive doubly-linked incidence chains.

   Implements: GRAPH_BUILDER *)
structure GraphBuilder :> GRAPH_BUILDER =
struct
  type node_id = int
  type edge_id = int

  type ('n, 'e) t = {
    dir : GraphCsr.direction,
    lim : GraphLimits.limits,
    liveNodes : int ref,
    liveEdges : int ref,
    nodeActive : bool DynArray.t,
    nodeData : 'n option DynArray.t,
    firstInc : int DynArray.t,
    freeNodes : int DynArray.t,
    edgeActive : bool DynArray.t,
    edgeSrc : int DynArray.t,
    edgeDst : int DynArray.t,
    edgeDir : bool DynArray.t,
    edgeData : 'e option DynArray.t,
    nextSrc : int DynArray.t,
    prevSrc : int DynArray.t,
    nextDst : int DynArray.t,
    prevDst : int DynArray.t,
    freeEdges : int DynArray.t
  }

  fun newWithLimits (lim : GraphLimits.limits) (dir : GraphCsr.direction) : ('n, 'e) t =
    let val () = GraphLimits.validate lim
    in
      {
        dir = dir,
        lim = lim,
        liveNodes = ref 0,
        liveEdges = ref 0,
        nodeActive = DynArray.new (16, false),
        nodeData = DynArray.new (16, NONE),
        firstInc = DynArray.new (16, ~1),
        freeNodes = DynArray.new (16, 0),
        edgeActive = DynArray.new (16, false),
        edgeSrc = DynArray.new (16, 0),
        edgeDst = DynArray.new (16, 0),
        edgeDir = DynArray.new (16, true),
        edgeData = DynArray.new (16, NONE),
        nextSrc = DynArray.new (16, ~1),
        prevSrc = DynArray.new (16, ~1),
        nextDst = DynArray.new (16, ~1),
        prevDst = DynArray.new (16, ~1),
        freeEdges = DynArray.new (16, 0)
      }
    end

  fun new dir = newWithLimits GraphLimits.defaultLimits dir

  fun direction (b : ('n, 'e) t) = #dir b
  fun limits (b : ('n, 'e) t) = #lim b
  fun nodeCount (b : ('n, 'e) t) = !(#liveNodes b)
  fun edgeCount (b : ('n, 'e) t) = !(#liveEdges b)

  fun hasNode (b : ('n, 'e) t, u : node_id) =
    u >= 0 andalso u < DynArray.length (#nodeActive b) andalso DynArray.sub (#nodeActive b, u)

  fun hasEdge (b : ('n, 'e) t, e : edge_id) =
    e >= 0 andalso e < DynArray.length (#edgeActive b) andalso DynArray.sub (#edgeActive b, e)

  fun requireNode (b : ('n, 'e) t, u : node_id) =
    if hasNode (b, u) then ()
    else GraphError.fail (GraphError.InvalidNode, "invalid or inactive node " ^ Int.toString u)

  fun requireEdge (b : ('n, 'e) t, e : edge_id) =
    if hasEdge (b, e) then ()
    else GraphError.fail (GraphError.InvalidEdge, "invalid or inactive edge " ^ Int.toString e)

  fun nodeLabel (b : ('n, 'e) t, u : node_id) =
    (requireNode (b, u);
     case DynArray.sub (#nodeData b, u) of
       SOME x => x
     | NONE => GraphError.fail (GraphError.InvalidNode, "missing node label"))

  fun edgeInfo (b : ('n, 'e) t, e : edge_id) =
    (requireEdge (b, e);
     case DynArray.sub (#edgeData b, e) of
       SOME d =>
         {src = DynArray.sub (#edgeSrc b, e),
          dst = DynArray.sub (#edgeDst b, e),
          data = d,
          directed = DynArray.sub (#edgeDir b, e)}
     | NONE => GraphError.fail (GraphError.InvalidEdge, "missing edge data"))

  fun getNextAt (b : ('n, 'e) t, w : node_id, e : edge_id) : int =
    if DynArray.sub (#edgeSrc b, e) = w then DynArray.sub (#nextSrc b, e)
    else DynArray.sub (#nextDst b, e)

  fun getPrevAt (b : ('n, 'e) t, w : node_id, e : edge_id) : int =
    if DynArray.sub (#edgeSrc b, e) = w then DynArray.sub (#prevSrc b, e)
    else DynArray.sub (#prevDst b, e)

  fun setNextAt (b : ('n, 'e) t, w : node_id, e : edge_id, nx : int) : unit =
    if DynArray.sub (#edgeSrc b, e) = w then DynArray.update (#nextSrc b, e, nx)
    else DynArray.update (#nextDst b, e, nx)

  fun setPrevAt (b : ('n, 'e) t, w : node_id, e : edge_id, pv : int) : unit =
    if DynArray.sub (#edgeSrc b, e) = w then DynArray.update (#prevSrc b, e, pv)
    else DynArray.update (#prevDst b, e, pv)

  fun linkEnd (b : ('n, 'e) t, w : node_id, e : edge_id, isSrc : bool) : unit =
    let
      val head = DynArray.sub (#firstInc b, w)
    in
      if isSrc then
        (DynArray.update (#prevSrc b, e, ~1);
         DynArray.update (#nextSrc b, e, head))
      else
        (DynArray.update (#prevDst b, e, ~1);
         DynArray.update (#nextDst b, e, head));
      if head >= 0 then setPrevAt (b, w, head, e) else ();
      DynArray.update (#firstInc b, w, e)
    end

  fun unlinkEnd (b : ('n, 'e) t, w : node_id, e : edge_id, isSrc : bool) : unit =
    let
      val pv = if isSrc then DynArray.sub (#prevSrc b, e) else DynArray.sub (#prevDst b, e)
      val nx = if isSrc then DynArray.sub (#nextSrc b, e) else DynArray.sub (#nextDst b, e)
    in
      if pv >= 0 then setNextAt (b, w, pv, nx)
      else DynArray.update (#firstInc b, w, nx);
      if nx >= 0 then setPrevAt (b, w, nx, pv) else ();
      if isSrc then
        (DynArray.update (#prevSrc b, e, ~1); DynArray.update (#nextSrc b, e, ~1))
      else
        (DynArray.update (#prevDst b, e, ~1); DynArray.update (#nextDst b, e, ~1))
    end

  fun addNode (b : ('n, 'e) t, lbl : 'n) : node_id =
    let
      val () = GraphLimits.checkNodes (#lim b, !(#liveNodes b) + 1)
    in
      case DynArray.pop (#freeNodes b) of
        SOME u =>
          (DynArray.update (#nodeActive b, u, true);
           DynArray.update (#nodeData b, u, SOME lbl);
           DynArray.update (#firstInc b, u, ~1);
           #liveNodes b := !(#liveNodes b) + 1;
           u)
      | NONE =>
          let val u = DynArray.length (#nodeActive b)
          in
            DynArray.push (#nodeActive b, true);
            DynArray.push (#nodeData b, SOME lbl);
            DynArray.push (#firstInc b, ~1);
            #liveNodes b := !(#liveNodes b) + 1;
            u
          end
    end

  fun addNodes (b : ('n, 'e) t, lbls : 'n list) : node_id list =
    let
      val count = List.length lbls
      val () = GraphLimits.checkNodes (#lim b, !(#liveNodes b) + count)
    in
      List.map (fn lbl => addNode (b, lbl)) lbls
    end

  fun insertEdgeRaw (b : ('n, 'e) t, src : node_id, dst : node_id, data : 'e, directed : bool) : edge_id =
    let
      val () = requireNode (b, src)
      val () = requireNode (b, dst)
      val () = GraphLimits.checkEdges (#lim b, !(#liveEdges b) + 1)
      val e =
        case DynArray.pop (#freeEdges b) of
          SOME slot =>
            (DynArray.update (#edgeActive b, slot, true);
             DynArray.update (#edgeSrc b, slot, src);
             DynArray.update (#edgeDst b, slot, dst);
             DynArray.update (#edgeDir b, slot, directed);
             DynArray.update (#edgeData b, slot, SOME data);
             DynArray.update (#nextSrc b, slot, ~1);
             DynArray.update (#prevSrc b, slot, ~1);
             DynArray.update (#nextDst b, slot, ~1);
             DynArray.update (#prevDst b, slot, ~1);
             slot)
        | NONE =>
            let val slot = DynArray.length (#edgeActive b)
            in
              DynArray.push (#edgeActive b, true);
              DynArray.push (#edgeSrc b, src);
              DynArray.push (#edgeDst b, dst);
              DynArray.push (#edgeDir b, directed);
              DynArray.push (#edgeData b, SOME data);
              DynArray.push (#nextSrc b, ~1);
              DynArray.push (#prevSrc b, ~1);
              DynArray.push (#nextDst b, ~1);
              DynArray.push (#prevDst b, ~1);
              slot
            end
    in
      linkEnd (b, src, e, true);
      if dst <> src then linkEnd (b, dst, e, false) else ();
      #liveEdges b := !(#liveEdges b) + 1;
      e
    end

  fun addEdge (b : ('n, 'e) t, {src, dst, data}) =
    let val directed = case #dir b of GraphCsr.Undirected => false | _ => true
    in insertEdgeRaw (b, src, dst, data, directed) end

  fun addDirectedEdge (b : ('n, 'e) t, {src, dst, data}) =
    case #dir b of
      GraphCsr.Undirected =>
        GraphError.fail (GraphError.InvalidArgument, "cannot add directed edge to Undirected builder")
    | _ => insertEdgeRaw (b, src, dst, data, true)

  fun addUndirectedEdge (b : ('n, 'e) t, {src, dst, data}) =
    case #dir b of
      GraphCsr.Directed =>
        GraphError.fail (GraphError.InvalidArgument, "cannot add undirected edge to Directed builder")
    | _ => insertEdgeRaw (b, src, dst, data, false)

  fun addEdges (b : ('n, 'e) t, specs) =
    let
      val count = List.length specs
      val () = GraphLimits.checkEdges (#lim b, !(#liveEdges b) + count)
      val () = List.app (fn {src, dst, ...} => (requireNode (b, src); requireNode (b, dst))) specs
    in
      List.map (fn sp => addEdge (b, sp)) specs
    end

  fun removeEdge (b : ('n, 'e) t, e : edge_id) : unit =
    let
      val () = requireEdge (b, e)
      val u = DynArray.sub (#edgeSrc b, e)
      val v = DynArray.sub (#edgeDst b, e)
    in
      unlinkEnd (b, u, e, true);
      if v <> u then unlinkEnd (b, v, e, false) else ();
      DynArray.update (#edgeActive b, e, false);
      DynArray.update (#edgeData b, e, NONE);
      DynArray.push (#freeEdges b, e);
      #liveEdges b := !(#liveEdges b) - 1
    end

  fun removeNode (b : ('n, 'e) t, u : node_id) : unit =
    let
      val () = requireNode (b, u)
      fun drain () =
        let val head = DynArray.sub (#firstInc b, u)
        in
          if head < 0 then ()
          else (removeEdge (b, head); drain ())
        end
    in
      drain ();
      DynArray.update (#nodeActive b, u, false);
      DynArray.update (#nodeData b, u, NONE);
      DynArray.push (#freeNodes b, u);
      #liveNodes b := !(#liveNodes b) - 1
    end

  fun contractEdge (b : ('n, 'e) t, e : edge_id, merge : 'n * 'n -> 'n) : unit =
    let
      val () = requireEdge (b, e)
      val u = DynArray.sub (#edgeSrc b, e)
      val v = DynArray.sub (#edgeDst b, e)
    in
      if u = v then removeEdge (b, e)
      else
        let
          val lu = nodeLabel (b, u)
          val lv = nodeLabel (b, v)
          val merged = merge (lu, lv)
          val () = removeEdge (b, e)
          fun rewire () =
            let val eid = DynArray.sub (#firstInc b, v)
            in
              if eid < 0 then ()
              else
                let
                  val s = DynArray.sub (#edgeSrc b, eid)
                  val d = DynArray.sub (#edgeDst b, eid)
                in
                  if (s = u andalso d = v) orelse (s = v andalso d = u) then
                    removeEdge (b, eid)
                  else if s = v andalso d = v then
                    (unlinkEnd (b, v, eid, true);
                     DynArray.update (#edgeSrc b, eid, u);
                     DynArray.update (#edgeDst b, eid, u);
                     linkEnd (b, u, eid, true))
                  else if s = v then
                    (unlinkEnd (b, v, eid, true);
                     DynArray.update (#edgeSrc b, eid, u);
                     linkEnd (b, u, eid, true))
                  else
                    (unlinkEnd (b, v, eid, false);
                     DynArray.update (#edgeDst b, eid, u);
                     linkEnd (b, u, eid, false));
                  rewire ()
                end
            end
        in
          rewire ();
          DynArray.update (#nodeData b, u, SOME merged);
          DynArray.update (#nodeActive b, v, false);
          DynArray.update (#nodeData b, v, NONE);
          DynArray.push (#freeNodes b, v);
          #liveNodes b := !(#liveNodes b) - 1
        end
    end

  fun clear (b : ('n, 'e) t) : unit =
    (DynArray.clear (#nodeActive b);
     DynArray.clear (#nodeData b);
     DynArray.clear (#firstInc b);
     DynArray.clear (#freeNodes b);
     DynArray.clear (#edgeActive b);
     DynArray.clear (#edgeSrc b);
     DynArray.clear (#edgeDst b);
     DynArray.clear (#edgeDir b);
     DynArray.clear (#edgeData b);
     DynArray.clear (#nextSrc b);
     DynArray.clear (#prevSrc b);
     DynArray.clear (#nextDst b);
     DynArray.clear (#prevDst b);
     DynArray.clear (#freeEdges b);
     #liveNodes b := 0;
     #liveEdges b := 0)

  fun compact (b : ('n, 'e) t) : unit =
    let
      val nSlots = DynArray.length (#nodeActive b)
      val mSlots = DynArray.length (#edgeActive b)
      val nodeRemap = Array.array (nSlots, ~1)
      val liveNodeData = DynArray.new (!(#liveNodes b), NONE)
      fun collectNodes (i, nextId) =
        if i >= nSlots then nextId
        else if DynArray.sub (#nodeActive b, i) then
          (Array.update (nodeRemap, i, nextId);
           DynArray.push (liveNodeData, DynArray.sub (#nodeData b, i));
           collectNodes (i + 1, nextId + 1))
        else collectNodes (i + 1, nextId)
      val n' = collectNodes (0, 0)
      val edgesTmp = DynArray.new (!(#liveEdges b), (0, 0, true, NONE : 'e option))
      fun collectEdges e =
        if e >= mSlots then ()
        else
          (if DynArray.sub (#edgeActive b, e) then
             let
               val u = Array.sub (nodeRemap, DynArray.sub (#edgeSrc b, e))
               val v = Array.sub (nodeRemap, DynArray.sub (#edgeDst b, e))
               val d = DynArray.sub (#edgeDir b, e)
               val x = DynArray.sub (#edgeData b, e)
             in
               DynArray.push (edgesTmp, (u, v, d, x))
             end
           else ();
           collectEdges (e + 1))
      val () = collectEdges 0
      val m' = DynArray.length edgesTmp
      val () = clear b
      fun restoreNodes i =
        if i >= n' then ()
        else
          (case DynArray.sub (liveNodeData, i) of
             SOME lbl => ignore (addNode (b, lbl))
           | NONE => ();
           restoreNodes (i + 1))
      val () = restoreNodes 0
      fun restoreEdges i =
        if i >= m' then ()
        else
          let val (u, v, d, optX) = DynArray.sub (edgesTmp, i)
          in
            case optX of
              SOME x => ignore (insertEdgeRaw (b, u, v, x, d))
            | NONE => ();
            restoreEdges (i + 1)
          end
    in
      restoreEdges 0
    end

  fun freeze (b : ('n, 'e) t) : ('n, 'e) Graph.t =
    let
      val nSlots = DynArray.length (#nodeActive b)
      val mSlots = DynArray.length (#edgeActive b)
      val g0 = Graph.emptyWithLimits (#lim b) (#dir b)
      fun addNodesLoop (u, acc) =
        if u >= nSlots then acc
        else if DynArray.sub (#nodeActive b, u) then
          case DynArray.sub (#nodeData b, u) of
            SOME lbl => addNodesLoop (u + 1, Graph.addNodeWithId (acc, u, lbl))
          | NONE => addNodesLoop (u + 1, acc)
        else addNodesLoop (u + 1, acc)
      val g1 = addNodesLoop (0, g0)
      fun addEdgesLoop (e, acc) =
        if e >= mSlots then acc
        else if DynArray.sub (#edgeActive b, e) then
          case DynArray.sub (#edgeData b, e) of
            SOME d =>
              let
                val s = DynArray.sub (#edgeSrc b, e)
                val dst = DynArray.sub (#edgeDst b, e)
                val isDir = DynArray.sub (#edgeDir b, e)
                val (acc', _) =
                  if isDir then Graph.addDirectedEdge (acc, {src = s, dst = dst, data = d})
                  else Graph.addUndirectedEdge (acc, {src = s, dst = dst, data = d})
              in
                addEdgesLoop (e + 1, acc')
              end
          | NONE => addEdgesLoop (e + 1, acc)
        else addEdgesLoop (e + 1, acc)
    in
      addEdgesLoop (0, g1)
    end

  fun freezeCsr (b : ('n, 'e) t, weightFn : 'e -> real) : GraphCsr.t =
    let
      val n = !(#liveNodes b)
      val m = !(#liveEdges b)
      val () = GraphLimits.checkNodes (#lim b, n)
      val () = GraphLimits.checkEdges (#lim b, m)
      val nSlots = DynArray.length (#nodeActive b)
      val mSlots = DynArray.length (#edgeActive b)
      val nodeRemap = Array.array (nSlots, ~1)
      fun mapNodes (u, nextId) =
        if u >= nSlots then ()
        else if DynArray.sub (#nodeActive b, u) then
          (Array.update (nodeRemap, u, nextId); mapNodes (u + 1, nextId + 1))
        else mapNodes (u + 1, nextId)
      val () = mapNodes (0, 0)
      val edgeSrcArr = Array.array (m, 0)
      val edgeDstArr = Array.array (m, 0)
      val edgeWArr = Array.array (m, 1.0)
      val dir = #dir b
      val edgeDirArrOpt = if dir = GraphCsr.Mixed then SOME (Array.array (m, true)) else NONE
      val counts = Array.array (n, 0)
      fun collectEdges (e, eid) =
        if e >= mSlots then ()
        else if DynArray.sub (#edgeActive b, e) then
          let
            val u = Array.sub (nodeRemap, DynArray.sub (#edgeSrc b, e))
            val v = Array.sub (nodeRemap, DynArray.sub (#edgeDst b, e))
            val isD = DynArray.sub (#edgeDir b, e)
            val w =
              case DynArray.sub (#edgeData b, e) of
                SOME d => weightFn d
              | NONE => 1.0
            val () =
              if Real.isFinite w then ()
              else GraphError.fail (GraphError.InvalidArgument, "freezeCsr: non-finite weight")
          in
            Array.update (edgeSrcArr, eid, u);
            Array.update (edgeDstArr, eid, v);
            Array.update (edgeWArr, eid, w);
            (case edgeDirArrOpt of
               SOME a => Array.update (a, eid, isD)
             | NONE => ());
            Array.update (counts, u, Array.sub (counts, u) + 1);
            if not isD andalso u <> v then
              Array.update (counts, v, Array.sub (counts, v) + 1)
            else ();
            collectEdges (e + 1, eid + 1)
          end
        else collectEdges (e + 1, eid)
      val () = collectEdges (0, 0)
      val ptrArr = Array.array (n + 1, 0)
      fun prefix (i, acc) =
        if i >= n then Array.update (ptrArr, n, acc)
        else
          let val c = Array.sub (counts, i)
          in Array.update (ptrArr, i, acc); prefix (i + 1, acc + c) end
      val () = prefix (0, 0)
      val totalAdj = Array.sub (ptrArr, n)
      val cursor = Array.tabulate (n, fn i => Array.sub (ptrArr, i))
      val dstArr = Array.array (totalAdj, 0)
      val outEdgeArr = Array.array (totalAdj, 0)
      fun fillAdj eid =
        if eid >= m then ()
        else
          let
            val u = Array.sub (edgeSrcArr, eid)
            val v = Array.sub (edgeDstArr, eid)
            val isD =
              case edgeDirArrOpt of
                SOME a => Array.sub (a, eid)
              | NONE => (dir = GraphCsr.Directed)
            val pu = Array.sub (cursor, u)
          in
            Array.update (cursor, u, pu + 1);
            Array.update (dstArr, pu, v);
            Array.update (outEdgeArr, pu, eid);
            if not isD andalso u <> v then
              let val pv = Array.sub (cursor, v)
              in
                Array.update (cursor, v, pv + 1);
                Array.update (dstArr, pv, u);
                Array.update (outEdgeArr, pv, eid)
              end
            else ();
            fillAdj (eid + 1)
          end
      val () = fillAdj 0
    in
      GraphCsr.fromCsr {
        direction = dir,
        nodeCount = n,
        outPtr = Array.vector ptrArr,
        outDst = Array.vector dstArr,
        outEdge = Array.vector outEdgeArr,
        edgeSrc = Array.vector edgeSrcArr,
        edgeDst = Array.vector edgeDstArr,
        edgeWeights = SOME (Array.vector edgeWArr),
        edgeDirected = Option.map Array.vector edgeDirArrOpt
      }
    end
end
