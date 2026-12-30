(* Dense array-indexed topological half-edge surface mesh supporting O(1)
   1-ring adjacency circulation, boundary-loop traversal, manifold validation,
   and link-condition-guarded Euler operators. *)

(* Implements: HALF_EDGE *)
structure HalfEdge :> HALF_EDGE =
struct
  type vert_id = int
  type halfedge_id = int
  type edge_id = int
  type face_id = int

  type t = {
    positions : RealVector.vector,
    vOut : int vector,
    hOrig : int vector,
    hNext : int vector,
    hPrev : int vector,
    hFace : int vector,
    fEdge : int vector
  }

  type build_report = {
    mesh : t,
    nonManifoldEdges : (int * int) list,
    nonManifoldVertices : int list,
    flippedFaces : int
  }

  structure IntPairTable = HashTableFn (
    struct
      type hash_key = int * int
      fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
      fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
    end
  )

  fun twinId h =
    if h mod 2 = 0 then h + 1 else h - 1

  fun edgeId h = h div 2

  fun checkPointFinite (code, p : Geom3d.point3) =
    if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p) then ()
    else
      MeshError.fail (MeshError.Degenerate, code,
        "half-edge vertex position contains non-finite coordinate")

  fun vertexCount (he : t) = Vector.length (#vOut he)
  fun halfEdgeCount (he : t) = Vector.length (#hOrig he)
  fun edgeCount (he : t) = Vector.length (#hOrig he) div 2
  fun faceCount (he : t) = Vector.length (#fEdge he)

  fun checkVert (he : t, v : vert_id) =
    if v < 0 orelse v >= vertexCount he then
      MeshError.fail (MeshError.InvalidIndex, "HALFEDGE_VERT_OOB",
        "vertex index " ^ Int.toString v ^ " out of bounds [0, " ^ Int.toString (vertexCount he) ^ ")")
    else ()

  fun checkHalfEdge (he : t, h : halfedge_id) =
    if h < 0 orelse h >= halfEdgeCount he then
      MeshError.fail (MeshError.InvalidIndex, "HALFEDGE_HE_OOB",
        "half-edge index " ^ Int.toString h ^ " out of bounds [0, " ^ Int.toString (halfEdgeCount he) ^ ")")
    else ()

  fun checkEdge (he : t, e : edge_id) =
    if e < 0 orelse e >= edgeCount he then
      MeshError.fail (MeshError.InvalidIndex, "HALFEDGE_EDGE_OOB",
        "edge index " ^ Int.toString e ^ " out of bounds [0, " ^ Int.toString (edgeCount he) ^ ")")
    else ()

  fun checkFace (he : t, f : face_id) =
    if f < 0 orelse f >= faceCount he then
      MeshError.fail (MeshError.InvalidIndex, "HALFEDGE_FACE_OOB",
        "face index " ^ Int.toString f ^ " out of bounds [0, " ^ Int.toString (faceCount he) ^ ")")
    else ()

  fun position (he : t, v : vert_id) : Geom3d.point3 =
    let
      val () = checkVert (he, v)
      val ps = #positions he
    in
      {
        x = RealVector.sub (ps, 3 * v),
        y = RealVector.sub (ps, 3 * v + 1),
        z = RealVector.sub (ps, 3 * v + 2)
      }
    end

  fun setPosition (he : t, v : vert_id, p : Geom3d.point3) : t =
    let
      val () = checkVert (he, v)
      val () = checkPointFinite ("HALFEDGE_SETPOS_NONFINITE", p)
      val ps = #positions he
      val n = RealVector.length ps
      val newPs =
        RealVector.tabulate (n, fn i =>
          if i = 3 * v then #x p
          else if i = 3 * v + 1 then #y p
          else if i = 3 * v + 2 then #z p
          else RealVector.sub (ps, i))
    in
      {
        positions = newPs,
        vOut = #vOut he,
        hOrig = #hOrig he,
        hNext = #hNext he,
        hPrev = #hPrev he,
        hFace = #hFace he,
        fEdge = #fEdge he
      }
    end

  fun origin (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); Vector.sub (#hOrig he, h))

  fun target (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); Vector.sub (#hOrig he, twinId h))

  fun next (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); Vector.sub (#hNext he, h))

  fun prev (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); Vector.sub (#hPrev he, h))

  fun twin (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); twinId h)

  fun face (he : t, h : halfedge_id) =
    let
      val () = checkHalfEdge (he, h)
      val f = Vector.sub (#hFace he, h)
    in
      if f < 0 then NONE else SOME f
    end

  fun edge (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); edgeId h)

  fun vertexHalfEdge (he : t, v : vert_id) =
    let
      val () = checkVert (he, v)
      val h = Vector.sub (#vOut he, v)
    in
      if h < 0 then NONE else SOME h
    end

  fun faceHalfEdge (he : t, f : face_id) =
    (checkFace (he, f); Vector.sub (#fEdge he, f))

  fun edgeHalfEdges (he : t, e : edge_id) =
    (checkEdge (he, e); (2 * e, 2 * e + 1))

  fun isBoundaryHalfEdge (he : t, h : halfedge_id) =
    (checkHalfEdge (he, h); Vector.sub (#hFace he, h) < 0)

  fun isBoundaryEdge (he : t, e : edge_id) =
    let val () = checkEdge (he, e)
    in
      Vector.sub (#hFace he, 2 * e) < 0 orelse Vector.sub (#hFace he, 2 * e + 1) < 0
    end

  fun isBoundaryVertex (he : t, v : vert_id) =
    let
      val () = checkVert (he, v)
      val h = Vector.sub (#vOut he, v)
    in
      h >= 0 andalso Vector.sub (#hFace he, h) < 0
    end

  (* Returns outgoing half-edges around `v` in counter-clockwise fan order.
     If `v` is a boundary vertex, `vOut[v]` is the unique boundary outgoing
     half-edge, so starting at `twin(prev(vOut[v]))` places all contiguous
     interior half-edges first and `vOut[v]` (boundary) last. *)
  fun vertexOutgoing (he : t, v : vert_id) : halfedge_id list =
    let
      val () = checkVert (he, v)
      val hOut = Vector.sub (#vOut he, v)
    in
      if hOut < 0 then []
      else
        let
          val hNext = #hNext he
          val hPrev = #hPrev he
          val hFace = #hFace he
          val start =
            if Vector.sub (hFace, hOut) < 0 then
              twinId (Vector.sub (hPrev, hOut))
            else hOut
          val limit = halfEdgeCount he
          fun walk (curr, steps, acc) =
            if steps > limit then
              MeshError.fail (MeshError.Topology, "HALFEDGE_CORRUPT_FAN",
                "cycle exceeded halfEdgeCount during vertexOutgoing")
            else
              let
                val acc' = curr :: acc
                val nxt = twinId (Vector.sub (hPrev, curr))
              in
                if nxt = start then List.rev acc'
                else walk (nxt, steps + 1, acc')
              end
        in
          walk (start, 0, [])
        end
    end

  fun vertexNeighbors (he : t, v : vert_id) : vert_id list =
    let
      val hOrig = #hOrig he
    in
      List.map (fn h => Vector.sub (hOrig, twinId h)) (vertexOutgoing (he, v))
    end

  fun vertexFaces (he : t, v : vert_id) : face_id list =
    let
      val hFace = #hFace he
    in
      List.mapPartial (fn h =>
        let val f = Vector.sub (hFace, h)
        in if f < 0 then NONE else SOME f end)
        (vertexOutgoing (he, v))
    end

  fun vertexValence (he : t, v : vert_id) : int =
    List.length (vertexOutgoing (he, v))

  fun faceHalfEdges (he : t, f : face_id) : halfedge_id list =
    let
      val () = checkFace (he, f)
      val h0 = Vector.sub (#fEdge he, f)
      val hNext = #hNext he
      val limit = halfEdgeCount he
      fun walk (curr, steps, acc) =
        if steps > limit then
          MeshError.fail (MeshError.Topology, "HALFEDGE_CORRUPT_FACE",
            "face cycle exceeded halfEdgeCount")
        else
          let
            val acc' = curr :: acc
            val nxt = Vector.sub (hNext, curr)
          in
            if nxt = h0 then List.rev acc'
            else walk (nxt, steps + 1, acc')
          end
    in
      walk (h0, 0, [])
    end

  fun faceVertices (he : t, f : face_id) : vert_id list =
    let
      val hOrig = #hOrig he
    in
      List.map (fn h => Vector.sub (hOrig, h)) (faceHalfEdges (he, f))
    end

  fun boundaryLoops (he : t) : halfedge_id list list =
    let
      val hc = halfEdgeCount he
      val hFace = #hFace he
      val hNext = #hNext he
      val seen = Array.array (hc, false)
      fun collectLoop (start, curr, steps, acc) =
        if steps > hc then
          MeshError.fail (MeshError.Topology, "HALFEDGE_CORRUPT_BND",
            "boundary loop exceeded halfEdgeCount")
        else
          (Array.update (seen, curr, true);
           let
             val acc' = curr :: acc
             val nxt = Vector.sub (hNext, curr)
           in
             if nxt = start then List.rev acc'
             else collectLoop (start, nxt, steps + 1, acc')
           end)
      fun loopH (h, loops) =
        if h >= hc then List.rev loops
        else if Vector.sub (hFace, h) < 0 andalso not (Array.sub (seen, h)) then
          loopH (h + 1, collectLoop (h, h, 0, []) :: loops)
        else
          loopH (h + 1, loops)
    in
      loopH (0, [])
    end

  fun isClosed (he : t) : bool =
    let
      val hc = halfEdgeCount he
      val hFace = #hFace he
      fun loop h =
        if h >= hc then true
        else if Vector.sub (hFace, h) < 0 then false
        else loop (h + 1)
    in
      loop 0
    end

  fun eulerCharacteristic (he : t) : int =
    vertexCount he - edgeCount he + faceCount he

  fun genus (he : t) : int option =
    let
      val vc = vertexCount he
      val ec = edgeCount he
      val fc = faceCount he
    in
      if vc = 0 orelse fc = 0 orelse not (isClosed he) then NONE
      else
        let
          val vOut = #vOut he
          fun hasIsolated i =
            if i >= vc then false
            else if Vector.sub (vOut, i) < 0 then true
            else hasIsolated (i + 1)
        in
          if hasIsolated 0 then NONE
          else
            let
              (* Check single connected component via BFS over vertices *)
              val visited = Array.array (vc, false)
              val queue = Array.array (vc, 0)
              val () = Array.update (visited, 0, true)
              val () = Array.update (queue, 0, 0)
              val hOrig = #hOrig he
              val hPrev = #hPrev he
              fun bfs (head, tail) =
                if head >= tail then tail
                else
                  let
                    val u = Array.sub (queue, head)
                    val h0 = Vector.sub (vOut, u)
                    fun walkFan (curr, t) =
                      let
                        val nb = Vector.sub (hOrig, twinId curr)
                        val t' =
                          if not (Array.sub (visited, nb)) then
                            (Array.update (visited, nb, true);
                             Array.update (queue, t, nb);
                             t + 1)
                          else t
                        val nxt = twinId (Vector.sub (hPrev, curr))
                      in
                        if nxt = h0 then t' else walkFan (nxt, t')
                      end
                    val tail' = walkFan (h0, tail)
                  in
                    bfs (head + 1, tail')
                  end
              val reached = bfs (0, 1)
            in
              if reached <> vc then NONE
              else
                let
                  val chi = vc - ec + fc
                  val twoG = 2 - chi
                in
                  if twoG >= 0 andalso twoG mod 2 = 0 then SOME (twoG div 2)
                  else NONE
                end
            end
        end
    end

  fun verifyInvariants (he : t) : unit =
    let
      val vc = vertexCount he
      val hc = halfEdgeCount he
      val fc = faceCount he
      val posLen = RealVector.length (#positions he)
      val vOut = #vOut he
      val hOrig = #hOrig he
      val hNext = #hNext he
      val hPrev = #hPrev he
      val hFace = #hFace he
      val fEdge = #fEdge he
    in
      if posLen <> 3 * vc then
        MeshError.fail (MeshError.Topology, "HALFEDGE_POS_LEN",
          "positions length mismatch")
      else if hc mod 2 <> 0 then
        MeshError.fail (MeshError.Topology, "HALFEDGE_ODD_HE",
          "halfEdgeCount is odd")
      else if Vector.length hNext <> hc orelse Vector.length hPrev <> hc
              orelse Vector.length hFace <> hc then
        MeshError.fail (MeshError.Topology, "HALFEDGE_ARRAY_LEN",
          "half-edge array length mismatch")
      else
        let
          fun checkPos i =
            if i >= posLen then ()
            else if Real.isFinite (RealVector.sub (#positions he, i)) then checkPos (i + 1)
            else
              MeshError.fail (MeshError.Degenerate, "HALFEDGE_NONFINITE_POS",
                "non-finite vertex coordinate")
          val () = checkPos 0

          val vTotalOut = Array.array (vc, 0)
          val vBndOut = Array.array (vc, 0)
          fun checkH h =
            if h >= hc then ()
            else
              let
                val orig = Vector.sub (hOrig, h)
                val tw = twinId h
                val nxt = Vector.sub (hNext, h)
                val prv = Vector.sub (hPrev, h)
                val f = Vector.sub (hFace, h)
              in
                if orig < 0 orelse orig >= vc then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_ORIG_OOB",
                    "half-edge origin out of bounds")
                else if nxt < 0 orelse nxt >= hc orelse prv < 0 orelse prv >= hc then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_NEXTPREV_OOB",
                    "next/prev out of bounds")
                else if Vector.sub (hPrev, nxt) <> h orelse Vector.sub (hNext, prv) <> h then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_NEXTPREV_INV",
                    "next/prev inverse broken at half-edge " ^ Int.toString h)
                else if f < ~1 orelse f >= fc then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_FACE_OOB",
                    "half-edge face out of bounds")
                else if Vector.sub (hFace, nxt) <> f then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_FACE_MISMATCH",
                    "next half-edge has different face")
                else if f < 0 andalso Vector.sub (hFace, tw) < 0 then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_WIRE_EDGE",
                    "edge has boundary half-edges on both sides")
                else
                  let
                    val dst = Vector.sub (hOrig, tw)
                  in
                    if orig = dst then
                      MeshError.fail (MeshError.Topology, "HALFEDGE_SELFLOOP",
                        "half-edge forms a self-loop")
                    else if Vector.sub (hOrig, nxt) <> dst then
                      MeshError.fail (MeshError.Topology, "HALFEDGE_DISCONNECTED_NEXT",
                        "origin(next(h)) <> target(h)")
                    else
                      (Array.update (vTotalOut, orig, Array.sub (vTotalOut, orig) + 1);
                       if f < 0 then Array.update (vBndOut, orig, Array.sub (vBndOut, orig) + 1) else ();
                       checkH (h + 1))
                  end
              end
          val () = checkH 0

          (* Verify every face cycle and every boundary cycle partitions all half-edges *)
          val seenH = Array.array (hc, false)
          fun walkCycle (start, expectedFace, minLen) =
            let
              fun step (curr, len) =
                if len > hc then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_CYCLE_LOOP",
                    "cycle failed to close")
                else if Array.sub (seenH, curr) then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_CYCLE_SHARED",
                    "half-edge belongs to multiple cycles")
                else if Vector.sub (hFace, curr) <> expectedFace then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_CYCLE_FACE",
                    "face mismatch inside cycle")
                else
                  (Array.update (seenH, curr, true);
                   let val nxt = Vector.sub (hNext, curr)
                   in
                     if nxt = start then
                       if len < minLen then
                         MeshError.fail (MeshError.Topology, "HALFEDGE_CYCLE_SHORT",
                           "cycle shorter than minimum arity")
                       else ()
                     else step (nxt, len + 1)
                   end)
            in
              step (start, 1)
            end

          fun checkFaces f =
            if f >= fc then ()
            else
              let val h0 = Vector.sub (fEdge, f)
              in
                if h0 < 0 orelse h0 >= hc orelse Vector.sub (hFace, h0) <> f then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_FEDGE_INVALID",
                    "faceHalfEdge invalid at face " ^ Int.toString f)
                else
                  (walkCycle (h0, f, 3); checkFaces (f + 1))
              end
          val () = checkFaces 0

          fun checkBnd h =
            if h >= hc then ()
            else if Vector.sub (hFace, h) < 0 andalso not (Array.sub (seenH, h)) then
              (walkCycle (h, ~1, 2); checkBnd (h + 1))
            else
              checkBnd (h + 1)
          val () = checkBnd 0

          fun checkAllSeen h =
            if h >= hc then ()
            else if Array.sub (seenH, h) then checkAllSeen (h + 1)
            else
              MeshError.fail (MeshError.Topology, "HALFEDGE_ORPHAN_CYCLE",
                "half-edge " ^ Int.toString h ^ " not reachable from any face or boundary")
          val () = checkAllSeen 0

          (* Verify vertex fan consistency *)
          fun checkVerts v =
            if v >= vc then ()
            else
              let
                val deg = Array.sub (vTotalOut, v)
                val bdeg = Array.sub (vBndOut, v)
                val vo = Vector.sub (vOut, v)
              in
                if deg = 0 then
                  if vo = ~1 then checkVerts (v + 1)
                  else
                    MeshError.fail (MeshError.Topology, "HALFEDGE_ISOLATED_VOUT",
                      "isolated vertex has non-negative vOut")
                else if bdeg > 1 then
                  MeshError.fail (MeshError.NonManifold, "HALFEDGE_PINCH_VERT",
                    "vertex " ^ Int.toString v ^ " has multiple boundary sectors")
                else if vo < 0 orelse vo >= hc orelse Vector.sub (hOrig, vo) <> v then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_VOUT_INVALID",
                    "vOut invalid at vertex " ^ Int.toString v)
                else if bdeg = 1 andalso Vector.sub (hFace, vo) >= 0 then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_VOUT_NOT_BND",
                    "boundary vertex vOut must be a boundary half-edge")
                else
                  let
                    fun walkFan (curr, steps) =
                      if steps > deg then
                        MeshError.fail (MeshError.NonManifold, "HALFEDGE_FAN_MISMATCH",
                          "vertex fan cycle exceeded vertex degree")
                      else if Vector.sub (hOrig, curr) <> v then
                        MeshError.fail (MeshError.Topology, "HALFEDGE_FAN_ORIG",
                          "vertex fan walked off vertex")
                      else
                        let val nxt = twinId (Vector.sub (hPrev, curr))
                        in
                          if nxt = vo then
                            if steps = deg then ()
                            else
                              MeshError.fail (MeshError.NonManifold, "HALFEDGE_PINCH_VERT",
                                "vertex " ^ Int.toString v ^ " has multiple disconnected fans")
                          else walkFan (nxt, steps + 1)
                        end
                  in
                    walkFan (vo, 1);
                    checkVerts (v + 1)
                  end
              end
        in
          checkVerts 0
        end
    end

  (* ---- Internal builder from validated polygonal faces ---- *)

  fun buildFromPolys (positions : RealVector.vector, vCount : int,
                      faceOffsets : int vector, faceVerts : int vector) : t =
    let
      val fCount = Vector.length faceOffsets - 1
      val cCount = Vector.length faceVerts
    in
      if fCount = 0 then
        {
          positions = positions,
          vOut = Vector.tabulate (vCount, fn _ => ~1),
          hOrig = Vector.fromList [],
          hNext = Vector.fromList [],
          hPrev = Vector.fromList [],
          hFace = Vector.fromList [],
          fEdge = Vector.fromList []
        }
      else
        let
          (* Check each face for repeated vertices and build undirected edge records *)
          val edgeMap : {
            uMin : int,
            uMax : int,
            c1 : int,
            f1 : int,
            dir1 : int,
            c2 : int ref,
            f2 : int ref,
            dir2 : int ref,
            count : int ref
          } IntPairTable.table = IntPairTable.new (Int.max (16, cCount))
          val edgeList = DynArray.new (Int.max (16, cCount), {
            uMin = 0, uMax = 0, c1 = 0, f1 = 0, dir1 = 1,
            c2 = ref ~1, f2 = ref ~1, dir2 = ref 0, count = ref 0
          })
          val cornerNextC = Array.array (cCount, 0)
          val cornerPrevC = Array.array (cCount, 0)
          val cornerToH = Array.array (cCount, ~1)
          val fEdgeArr = Array.array (fCount, 0)
          val vStamp = Array.array (vCount, ~1)

          fun checkDistinctFace (f, a, b) =
            if b - a = 3 then
              let
                val v0 = Vector.sub (faceVerts, a)
                val v1 = Vector.sub (faceVerts, a + 1)
                val v2 = Vector.sub (faceVerts, a + 2)
              in
                if v0 = v1 orelse v1 = v2 orelse v2 = v0 then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_DEGEN_FACE",
                    "face contains repeated vertex index")
                else ()
              end
            else
              let
                fun scan i =
                  if i >= b then ()
                  else
                    let val vi = Vector.sub (faceVerts, i)
                    in
                      if vi < 0 orelse vi >= vCount then
                        MeshError.fail (MeshError.InvalidIndex, "HALFEDGE_VERT_OOB",
                          "polygon face vertex index out of bounds")
                      else if Array.sub (vStamp, vi) = f then
                        MeshError.fail (MeshError.Topology, "HALFEDGE_DEGEN_FACE",
                          "polygon face contains repeated vertex index")
                      else
                        (Array.update (vStamp, vi, f);
                         scan (i + 1))
                    end
              in
                scan a
              end

          fun scanFaces f =
            if f >= fCount then ()
            else
              let
                val a = Vector.sub (faceOffsets, f)
                val b = Vector.sub (faceOffsets, f + 1)
                val k = b - a
                val () = checkDistinctFace (f, a, b)
                fun scanCorner i =
                  if i >= k then ()
                  else
                    let
                      val c = a + i
                      val cNxt = a + (if i + 1 = k then 0 else i + 1)
                      val cPrv = a + (if i = 0 then k - 1 else i - 1)
                      val u = Vector.sub (faceVerts, c)
                      val v = Vector.sub (faceVerts, cNxt)
                      val (uMin, uMax, dir) = if u < v then (u, v, 1) else (v, u, ~1)
                    in
                      Array.update (cornerNextC, c, cNxt);
                      Array.update (cornerPrevC, c, cPrv);
                      (case IntPairTable.find (edgeMap, (uMin, uMax)) of
                         NONE =>
                           let
                             val recE = {
                               uMin = uMin, uMax = uMax,
                               c1 = c, f1 = f, dir1 = dir,
                               c2 = ref ~1, f2 = ref ~1, dir2 = ref 0,
                               count = ref 1
                             }
                           in
                             IntPairTable.insert (edgeMap, (uMin, uMax), recE);
                             DynArray.push (edgeList, recE)
                           end
                       | SOME recE =>
                           let val cnt = !(#count recE)
                           in
                             if cnt = 1 then
                               (#c2 recE := c; #f2 recE := f; #dir2 recE := dir; #count recE := 2)
                             else
                               (#count recE := cnt + 1)
                           end);
                      scanCorner (i + 1)
                    end
              in
                scanCorner 0;
                scanFaces (f + 1)
              end
          val () = scanFaces 0

          val eCount = DynArray.length edgeList
          (* Check non-manifold edges and incompatible winding *)
          fun validateEdges e =
            if e >= eCount then ()
            else
              let
                val recE = DynArray.sub (edgeList, e)
                val cnt = !(#count recE)
              in
                if cnt > 2 then
                  MeshError.fail (MeshError.NonManifold, "HALFEDGE_NONMANIFOLD_EDGE",
                    "edge (" ^ Int.toString (#uMin recE) ^ ", " ^ Int.toString (#uMax recE)
                    ^ ") has " ^ Int.toString cnt ^ " incident faces")
                else if cnt = 2 andalso #dir1 recE = !(#dir2 recE) then
                  MeshError.fail (MeshError.Topology, "HALFEDGE_INCOMPATIBLE_WINDING",
                    "edge (" ^ Int.toString (#uMin recE) ^ ", " ^ Int.toString (#uMax recE)
                    ^ ") has incompatible face winding")
                else
                  validateEdges (e + 1)
              end
          val () = validateEdges 0

          val hCount = 2 * eCount
          val hOrigArr = Array.array (hCount, 0)
          val hNextArr = Array.array (hCount, ~1)
          val hPrevArr = Array.array (hCount, ~1)
          val hFaceArr = Array.array (hCount, ~1)
          val vIntDeg = Array.array (vCount, 0)
          val vAnyInt = Array.array (vCount, ~1)
          val vBndOut = Array.array (vCount, ~1)
          val vBndCnt = Array.array (vCount, 0)

          fun assignEdges e =
            if e >= eCount then ()
            else
              let
                val recE = DynArray.sub (edgeList, e)
                val h0 = 2 * e
                val h1 = 2 * e + 1
                val c1 = #c1 recE
                val f1 = #f1 recE
                val u1 = Vector.sub (faceVerts, c1)
                val v1 = Vector.sub (faceVerts, Array.sub (cornerNextC, c1))
              in
                Array.update (cornerToH, c1, h0);
                Array.update (hOrigArr, h0, u1);
                Array.update (hFaceArr, h0, f1);
                Array.update (vIntDeg, u1, Array.sub (vIntDeg, u1) + 1);
                Array.update (vAnyInt, u1, h0);
                if !(#count recE) = 2 then
                  let
                    val c2 = !(#c2 recE)
                    val f2 = !(#f2 recE)
                    val u2 = Vector.sub (faceVerts, c2)
                  in
                    Array.update (cornerToH, c2, h1);
                    Array.update (hOrigArr, h1, u2);
                    Array.update (hFaceArr, h1, f2);
                    Array.update (vIntDeg, u2, Array.sub (vIntDeg, u2) + 1);
                    Array.update (vAnyInt, u2, h1)
                  end
                else
                  (* Explicit boundary half-edge h1: v1 -> u1 *)
                  (Array.update (hOrigArr, h1, v1);
                   Array.update (hFaceArr, h1, ~1);
                   Array.update (vBndCnt, v1, Array.sub (vBndCnt, v1) + 1);
                   Array.update (vBndOut, v1, h1));
                assignEdges (e + 1)
              end
          val () = assignEdges 0

          (* Link interior next/prev and fEdge *)
          fun linkInterior c =
            if c >= cCount then ()
            else
              let
                val h = Array.sub (cornerToH, c)
                val hN = Array.sub (cornerToH, Array.sub (cornerNextC, c))
                val hP = Array.sub (cornerToH, Array.sub (cornerPrevC, c))
              in
                Array.update (hNextArr, h, hN);
                Array.update (hPrevArr, h, hP);
                linkInterior (c + 1)
              end
          val () = linkInterior 0

          fun setFEdges f =
            if f >= fCount then ()
            else
              (Array.update (fEdgeArr, f, Array.sub (cornerToH, Vector.sub (faceOffsets, f)));
               setFEdges (f + 1))
          val () = setFEdges 0

          (* Link boundary loops and check pinch vertices *)
          val vOutArr = Array.array (vCount, ~1)
          fun processVerts v =
            if v >= vCount then ()
            else
              let
                val bCnt = Array.sub (vBndCnt, v)
                val iDeg = Array.sub (vIntDeg, v)
              in
                if bCnt > 1 then
                  MeshError.fail (MeshError.NonManifold, "HALFEDGE_NONMANIFOLD_VERT",
                    "vertex " ^ Int.toString v ^ " is a non-manifold boundary pinch vertex")
                else if bCnt = 1 then
                  let
                    val hb = Array.sub (vBndOut, v)
                    fun walkFan (currOut, visited) =
                      let
                        val tw = twinId currOut
                      in
                        if Array.sub (hFaceArr, tw) < 0 then
                          (* Found boundary incoming half-edge tw into v *)
                          (Array.update (hNextArr, tw, hb);
                           Array.update (hPrevArr, hb, tw);
                           if visited <> iDeg then
                             MeshError.fail (MeshError.NonManifold, "HALFEDGE_NONMANIFOLD_VERT",
                               "vertex " ^ Int.toString v ^ " has multiple disconnected fans")
                           else ())
                        else if visited >= iDeg then
                          MeshError.fail (MeshError.NonManifold, "HALFEDGE_NONMANIFOLD_VERT",
                            "vertex " ^ Int.toString v ^ " fan cycle inconsistent")
                        else
                          let val nextOut = Array.sub (hNextArr, tw)
                          in walkFan (nextOut, visited + 1)
                          end
                      end
                    val firstOut = Array.sub (hNextArr, twinId hb)
                  in
                    walkFan (firstOut, 1);
                    Array.update (vOutArr, v, hb);
                    processVerts (v + 1)
                  end
                else if iDeg > 0 then
                  let
                    val hStart = Array.sub (vAnyInt, v)
                    fun walkClosed (currOut, visited) =
                      let
                        val tw = twinId currOut
                        val nextOut = Array.sub (hNextArr, tw)
                      in
                        if nextOut = hStart then
                          if visited = iDeg then ()
                          else
                            MeshError.fail (MeshError.NonManifold, "HALFEDGE_NONMANIFOLD_VERT",
                              "vertex " ^ Int.toString v ^ " has multiple closed cones")
                        else if visited >= iDeg then
                          MeshError.fail (MeshError.NonManifold, "HALFEDGE_NONMANIFOLD_VERT",
                            "vertex " ^ Int.toString v ^ " closed fan cycle inconsistent")
                        else
                          walkClosed (nextOut, visited + 1)
                      end
                  in
                    walkClosed (hStart, 1);
                    Array.update (vOutArr, v, hStart);
                    processVerts (v + 1)
                  end
                else
                  (Array.update (vOutArr, v, ~1);
                   processVerts (v + 1))
              end
          val () = processVerts 0
        in
          {
            positions = positions,
            vOut = Array.vector vOutArr,
            hOrig = Array.vector hOrigArr,
            hNext = Array.vector hNextArr,
            hPrev = Array.vector hPrevArr,
            hFace = Array.vector hFaceArr,
            fEdge = Array.vector fEdgeArr
          }
        end
    end

  fun fromMesh (m : Mesh.t) : t =
    let
      val () = Mesh.validate m
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val offs = Vector.tabulate (tCount + 1, fn i => 3 * i)
    in
      buildFromPolys (Mesh.positions m, vCount, offs, Mesh.indices m)
    end

  fun fromPolyMesh (pm : PolyMesh.t) : t =
    let
      val raw = PolyMesh.toRaw pm
      val vCount = PolyMesh.vertexCount pm
    in
      buildFromPolys (#positions raw, vCount, #faceOffsets raw, #facePositions raw)
    end

  (* ---- Manifold repair constructor ---- *)

  fun fromMeshRepair (m : Mesh.t) : build_report =
    let
      val () = Mesh.validate m
      val origVCount = Mesh.vertexCount m
      val origPositions = Mesh.positions m
      val origTris = Mesh.triangleCount m
      val origIdx = Mesh.indices m

      (* Step 1: Collect index-valid triangles *)
      val validList = DynArray.new (Int.max (16, origTris), (0, 0, 0))
      fun collectValid t =
        if t >= origTris then ()
        else
          let
            val a = Vector.sub (origIdx, 3 * t)
            val b = Vector.sub (origIdx, 3 * t + 1)
            val c = Vector.sub (origIdx, 3 * t + 2)
          in
            if a <> b andalso b <> c andalso c <> a then
              DynArray.push (validList, (a, b, c))
            else ();
            collectValid (t + 1)
          end
      val () = collectValid 0
      val fCount = DynArray.length validList
    in
      if fCount = 0 then
        {
          mesh = buildFromPolys (origPositions, origVCount, Vector.fromList [0], Vector.fromList []),
          nonManifoldEdges = [],
          nonManifoldVertices = [],
          flippedFaces = 0
        }
      else
        let
          (* Mutable per-face vertex triples *)
          val fVerts = Array.tabulate (3 * fCount, fn i =>
            let
              val t = i div 3
              val k = i mod 3
              val (a, b, c) = DynArray.sub (validList, t)
            in
              if k = 0 then a else if k = 1 then b else c
            end)
          fun cornerEdgeVerts (t, k) =
            let
              val a = Array.sub (fVerts, 3 * t + k)
              val b = Array.sub (fVerts, 3 * t + (if k = 2 then 0 else k + 1))
            in
              (a, b)
            end

          (* Step 2: Build undirected edge map and select manifold pairings *)
          val edgeBuckets : (int * int * int) list ref IntPairTable.table =
            IntPairTable.new (Int.max (16, 3 * fCount))
          val nmEdgesDyn = DynArray.new (16, (0, 0))
          val edgeKeyList = DynArray.new (Int.max (16, 3 * fCount), (0, 0))

          fun gatherEdges t =
            if t >= fCount then ()
            else
              let
                fun addC k =
                  if k >= 3 then ()
                  else
                    let
                      val (a, b) = cornerEdgeVerts (t, k)
                      val (uMin, uMax, dir) = if a < b then (a, b, 1) else (b, a, ~1)
                    in
                      (case IntPairTable.find (edgeBuckets, (uMin, uMax)) of
                         NONE =>
                           (IntPairTable.insert (edgeBuckets, (uMin, uMax), ref [(t, k, dir)]);
                            DynArray.push (edgeKeyList, (uMin, uMax)))
                       | SOME r => r := (t, k, dir) :: !r);
                      addC (k + 1)
                    end
              in
                addC 0;
                gatherEdges (t + 1)
              end
          val () = gatherEdges 0

          (* Partner array: cornerIdx (3*t + k) -> partner cornerIdx (~1 if boundary) *)
          val partner = Array.array (3 * fCount, ~1)
          fun pickOppositePair items =
            case items of
              [] => NONE
            | _ :: [] => NONE
            | [(t1, k1, _), (t2, k2, _)] => SOME ((t1, k1), (t2, k2))
            | xs =>
                (* Find first pair with opposite original direction, else first two *)
                let
                  val rev = List.rev xs
                  fun findOpp [] = NONE
                    | findOpp ((t1, k1, d1) :: rest) =
                        case List.find (fn (_, _, d2) => d1 <> d2) rest of
                          SOME (t2, k2, _) => SOME ((t1, k1), (t2, k2))
                        | NONE => findOpp rest
                in
                  case findOpp rev of
                    SOME p => SOME p
                  | NONE =>
                      (case rev of
                         (t1, k1, _) :: (t2, k2, _) :: _ => SOME ((t1, k1), (t2, k2))
                       | _ => NONE)
                end

          val numEdgeKeys = DynArray.length edgeKeyList
          fun pairEdges idx =
            if idx >= numEdgeKeys then ()
            else
              let
                val key = DynArray.sub (edgeKeyList, idx)
                val items = !(IntPairTable.lookup (edgeBuckets, key))
              in
                if List.length items > 2 then DynArray.push (nmEdgesDyn, key) else ();
                (case pickOppositePair items of
                   SOME ((t1, k1), (t2, k2)) =>
                     (Array.update (partner, 3 * t1 + k1, 3 * t2 + k2);
                      Array.update (partner, 3 * t2 + k2, 3 * t1 + k1))
                 | NONE => ());
                pairEdges (idx + 1)
              end
          val () = pairEdges 0

          (* Step 3: Consistent orientation via BFS with majority vote per component *)
          val visited = Array.array (fCount, false)
          val flip = Array.array (fCount, false)
          val bfsQ = Array.array (fCount, 0)
          fun cornerDir (t, k) =
            let val (a, b) = cornerEdgeVerts (t, k)
            in if a < b then 1 else ~1 end

          fun orientFrom seed =
            if seed >= fCount then ()
            else if Array.sub (visited, seed) then orientFrom (seed + 1)
            else
              let
                val () = Array.update (visited, seed, true)
                val () = Array.update (flip, seed, false)
                val () = Array.update (bfsQ, 0, seed)
                fun bfs (head, tail, nFlipped) =
                  if head >= tail then (tail, nFlipped)
                  else
                    let
                      val t = Array.sub (bfsQ, head)
                      val fl = Array.sub (flip, t)
                      val dSelf = fn k => cornerDir (t, k)
                      fun checkCorner (k, tl, nf) =
                        if k >= 3 then (tl, nf)
                        else
                          let val p = Array.sub (partner, 3 * t + k)
                          in
                            if p < 0 then checkCorner (k + 1, tl, nf)
                            else
                              let
                                val t2 = p div 3
                                val k2 = p mod 3
                                val sameOrigDir = (dSelf k = cornerDir (t2, k2))
                                val wantFlip2 = if sameOrigDir then not fl else fl
                              in
                                if not (Array.sub (visited, t2)) then
                                  (Array.update (visited, t2, true);
                                   Array.update (flip, t2, wantFlip2);
                                   Array.update (bfsQ, tl, t2);
                                   checkCorner (k + 1, tl + 1, if wantFlip2 then nf + 1 else nf))
                                else if Array.sub (flip, t2) <> wantFlip2 then
                                  (* Non-orientable Mobius seam: un-glue this edge *)
                                  (Array.update (partner, 3 * t + k, ~1);
                                   Array.update (partner, p, ~1);
                                   checkCorner (k + 1, tl, nf))
                                else
                                  checkCorner (k + 1, tl, nf)
                              end
                          end
                      val (tail', nf') = checkCorner (0, tail, nFlipped)
                    in
                      bfs (head + 1, tail', nf')
                    end
                val (compSize, nFlipped) = bfs (0, 1, 0)
              in
                if nFlipped > compSize - nFlipped then
                  let
                    fun invert i =
                      if i >= compSize then ()
                      else
                        let val t = Array.sub (bfsQ, i)
                        in
                          Array.update (flip, t, not (Array.sub (flip, t)));
                          invert (i + 1)
                        end
                  in
                    invert 0
                  end
                else ();
                orientFrom (seed + 1)
              end
          val () = orientFrom 0

          (* Apply orientation flips to fVerts *)
          val flippedCount = ref 0
          val newPartner = Array.array (3 * fCount, ~1)
          fun applyFlips t =
            if t >= fCount then ()
            else
              (if Array.sub (flip, t) then
                 let
                   val v1 = Array.sub (fVerts, 3 * t + 1)
                   val v2 = Array.sub (fVerts, 3 * t + 2)
                 in
                   flippedCount := !flippedCount + 1;
                   Array.update (fVerts, 3 * t + 1, v2);
                   Array.update (fVerts, 3 * t + 2, v1)
                 end
               else ();
               applyFlips (t + 1))
          val () = applyFlips 0

          (* Step 4: Split non-manifold vertex fans and resolve any residual edge conflicts *)
          val vPosDyn = DynArray.new (Int.max (16, origVCount * 3), 0.0)
          val vOriginDyn = DynArray.new (Int.max (16, origVCount), 0)
          val () =
            let
              fun initV v =
                if v >= origVCount then ()
                else
                  (DynArray.push (vPosDyn, RealVector.sub (origPositions, 3 * v));
                   DynArray.push (vPosDyn, RealVector.sub (origPositions, 3 * v + 1));
                   DynArray.push (vPosDyn, RealVector.sub (origPositions, 3 * v + 2));
                   DynArray.push (vOriginDyn, v);
                   initV (v + 1))
            in
              initV 0
            end
          val nmVertFlags = Array.array (origVCount, false)

          fun allocSplitVert vCur =
            let
              val orig = DynArray.sub (vOriginDyn, vCur)
              val newV = DynArray.length vOriginDyn
            in
              Array.update (nmVertFlags, orig, true);
              DynArray.push (vPosDyn, DynArray.sub (vPosDyn, 3 * vCur));
              DynArray.push (vPosDyn, DynArray.sub (vPosDyn, 3 * vCur + 1));
              DynArray.push (vPosDyn, DynArray.sub (vPosDyn, 3 * vCur + 2));
              DynArray.push (vOriginDyn, orig);
              newV
            end

          fun repairLoop iter =
            if iter > 3 * fCount + 2 then ()
            else
              let
                (* Rebuild exact edge pairings from current fVerts and resolve any
                   residual >2-face or same-direction edge conflicts before fan splitting. *)
                val checkTab : (int * int * int) list ref IntPairTable.table =
                  IntPairTable.new (Int.max (16, 3 * fCount))
                val checkKeys = DynArray.new (Int.max (16, 3 * fCount), (0, 0))
                fun scanCheck t =
                  if t >= fCount then ()
                  else
                    let
                      fun doK k =
                        if k >= 3 then ()
                        else
                          let
                            val (a, b) = cornerEdgeVerts (t, k)
                            val (uMin, uMax, dir) = if a < b then (a, b, 1) else (b, a, ~1)
                          in
                            (case IntPairTable.find (checkTab, (uMin, uMax)) of
                               NONE =>
                                 (IntPairTable.insert (checkTab, (uMin, uMax), ref [(t, k, dir)]);
                                  DynArray.push (checkKeys, (uMin, uMax)))
                             | SOME r => r := (t, k, dir) :: !r);
                            doK (k + 1)
                          end
                    in
                      doK 0;
                      scanCheck (t + 1)
                    end
                val () = scanCheck 0
                val () =
                  let
                    fun clearP i =
                      if i >= 3 * fCount then ()
                      else (Array.update (newPartner, i, ~1); clearP (i + 1))
                  in
                    clearP 0
                  end

                val nKeys = DynArray.length checkKeys
                val edgeConflict = ref false
                fun syncOrFix i =
                  if i >= nKeys then ()
                  else
                    let
                      val key = DynArray.sub (checkKeys, i)
                      val items = List.rev (!(IntPairTable.lookup (checkTab, key)))
                    in
                      (case items of
                         [(t1, k1, d1), (t2, k2, d2)] =>
                           if d1 = d2 then
                             (* Same direction conflict: detach and split one endpoint of t2 *)
                             (edgeConflict := true;
                              let
                                val cSplit = 3 * t2 + k2
                                val vSplit = Array.sub (fVerts, cSplit)
                              in
                                Array.update (fVerts, cSplit, allocSplitVert vSplit)
                              end)
                           else
                             (Array.update (newPartner, 3 * t1 + k1, 3 * t2 + k2);
                              Array.update (newPartner, 3 * t2 + k2, 3 * t1 + k1))
                       | _ :: _ :: _ =>
                           (* >2 faces on undirected edge: keep first opposite-dir pair if any,
                              and split one corner on all remaining faces. *)
                           (edgeConflict := true;
                            let
                              val keepPair = pickOppositePair items
                              fun isKept (t, k) =
                                case keepPair of
                                  SOME ((t1, k1), (t2, k2)) =>
                                    (t = t1 andalso k = k1) orelse (t = t2 andalso k = k2)
                                | NONE => false
                            in
                              List.app (fn (tx, kx, _) =>
                                if isKept (tx, kx) then ()
                                else
                                  let
                                    val cSplit = 3 * tx + kx
                                    val vSplit = Array.sub (fVerts, cSplit)
                                  in
                                    Array.update (fVerts, cSplit, allocSplitVert vSplit)
                                  end) items
                            end)
                       | _ => ());
                      syncOrFix (i + 1)
                    end
                val () = syncOrFix 0
              in
                if !edgeConflict then repairLoop (iter + 1)
                else
                  let
                    val curVCount = DynArray.length vOriginDyn
                    val vertCorners = Array.array (curVCount, [] : int list)
                    fun gatherVC c =
                      if c >= 3 * fCount then ()
                      else
                        let val v = Array.sub (fVerts, c)
                        in
                          Array.update (vertCorners, v, c :: Array.sub (vertCorners, v));
                          gatherVC (c + 1)
                        end
                    val () = gatherVC 0

                    (* Split disconnected fans around every vertex v iteratively *)
                    val cornerSeen = Array.array (3 * fCount, false)
                    val anyChanged = ref false
                    fun splitVert v =
                      if v >= curVCount then ()
                      else
                        let
                          val corners = List.rev (Array.sub (vertCorners, v))
                          fun walkFanIter (startC : int) : int list =
                            let
                              fun loop ([], acc) = acc
                                | loop (c :: stack, acc) =
                                    if Array.sub (cornerSeen, c) then loop (stack, acc)
                                    else
                                      let
                                        val () = Array.update (cornerSeen, c, true)
                                        val t = c div 3
                                        val kOut = c mod 3
                                        val kIn = (kOut + 2) mod 3
                                        val pOut = Array.sub (newPartner, 3 * t + kOut)
                                        val pIn = Array.sub (newPartner, 3 * t + kIn)
                                        val s1 =
                                          if pOut >= 0 then
                                            let
                                              val t2 = pOut div 3
                                              val k2 = pOut mod 3
                                              val c2 = 3 * t2 + ((k2 + 1) mod 3)
                                            in
                                              if Array.sub (fVerts, c2) = v andalso not (Array.sub (cornerSeen, c2)) then
                                                c2 :: stack
                                              else stack
                                            end
                                          else stack
                                        val s2 =
                                          if pIn >= 0 then
                                            let
                                              val t3 = pIn div 3
                                              val k3 = pIn mod 3
                                              val c3 = 3 * t3 + k3
                                            in
                                              if Array.sub (fVerts, c3) = v andalso not (Array.sub (cornerSeen, c3)) then
                                                c3 :: s1
                                              else s1
                                            end
                                          else s1
                                      in
                                        loop (s2, c :: acc)
                                      end
                            in
                              loop ([startC], [])
                            end
                          fun collectFans ([], fans) = List.rev fans
                            | collectFans (c :: rest, fans) =
                                if Array.sub (cornerSeen, c) then collectFans (rest, fans)
                                else collectFans (rest, walkFanIter c :: fans)
                          val fans = collectFans (corners, [])
                        in
                          case fans of
                            [] => ()
                          | [_] => ()
                          | _ :: extraFans =>
                              (anyChanged := true;
                               List.app (fn fan =>
                                 let val newV = allocSplitVert v
                                 in List.app (fn c => Array.update (fVerts, c, newV)) fan
                                 end) extraFans);
                          splitVert (v + 1)
                        end
                    val () = splitVert 0
                  in
                    if !anyChanged then repairLoop (iter + 1)
                    else ()
                  end
              end
          val () = repairLoop 0

          val finalVCount = DynArray.length vOriginDyn
          val finalPositions =
            RealVector.tabulate (3 * finalVCount, fn i => DynArray.sub (vPosDyn, i))
          val faceOffsets = Vector.tabulate (fCount + 1, fn i => 3 * i)
          val faceVertsVec = Array.vector fVerts
          val repairedMesh = buildFromPolys (finalPositions, finalVCount, faceOffsets, faceVertsVec)

          val nmEdgesSorted =
            ListSort.sort (fn ((a1, b1), (a2, b2)) =>
              case Int.compare (a1, a2) of
                EQUAL => Int.compare (b1, b2)
              | ord => ord) (DynArray.toList nmEdgesDyn)

          val nmVertsSorted =
            let
              fun gather (v, acc) =
                if v >= origVCount then List.rev acc
                else if Array.sub (nmVertFlags, v) then gather (v + 1, v :: acc)
                else gather (v + 1, acc)
            in
              gather (0, [])
            end
        in
          {
            mesh = repairedMesh,
            nonManifoldEdges = nmEdgesSorted,
            nonManifoldVertices = nmVertsSorted,
            flippedFaces = !flippedCount
          }
        end
    end

  (* ---- Export conversions ---- *)

  fun toPolyMesh (he : t) : PolyMesh.t =
    let
      val fc = faceCount he
    in
      if fc = 0 then
        PolyMesh.fromRaw {
          name = NONE,
          positions = #positions he,
          normals = NONE,
          texcoords = NONE,
          colors = NONE,
          faceOffsets = Vector.fromList [0],
          facePositions = Vector.fromList [],
          faceNormals = NONE,
          faceTexcoords = NONE,
          faceColors = NONE,
          faceMaterialIds = NONE,
          faceSmoothingGroups = NONE
        }
      else
        let
          val offs = Array.array (fc + 1, 0)
          val corners = DynArray.new (fc * 3, 0)
          val hOrig = #hOrig he
          val hNext = #hNext he
          val fEdge = #fEdge he
          fun walkF f =
            if f >= fc then ()
            else
              let
                val h0 = Vector.sub (fEdge, f)
                fun step h =
                  (DynArray.push (corners, Vector.sub (hOrig, h));
                   let val nxt = Vector.sub (hNext, h)
                   in if nxt = h0 then () else step nxt end)
              in
                Array.update (offs, f, DynArray.length corners);
                step h0;
                walkF (f + 1)
              end
          val () = walkF 0
          val () = Array.update (offs, fc, DynArray.length corners)
        in
          PolyMesh.fromRaw {
            name = NONE,
            positions = #positions he,
            normals = NONE,
            texcoords = NONE,
            colors = NONE,
            faceOffsets = Array.vector offs,
            facePositions = DynArray.toVector corners,
            faceNormals = NONE,
            faceTexcoords = NONE,
            faceColors = NONE,
            faceMaterialIds = NONE,
            faceSmoothingGroups = NONE
          }
        end
    end

  fun toMesh (he : t) : Mesh.t =
    let
      val fc = faceCount he
    in
      if fc = 0 then
        Mesh.fromRaw {
          name = NONE,
          positions = #positions he,
          indices = Vector.fromList [],
          normals = NONE,
          tangents = NONE,
          texcoords0 = NONE,
          texcoords1 = NONE,
          colors = NONE,
          joints = NONE,
          weights = NONE,
          materialIds = NONE,
          morphTargets = Vector.fromList [],
          customVertexAttrs = [],
          customFaceAttrs = []
        }
      else
        let
          val hOrig = #hOrig he
          val hNext = #hNext he
          val fEdge = #fEdge he
          fun allTriangles f =
            if f >= fc then true
            else
              let
                val h0 = Vector.sub (fEdge, f)
                val h1 = Vector.sub (hNext, h0)
                val h2 = Vector.sub (hNext, h1)
              in
                Vector.sub (hNext, h2) = h0 andalso allTriangles (f + 1)
              end
        in
          if allTriangles 0 then
            let
              val idxs = Array.array (3 * fc, 0)
              fun fill f =
                if f >= fc then ()
                else
                  let
                    val h0 = Vector.sub (fEdge, f)
                    val h1 = Vector.sub (hNext, h0)
                    val h2 = Vector.sub (hNext, h1)
                  in
                    Array.update (idxs, 3 * f, Vector.sub (hOrig, h0));
                    Array.update (idxs, 3 * f + 1, Vector.sub (hOrig, h1));
                    Array.update (idxs, 3 * f + 2, Vector.sub (hOrig, h2));
                    fill (f + 1)
                  end
              val () = fill 0
            in
              Mesh.fromRaw {
                name = NONE,
                positions = #positions he,
                indices = Array.vector idxs,
                normals = NONE,
                tangents = NONE,
                texcoords0 = NONE,
                texcoords1 = NONE,
                colors = NONE,
                joints = NONE,
                weights = NONE,
                materialIds = NONE,
                morphTargets = Vector.fromList [],
                customVertexAttrs = [],
                customFaceAttrs = []
              }
            end
          else
            PolyMesh.toMesh PolyMesh.Earcut (toPolyMesh he)
        end
    end

  (* ---- Link-condition-guarded Euler operators ---- *)

  fun isFaceTriangle (he : t, f : face_id) : bool =
    let
      val h0 = Vector.sub (#fEdge he, f)
      val hNext = #hNext he
      val h1 = Vector.sub (hNext, h0)
      val h2 = Vector.sub (hNext, h1)
    in
      Vector.sub (hNext, h2) = h0
    end

  fun hasEdgeBetween (he : t, u : vert_id, v : vert_id) : bool =
    List.exists (fn nb => nb = v) (vertexNeighbors (he, u))

  fun hasFaceWithVerts (he : t, vA : vert_id, vB : vert_id, vC : vert_id) : bool =
    List.exists (fn h =>
      let val f = Vector.sub (#hFace he, h)
      in
        if f < 0 then false
        else
          let
            val h1 = Vector.sub (#hNext he, h)
            val h2 = Vector.sub (#hNext he, h1)
            val x0 = Vector.sub (#hOrig he, h)
            val x1 = Vector.sub (#hOrig he, h1)
            val x2 = Vector.sub (#hOrig he, h2)
            fun has x = (x = x0 orelse x = x1 orelse x = x2)
          in
            Vector.sub (#hNext he, h2) = h andalso has vA andalso has vB andalso has vC
          end
      end) (vertexOutgoing (he, vA))

  fun canFlipEdge (he : t, e : edge_id) : bool =
    let
      val () = checkEdge (he, e)
      val h0 = 2 * e
      val h1 = 2 * e + 1
      val f0 = Vector.sub (#hFace he, h0)
      val f1 = Vector.sub (#hFace he, h1)
    in
      if f0 < 0 orelse f1 < 0 orelse f0 = f1 then false
      else if not (isFaceTriangle (he, f0)) orelse not (isFaceTriangle (he, f1)) then false
      else
        let
          val w0 = Vector.sub (#hOrig he, Vector.sub (#hPrev he, h0))
          val w1 = Vector.sub (#hOrig he, Vector.sub (#hPrev he, h1))
        in
          w0 <> w1 andalso not (hasEdgeBetween (he, w0, w1))
        end
    end

  fun flipEdge (he : t, e : edge_id) : t =
    if not (canFlipEdge (he, e)) then
      MeshError.fail (MeshError.Topology, "HALFEDGE_FLIP_INVALID",
        "cannot flip edge " ^ Int.toString e ^ ": violates manifold/triangle/chord condition")
    else
      let
        val h0 = 2 * e
        val h1 = 2 * e + 1
        val hOrig = Array.tabulate (halfEdgeCount he, fn i => Vector.sub (#hOrig he, i))
        val hNext = Array.tabulate (halfEdgeCount he, fn i => Vector.sub (#hNext he, i))
        val hPrev = Array.tabulate (halfEdgeCount he, fn i => Vector.sub (#hPrev he, i))
        val hFace = Array.tabulate (halfEdgeCount he, fn i => Vector.sub (#hFace he, i))
        val fEdge = Array.tabulate (faceCount he, fn i => Vector.sub (#fEdge he, i))
        val vOut = Array.tabulate (vertexCount he, fn i => Vector.sub (#vOut he, i))

        val f0 = Array.sub (hFace, h0)
        val f1 = Array.sub (hFace, h1)
        val u = Array.sub (hOrig, h0)
        val v = Array.sub (hOrig, h1)
        val h0n = Array.sub (hNext, h0)
        val h0p = Array.sub (hPrev, h0)
        val h1n = Array.sub (hNext, h1)
        val h1p = Array.sub (hPrev, h1)
        val w0 = Array.sub (hOrig, h0p)
        val w1 = Array.sub (hOrig, h1p)
      in
        (* f0 = (w0, w1, v): h0 -> h1p -> h0n *)
        Array.update (hOrig, h0, w0);
        Array.update (hNext, h0, h1p);
        Array.update (hPrev, h0, h0n);
        Array.update (hFace, h0, f0);

        Array.update (hNext, h1p, h0n);
        Array.update (hPrev, h1p, h0);
        Array.update (hFace, h1p, f0);

        Array.update (hNext, h0n, h0);
        Array.update (hPrev, h0n, h1p);
        Array.update (hFace, h0n, f0);

        (* f1 = (w1, w0, u): h1 -> h0p -> h1n *)
        Array.update (hOrig, h1, w1);
        Array.update (hNext, h1, h0p);
        Array.update (hPrev, h1, h1n);
        Array.update (hFace, h1, f1);

        Array.update (hNext, h0p, h1n);
        Array.update (hPrev, h0p, h1);
        Array.update (hFace, h0p, f1);

        Array.update (hNext, h1n, h1);
        Array.update (hPrev, h1n, h0p);
        Array.update (hFace, h1n, f1);

        Array.update (fEdge, f0, h0);
        Array.update (fEdge, f1, h1);

        if Array.sub (vOut, u) = h0 then Array.update (vOut, u, h1n) else ();
        if Array.sub (vOut, v) = h1 then Array.update (vOut, v, h0n) else ();

        {
          positions = #positions he,
          vOut = Array.vector vOut,
          hOrig = Array.vector hOrig,
          hNext = Array.vector hNext,
          hPrev = Array.vector hPrev,
          hFace = Array.vector hFace,
          fEdge = Array.vector fEdge
        }
      end

  fun splitEdge (he : t, e : edge_id, pos : Geom3d.point3) : t * vert_id =
    let
      val () = checkEdge (he, e)
      val () = checkPointFinite ("HALFEDGE_SPLITEDGE_NONFINITE", pos)
      val vc = vertexCount he
      val ec = edgeCount he
      val hc = halfEdgeCount he
      val fc = faceCount he
      val h0Raw = 2 * e
      val h1Raw = 2 * e + 1
      val f0Raw = Vector.sub (#hFace he, h0Raw)
      val f1Raw = Vector.sub (#hFace he, h1Raw)
    in
      if f0Raw < 0 andalso f1Raw < 0 then
        MeshError.fail (MeshError.Topology, "HALFEDGE_WIRE_EDGE",
          "cannot split wire edge with no adjacent faces")
      else if f0Raw >= 0 andalso f1Raw >= 0 then
        (* Interior edge split *)
        if not (isFaceTriangle (he, f0Raw)) orelse not (isFaceTriangle (he, f1Raw)) then
          MeshError.fail (MeshError.Topology, "HALFEDGE_NON_TRIANGLE",
            "splitEdge requires adjacent faces to be triangles")
        else
          let
            val h0 = h0Raw
            val h1 = h1Raw
            val f0 = f0Raw
            val f1 = f1Raw
            val newV = vc
            val vc' = vc + 1
            val ec' = ec + 3
            val hc' = 2 * ec'
            val fc' = fc + 2

            val newPs = RealVector.tabulate (3 * vc', fn i =>
              if i < 3 * vc then RealVector.sub (#positions he, i)
              else if i = 3 * vc then #x pos
              else if i = 3 * vc + 1 then #y pos
              else #z pos)
            val vOut = Array.tabulate (vc', fn i => if i < vc then Vector.sub (#vOut he, i) else ~1)
            val hOrig = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hOrig he, i) else 0)
            val hNext = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hNext he, i) else 0)
            val hPrev = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hPrev he, i) else 0)
            val hFace = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hFace he, i) else ~1)
            val fEdge = Array.tabulate (fc', fn i => if i < fc then Vector.sub (#fEdge he, i) else 0)

            val u = Array.sub (hOrig, h0)
            val v = Array.sub (hOrig, h1)
            val h0n = Array.sub (hNext, h0)
            val h0p = Array.sub (hPrev, h0)
            val h1n = Array.sub (hNext, h1)
            val h1p = Array.sub (hPrev, h1)
            val w0 = Array.sub (hOrig, h0p)
            val w1 = Array.sub (hOrig, h1p)

            val ha = 2 * ec       (* newV -> v *)
            val hb = 2 * ec + 1   (* v -> newV *)
            val hcs = 2 * (ec + 1)     (* newV -> w0 *)
            val hd = 2 * (ec + 1) + 1  (* w0 -> newV *)
            val hes = 2 * (ec + 2)     (* newV -> w1 *)
            val hf = 2 * (ec + 2) + 1  (* w1 -> newV *)
            val f2 = fc
            val f3 = fc + 1

            fun setTri (f, a, b, c) =
              (Array.update (hNext, a, b); Array.update (hPrev, a, c); Array.update (hFace, a, f);
               Array.update (hNext, b, c); Array.update (hPrev, b, a); Array.update (hFace, b, f);
               Array.update (hNext, c, a); Array.update (hPrev, c, b); Array.update (hFace, c, f);
               Array.update (fEdge, f, a))
          in
            Array.update (hOrig, h0, u);
            Array.update (hOrig, h1, newV);
            Array.update (hOrig, ha, newV);
            Array.update (hOrig, hb, v);
            Array.update (hOrig, hcs, newV);
            Array.update (hOrig, hd, w0);
            Array.update (hOrig, hes, newV);
            Array.update (hOrig, hf, w1);

            setTri (f0, h0, hcs, h0p);
            setTri (f2, ha, h0n, hd);
            setTri (f1, h1, h1n, hf);
            setTri (f3, hb, hes, h1p);

            Array.update (vOut, newV, ha);
            if Array.sub (vOut, v) = h1 then Array.update (vOut, v, hb) else ();

            ({
              positions = newPs,
              vOut = Array.vector vOut,
              hOrig = Array.vector hOrig,
              hNext = Array.vector hNext,
              hPrev = Array.vector hPrev,
              hFace = Array.vector hFace,
              fEdge = Array.vector fEdge
            }, newV)
          end
      else
        (* Boundary edge split *)
        let
          val (h0, h1, f0) =
            if f0Raw >= 0 then (h0Raw, h1Raw, f0Raw) else (h1Raw, h0Raw, f1Raw)
        in
          if not (isFaceTriangle (he, f0)) then
            MeshError.fail (MeshError.Topology, "HALFEDGE_NON_TRIANGLE",
              "splitEdge requires adjacent face to be a triangle")
          else
            let
              val newV = vc
              val vc' = vc + 1
              val ec' = ec + 2
              val hc' = 2 * ec'
              val fc' = fc + 1

              val newPs = RealVector.tabulate (3 * vc', fn i =>
                if i < 3 * vc then RealVector.sub (#positions he, i)
                else if i = 3 * vc then #x pos
                else if i = 3 * vc + 1 then #y pos
                else #z pos)
              val vOut = Array.tabulate (vc', fn i => if i < vc then Vector.sub (#vOut he, i) else ~1)
              val hOrig = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hOrig he, i) else 0)
              val hNext = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hNext he, i) else 0)
              val hPrev = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hPrev he, i) else 0)
              val hFace = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hFace he, i) else ~1)
              val fEdge = Array.tabulate (fc', fn i => if i < fc then Vector.sub (#fEdge he, i) else 0)

              val u = Array.sub (hOrig, h0)
              val v = Array.sub (hOrig, h1)
              val h0n = Array.sub (hNext, h0)
              val h0p = Array.sub (hPrev, h0)
              val w0 = Array.sub (hOrig, h0p)
              val bNext = Array.sub (hNext, h1)
              val bPrev = Array.sub (hPrev, h1)

              val ha = 2 * ec          (* newV -> v, interior f2 *)
              val hb = 2 * ec + 1      (* v -> newV, boundary *)
              val hcs = 2 * (ec + 1)   (* newV -> w0, interior f0 *)
              val hd = 2 * (ec + 1) + 1 (* w0 -> newV, interior f2 *)
              val f2 = fc

              fun setTri (f, a, b, c) =
                (Array.update (hNext, a, b); Array.update (hPrev, a, c); Array.update (hFace, a, f);
                 Array.update (hNext, b, c); Array.update (hPrev, b, a); Array.update (hFace, b, f);
                 Array.update (hNext, c, a); Array.update (hPrev, c, b); Array.update (hFace, c, f);
                 Array.update (fEdge, f, a))
            in
              Array.update (hOrig, h0, u);
              Array.update (hOrig, h1, newV);
              Array.update (hOrig, ha, newV);
              Array.update (hOrig, hb, v);
              Array.update (hOrig, hcs, newV);
              Array.update (hOrig, hd, w0);

              setTri (f0, h0, hcs, h0p);
              setTri (f2, ha, h0n, hd);

              (* Boundary loop: bPrev -> hb -> h1 -> bNext *)
              Array.update (hNext, bPrev, hb);
              Array.update (hPrev, hb, bPrev);
              Array.update (hNext, hb, h1);
              Array.update (hPrev, h1, hb);
              Array.update (hNext, h1, bNext);
              Array.update (hPrev, bNext, h1);
              Array.update (hFace, hb, ~1);
              Array.update (hFace, h1, ~1);

              Array.update (vOut, newV, h1);
              if Array.sub (vOut, v) = h1 then Array.update (vOut, v, hb) else ();

              ({
                positions = newPs,
                vOut = Array.vector vOut,
                hOrig = Array.vector hOrig,
                hNext = Array.vector hNext,
                hPrev = Array.vector hPrev,
                hFace = Array.vector hFace,
                fEdge = Array.vector fEdge
              }, newV)
            end
        end
    end

  fun canCollapseEdge (he : t, e : edge_id) : bool =
    let
      val () = checkEdge (he, e)
      val h0Raw = 2 * e
      val h1Raw = 2 * e + 1
      val f0Raw = Vector.sub (#hFace he, h0Raw)
      val f1Raw = Vector.sub (#hFace he, h1Raw)
      fun sharesOtherFace (u, v, skip0, skip1) =
        let
          val fU = vertexFaces (he, u)
          val fV = vertexFaces (he, v)
        in
          List.exists (fn fu =>
            fu <> skip0 andalso fu <> skip1
            andalso List.exists (fn fv => fv = fu) fV) fU
        end
    in
      if f0Raw < 0 andalso f1Raw < 0 then false
      else if f0Raw >= 0 andalso f1Raw >= 0 then
        (* Interior edge *)
        if f0Raw = f1Raw orelse not (isFaceTriangle (he, f0Raw)) orelse not (isFaceTriangle (he, f1Raw)) then
          false
        else
          let
            val u = Vector.sub (#hOrig he, h0Raw)
            val v = Vector.sub (#hOrig he, h1Raw)
          in
            if isBoundaryVertex (he, u) andalso isBoundaryVertex (he, v) then false
            else
              let
                val w0 = Vector.sub (#hOrig he, Vector.sub (#hPrev he, h0Raw))
                val w1 = Vector.sub (#hOrig he, Vector.sub (#hPrev he, h1Raw))
                val nU = vertexNeighbors (he, u)
                val nV = vertexNeighbors (he, v)
                val common = List.filter (fn x => List.exists (fn y => x = y) nV) nU
              in
                if w0 = w1 orelse List.length common <> 2 then false
                else if sharesOtherFace (u, v, f0Raw, f1Raw) then false
                else if hasFaceWithVerts (he, u, w0, w1) andalso hasFaceWithVerts (he, v, w0, w1) then
                  false
                else true
              end
          end
      else
        (* Boundary edge *)
        let
          val (h0, h1, f0) = if f0Raw >= 0 then (h0Raw, h1Raw, f0Raw) else (h1Raw, h0Raw, f1Raw)
        in
          if not (isFaceTriangle (he, f0)) then false
          else
            let
              val u = Vector.sub (#hOrig he, h0)
              val v = Vector.sub (#hOrig he, h1)
              val h0n = Vector.sub (#hNext he, h0)
              val h0p = Vector.sub (#hPrev he, h0)
              val nU = vertexNeighbors (he, u)
              val nV = vertexNeighbors (he, v)
              val common = List.filter (fn x => List.exists (fn y => x = y) nV) nU
              val e_uw0 = edgeId h0p
              val e_vw0 = edgeId h0n
            in
              List.length common = 1
              andalso not (sharesOtherFace (u, v, f0, ~1))
              andalso not (isBoundaryEdge (he, e_uw0) andalso isBoundaryEdge (he, e_vw0))
            end
        end
    end

  fun collapseEdge (he : t, e : edge_id, newPos : Geom3d.point3) : t * vert_id =
    let
      val () = checkEdge (he, e)
      val () = checkPointFinite ("HALFEDGE_COLLAPSE_NONFINITE", newPos)
    in
      if not (canCollapseEdge (he, e)) then
        MeshError.fail (MeshError.Topology, "HALFEDGE_COLLAPSE_LINK",
          "cannot collapse edge " ^ Int.toString e ^ ": violates manifold link condition")
      else
        let
          val vc = vertexCount he
          val ec = edgeCount he
          val hc = halfEdgeCount he
          val fc = faceCount he

          val posArr = Array.tabulate (3 * vc, fn i => RealVector.sub (#positions he, i))
          val hOrig = Array.tabulate (hc, fn i => Vector.sub (#hOrig he, i))
          val hNext = Array.tabulate (hc, fn i => Vector.sub (#hNext he, i))
          val hPrev = Array.tabulate (hc, fn i => Vector.sub (#hPrev he, i))
          val hFace = Array.tabulate (hc, fn i => Vector.sub (#hFace he, i))
          val fEdge = Array.tabulate (fc, fn i => Vector.sub (#fEdge he, i))

          val delV = Array.array (vc, false)
          val delE = Array.array (ec, false)
          val delF = Array.array (fc, false)

          val h0Raw = 2 * e
          val h1Raw = 2 * e + 1
          val f0Raw = Array.sub (hFace, h0Raw)
          val f1Raw = Array.sub (hFace, h1Raw)

          fun moveHalfEdge (srcH, dstSlot) =
            let
              val sOrig = Array.sub (hOrig, srcH)
              val sNext = Array.sub (hNext, srcH)
              val sPrev = Array.sub (hPrev, srcH)
              val sFace = Array.sub (hFace, srcH)
            in
              Array.update (hOrig, dstSlot, sOrig);
              Array.update (hNext, dstSlot, sNext);
              Array.update (hPrev, dstSlot, sPrev);
              Array.update (hFace, dstSlot, sFace);
              Array.update (hNext, sPrev, dstSlot);
              Array.update (hPrev, sNext, dstSlot);
              if sFace >= 0 andalso Array.sub (fEdge, sFace) = srcH then
                Array.update (fEdge, sFace, dstSlot)
              else ()
            end

          val keepU =
            if f0Raw >= 0 andalso f1Raw >= 0 then
              (* Interior collapse: merge v into u *)
              let
                val h0 = h0Raw
                val h1 = h1Raw
                val f0 = f0Raw
                val f1 = f1Raw
                val u = Array.sub (hOrig, h0)
                val v = Array.sub (hOrig, h1)
                val h0n = Array.sub (hNext, h0)
                val h0p = Array.sub (hPrev, h0)
                val h1n = Array.sub (hNext, h1)
                val h1p = Array.sub (hPrev, h1)
                val t_vw0 = twinId h0n
                val t_vw1 = twinId h1p
              in
                moveHalfEdge (t_vw0, h0p);
                moveHalfEdge (t_vw1, h1n);
                Array.update (delV, v, true);
                Array.update (delF, f0, true);
                Array.update (delF, f1, true);
                Array.update (delE, e, true);
                Array.update (delE, edgeId h0n, true);
                Array.update (delE, edgeId h1p, true);
                (u, v)
              end
            else
              (* Boundary collapse *)
              let
                val (h0, h1, f0) =
                  if f0Raw >= 0 then (h0Raw, h1Raw, f0Raw) else (h1Raw, h0Raw, f1Raw)
                val u = Array.sub (hOrig, h0)
                val v = Array.sub (hOrig, h1)
                val h0n = Array.sub (hNext, h0)
                val h0p = Array.sub (hPrev, h0)
                val t_vw0 = twinId h0n
                val bPrev = Array.sub (hPrev, h1)
                val bNext = Array.sub (hNext, h1)
              in
                (* Splice h1 out of boundary loop before moving t_vw0 *)
                Array.update (hNext, bPrev, bNext);
                Array.update (hPrev, bNext, bPrev);
                moveHalfEdge (t_vw0, h0p);
                Array.update (delV, v, true);
                Array.update (delF, f0, true);
                Array.update (delE, e, true);
                Array.update (delE, edgeId h0n, true);
                (u, v)
              end

          val (uKeep, vDel) = keepU
          val () =
            (Array.update (posArr, 3 * uKeep, #x newPos);
             Array.update (posArr, 3 * uKeep + 1, #y newPos);
             Array.update (posArr, 3 * uKeep + 2, #z newPos))

          (* Reassign remaining orig = vDel to uKeep *)
          fun reassignOrig h =
            if h >= hc then ()
            else
              (if not (Array.sub (delE, edgeId h)) andalso Array.sub (hOrig, h) = vDel then
                 Array.update (hOrig, h, uKeep)
               else ();
               reassignOrig (h + 1))
          val () = reassignOrig 0

          (* Build compaction maps *)
          val vMap = Array.array (vc, ~1)
          val vc' =
            let
              fun loop (v, nxt) =
                if v >= vc then nxt
                else if Array.sub (delV, v) then loop (v + 1, nxt)
                else (Array.update (vMap, v, nxt); loop (v + 1, nxt + 1))
            in
              loop (0, 0)
            end

          val eMap = Array.array (ec, ~1)
          val ec' =
            let
              fun loop (ei, nxt) =
                if ei >= ec then nxt
                else if Array.sub (delE, ei) then loop (ei + 1, nxt)
                else (Array.update (eMap, ei, nxt); loop (ei + 1, nxt + 1))
            in
              loop (0, 0)
            end

          val fMap = Array.array (fc, ~1)
          val fc' =
            let
              fun loop (f, nxt) =
                if f >= fc then nxt
                else if Array.sub (delF, f) then loop (f + 1, nxt)
                else (Array.update (fMap, f, nxt); loop (f + 1, nxt + 1))
            in
              loop (0, 0)
            end

          fun mapH h =
            let val en = Array.sub (eMap, edgeId h)
            in 2 * en + (h mod 2) end

          val hc' = 2 * ec'
          val newPsArr = Array.array (3 * vc', 0.0)
          val () =
            let
              fun loop v =
                if v >= vc then ()
                else
                  let val vn = Array.sub (vMap, v)
                  in
                    if vn >= 0 then
                      (Array.update (newPsArr, 3 * vn, Array.sub (posArr, 3 * v));
                       Array.update (newPsArr, 3 * vn + 1, Array.sub (posArr, 3 * v + 1));
                       Array.update (newPsArr, 3 * vn + 2, Array.sub (posArr, 3 * v + 2)))
                    else ();
                    loop (v + 1)
                  end
            in
              loop 0
            end
          val newPositions = RealVector.tabulate (3 * vc', fn i => Array.sub (newPsArr, i))

          val newHOrig = Array.array (hc', 0)
          val newHNext = Array.array (hc', 0)
          val newHPrev = Array.array (hc', 0)
          val newHFace = Array.array (hc', ~1)
          val newVOut = Array.array (vc', ~1)
          val newFEdge = Array.array (fc', 0)

          val () =
            let
              fun loop h =
                if h >= hc then ()
                else if Array.sub (delE, edgeId h) then loop (h + 1)
                else
                  let
                    val hn = mapH h
                    val vo = Array.sub (vMap, Array.sub (hOrig, h))
                    val fOld = Array.sub (hFace, h)
                    val fnNew = if fOld < 0 then ~1 else Array.sub (fMap, fOld)
                  in
                    Array.update (newHOrig, hn, vo);
                    Array.update (newHNext, hn, mapH (Array.sub (hNext, h)));
                    Array.update (newHPrev, hn, mapH (Array.sub (hPrev, h)));
                    Array.update (newHFace, hn, fnNew);
                    if fnNew >= 0 then
                      (if Array.sub (newVOut, vo) < 0 then Array.update (newVOut, vo, hn) else ())
                    else
                      Array.update (newVOut, vo, hn);
                    loop (h + 1)
                  end
            in
              loop 0
            end

          val () =
            let
              fun loop f =
                if f >= fc then ()
                else
                  let val fnNew = Array.sub (fMap, f)
                  in
                    if fnNew >= 0 then
                      Array.update (newFEdge, fnNew, mapH (Array.sub (fEdge, f)))
                    else ();
                    loop (f + 1)
                  end
            in
              loop 0
            end

          val keptVert = Array.sub (vMap, uKeep)
        in
          ({
            positions = newPositions,
            vOut = Array.vector newVOut,
            hOrig = Array.vector newHOrig,
            hNext = Array.vector newHNext,
            hPrev = Array.vector newHPrev,
            hFace = Array.vector newHFace,
            fEdge = Array.vector newFEdge
          }, keptVert)
        end
    end

  fun splitFace (he : t, f : face_id, pos : Geom3d.point3) : t * vert_id =
    let
      val () = checkFace (he, f)
      val () = checkPointFinite ("HALFEDGE_SPLITFACE_NONFINITE", pos)
      val fHes = faceHalfEdges (he, f)
      val k = List.length fHes
      val vc = vertexCount he
      val ec = edgeCount he
      val hc = halfEdgeCount he
      val fc = faceCount he

      val newV = vc
      val vc' = vc + 1
      val ec' = ec + k
      val hc' = 2 * ec'
      val fc' = fc + k - 1

      val newPs = RealVector.tabulate (3 * vc', fn i =>
        if i < 3 * vc then RealVector.sub (#positions he, i)
        else if i = 3 * vc then #x pos
        else if i = 3 * vc + 1 then #y pos
        else #z pos)
      val vOut = Array.tabulate (vc', fn i => if i < vc then Vector.sub (#vOut he, i) else ~1)
      val hOrig = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hOrig he, i) else 0)
      val hNext = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hNext he, i) else 0)
      val hPrev = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hPrev he, i) else 0)
      val hFace = Array.tabulate (hc', fn i => if i < hc then Vector.sub (#hFace he, i) else ~1)
      val fEdge = Array.tabulate (fc', fn i => if i < fc then Vector.sub (#fEdge he, i) else 0)

      val fHeVec = Vector.fromList fHes
      fun inH i = 2 * (ec + i)
      fun outH i = 2 * (ec + i) + 1

      fun wire i =
        if i >= k then ()
        else
          let
            val hi = Vector.sub (fHeVec, i)
            val vi = Array.sub (hOrig, hi)
            val iNxt = if i + 1 = k then 0 else i + 1
            val fi = if i = 0 then f else fc + i - 1
            val hIn = inH i
            val hOutNext = outH iNxt
          in
            Array.update (hOrig, hIn, newV);
            Array.update (hOrig, outH i, vi);

            Array.update (hNext, hIn, hi);
            Array.update (hPrev, hIn, hOutNext);
            Array.update (hFace, hIn, fi);

            Array.update (hNext, hi, hOutNext);
            Array.update (hPrev, hi, hIn);
            Array.update (hFace, hi, fi);

            Array.update (hNext, hOutNext, hIn);
            Array.update (hPrev, hOutNext, hi);
            Array.update (hFace, hOutNext, fi);

            Array.update (fEdge, fi, hi);
            wire (i + 1)
          end
      val () = wire 0
      val () = Array.update (vOut, newV, inH 0)
    in
      ({
        positions = newPs,
        vOut = Array.vector vOut,
        hOrig = Array.vector hOrig,
        hNext = Array.vector hNext,
        hPrev = Array.vector hPrev,
        hFace = Array.vector hFace,
        fEdge = Array.vector fEdge
      }, newV)
    end
end
