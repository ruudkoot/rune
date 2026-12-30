(* Finite abstract simplicial complexes, combinatorial invariants, topological
   constructions, standard manifolds, exact sparse boundary matrices, integral
   and field homology/cohomology, and simplicial maps (Magma V2.30 Chapter H153).

   Implements: SIMPLICIAL_CPX *)
structure SimplicialCpx :> SIMPLICIAL_CPX =
struct
  structure E = MathError
  structure RC = RingCtx
  structure SEC = SparseExactCore
  structure SMB = SparseMatBridge
  structure CC = ChainComplex
  structure AG = AbelianGroup
  structure VS = VecSpace
  structure R = Rational

  type simplex = int list

  (* Canonical representation: sorted list of strictly-increasing inclusion-maximal facets.
     - void  : []
     - empty : [[]]
     - non-empty : [f_1, ..., f_m], each f_i non-empty *)
  type t = simplex list

  type simplicial_map = {
    src : t,
    dst : t,
    vmap : int IntMap.map
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1

  val maxSimplexBudget : int = 200000
  val maxDimBudget : int = 200
  val maxLensPBudget : int = 500
  val sparseBudget : SEC.budget = SEC.defaultBudget

  (* ---- Ordered simplex key, set, and map ---- *)

  structure SimplexKey =
  struct
    type ord_key = simplex
    fun compare ([], []) = EQUAL
      | compare ([], _ :: _) = LESS
      | compare (_ :: _, []) = GREATER
      | compare (x :: xs, y :: ys) =
          (case Int.compare (x, y) of
             EQUAL => compare (xs, ys)
           | ord => ord)
  end

  structure SimplexSet = OrdSetFn (SimplexKey)
  structure SimplexMap = OrdMapFn (SimplexKey)

  (* ---- Sorted integer-list utilities ---- *)

  fun canonSimplex (xs : int list) : simplex =
    ListSort.sortUnique Int.compare xs

  fun isSubsetSorted ([], _) = true
    | isSubsetSorted (_ :: _, []) = false
    | isSubsetSorted (x :: xs, y :: ys) =
        if x = y then isSubsetSorted (xs, ys)
        else if x > y then isSubsetSorted (x :: xs, ys)
        else false

  fun intersectSorted (xs : int list, ys : int list) : int list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (_, [], acc) = List.rev acc
        | go (a :: ar, b :: br, acc) =
            if a = b then go (ar, br, a :: acc)
            else if a < b then go (ar, b :: br, acc)
            else go (a :: ar, br, acc)
    in
      go (xs, ys, [])
    end

  fun diffSorted (xs : int list, ys : int list) : int list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (rem, [], acc) = List.revAppend (acc, rem)
        | go (a :: ar, b :: br, acc) =
            if a = b then go (ar, br, acc)
            else if a < b then go (ar, b :: br, a :: acc)
            else go (a :: ar, br, acc)
    in
      go (xs, ys, [])
    end

  fun disjointSorted ([], _) = true
    | disjointSorted (_, []) = true
    | disjointSorted (a :: ar, b :: br) =
        if a = b then false
        else if a < b then disjointSorted (ar, b :: br)
        else disjointSorted (a :: ar, br)

  fun insertSorted (x : int, xs : int list) : int list =
    case xs of
      [] => [x]
    | y :: ys =>
        if x = y then xs
        else if x < y then x :: xs
        else y :: insertSorted (x, ys)

  fun removeSorted (x : int, xs : int list) : int list =
    case xs of
      [] => []
    | y :: ys =>
        if x = y then ys
        else if x < y then xs
        else y :: removeSorted (x, ys)

  fun checkBudget (oper : string, count : int, limit : int, msg : string) : unit =
    if count > limit then
      E.raiseError (E.Budget, oper, msg ^ " (" ^ Int.toString count ^ " > " ^ Int.toString limit ^ ")")
    else ()

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, 0) = x
        | go (x, y) = go (y, Int.mod (x, y))
    in
      go (Int.abs a, Int.abs b)
    end

  (* ---- Construction and canonicalization ---- *)

  val void : t = []
  val empty : t = [[]]

  fun fromFacets (fs : simplex list) : t =
    case fs of
      [] => []
    | _ =>
        let
          val canon = ListSort.sortUnique SimplexKey.compare (List.map canonSimplex fs)
          (* Sort by descending length, then lex, so supersets always precede subsets *)
          fun cmpDescLen (a, b) =
            case Int.compare (List.length b, List.length a) of
              EQUAL => SimplexKey.compare (a, b)
            | ord => ord
          val byLen = ListSort.sort cmpDescLen canon
          fun filterMax ([], kept) = kept
            | filterMax (s :: rest, kept) =
                if List.exists (fn big => isSubsetSorted (s, big)) kept then
                  filterMax (rest, kept)
                else
                  filterMax (rest, s :: kept)
          val maximal = filterMax (byLen, [])
        in
          ListSort.sort SimplexKey.compare maximal
        end

  fun isVoid (c : t) : bool = List.null c

  fun isEmpty (c : t) : bool =
    case c of
      [[]] => true
    | _ => false

  fun facets (c : t) : simplex list = c

  fun equal (c1 : t, c2 : t) : bool = (c1 = c2)

  fun vertices (c : t) : int list =
    let
      val vset =
        List.foldl (fn (f, acc) =>
          List.foldl (fn (v, s) => IntSet.add (s, v)) acc f) IntSet.empty c
    in
      IntSet.toList vset
    end

  fun dimension (c : t) : int =
    case c of
      [] => ~2
    | _ =>
        List.foldl (fn (f, mx) => Int.max (mx, List.length f - 1)) ~2 c

  fun hasFace (c : t, sigma : simplex) : bool =
    let val s = canonSimplex sigma in
      List.exists (fn f => isSubsetSorted (s, f)) c
    end

  fun shift (delta : int, c : t) : t =
    if delta = 0 then c
    else List.map (List.map (fn v => v + delta)) c

  fun relabel (f : int -> int, c : t) : t =
    let
      val vs = vertices c
      fun checkInj ([], seen, mp) = mp
        | checkInj (v :: rest, seen, mp) =
            let val w = f v in
              if IntSet.member (seen, w) then
                E.raiseError (E.Domain, "SimplicialCpx.relabel",
                  "relabeling function is not injective on vertex set")
              else
                checkInj (rest, IntSet.add (seen, w), IntMap.insert (mp, v, w))
            end
      val mp = checkInj (vs, IntSet.empty, IntMap.empty)
      fun mapFacet fac =
        ListSort.sort Int.compare (List.map (fn v => IntMap.lookup (mp, v)) fac)
    in
      ListSort.sort SimplexKey.compare (List.map mapFacet c)
    end

  fun normalize (c : t) : t =
    let
      val vs = vertices c
      fun buildMap ([], _, mp) = mp
        | buildMap (v :: rest, idx, mp) = buildMap (rest, idx + 1, IntMap.insert (mp, v, idx))
      val mp = buildMap (vs, 0, IntMap.empty)
    in
      ListSort.sort SimplexKey.compare
        (List.map (List.map (fn v => IntMap.lookup (mp, v))) c)
    end

  (* ---- Face enumeration ---- *)

  (* Enumerate all k-subsets of sorted list xs, folding into SimplexSet with budget check. *)
  fun addSubsets (oper : string, xs : int list, k : int, acc : SimplexSet.set) : SimplexSet.set =
    let
      val n = List.length xs
      fun go (_, 0, prefixRev, s) =
            let
              val s' = SimplexSet.add (s, List.rev prefixRev)
              val () = checkBudget (oper, SimplexSet.size s', maxSimplexBudget, "face count exceeded budget")
            in
              s'
            end
        | go ([], _, _, s) = s
        | go (y :: ys, rem, prefixRev, s) =
            if List.length (y :: ys) < rem then s
            else
              let
                val s1 = go (ys, rem - 1, y :: prefixRev, s)
              in
                go (ys, rem, prefixRev, s1)
              end
    in
      if k < 0 orelse k > n then acc
      else go (xs, k, [], acc)
    end

  fun binomInf (n : int, k : int) : IntInf.int =
    if k < 0 orelse k > n then zeroI
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) =
          if i > kk then acc
          else go (i + 1, IntInf.quot (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
      in
        go (1, oneI)
      end

  fun factInf (n : int) : IntInf.int =
    let
      fun go (i, acc) =
        if i > n then acc
        else go (i + 1, IntInf.* (acc, IntInf.fromInt i))
    in
      go (2, oneI)
    end

  val maxSimplexBudgetInf : IntInf.int = IntInf.fromInt maxSimplexBudget

  fun checkBudgetInf (oper : string, count : IntInf.int, msg : string) : unit =
    if IntInf.> (count, maxSimplexBudgetInf) then
      E.raiseError (E.Budget, oper, msg ^ " (" ^ IntInf.toString count ^ " > " ^ Int.toString maxSimplexBudget ^ ")")
    else ()

  fun facesOfDim (c : t, k : int) : simplex list =
    if k < ~1 then []
    else if k = ~1 then
      if isVoid c then [] else [[]]
    else
      let val d = dimension c in
        if k > d then []
        else if k = 0 then List.map (fn v => [v]) (vertices c)
        else if k = d then List.filter (fn f => List.length f = k + 1) c
        else
          let
            val () = List.app (fn fac =>
              let val m = List.length fac in
                if m >= k + 1 then
                  checkBudgetInf ("SimplicialCpx.facesOfDim", binomInf (m, k + 1),
                    "single facet k-face count exceeds budget")
                else ()
              end) c
            val s =
              List.foldl (fn (fac, acc) =>
                if List.length fac >= k + 1 then
                  addSubsets ("SimplicialCpx.facesOfDim", fac, k + 1, acc)
                else acc) SimplexSet.empty c
          in
            SimplexSet.toList s
          end
      end

  (* Delete each element of a sorted list once, returning all codimension-1 faces. *)
  fun codim1Faces (sigma : simplex) : simplex list =
    let
      fun go (_, [], acc) = acc
        | go (prefixRev, x :: xs, acc) =
            go (x :: prefixRev, xs, List.revAppend (prefixRev, xs) :: acc)
    in
      go ([], sigma, [])
    end

  (* Compute vector of sorted face lists for dimensions 0 .. d in one top-down pass. *)
  fun allFacesByDim (oper : string, c : t) : simplex list vector =
    let val d = dimension c in
      if d < 0 then Vector.fromList []
      else
        let
          (* Fast lower-bound guard: a single d-simplex has 2^(d+1) - 1 non-empty faces *)
          val () =
            if d + 1 >= 18 then
              checkBudgetInf (oper, IntInf.- (IntInf.<< (oneI, Word.fromInt (d + 1)), oneI),
                "total face count exceeded budget")
            else ()
          val facetsByDim : simplex list array = Array.array (d + 1, [])
          val () = List.app (fn f =>
            let val k = List.length f - 1 in
              if k >= 0 then Array.update (facetsByDim, k, f :: Array.sub (facetsByDim, k))
              else ()
            end) c
          val levels : simplex list array = Array.array (d + 1, [])
          fun buildDown (k : int, totalCount : int) : unit =
            if k < 0 then ()
            else
              let
                val initSet =
                  List.foldl (fn (f, acc) => SimplexSet.add (acc, f))
                    SimplexSet.empty (Array.sub (facetsByDim, k))
                val fullSet =
                  if k = d then initSet
                  else
                    List.foldl (fn (hi, acc) =>
                      List.foldl (fn (subF, s) =>
                        let
                          val s' = SimplexSet.add (s, subF)
                          val () = checkBudget (oper, totalCount + SimplexSet.size s',
                            maxSimplexBudget, "total face count exceeded budget")
                        in
                          s'
                        end) acc (codim1Faces hi)) initSet (Array.sub (levels, k + 1))
                val lst = SimplexSet.toList fullSet
                val () = Array.update (levels, k, lst)
              in
                buildDown (k - 1, totalCount + SimplexSet.size fullSet)
              end
          val () = buildDown (d, 0)
        in
          Array.vector levels
        end
    end

  fun faces (c : t) : simplex list =
    let val byDim = allFacesByDim ("SimplicialCpx.faces", c) in
      Vector.foldr (fn (lvl, acc) => lvl @ acc) [] byDim
    end

  fun skeleton (c : t, k : int) : t =
    if k < ~1 then void
    else if k = ~1 then (if isVoid c then void else empty)
    else if k >= dimension c then c
    else
      let
        val keptSet =
          List.foldl (fn (fac, acc) =>
            let val len = List.length fac in
              if len <= k + 1 then SimplexSet.add (acc, fac)
              else addSubsets ("SimplicialCpx.skeleton", fac, k + 1, acc)
            end) SimplexSet.empty c
      in
        fromFacets (SimplexSet.toList keptSet)
      end

  fun fVector (c : t) : int list =
    let val byDim = allFacesByDim ("SimplicialCpx.fVector", c) in
      List.tabulate (Vector.length byDim, fn i => List.length (Vector.sub (byDim, i)))
    end

  fun hVector (c : t) : int list =
    if isVoid c then []
    else if isEmpty c then [1]
    else
      let
        val fv = fVector c
        val d = List.length fv - 1
        val fExt = Vector.fromList (oneI :: List.map IntInf.fromInt fv)
        fun hAt k =
          let
            fun sumLoop (i, acc) =
              if i > k then acc
              else
                let
                  val term = IntInf.* (binomInf (d + 1 - i, k - i), Vector.sub (fExt, i))
                  val signed = if Int.mod (k - i, 2) = 0 then term else IntInf.~ term
                in
                  sumLoop (i + 1, IntInf.+ (acc, signed))
                end
          in
            IntInf.toInt (sumLoop (0, zeroI))
          end
      in
        List.tabulate (d + 2, hAt)
      end

  fun eulerCharacteristic (c : t) : int =
    let
      val fv = fVector c
      fun go ([], _, acc) = acc
        | go (fk :: rest, k, acc) =
            go (rest, k + 1, if Int.mod (k, 2) = 0 then acc + fk else acc - fk)
    in
      go (fv, 0, 0)
    end

  fun reducedEulerCharacteristic (c : t) : int =
    if isVoid c then 0
    else eulerCharacteristic c - 1

  fun isPure (c : t) : bool =
    case c of
      [] => true
    | f :: rest =>
        let val len = List.length f in
          List.all (fn g => List.length g = len) rest
        end

  (* ---- Graph clique complex (Bron-Kerbosch with Tomita pivoting) ---- *)

  fun buildGraphAdj (adjList : (int * int list) list) : IntSet.set IntMap.map =
    let
      fun addVertex (mp, v) =
        case IntMap.find (mp, v) of
          SOME _ => mp
        | NONE => IntMap.insert (mp, v, IntSet.empty)
      fun addEdge (mp, u, v) =
        if u = v then addVertex (mp, u)
        else
          let
            val mp1 = addVertex (addVertex (mp, u), v)
            val nu = IntMap.lookup (mp1, u)
            val nv = IntMap.lookup (mp1, v)
          in
            IntMap.insert (IntMap.insert (mp1, u, IntSet.add (nu, v)), v, IntSet.add (nv, u))
          end
    in
      List.foldl (fn ((u, nbrs), mp) =>
        let val mp0 = addVertex (mp, u) in
          List.foldl (fn (v, m) => addEdge (m, u, v)) mp0 nbrs
        end) IntMap.empty adjList
    end

  fun maximalCliquesFromAdj (oper : string, adjMap : IntSet.set IntMap.map) : simplex list =
    if IntMap.isEmpty adjMap then [[]]
    else
      let
        val allVerts = IntSet.fromList (IntMap.keys adjMap)
        fun nbrs u =
          case IntMap.find (adjMap, u) of
            SOME s => s
          | NONE => IntSet.empty
        fun pickPivot (pSet : IntSet.set, xSet : IntSet.set) : int =
          let
            val px = IntSet.union (pSet, xSet)
            fun best (u, (bestU, bestDeg)) =
              let val d = IntSet.size (IntSet.intersection (pSet, nbrs u)) in
                if d > bestDeg then (u, d) else (bestU, bestDeg)
              end
          in
            case IntSet.first px of
              NONE => 0
            | SOME u0 => #1 (IntSet.foldl best (u0, ~1) px)
          end
        fun bk (rList : int list, pSet : IntSet.set, xSet : IntSet.set,
                acc : simplex list, count : int) : simplex list * int =
          if IntSet.isEmpty pSet andalso IntSet.isEmpty xSet then
            let
              val c' = count + 1
              val () = checkBudget (oper, c', maxSimplexBudget, "maximal clique count exceeded budget")
            in
              (ListSort.sort Int.compare rList :: acc, c')
            end
          else if IntSet.isEmpty pSet then (acc, count)
          else
            let
              val u = pickPivot (pSet, xSet)
              val cands = IntSet.toList (IntSet.difference (pSet, nbrs u))
              fun step ([], _, _, a, cnt) = (a, cnt)
                | step (v :: vs, pCur, xCur, a, cnt) =
                    let
                      val nv = nbrs v
                      val (a', cnt') =
                        bk (v :: rList,
                            IntSet.intersection (pCur, nv),
                            IntSet.intersection (xCur, nv),
                            a, cnt)
                    in
                      step (vs, IntSet.remove (pCur, v), IntSet.add (xCur, v), a', cnt')
                    end
            in
              step (cands, pSet, xSet, acc, count)
            end
        val (cliques, _) = bk ([], allVerts, IntSet.empty, [], 0)
      in
        ListSort.sort SimplexKey.compare cliques
      end

  fun cliqueComplex (adj : (int * int list) list) : t =
    let
      val adjMap = buildGraphAdj adj
    in
      if IntMap.isEmpty adjMap then empty
      else maximalCliquesFromAdj ("SimplicialCpx.cliqueComplex", adjMap)
    end

  val flagComplex : (int * int list) list -> t = cliqueComplex

  fun isFlagComplex (c : t) : bool =
    if isVoid c then false
    else if isEmpty c then true
    else
      let
        val vs = vertices c
        val initMap =
          List.foldl (fn (v, mp) => IntMap.insert (mp, v, IntSet.empty)) IntMap.empty vs
        fun addFacetEdges (fac, mp) =
          let
            fun outer ([], m) = m
              | outer (u :: rest, m) =
                  let
                    val m' = List.foldl (fn (v, mm) =>
                      let
                        val nu = IntMap.lookup (mm, u)
                        val nv = IntMap.lookup (mm, v)
                      in
                        IntMap.insert (IntMap.insert (mm, u, IntSet.add (nu, v)), v, IntSet.add (nv, u))
                      end) m rest
                  in
                    outer (rest, m')
                  end
          in
            outer (fac, mp)
          end
        val adjMap = List.foldl addFacetEdges initMap c
        val cliques = maximalCliquesFromAdj ("SimplicialCpx.isFlagComplex", adjMap)
      in
        cliques = c
      end

  (* ---- Connected components ---- *)

  fun connectedComponents (c : t) : t list =
    let val vs = vertices c in
      if List.null vs then []
      else
        let
          val initMap =
            List.foldl (fn (v, mp) => IntMap.insert (mp, v, IntSet.empty)) IntMap.empty vs
          fun addFacetEdges (fac, mp) =
            case fac of
              [] => mp
            | [_] => mp
            | u :: rest =>
                (* Connecting u to every other vertex in fac preserves facet connectivity *)
                List.foldl (fn (v, mm) =>
                  let
                    val nu = IntMap.lookup (mm, u)
                    val nv = IntMap.lookup (mm, v)
                  in
                    IntMap.insert (IntMap.insert (mm, u, IntSet.add (nu, v)), v, IntSet.add (nv, u))
                  end) mp rest
          val adjMap = List.foldl addFacetEdges initMap c
          fun bfs ([], visited, comp) = (visited, comp)
            | bfs (u :: q, visited, comp) =
                let
                  val nbrs = IntMap.lookup (adjMap, u)
                  val (q', vis', comp') =
                    IntSet.foldl (fn (w, (qq, vv, cc)) =>
                      if IntSet.member (vv, w) then (qq, vv, cc)
                      else (w :: qq, IntSet.add (vv, w), IntSet.add (cc, w)))
                      (q, visited, comp) nbrs
                in
                  bfs (q', vis', comp')
                end
          fun collectComps ([], _, acc) = List.rev acc
            | collectComps (v :: rest, visited, acc) =
                if IntSet.member (visited, v) then collectComps (rest, visited, acc)
                else
                  let
                    val vis0 = IntSet.add (visited, v)
                    val comp0 = IntSet.singleton v
                    val (vis1, compSet) = bfs ([v], vis0, comp0)
                    val compFacets =
                      List.filter (fn f =>
                        case f of
                          [] => false
                        | x :: _ => IntSet.member (compSet, x)) c
                  in
                    collectComps (rest, vis1, compFacets :: acc)
                  end
        in
          collectComps (vs, IntSet.empty, [])
        end
    end

  (* ---- Topological operations ---- *)

  fun link (c : t, sigma : simplex) : t =
    let val s = canonSimplex sigma in
      if List.null s then c
      else
        let
          val matched =
            List.mapPartial (fn f =>
              if isSubsetSorted (s, f) then SOME (diffSorted (f, s)) else NONE) c
        in
          fromFacets matched
        end
    end

  fun star (c : t, sigma : simplex) : t =
    let val s = canonSimplex sigma in
      if List.null s then c
      else List.filter (fn f => isSubsetSorted (s, f)) c
    end

  fun deletion (c : t, sigma : simplex) : t =
    let val s = canonSimplex sigma in
      if List.null s then void
      else
        let
          val out =
            List.foldl (fn (f, acc) =>
              if isSubsetSorted (s, f) then
                List.foldl (fn (v, a) => removeSorted (v, f) :: a) acc s
              else f :: acc) [] c
        in
          fromFacets out
        end
    end

  fun freshVertex (c : t) : int =
    case List.rev (vertices c) of
      [] => 0
    | mx :: _ => mx + 1

  fun coneAt (c : t, apex : int) : t =
    let val vs = vertices c in
      if List.exists (fn v => v = apex) vs then
        E.raiseError (E.Domain, "SimplicialCpx.coneAt",
          "apex vertex " ^ Int.toString apex ^ " already belongs to complex")
      else
        ListSort.sort SimplexKey.compare (List.map (fn f => insertSorted (apex, f)) c)
    end

  fun cone (c : t) : t =
    coneAt (c, freshVertex c)

  fun suspension (c : t) : t =
    if isVoid c then void
    else
      let
        val a1 = freshVertex c
        val a2 = a1 + 1
        val fs1 = List.map (fn f => insertSorted (a1, f)) c
        val fs2 = List.map (fn f => insertSorted (a2, f)) c
      in
        ListSort.sort SimplexKey.compare (fs1 @ fs2)
      end

  fun join (c1 : t, c2 : t) : t =
    if isVoid c1 orelse isVoid c2 then void
    else if isEmpty c1 then c2
    else if isEmpty c2 then c1
    else
      let
        val v1 = vertices c1
        val v2 = vertices c2
        val c2Adj =
          if disjointSorted (v1, v2) then c2
          else
            let
              val max1 = List.last v1
              val min2 = List.hd v2
              val delta = (max1 + 1) - min2
            in
              shift (delta, c2)
            end
        val prodCount = List.length c1 * List.length c2Adj
        val () = checkBudget ("SimplicialCpx.join", prodCount, maxSimplexBudget,
          "join facet count exceeded budget")
        val fs =
          List.foldl (fn (f1, acc) =>
            List.foldl (fn (f2, a) => ListSort.merge Int.compare (f1, f2) :: a) acc c2Adj) [] c1
      in
        fromFacets fs
      end

  fun union (c1 : t, c2 : t) : t =
    fromFacets (c1 @ c2)

  fun intersection (c1 : t, c2 : t) : t =
    if isVoid c1 orelse isVoid c2 then void
    else
      let
        val fs =
          List.foldl (fn (f1, acc) =>
            List.foldl (fn (f2, a) => intersectSorted (f1, f2) :: a) acc c2) [] c1
      in
        fromFacets fs
      end

  fun product (c1 : t, c2 : t) : t =
    if isVoid c1 orelse isVoid c2 then void
    else if isEmpty c1 orelse isEmpty c2 then empty
    else
      let
        val v1 = vertices c1
        val v2 = vertices c2
        val n2 = List.length v2
        fun indexMap vs =
          let
            fun go ([], _, mp) = mp
              | go (v :: rest, i, mp) = go (rest, i + 1, IntMap.insert (mp, v, i))
          in
            go (vs, 0, IntMap.empty)
          end
        val m1 = indexMap v1
        val m2 = indexMap v2
        fun idOf (i, j) = i * n2 + j
        (* Monotone lattice paths from (0,0) to (p,q) on sorted index vectors *)
        fun shuffles (aVec : int vector, bVec : int vector, acc : simplex list, count : int)
            : simplex list * int =
          let
            val p = Vector.length aVec - 1
            val q = Vector.length bVec - 1
            fun dfs (i, j, revPath, out, cnt) =
              let val cur = idOf (Vector.sub (aVec, i), Vector.sub (bVec, j)) :: revPath in
                if i = p andalso j = q then
                  let
                    val cnt' = cnt + 1
                    val () = checkBudget ("SimplicialCpx.product", cnt', maxSimplexBudget,
                      "product facet count exceeded budget")
                  in
                    (List.rev cur :: out, cnt')
                  end
                else
                  let
                    val (out1, cnt1) =
                      if i < p then dfs (i + 1, j, cur, out, cnt) else (out, cnt)
                  in
                    if j < q then dfs (i, j + 1, cur, out1, cnt1) else (out1, cnt1)
                  end
              end
          in
            dfs (0, 0, [], acc, count)
          end
        val f1Vecs = List.map (fn f => Vector.fromList (List.map (fn v => IntMap.lookup (m1, v)) f)) c1
        val f2Vecs = List.map (fn f => Vector.fromList (List.map (fn v => IntMap.lookup (m2, v)) f)) c2
        val () =
          let
            val estTotal =
              List.foldl (fn (fv1, acc) =>
                let val p = Vector.length fv1 - 1 in
                  List.foldl (fn (fv2, a) =>
                    let
                      val q = Vector.length fv2 - 1
                      val a' = IntInf.+ (a, binomInf (p + q, p))
                      val () = checkBudgetInf ("SimplicialCpx.product", a',
                        "product facet count exceeded budget")
                    in
                      a'
                    end) acc f2Vecs
                end) zeroI f1Vecs
          in
            ignore estTotal
          end
        val (allFacets, _) =
          List.foldl (fn (fv1, (acc, cnt)) =>
            List.foldl (fn (fv2, (a, k)) => shuffles (fv1, fv2, a, k)) (acc, cnt) f2Vecs)
            ([], 0) f1Vecs
      in
        fromFacets allFacets
      end

  fun barycentricSubdivision (c : t) : t =
    if isVoid c then void
    else if isEmpty c then empty
    else
      let
        val () =
          let
            val totalChains =
              List.foldl (fn (fac, acc) =>
                let
                  val len = List.length fac
                  val () =
                    if len > 10 then
                      checkBudgetInf ("SimplicialCpx.barycentricSubdivision", factInf len,
                        "barycentric subdivision facet count exceeded budget")
                    else ()
                  val acc' = IntInf.+ (acc, factInf len)
                  val () = checkBudgetInf ("SimplicialCpx.barycentricSubdivision", acc',
                    "barycentric subdivision facet count exceeded budget")
                in
                  acc'
                end) zeroI c
          in
            ignore totalChains
          end
        val allFs = faces c
        fun buildIdx ([], _, mp) = mp
          | buildIdx (f :: rest, i, mp) = buildIdx (rest, i + 1, SimplexMap.insert (mp, f, i))
        val idxMap = buildIdx (allFs, 0, SimplexMap.empty)
        (* Generate all permutations of a facet F, emitting the sorted chain of face indices *)
        fun permChains (fac : simplex, acc : simplex list, count : int) : simplex list * int =
          let
            fun pickAll (rem : int list, curSimplex : simplex, chainAcc : int list,
                         out : simplex list, cnt : int) : simplex list * int =
              case rem of
                [] =>
                  let
                    val cnt' = cnt + 1
                    val () = checkBudget ("SimplicialCpx.barycentricSubdivision", cnt',
                      maxSimplexBudget, "barycentric subdivision facet count exceeded budget")
                  in
                    (ListSort.sort Int.compare chainAcc :: out, cnt')
                  end
              | _ =>
                  let
                    fun loop (_, [], oAcc, cAcc) = (oAcc, cAcc)
                      | loop (prefRev, x :: xs, oAcc, cAcc) =
                          let
                            val s' = insertSorted (x, curSimplex)
                            val id = SimplexMap.lookup (idxMap, s')
                            val nextRem = List.revAppend (prefRev, xs)
                            val (o', c') = pickAll (nextRem, s', id :: chainAcc, oAcc, cAcc)
                          in
                            loop (x :: prefRev, xs, o', c')
                          end
                  in
                    loop ([], rem, out, cnt)
                  end
          in
            pickAll (fac, [], [], acc, count)
          end
        val (sdFacets, _) =
          List.foldl (fn (fac, (acc, cnt)) => permChains (fac, acc, cnt)) ([], 0) c
      in
        fromFacets sdFacets
      end

  (* ---- Minimal non-faces and Alexander dual (Berge minimal hitting sets) ---- *)

  fun minimalNonFaces (c : t, groundSet : int list) : simplex list =
    let
      val v = canonSimplex groundSet
      val cv = vertices c
      val () =
        if not (isSubsetSorted (cv, v)) then
          E.raiseError (E.Domain, "SimplicialCpx.minimalNonFaces",
            "complex contains vertices outside the supplied ground set")
        else ()
    in
      if isVoid c then [[]]
      else
        let
          val hyperedgesRaw = List.map (fn f => diffSorted (v, f)) c
          (* Sort hyperedges by ascending cardinality to prune early *)
          val hyperedges =
            ListSort.sort (fn (a, b) =>
              case Int.compare (List.length a, List.length b) of
                EQUAL => SimplexKey.compare (a, b)
              | ord => ord) hyperedgesRaw
          fun stepEdge (e : int list, cur : simplex list) : simplex list =
            if List.null e then []
            else
              let
                val (hit, miss) = List.partition (fn s => not (disjointSorted (s, e))) cur
                val expanded =
                  List.foldl (fn (s, acc) =>
                    List.foldl (fn (x, a) => insertSorted (x, s) :: a) acc e) [] miss
                (* Keep only expanded sets not containing any existing hit set *)
                val cand0 =
                  List.filter (fn cand =>
                    not (List.exists (fn h => isSubsetSorted (h, cand)) hit)) expanded
                val candUnique = ListSort.sortUnique SimplexKey.compare cand0
                (* Filter out non-minimal candidates among candUnique *)
                val candByLen =
                  ListSort.sort (fn (a, b) =>
                    case Int.compare (List.length a, List.length b) of
                      EQUAL => SimplexKey.compare (a, b)
                    | ord => ord) candUnique
                fun keepMin ([], kept) = kept
                  | keepMin (s :: rest, kept) =
                      if List.exists (fn small => isSubsetSorted (small, s)) kept then
                        keepMin (rest, kept)
                      else keepMin (rest, s :: kept)
                val next = hit @ keepMin (candByLen, [])
                val () = checkBudget ("SimplicialCpx.minimalNonFaces", List.length next,
                  maxSimplexBudget, "minimal non-face count exceeded budget")
              in
                next
              end
          val mnfs = List.foldl stepEdge [[]] hyperedges
        in
          ListSort.sort SimplexKey.compare mnfs
        end
    end

  fun alexanderDual (c : t, groundSet : int list) : t =
    let
      val v = canonSimplex groundSet
      val mnfs = minimalNonFaces (c, v)
    in
      case mnfs of
        [] => void
      | _ => fromFacets (List.map (fn m => diffSorted (v, m)) mnfs)
    end

  (* ---- Standard complexes, manifolds, posets, and Vietoris-Rips ---- *)

  fun simplex (n : int) : t =
    if n < ~1 then
      E.raiseError (E.Domain, "SimplicialCpx.simplex", "dimension must be >= ~1")
    else if n > maxDimBudget then
      E.raiseError (E.Budget, "SimplicialCpx.simplex", "simplex dimension exceeds budget")
    else if n = ~1 then empty
    else [List.tabulate (n + 1, fn i => i)]

  fun sphere (n : int) : t =
    if n < ~1 then
      E.raiseError (E.Domain, "SimplicialCpx.sphere", "dimension must be >= ~1")
    else if n > maxDimBudget then
      E.raiseError (E.Budget, "SimplicialCpx.sphere", "sphere dimension exceeds budget")
    else if n = ~1 then empty
    else
      let val verts = List.tabulate (n + 2, fn i => i) in
        fromFacets (codim1Faces verts)
      end

  fun ball (n : int) : t =
    if n < 0 then
      E.raiseError (E.Domain, "SimplicialCpx.ball", "dimension must be >= 0")
    else simplex n

  (* Minimal 7-vertex torus: Z/7Z shifts of {0,1,3} and {0,2,3} *)
  val torus : t =
    let
      fun shift7 (i, xs) = List.map (fn x => Int.mod (x + i, 7)) xs
      val orbit1 = List.tabulate (7, fn i => shift7 (i, [0, 1, 3]))
      val orbit2 = List.tabulate (7, fn i => shift7 (i, [0, 2, 3]))
    in
      fromFacets (orbit1 @ orbit2)
    end

  (* Minimal 6-vertex real projective plane RP^2 (antipodal icosahedron quotient) *)
  val realProjectivePlane : t =
    fromFacets [
      [0, 1, 4], [0, 1, 5], [0, 2, 3], [0, 2, 4], [0, 3, 5],
      [1, 2, 3], [1, 2, 5], [1, 3, 4], [2, 4, 5], [3, 4, 5]
    ]

  (* Minimal 8-vertex, 24-edge, 16-triangle simplicial manifold Klein bottle *)
  val kleinBottle : t =
    fromFacets [
      [0, 1, 2], [1, 2, 3], [2, 3, 4], [0, 3, 4], [0, 1, 4],
      [0, 2, 5], [2, 5, 6], [2, 4, 6], [4, 6, 7], [1, 4, 7],
      [1, 5, 7], [1, 3, 5], [3, 5, 6], [0, 3, 6], [0, 6, 7], [0, 5, 7]
    ]

  (* Orientable closed 3-manifold lens space L(p, q) via Clifford-torus quotient of S^3 *)
  fun lensSpacePQ (p : int, q : int) : t =
    if p < 2 then
      E.raiseError (E.Domain, "SimplicialCpx.lensSpacePQ", "lens space order p must be >= 2")
    else if p > maxLensPBudget then
      E.raiseError (E.Budget, "SimplicialCpx.lensSpacePQ", "lens space order p exceeds budget")
    else
      let
        val q0 = Int.mod (q, p)
        val () =
          if q0 = 0 orelse gcdInt (p, q0) <> 1 then
            E.raiseError (E.Domain, "SimplicialCpx.lensSpacePQ",
              "lens space parameters (p, q) must satisfy gcd(p, q) = 1")
          else ()
        val n = 3 * p
        fun uId i = Int.mod (Int.mod (i, n), 3)
        fun vId j = 3 + Int.mod (Int.mod (j, n), 3)
        fun wId (i, j) =
          let
            val ii = Int.mod (i, n)
            val jj = Int.mod (j, n)
            val k = Int.div (ii, 3)
            val i0 = Int.mod (ii, 3)
            val j0 = Int.mod (jj - 3 * k * q0, n)
          in
            6 + i0 * n + j0
          end
        fun collectI (i, acc) =
          if i >= 3 then acc
          else
            let
              fun collectJ (j, a) =
                if j >= n then a
                else
                  let
                    val t1 = [uId i, uId (i + 1), wId (i + 1, j), wId (i + 1, j + 1)]
                    val t2 = [uId i, wId (i, j), wId (i + 1, j), wId (i + 1, j + 1)]
                    val t3 = [uId i, wId (i, j), wId (i, j + 1), wId (i + 1, j + 1)]
                    val t4 = [vId j, vId (j + 1), wId (i, j + 1), wId (i + 1, j + 1)]
                    val t5 = [vId j, wId (i, j), wId (i, j + 1), wId (i + 1, j + 1)]
                    val t6 = [vId j, wId (i, j), wId (i + 1, j), wId (i + 1, j + 1)]
                  in
                    collectJ (j + 1, t1 :: t2 :: t3 :: t4 :: t5 :: t6 :: a)
                  end
            in
              collectI (i + 1, collectJ (0, acc))
            end
      in
        fromFacets (collectI (0, []))
      end

  fun lensSpace (p : int) : t = lensSpacePQ (p, 1)

  fun orderComplex ({elements : int list, relations : (int * int) list}) : t =
    let
      val elems = canonSimplex elements
      val elemSet = IntSet.fromList elems
    in
      if List.null elems then empty
      else
        let
          val initOut =
            List.foldl (fn (x, mp) => IntMap.insert (mp, x, IntSet.empty)) IntMap.empty elems
          val directOut =
            List.foldl (fn ((a, b), mp) =>
              if not (IntSet.member (elemSet, a)) orelse not (IntSet.member (elemSet, b)) then
                E.raiseError (E.Domain, "SimplicialCpx.orderComplex",
                  "relation references an element not in elements list")
              else if a = b then mp
              else IntMap.insert (mp, a, IntSet.add (IntMap.lookup (mp, a), b)))
              initOut relations
          (* Compute strict reachability set reach(x) = {y : x < y} via BFS and detect cycles *)
          fun reachOf (src : int) : IntSet.set =
            let
              fun bfs ([], vis) = vis
                | bfs (u :: q, vis) =
                    let
                      val nbrs = IntMap.lookup (directOut, u)
                      val (q', vis') =
                        IntSet.foldl (fn (w, (qq, vv)) =>
                          if w = src then
                            E.raiseError (E.Domain, "SimplicialCpx.orderComplex",
                              "relations contain a directed cycle and do not define a poset")
                          else if IntSet.member (vv, w) then (qq, vv)
                          else (w :: qq, IntSet.add (vv, w))) (q, vis) nbrs
                    in
                      bfs (q', vis')
                    end
            in
              bfs ([src], IntSet.empty)
            end
          val reachMap =
            List.foldl (fn (x, mp) => IntMap.insert (mp, x, reachOf x)) IntMap.empty elems
          fun lt (a, b) = IntSet.member (IntMap.lookup (reachMap, a), b)
          (* Extract Hasse cover edges: a -< b iff a < b and no z has a < z < b *)
          fun coversOf a =
            let val ra = IntMap.lookup (reachMap, a) in
              IntSet.foldr (fn (b, acc) =>
                let
                  val hasMid =
                    IntSet.exists (fn z => z <> b andalso lt (z, b)) ra
                in
                  if hasMid then acc else b :: acc
                end) [] ra
            end
          val coverMap =
            List.foldl (fn (x, mp) => IntMap.insert (mp, x, coversOf x)) IntMap.empty elems
          val hasPred =
            List.foldl (fn (x, s) => IntSet.union (s, IntMap.lookup (reachMap, x))) IntSet.empty elems
          val minimals = List.filter (fn x => not (IntSet.member (hasPred, x))) elems
          fun dfs (u : int, revChain : int list, acc : simplex list, cnt : int)
              : simplex list * int =
            let
              val cur = u :: revChain
              val covs = IntMap.lookup (coverMap, u)
            in
              case covs of
                [] =>
                  let
                    val cnt' = cnt + 1
                    val () = checkBudget ("SimplicialCpx.orderComplex", cnt', maxSimplexBudget,
                      "maximal chain count exceeded budget")
                  in
                    (ListSort.sort Int.compare cur :: acc, cnt')
                  end
              | _ =>
                  List.foldl (fn (w, (a, k)) => dfs (w, cur, a, k)) (acc, cnt) covs
            end
          val (chains, _) =
            List.foldl (fn (m, (a, k)) => dfs (m, [], a, k)) ([], 0) minimals
        in
          fromFacets chains
        end
    end

  fun vietorisRips ({dist : R.t vector vector, threshold : R.t}) : t =
    let
      val n = Vector.length dist
      val () =
        if R.< (threshold, R.zero) then
          E.raiseError (E.Domain, "SimplicialCpx.vietorisRips", "threshold must be >= 0")
        else ()
      fun checkMatrix i =
        if i >= n then ()
        else
          let val row = Vector.sub (dist, i) in
            if Vector.length row <> n then
              E.raiseError (E.DimensionMismatch, "SimplicialCpx.vietorisRips",
                "distance matrix must be square")
            else if not (R.isZero (Vector.sub (row, i))) then
              E.raiseError (E.Domain, "SimplicialCpx.vietorisRips",
                "distance matrix diagonal entries must be zero")
            else
              let
                fun checkJ j =
                  if j >= n then ()
                  else
                    let val dIJ = Vector.sub (row, j) in
                      if R.< (dIJ, R.zero) then
                        E.raiseError (E.Domain, "SimplicialCpx.vietorisRips",
                          "distance matrix entries must be non-negative")
                      else if dIJ <> Vector.sub (Vector.sub (dist, j), i) then
                        E.raiseError (E.Domain, "SimplicialCpx.vietorisRips",
                          "distance matrix must be symmetric")
                      else checkJ (j + 1)
                    end
              in
                checkJ 0;
                checkMatrix (i + 1)
              end
          end
      val () = checkMatrix 0
    in
      if n = 0 then empty
      else
        let
          val adj =
            List.tabulate (n, fn i =>
              let
                val row = Vector.sub (dist, i)
                fun collect (j, acc) =
                  if j < 0 then acc
                  else if j <> i andalso R.<= (Vector.sub (row, j), threshold) then
                    collect (j - 1, j :: acc)
                  else collect (j - 1, acc)
              in
                (i, collect (n - 1, []))
              end)
        in
          cliqueComplex adj
        end
    end

  (* ---- Sparse & dense boundary matrices ---- *)

  fun buildBoundaryCsrZ (facesHi : simplex list, facesLo : simplex list) : IntInf.int SEC.csr =
    let
      val r = List.length facesHi
      val colCount = List.length facesLo
    in
      if r = 0 orelse colCount = 0 then
        SMB.zero RC.intRingCtx (r, colCount)
      else
        let
          fun indexFaces ([], _, mp) = mp
            | indexFaces (s :: rest, idx, mp) = indexFaces (rest, idx + 1, SimplexMap.insert (mp, s, idx))
          val loIdx = indexFaces (facesLo, 0, SimplexMap.empty)
          fun collectRows ([], _, acc) = acc
            | collectRows (sigma :: rest, rowIdx, acc) =
                let
                  fun delEach (_, [], _, a) = a
                    | delEach (prefRev, x :: xs, pos, a) =
                        let
                          val face = List.revAppend (prefRev, xs)
                          val colIdx = SimplexMap.lookup (loIdx, face)
                          val sign = if Int.mod (pos, 2) = 0 then oneI else negOneI
                        in
                          delEach (x :: prefRev, xs, pos + 1, (rowIdx, colIdx, sign) :: a)
                        end
                in
                  collectRows (rest, rowIdx + 1, delEach ([], sigma, 0, acc))
                end
          val triplets = collectRows (facesHi, 0, [])
        in
          SEC.fromTriplets RC.intRingCtx {rows = r, cols = colCount, entries = triplets}
        end
    end

  fun boundarySparseZ (c : t, k : int) : IntInf.int SEC.csr =
    if k <= 0 then
      let val f0 = if k = 0 then List.length (vertices c) else 0 in
        SMB.zero RC.intRingCtx (f0, 0)
      end
    else
      let
        val hi = facesOfDim (c, k)
        val lo = facesOfDim (c, k - 1)
      in
        buildBoundaryCsrZ (hi, lo)
      end

  fun augmentedBoundarySparseZ (c : t, k : int) : IntInf.int SEC.csr =
    if k = 0 then
      if isVoid c then SMB.zero RC.intRingCtx (0, 0)
      else
        let
          val f0 = List.length (vertices c)
          val entries = List.tabulate (f0, fn i => (i, 0, oneI))
        in
          SEC.fromTriplets RC.intRingCtx {rows = f0, cols = 1, entries = entries}
        end
    else if k < 0 then
      let val fm1 = if k = ~1 andalso not (isVoid c) then 1 else 0 in
        SMB.zero RC.intRingCtx (fm1, 0)
      end
    else boundarySparseZ (c, k)

  fun mapIntCsrToField (ctx : 'a RC.field_ctx) (m : IntInf.int SEC.csr) : 'a SEC.csr =
    let
      val rCtx = #ring ctx
      val fromInt = #fromInt rCtx
      val isZero = #isZero rCtx
      val entries =
        List.mapPartial (fn (r, c, v) =>
          let val fv = fromInt v in
            if isZero fv then NONE else SOME (r, c, fv)
          end) (SEC.toTriplets m)
    in
      SEC.fromTriplets rCtx {rows = SEC.rows m, cols = SEC.cols m, entries = entries}
    end

  fun boundaryDenseZ (c : t, k : int) : IntMat.t =
    SMB.csrToIntMat (boundarySparseZ (c, k))

  fun boundarySparseField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a SEC.csr =
    mapIntCsrToField ctx (boundarySparseZ (c, k))

  fun augmentedBoundarySparseField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a SEC.csr =
    mapIntCsrToField ctx (augmentedBoundarySparseZ (c, k))

  fun boundaryDenseField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a MatCtx.mat =
    SMB.csrToMatCtx (#ring ctx) (boundarySparseField ctx (c, k))

  fun coboundarySparseZ (c : t, k : int) : IntInf.int SEC.csr =
    SEC.transpose (boundarySparseZ (c, k + 1))

  fun chainComplexZ (c : t) : CC.z_complex =
    let val d = dimension c in
      if d < 0 then CC.fromIntMats {low = 0, ranks = [], diffs = []}
      else
        let
          val byDim = allFacesByDim ("SimplicialCpx.chainComplexZ", c)
          val ranks = List.tabulate (d + 1, fn i => List.length (Vector.sub (byDim, i)))
          val diffs = List.tabulate (d, fn i =>
            buildBoundaryCsrZ (Vector.sub (byDim, i + 1), Vector.sub (byDim, i)))
        in
          CC.fromSparseZ {low = 0, ranks = ranks, diffs = diffs}
        end
    end

  fun augmentedChainComplexZ (c : t) : CC.z_complex =
    if isVoid c then CC.fromIntMats {low = 0, ranks = [], diffs = []}
    else if isEmpty c then CC.fromIntMats {low = ~1, ranks = [1], diffs = []}
    else
      let
        val d = dimension c
        val byDim = allFacesByDim ("SimplicialCpx.augmentedChainComplexZ", c)
        val f0 = List.length (Vector.sub (byDim, 0))
        val d0 = SEC.fromTriplets RC.intRingCtx {
          rows = f0,
          cols = 1,
          entries = List.tabulate (f0, fn i => (i, 0, oneI))
        }
        val ranks = 1 :: List.tabulate (d + 1, fn i => List.length (Vector.sub (byDim, i)))
        val diffs = d0 :: List.tabulate (d, fn i =>
          buildBoundaryCsrZ (Vector.sub (byDim, i + 1), Vector.sub (byDim, i)))
      in
        CC.fromSparseZ {low = ~1, ranks = ranks, diffs = diffs}
      end

  fun chainComplexField (ctx : 'a RC.field_ctx) (c : t) : 'a CC.field_complex =
    let val d = dimension c in
      if d < 0 then CC.fromFieldMats ctx {low = 0, ranks = [], diffs = []}
      else
        let
          val byDim = allFacesByDim ("SimplicialCpx.chainComplexField", c)
          val ranks = List.tabulate (d + 1, fn i => List.length (Vector.sub (byDim, i)))
          val diffs = List.tabulate (d, fn i =>
            let val sp = buildBoundaryCsrZ (Vector.sub (byDim, i + 1), Vector.sub (byDim, i)) in
              SMB.csrToMatCtx (#ring ctx) (mapIntCsrToField ctx sp)
            end)
        in
          CC.fromFieldMats ctx {low = 0, ranks = ranks, diffs = diffs}
        end
    end

  (* ---- Sparse rank & SNF homology/cohomology helpers ---- *)

  fun sparseRankField (ctx : 'a RC.field_ctx) (m : 'a SEC.csr) : int =
    if SEC.rows m = 0 orelse SEC.cols m = 0 orelse SEC.nnz m = 0 then 0
    else SEC.rank sparseBudget ctx m

  fun sparseRankQ (m : IntInf.int SEC.csr) : int =
    if SEC.rows m = 0 orelse SEC.cols m = 0 orelse SEC.nnz m = 0 then 0
    else SEC.rank sparseBudget RC.ratFieldCtx (SMB.intCsrToRatCsr m)

  fun sparseSnfSafe (m : IntInf.int SEC.csr) : IntInf.int list =
    if SEC.rows m = 0 orelse SEC.cols m = 0 orelse SEC.nnz m = 0 then []
    else SEC.sparseSnfInt sparseBudget m

  fun homologyFromBoundsZ (fk : int, dOut : IntInf.int SEC.csr, dIn : IntInf.int SEC.csr) : AG.t =
    if fk = 0 then AG.freeAbelian 0
    else
      let
        val rOut = sparseRankQ dOut
        val snfIn = sparseSnfSafe dIn
        val rIn = List.length snfIn
        val freeRk = fk - rOut - rIn
        val tors = List.filter (fn d => IntInf.> (d, oneI)) snfIn
      in
        AG.fromInvariants (freeRk, tors)
      end

  fun homologyZ (c : t, k : int) : AG.t =
    let val d = dimension c in
      if k < 0 orelse k > d then AG.freeAbelian 0
      else
        let
          val fkFaces = facesOfDim (c, k)
          val fk = List.length fkFaces
          val dOut =
            if k = 0 then SMB.zero RC.intRingCtx (fk, 0)
            else buildBoundaryCsrZ (fkFaces, facesOfDim (c, k - 1))
          val dIn =
            if k >= d then SMB.zero RC.intRingCtx (0, fk)
            else buildBoundaryCsrZ (facesOfDim (c, k + 1), fkFaces)
        in
          homologyFromBoundsZ (fk, dOut, dIn)
        end
    end

  fun reducedHomologyZ (c : t, k : int) : AG.t =
    if isVoid c then AG.freeAbelian 0
    else if k < ~1 orelse k > dimension c then AG.freeAbelian 0
    else if k = ~1 then
      if isEmpty c then AG.freeAbelian 1 else AG.freeAbelian 0
    else if k = 0 then
      let
        val h0 = homologyZ (c, 0)
        val r = AG.freeRank h0
      in
        AG.fromInvariants (if r > 0 then r - 1 else 0, AG.invariants h0)
      end
    else homologyZ (c, k)

  (* Exact integral cohomology H^k(c; Z) = ker(delta^k) / im(delta^{k-1}),
     where delta^k = (d_{k+1})^T and delta^{k-1} = (d_k)^T. *)
  fun cohomologyZ (c : t, k : int) : AG.t =
    let val d = dimension c in
      if k < 0 orelse k > d then AG.freeAbelian 0
      else
        let
          val fkFaces = facesOfDim (c, k)
          val fk = List.length fkFaces
          val deltaOut =
            if k >= d then SMB.zero RC.intRingCtx (fk, 0)
            else SEC.transpose (buildBoundaryCsrZ (facesOfDim (c, k + 1), fkFaces))
          val deltaIn =
            if k = 0 then SMB.zero RC.intRingCtx (0, fk)
            else SEC.transpose (buildBoundaryCsrZ (fkFaces, facesOfDim (c, k - 1)))
        in
          homologyFromBoundsZ (fk, deltaOut, deltaIn)
        end
    end

  fun reducedCohomologyZ (c : t, k : int) : AG.t =
    if isVoid c then AG.freeAbelian 0
    else if k < ~1 orelse k > dimension c then AG.freeAbelian 0
    else if k = ~1 then
      if isEmpty c then AG.freeAbelian 1 else AG.freeAbelian 0
    else if k = 0 then
      let
        val h0 = cohomologyZ (c, 0)
        val r = AG.freeRank h0
      in
        AG.fromInvariants (if r > 0 then r - 1 else 0, AG.invariants h0)
      end
    else cohomologyZ (c, k)

  fun bettiNumberField (ctx : 'a RC.field_ctx) (c : t, k : int) : int =
    let val d = dimension c in
      if k < 0 orelse k > d then 0
      else
        let
          val fkFaces = facesOfDim (c, k)
          val fk = List.length fkFaces
          val rOut =
            if k = 0 then 0
            else sparseRankField ctx (mapIntCsrToField ctx (buildBoundaryCsrZ (fkFaces, facesOfDim (c, k - 1))))
          val rIn =
            if k >= d then 0
            else sparseRankField ctx (mapIntCsrToField ctx (buildBoundaryCsrZ (facesOfDim (c, k + 1), fkFaces)))
        in
          fk - rOut - rIn
        end
    end

  fun bettiNumbersField (ctx : 'a RC.field_ctx) (c : t) : int list =
    let val d = dimension c in
      if d < 0 then []
      else
        let
          val byDim = allFacesByDim ("SimplicialCpx.bettiNumbersField", c)
          val fCounts = Vector.tabulate (d + 1, fn i => List.length (Vector.sub (byDim, i)))
          (* dRanks[i] = rank_F(d_{i+1}) for i = 0 .. d - 1 *)
          val dRanks = Vector.tabulate (d, fn i =>
            let val sp = buildBoundaryCsrZ (Vector.sub (byDim, i + 1), Vector.sub (byDim, i)) in
              sparseRankField ctx (mapIntCsrToField ctx sp)
            end)
        in
          List.tabulate (d + 1, fn k =>
            let
              val fk = Vector.sub (fCounts, k)
              val rOut = if k = 0 then 0 else Vector.sub (dRanks, k - 1)
              val rIn = if k >= d then 0 else Vector.sub (dRanks, k)
            in
              fk - rOut - rIn
            end)
        end
    end

  fun bettiNumberZ (c : t, k : int) : int =
    bettiNumberField RC.ratFieldCtx (c, k)

  fun bettiNumbersZ (c : t) : int list =
    bettiNumbersField RC.ratFieldCtx c

  fun reducedBettiField (ctx : 'a RC.field_ctx) (c : t, k : int) : int =
    if isVoid c then 0
    else if k < ~1 orelse k > dimension c then 0
    else if k = ~1 then (if isEmpty c then 1 else 0)
    else if k = 0 then
      let val b0 = bettiNumberField ctx (c, 0) in
        if b0 > 0 then b0 - 1 else 0
      end
    else bettiNumberField ctx (c, k)

  fun homologyField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a VS.t =
    VS.abstractSpace (ctx, bettiNumberField ctx (c, k))

  fun reducedHomologyField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a VS.t =
    VS.abstractSpace (ctx, reducedBettiField ctx (c, k))

  fun cohomologyField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a VS.t =
    let val d = dimension c in
      if k < 0 orelse k > d then VS.abstractSpace (ctx, 0)
      else
        let
          val fkFaces = facesOfDim (c, k)
          val fk = List.length fkFaces
          val rOut =
            if k >= d then 0
            else
              let val co = SEC.transpose (buildBoundaryCsrZ (facesOfDim (c, k + 1), fkFaces)) in
                sparseRankField ctx (mapIntCsrToField ctx co)
              end
          val rIn =
            if k = 0 then 0
            else
              let val co = SEC.transpose (buildBoundaryCsrZ (fkFaces, facesOfDim (c, k - 1))) in
                sparseRankField ctx (mapIntCsrToField ctx co)
              end
        in
          VS.abstractSpace (ctx, fk - rOut - rIn)
        end
    end

  fun reducedCohomologyField (ctx : 'a RC.field_ctx) (c : t, k : int) : 'a VS.t =
    if isVoid c then VS.abstractSpace (ctx, 0)
    else if k < ~1 orelse k > dimension c then VS.abstractSpace (ctx, 0)
    else if k = ~1 then VS.abstractSpace (ctx, if isEmpty c then 1 else 0)
    else if k = 0 then
      let val b0 = VS.dimension (cohomologyField ctx (c, 0)) in
        VS.abstractSpace (ctx, if b0 > 0 then b0 - 1 else 0)
      end
    else cohomologyField ctx (c, k)

  (* ---- Cohen-Macaulay tests (Reisner's criterion) ---- *)

  (* Check reduced homology vanishing below top dim dL = dim(lk) for a pure link lk of dim >= 1 *)
  fun linkAcyclicBelowField (ctx : 'a RC.field_ctx) (lk : t) : bool =
    let
      val dL = dimension lk
    in
      if dL <= 0 then not (isVoid lk) andalso not (isEmpty lk)
      else
        let
          val bs = bettiNumbersField ctx lk
          fun check ([], _) = true
            | check (bk :: rest, i) =
                if i >= dL then true
                else if i = 0 then bk = 1 andalso check (rest, 1)
                else bk = 0 andalso check (rest, i + 1)
        in
          check (bs, 0)
        end
    end

  fun linkAcyclicBelowZ (lk : t) : bool =
    let val dL = dimension lk in
      if dL <= 0 then not (isVoid lk) andalso not (isEmpty lk)
      else
        let
          fun check i =
            if i >= dL then true
            else
              let val hi = reducedHomologyZ (lk, i) in
                AG.freeRank hi = 0 andalso List.null (AG.invariants hi) andalso check (i + 1)
              end
        in
          check 0
        end
    end

  fun isCohenMacaulayCore (checkLink : t -> bool) (c : t) : bool =
    if isVoid c then false
    else if isEmpty c then true
    else if not (isPure c) then false
    else
      let val d = dimension c in
        if d <= 0 then true
        else if not (checkLink c) then false
        else
          let
            val byDim = allFacesByDim ("SimplicialCpx.isCohenMacaulay", c)
            (* For pure c of dim d, links of faces of dim d-1 have dim 0 (auto CM),
               and links of facets have dim -1 (auto CM). Check faces of dim 0 .. d - 2. *)
            fun checkDim k =
              if k > d - 2 then true
              else
                List.all (fn sigma => checkLink (link (c, sigma))) (Vector.sub (byDim, k))
                andalso checkDim (k + 1)
          in
            checkDim 0
          end
      end

  fun isCohenMacaulayField (ctx : 'a RC.field_ctx) (c : t) : bool =
    isCohenMacaulayCore (linkAcyclicBelowField ctx) c

  fun isCohenMacaulay (c : t) : bool =
    isCohenMacaulayField RC.ratFieldCtx c

  fun isCohenMacaulayZ (c : t) : bool =
    isCohenMacaulayCore linkAcyclicBelowZ c

  (* ---- Simplicial maps & induced homology ---- *)

  fun buildVMapOpt (pairs : (int * int) list) : int IntMap.map option =
    let
      fun go ([], mp) = SOME mp
        | go ((u, v) :: rest, mp) =
            (case IntMap.find (mp, u) of
               SOME vOld => if vOld = v then go (rest, mp) else NONE
             | NONE => go (rest, IntMap.insert (mp, u, v)))
    in
      go (pairs, IntMap.empty)
    end

  fun validateSimplicialMap ({src : t, dst : t, vertexMap : (int * int) list}) : int IntMap.map option =
    if isVoid src then
      (case buildVMapOpt vertexMap of
         SOME _ => SOME IntMap.empty
       | NONE => NONE)
    else if isVoid dst then NONE
    else
      case buildVMapOpt vertexMap of
        NONE => NONE
      | SOME rawMap =>
          let
            val srcVerts = vertices src
            val dstVertSet = IntSet.fromList (vertices dst)
            fun buildRestricted ([], mp) = SOME mp
              | buildRestricted (v :: rest, mp) =
                  (case IntMap.find (rawMap, v) of
                     NONE => NONE
                   | SOME w =>
                       if IntSet.member (dstVertSet, w) then
                         buildRestricted (rest, IntMap.insert (mp, v, w))
                       else NONE)
          in
            case buildRestricted (srcVerts, IntMap.empty) of
              NONE => NONE
            | SOME vmap =>
                let
                  fun mapOk fac =
                    let val img = canonSimplex (List.map (fn v => IntMap.lookup (vmap, v)) fac) in
                      hasFace (dst, img)
                    end
                in
                  if List.all mapOk src then SOME vmap else NONE
                end
          end

  fun verifyMap (spec : {src : t, dst : t, vertexMap : (int * int) list}) : bool =
    Option.isSome (validateSimplicialMap spec)

  fun simplicialMap (spec as {src : t, dst : t, vertexMap : (int * int) list}) : simplicial_map =
    case validateSimplicialMap spec of
      SOME vmap => {src = src, dst = dst, vmap = vmap}
    | NONE => E.raiseError (E.Domain, "SimplicialCpx.simplicialMap",
        "vertex map is inconsistent or does not send every simplex of src into dst")

  fun mapSource (f : simplicial_map) : t = #src f
  fun mapTarget (f : simplicial_map) : t = #dst f

  fun applyVertex (f : simplicial_map, v : int) : int =
    case IntMap.find (#vmap f, v) of
      SOME w => w
    | NONE => E.raiseError (E.Domain, "SimplicialCpx.applyVertex",
        "vertex " ^ Int.toString v ^ " does not belong to map source")

  fun applySimplex (f : simplicial_map, sigma : simplex) : simplex =
    let val s = canonSimplex sigma in
      if not (hasFace (#src f, s)) then
        E.raiseError (E.Domain, "SimplicialCpx.applySimplex",
          "simplex does not belong to map source")
      else
        canonSimplex (List.map (fn v => IntMap.lookup (#vmap f, v)) s)
    end

  fun identityMap (c : t) : simplicial_map =
    let
      val vmap =
        List.foldl (fn (v, mp) => IntMap.insert (mp, v, v)) IntMap.empty (vertices c)
    in
      {src = c, dst = c, vmap = vmap}
    end

  fun composeMap (f : simplicial_map, g : simplicial_map) : simplicial_map =
    if not (equal (#dst f, #src g)) then
      E.raiseError (E.Domain, "SimplicialCpx.composeMap",
        "target of first map does not equal source of second map")
    else
      let
        val vmap = IntMap.map (fn w => IntMap.lookup (#vmap g, w)) (#vmap f)
      in
        {src = #src f, dst = #dst g, vmap = vmap}
      end

  (* Sort a list of ints and return (sorted, sign) where sign is 0 if duplicate exists,
     else +1 or ~1 according to inversion parity. *)
  fun sortWithSign (xs : int list) : simplex * int =
    let
      fun countInv ([], acc) = SOME acc
        | countInv (x :: rest, acc) =
            let
              fun scan ([], c) = SOME c
                | scan (y :: ys, c) =
                    if x = y then NONE
                    else if x > y then scan (ys, c + 1)
                    else scan (ys, c)
            in
              case scan (rest, acc) of
                NONE => NONE
              | SOME c' => countInv (rest, c')
            end
    in
      case countInv (xs, 0) of
        NONE => ([], 0)
      | SOME invs =>
          (ListSort.sort Int.compare xs, if Int.mod (invs, 2) = 0 then 1 else ~1)
    end

  fun degreeMapCsrZ (vmap : int IntMap.map, srcFaces : simplex list, dstFaces : simplex list)
      : IntInf.int SEC.csr =
    let
      val r = List.length srcFaces
      val c = List.length dstFaces
    in
      if r = 0 orelse c = 0 then SMB.zero RC.intRingCtx (r, c)
      else
        let
          fun indexDst ([], _, mp) = mp
            | indexDst (s :: rest, i, mp) = indexDst (rest, i + 1, SimplexMap.insert (mp, s, i))
          val dstIdx = indexDst (dstFaces, 0, SimplexMap.empty)
          fun collect ([], _, acc) = acc
            | collect (sigma :: rest, rowIdx, acc) =
                let
                  val rawImg = List.map (fn v => IntMap.lookup (vmap, v)) sigma
                  val (sortedImg, sgn) = sortWithSign rawImg
                in
                  if sgn = 0 then collect (rest, rowIdx + 1, acc)
                  else
                    let val colIdx = SimplexMap.lookup (dstIdx, sortedImg) in
                      collect (rest, rowIdx + 1, (rowIdx, colIdx, IntInf.fromInt sgn) :: acc)
                    end
                end
          val entries = collect (srcFaces, 0, [])
        in
          SEC.fromTriplets RC.intRingCtx {rows = r, cols = c, entries = entries}
        end
    end

  fun chainMapZ (f : simplicial_map) : CC.z_chain_map =
    let
      val srcC = chainComplexZ (#src f)
      val dstC = chainComplexZ (#dst f)
      val dS = dimension (#src f)
      val dD = dimension (#dst f)
      val dMax = Int.min (dS, dD)
      val maps =
        if dMax < 0 then []
        else
          let
            val srcByDim = allFacesByDim ("SimplicialCpx.chainMapZ", #src f)
            val dstByDim = allFacesByDim ("SimplicialCpx.chainMapZ", #dst f)
          in
            List.tabulate (dMax + 1, fn k =>
              let
                val sp = degreeMapCsrZ (#vmap f, Vector.sub (srcByDim, k), Vector.sub (dstByDim, k))
              in
                (k, SMB.csrToIntMat sp)
              end)
          end
    in
      CC.chainMapZ (srcC, dstC, maps)
    end

  fun chainMapField (ctx : 'a RC.field_ctx) (f : simplicial_map) : 'a CC.field_chain_map =
    let
      val srcC = chainComplexField ctx (#src f)
      val dstC = chainComplexField ctx (#dst f)
      val dS = dimension (#src f)
      val dD = dimension (#dst f)
      val dMax = Int.min (dS, dD)
      val maps =
        if dMax < 0 then []
        else
          let
            val srcByDim = allFacesByDim ("SimplicialCpx.chainMapField", #src f)
            val dstByDim = allFacesByDim ("SimplicialCpx.chainMapField", #dst f)
          in
            List.tabulate (dMax + 1, fn k =>
              let
                val spZ = degreeMapCsrZ (#vmap f, Vector.sub (srcByDim, k), Vector.sub (dstByDim, k))
                val spF = mapIntCsrToField ctx spZ
              in
                (k, SMB.csrToMatCtx (#ring ctx) spF)
              end)
          end
    in
      CC.chainMapField (srcC, dstC, maps)
    end

  fun inducedHomologyZ (f : simplicial_map, k : int) : (AG.elt, AG.elt) MathMap.hom =
    CC.inducedHomologyZ (chainMapZ f, k)

  fun inducedHomologyField (ctx : 'a RC.field_ctx) (f : simplicial_map, k : int)
      : {matrix : 'a MatCtx.mat, hom : ('a vector, 'a vector) MathMap.hom} =
    CC.inducedHomologyField (chainMapField ctx f, k)
end
