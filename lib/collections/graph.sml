(* Iterative stack-safe Tarjan strongly connected components and deterministic topological sort.

   Implements: GRAPH *)
structure Graph :> GRAPH =
struct
  datatype 'a topo_result =
      TopoOrder of 'a list
    | TopoCycle of 'a list

  fun mapTR f xs =
    let
      fun go ([], acc) = List.rev acc
        | go (x :: rest, acc) = go (rest, f x :: acc)
    in
      go (xs, [])
    end

  fun mapPartialTR f xs =
    let
      fun go ([], acc) = List.rev acc
        | go (x :: rest, acc) =
            (case f x of
               SOME y => go (rest, y :: acc)
             | NONE => go (rest, acc))
    in
      go (xs, [])
    end

  fun sccInt (n : int, neighbors : int -> int list) : int * int array =
    if n < 0 then
      raise Domain
    else if n = 0 then
      (0, Array.fromList [])
    else
      let
        val disc = Array.array (n, ~1)
        val low = Array.array (n, 0)
        val onStack = Array.array (n, false)
        val compOf = Array.array (n, ~1)
        val tarjanStack : int list ref = ref []
        val timer = ref 0
        val numComp = ref 0

        fun popComp (root, cid, stack) =
          case stack of
            [] => []
          | w :: ws =>
              (Array.update (onStack, w, false);
               Array.update (compOf, w, cid);
               if w = root then ws else popComp (root, cid, ws))

        fun enter v =
          let
            val t = !timer
          in
            timer := t + 1;
            Array.update (disc, v, t);
            Array.update (low, v, t);
            Array.update (onStack, v, true);
            tarjanStack := v :: !tarjanStack
          end

        fun dfs [] = ()
          | dfs ((v, []) :: rest) =
              let
                val () =
                  if Array.sub (low, v) = Array.sub (disc, v) then
                    let
                      val cid = !numComp
                    in
                      numComp := cid + 1;
                      tarjanStack := popComp (v, cid, !tarjanStack)
                    end
                  else ()
                val () =
                  case rest of
                    (p, _) :: _ =>
                      let
                        val lv = Array.sub (low, v)
                      in
                        if lv < Array.sub (low, p) then Array.update (low, p, lv) else ()
                      end
                  | [] => ()
              in
                dfs rest
              end
          | dfs ((v, w :: ws) :: rest) =
              if w < 0 orelse w >= n then
                dfs ((v, ws) :: rest)
              else
                let
                  val dw = Array.sub (disc, w)
                in
                  if dw = ~1 then
                    (enter w; dfs ((w, neighbors w) :: (v, ws) :: rest))
                  else if Array.sub (onStack, w) then
                    (if dw < Array.sub (low, v) then Array.update (low, v, dw) else ();
                     dfs ((v, ws) :: rest))
                  else
                    dfs ((v, ws) :: rest)
                end

        fun loop start =
          if start >= n then ()
          else
            (if Array.sub (disc, start) = ~1 then
               (enter start; dfs [(start, neighbors start)])
             else ();
             loop (start + 1))
      in
        loop 0;
        (!numComp, compOf)
      end

  fun findCycle (n : int, adj : int list array, inDeg : int array) : int list =
    let
      (* 0 = unvisited, 1 = on active path, 2 = finished *)
      val color = Array.array (n, 0)
      val parent = Array.array (n, ~1)

      fun extract (cur, target, acc) =
        if cur = target then cur :: acc
        else extract (Array.sub (parent, cur), target, cur :: acc)

      fun dfs [] = NONE
        | dfs ((v, []) :: rest) = (Array.update (color, v, 2); dfs rest)
        | dfs ((v, w :: ws) :: rest) =
            (case Array.sub (color, w) of
               1 => SOME (extract (v, w, []))
             | 0 =>
                 (Array.update (color, w, 1);
                  Array.update (parent, w, v);
                  dfs ((w, Array.sub (adj, w)) :: (v, ws) :: rest))
             | _ => dfs ((v, ws) :: rest))

      fun search start =
        if start >= n then []
        else if Array.sub (inDeg, start) > 0 andalso Array.sub (color, start) = 0 then
          (Array.update (color, start, 1);
           Array.update (parent, start, ~1);
           case dfs [(start, Array.sub (adj, start))] of
             SOME cyc => cyc
           | NONE => search (start + 1))
        else
          search (start + 1)
    in
      search 0
    end

  fun topoSortInt (n : int, neighbors : int -> int list) : int topo_result =
    if n < 0 then
      raise Domain
    else if n = 0 then
      TopoOrder []
    else
      let
        val adj = Array.array (n, [])
        val inDeg = Array.array (n, 0)

        fun loadAdj u =
          if u >= n then ()
          else
            let
              fun collect ([], acc) = List.rev acc
                | collect (w :: ws, acc) =
                    if w >= 0 andalso w < n then
                      (Array.update (inDeg, w, Array.sub (inDeg, w) + 1);
                       collect (ws, w :: acc))
                    else
                      collect (ws, acc)
              val valid = collect (neighbors u, [])
            in
              Array.update (adj, u, valid);
              loadAdj (u + 1)
            end

        val () = loadAdj 0

        (* Min-index binary heap for deterministic Kahn tie-breaking. *)
        val heap = Array.array (n, 0)
        val heapLen = ref 0

        fun siftUp i =
          if i <= 0 then ()
          else
            let
              val p = (i - 1) div 2
              val vi = Array.sub (heap, i)
              val vp = Array.sub (heap, p)
            in
              if vi < vp then
                (Array.update (heap, i, vp); Array.update (heap, p, vi); siftUp p)
              else ()
            end

        fun siftDown (i, limit) =
          let
            val left = 2 * i + 1
          in
            if left >= limit then ()
            else
              let
                val right = left + 1
                val smallest =
                  if right < limit andalso Array.sub (heap, right) < Array.sub (heap, left) then
                    right
                  else
                    left
                val vi = Array.sub (heap, i)
                val vs = Array.sub (heap, smallest)
              in
                if vs < vi then
                  (Array.update (heap, i, vs);
                   Array.update (heap, smallest, vi);
                   siftDown (smallest, limit))
                else ()
              end
          end

        fun heapPush x =
          let
            val i = !heapLen
          in
            Array.update (heap, i, x);
            heapLen := i + 1;
            siftUp i
          end

        fun heapPop () =
          let
            val top = Array.sub (heap, 0)
            val newLen = !heapLen - 1
          in
            heapLen := newLen;
            if newLen > 0 then
              (Array.update (heap, 0, Array.sub (heap, newLen));
               siftDown (0, newLen))
            else ();
            top
          end

        fun seedHeap u =
          if u >= n then ()
          else (if Array.sub (inDeg, u) = 0 then heapPush u else (); seedHeap (u + 1))

        val () = seedHeap 0

        fun relax [] = ()
          | relax (w :: ws) =
              let
                val d = Array.sub (inDeg, w) - 1
              in
                Array.update (inDeg, w, d);
                if d = 0 then heapPush w else ();
                relax ws
              end

        fun kahn (visited, acc) =
          if !heapLen = 0 then
            (visited, acc)
          else
            let
              val u = heapPop ()
            in
              relax (Array.sub (adj, u));
              kahn (visited + 1, u :: acc)
            end

        val (visited, orderRev) = kahn (0, [])
      in
        if visited = n then
          TopoOrder (List.rev orderRev)
        else
          TopoCycle (findCycle (n, adj, inDeg))
      end

  fun buildIndexed (cmp, nodes, neighbors) =
    let
      val sorted = ListSort.sortUnique cmp nodes
      val vec = Vector.fromList sorted
      val n = Vector.length vec
      val adj = Array.array (n, [])
      fun fill i =
        if i >= n then ()
        else
          let
            val raw = neighbors (Vector.sub (vec, i))
            val idxs = mapPartialTR (fn y => BinarySearch.find cmp (vec, y)) raw
          in
            Array.update (adj, i, ListSort.sortUnique Int.compare idxs);
            fill (i + 1)
          end
    in
      fill 0;
      (sorted, vec, n, adj)
    end

  fun sccs cmp (nodes, neighbors) =
    let
      val (sorted, vec, n, adj) = buildIndexed (cmp, nodes, neighbors)
    in
      if n = 0 then
        []
      else
        let
          val (numComp, compOf) = sccInt (n, fn i => Array.sub (adj, i))
        in
          if numComp = 1 then
            [sorted]
          else
            let
              (* Re-index components 0 .. numComp - 1 by ascending minimum vertex index. *)
              val remap = Array.array (numComp, ~1)
              val nextId = ref 0
              fun assignIds i =
                if i >= n then ()
                else
                  let
                    val oldC = Array.sub (compOf, i)
                    val mapped = Array.sub (remap, oldC)
                    val newC =
                      if mapped = ~1 then
                        let
                          val id = !nextId
                        in
                          nextId := id + 1;
                          Array.update (remap, oldC, id);
                          id
                        end
                      else mapped
                  in
                    Array.update (compOf, i, newC);
                    assignIds (i + 1)
                  end
              val () = assignIds 0

              val buckets = Array.array (numComp, [])
              fun fillBuckets i =
                if i < 0 then ()
                else
                  let
                    val c = Array.sub (compOf, i)
                  in
                    Array.update (buckets, c, Vector.sub (vec, i) :: Array.sub (buckets, c));
                    fillBuckets (i - 1)
                  end
              val () = fillBuckets (n - 1)

              (* Build reversed condensation DAG so min-index Kahn yields reverse topo order
                 with independent components ordered by ascending minimum vertex. *)
              val revCond = Array.array (numComp, [])
              fun addEdges u =
                if u >= n then ()
                else
                  let
                    val cu = Array.sub (compOf, u)
                    fun walk [] = ()
                      | walk (w :: ws) =
                          let
                            val cw = Array.sub (compOf, w)
                          in
                            if cu <> cw then
                              Array.update (revCond, cw, cu :: Array.sub (revCond, cw))
                            else ();
                            walk ws
                          end
                  in
                    walk (Array.sub (adj, u));
                    addEdges (u + 1)
                  end
              val () = addEdges 0

              fun dedupCond c =
                if c >= numComp then ()
                else
                  (Array.update (revCond, c, ListSort.sortUnique Int.compare (Array.sub (revCond, c)));
                   dedupCond (c + 1))
              val () = dedupCond 0
            in
              case topoSortInt (numComp, fn c => Array.sub (revCond, c)) of
                TopoOrder order => mapTR (fn c => Array.sub (buckets, c)) order
              | TopoCycle _ =>
                  (* Unreachable: condensation of SCCs is always acyclic. *)
                  let
                    fun fallback (c, acc) =
                      if c < 0 then acc
                      else fallback (c - 1, Array.sub (buckets, c) :: acc)
                  in
                    fallback (numComp - 1, [])
                  end
            end
        end
    end

  fun topoSort cmp (nodes, neighbors) =
    let
      val (_, vec, n, adj) = buildIndexed (cmp, nodes, neighbors)
    in
      if n = 0 then
        TopoOrder []
      else
        case topoSortInt (n, fn i => Array.sub (adj, i)) of
          TopoOrder idxs => TopoOrder (mapTR (fn i => Vector.sub (vec, i)) idxs)
        | TopoCycle idxs => TopoCycle (mapTR (fn i => Vector.sub (vec, i)) idxs)
    end
end
