(* Bidirectional bridge between GFA 1.0/1.1/2.0 sequence/pangenome graphs
   (BioGfa.graph) and Rune's general graph library (lib/graph Graph.t and
   GraphCsr.t), plus bidirected bubble/superbubble detection, tip pruning,
   and shortest-walk queries. *)

(* Implements: BIO_GRAPH_GFA *)
structure BioGraphGfa :> BIO_GRAPH_GFA =
struct
  (* ---- Types ---- *)

  type vertex_label = {
    segmentName : string,
    orient : BioGfa.orient,
    length : Int64.int
  }

  type edge_label = {
    overlap : BioSam.cigar_op list,
    overlapLen : Int64.int
  }

  type superbubble = {
    source : BioGfa.oriented_seg,
    sink : BioGfa.oriented_seg,
    interior : BioGfa.oriented_seg list
  }

  val zero64 : Int64.int = Int64.fromInt 0

  (* ---- Error Handling & Utilities ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | GraphError.GraphError {code, message} =>
        let
          val bioKind =
            case code of
              GraphError.LimitExceeded => BioError.LimitExceeded
            | GraphError.BudgetExceeded => BioError.LimitExceeded
            | GraphError.InvalidArgument => BioError.InvalidArgument
            | _ => BioError.Format
        in
          failBio (bioKind, "GRAPH_" ^ GraphError.codeToString code, message)
        end
    | Overflow => failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in GFA graph")
    | Subscript => failBio (BioError.Format, "SUBSCRIPT", "out-of-bounds index in GFA graph")
    | Size => failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation size exceeded in GFA graph")
    | _ => raise exn

  fun flipOrient (BioGfa.Fwd) = BioGfa.Rev
    | flipOrient (BioGfa.Rev) = BioGfa.Fwd

  fun orientChar (BioGfa.Fwd) = #"+"
    | orientChar (BioGfa.Rev) = #"-"

  fun orientOrd (BioGfa.Fwd, BioGfa.Fwd) = EQUAL
    | orientOrd (BioGfa.Fwd, BioGfa.Rev) = LESS
    | orientOrd (BioGfa.Rev, BioGfa.Fwd) = GREATER
    | orientOrd (BioGfa.Rev, BioGfa.Rev) = EQUAL

  fun compareOriented ((s1, o1) : BioGfa.oriented_seg,
                       (s2, o2) : BioGfa.oriented_seg) : order =
    case String.compare (s1, s2) of
      EQUAL => orientOrd (o1, o2)
    | ord => ord

  fun segLenOf (seg : BioGfa.segment) : Int64.int =
    case #length seg of
      SOME l =>
        if Int64.< (l, zero64) then
          failBio (BioError.Coordinate, "NEGATIVE_SEGMENT_LENGTH",
                   "segment '" ^ #name seg ^ "' has negative length")
        else l
    | NONE =>
        (case #seq seg of
           SOME s => Int64.fromInt (BioSeq.length s)
         | NONE => zero64)

  fun flipCigarOp (BioSam.Ins n) = BioSam.Del n
    | flipCigarOp (BioSam.Del n) = BioSam.Ins n
    | flipCigarOp opVal = opVal

  fun flipCigar (ops : BioSam.cigar_op list) : BioSam.cigar_op list =
    List.rev (List.map flipCigarOp ops)

  fun realFromInt64 (x : Int64.int) : real =
    Real.fromLargeInt (Int64.toLarge x)

  (* ---- Graph Construction ---- *)

  fun buildIndexAndVertices (g : BioGfa.graph) : int StringMap.map * vertex_label vector =
    let
      val segs = #segments g
      val nSegs = Vector.length segs
      val mapRef = ref StringMap.empty
      val verts = DynArray.new (Int.max (1, 2 * nSegs), {
        segmentName = "", orient = BioGfa.Fwd, length = zero64
      })
      fun addSeg (i : int) : unit =
        if i >= nSegs then ()
        else
          let
            val seg = Vector.sub (segs, i)
            val nm = #name seg
            val () =
              if nm = "" then
                failBio (BioError.Format, "EMPTY_SEGMENT_NAME", "GFA segment name must not be empty")
              else if StringMap.member (!mapRef, nm) then
                failBio (BioError.Format, "DUPLICATE_SEGMENT_NAME",
                         "duplicate GFA segment '" ^ nm ^ "'")
              else ()
            val len = segLenOf seg
          in
            mapRef := StringMap.insert (!mapRef, nm, i);
            DynArray.push (verts, {segmentName = nm, orient = BioGfa.Fwd, length = len});
            DynArray.push (verts, {segmentName = nm, orient = BioGfa.Rev, length = len});
            addSeg (i + 1)
          end
      val () = addSeg 0
    in
      (!mapRef, DynArray.toVector verts)
    end

  fun vertexIdOf (segMap : int StringMap.map, (nm, ornt) : BioGfa.oriented_seg) : int =
    case StringMap.find (segMap, nm) of
      NONE =>
        failBio (BioError.Format, "UNKNOWN_GFA_SEGMENT",
                 "GFA link/edge references unknown segment '" ^ nm ^ "'")
    | SOME idx =>
        case ornt of
          BioGfa.Fwd => 2 * idx
        | BioGfa.Rev => 2 * idx + 1

  fun collectDirectedEdges (g : BioGfa.graph, segMap : int StringMap.map)
      : (int * int * edge_label) list =
    let
      val edgesRev = ref ([] : (int * int * edge_label) list)
      val () = Vector.app (fn (l : BioGfa.link) =>
        let
          val u = vertexIdOf (segMap, (#fromSeg l, #fromOrient l))
          val v = vertexIdOf (segMap, (#toSeg l, #toOrient l))
          val ov = #overlap l
          val ovRef = BioSam.cigarRefLength ov
          val ovQry = Int64.fromInt (BioSam.cigarQueryLength ov)
          (* On directed edge u -> v, `ovQry` is the overlap consumed on target v;
             on reverse dual v- -> u-, `ovRef` is the overlap consumed on target u-. *)
          val () = edgesRev := (u, v, {overlap = ov, overlapLen = ovQry}) :: !edgesRev
          val uDual = vertexIdOf (segMap, (#toSeg l, flipOrient (#toOrient l)))
          val vDual = vertexIdOf (segMap, (#fromSeg l, flipOrient (#fromOrient l)))
        in
          if uDual <> u orelse vDual <> v then
            let
              val revOv = flipCigar ov
            in
              edgesRev := (uDual, vDual, {overlap = revOv, overlapLen = ovRef}) :: !edgesRev
            end
          else ()
        end) (#links g)
      val () =
        if Vector.length (#links g) = 0 andalso Vector.length (#edges2 g) > 0 then
          Vector.app (fn (e : BioGfa.gfa2_edge) =>
            let
              val u = vertexIdOf (segMap, #sid1 e)
              val v = vertexIdOf (segMap, #sid2 e)
              val ov1 = Int64.max (zero64, Int64.- (#end1 e, #beg1 e))
              val ov2 = Int64.max (zero64, Int64.- (#end2 e, #beg2 e))
              val (nm1, o1) = #sid1 e
              val (nm2, o2) = #sid2 e
              val uDual = vertexIdOf (segMap, (nm2, flipOrient o2))
              val vDual = vertexIdOf (segMap, (nm1, flipOrient o1))
            in
              edgesRev := (u, v, {overlap = [], overlapLen = ov2}) :: !edgesRev;
              if uDual <> u orelse vDual <> v then
                edgesRev := (uDual, vDual, {overlap = [], overlapLen = ov1}) :: !edgesRev
              else ()
            end) (#edges2 g)
        else ()
    in
      List.rev (!edgesRev)
    end

  fun toDirectedGraph (g : BioGfa.graph) : (vertex_label, edge_label) Graph.t =
    let
      val (segMap, verts) = buildIndexAndVertices g
      val nodes = Vector.foldr op:: [] verts
      val edges = collectDirectedEdges (g, segMap)
    in
      Graph.fromEdges GraphCsr.Directed {nodes = nodes, edges = edges}
    end
    handle exn => wrapExn exn

  fun toCsr (g : BioGfa.graph) : {csr : GraphCsr.t, vertices : vertex_label vector} =
    let
      val (segMap, verts) = buildIndexAndVertices g
      val edges = collectDirectedEdges (g, segMap)
      val nVerts = Vector.length verts
      val csrEdges = List.map (fn (u, v, elbl : edge_label) =>
        let
          val vLen = #length (Vector.sub (verts, v))
          val net = Int64.max (zero64, Int64.- (vLen, #overlapLen elbl))
        in
          {src = u, dst = v, weight = realFromInt64 net, directed = true}
        end) edges
      val csr = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = nVerts,
        edges = csrEdges
      }
    in
      {csr = csr, vertices = verts}
    end
    handle exn => wrapExn exn

  fun fromDirectedGraph {version : BioGfa.version, seqs : (string * BioSeq.seq) list}
                        (gr : (vertex_label, edge_label) Graph.t) : BioGfa.graph =
    let
      val seqMap =
        List.foldl (fn ((nm, sq), m) => StringMap.insert (m, nm, sq)) StringMap.empty seqs
      val segOrderRev = ref ([] : string list)
      val segLenMap = ref (StringMap.empty : Int64.int StringMap.map)
      val () = Graph.foldNodes (fn (_, lbl : vertex_label, ()) =>
        let
          val nm = #segmentName lbl
          val len = #length lbl
        in
          if nm = "" then
            failBio (BioError.Format, "EMPTY_SEGMENT_NAME", "vertex segmentName must not be empty")
          else if Int64.< (len, zero64) then
            failBio (BioError.Coordinate, "NEGATIVE_SEGMENT_LENGTH",
                     "vertex '" ^ nm ^ "' has negative length")
          else
            case StringMap.find (!segLenMap, nm) of
              NONE =>
                (segOrderRev := nm :: !segOrderRev;
                 segLenMap := StringMap.insert (!segLenMap, nm, len))
            | SOME prev =>
                if prev <> len then
                  if Int64.> (prev, zero64) andalso Int64.> (len, zero64) then
                    failBio (BioError.Format, "SEGMENT_LENGTH_MISMATCH",
                             "conflicting lengths for segment '" ^ nm ^ "' across orientations")
                  else
                    segLenMap := StringMap.insert (!segLenMap, nm, Int64.max (prev, len))
                else ()
        end) () gr
      val segments =
        Vector.fromList (List.map (fn nm =>
          let
            val seqOpt = StringMap.find (seqMap, nm)
            val lenVal =
              case StringMap.find (!segLenMap, nm) of
                SOME l => l
              | NONE => zero64
            val lenOpt =
              case seqOpt of
                SOME s =>
                  let val slen = Int64.fromInt (BioSeq.length s) in
                    if Int64.> (lenVal, zero64) andalso lenVal <> slen then
                      failBio (BioError.Format, "SEGMENT_LENGTH_MISMATCH",
                               "vertex length for '" ^ nm ^ "' disagrees with provided sequence")
                    else SOME slen
                  end
              | NONE => if Int64.> (lenVal, zero64) then SOME lenVal else NONE
          in
            {name = nm, length = lenOpt, seq = seqOpt, tags = []}
          end) (List.rev (!segOrderRev)))

      fun linkKey (s1 : string, o1 : BioGfa.orient, s2 : string, o2 : BioGfa.orient) : string =
        s1 ^ "\000" ^ String.str (orientChar o1) ^ "\000" ^
        s2 ^ "\000" ^ String.str (orientChar o2)

      fun fwdScore (o1 : BioGfa.orient, o2 : BioGfa.orient) : int =
        (case o1 of BioGfa.Fwd => 1 | BioGfa.Rev => 0) +
        (case o2 of BioGfa.Fwd => 1 | BioGfa.Rev => 0)

      val rawEdges = Graph.foldEdges (fn (_, info, acc) =>
        let
          val uLbl = Graph.nodeLabel (gr, #src info)
          val vLbl = Graph.nodeLabel (gr, #dst info)
          val s1 = #segmentName uLbl
          val o1 = #orient uLbl
          val s2 = #segmentName vLbl
          val o2 = #orient vLbl
          val ov =
            case #overlap (#data info) of
              [] =>
                let val olen = #overlapLen (#data info) in
                  if Int64.< (olen, zero64) then
                    failBio (BioError.Coordinate, "NEGATIVE_OVERLAP_LENGTH",
                             "edge overlapLen must be non-negative")
                  else if olen = zero64 then []
                  else [BioSam.Match (Int64.toInt olen)]
                end
            | ops => ops
        in
          ((s1, o1, s2, o2, ov)) :: acc
        end) [] gr

      fun canonicalLink (s1, o1, s2, o2, ov) =
        let
          val s1' = s2
          val o1' = flipOrient o2
          val s2' = s1
          val o2' = flipOrient o1
          val sc1 = fwdScore (o1, o2)
          val sc2 = fwdScore (o1', o2')
          val useFwd =
            if sc1 > sc2 then true
            else if sc2 > sc1 then false
            else
              case compareOriented ((s1, o1), (s1', o1')) of
                LESS => true
              | GREATER => false
              | EQUAL =>
                  (case compareOriented ((s2, o2), (s2', o2')) of
                     GREATER => false
                   | _ => true)
        in
          if useFwd then (s1, o1, s2, o2, ov)
          else (s1', o1', s2', o2', flipCigar ov)
        end

      val seenLinks = ref StringSet.empty
      val linksRev = ref ([] : BioGfa.link list)
      val () = List.app (fn item =>
        let
          val (s1, o1, s2, o2, ov) = canonicalLink item
          val k = linkKey (s1, o1, s2, o2)
        in
          if StringSet.member (!seenLinks, k) then ()
          else
            (seenLinks := StringSet.add (!seenLinks, k);
             linksRev := {
               fromSeg = s1,
               fromOrient = o1,
               toSeg = s2,
               toOrient = o2,
               overlap = ov,
               tags = []
             } :: !linksRev)
        end) (List.rev rawEdges)

      val outGraph : BioGfa.graph = {
        version = version,
        headerTags = [],
        segments = segments,
        links = Vector.fromList (List.rev (!linksRev)),
        containments = Vector.fromList [],
        paths = Vector.fromList [],
        walks = Vector.fromList [],
        edges2 = Vector.fromList [],
        gaps2 = Vector.fromList [],
        comments = []
      }
      val () = BioGfa.validate outGraph
    in
      outGraph
    end
    handle exn => wrapExn exn

  (* ---- Connected Components ---- *)

  fun connectedComponents (g : BioGfa.graph) : string list list =
    let
      val segs = #segments g
      val nSegs = Vector.length segs
      val segNames = Vector.map (fn (s : BioGfa.segment) => #name s) segs
      val segMap =
        Vector.foldli (fn (i, nm, m) =>
          if nm = "" then
            failBio (BioError.Format, "EMPTY_SEGMENT_NAME", "GFA segment name must not be empty")
          else if StringMap.member (m, nm) then
            failBio (BioError.Format, "DUPLICATE_SEGMENT_NAME", "duplicate GFA segment '" ^ nm ^ "'")
          else StringMap.insert (m, nm, i)) StringMap.empty segNames
      fun idxOf (nm : string) : int =
        case StringMap.find (segMap, nm) of
          SOME i => i
        | NONE =>
            failBio (BioError.Format, "UNKNOWN_GFA_SEGMENT",
                     "GFA graph references unknown segment '" ^ nm ^ "'")
      val edgesRev = ref ([] : (int * int) list)
      val () = Vector.app (fn (l : BioGfa.link) =>
        edgesRev := (idxOf (#fromSeg l), idxOf (#toSeg l)) :: !edgesRev) (#links g)
      val () = Vector.app (fn (c : BioGfa.containment) =>
        edgesRev := (idxOf (#container c), idxOf (#contained c)) :: !edgesRev) (#containments g)
      val () = Vector.app (fn (e : BioGfa.gfa2_edge) =>
        edgesRev := (idxOf (#1 (#sid1 e)), idxOf (#1 (#sid2 e))) :: !edgesRev) (#edges2 g)
      val () = Vector.app (fn (gp : BioGfa.gfa2_gap) =>
        edgesRev := (idxOf (#1 (#sid1 gp)), idxOf (#1 (#sid2 gp))) :: !edgesRev) (#gaps2 g)
      val csr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = nSegs,
        edges = List.rev (!edgesRev)
      }
      val res = GraphTraverse.wcc (GraphCsr.fullView csr)
      val compLists = Vector.foldr (fn (nodes, acc) =>
        let
          val names = List.map (fn i => Vector.sub (segNames, i)) nodes
          val sortedNames = ListSort.sort String.compare names
        in
          sortedNames :: acc
        end) [] (#components res)
    in
      compLists
    end
    handle exn => wrapExn exn

  (* ---- Linear-Time Acyclic Superbubble / Snarl Detection ---- *)

  fun findSuperbubbles (g : BioGfa.graph) : superbubble list =
    let
      val {csr, vertices} = toCsr g
      val n = GraphCsr.nodeCount csr
      val stampArr = Array.array (n, 0)
      val remInArr = Array.array (n, 0)
      val stateArr = Array.array (n, 0)
      val curStamp = ref 0

      fun orientedOf (v : int) : BioGfa.oriented_seg =
        let val lbl = Vector.sub (vertices, v) in
          (#segmentName lbl, #orient lbl)
        end

      fun canonicalBubble (sId : int, tId : int, interiorIds : int list) : superbubble =
        let
          val s = orientedOf sId
          val t = orientedOf tId
          val sDual = (#1 t, flipOrient (#2 t))
          val tDual = (#1 s, flipOrient (#2 s))
          fun fwdScore (a : BioGfa.oriented_seg, b : BioGfa.oriented_seg) : int =
            (case #2 a of BioGfa.Fwd => 1 | BioGfa.Rev => 0) +
            (case #2 b of BioGfa.Fwd => 1 | BioGfa.Rev => 0)
          val sc1 = fwdScore (s, t)
          val sc2 = fwdScore (sDual, tDual)
          val useFwd =
            if sc1 > sc2 then true
            else if sc2 > sc1 then false
            else
              case compareOriented (s, sDual) of
                LESS => true
              | GREATER => false
              | EQUAL =>
                  (case compareOriented (t, tDual) of
                     GREATER => false
                   | _ => true)
          val interior =
            if useFwd then List.map orientedOf interiorIds
            else List.map (fn u => let val (nm, ornt) = orientedOf u in (nm, flipOrient ornt) end)
                          (List.rev interiorIds)
        in
          if useFwd then {source = s, sink = t, interior = interior}
          else {source = sDual, sink = tDual, interior = interior}
        end

      fun detectFrom (s : int) : (int * int * int list) option =
        let
          val () = curStamp := !curStamp + 1
          val st = !curStamp
          val seenCount = ref 0
          val qRef = ref (Queue.empty : int Queue.t)
          val uList = ref ([] : int list)
          val abort = ref false
          val () =
            (Array.update (stampArr, s, st);
             Array.update (stateArr, s, 2))
          fun relaxEdge (dst : int) : unit =
            if !abort then ()
            else if dst = s then abort := true
            else
              let val dstStamp = Array.sub (stampArr, dst) in
                if dstStamp <> st then
                  let val rem = GraphCsr.inDegree (csr, dst) - 1 in
                    Array.update (stampArr, dst, st);
                    Array.update (remInArr, dst, rem);
                    Array.update (stateArr, dst, 1);
                    seenCount := !seenCount + 1;
                    if rem = 0 then qRef := Queue.enqueue (!qRef, dst) else ()
                  end
                else if Array.sub (stateArr, dst) = 2 then
                  abort := true
                else
                  let val rem = Array.sub (remInArr, dst) - 1 in
                    Array.update (remInArr, dst, rem);
                    if rem = 0 then qRef := Queue.enqueue (!qRef, dst) else ()
                  end
              end
          val () = GraphCsr.foldOut (fn (nbr, _, ()) => relaxEdge nbr) () (csr, s)
          fun bfsLoop () : (int * int * int list) option =
            if !abort then NONE
            else
              case Queue.dequeue (!qRef) of
                NONE => NONE
              | SOME (u, qRest) =>
                  let
                    val () = qRef := qRest
                    val () = seenCount := !seenCount - 1
                  in
                    if Queue.isEmpty qRest andalso !seenCount = 0 then
                      if List.null (!uList) then NONE
                      else
                        let
                          (* Acyclicity check (Onodera et al. 2013): sink `u` must have no
                             edge back to `s`, `u`, or any interior vertex of the bubble. *)
                          val hasBackEdge =
                            GraphCsr.foldOut (fn (nbr, _, bad) =>
                              bad orelse Array.sub (stampArr, nbr) = st) false (csr, u)
                        in
                          if hasBackEdge then NONE
                          else SOME (s, u, List.rev (!uList))
                        end
                    else if GraphCsr.outDegree (csr, u) = 0 then
                      NONE
                    else
                      (Array.update (stateArr, u, 2);
                       uList := u :: !uList;
                       GraphCsr.foldOut (fn (nbr, _, ()) => relaxEdge nbr) () (csr, u);
                       bfsLoop ())
                  end
        in
          bfsLoop ()
        end

      val bubblesRev = ref ([] : superbubble list)
      val seenKeys = ref StringSet.empty
      fun bubbleKey (b : superbubble) : string =
        let
          val (sNm, sOr) = #source b
          val (tNm, tOr) = #sink b
        in
          sNm ^ "\000" ^ String.str (orientChar sOr) ^ "\000" ^
          tNm ^ "\000" ^ String.str (orientChar tOr)
        end

      fun scan s =
        if s >= n then ()
        else
          (if GraphCsr.outDegree (csr, s) >= 2 then
             case detectFrom s of
               SOME (srcId, sinkId, interiorIds) =>
                 let
                   val b = canonicalBubble (srcId, sinkId, interiorIds)
                   val k = bubbleKey b
                 in
                   if StringSet.member (!seenKeys, k) then ()
                   else
                     (seenKeys := StringSet.add (!seenKeys, k);
                      bubblesRev := b :: !bubblesRev)
                 end
             | NONE => ()
           else ();
           scan (s + 1))
      val () = scan 0
    in
      List.rev (!bubblesRev)
    end
    handle exn => wrapExn exn

  (* ---- Dead-End Tip Pruning ---- *)

  fun pruneTips {maxTipLength : Int64.int} (g : BioGfa.graph) : BioGfa.graph =
    let
      val () =
        if Int64.< (maxTipLength, zero64) then
          failBio (BioError.InvalidArgument, "NEGATIVE_TIP_LENGTH",
                   "maxTipLength must be non-negative")
        else ()
      val segs = #segments g
      val nSegs = Vector.length segs
    in
      if maxTipLength = zero64 orelse nSegs = 0 then g
      else
        let
          val (segMap, _) = buildIndexAndVertices g
          val segLens = Vector.map segLenOf segs
          val alive = Array.array (nSegs, true)

          fun vertexId (nm : string, ornt : BioGfa.orient) : int =
            vertexIdOf (segMap, (nm, ornt))

          val nVerts = 2 * nSegs
          val linkPairsRev = ref ([] : (int * int * Int64.int) list)
          val () = Vector.app (fn (l : BioGfa.link) =>
            let
              val u = vertexId (#fromSeg l, #fromOrient l)
              val v = vertexId (#toSeg l, #toOrient l)
              val ovRef = BioSam.cigarRefLength (#overlap l)
              val ovQry = Int64.fromInt (BioSam.cigarQueryLength (#overlap l))
              val uDual = vertexId (#toSeg l, flipOrient (#toOrient l))
              val vDual = vertexId (#fromSeg l, flipOrient (#fromOrient l))
            in
              linkPairsRev := (u, v, ovQry) :: !linkPairsRev;
              if uDual <> u orelse vDual <> v then
                linkPairsRev := (uDual, vDual, ovRef) :: !linkPairsRev
              else ()
            end) (#links g)
          val () =
            if Vector.length (#links g) = 0 andalso Vector.length (#edges2 g) > 0 then
              Vector.app (fn (e : BioGfa.gfa2_edge) =>
                let
                  val u = vertexIdOf (segMap, #sid1 e)
                  val v = vertexIdOf (segMap, #sid2 e)
                  val ov1 = Int64.max (zero64, Int64.- (#end1 e, #beg1 e))
                  val ov2 = Int64.max (zero64, Int64.- (#end2 e, #beg2 e))
                  val (nm1, o1) = #sid1 e
                  val (nm2, o2) = #sid2 e
                  val uDual = vertexIdOf (segMap, (nm2, flipOrient o2))
                  val vDual = vertexIdOf (segMap, (nm1, flipOrient o1))
                in
                  linkPairsRev := (u, v, ov2) :: !linkPairsRev;
                  if uDual <> u orelse vDual <> v then
                    linkPairsRev := (uDual, vDual, ov1) :: !linkPairsRev
                  else ()
                end) (#edges2 g)
            else ()
          val allEdges = List.rev (!linkPairsRev)

          fun activeAdj () =
            let
              val outAdj = Array.array (nVerts, [] : (int * Int64.int) list)
              val inAdj = Array.array (nVerts, [] : (int * Int64.int) list)
            in
              List.app (fn (u, v, ovLen) =>
                if Array.sub (alive, u div 2) andalso Array.sub (alive, v div 2) then
                  (Array.update (outAdj, u, (v, ovLen) :: Array.sub (outAdj, u));
                   Array.update (inAdj, v, (u, ovLen) :: Array.sub (inAdj, v)))
                else ()) allEdges;
              (outAdj, inAdj)
            end

          fun findCandidateTips (outAdj, inAdj) : (Int64.int * int * int list) list =
            let
              val tipsRev = ref ([] : (Int64.int * int * int list) list)
              fun traceFromLeaf (leafV : int) : unit =
                let
                  val leafOut = Array.sub (outAdj, leafV)
                  val leafIn = Array.sub (inAdj, leafV)
                in
                  if not (Array.sub (alive, leafV div 2)) then ()
                  else if not (List.null leafOut) orelse List.length leafIn <> 1 then ()
                  else
                    let
                      val seenSegs = ref (IntSet.singleton (leafV div 2))
                      fun walk (curV : int, segChain : int list, accLen : Int64.int) =
                        let val ins = Array.sub (inAdj, curV) in
                          case ins of
                            [(predV, ovLen)] =>
                              let
                                val predSeg = predV div 2
                                val predOutLen = List.length (Array.sub (outAdj, predV))
                                val predInLen = List.length (Array.sub (inAdj, predV))
                              in
                                if IntSet.member (!seenSegs, predSeg) then ()
                                else if predOutLen >= 2 then
                                  if Int64.< (accLen, maxTipLength) then
                                    tipsRev := (accLen, predV, segChain) :: !tipsRev
                                  else ()
                                else if predOutLen = 1 andalso predInLen = 1 then
                                  let
                                    val nextLen = Int64.+ (accLen,
                                      Int64.max (zero64, Int64.- (Vector.sub (segLens, predSeg), ovLen)))
                                  in
                                    if Int64.>= (nextLen, maxTipLength) then ()
                                    else
                                      (seenSegs := IntSet.add (!seenSegs, predSeg);
                                       walk (predV, predSeg :: segChain, nextLen))
                                  end
                                else ()
                              end
                          | _ => ()
                        end
                    in
                      walk (leafV, [leafV div 2], Vector.sub (segLens, leafV div 2))
                    end
                end
              fun loopV v =
                if v >= nVerts then ()
                else (traceFromLeaf v; loopV (v + 1))
            in
              loopV 0;
              ListSort.sort (fn ((l1, _, _), (l2, _, _)) => Int64.compare (l1, l2)) (!tipsRev)
            end

          fun pruneLoop () : unit =
            let
              val (outAdj, inAdj) = activeAdj ()
              val cands = findCandidateTips (outAdj, inAdj)
              val prunedAny = ref false
              fun hasAlternativeOut (juncV : int, tipSegs : int list) : bool =
                List.exists (fn (nbr, _) =>
                  let val nSeg = nbr div 2 in
                    Array.sub (alive, nSeg) andalso
                    not (List.exists (fn s => s = nSeg) tipSegs)
                  end) (Array.sub (outAdj, juncV))
              val () = List.app (fn (_, juncV, tipSegs) =>
                if Array.sub (alive, juncV div 2) andalso
                   List.all (fn s => Array.sub (alive, s)) tipSegs andalso
                   hasAlternativeOut (juncV, tipSegs) then
                  (List.app (fn s => Array.update (alive, s, false)) tipSegs;
                   prunedAny := true)
                else ()) cands
            in
              if !prunedAny then pruneLoop () else ()
            end
          val () = pruneLoop ()

          fun segAlive (nm : string) : bool =
            case StringMap.find (segMap, nm) of
              SOME i => Array.sub (alive, i)
            | NONE => false

          val keptSegsVec =
            Vector.fromList (Vector.foldri (fn (i, seg, acc) =>
              if Array.sub (alive, i) then seg :: acc else acc) [] segs)
          val keptLinks =
            Vector.fromList (List.rev (Vector.foldl (fn (l : BioGfa.link, acc) =>
              if segAlive (#fromSeg l) andalso segAlive (#toSeg l) then l :: acc else acc) [] (#links g)))
          val keptConts =
            Vector.fromList (List.rev (Vector.foldl (fn (c : BioGfa.containment, acc) =>
              if segAlive (#container c) andalso segAlive (#contained c) then c :: acc else acc) [] (#containments g)))
          val keptPaths =
            Vector.fromList (List.rev (Vector.foldl (fn (p : BioGfa.path, acc) =>
              if List.all (fn (nm, _) => segAlive nm) (#segments p) then p :: acc else acc) [] (#paths g)))
          val keptWalks =
            Vector.fromList (List.rev (Vector.foldl (fn (w : BioGfa.walk, acc) =>
              if List.all (fn (nm, _) => segAlive nm) (#steps w) then w :: acc else acc) [] (#walks g)))
          val keptEdges2 =
            Vector.fromList (List.rev (Vector.foldl (fn (e : BioGfa.gfa2_edge, acc) =>
              if segAlive (#1 (#sid1 e)) andalso segAlive (#1 (#sid2 e)) then e :: acc else acc) [] (#edges2 g)))
          val keptGaps2 =
            Vector.fromList (List.rev (Vector.foldl (fn (gp : BioGfa.gfa2_gap, acc) =>
              if segAlive (#1 (#sid1 gp)) andalso segAlive (#1 (#sid2 gp)) then gp :: acc else acc) [] (#gaps2 g)))
        in
          {
            version = #version g,
            headerTags = #headerTags g,
            segments = keptSegsVec,
            links = keptLinks,
            containments = keptConts,
            paths = keptPaths,
            walks = keptWalks,
            edges2 = keptEdges2,
            gaps2 = keptGaps2,
            comments = #comments g
          }
        end
    end
    handle exn => wrapExn exn

  (* ---- Shortest Walk Query ---- *)

  fun shortestWalk (g : BioGfa.graph,
                    startSeg : BioGfa.oriented_seg,
                    endSeg : BioGfa.oriented_seg) : BioGfa.oriented_seg list option =
    let
      val (segMap, verts) = buildIndexAndVertices g
      val nVerts = Vector.length verts
      val srcOpt =
        case StringMap.find (segMap, #1 startSeg) of
          NONE => NONE
        | SOME idx => SOME (case #2 startSeg of BioGfa.Fwd => 2 * idx | BioGfa.Rev => 2 * idx + 1)
      val dstOpt =
        case StringMap.find (segMap, #1 endSeg) of
          NONE => NONE
        | SOME idx => SOME (case #2 endSeg of BioGfa.Fwd => 2 * idx | BioGfa.Rev => 2 * idx + 1)
    in
      case (srcOpt, dstOpt) of
        (SOME srcId, SOME dstId) =>
          if srcId = dstId then SOME [startSeg]
          else
            let
              val edges = collectDirectedEdges (g, segMap)
              val csrEdges = List.map (fn (u, v, elbl : edge_label) =>
                let
                  val vLen = #length (Vector.sub (verts, v))
                  val net = Int64.max (zero64, Int64.- (vLen, #overlapLen elbl))
                in
                  {src = u, dst = v, weight = realFromInt64 net, directed = true}
                end) edges
              val csr = GraphCsr.fromEdges {
                direction = GraphCsr.Directed,
                nodeCount = nVerts,
                edges = csrEdges
              }
            in
              case GraphPath.dijkstraPath (GraphCsr.fullView csr, srcId, dstId) of
                NONE => NONE
              | SOME path =>
                  SOME (List.map (fn vid =>
                    let val lbl = Vector.sub (verts, vid) in
                      (#segmentName lbl, #orient lbl)
                    end) (#nodes path))
            end
      | _ => NONE
    end
    handle exn => wrapExn exn
end
