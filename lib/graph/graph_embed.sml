(* Combinatorial planar half-edge (DCEL) embedding with iterative traversal.

   Implements: GRAPH_EMBED *)
structure GraphEmbed :> GRAPH_EMBED =
struct
  type node_id = int
  type dart_id = int
  type face_id = int

  type t = {
    n : int,
    dCount : int,
    fCount : int,
    outer : face_id,
    originArr : node_id vector,
    twinArr : dart_id vector,
    nextArr : dart_id vector,
    prevArr : dart_id vector,
    faceArr : face_id vector,
    faceRep : dart_id vector,
    vertexRep : dart_id vector
  }

  fun checkDart (emb : t, d : dart_id) =
    if d < 0 orelse d >= #dCount emb then
      GraphError.fail (GraphError.InvalidEdge, "dart " ^ Int.toString d ^ " out of range")
    else ()

  fun checkNode (emb : t, u : node_id) =
    if u < 0 orelse u >= #n emb then
      GraphError.fail (GraphError.InvalidNode, "node " ^ Int.toString u ^ " out of range")
    else ()

  fun checkFace (emb : t, f : face_id) =
    if f < 0 orelse f >= #fCount emb then
      GraphError.fail (GraphError.InvalidArgument, "face " ^ Int.toString f ^ " out of range")
    else ()

  fun buildFromVectors (n : int,
                        originVec : node_id vector,
                        twinVec : dart_id vector,
                        nextVec : dart_id vector,
                        outerOpt : face_id option,
                        outerDartOpt : dart_id option) : t =
    let
      val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, n)
      val dCount = Vector.length originVec
      val () =
        if dCount mod 2 <> 0 then
          GraphError.fail (GraphError.NotPlanar, "odd dart count in DCEL")
        else ()
      val () = GraphLimits.checkEdges (GraphLimits.defaultLimits, dCount div 2)
      val prevArr = Array.array (dCount, ~1)
      val vRepArr = Array.array (n, ~1)
      val vDegArr = Array.array (n, 0)
      fun checkLoop d =
        if d >= dCount then ()
        else
          let
            val u = Vector.sub (originVec, d)
            val tw = Vector.sub (twinVec, d)
            val nx = Vector.sub (nextVec, d)
          in
            if u < 0 orelse u >= n then
              GraphError.fail (GraphError.InvalidNode, "dart origin out of range")
            else if tw < 0 orelse tw >= dCount orelse tw = d orelse Vector.sub (twinVec, tw) <> d then
              GraphError.fail (GraphError.NotPlanar, "invalid twin involution at dart " ^ Int.toString d)
            else if nx < 0 orelse nx >= dCount then
              GraphError.fail (GraphError.NotPlanar, "invalid next pointer at dart " ^ Int.toString d)
            else if Vector.sub (originVec, nx) <> Vector.sub (originVec, tw) then
              GraphError.fail (GraphError.NotPlanar, "dart next origin mismatch at dart " ^ Int.toString d)
            else if Array.sub (prevArr, nx) >= 0 then
              GraphError.fail (GraphError.NotPlanar, "next is not a bijection at dart " ^ Int.toString nx)
            else
              (Array.update (prevArr, nx, d);
               if Array.sub (vRepArr, u) < 0 then Array.update (vRepArr, u, d) else ();
               Array.update (vDegArr, u, Array.sub (vDegArr, u) + 1);
               checkLoop (d + 1))
          end
      val () = checkLoop 0
      (* Verify each non-isolated vertex has a single cyclic rotation orbit under twin o prev. *)
      fun checkVertexOrbits u =
        if u >= n then ()
        else
          let val start = Array.sub (vRepArr, u)
          in
            if start < 0 then checkVertexOrbits (u + 1)
            else
              let
                val deg = Array.sub (vDegArr, u)
                fun walkOrbit (cur, steps) =
                  let
                    val nxt = Vector.sub (twinVec, Array.sub (prevArr, cur))
                    val steps' = steps + 1
                  in
                    if nxt = start then steps'
                    else if steps' >= deg then
                      GraphError.fail (GraphError.NotPlanar,
                        "corrupted vertex rotation orbit at node " ^ Int.toString u)
                    else walkOrbit (nxt, steps')
                  end
                val orbitLen = walkOrbit (start, 0)
              in
                if orbitLen <> deg then
                  GraphError.fail (GraphError.NotPlanar,
                    "disconnected vertex rotation cycle at node " ^ Int.toString u)
                else checkVertexOrbits (u + 1)
              end
          end
      val () = checkVertexOrbits 0
      val faceArr = Array.array (dCount, ~1)
      val faceRepDyn = DynArray.new (16, 0)
      fun traceFaces (d, fid) =
        if d >= dCount then fid
        else if Array.sub (faceArr, d) >= 0 then traceFaces (d + 1, fid)
        else
          let
            fun walk (cur, steps) =
              if steps > dCount then
                GraphError.fail (GraphError.NotPlanar, "corrupted next cycle in DCEL")
              else if Array.sub (faceArr, cur) >= 0 then
                (if cur = d then ()
                 else GraphError.fail (GraphError.NotPlanar, "non-simple face cycle in DCEL"))
              else
                (Array.update (faceArr, cur, fid);
                 walk (Vector.sub (nextVec, cur), steps + 1))
          in
            walk (d, 0);
            DynArray.push (faceRepDyn, d);
            traceFaces (d + 1, fid + 1)
          end
      val fCount = traceFaces (0, 0)
      val outer =
        case outerDartOpt of
          SOME d =>
            if d < 0 orelse d >= dCount then
              GraphError.fail (GraphError.InvalidEdge, "outerFaceDart out of range")
            else Array.sub (faceArr, d)
        | NONE =>
            (case outerOpt of
               SOME f =>
                 if f < 0 orelse f >= fCount then
                   GraphError.fail (GraphError.InvalidArgument, "outerFace out of range")
                 else f
             | NONE => 0)
    in
      {
        n = n,
        dCount = dCount,
        fCount = fCount,
        outer = outer,
        originArr = originVec,
        twinArr = twinVec,
        nextArr = nextVec,
        prevArr = Array.vector prevArr,
        faceArr = Array.vector faceArr,
        faceRep = DynArray.toVector faceRepDyn,
        vertexRep = Array.vector vRepArr
      }
    end

  fun fromDarts {nodeCount = n, darts = ds, outerFace = outerOpt} : t =
    let
      val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, n)
      val dCount = List.length ds
      val () =
        if dCount mod 2 <> 0 then
          GraphError.fail (GraphError.NotPlanar, "odd dart count in DCEL")
        else ()
      val () = GraphLimits.checkEdges (GraphLimits.defaultLimits, dCount div 2)
      val originArr = Array.array (dCount, 0)
      val twinArr = Array.array (dCount, 0)
      val nextArr = Array.array (dCount, 0)
      fun load (i, []) = ()
        | load (i, {origin, twin, next} :: rest) =
            (Array.update (originArr, i, origin);
             Array.update (twinArr, i, twin);
             Array.update (nextArr, i, next);
             load (i + 1, rest))
      val () = load (0, ds)
    in
      buildFromVectors (n,
        Array.vector originArr,
        Array.vector twinArr,
        Array.vector nextArr,
        outerOpt,
        NONE)
    end

  fun fromRotationSystem {nodeCount = n, edgeEndpoints, dartOrder, outerFaceDart} : t =
    let
      val () = GraphLimits.checkNodes (GraphLimits.defaultLimits, n)
      val eCount = Vector.length edgeEndpoints
      val () = GraphLimits.checkEdges (GraphLimits.defaultLimits, eCount)
      val () =
        if Vector.length dartOrder <> n then
          GraphError.fail (GraphError.InvalidArgument, "dartOrder length must equal nodeCount")
        else ()
      val dCount = 2 * eCount
      val originArr = Array.array (dCount, 0)
      val twinArr = Array.array (dCount, 0)
      val nextArr = Array.array (dCount, ~1)
      fun initEdges e =
        if e >= eCount then ()
        else
          let
            val (u, v) = Vector.sub (edgeEndpoints, e)
            val d0 = 2 * e
            val d1 = 2 * e + 1
          in
            if u < 0 orelse u >= n orelse v < 0 orelse v >= n then
              GraphError.fail (GraphError.InvalidNode, "edge endpoint out of range")
            else ();
            Array.update (originArr, d0, u);
            Array.update (originArr, d1, v);
            Array.update (twinArr, d0, d1);
            Array.update (twinArr, d1, d0);
            initEdges (e + 1)
          end
      val () = initEdges 0
      val seenDart = Array.array (dCount, false)
      fun processVertex u =
        if u >= n then ()
        else
          let
            val ds = Vector.sub (dartOrder, u)
            val vec = Vector.fromList ds
            val k = Vector.length vec
            fun linkIdx i =
              if i >= k then ()
              else
                let
                  val d = Vector.sub (vec, i)
                  val prevOut = Vector.sub (vec, if i = 0 then k - 1 else i - 1)
                in
                  if d < 0 orelse d >= dCount then
                    GraphError.fail (GraphError.InvalidEdge, "dart id out of range in dartOrder")
                  else if Array.sub (originArr, d) <> u then
                    GraphError.fail (GraphError.InvalidArgument, "dart origin does not match vertex")
                  else if Array.sub (seenDart, d) then
                    GraphError.fail (GraphError.InvalidArgument, "duplicate dart in dartOrder")
                  else
                    (Array.update (seenDart, d, true);
                     Array.update (nextArr, Array.sub (twinArr, d), prevOut);
                     linkIdx (i + 1))
                end
          in
            linkIdx 0;
            processVertex (u + 1)
          end
      val () = processVertex 0
      fun checkAllSeen d =
        if d >= dCount then ()
        else if not (Array.sub (seenDart, d)) then
          GraphError.fail (GraphError.InvalidArgument, "missing dart " ^ Int.toString d ^ " in dartOrder")
        else checkAllSeen (d + 1)
      val () = checkAllSeen 0
    in
      buildFromVectors (n,
        Array.vector originArr,
        Array.vector twinArr,
        Array.vector nextArr,
        NONE,
        outerFaceDart)
    end

  fun nodeCount (emb : t) = #n emb
  fun dartCount (emb : t) = #dCount emb
  fun edgeCount (emb : t) = #dCount emb div 2
  fun faceCount (emb : t) = #fCount emb

  fun twin (emb : t, d : dart_id) = (checkDart (emb, d); Vector.sub (#twinArr emb, d))
  fun next (emb : t, d : dart_id) = (checkDart (emb, d); Vector.sub (#nextArr emb, d))
  fun prev (emb : t, d : dart_id) = (checkDart (emb, d); Vector.sub (#prevArr emb, d))
  fun origin (emb : t, d : dart_id) = (checkDart (emb, d); Vector.sub (#originArr emb, d))
  fun target (emb : t, d : dart_id) = origin (emb, twin (emb, d))
  fun face (emb : t, d : dart_id) = (checkDart (emb, d); Vector.sub (#faceArr emb, d))

  fun outerFace (emb : t) =
    if #fCount emb = 0 then
      GraphError.fail (GraphError.InvalidArgument, "embedding has no faces")
    else #outer emb

  fun withOuterFace (emb : t, f : face_id) : t =
    (checkFace (emb, f);
     {
       n = #n emb,
       dCount = #dCount emb,
       fCount = #fCount emb,
       outer = f,
       originArr = #originArr emb,
       twinArr = #twinArr emb,
       nextArr = #nextArr emb,
       prevArr = #prevArr emb,
       faceArr = #faceArr emb,
       faceRep = #faceRep emb,
       vertexRep = #vertexRep emb
     })

  fun faces (emb : t) = List.tabulate (#fCount emb, fn i => i)

  fun faceBoundary (emb : t, f : face_id) : dart_id list =
    let
      val () = checkFace (emb, f)
      val start = Vector.sub (#faceRep emb, f)
      val nextArr = #nextArr emb
      fun walk (cur, acc) =
        let val nx = Vector.sub (nextArr, cur)
        in
          if nx = start then List.rev (cur :: acc)
          else walk (nx, cur :: acc)
        end
    in
      walk (start, [])
    end

  fun faceVertices (emb : t, f : face_id) : node_id list =
    List.map (fn d => Vector.sub (#originArr emb, d)) (faceBoundary (emb, f))

  fun vertexDarts (emb : t, u : node_id) : dart_id list =
    let
      val () = checkNode (emb, u)
      val start = Vector.sub (#vertexRep emb, u)
    in
      if start < 0 then []
      else
        let
          val twinArr = #twinArr emb
          (* Since next(twin(d)) = prev_CCW(d), iterating twin(prev(d)) walks CCW. *)
          val prevArr = #prevArr emb
          fun walk (cur, acc) =
            let val nxt = Vector.sub (twinArr, Vector.sub (prevArr, cur))
            in
              if nxt = start then List.rev (cur :: acc)
              else walk (nxt, cur :: acc)
            end
        in
          walk (start, [])
        end
    end

  fun verifyEuler (emb : t) : bool =
    let
      val n = #n emb
      val dCount = #dCount emb
      val fCount = #fCount emb
    in
      if dCount = 0 then fCount = 0
      else
        let
          val originArr = #originArr emb
          val twinArr = #twinArr emb
          val nextArr = #nextArr emb
          val prevArr = #prevArr emb
          fun invOk d =
            if d >= dCount then true
            else
              let
                val tw = Vector.sub (twinArr, d)
                val nx = Vector.sub (nextArr, d)
                val pv = Vector.sub (prevArr, d)
              in
                tw <> d
                andalso Vector.sub (twinArr, tw) = d
                andalso Vector.sub (prevArr, nx) = d
                andalso Vector.sub (nextArr, pv) = d
                andalso Vector.sub (originArr, nx) = Vector.sub (originArr, tw)
                andalso invOk (d + 1)
              end
        in
          if not (invOk 0) then false
          else
            let
              (* Verify Euler characteristic V_i - E_i + F_i = 2 per connected component iteratively. *)
              val vertexRep = #vertexRep emb
              val faceArr = #faceArr emb
              val visitedV = Array.array (n, false)
              val seenF = Array.array (fCount, ~1)
              val stk = DynArray.new (64, 0)
              fun checkComp (startU, compStamp) : bool =
                let
                  val vCnt = ref 0
                  val dCnt = ref 0
                  val fCnt = ref 0
                  val () = Array.update (visitedV, startU, true)
                  val () = DynArray.push (stk, startU)
                  fun drain () =
                    case DynArray.pop stk of
                      NONE => ()
                    | SOME u =>
                        let
                          val () = vCnt := !vCnt + 1
                          val startD = Vector.sub (vertexRep, u)
                          fun walkD d =
                            let
                              val () = dCnt := !dCnt + 1
                              val f = Vector.sub (faceArr, d)
                              val () =
                                if Array.sub (seenF, f) <> compStamp then
                                  (Array.update (seenF, f, compStamp);
                                   fCnt := !fCnt + 1)
                                else ()
                              val v = Vector.sub (originArr, Vector.sub (twinArr, d))
                              val () =
                                if not (Array.sub (visitedV, v)) then
                                  (Array.update (visitedV, v, true);
                                   DynArray.push (stk, v))
                                else ()
                              val nxt = Vector.sub (twinArr, Vector.sub (prevArr, d))
                            in
                              if nxt = startD then () else walkD nxt
                            end
                        in
                          if startD >= 0 then walkD startD else ();
                          drain ()
                        end
                in
                  drain ();
                  (!vCnt) - (!dCnt div 2) + (!fCnt) = 2
                end
              fun checkAllComps (u, c) =
                if u >= n then true
                else if Vector.sub (vertexRep, u) >= 0 andalso not (Array.sub (visitedV, u)) then
                  checkComp (u, c) andalso checkAllComps (u + 1, c + 1)
                else checkAllComps (u + 1, c)
            in
              checkAllComps (0, 0)
            end
        end
    end

  fun dualGraph (emb : t) : (face_id, dart_id) Graph.t =
    let
      val fCount = #fCount emb
      val dCount = #dCount emb
      val faceArr = #faceArr emb
      val twinArr = #twinArr emb
      val g0 = Graph.empty Graph.Undirected
      fun addFaces (f, acc) =
        if f >= fCount then acc
        else addFaces (f + 1, #1 (Graph.addNode (acc, f)))
      val g1 = addFaces (0, g0)
      fun addDualEdges (d, acc) =
        if d >= dCount then acc
        else
          let val tw = Vector.sub (twinArr, d)
          in
            if d < tw then
              let
                val f1 = Vector.sub (faceArr, d)
                val f2 = Vector.sub (faceArr, tw)
                val (acc', _) = Graph.addEdge (acc, {src = f1, dst = f2, data = d})
              in
                addDualEdges (d + 1, acc')
              end
            else addDualEdges (d + 1, acc)
          end
    in
      addDualEdges (0, g1)
    end
end
