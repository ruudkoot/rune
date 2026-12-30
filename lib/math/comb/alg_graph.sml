(* Algebraic graph and multigraph layer wrapping `GraphCsr`, `Graph`,
   `GraphExact`, and `GraphIso.canonicalNauty` with 1-based Magma vertex
   conventions, permutation automorphism groups, Cayley/Schreier graphs,
   regularity invariants, and exact chromatic/Tutte polynomials.

   Implements: ALG_GRAPH *)
structure AlgGraph :> ALG_GRAPH =
struct
  datatype direction = datatype GraphCsr.direction

  type vertex = int

  datatype t = G of GraphCsr.t

  datatype multi = M of (int, int) Graph.t

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  type srg_params = {
    n : int,
    k : int,
    lambda : int,
    mu : int
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zm1 : IntInf.int = IntInf.fromInt ~1

  (* ---- Ordering helpers ---- *)

  fun cmpPair ((a1, b1) : int * int, (a2, b2) : int * int) : order =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun cmpEdgeList ([], []) = EQUAL
    | cmpEdgeList ([], _) = LESS
    | cmpEdgeList (_, []) = GREATER
    | cmpEdgeList (e1 :: r1, e2 :: r2) =
        case cmpPair (e1, e2) of
          EQUAL => cmpEdgeList (r1, r2)
        | ord => ord

  fun cmpGraphKey ((n1, es1) : int * (int * int) list, (n2, es2) : int * (int * int) list) : order =
    case Int.compare (n1, n2) of
      EQUAL => cmpEdgeList (es1, es2)
    | ord => ord

  structure GraphKeyMap = OrdMapFn (struct
    type ord_key = int * (int * int) list
    val compare = cmpGraphKey
  end)

  structure IntVecMap = OrdMapFn (struct
    type ord_key = int vector
    fun compare (a, b) =
      let
        val la = Vector.length a
        val lb = Vector.length b
        fun go i =
          if i >= la andalso i >= lb then EQUAL
          else if i >= la then LESS
          else if i >= lb then GREATER
          else
            case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
              EQUAL => go (i + 1)
            | ord => ord
      in
        go 0
      end
  end)

  fun sortUniquePairs (ps : (int * int) list) : (int * int) list =
    let
      val sorted = ListSort.sort cmpPair ps
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, prev :: acc) =
            if x = prev then dedup (rest, prev :: acc)
            else dedup (rest, x :: prev :: acc)
    in
      dedup (sorted, [])
    end

  fun sortUniqueInts (xs : int list) : int list =
    let
      val sorted = ListSort.sort Int.compare xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, prev :: acc) =
            if x = prev then dedup (rest, prev :: acc)
            else dedup (rest, x :: prev :: acc)
    in
      dedup (sorted, [])
    end

  fun validateVertex (oper : string, n : int, u : vertex) : unit =
    if u < 1 orelse u > n then
      MathError.raiseError
        (MathError.Domain, oper,
         "vertex " ^ Int.toString u ^ " out of range 1.." ^ Int.toString n)
    else ()

  (* ---- Simple graph construction and lib/graph bridges ---- *)

  fun fromEdges (dir : direction) (n : int, edges : (vertex * vertex) list) : t =
    let
      val oper = "AlgGraph.fromEdges"
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, oper, "vertex count must be >= 0")
        else ()
      val normPairs =
        List.map (fn (u, v) =>
          let
            val () = validateVertex (oper, n, u)
            val () = validateVertex (oper, n, v)
            val () =
              if u = v then
                MathError.raiseError (MathError.Domain, oper, "self-loops are not allowed in simple graphs")
              else ()
            val u0 = u - 1
            val v0 = v - 1
          in
            case dir of
              Undirected => if u0 <= v0 then (u0, v0) else (v0, u0)
            | _ => (u0, v0)
          end) edges
      val uniq = sortUniquePairs normPairs
      val csr =
        case dir of
          Mixed =>
            GraphCsr.fromEdges {
              direction = Mixed,
              nodeCount = n,
              edges = List.map (fn (u, v) => {src = u, dst = v, weight = 1.0, directed = true}) uniq
            }
        | _ =>
            GraphCsr.fromEdgesUnweighted {
              direction = dir,
              nodeCount = n,
              edges = uniq
            }
    in
      G csr
    end

  fun fromCsr (csr : GraphCsr.t) : t = G csr

  fun toCsr (G csr : t) : GraphCsr.t = csr

  fun fromAdjacencyMatrix (m : IntMat.t) : t =
    let
      val oper = "AlgGraph.fromAdjacencyMatrix"
      val (r, c) = IntMat.size m
      val () =
        if r <> c then
          MathError.raiseError (MathError.Domain, oper, "adjacency matrix must be square")
        else ()
      val n = r
      fun checkEntries (i, j, sym) =
        if i >= n then sym
        else if j >= n then checkEntries (i + 1, 0, sym)
        else
          let
            val x = IntMat.sub (m, i, j)
            val () =
              if x <> z0 andalso x <> z1 then
                MathError.raiseError (MathError.Domain, oper, "adjacency matrix entries must be 0 or 1")
              else ()
            val sym' = sym andalso (IntMat.sub (m, j, i) = x)
          in
            checkEntries (i, j + 1, sym')
          end
      val isSym = checkEntries (0, 0, true)
      val edges =
        let
          fun collect (i, j, acc) =
            if i >= n then List.rev acc
            else if j >= n then collect (i + 1, if isSym then i + 1 else 0, acc)
            else if IntMat.sub (m, i, j) = z1 then collect (i, j + 1, (i, j) :: acc)
            else collect (i, j + 1, acc)
        in
          collect (0, 0, [])
        end
    in
      G (GraphCsr.fromEdgesUnweighted {
           direction = if isSym then Undirected else Directed,
           nodeCount = n,
           edges = edges
         })
    end

  fun adjacencyMatrix (G csr : t) : IntMat.t =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      val () = MathBudget.checkMatrixDim (MathBudget.default, "AlgGraph.adjacencyMatrix", n, n)
      val grid = Array.tabulate (n, fn _ => Array.array (n, z0))
      fun fill e =
        if e >= m then ()
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (csr, e)
            val isD = GraphCsr.edgeDirected (csr, e)
            val () = Array.update (Array.sub (grid, u), v, IntInf.+ (Array.sub (Array.sub (grid, u), v), z1))
            val () =
              if not isD andalso u <> v then
                Array.update (Array.sub (grid, v), u, IntInf.+ (Array.sub (Array.sub (grid, v), u), z1))
              else ()
          in
            fill (e + 1)
          end
      val () = fill 0
    in
      IntMat.fromRows (Vector.tabulate (n, fn i => Array.vector (Array.sub (grid, i))))
    end

  fun laplacianMatrix (g as G csr : t) : IntMat.t =
    if GraphCsr.direction csr <> Undirected then
      MathError.raiseError
        (MathError.Domain, "AlgGraph.laplacianMatrix",
         "Laplacian matrix requires an Undirected graph")
    else
      let
        val adj = adjacencyMatrix g
        val n = IntMat.rows adj
      in
        IntMat.tabulate (n, n, fn (i, j) =>
          if i = j then
            let
              fun rowSum (k, acc) =
                if k >= n then acc
                else if k = i then rowSum (k + 1, acc)
                else rowSum (k + 1, IntInf.+ (acc, IntMat.sub (adj, i, k)))
            in
              rowSum (0, z0)
            end
          else IntInf.~ (IntMat.sub (adj, i, j)))
      end

  fun incidenceMatrix (G csr : t) : IntMat.t =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      val () = MathBudget.checkMatrixDim (MathBudget.default, "AlgGraph.incidenceMatrix", n, m)
      val grid = Array.tabulate (n, fn _ => Array.array (m, z0))
      fun fill e =
        if e >= m then ()
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (csr, e)
            val isD = GraphCsr.edgeDirected (csr, e)
          in
            if isD then
              if u = v then ()
              else
                (Array.update (Array.sub (grid, u), e, z1);
                 Array.update (Array.sub (grid, v), e, zm1))
            else
              if u = v then
                Array.update (Array.sub (grid, u), e, IntInf.fromInt 2)
              else
                (Array.update (Array.sub (grid, u), e, z1);
                 Array.update (Array.sub (grid, v), e, z1));
            fill (e + 1)
          end
      val () = fill 0
    in
      IntMat.fromRows (Vector.tabulate (n, fn i => Array.vector (Array.sub (grid, i))))
    end

  fun complete (n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "AlgGraph.complete", "n must be >= 0")
    else
      let
        fun mk (i, j, acc) =
          if i > n then List.rev acc
          else if j > n then mk (i + 1, i + 2, acc)
          else mk (i, j + 1, (i, j) :: acc)
      in
        fromEdges Undirected (n, mk (1, 2, []))
      end

  fun cycle (n : int) : t =
    if n < 3 then
      MathError.raiseError (MathError.Domain, "AlgGraph.cycle", "cycle requires n >= 3")
    else
      let
        val es = (n, 1) :: List.tabulate (n - 1, fn i => (i + 1, i + 2))
      in
        fromEdges Undirected (n, es)
      end

  fun path (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "AlgGraph.path", "path requires n >= 1")
    else
      fromEdges Undirected (n, List.tabulate (n - 1, fn i => (i + 1, i + 2)))

  fun completeBipartite (m : int, n : int) : t =
    if m < 0 orelse n < 0 then
      MathError.raiseError (MathError.Domain, "AlgGraph.completeBipartite", "part sizes must be >= 0")
    else
      let
        fun mk (i, j, acc) =
          if i > m then List.rev acc
          else if j > n then mk (i + 1, 1, acc)
          else mk (i, j + 1, (i, m + j) :: acc)
      in
        fromEdges Undirected (m + n, mk (1, 1, []))
      end

  fun petersen () : t =
    fromEdges Undirected (10, [
      (1, 2), (2, 3), (3, 4), (4, 5), (5, 1),
      (6, 8), (8, 10), (10, 7), (7, 9), (9, 6),
      (1, 6), (2, 7), (3, 8), (4, 9), (5, 10)
    ])

  fun cayleyGraph {generators : Perm.t list, directed : bool} : t =
    let
      val oper = "AlgGraph.cayleyGraph"
      val dir = if directed then Directed else Undirected
    in
      case generators of
        [] => fromEdges dir (1, [])
      | g0 :: rest =>
          let
            val deg = Perm.degree g0
            val () =
              if List.all (fn g => Perm.degree g = deg) rest then ()
              else
                MathError.raiseError
                  (MathError.Domain, oper, "all Cayley generators must have the same permutation degree")
            val nonIdGens = List.filter (fn g => not (Perm.isIdentity g)) generators
            val stepGens =
              if directed then nonIdGens
              else nonIdGens @ List.map Perm.inv nonIdGens
            val maxOrder = #maxDegree MathBudget.default
            val idP = Perm.identity deg
            val idKey = Perm.toImages idP
            fun bfs (q : Perm.t Queue.t, mp : int IntVecMap.map, nextId : int, elemsRev : (int * Perm.t) list) =
              case Queue.dequeue q of
                NONE => (mp, nextId, List.rev elemsRev)
              | SOME (cur, qRest) =>
                  let
                    fun expand ([], qAcc, mpAcc, nid, elAcc) = (qAcc, mpAcc, nid, elAcc)
                      | expand (s :: ss, qAcc, mpAcc, nid, elAcc) =
                          let
                            val nxt = Perm.compose (cur, s)
                            val key = Perm.toImages nxt
                          in
                            case IntVecMap.find (mpAcc, key) of
                              SOME _ => expand (ss, qAcc, mpAcc, nid, elAcc)
                            | NONE =>
                                if nid >= maxOrder then
                                  MathError.raiseError
                                    (MathError.Budget, oper,
                                     "Cayley group order exceeds budget (max " ^ Int.toString maxOrder ^ ")")
                                else
                                  let val vId = nid + 1
                                  in
                                    expand (ss,
                                            Queue.enqueue (qAcc, nxt),
                                            IntVecMap.insert (mpAcc, key, vId),
                                            vId,
                                            (vId, nxt) :: elAcc)
                                  end
                          end
                    val (q', mp', nid', el') = expand (stepGens, qRest, mp, nextId, elemsRev)
                  in
                    bfs (q', mp', nid', el')
                  end
            val initQ = Queue.enqueue (Queue.empty, idP)
            val initMap = IntVecMap.insert (IntVecMap.empty, idKey, 1)
            val (elemMap, grpOrder, elems) = bfs (initQ, initMap, 1, [(1, idP)])
            val edges =
              List.foldl (fn ((uId, g), acc) =>
                List.foldl (fn (s, a) =>
                  let
                    val h = Perm.compose (g, s)
                    val vId = Option.valOf (IntVecMap.find (elemMap, Perm.toImages h))
                  in
                    if uId = vId then a else (uId, vId) :: a
                  end) acc nonIdGens) [] elems
          in
            fromEdges dir (grpOrder, edges)
          end
    end

  fun schreierGraph {degree : int, generators : Perm.t list, directed : bool} : t =
    let
      val oper = "AlgGraph.schreierGraph"
      val () =
        if degree < 0 then
          MathError.raiseError (MathError.Domain, oper, "degree must be >= 0")
        else ()
      val () =
        if List.all (fn g => Perm.degree g = degree) generators then ()
        else
          MathError.raiseError
            (MathError.Domain, oper, "all Schreier generators must have matching degree")
      val dir = if directed then Directed else Undirected
      fun build (x, acc) =
        if x > degree then acc
        else
          let
            val acc' =
              List.foldl (fn (g, a) =>
                let val y = Perm.apply (g, x)
                in if y = x then a else (x, y) :: a end) acc generators
          in
            build (x + 1, acc')
          end
    in
      fromEdges dir (degree, build (1, []))
    end

  (* ---- Structural and algebraic invariants ---- *)

  fun order (G csr : t) : int = GraphCsr.nodeCount csr

  fun size (G csr : t) : int = GraphCsr.edgeCount csr

  fun direction (G csr : t) : direction = GraphCsr.direction csr

  fun neighbors (G csr : t, u : vertex) : vertex list =
    let
      val n = GraphCsr.nodeCount csr
      val () = validateVertex ("AlgGraph.neighbors", n, u)
      val raw = GraphCsr.foldOut (fn (nbr, _, acc) => (nbr + 1) :: acc) [] (csr, u - 1)
    in
      sortUniqueInts raw
    end

  fun degree (G csr : t, u : vertex) : int =
    let
      val n = GraphCsr.nodeCount csr
      val () = validateVertex ("AlgGraph.degree", n, u)
    in
      GraphCsr.outDegree (csr, u - 1)
    end

  fun degreeSequence (G csr : t) : int list =
    let
      val n = GraphCsr.nodeCount csr
      val degs = List.tabulate (n, fn u => GraphCsr.outDegree (csr, u))
    in
      ListSort.sort (fn (a, b) => Int.compare (b, a)) degs
    end

  fun isRegular (G csr : t) : int option =
    let
      val n = GraphCsr.nodeCount csr
    in
      if n = 0 then SOME 0
      else
        let
          val d0 = GraphCsr.outDegree (csr, 0)
          val isDir = GraphCsr.direction csr <> Undirected
          fun check u =
            if u >= n then true
            else
              GraphCsr.outDegree (csr, u) = d0
              andalso (not isDir orelse GraphCsr.inDegree (csr, u) = d0)
              andalso check (u + 1)
        in
          if check 0 then SOME d0 else NONE
        end
    end

  fun isStronglyRegular (g as G csr : t) : srg_params option =
    if GraphCsr.direction csr <> Undirected
       orelse GraphCsr.hasSelfLoops csr
       orelse GraphCsr.isMulti csr then NONE
    else
      let
        val n = GraphCsr.nodeCount csr
      in
        case isRegular g of
          NONE => NONE
        | SOME k =>
            if k <= 0 orelse k >= n - 1 then NONE
            else
              let
                val adj = Array.tabulate (n, fn _ => Array.array (n, false))
                val nbrLists =
                  Vector.tabulate (n, fn u =>
                    GraphCsr.foldOut (fn (v, _, acc) =>
                      (Array.update (Array.sub (adj, u), v, true); v :: acc)) [] (csr, u))
                (* Compute common neighbor counts for each u via 2-step walks *)
                val common = Array.array (n, 0)
                fun checkVertex (u, lamOpt, muOpt) =
                  if u >= n then
                    (case (lamOpt, muOpt) of
                       (SOME l, SOME m) => SOME {n = n, k = k, lambda = l, mu = m}
                     | _ => NONE)
                  else
                    let
                      val () = Array.modify (fn _ => 0) common
                      val () =
                        List.app (fn w =>
                          List.app (fn v =>
                            if v > u then Array.update (common, v, Array.sub (common, v) + 1)
                            else ()) (Vector.sub (nbrLists, w))) (Vector.sub (nbrLists, u))
                      val rowU = Array.sub (adj, u)
                      fun scan (v, lO, mO) =
                        if v >= n then SOME (lO, mO)
                        else
                          let val c = Array.sub (common, v)
                          in
                            if Array.sub (rowU, v) then
                              case lO of
                                NONE => scan (v + 1, SOME c, mO)
                              | SOME l => if c = l then scan (v + 1, lO, mO) else NONE
                            else
                              case mO of
                                NONE => scan (v + 1, lO, SOME c)
                              | SOME m => if c = m then scan (v + 1, lO, mO) else NONE
                          end
                    in
                      case scan (u + 1, lamOpt, muOpt) of
                        NONE => NONE
                      | SOME (lO', mO') => checkVertex (u + 1, lO', mO')
                    end
              in
                checkVertex (0, NONE, NONE)
              end
      end

  (* Unweighted BFS distances from source u0 (0-based) on csr. *)
  fun bfsDistances (csr : GraphCsr.t, u0 : int) : int vector =
    let
      val n = GraphCsr.nodeCount csr
      val dist = Array.array (n, ~1)
      val () = Array.update (dist, u0, 0)
      fun loop q =
        case Queue.dequeue q of
          NONE => Array.vector dist
        | SOME (u, qRest) =>
            let
              val du = Array.sub (dist, u)
              val qNext =
                GraphCsr.foldOut (fn (v, _, qa) =>
                  if Array.sub (dist, v) < 0 then
                    (Array.update (dist, v, du + 1); Queue.enqueue (qa, v))
                  else qa) qRest (csr, u)
            in
              loop qNext
            end
    in
      loop (Queue.enqueue (Queue.empty, u0))
    end

  fun isDistanceRegular (g as G csr : t) : int list option =
    if GraphCsr.direction csr <> Undirected
       orelse GraphCsr.hasSelfLoops csr
       orelse GraphCsr.isMulti csr then NONE
    else
      let
        val n = GraphCsr.nodeCount csr
      in
        if n = 0 then NONE
        else if n = 1 then SOME []
        else
          case isRegular g of
            NONE => NONE
          | SOME k =>
              let
                val dists = Vector.tabulate (n, fn u => bfsDistances (csr, u))
                (* Check connected and uniform eccentricity d *)
                fun eccOf u =
                  let
                    val dv = Vector.sub (dists, u)
                    fun scan (v, mx) =
                      if v >= n then SOME mx
                      else
                        let val d = Vector.sub (dv, v)
                        in if d < 0 then NONE else scan (v + 1, Int.max (mx, d)) end
                  in
                    scan (0, 0)
                  end
              in
                case eccOf 0 of
                  NONE => NONE
                | SOME diam =>
                    let
                      fun allSameEcc u =
                        if u >= n then true
                        else
                          case eccOf u of
                            SOME e => e = diam andalso allSameEcc (u + 1)
                          | NONE => false
                    in
                      if not (allSameEcc 1) then NONE
                      else
                        let
                          val bArr = Array.array (diam, ~1)
                          val cArr = Array.array (diam + 1, ~1)
                          val nbrs =
                            Vector.tabulate (n, fn u =>
                              GraphCsr.foldOut (fn (v, _, acc) => v :: acc) [] (csr, u))
                          fun checkPair (u, v) =
                            let
                              val du = Vector.sub (dists, u)
                              val d = Vector.sub (du, v)
                              val (cCnt, bCnt) =
                                List.foldl (fn (w, (cc, bb)) =>
                                  let val dw = Vector.sub (du, w)
                                  in
                                    if dw = d - 1 then (cc + 1, bb)
                                    else if dw = d + 1 then (cc, bb + 1)
                                    else (cc, bb)
                                  end) (0, 0) (Vector.sub (nbrs, v))
                              val cOk =
                                if d = 0 then true
                                else
                                  let val cur = Array.sub (cArr, d)
                                  in
                                    if cur < 0 then (Array.update (cArr, d, cCnt); true)
                                    else cur = cCnt
                                  end
                              val bOk =
                                if d >= diam then true
                                else
                                  let val cur = Array.sub (bArr, d)
                                  in
                                    if cur < 0 then (Array.update (bArr, d, bCnt); true)
                                    else cur = bCnt
                                  end
                            in
                              cOk andalso bOk
                            end
                          fun checkAll (u, v) =
                            if u >= n then true
                            else if v >= n then checkAll (u + 1, 0)
                            else checkPair (u, v) andalso checkAll (u, v + 1)
                        in
                          if checkAll (0, 0) then
                            let
                              val bs = List.tabulate (diam, fn i => Array.sub (bArr, i))
                              val cs = List.tabulate (diam, fn i => Array.sub (cArr, i + 1))
                            in
                              if List.exists (fn x => x < 0) bs orelse List.exists (fn x => x < 0) cs then
                                NONE
                              else
                                SOME (bs @ cs)
                            end
                          else NONE
                        end
                    end
              end
      end

  fun isBipartite (G csr : t) : (vertex list * vertex list) option =
    if GraphCsr.hasSelfLoops csr then NONE
    else
      let
        val n = GraphCsr.nodeCount csr
        val vw = GraphCsr.undirectedView (GraphCsr.fullView csr)
        val color = Array.array (n, ~1)
        fun bfs q =
          case Queue.dequeue q of
            NONE => true
          | SOME (u, qRest) =>
              let
                val cu = Array.sub (color, u)
                val other = 1 - cu
                fun step (v, _, (ok, qa)) =
                  if not ok then (false, qa)
                  else
                    let val cv = Array.sub (color, v)
                    in
                      if cv < 0 then
                        (Array.update (color, v, other); (true, Queue.enqueue (qa, v)))
                      else if cv = other then (true, qa)
                      else (false, qa)
                    end
                val (ok, qNext) = GraphCsr.viewFoldOut step (true, qRest) (vw, u)
              in
                ok andalso bfs qNext
              end
        fun checkAll u =
          if u >= n then true
          else if Array.sub (color, u) >= 0 then checkAll (u + 1)
          else
            (Array.update (color, u, 0);
             bfs (Queue.enqueue (Queue.empty, u)) andalso checkAll (u + 1))
      in
        if checkAll 0 then
          let
            fun collect (u, aRev, bRev) =
              if u >= n then (List.rev aRev, List.rev bRev)
              else if Array.sub (color, u) = 0 then collect (u + 1, (u + 1) :: aRev, bRev)
              else collect (u + 1, aRev, (u + 1) :: bRev)
          in
            SOME (collect (0, [], []))
          end
        else NONE
      end

  fun isConnected (G csr : t) : bool =
    let val n = GraphCsr.nodeCount csr
    in
      if n <= 1 then true
      else #count (GraphTraverse.wcc (GraphCsr.fullView csr)) = 1
    end

  fun girth (G csr : t) : int option =
    if GraphCsr.hasSelfLoops csr then SOME 1
    else
      let
        val n = GraphCsr.nodeCount csr
        val m = GraphCsr.edgeCount csr
        val vw = GraphCsr.undirectedView (GraphCsr.fullView csr)
        (* Check parallel edges in undirected projection *)
        val seenEdge = Array.array (n, ~1)
        fun hasMulti u =
          if u >= n then false
          else
            let
              val found =
                GraphCsr.viewFoldOut (fn (v, _, dup) =>
                  if dup then true
                  else if Array.sub (seenEdge, v) = u then true
                  else (Array.update (seenEdge, v, u); false)) false (vw, u)
            in
              found orelse hasMulti (u + 1)
            end
      in
        if m = 0 then NONE
        else if hasMulti 0 then SOME 2
        else
          let
            val dist = Array.array (n, ~1)
            val parent = Array.array (n, ~1)
            fun fromSource (s : int, best : int) : int =
              let
                val () = Array.modify (fn _ => ~1) dist
                val () = Array.modify (fn _ => ~1) parent
                val () = Array.update (dist, s, 0)
                fun bfs (q, curBest) =
                  case Queue.dequeue q of
                    NONE => curBest
                  | SOME (u, qRest) =>
                      let val du = Array.sub (dist, u)
                      in
                        if 2 * du + 1 >= curBest then curBest
                        else
                          let
                            val pu = Array.sub (parent, u)
                            val (qNext, bestNext) =
                              GraphCsr.viewFoldOut (fn (v, _, (qa, bAcc)) =>
                                let val dv = Array.sub (dist, v)
                                in
                                  if dv < 0 then
                                    (Array.update (dist, v, du + 1);
                                     Array.update (parent, v, u);
                                     (Queue.enqueue (qa, v), bAcc))
                                  else if v <> pu then
                                    (qa, Int.min (bAcc, du + dv + 1))
                                  else (qa, bAcc)
                                end) (qRest, curBest) (vw, u)
                          in
                            bfs (qNext, bestNext)
                          end
                      end
              in
                bfs (Queue.enqueue (Queue.empty, s), best)
              end
            val inf = n + 1
            fun loop (s, best) =
              if s >= n orelse best = 3 then best
              else loop (s + 1, fromSource (s, best))
            val ans = loop (0, inf)
          in
            if ans > n then NONE else SOME ans
          end
      end

  fun diameter (G csr : t) : int option =
    let val n = GraphCsr.nodeCount csr
    in
      if n = 0 then NONE
      else if n = 1 then SOME 0
      else
        let
          fun loop (u, best) =
            if u >= n then SOME best
            else
              let
                val dv = bfsDistances (csr, u)
                fun scan (v, mx) =
                  if v >= n then SOME mx
                  else
                    let val d = Vector.sub (dv, v)
                    in if d < 0 then NONE else scan (v + 1, Int.max (mx, d)) end
              in
                case scan (0, best) of
                  NONE => NONE
                | SOME best' => loop (u + 1, best')
              end
        in
          loop (0, 0)
        end
    end

  fun spectrum (g : t) : IntPoly.t =
    IntMat.charPoly (adjacencyMatrix g)

  fun complement (G csr : t) : t =
    let
      val n = GraphCsr.nodeCount csr
      val dir = GraphCsr.direction csr
      val adj = Array.tabulate (n, fn _ => Array.array (n, false))
      val m = GraphCsr.edgeCount csr
      fun mark e =
        if e >= m then ()
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (csr, e)
            val isD = GraphCsr.edgeDirected (csr, e)
            val () = Array.update (Array.sub (adj, u), v, true)
            val () = if not isD then Array.update (Array.sub (adj, v), u, true) else ()
          in
            mark (e + 1)
          end
      val () = mark 0
      val outDir = case dir of Directed => Directed | _ => Undirected
      fun collect (i, j, acc) =
        if i >= n then List.rev acc
        else if j >= n then collect (i + 1, if outDir = Undirected then i + 2 else 0, acc)
        else if i = j then collect (i, j + 1, acc)
        else if not (Array.sub (Array.sub (adj, i), j)) then collect (i, j + 1, (i + 1, j + 1) :: acc)
        else collect (i, j + 1, acc)
    in
      fromEdges outDir (n, collect (0, if outDir = Undirected then 1 else 0, []))
    end

  fun lineGraph (G csr : t) : t =
    let
      val m = GraphCsr.edgeCount csr
      val dir = GraphCsr.direction csr
      val eps = Vector.tabulate (m, fn e => GraphCsr.edgeEndpoints (csr, e))
    in
      case dir of
        Directed =>
          let
            fun collect (i, j, acc) =
              if i >= m then List.rev acc
              else if j >= m then collect (i + 1, 0, acc)
              else if i = j then collect (i, j + 1, acc)
              else
                let
                  val (_, v1) = Vector.sub (eps, i)
                  val (u2, _) = Vector.sub (eps, j)
                in
                  if v1 = u2 then collect (i, j + 1, (i + 1, j + 1) :: acc)
                  else collect (i, j + 1, acc)
                end
          in
            fromEdges Directed (m, collect (0, 0, []))
          end
      | _ =>
          let
            fun share ((a, b), (c, d)) = a = c orelse a = d orelse b = c orelse b = d
            fun collect (i, j, acc) =
              if i >= m then List.rev acc
              else if j >= m then collect (i + 1, i + 2, acc)
              else if share (Vector.sub (eps, i), Vector.sub (eps, j)) then
                collect (i, j + 1, (i + 1, j + 1) :: acc)
              else collect (i, j + 1, acc)
          in
            fromEdges Undirected (m, collect (0, 1, []))
          end
    end

  fun cartesianProduct (G c1 : t, G c2 : t) : t =
    let
      val n1 = GraphCsr.nodeCount c1
      val n2 = GraphCsr.nodeCount c2
      val m1 = GraphCsr.edgeCount c1
      val m2 = GraphCsr.edgeCount c2
      val d1 = GraphCsr.direction c1
      val d2 = GraphCsr.direction c2
      val outDir =
        if d1 = Undirected andalso d2 = Undirected then Undirected
        else if d1 = Directed andalso d2 = Directed then Directed
        else Mixed
      fun vid (i, j) = i * n2 + j
      fun collect1 (e, j, acc) =
        if e >= m1 then acc
        else if j >= n2 then collect1 (e + 1, 0, acc)
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (c1, e)
            val isD = GraphCsr.edgeDirected (c1, e)
          in
            collect1 (e, j + 1, {src = vid (u, j), dst = vid (v, j), weight = 1.0, directed = isD} :: acc)
          end
      fun collect2 (e, i, acc) =
        if e >= m2 then acc
        else if i >= n1 then collect2 (e + 1, 0, acc)
        else
          let
            val (u, v) = GraphCsr.edgeEndpoints (c2, e)
            val isD = GraphCsr.edgeDirected (c2, e)
          in
            collect2 (e, i + 1, {src = vid (i, u), dst = vid (i, v), weight = 1.0, directed = isD} :: acc)
          end
      val allEdges = collect2 (0, 0, collect1 (0, 0, []))
    in
      G (GraphCsr.fromEdges {direction = outDir, nodeCount = n1 * n2, edges = allEdges})
    end

  (* ---- Isomorphism, automorphisms, colorings, and cliques ---- *)

  fun orbitsFromRepVector (n : int, repVec : int vector) : int list list =
    let
      val mp =
        let
          fun go (i, m) =
            if i >= n then m
            else
              let
                val r = Vector.sub (repVec, i)
                val cur = case IntMap.find (m, r) of NONE => [] | SOME xs => xs
              in
                go (i + 1, IntMap.insert (m, r, (i + 1) :: cur))
              end
        in
          go (0, IntMap.empty)
        end
    in
      ListSort.sort cmpIntList (List.map (fn (_, xs) => List.rev xs) (IntMap.toList mp))
    end

  fun automorphismGroup (G csr : t) : aut_group =
    let
      val n = GraphCsr.nodeCount csr
    in
      if n = 0 then
        {generators = [], order = z1, orbits = []}
      else
        let
          val res =
            GraphIso.canonicalNauty
              {limits = GraphLimits.defaultLimits, nodeColors = NONE}
              (GraphCsr.fullView csr)
          val gens =
            List.map (fn g =>
              Perm.fromImages (Vector.tabulate (n, fn i => Vector.sub (g, i) + 1)))
              (#generators res)
        in
          {
            generators = gens,
            order = #groupSize res,
            orbits = orbitsFromRepVector (n, #orbits res)
          }
        end
    end

  fun canonicalForm (G csr : t) : t * Perm.t =
    let
      val n = GraphCsr.nodeCount csr
    in
      if n = 0 then (G csr, Perm.identity 0)
      else
        let
          val vw = GraphCsr.fullView csr
          val res =
            GraphIso.canonicalNauty
              {limits = GraphLimits.defaultLimits, nodeColors = NONE}
              vw
          val ord = #canonicalOrder res
          val canonCsr = GraphIso.canonicalForm (vw, ord)
          val origToNew = Array.array (n, 0)
          val () = Vector.appi (fn (pos, u) => Array.update (origToNew, u, pos)) ord
          val perm = Perm.fromImages (Vector.tabulate (n, fn u => Array.sub (origToNew, u) + 1))
        in
          (G canonCsr, perm)
        end
    end

  fun csrCanonEqual (c1 : GraphCsr.t, c2 : GraphCsr.t) : bool =
    if GraphCsr.nodeCount c1 <> GraphCsr.nodeCount c2
       orelse GraphCsr.edgeCount c1 <> GraphCsr.edgeCount c2
       orelse GraphCsr.direction c1 <> GraphCsr.direction c2 then false
    else
      let
        val m = GraphCsr.edgeCount c1
        fun cmpE ((u1, v1, d1), (u2, v2, d2)) =
          case Int.compare (u1, u2) of
            EQUAL =>
              (case Int.compare (v1, v2) of
                 EQUAL =>
                   (case (d1, d2) of
                      (false, true) => LESS
                    | (true, false) => GREATER
                    | _ => EQUAL)
               | o2 => o2)
          | o1 => o1
        fun extract c =
          ListSort.sort cmpE (List.tabulate (m, fn e =>
            let
              val (u, v) = GraphCsr.edgeEndpoints (c, e)
              val d = GraphCsr.edgeDirected (c, e)
            in
              if d orelse u <= v then (u, v, d) else (v, u, d)
            end))
      in
        extract c1 = extract c2
      end

  fun isIsomorphic (g1 : t, g2 : t) : Perm.t option =
    if order g1 <> order g2
       orelse size g1 <> size g2
       orelse direction g1 <> direction g2
       orelse degreeSequence g1 <> degreeSequence g2 then NONE
    else if order g1 = 0 then SOME (Perm.identity 0)
    else
      let
        val (G c1, p1) = canonicalForm g1
        val (G c2, p2) = canonicalForm g2
      in
        if csrCanonEqual (c1, c2) then
          SOME (Perm.compose (p1, Perm.inv p2))
        else NONE
      end

  fun chromaticNumber (lim : GraphLimits.limits) (G csr : t) : int =
    if GraphCsr.nodeCount csr = 0 then 0
    else #numColors (GraphExact.exactColoring lim (GraphCsr.fullView csr))

  fun maxClique (lim : GraphLimits.limits) (G csr : t) : vertex list =
    if GraphCsr.nodeCount csr = 0 then []
    else List.map (fn u => u + 1) (#nodes (GraphExact.maxClique lim (GraphCsr.fullView csr)))

  fun cliqueNumber (lim : GraphLimits.limits) (g : t) : int =
    List.length (maxClique lim g)

  fun independenceNumber (lim : GraphLimits.limits) (G csr : t) : int =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      val adj = Array.tabulate (n, fn _ => Array.array (n, false))
      fun mark e =
        if e >= m then ()
        else
          let val (u, v) = GraphCsr.edgeEndpoints (csr, e)
          in
            Array.update (Array.sub (adj, u), v, true);
            Array.update (Array.sub (adj, v), u, true);
            mark (e + 1)
          end
      val () = mark 0
      fun collect (i, j, acc) =
        if i >= n then List.rev acc
        else if j >= n then collect (i + 1, i + 2, acc)
        else if not (Array.sub (Array.sub (adj, i), j)) then collect (i, j + 1, (i + 1, j + 1) :: acc)
        else collect (i, j + 1, acc)
      val compUndir = fromEdges Undirected (n, collect (0, 1, []))
    in
      cliqueNumber lim compUndir
    end

  (* ---- Pure functional Chromatic Polynomial & Tutte Polynomial (ZERO ref!) ---- *)

  fun extractSimpleUndir (csr : GraphCsr.t) : int * (int * int) list * bool =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      fun loop (e, acc, hasLoop) =
        if e >= m then (n, sortUniquePairs acc, hasLoop)
        else
          let val (u, v) = GraphCsr.edgeEndpoints (csr, e)
          in
            if u = v then loop (e + 1, acc, true)
            else if u < v then loop (e + 1, (u, v) :: acc, hasLoop)
            else loop (e + 1, (v, u) :: acc, hasLoop)
          end
    in
      loop (0, [], false)
    end

  fun extractMultiUndir (csr : GraphCsr.t) : int * (int * int) list =
    let
      val n = GraphCsr.nodeCount csr
      val m = GraphCsr.edgeCount csr
      fun loop (e, acc) =
        if e >= m then (n, ListSort.sort cmpPair acc)
        else
          let val (u, v) = GraphCsr.edgeEndpoints (csr, e)
          in
            if u <= v then loop (e + 1, (u, v) :: acc)
            else loop (e + 1, (v, u) :: acc)
          end
    in
      loop (0, [])
    end

  (* Connected components of an undirected multigraph (n, edges), pure (no ref). *)
  fun connectedComponents (n : int, edges : (int * int) list) : (int * (int * int) list) list =
    let
      val adjArr = Array.array (n, [] : int list)
      val () =
        List.app (fn (u, v) =>
          if u <> v then
            (Array.update (adjArr, u, v :: Array.sub (adjArr, u));
             Array.update (adjArr, v, u :: Array.sub (adjArr, v)))
          else ()) edges
      val compOf = Array.array (n, ~1)
      val localIdx = Array.array (n, 0)
      fun assign (u, cid) =
        let
          val () = Array.update (compOf, u, cid)
          val () = Array.update (localIdx, u, 0)
          fun bfs (q, nextLocal) =
            case Queue.dequeue q of
              NONE => nextLocal
            | SOME (x, qRest) =>
                let
                  val (q', nl') =
                    List.foldl (fn (y, (qa, nl)) =>
                      if Array.sub (compOf, y) < 0 then
                        (Array.update (compOf, y, cid);
                         Array.update (localIdx, y, nl);
                         (Queue.enqueue (qa, y), nl + 1))
                      else (qa, nl)) (qRest, nextLocal) (Array.sub (adjArr, x))
                in
                  bfs (q', nl')
                end
        in
          bfs (Queue.enqueue (Queue.empty, u), 1)
        end
      fun discover (u, cid, revSizes) =
        if u >= n then (cid, Vector.fromList (List.rev revSizes))
        else if Array.sub (compOf, u) >= 0 then discover (u + 1, cid, revSizes)
        else
          let val sz = assign (u, cid)
          in discover (u + 1, cid + 1, sz :: revSizes) end
      val (nComps, sizes) = discover (0, 0, [])
      val compEdges = Array.array (nComps, [] : (int * int) list)
      val () =
        List.app (fn (u, v) =>
          let
            val c = Array.sub (compOf, u)
            val lu = Array.sub (localIdx, u)
            val lv = Array.sub (localIdx, v)
            val e = if lu <= lv then (lu, lv) else (lv, lu)
          in
            Array.update (compEdges, c, e :: Array.sub (compEdges, c))
          end) edges
    in
      List.tabulate (nComps, fn c =>
        (Vector.sub (sizes, c), ListSort.sort cmpPair (Array.sub (compEdges, c))))
    end

  (* Decompose a connected loopless multigraph (n, edges) into biconnected blocks
     using iterative/pure Tarjan DFS (zero ref!). Returns list of (blockN, sortedBlockEdges). *)
  fun biconnectedBlocks (n : int, edges : (int * int) list) : (int * (int * int) list) list =
    if n <= 1 orelse List.null edges then []
    else
      let
        val edgeVec = Vector.fromList edges
        val m = Vector.length edgeVec
        val adjArr = Array.array (n, [] : (int * int) list)
        fun fillAdj ei =
          if ei >= m then ()
          else
            let val (u, v) = Vector.sub (edgeVec, ei)
            in
              Array.update (adjArr, u, (v, ei) :: Array.sub (adjArr, u));
              Array.update (adjArr, v, (u, ei) :: Array.sub (adjArr, v));
              fillAdj (ei + 1)
            end
        val () = fillAdj 0
        val disc = Array.array (n, ~1)
        val low = Array.array (n, ~1)

        fun popBlock (targetEi : int, stk : int list, acc : int list) : int list * int list =
          case stk of
            [] => (acc, [])
          | ei :: rest =>
              if ei = targetEi then (ei :: acc, rest)
              else popBlock (targetEi, rest, ei :: acc)

        fun dfs (u : int, parentEi : int, timer : int, estk : int list, blocks : int list list)
            : int * int list * int list list =
          let
            val () = Array.update (disc, u, timer)
            val () = Array.update (low, u, timer)
            val du = timer
            fun scan ([], t, stk, blks) = (t, stk, blks)
              | scan ((v, ei) :: rest, t, stk, blks) =
                  if ei = parentEi then scan (rest, t, stk, blks)
                  else
                    let val dv = Array.sub (disc, v)
                    in
                      if dv < 0 then
                        let
                          val (t', stk', blks') = dfs (v, ei, t, ei :: stk, blks)
                          val lv = Array.sub (low, v)
                          val lu = Array.sub (low, u)
                          val () = if lv < lu then Array.update (low, u, lv) else ()
                        in
                          if lv >= du then
                            let val (blkEis, stkRem) = popBlock (ei, stk', [])
                            in scan (rest, t', stkRem, blkEis :: blks') end
                          else
                            scan (rest, t', stk', blks')
                        end
                      else if dv < du then
                        let
                          val lu = Array.sub (low, u)
                          val () = if dv < lu then Array.update (low, u, dv) else ()
                        in
                          scan (rest, t, ei :: stk, blks)
                        end
                      else
                        scan (rest, t, stk, blks)
                    end
          in
            scan (Array.sub (adjArr, u), timer + 1, estk, blocks)
          end

        val (_, remStk, rawBlocks0) = dfs (0, ~1, 0, [], [])
        val rawBlocks = if List.null remStk then rawBlocks0 else remStk :: rawBlocks0

        (* Compact each block's vertex ids to 0..bn-1 *)
        val remap = Array.array (n, ~1)
        fun compactBlock (eis : int list) : int * (int * int) list =
          let
            fun collectPts ([], pts, nextV) = (pts, nextV)
              | collectPts (ei :: rest, pts, nextV) =
                  let
                    val (u, v) = Vector.sub (edgeVec, ei)
                    val (pts1, nv1) =
                      if Array.sub (remap, u) < 0 then
                        (Array.update (remap, u, nextV); (u :: pts, nextV + 1))
                      else (pts, nextV)
                    val (pts2, nv2) =
                      if Array.sub (remap, v) < 0 then
                        (Array.update (remap, v, nv1); (v :: pts1, nv1 + 1))
                      else (pts1, nv1)
                  in
                    collectPts (rest, pts2, nv2)
                  end
            val (usedPts, bn) = collectPts (eis, [], 0)
            val bEdges =
              ListSort.sort cmpPair (List.map (fn ei =>
                let
                  val (u, v) = Vector.sub (edgeVec, ei)
                  val lu = Array.sub (remap, u)
                  val lv = Array.sub (remap, v)
                in
                  if lu <= lv then (lu, lv) else (lv, lu)
                end) eis)
            val () = List.app (fn p => Array.update (remap, p, ~1)) usedPts
          in
            (bn, bEdges)
          end
      in
        List.map compactBlock rawBlocks
      end

  (* Canonical degree-order relabeling of a simple/multigraph key for memoization. *)
  fun normalizeKey (n : int, edges : (int * int) list) : int * (int * int) list =
    let
      val deg = Array.array (n, 0)
      val () =
        List.app (fn (u, v) =>
          (Array.update (deg, u, Array.sub (deg, u) + 1);
           Array.update (deg, v, Array.sub (deg, v) + 1))) edges
      val verts =
        ListSort.sort (fn (a, b) =>
          case Int.compare (Array.sub (deg, a), Array.sub (deg, b)) of
            EQUAL => Int.compare (a, b)
          | ord => ord) (List.tabulate (n, fn i => i))
      val remap = Array.array (n, 0)
      fun fill (_, []) = ()
        | fill (idx, v :: rest) = (Array.update (remap, v, idx); fill (idx + 1, rest))
      val () = fill (0, verts)
      val es' =
        ListSort.sort cmpPair (List.map (fn (u, v) =>
          let
            val lu = Array.sub (remap, u)
            val lv = Array.sub (remap, v)
          in
            if lu <= lv then (lu, lv) else (lv, lu)
          end) edges)
    in
      (n, es')
    end

  (* Check if a simple connected graph is chordal via Maximum Cardinality Search
     and compute its exact chromatic polynomial if so: prod_i (x - |earlier clique nbrs|). *)
  fun chordalChromPolyOpt (n : int, edges : (int * int) list) : IntPoly.t option =
    let
      val adjMat = Array.tabulate (n, fn _ => Array.array (n, false))
      val adjList = Array.array (n, [] : int list)
      val () =
        List.app (fn (u, v) =>
          (Array.update (Array.sub (adjMat, u), v, true);
           Array.update (Array.sub (adjMat, v), u, true);
           Array.update (adjList, u, v :: Array.sub (adjList, u));
           Array.update (adjList, v, u :: Array.sub (adjList, v)))) edges
      val weight = Array.array (n, 0)
      val placed = Array.array (n, false)
      val posOf = Array.array (n, ~1)
      fun mcsStep (step, revOrder) =
        if step >= n then List.rev revOrder
        else
          let
            fun findBest (u, bestU, bestW) =
              if u >= n then bestU
              else if Array.sub (placed, u) then findBest (u + 1, bestU, bestW)
              else
                let val w = Array.sub (weight, u)
                in
                  if bestU < 0 orelse w > bestW then findBest (u + 1, u, w)
                  else findBest (u + 1, bestU, bestW)
                end
            val uBest = findBest (0, ~1, ~1)
            val () = Array.update (placed, uBest, true)
            val () = Array.update (posOf, uBest, step)
            val () =
              List.app (fn v =>
                if not (Array.sub (placed, v)) then
                  Array.update (weight, v, Array.sub (weight, v) + 1)
                else ()) (Array.sub (adjList, uBest))
          in
            mcsStep (step + 1, uBest :: revOrder)
          end
      val orderList = mcsStep (0, [])
      (* Verify that for every u in orderList, earlier neighbors form a clique *)
      fun isClique [] = true
        | isClique (a :: rest) =
            List.all (fn b => Array.sub (Array.sub (adjMat, a), b)) rest
            andalso isClique rest
      fun checkAndPoly ([], polyAcc) = SOME polyAcc
        | checkAndPoly (u :: rest, polyAcc) =
            let
              val pu = Array.sub (posOf, u)
              val earlier = List.filter (fn v => Array.sub (posOf, v) < pu) (Array.sub (adjList, u))
            in
              if isClique earlier then
                let
                  val d = List.length earlier
                  val fac = IntPoly.sub (IntPoly.x, IntPoly.const (IntInf.fromInt d))
                in
                  checkAndPoly (rest, IntPoly.mul (polyAcc, fac))
                end
              else NONE
            end
    in
      checkAndPoly (orderList, IntPoly.one)
    end

  fun fallingFactorialPoly (n : int) : IntPoly.t =
    let
      fun go (k, acc) =
        if k >= n then acc
        else go (k + 1, IntPoly.mul (acc, IntPoly.sub (IntPoly.x, IntPoly.const (IntInf.fromInt k))))
    in
      go (0, IntPoly.one)
    end

  fun cycleChromPoly (n : int) : IntPoly.t =
    let
      val xm1 = IntPoly.sub (IntPoly.x, IntPoly.one)
      val p1 = IntPoly.pow (xm1, n)
    in
      if n mod 2 = 0 then IntPoly.add (p1, xm1)
      else IntPoly.sub (p1, xm1)
    end

  fun contractSimple (n : int, edges : (int * int) list, uKeep : int, vDrop : int) : int * (int * int) list =
    let
      fun remap x =
        if x = vDrop then (if uKeep < vDrop then uKeep else uKeep - 1)
        else if x < vDrop then x
        else x - 1
      val raw =
        List.foldl (fn ((a, b), acc) =>
          let
            val ra = remap a
            val rb = remap b
          in
            if ra = rb then acc
            else if ra < rb then (ra, rb) :: acc
            else (rb, ra) :: acc
          end) [] edges
    in
      (n - 1, sortUniquePairs raw)
    end

  fun chromaticPolynomial (G csr : t) : IntPoly.t =
    let
      val oper = "AlgGraph.chromaticPolynomial"
      val stepLimit = 200000
      val (n0, edges0, hasLoop) = extractSimpleUndir csr
    in
      if hasLoop then IntPoly.zero
      else if n0 = 0 then IntPoly.one
      else
        let
          val xm1 = IntPoly.sub (IntPoly.x, IntPoly.one)

          fun solveBlock (n : int, edges : (int * int) list,
                          memo : IntPoly.t GraphKeyMap.map, steps : int)
              : IntPoly.t * IntPoly.t GraphKeyMap.map * int =
            if steps > stepLimit then
              MathError.raiseError (MathError.Budget, oper, "chromatic polynomial exceeded recursion budget")
            else
              let
                val m = List.length edges
                val maxE = (n * (n - 1)) div 2
              in
                if m = 0 then (IntPoly.pow (IntPoly.x, n), memo, steps)
                else if n = 2 then (IntPoly.mul (IntPoly.x, xm1), memo, steps)
                else if m = maxE then (fallingFactorialPoly n, memo, steps)
                else if m = n - 1 then
                  (IntPoly.mul (IntPoly.x, IntPoly.pow (xm1, n - 1)), memo, steps)
                else if m = n andalso
                        let
                          val deg = Array.array (n, 0)
                          val () =
                            List.app (fn (u, v) =>
                              (Array.update (deg, u, Array.sub (deg, u) + 1);
                               Array.update (deg, v, Array.sub (deg, v) + 1))) edges
                          fun all2 i = i >= n orelse (Array.sub (deg, i) = 2 andalso all2 (i + 1))
                        in all2 0 end then
                  (cycleChromPoly n, memo, steps)
                else
                  case chordalChromPolyOpt (n, edges) of
                    SOME p => (p, memo, steps)
                  | NONE =>
                      let
                        val key = normalizeKey (n, edges)
                      in
                        case GraphKeyMap.find (memo, key) of
                          SOME cached => (cached, memo, steps)
                        | NONE =>
                            let
                              val (resPoly, memo2, st2) =
                                if 2 * m > maxE then
                                  (* Dense branch: addition-contraction on a non-edge (u, v) *)
                                  let
                                    val adj = Array.tabulate (n, fn _ => Array.array (n, false))
                                    val () =
                                      List.app (fn (a, b) =>
                                        (Array.update (Array.sub (adj, a), b, true);
                                         Array.update (Array.sub (adj, b), a, true))) edges
                                    fun findNonEdge (i, j) =
                                      if j >= n then findNonEdge (i + 1, i + 2)
                                      else if not (Array.sub (Array.sub (adj, i), j)) then (i, j)
                                      else findNonEdge (i, j + 1)
                                    val (u, v) = findNonEdge (0, 1)
                                    val addEdges = sortUniquePairs ((u, v) :: edges)
                                    val (pAdd, m1, s1) = solveGeneral (n, addEdges, memo, steps + 1)
                                    val (cn, cEdges) = contractSimple (n, edges, u, v)
                                    val (pCon, m2, s2) = solveGeneral (cn, cEdges, m1, s1 + 1)
                                  in
                                    (IntPoly.add (pAdd, pCon), m2, s2)
                                  end
                                else
                                  (* Sparse branch: deletion-contraction on highest-degree-sum edge *)
                                  let
                                    val deg = Array.array (n, 0)
                                    val () =
                                      List.app (fn (a, b) =>
                                        (Array.update (deg, a, Array.sub (deg, a) + 1);
                                         Array.update (deg, b, Array.sub (deg, b) + 1))) edges
                                    val bestEdge =
                                      List.foldl (fn (e as (a, b), best as (ba, bb)) =>
                                        if Array.sub (deg, a) + Array.sub (deg, b)
                                           > Array.sub (deg, ba) + Array.sub (deg, bb)
                                        then e else best) (List.hd edges) (List.tl edges)
                                    val (u, v) = bestEdge
                                    val delEdges = List.filter (fn e => e <> bestEdge) edges
                                    val (pDel, m1, s1) = solveGeneral (n, delEdges, memo, steps + 1)
                                    val (cn, cEdges) = contractSimple (n, delEdges, u, v)
                                    val (pCon, m2, s2) = solveGeneral (cn, cEdges, m1, s1 + 1)
                                  in
                                    (IntPoly.sub (pDel, pCon), m2, s2)
                                  end
                            in
                              (resPoly, GraphKeyMap.insert (memo2, key, resPoly), st2)
                            end
                      end
              end

          and solveConnected (n : int, edges : (int * int) list,
                              memo : IntPoly.t GraphKeyMap.map, steps : int)
              : IntPoly.t * IntPoly.t GraphKeyMap.map * int =
            if n = 1 then (IntPoly.x, memo, steps)
            else if List.length edges = n - 1 then
              (IntPoly.mul (IntPoly.x, IntPoly.pow (xm1, n - 1)), memo, steps)
            else
              let
                val blocks = biconnectedBlocks (n, edges)
              in
                case blocks of
                  [] => (IntPoly.pow (IntPoly.x, n), memo, steps)
                | [(bn, bes)] => solveBlock (bn, bes, memo, steps)
                | (b0n, b0es) :: restBlks =>
                    let
                      val (p0, m0, s0) = solveBlock (b0n, b0es, memo, steps)
                      fun mulRest ([], accP, mm, ss) = (accP, mm, ss)
                        | mulRest ((bn, bes) :: rs, accP, mm, ss) =
                            let
                              val (pb, mm', ss') = solveBlock (bn, bes, mm, ss)
                              val pbDivX = Option.valOf (IntPoly.exactDiv (pb, IntPoly.x))
                            in
                              mulRest (rs, IntPoly.mul (accP, pbDivX), mm', ss')
                            end
                    in
                      mulRest (restBlks, p0, m0, s0)
                    end
              end

          and solveGeneral (n : int, edges : (int * int) list,
                            memo : IntPoly.t GraphKeyMap.map, steps : int)
              : IntPoly.t * IntPoly.t GraphKeyMap.map * int =
            if List.null edges then (IntPoly.pow (IntPoly.x, n), memo, steps)
            else
              let
                val comps = connectedComponents (n, edges)
                fun go ([], accP, mm, ss) = (accP, mm, ss)
                  | go ((cn, ces) :: rs, accP, mm, ss) =
                      let val (pc, mm', ss') = solveConnected (cn, ces, mm, ss)
                      in go (rs, IntPoly.mul (accP, pc), mm', ss') end
              in
                go (comps, IntPoly.one, memo, steps)
              end

          val (poly, _, _) = solveGeneral (n0, edges0, GraphKeyMap.empty, 0)
        in
          poly
        end
    end

  (* ---- Pure functional bivariate Tutte Polynomial T(G; x, y) in Z[x, y] (ZERO ref!) ---- *)

  val tutteSpec : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}

  fun tutteContract (n : int, edges : (int * int) list, uKeep : int, vDrop : int, dropAllUV : bool)
      : int * (int * int) list =
    let
      fun remap x =
        if x = vDrop then (if uKeep < vDrop then uKeep else uKeep - 1)
        else if x < vDrop then x
        else x - 1
      fun step ([], droppedOne, acc) = (n - 1, ListSort.sort cmpPair acc)
        | step ((a, b) :: rest, droppedOne, acc) =
            if (a = uKeep andalso b = vDrop) orelse (a = vDrop andalso b = uKeep) then
              if dropAllUV then step (rest, true, acc)
              else if not droppedOne then step (rest, true, acc)
              else
                let val ra = remap a
                in step (rest, true, (ra, ra) :: acc) end
            else
              let
                val ra = remap a
                val rb = remap b
                val e = if ra <= rb then (ra, rb) else (rb, ra)
              in
                step (rest, droppedOne, e :: acc)
              end
    in
      step (edges, false, [])
    end

  fun tuttePolynomial (G csr : t) : IntInf.int MPoly.mpoly =
    let
      val oper = "AlgGraph.tuttePolynomial"
      val stepLimit = 200000
      val zCtx = RingCtx.intRingCtx
      val pOne = MPoly.const zCtx (tutteSpec, z1)
      val pX = MPoly.var zCtx (tutteSpec, 0)
      val pY = MPoly.var zCtx (tutteSpec, 1)
      fun pAdd (a, b) = MPoly.add zCtx (a, b)
      fun pMul (a, b) = MPoly.mul zCtx (a, b)
      fun pPow (a, k) = MPoly.pow zCtx (a, k)

      (* y + y^2 + ... + y^(k-1) for k >= 2 *)
      fun sumYPowers (lo : int, hi : int) : IntInf.int MPoly.mpoly =
        let
          fun go (e, acc) =
            if e > hi then acc
            else go (e + 1, (z1, Vector.fromList [0, e]) :: acc)
        in
          MPoly.fromTerms zCtx (tutteSpec, go (lo, []))
        end

      (* x + x^2 + ... + x^(n-1) + y for simple cycle C_n *)
      fun cycleTutte (n : int) : IntInf.int MPoly.mpoly =
        let
          fun go (e, acc) =
            if e >= n then acc
            else go (e + 1, (z1, Vector.fromList [e, 0]) :: acc)
        in
          MPoly.fromTerms zCtx (tutteSpec, (z1, Vector.fromList [0, 1]) :: go (1, []))
        end

      (* x + y + y^2 + ... + y^(k-1) for k-edge dipole D_k *)
      fun dipoleTutte (k : int) : IntInf.int MPoly.mpoly =
        if k = 1 then pX
        else pAdd (pX, sumYPowers (1, k - 1))

      (* Find a parallel edge with multiplicity k >= 2 if one exists in sorted edge list. *)
      fun findParallel (es : (int * int) list) : ((int * int) * int) option =
        case es of
          [] => NONE
        | e :: rest =>
            let
              fun run (xs, cnt) =
                case xs of
                  x :: xs' => if x = e then run (xs', cnt + 1) else (cnt, xs)
                | [] => (cnt, [])
              val (cnt, tail) = run (rest, 1)
            in
              if cnt >= 2 then SOME (e, cnt) else findParallel tail
            end

      fun dropCopies (target : int * int, keepOne : bool, es : (int * int) list) : (int * int) list =
        let
          fun go ([], kept, revAcc) = List.rev revAcc
            | go (e :: rest, kept, revAcc) =
                if e = target then
                  if keepOne andalso not kept then go (rest, true, e :: revAcc)
                  else go (rest, kept, revAcc)
                else go (rest, kept, e :: revAcc)
        in
          go (es, false, [])
        end

      fun solveBlock (n : int, edges : (int * int) list,
                      memo : IntInf.int MPoly.mpoly GraphKeyMap.map, steps : int)
          : IntInf.int MPoly.mpoly * IntInf.int MPoly.mpoly GraphKeyMap.map * int =
        if steps > stepLimit then
          MathError.raiseError (MathError.Budget, oper, "Tutte polynomial exceeded recursion budget")
        else
          let val m = List.length edges
          in
            if m = 0 then (pOne, memo, steps)
            else if m = 1 then (pX, memo, steps)
            else if n = 2 then (dipoleTutte m, memo, steps)
            else if m = n andalso not (Option.isSome (findParallel edges)) andalso
                    let
                      val deg = Array.array (n, 0)
                      val () =
                        List.app (fn (u, v) =>
                          (Array.update (deg, u, Array.sub (deg, u) + 1);
                           Array.update (deg, v, Array.sub (deg, v) + 1))) edges
                      fun all2 i = i >= n orelse (Array.sub (deg, i) = 2 andalso all2 (i + 1))
                    in all2 0 end then
              (cycleTutte n, memo, steps)
            else
              let val key = normalizeKey (n, edges)
              in
                case GraphKeyMap.find (memo, key) of
                  SOME cached => (cached, memo, steps)
                | NONE =>
                    let
                      val (resPoly, memo2, st2) =
                        case findParallel edges of
                          SOME (e as (u, v), k) =>
                            (* T(G_k) = T(G_1) + (y + y^2 + ... + y^(k-1)) * T(G' / e) *)
                            let
                              val g1Edges = dropCopies (e, true, edges)
                              val (p1, m1, s1) = solveGeneral (n, g1Edges, memo, steps + 1)
                              val (cn, cEdges) = tutteContract (n, edges, u, v, true)
                              val (pc, m2, s2) = solveGeneral (cn, cEdges, m1, s1 + 1)
                              val yFactor = sumYPowers (1, k - 1)
                            in
                              (pAdd (p1, pMul (yFactor, pc)), m2, s2)
                            end
                        | NONE =>
                            (* All edges simple: prefer an edge incident to a degree-2 vertex,
                               else highest degree sum. *)
                            let
                              val deg = Array.array (n, 0)
                              val () =
                                List.app (fn (a, b) =>
                                  (Array.update (deg, a, Array.sub (deg, a) + 1);
                                   Array.update (deg, b, Array.sub (deg, b) + 1))) edges
                              val pickOpt =
                                List.find (fn (a, b) =>
                                  Array.sub (deg, a) = 2 orelse Array.sub (deg, b) = 2) edges
                              val e as (u, v) =
                                case pickOpt of
                                  SOME e2 => e2
                                | NONE =>
                                    List.foldl (fn (cand as (a, b), best as (ba, bb)) =>
                                      if Array.sub (deg, a) + Array.sub (deg, b)
                                         > Array.sub (deg, ba) + Array.sub (deg, bb)
                                      then cand else best) (List.hd edges) (List.tl edges)
                              val delEdges = dropCopies (e, false, edges)
                              val (pDel, m1, s1) = solveGeneral (n, delEdges, memo, steps + 1)
                              val (cn, cEdges) = tutteContract (n, edges, u, v, true)
                              val (pCon, m2, s2) = solveGeneral (cn, cEdges, m1, s1 + 1)
                            in
                              (pAdd (pDel, pCon), m2, s2)
                            end
                    in
                      (resPoly, GraphKeyMap.insert (memo2, key, resPoly), st2)
                    end
              end
          end

      and solveGeneral (n : int, edges : (int * int) list,
                        memo : IntInf.int MPoly.mpoly GraphKeyMap.map, steps : int)
          : IntInf.int MPoly.mpoly * IntInf.int MPoly.mpoly GraphKeyMap.map * int =
        let
          (* Strip self-loops first: each loop multiplies by y *)
          fun splitLoops ([], nLoops, revNonLoops) = (nLoops, List.rev revNonLoops)
            | splitLoops ((u, v) :: rest, nLoops, revNonLoops) =
                if u = v then splitLoops (rest, nLoops + 1, revNonLoops)
                else splitLoops (rest, nLoops, (u, v) :: revNonLoops)
          val (nLoops, nonLoops) = splitLoops (edges, 0, [])
          val loopFactor = if nLoops = 0 then pOne else pPow (pY, nLoops)
        in
          if List.null nonLoops then (loopFactor, memo, steps)
          else
            let
              val comps = connectedComponents (n, nonLoops)
              fun goComps ([], accP, mm, ss) = (accP, mm, ss)
                | goComps ((cn, ces) :: rs, accP, mm, ss) =
                    if List.null ces then goComps (rs, accP, mm, ss)
                    else
                      let
                        val blks = biconnectedBlocks (cn, ces)
                        fun goBlks ([], bAcc, bM, bS) = (bAcc, bM, bS)
                          | goBlks ((bn, bes) :: brs, bAcc, bM, bS) =
                              let val (pb, bM', bS') = solveBlock (bn, bes, bM, bS)
                              in goBlks (brs, pMul (bAcc, pb), bM', bS') end
                        val (pc, mm', ss') = goBlks (blks, accP, mm, ss)
                      in
                        goComps (rs, pc, mm', ss')
                      end
            in
              goComps (comps, loopFactor, memo, steps)
            end
        end

      val (n0, edges0) = extractMultiUndir csr
      val (poly, _, _) = solveGeneral (n0, edges0, GraphKeyMap.empty, 0)
    in
      poly
    end

  (* ---- Multigraphs and multidigraphs (H163) ---- *)

  fun multiFromEdges (dir : direction) (n : int, edges : (vertex * vertex) list) : multi =
    let
      val oper = "AlgGraph.multiFromEdges"
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, oper, "vertex count must be >= 0")
        else ()
      val nodes = List.tabulate (n, fn i => i + 1)
      fun prep (_, [], revAcc) = List.rev revAcc
        | prep (eid, (u, v) :: rest, revAcc) =
            let
              val () = validateVertex (oper, n, u)
              val () = validateVertex (oper, n, v)
            in
              prep (eid + 1, rest, (u - 1, v - 1, eid) :: revAcc)
            end
      val es = prep (0, edges, [])
      val g =
        case dir of
          Mixed =>
            Graph.fromMixedEdges {
              nodes = nodes,
              edges = List.map (fn (u, v, eid) => {src = u, dst = v, data = eid, directed = true}) es
            }
        | _ =>
            Graph.fromEdges dir {nodes = nodes, edges = es}
    in
      M g
    end

  fun multiToGraph (M g : multi) : (int, int) Graph.t = g

  fun multiFromGraph (g : ('n, 'e) Graph.t) : multi =
    let
      val origNodes = Graph.nodeIds g
      val n = List.length origNodes
      val idMap =
        let
          fun go (_, [], mp) = mp
            | go (idx, u :: rest, mp) = go (idx + 1, rest, IntMap.insert (mp, u, idx))
        in
          go (0, origNodes, IntMap.empty)
        end
      val nodes = List.tabulate (n, fn i => i + 1)
      val origEdges = Graph.edges g
      val dir = Graph.direction g
      val g' =
        case dir of
          Mixed =>
            let
              fun prep (_, [], revAcc) = List.rev revAcc
                | prep (eid, (_, {src, dst, directed, ...}) :: rest, revAcc) =
                    let
                      val s = Option.valOf (IntMap.find (idMap, src))
                      val d = Option.valOf (IntMap.find (idMap, dst))
                    in
                      prep (eid + 1, rest, {src = s, dst = d, data = eid, directed = directed} :: revAcc)
                    end
            in
              Graph.fromMixedEdges {nodes = nodes, edges = prep (0, origEdges, [])}
            end
        | _ =>
            let
              fun prep (_, [], revAcc) = List.rev revAcc
                | prep (eid, (_, {src, dst, ...}) :: rest, revAcc) =
                    let
                      val s = Option.valOf (IntMap.find (idMap, src))
                      val d = Option.valOf (IntMap.find (idMap, dst))
                    in
                      prep (eid + 1, rest, (s, d, eid) :: revAcc)
                    end
            in
              Graph.fromEdges dir {nodes = nodes, edges = prep (0, origEdges, [])}
            end
    in
      M g'
    end

  fun multiOrder (M g : multi) : int = Graph.nodeCount g

  fun multiSize (M g : multi) : int = Graph.edgeCount g

  fun multiEdgeMultiplicity (M g : multi, u : vertex, v : vertex) : int =
    let
      val n = Graph.nodeCount g
      val () = validateVertex ("AlgGraph.multiEdgeMultiplicity", n, u)
      val () = validateVertex ("AlgGraph.multiEdgeMultiplicity", n, v)
      val u0 = u - 1
      val v0 = v - 1
    in
      List.foldl (fn ((_, nbr, _), acc) => if nbr = v0 then acc + 1 else acc)
        0 (Graph.outEdges (g, u0))
    end

  fun multiUnderlyingSimple (M g : multi) : t =
    let
      val n = Graph.nodeCount g
      val dir = Graph.direction g
      val es = Graph.edges g
    in
      case dir of
        Mixed =>
          let
            fun cmpME ((u1, v1, d1), (u2, v2, d2)) =
              case Int.compare (u1, u2) of
                EQUAL =>
                  (case Int.compare (v1, v2) of
                     EQUAL =>
                       (case (d1, d2) of (false, true) => LESS | (true, false) => GREATER | _ => EQUAL)
                   | o2 => o2)
              | o1 => o1
            val raw =
              List.foldl (fn ((_, {src, dst, directed, ...}), acc) =>
                if src = dst then acc
                else if directed orelse src < dst then (src, dst, directed) :: acc
                else (dst, src, directed) :: acc) [] es
            val sorted = ListSort.sort cmpME raw
            fun dedup ([], acc) = List.rev acc
              | dedup (x :: rest, []) = dedup (rest, [x])
              | dedup (x :: rest, p :: acc) =
                  if x = p then dedup (rest, p :: acc) else dedup (rest, x :: p :: acc)
            val uniq = dedup (sorted, [])
          in
            G (GraphCsr.fromEdges {
                 direction = Mixed,
                 nodeCount = n,
                 edges = List.map (fn (u, v, d) => {src = u, dst = v, weight = 1.0, directed = d}) uniq
               })
          end
      | _ =>
          let
            val pairs =
              List.foldl (fn ((_, {src, dst, ...}), acc) =>
                if src = dst then acc
                else (src + 1, dst + 1) :: acc) [] es
          in
            fromEdges dir (n, pairs)
          end
    end

  fun multiUnderlyingSimpleUndir (M g : multi) : GraphCsr.t =
    let
      val n = Graph.nodeCount g
      val pairs =
        List.foldl (fn ((_, {src, dst, ...}), acc) =>
          if src = dst then acc
          else if src < dst then (src, dst) :: acc
          else (dst, src) :: acc) [] (Graph.edges g)
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = n,
        edges = sortUniquePairs pairs
      }
    end

  fun multiIsPlanar (mg : multi) : bool =
    let
      val csr = multiUnderlyingSimpleUndir mg
      val n = GraphCsr.nodeCount csr
    in
      if n <= 4 then true
      else GraphPlanar.isPlanar (GraphCsr.fullView csr)
    end

  fun multiIsTriconnected (mg : multi) : bool =
    let
      val csr = multiUnderlyingSimpleUndir mg
      val n = GraphCsr.nodeCount csr
    in
      if n < 4 then false
      else
        let
          val vw = GraphCsr.fullView csr
        in
          if #count (GraphTraverse.wcc vw) <> 1 then false
          else if not (List.null (#articulationPoints (GraphTraverse.bcTree vw))) then false
          else if n <= 256 then
            let
              fun checkDrop v =
                if v >= n then true
                else
                  let
                    val subVw = GraphCsr.filterNodes (fn u => u <> v) vw
                  in
                    #count (GraphTraverse.wcc subVw) = 1
                    andalso List.null (#articulationPoints (GraphTraverse.bcTree subVw))
                    andalso checkDrop (v + 1)
                  end
            in
              checkDrop 0
            end
          else
            case GraphTraverse.spqrTree vw of
              [tr] =>
                let
                  val nodes = #treeNodes tr
                  val (nR, nS, nP) =
                    Vector.foldl (fn (nd, (r, s, p)) =>
                      case #kind nd of
                        GraphTraverse.RNode => (r + 1, s, p)
                      | GraphTraverse.SNode => (r, s + 1, p)
                      | GraphTraverse.PNode => (r, s, p + 1)
                      | GraphTraverse.QNode => (r, s, p)) (0, 0, 0) nodes
                in
                  nR = 1 andalso nS = 0 andalso nP = 0
                end
            | _ => false
        end
    end
end
